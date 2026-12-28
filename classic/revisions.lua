--@ module=true
-- Site-local project journal. The header is never read as a path or Lua.
-- Six checkpoints and two rotating drafts. A .bak from older editors is
-- readable without any conversion. The active .json stays API 1.
local json=require('json')
local rebind=reqscript('internal/anvilweave/ascii-v1/rebind')
local exists=dfhack.filesystem.exists
local limit=33554432
local function read(path,cap)
    if not exists(path) then return nil,'missing' end
    local f=io.open(path,'rb')
    if not f then return nil,'read_failed' end
    -- Bound the allocation by the actual snapshot, not the editor limit.
    local size=f:seek('end')
    if not size then f:close();return nil,'read_failed' end
    if size>cap then f:close();return nil,'project_too_large' end
    if f:seek('set',0)~=0 then f:close();return nil,'read_failed' end
    local data,err=f:read(size+1)
    if not f:close() or err or #(data or '')~=size then return nil,'read_failed' end
    return data or ''
end
local function matches(path,old,cap)
    local value,why=read(path,cap)
    return value==old and (value~=nil or why=='missing')
end
local function replace(path,old,bytes,keep,cap,spare)
    if not matches(path,old,cap) then return nil,'project_changed' end
    if old==bytes then return true end
    local tmp,bak=path..'.awtmp',keep or path..'.awprev'
    -- An interrupted earlier replacement stays untouched. Only a manual
    -- studio save may use the independent spare pair. Never rotate a
    -- damaged original out of its designated preservation slot.
    if spare and (exists(tmp) or old and exists(bak)) then
        tmp=path..'.retry.awtmp'
        if not keep then bak=path..'.retry.awprev' end
    end
    if exists(tmp) or old and exists(bak) then return nil,'backup_interrupted' end
    local f=io.open(tmp,'wb')
    if not f then return nil,'write_failed' end
    local ok=f:write(bytes)
    if not f:close() or not ok or read(tmp,cap)~=bytes then
        os.remove(tmp)
        return nil,'write_failed'
    end
    if not matches(path,old,cap) or old and exists(bak) then
        os.remove(tmp)
        return nil,'project_changed'
    end
    if old and not os.rename(path,bak) then os.remove(tmp);return nil,'backup_failed' end
    if exists(path) or not os.rename(tmp,path) then
        if old and not exists(path) then os.rename(bak,path) end
        os.remove(tmp)
        return nil,'save_failed'
    end
    if old and not keep and read(bak,cap)==old then os.remove(bak) end
    return true
end

