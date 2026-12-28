--@ module=true
-- Read-only codec for studio snapshots. The journal checks the
-- selected parts, and rebind.migrate validates the reconstructed project.
local stream=reqscript('internal/anvilweave/ascii-v1/stream')
local cap,maximum=33554432,4096
local large={}
local function bounded(n)
    if n>cap then error(large,0) end
    return n
end
local function run(fn,...)
    local ok,result=pcall(fn,...)
    if ok then return result end
    return nil,result==large and 'project_too_large' or 'invalid_project'
end
local function integer(n,lo,hi)
    return type(n)=='number' and math.tointeger(n) and n>=lo and n<=hi
end
local function array(t,lo,hi)
    assert(type(t)=='table')
    local n,count=#t,0
    assert(n>=lo and n<=hi)
    for k in pairs(t) do assert(integer(k,1,n));count=count+1 end
    assert(count==n)
    return n
end
local function decimal(s,max)
    return s and #s<=3 and (#s==1 or s:sub(1,1)~='0') and tonumber(s)<=max
end
local function roomOf(id)
    if type(id)~='string' or #id>40 then return end
    local r,l,x,y=id:match('^r(%d+)%-(%d+)%-(%d+)%-(%d+)$')
    if decimal(r,511) and decimal(l,3) and decimal(x,15) and decimal(y,15) then
        return r..':'..l,tonumber(x)*8,tonumber(y)*8
    end
end
function priority(id,room)
    return type(room)=='string' and roomOf(id)==room
end
function describe(id)
    local room,x,y=roomOf(id)
    if room then return {id=id,room=room,x=x,y=y} end
