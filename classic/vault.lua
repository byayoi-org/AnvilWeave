--@ module=true
-- Private checkpoints for the studio. API 1 .json and portable backups
-- remain independent. Never derive filenames from strings in a manifest.
local root='internal/anvilweave/ascii-v1/'
local parts=reqscript(root..'folio')
local limit,headLimit,regionsMax=33554432,262144,4096
local lastSlot=4+regionsMax*2
local function read(path,cap)
    local f=io.open(path,'rb')
    if not f then
        if dfhack.filesystem.exists(path) then return nil end
        return false
    end
    -- Lua allocates the requested read buffer even for tiny page files.
    -- Do not request a 32 MiB buffer for each reused 8x8 shard.
    if cap>65536 and f.seek then
        local n=f:seek('end')
        if not n or n>cap or not f:seek('set',0) then f:close();return nil end
        cap=n
    end
    local s,err=f:read(cap+1)
    local ok=f:close()
    if ok and not err and (s==nil or type(s)=='string' and #s<=cap) then return s or '' end
end
local function checksum(s,check)
    local a,b=1,0
    for first=1,#s,8192 do
        local last=math.min(first+8191,#s)
        local i=first
        while i+7<=last do
            local x1,x2,x3,x4,x5,x6,x7,x8=s:byte(i,i+7)
            a=a+x1;b=b+a;a=a+x2;b=b+a;a=a+x3;b=b+a;a=a+x4;b=b+a
            a=a+x5;b=b+a;a=a+x6;b=b+a;a=a+x7;b=b+a;a=a+x8;b=b+a
            i=i+8
        end
        for j=i,last do a=a+s:byte(j);b=b+a end
        a,b=a%65521,b%65521
        if check then check() end
    end
    return ('%08x'):format((b<<16)|a)
end
local function idx(s,n) return s.path..(s.indexed and '.awsj' or '.awj')..n end
local function page(s,n) return s.path..(s.indexed and '.awsp' or '.awp')..n end
local function sameHeads(s)
    return read(idx(s,1),headLimit)==s.head[1] and read(idx(s,2),headLimit)==s.head[2]
end
-- Preserve the final non-yielding exact byte checks, without making
-- another full copy of both the main file and the redundant base page.
-- Minimal non-seekable readers retain the bounded one-shot path.
local function sameFile(path,prefix,value)
    local f=io.open(path,'rb')
    if not f then return value==false and not dfhack.filesystem.exists(path) end
    if value==false then f:close();return false end
    local n=#prefix+#value
    local ok
    if n<=65536 or not f.seek then
        local raw,err=f:read(n+1)
        ok=not err and (raw or '')==(prefix=='' and value or prefix..value)
    else
        ok=f:seek('end')==n and f:seek('set',0)==0
        if ok and prefix~='' then ok=f:read(#prefix)==prefix end
        for i=1,#value,65536 do
            if not ok then break end
            local chunk=f:read(math.min(65536,#value-i+1))
            ok=chunk==value:sub(i,i+65535)
        end
        if ok then
            local trailing,err=f:read(1)
            ok=not err and (trailing==nil or trailing=='')
        end
    end
    return f:close() and ok
end
local function current(s)
    return sameHeads(s) and sameFile(s.path,'',s.base)
end
local function matchesBase(s,raw)
    if not s.base then return raw=='N' end
    return #raw==#s.base+1 and raw:byte(1)==89 and raw:sub(2)==s.base
end
-- For the editor immediately before committing its independent API 1 save.
function unchanged(s)
    return type(s)=='table' and type(s.path)=='string' and type(s.head)=='table' and current(s)
end
local function put(path,data,magic,cap)
    local old=read(path,cap)
    -- Refuse unknown files even when a free slot is selected.
    if old==nil or old and old~='' and old:sub(1,#magic)~=magic then return nil end
    local f=io.open(path,'wb')
    if not f then return nil end
    local wrote=f:write(data)
    return f:close() and wrote and read(path,cap)==data
end
local function header(s,n,check)
    local raw=s.head[n]
    if not raw or #raw<12 then return end
    local title,site,seq,digest,rows=raw:match('^(AW[JS]1) (%x+) (%d+) (%x+)\n(.*)$')
    local number=tonumber(seq)
    if title~=s.magic or not number or number<1 or number>2147483647 or site~=s.site or
       checksum(site..' '..seq..'\n'..rows,check)~=digest then return end
    local result={slot=n,seq=number,list={},index={}}
    local seen,size={},0
    local pos=1
    while pos<=#rows do
        local key,id,len,crc,nextPos=rows:match('^([%w%-]+) (%d+) (%d+) (%x+)\n()',pos)
        if not key or #key>40 or #crc~=8 or #result.list>=regionsMax+2 or result.index[key] then return end
        id,len=math.tointeger(id),math.tointeger(len)
        local cap=key=='base' and limit+1 or key=='meta' and limit or 1048576
        if not id or id<1 or id>lastSlot or seen[id] or not len or len<1 or len>cap then return end
        if key=='base' and id>2 or key=='meta' and (id<3 or id>4)
           or key~='base' and key~='meta' and (id<5 or not parts.describe(key)) then return end
        if key~='base' then size=size+len end
        if size>limit then return end
        seen[id]=true
        local entry={key=key,id=id,len=len,crc=crc}
        result.list[#result.list+1]=entry
        result.index[key]=entry
        pos=nextPos
        if check and #result.list%64==0 then check() end
    end
    if rows~='' and not (result.index.meta and result.index.base) then return end
    return result
end
local function expect(s,e)
    local mark=s.tag..e.key..'\n'
    local raw=read(page(s,e.id),e.len+#mark)
    if raw and #raw==e.len+#mark and raw:sub(1,#mark)==mark then return raw:sub(#mark+1) end
end
-- Compare without recreating the full tagged page. The baseline may be
-- as large as the project, and is already held as an immutable string.
local function samePage(s,key,id,bytes)
    local prefix=s.tag..key..'\n'
    if key=='base' then
        return sameFile(page(s,id),prefix..(s.base and 'Y' or 'N'),s.base or '')
    end
    return sameFile(page(s,id),prefix,bytes)
end
local function resume(s,h,layout,room,check)
    local data={}
    local first
    local priority,other={},{}
    for k in pairs(h.index) do
        if k~='base' and k~='meta' then
            local row=parts.priority(k,room) and priority or other
            row[#row+1]=k
        end
    end
    table.sort(priority)
    table.sort(other)
    local ordered={'base','meta'}
    for _,k in ipairs(priority) do ordered[#ordered+1]=k end
    for _,k in ipairs(other) do ordered[#ordered+1]=k end
    for n,k in ipairs(ordered) do
        local e=h.index[k]
        local bytes=expect(s,e)
        if not bytes or checksum(bytes,check)~=e.crc then return nil,'broken' end
        if e.key=='base' then
            if not matchesBase(s,bytes) then return nil,'stale' end
        else
            data[e.key]=bytes
            if e.key~='meta' and not first then first=e.key end
        end
        if check then check('partition',n,#h.list) end
    end
    local doc=parts.join(data,check)
    if not doc or not doc.layout or not doc.layout.anchor or doc.layout.anchor.site~=s.site then return nil,'broken' end
    local migrated,_,stats=reqscript(root..'rebind').migrate(doc,layout,nil,check,4096)
    if not migrated or not stats or stats.skipped~=0 then return nil,'broken' end
    -- Joining/migrating can yield after the last page read. An external
    -- change during that window is different from a pre-existing bad bank.
    for key,entry in pairs(h.index) do
        if not samePage(s,key,entry.id,data[key]) then return nil,'project_changed' end
    end
    s.verifiedBase=s.base
    s.first=first
    return migrated
end

local function inspect(path,previous,layout,check,indexed)
    local site=type(path)=='string' and path:match('aw%-studio%-(%x+)%.json$')
    if not site or type(layout)~='table' or type(layout.anchor)~='table' or site~=layout.anchor.site
        or previous~=nil and type(previous)~='string' then return nil,'invalid_project' end
    if previous and #previous>limit then return nil,'project_too_large' end
    local s={site=site,path=path,base=previous or false,indexed=indexed,magic=indexed and 'AWS1' or 'AWJ1',
        tag=(indexed and 'AWQ1 ' or 'AWP1 ')..site..' ',head={},seq=0}
    local headers={}
    for n=1,2 do
        s.head[n]=read(idx(s,n),headLimit)
        if s.head[n]==nil then return nil,'read_failed' end
    end
    -- Capture both indices before allowing even the first checksum yield.
    for n=1,2 do
        local h=header(s,n,check)
        if h then
            headers[#headers+1]=h
            s.seq=math.max(s.seq,h.seq)
        elseif s.head[n] then s.broken=true end
    end
    table.sort(headers,function(a,b)return a.seq>b.seq end)
    return s,headers
end
-- Only an explicit save can release a partial or degraded session.
local tracked=setmetatable({},{__mode='k'})
function open(path,previous,layout,room,check)
    local s,headers=inspect(path,previous,layout,check)
    if not s then return nil,headers end
    for _,h in ipairs(headers) do
        if #h.list==0 then s.latest=h;break end
        local ok,doc,why=pcall(resume,s,h,layout,room,check)
        if ok and why=='project_changed' then return nil,why end
        if ok and (doc or why=='stale') then
            s.latest=h
            if doc then s.draft=doc end
            break
        end
        s.broken=true
    end
    if #headers>0 and not current(s) then return nil,'project_changed' end
    if s.broken then tracked[s]=true end
    return s
end

-- Independent reads pin a single generation. Never splice a good region
-- from an older generation into a newer one. Only open() above can fall
-- back to the previous complete draft.
local cached
function forget_regions() cached=nil end
local function directory(path,previous,layout,check,seq,source,token)
    if source~=nil and source~='draft' and source~='saved' then return nil,'invalid_project' end
    local indexed=source=='saved'
    -- Only the private view is reusable. The public region list and the
    -- full editor journal are mutable and must never confer a cache hit.
    local old=cached
    if old and old.state.indexed==indexed and old.state.path==path and old.state.base==(previous or false)
        and (previous==nil or type(previous)=='string') and type(layout)=='table'
        and type(layout.anchor)=='table' and old.state.site==layout.anchor.site
        and sameHeads(old.state) then
        if seq~=nil and old.head.seq~=seq or token~=nil and token~=old.token then return nil,'project_changed' end
        -- sameDirectory() still compares the live main, base and metadata
        -- page byte for byte after the last possible yield.
        return old
    end
    local s,headers=inspect(path,previous,layout,check,indexed)
    if not s then return nil,headers end
    local h=headers[1]
    if seq~=nil and (not h or h.seq~=seq) then return nil,'project_changed' end
    if token~=nil and (not h or token~=s.head[h.slot]) then return nil,'project_changed' end
    if not h then return nil,s.broken and 'invalid_backup' or 'missing' end
    if #h.list==0 then return nil,'missing' end
    local base,meta=h.index.base,h.index.meta
    local raw=expect(s,base)
    if not raw then return nil,'invalid_backup' end
    -- Both the baseline page and the live main file must still match.
    -- Reuse checksum and parse work only after an exact byte comparison.
    local equal=matchesBase(s,raw)
    if not equal or not old or old.head.index.base.crc~=base.crc or old.state.base~=s.base then
        if checksum(raw,check)~=base.crc then return nil,'invalid_backup' end
        if not equal then return nil,'project_changed' end
    end
    raw=nil
    local bytes=expect(s,meta)
    if not bytes then return nil,'invalid_backup' end
    local catalog
    if old and old.bytes==bytes and old.head.index.meta.crc==meta.crc then
        catalog=old.catalog
    else
        if checksum(bytes,check)~=meta.crc then return nil,'invalid_backup' end
        catalog=parts.catalog(bytes,check)
    end
    if not catalog or #catalog.parts+2~=#h.list then return nil,'invalid_backup' end
    local anchor=catalog.project.layout.anchor
    if type(anchor)~='table' or anchor.site~=s.site then return nil,'invalid_backup' end
    for _,v in ipairs(catalog.parts) do if not h.index[v[1]] then return nil,'invalid_backup' end end
    -- A replacement journal can start again at the same serial number.
    -- Bind selection and confirmation to the exact immutable index bytes.
    cached={state=s,head=h,token=s.head[h.slot],bytes=bytes,catalog=catalog}
    return cached
end
local function sameDirectory(view)
    local s,h=view.state,view.head
    return current(s) and expect(s,h.index.meta)==view.bytes and
        sameFile(page(s,h.index.base.id),s.tag..'base\n'..(s.base and 'Y' or 'N'),s.base or '')
end
function regions(path,previous,layout,room,check,source)
    local view,why=directory(path,previous,layout,check,nil,source)
    if not view then return nil,why end
    local result,other={seq=view.head.seq,token=view.token},{}
    for i,v in ipairs(view.catalog.parts) do
        local area=parts.describe(v[1])
        local dest=area.room==room and result or other
        dest[#dest+1]=area
        if check and i%64==0 then check('partition',i,#view.catalog.parts) end
    end
    for _,area in ipairs(other) do result[#result+1]=area end
    if not sameDirectory(view) then return nil,'project_changed' end
    return result
end

local function depends(p)
    return p and p.visible and not p.group_hidden and p.opacity~=0
        and (p.seam and p.seam~=0 or p.transition and p.transition~='off')
end
-- Only source stamps on an active seam can depend on another region.
-- Rows are subsequently checked in full by folio.slice, even if malformed
-- data here makes no request for a neighbour.
local function adjacent(area,rows,planes,check)
    local wanted,seen={},{}
    for i,row in ipairs(rows) do
        if check and i%64==0 then check() end
        if type(row)=='table' and depends(planes[row[1]]) and type(row[2])=='string'
            and #row[2]<=24 and not seen[row[2]] then
            seen[row[2]]=true
            local x,y=row[2]:match('^%d+:%d+:(%d+)x(%d+):')
            x,y=tonumber(x),tonumber(y)
            if x and y and parts.region(area.room,x,y)==area.id then
                for v=y-1,y+1 do for u=x-1,x+1 do
                    local id=parts.region(area.room,u,v)
                    if id and id~=area.id then wanted[id]=true end
                end end
            end
        end
    end
    return wanted
end
local function selected(view,area,halo,check)
    local index=view.head.index
    local center=index[area.id]
    if not center then return nil,'missing' end
    -- Retain at most the last 3 x 3 window. A cache hit still rereads
    -- the file and requires byte equality, never just an id or a checksum.
    local prior,window=view.window or {},{}
    local function fetch(id)
        local e=index[id]
        local bytes=expect(view.state,e)
        if not bytes then return end
        local old=prior[id]
        if old and bytes==old.bytes then
            window[id]=old
            return old.bytes,old.rows
        end
        if checksum(bytes,check)~=e.crc then return end
        local rows=reqscript(root..'stream').decode(bytes,check)
        if type(rows)~='table' or #rows>8*8*3*17 then return end
        window[id]={bytes=bytes,rows=rows}
        return bytes,rows
    end
    local raw,rows=fetch(area.id)
    if not raw then return nil,'invalid_backup' end
    local keys={area.id}
    local planes=view.catalog.project.stack
    if halo and planes then
        local wanted=adjacent(area,rows,planes,check)
        for y=area.y-8,area.y+8,8 do for x=area.x-8,area.x+8,8 do
            local id=parts.region(area.room,x,y)
            if wanted[id] and index[id] then keys[#keys+1]=id end
        end end
    end
    local pages={[area.id]=raw}
    if check then check('partition',1,#keys) end
    for i=2,#keys do
        local id=keys[i]
        local bytes=fetch(id)
        if not bytes then return nil,'invalid_backup' end
        pages[id]=bytes
        if check then check('partition',i,#keys) end
    end
    local doc=parts.slice(view.catalog,pages,area.id,check,rows,window)
    if not doc then return nil,'invalid_backup' end
    view.window=window
    area.seq,area.token,area.partial=view.head.seq,view.token,true
    area.pages,area.total=#keys,#view.catalog.parts
    return doc,pages
end
local function trim(list,owns)
    local out={}
    for _,v in ipairs(list) do if owns(v[1]) then out[#out+1]=v end end
    return out
end
local function isolate(doc,owns,halo,check)
    doc.tiles=trim(doc.tiles,owns)
    for _,p in ipairs(doc.stack or doc.layers or {}) do
        p.tiles=trim(p.tiles,owns)
        if p.mask then p.mask=trim(p.mask,owns) end
    end
    -- The original border used its neighbours. Rebuild only the flat
    -- copy after excluding them, keeping all plane and mask settings.
    if halo then
        local layers=reqscript(root..'layers')
        local planes=layers.open(doc)
        local flat=assert(layers.write({layers=planes,capacity=4096},{},check))
        doc.tiles=flat.tiles
    end
    return doc
end
local function region(path,previous,layout,id,halo,check,seq,recover,source,token)
    local area=parts.describe(id)
    if not area then return nil,'invalid_project' end
    local view,why=directory(path,previous,layout,check,seq,source,token)
    if not view then return nil,why end
    halo=recover or halo
    local doc,pages=selected(view,area,halo,check)
    if not doc then return nil,pages end
    local function owns(key)
        local room,x,y=key:match('^(%d+:%d+):(%d+)x(%d+):')
        return room==area.room and parts.region(room,tonumber(x),tonumber(y))==id
    end
    view.reader=view.reader or reqscript(root..'rebind').region_reader()
    local out,_,stats=view.reader(doc,layout,check,owns)
    if not out or not stats or stats.skipped~=0 or stats.remapped then return nil,'invalid_backup' end
    local result
    if recover then result=isolate(out,owns,area.pages>1,check)
    else
        area.tiles=trim(out.tiles,owns)
        result=area
    end
    -- Check the same page bytes again after any yields. Do not inspect
    -- another room's payloads or return a writable journal handle.
    for k,bytes in pairs(pages) do
        if expect(view.state,view.head.index[k])~=bytes then return nil,'project_changed' end
    end
    if not sameDirectory(view) then return nil,'project_changed' end
    return result
end
function open_region(path,previous,layout,id,halo,check,seq,source,token)
    return region(path,previous,layout,id,halo,check,seq,false,source,token)
end
function recover_region(path,previous,layout,id,check,seq,source,token)
    return region(path,previous,layout,id,false,check,seq,true,source,token)
end

-- A partial editor can acknowledge a later explicit save but must never
-- autosave its subset over a complete draft. The lock is private.
function track(path,previous,layout,check,allowStale)
    local s,headers=inspect(path,previous,layout,check)
    if not s then return nil,headers end
    s.latest=headers[1]
    if not s.latest and s.broken then return nil,'invalid_backup' end
    if s.latest and #s.latest.list>0 then
        local e=s.latest.index.base
        local raw=expect(s,e)
        if not raw or checksum(raw,check)~=e.crc then return nil,'invalid_backup' end
        -- Explicitly opening the saved project may bypass a different
        -- historical baseline, never a changed main file or a torn page.
        if not matchesBase(s,raw) and allowStale~=true then return nil,'project_changed' end
        if expect(s,e)~=raw then return nil,'project_changed' end
    end
    if not current(s) then return nil,'project_changed' end
    tracked[s]=true
    return s
end

local function publish(s,rows)
    if not current(s) or s.seq>=2147483647 then return nil,'project_changed' end
    local slot=s.latest and 3-s.latest.slot or 1
    local title=s.site..' '..tostring(s.seq+1)
    local raw=s.magic..' '..title..' '..checksum(title..'\n'..rows)..'\n'..rows
    if #raw>headLimit or not put(idx(s,slot),raw,s.magic..' '..s.site..' ',headLimit) then return nil,'write_failed' end
    s.head[slot]=raw
    s.latest=assert(header(s,slot))
    s.seq=s.latest.seq
    s.draft=nil
    return true
end
-- Mark a successful Ctrl-S. A previous recovery point may still have the
-- same base if the artist undid all changes before saving.
function saved(s,bytes)
    if type(bytes)~='string' or #bytes>limit then return nil,'invalid_project' end
    local old=s.base
    s.base=bytes
    local ok,why
    if s.seq>0 then ok,why=publish(s,'')
    elseif current(s) then ok=true
    else why='project_changed' end
    if not ok then s.base=old;return nil,why end
    s.verifiedBase=nil
    s.broken=nil
    tracked[s]=nil
    return true
end

-- Write only inactive page slots. No open file survives a yield. Recheck
-- both heads and the main file before publishing the inactive index last.
function store(s,doc,check)
    if s.broken then return nil,'invalid_backup' end
    if tracked[s] or doc.layout.anchor.site~=s.site or not current(s) then return nil,'project_changed' end
    local data,why=parts.split(doc,check)
    if not data then return nil,why end
    local prior=s.latest and s.latest.index or {}
    local busy,keys,rows={},{},{}
    for _,entry in pairs(prior) do busy[entry.id]=true end
    -- A verified, unchanged base already has a known checksum. Compare
    -- it directly with the disk twice, without making another large copy.
    local knownBase=prior.base and s.verifiedBase==s.base
    if knownBase then keys[1]='base'
    else data.base=s.base and 'Y'..s.base or 'N' end
    for k in pairs(data) do keys[#keys+1]=k end
    table.sort(keys)
    local stats={count=#keys,written=0,reused=0,bytes=0,changed={}}
    local nextID=5
    for i,k in ipairs(keys) do
        local bytes=data[k]
        local old=prior[k]
        local id,crc
        if k=='base' and knownBase then
            if not samePage(s,k,old.id) then return nil,'project_changed' end
            id,crc=old.id,old.crc
            stats.reused=stats.reused+1
        elseif old and old.len==#bytes and samePage(s,k,old.id,bytes) then
            -- Equality to the incoming edit does not prove that the old
            -- header describes the current bytes of a shared page.
            id,crc=old.id,checksum(bytes,check)
            if not s.indexed and crc~=old.crc then return nil,'project_changed' end
            stats.reused=stats.reused+1
        else
            if k=='base' then id=busy[1] and 2 or 1
            elseif k=='meta' then id=busy[3] and 4 or 3
            else
                while busy[nextID] do nextID=nextID+1 end
                id=nextID;nextID=nextID+1
            end
            if id>lastSlot or (id>=5 and #bytes>1048576) then return nil,'project_too_large' end
            crc=checksum(bytes,check)
            if not sameHeads(s) then return nil,'project_changed' end
            if not put(page(s,id),s.tag..k..'\n'..bytes,s.tag,limit+100) then return nil,'write_failed' end
            stats.bytes=stats.bytes+#bytes
            stats.written=stats.written+1
            stats.changed[k]=true
        end
        rows[i]=('%s %d %d %s\n'):format(k,id,bytes and #bytes or old.len,crc)
        if check then check('partition',i,#keys) end
    end
    -- No yields from the first final byte comparison through publication.
    -- A suspended writer could otherwise lose a page it already checked.
    local manifest=table.concat(rows)
    for key,num in manifest:gmatch('([%w%-]+) (%d+) %d+ %x+\n') do
        if not samePage(s,key,tonumber(num),data[key]) then
            return nil,'project_changed'
        end
    end
    local ok,err=publish(s,manifest)
    if not ok then return nil,err end
    s.verifiedBase=s.base
    stats.seq=s.seq
    return stats
end

-- Optional read index for the authoritative API 1 file. The caller may
-- supply just {layout=layout}; never index a mutable editor's layer data.
-- This uses a separate namespace, page tags and heads from autosave.
function index_saved(path,bytes,doc,check)
    if type(bytes)~='string' or type(path)~='string' then return nil,'invalid_project' end
    if #bytes>limit then return nil,'project_too_large' end
    local project=reqscript(root..'stream').decode(bytes,check,limit)
    if type(project)~='table' or type(project.layout)~='table' or type(project.layout.anchor)~='table' then
        return nil,'invalid_project'
    end
    local s,headers=inspect(path,bytes,type(doc)=='table' and doc.layout or project.layout,check,true)
    if not s then return nil,headers end
    if project.layout.anchor.site~=s.site then return nil,'invalid_project' end
    if s.broken then return nil,'invalid_backup' end
    s.latest=headers[1]
    return store(s,project,check)
end