-- Catch torn snapshots before decoding. A valid checksum alone never
-- grants access: the layout, ownership, layers and flat copy are checked too.
local function check(s,checkpoint)
    local a,b=1,0
    for offset=1,#s,16384 do
        if checkpoint then checkpoint() end
        for i=offset,math.min(offset+16383,#s) do
            a=(a+s:byte(i))%65521;b=(b+a)%65521
        end
    end
    return (b<<16)|a
end
local function pathFor(path,n)
    if n==0 then return path..'.bak' end
    return path..'.awb'..n
end
local function parse(path,slot)
    local name=pathFor(path,slot)
    if not exists(name) then return end
    local bad={slot=slot,broken=true,seq=0}
    local f=io.open(name,'rb')
    if not f then return bad end
    local head=(f:read(160) or ''):match('^([^\n]+)\n')
    local len=f:seek('end')
    f:close()
    if not head then return bad end
    local site,id,kind,layers,tiles,size,hash=head:match('^AWB1 (%x+) (%d+) (%l+) (%d+) (%d+) (%d+) (%d+)$')
    if not site or site~=path:match('aw%-studio%-(%x+)%.json$') then return bad end
    local i,n,k,bytes=tonumber(id),tonumber(layers),tonumber(tiles),tonumber(size)
    if not i or i<1 or i>2147483647 or n<1 or n>8 or k>4096 or bytes>limit or len~=#head+1+bytes
        or (kind~='save' and kind~='draft' and kind~='manual' and kind~='restore')
        or (slot>6)~=(kind=='draft') then return bad end
    return {slot=slot,seq=i,kind=kind,layers=n,tiles=k,head=head,hash=tonumber(hash)}
end
function list(path)
    local rows={}
    for i=1,8 do
        local item=parse(path,i)
        if item then rows[#rows+1]=item end
    end
    table.sort(rows,function(a,b)
        if a.seq~=b.seq then return a.seq>b.seq end
        return a.slot<b.slot
    end)
    local legacy,why=read(pathFor(path,0),limit)
    if legacy then rows[#rows+1]={slot=0,seq=0,kind='legacy',original=legacy}
    elseif why~='missing' then rows[#rows+1]={slot=0,seq=0,broken=true} end
    return rows
end
local function fetch(path,row,checkpoint)
    if type(row)~='table' or type(row.slot)~='number' or not math.tointeger(row.slot) or row.slot<0 or row.slot>8 then return nil,'invalid_backup' end
    local raw,why=read(pathFor(path,row.slot),row.slot==0 and limit or limit+160)
    if not raw then return nil,why end
    if row.slot==0 then
        if raw~=row.original then return nil,'backup_changed' end
        return raw,raw
    end
    local live=parse(path,row.slot)
    if row.broken or not live or not live.head or row.head~=live.head
        or raw:sub(1,#live.head+1)~=live.head..'\n' then return nil,'backup_changed' end
    local data=raw:sub(#live.head+2)
    if check(data,checkpoint)~=live.hash then return nil,'invalid_backup' end
    return data,raw
end
local function decode(data,checkpoint)
    if type(data)~='string' then return end
    local ok,doc
    if checkpoint and (dfhack.getDFPath or data:sub(1,1)=='{') then
        doc=reqscript('internal/anvilweave/ascii-v1/stream').decode(data,checkpoint,limit)
        ok=doc~=nil
    else ok,doc=pcall(json.decode,data) end
    if ok and type(doc)=='table' and type(doc.layout)=='table' and type(doc.layout.anchor)=='table' then return doc end
end
local function project(path,bytes,checkpoint)
    local doc=decode(bytes,checkpoint)
    if not doc or doc.format~='aw-fort-project-1' or type(doc.tiles)~='table' or #doc.tiles>4096
        or not doc.layout.anchor.site or doc.layout.anchor.site~=path:match('aw%-studio%-(%x+)%.json$')
        or (doc.stack~=nil and (type(doc.stack)~='table' or doc.layers~=nil or #doc.stack<1 or #doc.stack>8))
        or (doc.layers~=nil and (type(doc.layers)~='table' or #doc.layers~=3)) then return end
    if not rebind.validated_project(doc,checkpoint) then return end
    return doc
end
local function loadCopy(path,row,layout,checkpoint)
    local data,raw=fetch(path,row,checkpoint)
    if not data then return nil,raw end
    if checkpoint then checkpoint() end
    local doc=decode(data,checkpoint)
    if not doc or doc.layout.anchor.site~=path:match('aw%-studio%-(%x+)%.json$') then return nil,'invalid_backup' end
    if checkpoint then checkpoint() end
    local result,why,stats=rebind.migrate(doc,layout,#data,checkpoint,4096)
    if not result then return nil,why end
    if stats.skipped>0 then return nil,'backup_mismatch' end
    return result,data,raw
end
function open(path,row,layout,checkpoint)
    local result,data,raw=loadCopy(path,row,layout,checkpoint)
    if result and checkpoint and not matches(pathFor(path,row.slot),raw,limit+160) then return nil,'backup_changed' end
    return result,data
end

-- Compare the journal index again after yielding to avoid reusing an
-- occupied sequence number or replacing a record that just became newest.
local function sameHistory(path,rows)
    for _,row in ipairs(rows) do
        if row.slot~=0 then
            local now=parse(path,row.slot)
            if not now or now.head~=row.head then return false end
        end
    end
    local count=0
    for i=1,8 do if exists(pathFor(path,i)) then count=count+1 end end
    return count==#rows-((rows[#rows] or {}).slot==0 and 1 or 0)
end
local function prepare(path,bytes,kind,checkpoint)
    if type(bytes)~='string' or (kind~='save' and kind~='draft' and kind~='manual' and kind~='restore') then
        return nil,'invalid_project'
    end
    if #bytes>limit then return nil,'project_too_large' end
    local doc=project(path,bytes,checkpoint)
    local site=path:match('aw%-studio%-(%x+)%.json$')
    if not doc or not site or site~=doc.layout.anchor.site or type(doc.tiles)~='table' then return nil,'invalid_project' end
    local rows=list(path)
    local auto=kind=='draft'
    local first,last=auto and 7 or 1,auto and 8 or 6
    local seen,latest={},nil
    for _,r in ipairs(rows) do
        if r.slot>=first and r.slot<=last then
            seen[r.slot]=r
            if not latest and not r.broken then latest=r end
        end
    end
    if latest then
        local previous,raw=fetch(path,latest,checkpoint)
        if previous==bytes then
            return function()
                if not sameHistory(path,rows) or not matches(pathFor(path,latest.slot),raw,limit+160) then
                    return nil,'backup_changed'
                end
                return true,latest.seq
            end
        end
    end
    local seq=(rows[1] and rows[1].seq or 0)+1
    if seq>2147483647 then return nil,'backup_full' end
    local head=('AWB1 %s %d %s %d %d %d %d\n'):format(site,seq,kind,#(doc.stack or doc.layers or {1,2,3}),#doc.tiles,#bytes,check(bytes,checkpoint))
    local candidates={}
    for i=first,last do
        if not seen[i] then candidates[#candidates+1]={slot=i} end
    end
    for i=#rows,1,-1 do
        local r=rows[i]
        if not r.broken and seen[r.slot] and r~=latest then candidates[#candidates+1]=r end
    end
    for _,row in ipairs(candidates) do
        local content,old
        if row.seq then content,old=fetch(path,row,checkpoint) end
        local target=pathFor(path,row.slot)
        if (not row.seq or content) and not exists(target..'.awprev') and not exists(target..'.awtmp') then
            return function()
                if not sameHistory(path,rows) then return nil,'backup_changed' end
                local ok,why=replace(target,old,head..bytes,nil,limit+160)
                if not ok then return nil,why end
                return true,seq
            end
        end
    end
    return nil,'backup_full'
end
function record(path,bytes,kind,checkpoint)
    local write,why=prepare(path,bytes,kind,checkpoint)
    if not write then return nil,why end
    if checkpoint then checkpoint('commit') end
    return write()
end
-- Recognize a main-file swap interrupted between the two renames, or
-- the first save of a new project. Never infer intent from a stray .tmp
-- while the primary exists. The studio asks before using either version.
function interrupted(path,layout,checkpoint)
    if exists(path) then return end
    local prev=read(path..'.awprev',limit)
    local bak=read(path..'.bak',limit)
    if (exists(path..'.awprev') or exists(path..'.bak')) and (not prev or prev~=bak) then return end
    local bytes=read(path..'.awtmp',limit)
    local function validate(data)
        if not data then return end
        local doc=decode(data,checkpoint)
        if not doc or doc.layout.anchor.site~=path:match('aw%-studio%-(%x+)%.json$') then return end
        local out,_,stats=rebind.migrate(doc,layout,#data,checkpoint,4096)
        if out and stats and stats.skipped==0 then return out end
    end
    local candidate=validate(bytes)
    if not candidate then return end
    local prior=validate(prev)
    if prev and not prior then return end
    if exists(path) or not matches(path..'.awtmp',bytes,limit)
        or not matches(path..'.awprev',prev,limit) or not matches(path..'.bak',bak,limit) then return end
    return candidate,prior
end
function save(path,previous,bytes,damaged,checkpoint,spare,guard)
    if type(bytes)~='string' then return nil,'invalid_project' end
    if #bytes>limit then return nil,'project_too_large' end
    if not project(path,bytes,checkpoint) then return nil,'invalid_project' end
    if not matches(path,previous,limit) then return nil,'project_changed' end
    if previous==bytes then
        if guard and not guard() then return nil,'project_changed' end
        return true
    end
    local persist,bak,old
    if previous and not damaged then
        local why
        persist,why=prepare(path,previous,'save',checkpoint)
        if not persist then return nil,why end
        bak=pathFor(path,0)
        old,why=read(bak,limit)
        if not old and why~='missing' then return nil,why end
        if old and old~=previous and not project(path,old,checkpoint) then return nil,'foreign_file' end
    end
    -- No more yields between the first journal write and the main-file swap.
    if checkpoint then checkpoint('commit') end
    if not matches(path,previous,limit) then return nil,'project_changed' end
    if guard and not guard() then return nil,'project_changed' end
    if persist then
        if not matches(bak,old,limit) then return nil,'backup_changed' end
        local ok,why=persist()
        if not ok then return nil,why end
        ok,why=replace(bak,old,previous,nil,limit,spare)
        if not ok then return nil,why end
    end
    return replace(path,previous,bytes,damaged and path..'.damaged' or nil,limit,spare)
end

-- Read-only inspection. Both inputs are validated and rebound to the same
-- current geometry before any pixels or counts reach the UI. Source planes
-- are compared by stack position; the raster includes only visible output.
local function index(list)
    local values={}
    for _,p in ipairs(list or {}) do values[p[1]]=p[2] end
    return values
end
local function differences(a,b)
    local n=0
    for key,v in pairs(a) do if b[key]~=v then n=n+1 end end
    for key in pairs(b) do if a[key]==nil then n=n+1 end end
    return n
end
local defaults={blend='normal',locked=false,group_hidden=false,mask_disabled=false,
    mask_inverted=false,brightness=0,contrast=0,saturation=0,warmth=0,effect='none',
    strength=100,effects_disabled=false,clip=false,seam=0,rough=false,transition='off'}
local function settings(plane)
    local values={}
    for k,v in pairs(defaults) do values[k]=v end
    for k,v in pairs(plane or {}) do
        if k~='tiles' and k~='mask' then values[k]=v end
    end
    return values
end
local function stack(doc)
    if not doc then return {} end
    if doc.stack or doc.layers then return doc.stack or doc.layers end
    return {{visible=true,opacity=100,tiles=doc.tiles},
        {visible=true,opacity=100,tiles={}},{visible=true,opacity=100,tiles={}}}
end
-- Large rooms are split at fixed logical cell boundaries. Never upload
-- more than 256 patches per pane, even for completely disjoint revisions.
local function arrange(a,b,compare,checkpoint)
    local before,after=index(a and a.tiles),index(b and b.tiles)
    local r={pages={},added=0,removed=0,changed=0,source=0,target=0}
    local rooms={}
    local function add(k,v,w)
        local building,level,x,y,face=k:match('^(%d+):(%d+):(%d+)x(%d+):(%a+)$')
        x,y=tonumber(x),tonumber(y)
        local roof=face=='roof'
        local key=building..':'..level..(roof and ':r' or ':p')
        local room=rooms[key]
        if not room then
            room={id=tonumber(building)+1,level=tonumber(level)+1,roof=roof,
                x=x,y=y,right=x,bottom=y}
            rooms[key]=room
        end
        room.x,room.y=math.min(room.x,x),math.min(room.y,y)
        room.right,room.bottom=math.max(room.right,x),math.max(room.bottom,y)
        local kind
        if compare and v~=w then
            kind=not v and 'added' or not w and 'removed' or 'changed'
            r[kind]=r[kind]+1
        end
        if v then r.source=r.source+1 end
        if w then r.target=r.target+1 end
        room[#room+1]={x=x,y=y,a=v,b=w,kind=kind}
        if checkpoint and #room%32==0 then checkpoint() end
    end
    for k,v in pairs(before) do add(k,v,after[k]) end
    for k,w in pairs(after) do if not before[k] then add(k,nil,w) end end
    for _,room in pairs(rooms) do
        local width,height=room.right-room.x+1,room.bottom-room.y+1
        -- Favour a single view for short, wide galleries.
        local cols=math.min(width,math.max(24,256//height),56)
        local rows=math.min(256//cols,22)
        local segments={}
        for _,entry in ipairs(room) do
            local x=room.x+((entry.x-room.x)//cols)*cols
            local y=room.y+((entry.y-room.y)//rows)*rows
            local key=x..'/'..y
            local p=segments[key]
            if not p then
                p={id=room.id,level=room.level,roof=room.roof,x=x,y=y,
                    w=math.min(cols,room.right-x+1),h=math.min(rows,room.bottom-y+1),diff=0}
                segments[key]=p
                r.pages[#r.pages+1]=p
            end
            p[#p+1]=entry
            if entry.kind then p.diff=p.diff+1 end
        end
        if checkpoint then checkpoint() end
    end
    table.sort(r.pages,function(u,v)
        if u.diff~=v.diff then return u.diff>v.diff end
        if #u~=#v then return #u>#v end
        if u.id~=v.id then return u.id<v.id end
        if u.level~=v.level then return u.level<v.level end
        if u.roof~=v.roof then return not u.roof end
        if u.y~=v.y then return u.y<v.y end
        return u.x<v.x
    end)
    r.masks=compare and differences(index(a and a.mask),index(b and b.mask)) or 0
    r.params,r.setting={},1
    if compare then
        local l,u=settings(a),settings(b)
        for _,k in ipairs{'brightness','warmth','contrast','saturation','opacity','visible',
            'blend','effect','strength','effects_disabled','clip','seam','rough','transition',
            'locked','name','group','group_hidden','mask_inverted','mask_disabled'} do
            if l[k]~=u[k] then
                r.params[#r.params+1]={key=k,a=l[k],b=u[k]}
            end
        end
    end
    r.settings=#r.params
    r.different=compare and (not a or not b or r.added+r.removed+r.changed+r.masks+r.settings>0)
    r.nameA,r.nameB=a and a.name,b and b.name
    return r
end
local function review(path,left,right,layout,checkpoint)
    if not right or right.broken or (left and left.broken) then return nil,'invalid_backup' end
    local a,source
    if left then
        local first,err,actual=loadCopy(path,left,layout,checkpoint)
        if not first then return nil,err end
        a,source=first,actual
    end
    local b,reason,target=loadCopy(path,right,layout,checkpoint)
    if not b then return nil,reason end
    local compare=a~=nil
    local planesA,planesB=stack(a),stack(b)
    local view={layers={},plane=0,page=1,compare=compare,source=left and left.seq,
        target=right.seq,depthA=#planesA,depthB=#planesB,changedLayers=0}
    view.layers[0]=arrange(a and {tiles=a.tiles},{tiles=b.tiles},compare,checkpoint)
    for i=1,math.max(#planesA,#planesB) do
        local delta=arrange(planesA[i],planesB[i],compare,checkpoint)
        if delta.different then view.changedLayers=view.changedLayers+1 end
        view.layers[i]=delta
        if checkpoint then checkpoint() end
    end
    if compare then
        view.zones=differences(index(a.zones),index(b.zones))
        view.base=differences(a.base,b.base)
        view.brush=a.stamp~=b.stamp
    end
    -- A second editor can rotate a slot while the comparison is slicing.
    -- Never show a preview labelled with a stale selection.
    if not matches(pathFor(path,right.slot),target,limit+160) or
        left and not matches(pathFor(path,left.slot),source,limit+160) then return nil,'backup_changed' end
    return view
end
function inspect(e,name,a,checkpoint)
    if e.page~='backups' then return false end
    local v=e.inspection
    if name=='copyClose' then
        e.inspection=nil
        e.message='backup_hint'
    elseif name=='copyPage' then
        if v and a=='settings' then
            local layer=v.layers[v.plane]
            layer.setting=layer.setting%math.max(1,layer.settings)+1
        elseif v and (a==-1 or a==1) then
            v.page=(v.page-1+a)%math.max(1,#v.layers[v.plane].pages)+1
        end
    elseif name=='copyLayer' then
        if v and v.layers[a] then v.plane,v.page=a,1 end
    elseif name=='copyPin' or name=='copyView' then
        local row=e.copies[e.selected]
        if not row or row.broken then e.message='invalid_backup';return true end
        if name=='copyPin' then
            if e.copyBase==e.selected then e.copyBase=nil else e.copyBase=e.selected end
            e.message=e.copyBase and 'copy_pinned' or 'backup_hint'
        else
            local left=e.copyBase and e.copyBase~=e.selected and e.copies[e.copyBase] or nil
            local result,why=review(e.path,left,row,e.doc.layout,checkpoint)
            e.inspection=result
            e.message=why or 'copy_preview'
        end
    else return false end
    return true
end