end
function region(room,x,y)
    if type(room)~='string' or #room>5 or not integer(x,0,127) or not integer(y,0,127) then return end
    local r,l=room:match('^(%d+):(%d+)$')
    if decimal(r,511) and decimal(l,3) then return ('r%s-%s-%d-%d'):format(r,l,x//8,y//8) end
end
local function address(key)
    assert(type(key)=='string' and #key<=24)
    local r,l,x,y,face=key:match('^(%d+):(%d+):(%d+)x(%d+):(%a+)$')
    assert(decimal(r,511) and decimal(l,3) and decimal(x,127) and decimal(y,127))
    assert(face=='wall' or face=='floor' or face=='roof')
    return ('r%s-%s-%d-%d'):format(r,l,tonumber(x)//8,tonumber(y)//8)
end

-- Channel 0 carries the flat copy, 1..8 source images, 9..16 masks.
-- Empty arrays preserve the difference between absent and empty masks.
local function copy(t)
    assert(type(t)=='table')
    local out,n={},0
    for k,v in pairs(t) do
        n=n+1
        assert(n<=32 and type(k)=='string' and #k<=32)
        out[k]=v
    end
    return out
end
local function channels(doc,empty)
    local meta=copy(doc)
    assert(doc.format=='aw-fort-project-1' and type(doc.layout)=='table' and type(doc.base)=='table')
    array(doc.zones,0,2048)
    assert(doc.layers==nil or doc.stack==nil)
    local lists,count={},0
    local function detach(t,k,i)
        count=count+array(t[k],0,empty and 0 or maximum)
        lists[i],t[k]=t[k],{}
    end
    detach(meta,'tiles',0)
    local custom=doc.stack~=nil
    local field=custom and 'stack' or 'layers'
    if doc[field]~=nil then
        array(doc[field],custom and 1 or 3,custom and 8 or 3)
        meta[field]={}
        for i,p in ipairs(doc[field]) do
            local out=copy(p)
            assert(type(p.visible)=='boolean' and integer(p.opacity,0,100))
            detach(out,'tiles',i)
            if p.mask~=nil then assert(custom);detach(out,'mask',8+i) end
            meta[field][i]=out
        end
    end
    return meta,lists,count
end
local function validator()
    local seen,cells,count={},{},0
    return function(channel,key,art)
        assert(type(key)=='string' and type(art)=='string')
        if channel>8 then assert(#art==192 and not art:find('[^0-9a-f]'))
        else assert(#art==512 and not art:find('[^A-Za-z0-9+/]')) end
        local id=cells[key]
        if not id then
            count=count+1
            assert(count<=maximum)
            id=address(key)
            cells[key]=id
        end
        local plane=seen[channel] or {}
        seen[channel]=plane
        assert(not plane[key])
        plane[key]=true
        return id
    end
end

-- Only small scalar values and short records remain in the header.
-- Traverse long surveys incrementally, sorting field names for stable
-- bytes across sessions. No host encoder runs over a whole layout.
local function header(value,checkpoint)
    local nodes,size=0,0
    local function encode(v,depth)
        nodes=nodes+1
        assert(depth<=12 and nodes<=196608)
        if nodes%128==0 then checkpoint() end
        if type(v)=='string' then
            assert(#v<=512 and not v:find('[%z\1-\31]') and utf8.len(v)
                and not v:find('\237[\160-\191]'))
            local s='"'..v:gsub('["\\]','\\%0')..'"'
            size=bounded(size+#s)
            return s
        end
        if type(v)=='boolean' then return tostring(v) end
        if type(v)=='number' then return tostring(assert(math.tointeger(v))) end
        assert(type(v)=='table')
        local parts={}
        if #v>0 then
            local n=array(v,1,maximum)
            for i=1,n do parts[i]=encode(v[i],depth+1) end
            return '['..table.concat(parts,',')..']'
        end
        local keys={}
        for k in pairs(v) do
            assert(#keys<32 and type(k)=='string' and #k<=32 and k:match('^[a-z_]+$'))
            keys[#keys+1]=k
        end
        if #keys==0 then return '[]' end
        table.sort(keys)
        for i,k in ipairs(keys) do parts[i]='"'..k..'":'..encode(v[k],depth+1) end
        return '{'..table.concat(parts,',')..'}'
    end
    return encode(value,1)
end
local function partition(doc,check)
    local project,lists,total=channels(doc,false)
    local groups,ids,parts,shards={},{},{},{}
    local validate=validator()
    local done,size=0,0
    local function tick() if check then check('partition',done,total+1) end end
    tick()
    for i=0,16 do
        for _,pair in ipairs(lists[i] or {}) do
            array(pair,2,2)
            local key,art=pair[1],pair[2]
            local id=validate(i,key,art)
            if not groups[id] then groups[id]={};ids[#ids+1]=id end
            local rows=groups[id]
            -- Retain references, not a second string for every mark in the
            -- entire project. Expand only one region into JSON at a time.
            rows[#rows+1]=i
            rows[#rows+1]=key
            rows[#rows+1]=art
            done=done+1
            if done%16==0 then tick() end
        end
    end
    table.sort(ids)
    for j,id in ipairs(ids) do
        local rows=groups[id]
        parts[j]={id,#rows//3}
        local text={}
        for i=1,#rows,3 do
            -- Both alphabets were checked above. Neither needs escaping.
            text[#text+1]='['..rows[i]..',"'..rows[i+1]..'","'..rows[i+2]..'"]'
            if i%96==94 then tick() end
        end
        shards[id]='['..table.concat(text,',')..']'
        size=bounded(size+#shards[id])
        groups[id]=nil
        tick()
    end
    shards.meta=header({version=1,project=project,parts=parts},tick)
    bounded(size+#shards.meta)
    done=total+1
    tick()
    return shards
end

-- Parse the directory separately from the image payload. A partial read
-- still validates every advertised region and the empty channel structure.
local function directory(bytes,check)
    local meta=assert(stream.decode(bytes,check,cap))
    assert(type(meta)=='table')
    for k in pairs(meta) do assert(k=='version' or k=='project' or k=='parts') end
    assert(meta.version==1)
    local n=array(meta.parts,0,maximum)
    channels(meta.project,true)
    local previous,rows='',0
    for j,entry in ipairs(meta.parts) do
        array(entry,2,2)
        local id,count=entry[1],entry[2]
        assert(roomOf(id) and id>previous and integer(count,1,8*8*3*17))
        previous,rows=id,rows+count
        assert(rows<=maximum*17)
        if check and j%64==0 then check('partition',j,n) end
    end
    return meta
end
local function before(a,b) return a[1]<b[1] end
-- The catalog is sorted and validated once. For a local read, only
-- perform lookups for the (at most nine) pages actually supplied.
local function selected(entries,shards)
    local result={}
    for id in pairs(shards) do
        local lo,hi=1,#entries
        while lo<=hi do
            local mid=(lo+hi)//2
            local entry=entries[mid]
            if entry[1]==id then
                result[#result+1]=entry
                break
            elseif entry[1]<id then lo=mid+1
            else hi=mid-1 end
        end
    end
    return result
end
local function assemble(shards,check,catalog,area)
    assert(type(shards)=='table' and (catalog or type(shards.meta)=='string'))
    local count,total,done=0,0,0
    for id,bytes in pairs(shards) do
        assert(count<=maximum and (id=='meta' or roomOf(id)) and type(bytes)=='string' and #bytes>0)
        total=bounded(total+#bytes)
        count=count+1
    end
    local function tick() if check then check('partition',done,total) end end
    local meta=catalog or directory(shards.meta,tick)
    if not catalog then
        assert(count==#meta.parts+1)
        done,count=#shards.meta,count-1
    end
    -- Never append to a cached header. Its layout and settings are
    -- read-only, and rebind copies fields before the caller sees them.
    local project=catalog and channels(meta.project,true) or meta.project
    local _,lists=channels(project,true)
    local validate=validator()
    local entries=catalog and selected(meta.parts,shards) or meta.parts
    for _,entry in ipairs(entries) do
        local id,n=entry[1],entry[2]
        local bytes=shards[id]
        if bytes then
            local rows=area and area.window and area.window[id] and area.window[id].rows
                or area and id==area.id and area.rows or assert(stream.decode(bytes,tick))
            count,done=count-1,done+#bytes
            array(rows,n,n)
            for j,row in ipairs(rows) do
                array(row,3,3)
                local i,key,art=row[1],row[2],row[3]
                assert(integer(i,0,16) and lists[i] and validate(i,key,art)==id)
                local keep=true
                if area and area.id~=id then
                    local x,y=key:match('^%d+:%d+:(%d+)x(%d+):')
                    x,y=tonumber(x)-area.x,tonumber(y)-area.y
                    keep=x>=-1 and x<=8 and y>=-1 and y<=8
                end
                if keep then
                    local list=lists[i]
                    list[#list+1]={key,art}
                end
                if j%16==0 then tick() end
            end
        end
    end
    assert(count==0)
    -- Restore the exact lexical order used by layers.write, including
    -- keys such as 10x1 that sort before 2x1 across shard boundaries.
    for _,list in pairs(lists) do table.sort(list,before);tick() end
    return project
end
function split(doc,check) return run(partition,doc,check) end
function join(shards,check) return run(assemble,shards,check) end
function catalog(bytes,check) return run(directory,bytes,check) end
-- Internal to vault. Only the selected 8x8 and its one-cell border
-- participate, even when adjacent shards contain more artwork.
function slice(meta,shards,id,check,center,window)
    local area=describe(id)
    if not area or type(shards)~='table' or not shards[id] then return nil,'invalid_project' end
    for k in pairs(shards) do
        local room,x,y=roomOf(k)
        if room~=area.room or math.abs(x-area.x)>8 or math.abs(y-area.y)>8 then return nil,'invalid_project' end
    end
    area.rows,area.window=center,window
    return run(assemble,shards,check,meta,area)
end
