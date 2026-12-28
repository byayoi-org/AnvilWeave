--@ module=true
-- Full-screen Classic editor. Only a validated local project and a temporary
-- renderer channel are changed. No construction, zone or save writes.
local gui=require('gui')
local json=require('json')
local root='internal/anvilweave/ascii-v1/'
local brush=reqscript(root..'brush')
local map=reqscript('anvilweave-ascii')
local follow=reqscript(root..'follow')
local work=reqscript(root..'workbench')
local collection=reqscript(root..'collection')
local pigment=reqscript(root..'pigment')
local onsite=reqscript(root..'onsite')
local layers=reqscript(root..'layers')
local shelf=reqscript(root..'shelf')
local mosaic=reqscript(root..'mosaic')
local paintbox=reqscript(root..'paintbox')
local instance,language
-- Resolve the modules once. Their jobs and file handles remain per editor.
local canvas_module,journal_module
local function canvas()
    canvas_module=canvas_module or reqscript(root..'canvas')
    return canvas_module
end
local function journal()
    journal_module=journal_module or reqscript(root..'revisions')
    return journal_module
end
local function now() return dfhack and dfhack.getTickCount and dfhack.getTickCount() end
local maximum=32*1024*1024
local paint={
    {0xffdb77ff,COLOR_YELLOW},{0xe65c53ff,COLOR_LIGHTRED},{0x75dfffff,COLOR_LIGHTCYAN},
    {0x96d083ff,COLOR_LIGHTGREEN},{0xfff0daff,COLOR_WHITE},{0x30405cff,COLOR_BLUE},
    {0x986445ff,COLOR_BROWN},{0x262539ff,COLOR_DARKGREY},{0,COLOR_BLACK},
}
local function ink(n) return string.pack('>I4',paint[n][1]) end
local function initial()
    local out={}
    for y=0,11 do for x=0,7 do
        local edge=x==0 or x==7 or y==0 or y==11
        local d=math.abs(2*x-7)+math.abs(2*y-11)
        out[#out+1]=ink(edge and 8 or d<=4 and 5 or d<=8 and 1 or 6)
    end end
    return table.concat(out)
end
local function read(path)
    local f=io.open(path,'rb')
    if not f then return end
    local s=f:read(maximum+1)
    f:close()
    return s or ''
end
local function load_doc(path,layout,check,preview,priority,box)
    local prev=read(path)
    if not prev and read(path..'.bak') then return nil,'recover_backup' end
    local doc,why,stats
    if prev then
        if #prev>maximum then return nil,'project_too_large' end
        doc,why,stats=reqscript(root..'rebind').load_bytes(prev,layout,check,preview,priority,box)
        if not doc then return nil,why end
    else
        doc={format='aw-fort-project-1',layout=layout,tiles={},zones={},
            base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
    end
    return doc,prev,stats
end
-- Windows rename cannot overwrite a target. Keep the previous good project
-- as .bak and never overwrite a newer edit from another editor instance.
local function save(path,prev,bytes)
    if read(path)~=prev then return nil,'project_changed' end
    local tmp,bak=path..'.tmp',path..'.bak'
    local f=io.open(tmp,'wb')
    if not f then return nil,'write_failed' end
    local wrote=f:write(bytes)
    if not f:close() or not wrote then return nil,'write_failed' end
    if prev then
        if read(bak) then os.remove(bak) end
        if not os.rename(path,bak) then return nil,'backup_failed' end
    end
    if not os.rename(tmp,path) then
        if prev then os.rename(bak,path) end
        return nil,'save_failed'
    end
    return true
end

local function entries(m)
    local a={}
    for k,v in pairs(m) do a[#a+1]={k,v} end
    table.sort(a,function(x,y)return x[1]<y[1] end)
    return a
end
local function index(a)
    local r={}
    for _,p in ipairs(a) do r[p[1]]=p[2] end
    return r
end
local function clamp(x,n) return math.min(n-1,math.max(0,x)) end
local function slots(layout)
    local list={}
    for i,b in ipairs(layout.buildings) do
        for j,rows in ipairs(b.levels) do
            local x,y,w,h=b.width,b.height,0,0
            for k,line in ipairs(rows) do
                local l=line:find('[^.]')
                if l then
                    x,y=math.min(x,l-1),math.min(y,k-1)
                    w,h=math.max(w,#line:gsub('%.+$','')),k
                end
            end
            list[#list+1]={b=b,i=i,j=j,id=(i-1)..':'..(j-1),rows=rows,
                x=x,y=y,w=w-x,h=h-y,u=b.x+x,v=b.y+y,z=b.z+j-1,
                use=b.uses and b.uses[j] or 'Unknown'}
        end
    end
    return list
end
local function char(s,x,y)
    local r=s.rows[y+s.y+1]
    return r and r:sub(x+s.x+1,x+s.x+1) or '.'
end
local function coord(x,y) return y*128+x end
local function shared(s,list)
    local occupied={}
    for _,p in ipairs(list) do
        if p.z==s.z and work.earlier(p,s) then
            local a,b=p.u-s.u,p.v-s.v
            for y=math.max(0,b),math.min(s.h-1,b+p.h-1) do
                for x=math.max(0,a),math.min(s.w-1,a+p.w-1) do
                    if char(p,x-a,y-b)=='#' then occupied[coord(x,y)]=true end
                end
            end
        end
    end
    return occupied
end
local Studio=defclass(nil,gui.ZScreen)
Studio.ATTRS{focus_path='anvilweave/studio',force_pause=true,defocusable=false,
    pass_mouse_clicks=false,pass_pause=false}
function Studio:select(n)
    self.message="ready"
    self.n=(n-1)%#self.list+1
    self.s=self.list[self.n]
    self.shared=shared(self.s,self.list)
    self.x,self.y=0,0
end
function Studio:step()
    local layout,why,status=self.waitLayout
    if not layout then
        layout,why,status=self.job:step()
        self.status=status
    end
    -- Let the scanner and the file reader share the same frames. A command
    -- started earlier can hand its unfinished job to this screen.
    local r=self.readAhead
    if r and r.co then
        r:step(math.min(self.frameBudget or 2,layout and 4 or 2))
        if r.co and layout then self.waitLayout=layout;return end
    end
    if why=='pending' then return end
    self.job,self.waitLayout=nil,nil
    if not layout or not layout.anchor then self.error=why or 'no_site_anchor';return end
    self.path=dfhack.getDFPath()..'/dfhack-config/aw-studio-'..layout.anchor.site..'.json'
    if self.sliced then
        if r and r.path~=self.path then reqscript(root..'prefetch').clear() end
        self:startTask('open',function(check) self:loadProject(layout,check) end,true)
    else self:loadProject(layout) end
end
function Studio:loadProject(layout,check)
    -- Keep a small room sample, with no interaction until the entire
    -- document, site and composite have been verified.
    local p={cells={},count=0,pages=0}
    local function reveal(key,art,n,total)
        local id,x,y,face=key:match('^(%d+:%d+):(%d+)x(%d+):(%a+)$')
        x,y=tonumber(x),tonumber(y)
        local group=id..(face=='roof' and 'r' or 'p')
        if p.id~=group then
            p.id,p.x,p.y,p.cells=group,x,y,{}
            p.room=tonumber(id:match('^%d+'))+1
            p.roof=face=='roof'
        end
        local i,j=x-p.x,y-p.y
        if i>=0 and j>=0 and i<30 and j<6 then
            p.cells[#p.cells+1]={i,j,art}
        end
        p.count=p.count+1
        if #p.cells>=4 and (p.count==8 or p.count%48==0) and n<total then
            self.openPreview=p
            p.pages=p.pages+1
            check('preview',n,total)
        end
    end
    local a=layout.anchor
    local salt=reqscript(root..'ward').tag_source()
    assert(salt and reqscript(root..'ward').pin(0,0,0,salt)==a.site,'stale_scan')
    self.origin={x=(a.x-salt)%4096,y=(a.y-(salt>>12))%4096,z=(a.z-(salt>>24))%4096}

    if self.sliced and map.studioViewport then
        self.priorityView=map.studioViewport(self)
        self.priorityRoom,self.priorityBox=canvas().visibleRoom(layout,self.origin,self.priorityView)
    end
    if self.regionFirst then
        self.prev=read(self.path)
        reqscript(root..'regional').browse(self,layout,true,nil,check)
        return
    end
    local doc,prev,stats=load_doc(self.path,layout,check,check and reveal,self.priorityRoom,self.priorityBox)
    if self.sliced and (prev=='recover_backup' or not prev) and self.path:match('aw%-studio%-%x+%.json$')
            and dfhack.filesystem.exists(self.path..'.awtmp') then
        local draft,prior=journal().interrupted(self.path,layout,check)
        if draft and (prior or doc) then
            self.swapDraft,self.resumeDraft=true,draft
            doc,prev=prior or doc,nil
        end
    end
    self.openPreview=nil
    if stats then stats.previews=p.pages end
    if not doc then
        local rows=journal().list(self.path)
        local bad=read(self.path)
        if #rows==0 or bad and #bad>maximum then self.error=prev;return end
        self.recovery,self.copies,self.page,self.message=true,rows,'backups','need_recovery'
        doc={format='aw-fort-project-1',layout=layout,tiles={},zones={},
            base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
        self.damaged,self.prev=bad~=nil,bad
        prev=bad
    end
    if self.sliced and not self.recovery and self.path:match('aw%-studio%-%x+%.json$') then
        self.vault,self.saveIssue=reqscript(root..'vault').open(self.path,prev,layout,self.priorityRoom,check)
        if self.vault then
            self.resumeDraft=self.resumeDraft or self.vault.draft
            if self.vault.broken then self.saveIssue,self.protectDraft='invalid_backup',true end
        end
    end
    self:installProject(layout,doc,prev,stats)
end
-- Never turn a partial document into a save target. Open the authoritative
-- baseline only when the artist explicitly leaves quick inspection.
function Studio:openBaseline(r,check)
    if dfhack.filesystem.exists(self.path..'.awtmp') then return nil,'backup_interrupted' end
    local doc,prev,stats=load_doc(self.path,r.layout,check)
    if not doc then return nil,prev end
    if prev~=self.prev then return nil,'project_changed' end
    -- Undo covers only the selected region. Do not silently discard other
    -- rooms during baseline migration before that transaction starts.
    if stats and stats.skipped>0 then return nil,'backup_mismatch' end
    local v,why=reqscript(root..'vault').track(self.path,prev,r.layout,check,r.src=='saved')
    if not v or not r.src and v.seq~=r.list.seq then return nil,why or 'project_changed' end
    return {doc=doc,prev=prev,stats=stats,vault=v}
end
function Studio:installProject(layout,doc,prev,stats,planes)
    self.doc,self.prev=doc,prev
    self.zones=index(doc.zones)
    self.layers,self.layer=planes or layers.open(doc,self.sliced),1
    if self.sliced then layers.activate(self.layers[1]) end
    if self.sliced then canvas().prime(self,doc) end
    self.tiles=self.layers[1].tiles
    self.stamp=doc.stamp and brush.pixels(doc.stamp) or initial()
    self.history,self.color,self.tool={},2,'Paint'
    self.list=slots(layout)
    self.byId={}
    for _,room in ipairs(self.list) do self.byId[room.id]=room end
    self:select(1)
    self.message=self.recovery and 'need_recovery' or stats and 'restored' or 'ready'
    self.detail=stats
    if self.page=='map' then self.message='pickmap';self.detail=nil end
    self.future,self.roof,self.file={},false,1
    self.count=0
    for _ in pairs(self.tiles) do self.count=self.count+1 end
    if self.page=='direct' then self.message='direct' end
end
function Studio:project(check)
    local d=self.doc
    d.zones,d.stamp=entries(self.zones),brush.encode(self.stamp)
    return assert(layers.write(self,d,check,self.complete and not self.drag and self.artCache or nil))
end
local function size(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end
local function compact(v) return json.encode(v,{pretty=false}) end
local stream_module
local function encodeProject(doc,check)
    if check and doc.format=='aw-fort-project-1' and doc.tiles then
        local rows=#doc.tiles
        for _,p in ipairs(doc.stack or doc.layers or {}) do
            rows=rows+#p.tiles+(p.mask and #p.mask or 0)
        end
        -- The editor is the only producer here. Never rebuild imported
        -- documents or journal bytes when comparing a saved revision.
        if rows>2048 then
            stream_module=stream_module or reqscript(root..'stream')
            return stream_module.encode_project(doc,compact,check)
        end
    end
    return compact(doc)
end
function Studio:apply(check)
    local doc=self:project(check)
    local text,png=brush.compile(doc,check)
    if not text then self.message=png;return end
    local bytes=encodeProject(doc,check)
    if #bytes>maximum then self.message='project_too_large';return end
    local v=self.vault and reqscript(root..'vault')
    local function guard() return v.unchanged(self.vault) end
    local ok,why=journal().save(self.path,self.prev,bytes,self.damaged,check,self.sliced,v and guard)
    if not ok then self.message=why;return end
    self.prev,self.damaged,self.changedAt=bytes,nil,nil
    if self.scribe then self.scribe:cancel();self.scribe=nil end
    local warning=v and not v.saved(self.vault,bytes)
    if warning then
        -- Ctrl-S has committed. A failure to retire the previous draft
        -- cannot roll back that save or silently reuse a stale handle.
        self.vault,self.protectDraft,self.saveIssue=nil,true,'write_failed'
    end
    self.lastSave=nil
    local live,reason=map.packs().preview(text,png)
    if not live then self.message='preview_failed';self.detail=reason;return end
    local started,err=follow.start(doc)
    if not started then self.message='watch_failed';self.detail=err;return end
    if warning then self.message='saved_draft_warning';return end
    self:dismiss()
end

-- Only immutable artwork is reused. Cursor, HUD mask, viewport and live
-- strokes are always evaluated again. Undo swaps invalidate both indexes.
function Studio:dirty(rows)
    self.mapIndex,self.inkCount=nil,rows and rows.inkCount
    if self.sliced then canvas().refresh(self,rows) else self.artCache=nil end
    if self.scribe then self.scribe:cancel();self.scribe=nil end
    self.changedAt=now()
    self.draftDue=self.changedAt
    self.lastSave=nil
    self.report,self.packFile=nil,nil
end
-- Remember the transient composite until another stroke changes its input.
-- Over budget use the last complete tile, never an unmasked top layer.
function Studio:markStroke(d,k)
    if self.sliced then canvas().touch(d,k,self.layers[self.layer]) end
end
function Studio:previewArt(k)
    if not k then return end
    if self.sliced and self.artCache then
        local d=self.drag
        if d and (d.old[k] or d.affected and d.affected[k]) then
            d.preview=d.preview or {}
            if d.preview[k]==nil then
                local clock=map.studioClockUs and map.studioClockUs()
                if clock and self.liveUntil and clock>=self.liveUntil then return self.artCache[k] or nil end
                d.preview[k]=layers.composite(self,k) or false
            end
            return d.preview[k] or nil
        end
        return self.artCache[k] or nil
    end
    if self.drag then return layers.composite(self,k) end
    local cache=self.artCache
    if not cache then cache={};self.artCache=cache end
    if cache[k]==nil then cache[k]=layers.composite(self,k) or false end
    return cache[k] or nil
end
function Studio:usedSpace()
    if self.drag then return self.drag.used or layers.count(self) end
    if not self.inkCount then self.inkCount=layers.count(self) end
    return self.inkCount
end

-- Cap retained artwork as well as stroke count. A layer property
-- change shares its maps and costs one step, not eight full planes.
local function pushHistory(e,stack,rows)
    local weight=#rows
    for _,row in ipairs(rows) do
        if row[1]==e and row[2]=='layers' then
            local kept={}
            for _,p in ipairs(e.layers) do
                kept[p.tiles]=true
                if p.mask then kept[p.mask]=true end
            end
            for _,p in ipairs(row[3]) do
                if not kept[p.tiles] then weight=weight+size(p.tiles) end
                if p.mask and not kept[p.mask] then weight=weight+layers.maskCount(p) end
            end
        end
    end
    rows.weight=weight
    stack[#stack+1]=rows
    for i=#stack-1,1,-1 do
        weight=weight+(stack[i].weight or #stack[i])
        if weight>24576 or #stack-i>=64 then
            for _=1,i do table.remove(stack,1) end
            break
        end
    end
end
function Studio:remember(rows,message,n)
    if rows and #rows>0 then
        self:dirty(rows)
        pushHistory(self,self.history,rows)
        self.future={}
    end
    self.message,self.detail=message or 'ready',n
end
function Studio:change(rows,msg,n)
    local undo,err=work.apply(self,rows)
    self:remember(undo,err or msg,err and '' or n)
end
function Studio:finish()
    if not self.drag then return end
    local undo,msg,n=work.finish(self)
    self.gate=nil
    self:remember(undo,msg,n)
end
function Studio:activate(i)
    self.layer=i
    if self.sliced then layers.activate(self.layers[i]) end
    self.tiles=self.layers[i].tiles
    self.count=size(self.tiles)
end
function Studio:stackEdit(op,value)
    local result,n=layers.edit(self,op,value)
    if not result then self.message=n;return end
    local undo=assert(work.apply(self,{{self,'layers',result}}))
    undo.selection=self.layer
    self:remember(undo,'layer')
    self:activate(n)
    self.rename=nil
end
function Studio:restore(redo)
    local a,b=self.history,self.future
    if redo then a,b=b,a end
    local entries=table.remove(a)
    if not entries then self.message='unchanged';return end
    local inverse=assert(work.apply(self,entries))
    if entries.selection then
        inverse.selection=self.layer
        self:activate(entries.selection)
    else self.count=size(self.tiles) end
    self:dirty(inverse)
    pushHistory(self,b,inverse)
    if not self.motif and self.tool=='Pave' or self.tool=='Edge8' and not mosaic.edges8(self)
        or self.tool=='Edge' and self.motif and (self.motif.w~=4 or self.motif.h~=4) then self.tool='Paint' end
    self.message=redo and 'redo' or 'undo'
end
local function locked(e)
    local layer=e.layers[e.layer]
    if layer.locked then e.message="locked_layer";return true end
    if layer.group_hidden or not layer.visible or layer.opacity==0 then e.message='hidden_layer';return true end
end
local function drop(self,kind,x,y,px,py)
    local raw=self.stamp
    if kind=='tile' then
        local k=work.lookup(self,x,y)
        local art=layers.composite(self,k)
        if not art then self.message='pick_tile';return end
        raw=brush.pixels(art)
        x,y=px or 4,py or 6
    end
    local i=(8*y+x)*4
    self.custom=raw:sub(i+1,i+4)
    self.color,self.tool=0,'Paint'
    self.message,self.detail='sampled',('#%08X'):format((string.unpack('>I4',self.custom)))
end
function Studio:press(kind,x,y,erase,px,py)
    self:finish()
    if not erase and self.tool=='Drop' then drop(self,kind,x,y,px,py);return end
    if kind=='dot' and self.motif then self.message='multi';return end
    if kind=='dot' then self.tool='Paint' end
    if kind=='tile' and locked(self) then return end
    if kind=='tile' and self.tool=='Replace' and not erase then
        if self.motif then self.message='multi';return end
        local k=work.lookup(self,x,y)
        if not k or not self.tiles[k] then self.message='pick_tile';return end
        local target=brush.encode(self.stamp)
        if self.tiles[k]==target then self.message='unchanged';return end
        self.replaceKey,self.whole,self.page=k,false,'replace'
        self.message='review'
        return
    end
    if kind=='tile' and self.tool=='Pick' and not erase then
        local raw=self.tiles[work.lookup(self,x,y)]
        if not raw then self.message='pick_tile';return end
        self:change({{self,'stamp',brush.pixels(raw)},{self,'motif',nil}},'brush')
        self.tool='Paint'
        return
    end
    self.pen=self.color==0 and self.custom or ink(self.color)
    self.ink=brush.encode(self.stamp)
    if self.sliced and not erase and kind=='tile' and self.tool=='Fill' and (self.motif or self.capacity==2048 or self.capacity==4096) then
        self:startTask('fill',function(check)
            local rows,why=work.begin(self,kind,x,y,false,check)
            if why then self.message=why
            elseif rows then self:change(rows,'painted',#rows) end
        end)
        return
    end
    local rows,why=work.begin(self,kind,x,y,erase)
    if why then self.message=why
    elseif rows then self:change(rows,'painted',#rows) end
end
local function import_png(screen)
    local f=io.open(dfhack.getDFPath()..'/dfhack-config/aw-brush.png','rb')
    if not f then return nil,'png_missing' end
    local bytes=f:read(maximum+1)
    f:close()
    if not bytes then return nil,'invalid_png' end
    return map.importStudioPNG(screen,bytes)
end
local function library(self,op)
    local current=self.file
    local confirm=self.confirm==op
    self.confirm=nil
    if op=='remove' and not confirm then self.confirm=op;self.message='confirm_remove';return end
    local ok,err,summary
    if op=='remove' then ok,err=collection.remove(current)
    elseif op=='load' then
        if locked(self) then return end
        ok,err,summary=collection.apply(self:project(),current,self.capacity)
        if ok then
            local rows={{self,'zones',index(ok.zones)}}
            local active={}
            for _,l in ipairs(self.layers) do
                for key in pairs(l.tiles) do active[key]=true end
                for key in pairs(l.mask or {}) do active[key]=true end
            end
            for _,entry in ipairs(ok.tiles) do
                local k=entry[1]
                if not active[k] then rows[#rows+1]={self.tiles,k,entry[2]}
                elseif not layers.composite(self,k) then
                    summary.tiles=summary.tiles-1
                    summary.skipped=summary.skipped+1
                end
            end
            self:change(rows,'loaded')
            if self.message~='loaded' then return end
            self.summary=summary
            self.page='paint'
            return
        end
    else ok,err=collection[op](self:project(),current,confirm) end
    self.files=collection.list()
    if err=='exists' then self.confirm=op;self.message='confirm_replace'
    elseif not ok then self.message=err or 'write_failed'
    else self.message=op=='remove' and 'deleted' or 'output';self.detail=type(ok)=='string' and ok or '' end
end
function Studio:replacements()
    return work.matching(self,self.replaceKey,brush.encode(self.stamp),self.whole)
end
local function favorites(e)
    if e.starPath then return end
    e.starPath=dfhack.getDFPath()..'/dfhack-config/aw-brush-favorites.json'
    local data=read(e.starPath)
    if data then
        if #data>512*1024 then return end
        local ok,doc=pcall(json.decode,data)
        if not ok then return end
        e.stars=shelf.favorites(doc)
    elseif not (dfhack.filesystem.exists(e.starPath) or read(e.starPath..'.bak')) then
        e.stars=shelf.favorites{format='aw-brush-favorites-1',items={}}
    end
    e.starBytes=data
end
local function browse(e,n,filter,id,saved)
    favorites(e)
    local result,why=shelf.page(e,n,filter,id,e.query,e.stars,saved)
    if result then e.shelf=result;e.page='shelf' end
    e.message=why or (saved and 'favorites' or id and 'import_pack' or 'shelf')
    if not why and id then e.detail=id end
end
local function star(e,i)
    local p=e.shelf
    local nextDoc,code=shelf.toggle(e,e.stars,p,i)
    if not nextDoc then e.message=code;return end
    local data=json.encode(nextDoc,{pretty=false})
    local ok,err=save(e.starPath,e.starBytes,data)
    if not ok then e.message=err;return end
    e.stars,e.starBytes=shelf.favorites(nextDoc),data
    browse(e,p.page,p.category,p.pack,p.saved)
    e.message=code
end
local function invalidate(e)
    e.packFile,e.report=nil,nil
    e.message='check_pack'
end
local function refreshCover(e)
    local raw,err=collection.cover_preview(e:project(),e.meta)
    e.coverTiles=paintbox.preview(raw)
    e.message=e.coverTiles and 'cover_hint' or err or 'invalid_cover'
end
local function colorize(e)
    local o=e.recipe
    local m,err=paintbox.generate(o)
    e.sample=m
    e.message=m and 'recipe_hint' or err
end
local function setInk(e,a)
    if locked(e) then return end
    if e.layers[e.layer].mask_disabled then e.message='mask_disabled';return end
    if a=='alpha' or a=='luma' then
        if e.motif then e.message='multi';return end
        if a=='alpha' then e.maskInk=e.stamp
        else
            local row={}
            for i=1,384,4 do
                local r,g,b,v=e.stamp:byte(i,i+3)
                row[#row+1]=string.char(((54*r+183*g+19*b)*v+32640)//65280)
            end
            e.maskInk=table.concat(row)
        end
    else e.maskInk=a end
    e.maskSource=a
    e.tool,e.message,e.page='Mask','Mask','paint'
end
local function saveBrush(e,m)
    local path,err=collection.save_brush(paintbox.png(m),m.w..'x'..m.h)
    e.message,e.detail=path and 'brush_saved' or err,path
end
local function useBrush(e,m,op)
    e:change({{e,'stamp',brush.pixels(m[1])},{e,'motif',#m>1 and m or nil},{e,'brushPose',nil}},op)
    e.tool,e.page=op,'paint'
end
local layerKnobs={brightness=true,contrast=true,saturation=true,warmth=true,strength=true}
local paramLimits={bias={0,-100,100},opacity={100,0,100},contrast={100,0,200},variation={65,0,100}}
local function recipePage(e,page)
    e.page=page
    colorize(e)
    if e.sample and page=='params' then e.message='param_hint' end
end
local function listPresets(e)
    e.swatches=paintbox.presets()
    for _,slot in ipairs(e.swatches) do
        if slot.recipe then slot.thumb=paintbox.generate(slot.recipe) end
    end
end
-- A continuation retains the inputs captured by the button click. The
-- window accepts only Cancel while a version operation is suspended.
local function versionCall(e,op,...)
    if not e.sliced then return collection[op](...) end
    return coroutine.yield(assert(collection.begin_job(op,...)))
end
local function listVersions(e)
    e.versions,e.historyError=versionCall(e,'history',e.meta.id)
    e.page,e.versionPage,e.previous,e.comparison='history',1,nil,nil
    e.message=e.historyError or (#e.versions==0 and 'no_history' or 'history_hint')
end
local function selectVersions(e,a,b)
    local report,why=versionCall(e,'compare',e.meta.id,math.min(a,b),math.max(a,b))
    if not report then e.message=why;return end
    e.comparison,e.page,e.message=report,'compare','compare_hint'
end
local function advanced(e,name,a)
    local layer=e.layers[e.layer]
    if name=='effects' then
        e.page,e.showRaw,e.message='effects',false,'effect_hint'
    elseif name=='original' then e.showRaw=not e.showRaw
    elseif e.page=='effects' and layerKnobs[name] then
        local power=name=='strength'
        e:stackEdit(name,math.max(power and 0 or -100,math.min(100,(layer[name] or (power and 100 or 0))+a)))
    elseif name=='effect' or name=='transition' or name=='seam' or name=='effects_reset' then e:stackEdit(name,a)
    elseif name=='clip' or name=='rough' then e:stackEdit(name,not layer[name])
    elseif name=='effects_enabled' then e:stackEdit(name,layer.effects_disabled==true)
    elseif name=='params' then recipePage(e,'params')
    elseif name=='expandArt' then
        local o=e.recipe
        if not e.stamp:gsub('...(.)','%1'):find('[^%z]') then
            e.message='empty_source';return true
        end
        o.source,o.style,o.size,o.stencil=e.stamp,'extend',math.max(3,o.size),nil
        recipePage(e,'params')
    elseif name=='aperiodic' and e.recipe.style=='extend' then
        e.recipe.aperiodic=not e.recipe.aperiodic or nil
        recipePage(e,'params')
    elseif name=='defaults' then
        e.recipe.aperiodic=nil
        for k in pairs(paramLimits) do e.recipe[k]=nil end
        e.recipe.seed=0
        recipePage(e,'params')
    elseif name=='presetName' then
        e.typing,e.draft,e.replaceInput='preset',e.presetName or '',true
    elseif name=='presets' then
        listPresets(e)
        e.page,e.message,e.presetIndex,e.presetName='presets','preset_hint',nil,''
    elseif name=='choosePreset' then
        e.presetIndex=a
        local row=e.swatches[a]
        e.message=row.error or (row.recipe and 'preset_occupied' or 'preset_hint')
    elseif name=='writePreset' or name=='readPreset' or name=='removePreset' then
        local i=e.presetIndex
        if not i then e.message='pick_preset';return true end
        local slot=e.swatches[i]
        if name=='readPreset' then
            local recipe,why=paintbox.recipe(slot)
            if not recipe then e.message=why;return true end
            e.recipe=recipe
            recipePage(e,'params')
            return true
        end
        local ok,why
        if name=='removePreset' then
            if e.confirm~=name then e.confirm,e.message=name,'preset_confirm';return true end
            e.confirm=nil
            ok,why=paintbox.remove_preset(slot)
        else ok,why=paintbox.save_preset(i,e.recipe,e.presetName) end
        listPresets(e)
        e.message=not ok and why or (name=='writePreset' and 'preset_saved' or 'preset_removed')
    elseif name:sub(1,4)=='adj_' and paramLimits[name:sub(5)] then
        local key=name:sub(5)
        local limit=paramLimits[key]
        e.recipe[key]=math.min(limit[3],math.max(limit[2],(e.recipe[key] or limit[1])+a))
        recipePage(e,'params')
    elseif name=='selectVersion' then
        if e.previous and e.previous~=a then selectVersions(e,e.previous,a)
        else e.previous=e.previous~=a and a or nil;e.message='second_version' end
    elseif name=='compare' then
        selectVersions(e,e.versions[1].numeric,e.versions[2].numeric)
    elseif name=='deltas' then
        local files,why=versionCall(e,'delta_list',e.meta.id)
        if not files then e.message=why;return true end
        e.page,e.deltaFiles,e.deltaPage='deltas',files,1
        e.message=#files==0 and 'no_deltas' or 'delta_hint'
    elseif name=='deltaPage' then e.deltaPage=a
    elseif name=='exportDelta' or name=='applyDelta' or name=='rollback' then
        local file,why
        if name=='rollback' then
            if e.confirm~=name then e.confirm,e.message=name,'rollback_confirm';return true end
            e.confirm=nil
            file,why=versionCall(e,'rollback',e.comparison)
            if file then
                e.meta.update=nil;invalidate(e);e.committed=e.sliced;listVersions(e)
            end
        elseif name=='exportDelta' then file,why=versionCall(e,'export_delta',e.comparison)
        else
            file,why=versionCall(e,'apply_delta',e.meta.id,a or e.comparison.delta)
            if file then invalidate(e) end
        end
        e.message,e.detail=file and (name..'_ok') or why,file
    else return false end
    return true
end

local function studioAction(e,name,a)
    if name=='masks' then e.page,e.message='masks','Mask'
    elseif name=='maskInk' then setInk(e,a)
    elseif name=='maskToggle' then e:stackEdit('mask_enabled',e.layers[e.layer].mask_disabled==true)
    elseif name=='maskInvert' then e:stackEdit('mask_invert')
    elseif name=='maskClear' then
        if not e.confirm then e.confirm,e.message=name,'clear_mask';return true end
        e.confirm=nil;e:stackEdit('mask_clear')
    elseif name=='mix' then
        e.page='mix'
        e.recipe=e.recipe or {first=ink(1),last=ink(6),style='south',size=1,density=2,seed=0}
        colorize(e)
    elseif name=='first' or name=='last' or name=='style' or name=='density' or name=='size'
        or name=='variant' or name=='stencil' or name=='swap' then
        local o=e.recipe
        if name=='first' or name=='last' then o[name]=a==0 and e.custom or ink(a)
        elseif name=='style' then o.style,o.source,o.aperiodic=a,nil,nil
        elseif name=='swap' then o.first,o.last=o.last,o.first
        elseif name=='variant' then o.seed=(o.seed+a)%256
        elseif name=='stencil' then o.stencil=not o.stencil and e.stamp or nil
        else o[name]=a end
        if o.style=='extend' then o.size=math.max(2,o.size) end
        recipePage(e,e.page)
    elseif name=='useMix' then if e.sample then useBrush(e,e.sample,e.sample.aperiodic and 'Pave' or 'Paint') end
    elseif name=='saveMix' then if e.sample then saveBrush(e,e.sample) end
    elseif name=='join' then
        local set,why=mosaic.edges8(e)
        if not set then e.message=why;return true end
        e.joints,e.page,e.message=set,'join','edge_hint'
    elseif name=='saveEdges' then saveBrush(e,e.joints.atlas)
    elseif name=='useEdges' then useBrush(e,e.joints.atlas,'Edge8')
    elseif name=='cover' then
        e.page='cover'
        e.meta.cover=e.meta.cover or {}
        refreshCover(e)
    elseif name=='coverTheme' or name=='coverZoom' or name=='coverArt' or name=='coverFrame' or name=='coverCenter' then
        local cover=e.meta.cover
        if name=='coverTheme' then cover.theme=a
        elseif name=='coverCenter' then cover.center=not cover.center
        elseif name=='coverFrame' then cover.frame=cover.frame==false
        elseif name=='coverZoom' then cover.zoom=a
        elseif a=='current' then cover.stamp=e.stamp
        else cover.stamp=nil end
        invalidate(e);refreshCover(e)
    elseif name=='history' then listVersions(e)
    elseif name=='versionPage' then e.versionPage=a
    elseif name=='upgrade' then
        local meta,err=versionCall(e,'upgrade',e.meta.id,a)
        if not meta then e.message=err;return true end
        meta.cover,meta.managed=e.meta.cover,true
        e.meta,e.page=meta,'maker'
        invalidate(e);e.message='upgrade_ready'
    else return false end
    return true
end

local function checkPack(e,export)
    local file,report
    if export then
        if not e.report or not e.report.ready then e.message='check_pack';return end
        file,report=versionCall(e,'publish_zip',e:project(),e.meta)
    else report=versionCall(e,'preflight',e:project(),e.meta) end
    e.report,e.packFile=report,file
    e.message=file and 'pack_created' or report.ready and 'pack_ready' or 'check_failed'
    e.detail=file or report.issue
end
local function done(e,commit)
    local field=e.typing
    if not field then return end
    local v=e.draft
    e.typing,e.draft,e.replaceInput=nil,nil,nil
    if not commit then return end
    if field=='search' then
        local p=e.shelf
        e.query=v
        browse(e,1,p.category,p.pack,p.saved)
    elseif field=='preset' then e.presetName=v
    elseif v~=e.meta[field] then
        if field=='id' then e.meta.update=nil end
        e.meta[field]=v;invalidate(e)
    end
end
local function typeField(e,a)
    e.typing=a
    e.draft=a=='search' and (e.query or '') or e.meta[a]
    e.replaceInput=true
end
local function snapshot(e,kind,check)
    local bytes=encodeProject(e:project(check),check)
    return journal().record(e.path,bytes,kind,check)
end
local copyActions={copyView=true,copyClose=true,copyPage=true,copyPin=true,copyLayer=true}
local function backupAction(e,name,a,check)
    if copyActions[name] then return journal().inspect(e,name,a,check) end
    if name~='copyRow' then e.copyBase,e.inspection=nil,nil end
    if name=='backups' or name=='checkpoint' then
        local ok,why
        if name=='checkpoint' then ok,why=snapshot(e,'manual',check) end
        e.copies,e.selected,e.page=journal().list(e.path),nil,'backups'
        if ok then e.message,e.detail='checkpoint_ok',why
        else e.message=why or 'backup_hint' end
    elseif name=='copyRow' then
        e.selected=a;e.message='choose_copy'
    elseif name=='recover' then
        local row=e.copies[e.selected]
        if not row or row.broken then e.message='invalid_backup';return true end
        if e.confirm~='recover' then e.confirm,e.message='recover','confirm_recover';return true end
        e.confirm=nil
        local doc,err=journal().open(e.path,row,e.doc.layout,check)
        if not doc then e.message=err;return true end
        if not e.recovery then
            local ok,why=snapshot(e,'restore',check)
            if not ok then e.message=why;return true end
        end
        e.doc,e.zones,e.layers=doc,index(doc.zones),layers.open(doc,e.sliced)
        e.stamp=doc.stamp and brush.pixels(doc.stamp) or initial()
        e:activate(1)
        e.history,e.future,e.page,e.tool={}, {},'paint','Paint'
        e.motif,e.brushPose,e.recovery,e.copies,e.selected=nil,nil,nil,nil,nil
        e.clip,e.selection,e.gate,e.rename,e.replaceKey,e.coverTiles=nil,nil,nil,nil,nil,nil
        e:dirty()
        if e.sliced then canvas().prime(e,doc) end
        e.message='recovered'
    else return false end
    return true
end

local function dispatch(self,name,a,check)
    self:finish()
    if self.typing then
        local field=self.typing
        done(self,name~='back')
        if field=='search' and (name=='use' or name=='star') then return end
    end
    if self.message~='restored' then self.detail=nil end
    if self.confirm~=name then self.confirm=nil end
    if name~='confirmname' and name~='label' and name~='rename' then self.rename=nil end
    if name~='stack' or a~='delete' then self.deletePending=nil end
    if backupAction(self,name,a,check) then return end
    if advanced(self,name,a) or studioAction(self,name,a) then return end
    if name=='group' or name=='blend' then self:stackEdit(name,a)
    elseif name=='groupVisible' then self:stackEdit('group_visible',self.layers[self.layer].group_hidden==true)
    elseif name=='transform' then self.page='transform';self.message='pose'
    elseif name=='rotate' or name=='mirror' then
        self:change(mosaic.transform(self,name=='rotate' and 'rotate' or a,a),'pose')
        self.tool='Paint'
    elseif name=='maker' then
        self.page='maker'
        self.meta=self.meta or {managed=true,id='my_decor',title='My Decor',version='1.0.0',numeric='1'}
        self.packFile,self.report=nil,nil
        self.message='check_pack'
    elseif name=='field' then typeField(self,a)
    elseif name=='preflight' or name=='build' then checkPack(self,name=='build')
    elseif name=='star' then star(self,a)
    elseif name=='favorites' then
        self.query=''
        browse(self,1,'all',nil,true)
    elseif name=='clearSearch' then
        local p=self.shelf
        self.query=''
        browse(self,1,p.category,p.pack,p.saved)
    elseif name=='manage' then self.page='manage';self.message='layer'
    elseif name=='rename' then
        local l=self.layers[self.layer]
        if l.locked then self.message='locked_layer';return end
        self.rename=l.name or '';self.message='rename'
    elseif name=='label' then self.rename=a
    elseif name=='confirmname' then self:stackEdit('rename',self.rename)
    elseif name=='stack' then
        if a=='delete' and not self.deletePending then
            self.deletePending=true;self.message='confirm_delete';return
        end
        self.deletePending=nil;self:stackEdit(a)
    elseif name=='locked' then
        local l=self.layers[self.layer]
        self:change({{l,'locked',not l.locked}},'layer')
    elseif name=='zoom' then
        local v,mask=map.studioViewport(self)
        onsite.zoom(self,v,mask,a)
    elseif name=='single' then
        self:change({{self,'motif',nil}},'brush');self.tool='Paint'
    elseif name=='motif' then
        local m=mosaic.clipped(self.clip)
        if not m then self.message='need_rect';return end
        self:change({{self,'motif',m},{self,'stamp',brush.pixels(m[1])}},'multi')
        self.tool='Paint'
    elseif name=='room' then self:select(self.n+a)
    elseif name=='jump' then self:select(a)
    elseif name=='floor' then
        if self.s.b.levels[self.s.j+a] then self:select(self.n+a) else self.message='no_floor' end
    elseif name=='face' then self.roof=not self.roof
    elseif name=='tool' then
        if a=='Edge8' then
            local set,why=mosaic.edges8(self)
            if not set then self.message=why;return end
        end
        if a=='Edge' and self.motif and (self.motif.w~=4 or self.motif.h~=4) then
            self.message='edge_size';return
        end
        if self.motif and (a=='Replace' or a=='Drop') then self.message='multi';return end
        self.tool=a;self.message=a
    elseif name=='color' then self.color=a;self.tool='Paint'
    elseif name=='layer' then
        if self.layers[a] then self:activate(a) end
        self.message='layer'
    elseif name=='visible' or name=='opacity' then
        local l=self.layers[self.layer]
        if l.locked and name=='opacity' then self.message='locked_layer';return end
        local value=not l.visible
        if name=='opacity' then value=math.max(0,math.min(100,l.opacity+a)) end
        self:change({{l,name,value}},'layer')
    elseif name=='scope' then self.whole=a
    elseif name=='commit' then
        local rows=self:replacements()
        self:change(rows,'replaced',#rows)
        self.page,self.tool='paint','Paint'
    elseif name=='packs' then
        local rows,why=shelf.packs()
        self.packs,self.packPage=rows or {},1
        self.page='packs';self.message=why or 'packs'
    elseif name=='packPage' then self.packPage=a
    elseif name=='pack' then self.query='';browse(self,1,'all',a)
    elseif name=='local' then self.query='';browse(self,1,'all')
    elseif name=='category' then browse(self,1,a,self.shelf.pack,self.shelf.saved)
    elseif name=='shelf' then
        local p=self.page=='shelf' and self.shelf
        if not p then self.query='' end
        browse(self,a or 1,p and p.category or 'all',p and p.pack or nil,p and p.saved)
    elseif name=='use' then
        local item,why=shelf.pick(self,self.shelf,a)
        if not item or not item.raw then self.message=why or 'invalid_png';return end
        self:change({{self,'stamp',item.raw},{self,'motif',mosaic.fromItem(item)}},'chosen',item.name)
        self.page,self.tool='paint','Paint'
        if self.motif then self.message='multi'; self.detail=nil end
    elseif name=='share' then
        local file,why=collection.share(self:project())
        self.message,self.detail=file and 'shared' or why,file
    elseif name=='reset' then self.tool='Paint';self:change({{self,'stamp',initial()},{self,'motif',nil}},'brush')
    elseif name=='blank' then self.tool='Paint';self:change({{self,'stamp',string.rep('\0',384)},{self,'motif',nil}},'brush')
    elseif name=='zone' then self:change({{self.zones,self.s.id,a}},'zone')
    elseif name=='auto' then
        local c={}
        for _,s in ipairs(self.list) do
            if not self.zones[s.id] and brush.suggest[s.use] then c[#c+1]={self.zones,s.id,brush.suggest[s.use]} end
        end
        self:change(c,'auto',#c)
    elseif name=='import' then
        local raw,err=import_png(self)
        if raw then self:change({{self,'stamp',raw},{self,'motif',nil}},'imported');self.tool='Paint' else self.message=err end
    elseif name=='tint' then
        local p=assert(pigment.tint(self.stamp,a))
        self:change({{self,'stamp',p},{self,'motif',self.motif and mosaic.tint(self.motif,a)}},'tinted');self.tool='Paint'
    elseif name=='undo' or name=='redo' then self:restore(name=='redo')
    elseif name=='pickmap' or name=='direct' then
        if not df.viewscreen_dwarfmodest:is_instance(self._native.parent) then
            self.message='need_map';return
        end
        if name=='direct' then
            self.page,self.roof,self.message,self.zoom='direct',false,'direct',nil
            if self.tool~='Erase' and self.tool~='Pick' and self.tool~='Pave' and self.tool~='Edge' and self.tool~='Edge8' and self.tool~='Mask' then self.tool='Paint' end
        else
            self.page='map'
            self.message='pickmap'
        end
    elseif name=='lang' then self.zh=not self.zh;language=self.zh and 'zh' or 'en'
    elseif name=='files' then self.files=collection.list();self.page='files';self.message='files'
    elseif name=='back' then
        self.page,self.message='paint','ready'
        if self.tool=='Replace' then self.tool='Paint' end
    elseif name=='slot' then self.file=a;self.message='files'
    elseif name=='save' or name=='load' or name=='remove' or name=='export' then library(self,name)
    elseif name=='apply' then self:apply(check)
    elseif name=='exit' then self:dismiss() end
end
local readsCanvas={share=true,load=true,save=true,export=true,cover=true,coverTheme=true,
    coverZoom=true,coverArt=true,coverFrame=true,coverCenter=true,preflight=true,build=true}
local jobActions={history=true,selectVersion=true,compare=true,deltas=true,upgrade=true,
    preflight=true,build=true,rollback=true,exportDelta=true,applyDelta=true}
local function resumeAction(e,...)
    local ok,job=coroutine.resume(e.continuation,...)
    if not ok or coroutine.status(e.continuation)=='dead' then
        e.pending,e.continuation,e.committed=nil,nil,nil
        if not ok then e.message,e.detail='job_failed',nil end
    else e.pending=job end
end
-- File and fill jobs are cancellable only until the first commit.
-- All checks take place on local data before replacing editable state.
function Studio:startTask(phase,fn,defer)
    local j=canvas().job(fn,phase)
    j.task=phase
    self.pending=j
    if not defer then self:advanceJob() end
end
function Studio:advanceJob()
    local task=self.pending
    if task.task then
        local done,_,why=task:step(self.frameBudget or 6)
        if done then
            self.pending=nil
            self.lastTask={kind=task.task,steps=task.steps,peak=task.peak,ms=task.elapsed}
            if task.replay and not why then
                self:action(task.replay,task.value)
            elseif why then
                if task.task=='open' then self.error='invalid_project'
                else self.message=task.task=='draft' and 'draft_failed' or 'job_failed' end
            end
        end
        return
    end
    local ok,done,value,extra=pcall(self.pending.step,self.pending,self.frameBudget or 8)
    if not ok or done and extra=='job_failed' then
        self.message,self.detail='job_failed',nil
        self.pending,self.continuation,self.committed=nil,nil,nil
    elseif done then
        self.jobSteps=self.pending.steps
        resumeAction(self,value,extra)
    end
end
function Studio:action(name,a)
    if self.pending then
        if name=='cancelJob' and not self.committed then
            if self.pending.committed then return end
            local opening=self.pending.task=='open'
            self.pending:cancel()
            self.pending,self.continuation,self.confirm=nil,nil,nil
            self.message,self.detail='job_cancelled',nil
            if opening then self:dismiss() end
        end
        return
    end
    if self.region or name=='regions' and self.sliced then
        reqscript(root..'regional').action(self,name,a)
        return
    end
    if self.resumeDraft then
        if name=='useDraft' or name=='useMain' then
            if name=='useDraft' then
                local d=self.resumeDraft
                self.doc,self.zones,self.layers=d,index(d.zones),layers.open(d,true)
                self.stamp=d.stamp and brush.pixels(d.stamp) or initial()
                self:activate(1)
                canvas().prime(self,d)
                self.message='recovered'
                self.lastSave={seq=self.vault and self.vault.latest and self.vault.latest.seq}
            end
            if self.vault then self.vault.draft=nil end
            self.resumeDraft,self.swapDraft=nil,nil
        elseif name=='exit' then self:dismiss() end
        return
    end
    if self.recovery and not copyActions[name] and name~='copyRow' and name~='recover' and name~='exit' then return end
    if self.drag and readsCanvas[name] then self:finish() end
    if self.paintJob and readsCanvas[name] then
        local task=canvas().job(function(check)
            while self.paintJob do
                canvas().advance(self,4)
                check('draw')
            end
            assert(self.complete)
        end)
        task.task,task.replay,task.value='draw',name,a
        self.pending=task
        return
    end
    if self.sliced and (name=='copyView' or name=='checkpoint' or name=='apply'
          or name=='recover' and self.confirm=='recover') then
        self:startTask(name,function(check) dispatch(self,name,a,check) end)
    elseif self.sliced and jobActions[name] then
        self.continuation=coroutine.create(dispatch)
        resumeAction(self,self,name,a)
    else dispatch(self,name,a) end
end

local function here(box,x,y)
    return box and x and y and x>=box.x and x<box.x+box.w and y>=box.y and y<box.y+box.h
end
local function pos(r,x,y)
    return math.floor((x-r.x)/r.sx)+(r.left or 0),math.floor((y-r.y)/r.sy)+(r.top or 0)
end
function Studio:pointer()
    local x,y=dfhack.screen.getMousePos()
    local p=df.global.gps
    local r=df.global.enabler.renderer
    if not x or not y or x<0 or y<0 or not self.scale or not r then return end
    return (r.origin_x+(x+.5)*p.tile_pixel_x)/self.scale,(r.origin_y+(y+.5)*p.tile_pixel_y)/self.scale
end
function Studio:motion(held,x,y)
    local drag=self.drag
    if not drag then return end
    if self.page=='direct' then
        local v,mask=map.studioViewport(self)
        onsite.move(self,v,mask,held,x,y)
        return
    end
    local area=drag.kind=='dot' and self.inkpad or self.board
    if not here(area,x,y) then self:finish();return end
    local u,v=pos(area,x,y)
    if u~=drag.x or v~=drag.y then work.move(self,u,v) end
    if not held then self:finish() end
end

-- A checkpoint never owns input. Capture into an independent document;
-- a completed stroke/undo cancels the coroutine before its next step.
-- Neither a pending stroke nor an unfinished composite can reach disk.
function Studio:writeBehind()
    if not self.changedAt or not self.complete or self.drag or self.recovery or
       self.region or self.resumeDraft or self.page=='backups' or self.error then return end
    if not self.scribe then
        local tick=now()
        local full=((tick-self.changedAt)&0xffffffff)>=15000
        local due=self.vault and not self.protectDraft and self.draftDue and ((tick-self.draftDue)&0xffffffff)>=1200
        if not full and not due then return end
        local function encode(check)
            local d={format=self.doc.format,layout=self.doc.layout,base=self.doc.base,
                     zones=entries(self.zones),stamp=brush.encode(self.stamp)}
            return assert(layers.write(self,d,check,self.artCache))
        end
        if full then
            self.scribe=canvas().job(function(check)
                local bytes=encodeProject(encode(check),check)
                return journal().record(self.path,bytes,'draft',check)
            end,'draft')
            self.scribe.full=true
        else
            self.scribe=canvas().job(function(check)
                return reqscript(root..'vault').store(self.vault,encode(check),check)
            end,'partition')
        end
    end
    local j=self.scribe
    local done,result,why=j:step(math.min(2,self.frameBudget or 2))
    if not done then return end
    self.scribe=nil
    if j.full then self.changedAt=nil else self.draftDue=nil end
    if not result then
        self.message,self.saveIssue='draft_failed',why or 'write_failed'
    elseif not j.full then
        self.lastSave,self.saveIssue=result,nil
        result.steps,result.ms,result.peak=j.steps,j.elapsed,j.peak
    end
end
function Studio:onRenderBody(dc)
    if not self:hasFocus() then return end
    local engine=self.sliced and canvas()
    local start=engine and engine.clockMs()
    if engine then
        local dt=(start-(self.prevFrame or start))%4294967296
        self.prevFrame=start
        self.pacing=self.pacing or {}
        self.frameBudget=engine.stepBudget(self.pacing,dt,self.lastCost,self.drag~=nil,
            self.pending and not self.pending.task and 8 or 6)
    end
    if self.job then
        local ok,err=pcall(self.step,self)
        if not ok then self.job=nil;self.error=tostring(err) end
    elseif self.pending then self:advanceJob()
    elseif self.paintJob then
        if self.page=='map' or self.page=='direct' then self.priorityView=map.studioViewport(self) end
        canvas().advance(self,self.frameBudget or 6)
    elseif engine then self:writeBehind() end
    if engine then self.lastCost=(engine.clockMs()-start)%4294967296 end
    if self.drag then
        local e=df.global.enabler
        local button=self.drag.erase and e.mouse_rbut_down or e.mouse_lbut_down
        self:motion(button==1 or button==true,self:pointer())
    end
    if self.sliced and instance~=self then return end
    local tick=self.drag and map.studioClockUs and map.studioClockUs()
    self.liveUntil=tick and tick+math.min(5,self.frameBudget or 5)*1000
    local ok,drawn,err=pcall(map.paintStudio,self)
    self.liveUntil=nil
    if not ok or not drawn then
        self.paintError=ok and err or tostring(drawn)
        dc:seek(1,2):string('Studio  /  '..self.paintError:sub(1,86)..'   Esc  Back',COLOR_LIGHTRED)
    else self.paintError=nil end
end
local function click(self,right)
    local x,y=self:pointer()
    if not x then return end
    for _,v in ipairs(self.buttons or {}) do
        if here(v,x,y) then
            if not right then self:action(v.op,v.a) end
            return
        end
    end
    if self.pending or self.recovery or self.resumeDraft or self.region then return end
    if self.page=='map' or self.page=='direct' then
        if right and self.page=='map' then self:action('back');return end
        local v,mask=map.studioViewport(self)
        onsite.begin(self,v,mask,x,y,right)
    elseif self.page=='paint' then
        for _,r in ipairs{self.board,self.inkpad} do
            if here(r,x,y) then
                local u,v=pos(r,x,y)
                local px=math.floor(((x-r.x)/r.sx%1)*8)
                local py=math.floor(((y-r.y)/r.sy%1)*12)
                self:press(r==self.board and 'tile' or 'dot',u,v,right,px,py)
                break
            end
        end
    end
end
function Studio:onInput(k)
    if self.region and not self.pending then
        if k.LEAVESCREEN or k._MOUSE_R then self:action('regionBack')
        elseif k.SELECT then self:action('regionUse')
        elseif k.CURSOR_LEFT or k._MOUSE_M_UP then self:action('regionStep',-1)
        elseif k.CURSOR_RIGHT or k._MOUSE_M_DOWN then self:action('regionStep',1)
        elseif k.STANDARDSCROLL_PAGEUP then self:action('regionStep',-10)
        elseif k.STANDARDSCROLL_PAGEDOWN then self:action('regionStep',10)
        elseif k._MOUSE_L then click(self,false) end
        return true
    end
    if self.resumeDraft and not self.pending then
        if k.LEAVESCREEN then self:dismiss()
        elseif k.SELECT then self:action('useDraft')
        elseif k._MOUSE_L then click(self,false) end
        return true
    end
    if self.inspection and not self.pending then
        if k.LEAVESCREEN then self:action('copyClose')
        elseif k.STANDARDSCROLL_PAGEUP or k._MOUSE_M_UP then self:action('copyPage',-1)
        elseif k.STANDARDSCROLL_PAGEDOWN or k._MOUSE_M_DOWN then self:action('copyPage',1)
        elseif k._MOUSE_L then click(self,false) end
        return true
    end
    if self.pending or self.recovery then
        if k.LEAVESCREEN then
            if self.pending then self:action('cancelJob') else self:dismiss() end
        elseif k._MOUSE_L then click(self,false) end
        return true
    end
    if self.typing and not (k._MOUSE_L or k._MOUSE_R) then
        if k.LEAVESCREEN then done(self,false)
        elseif k.SELECT then done(self,true)
        elseif k.CUSTOM_CTRL_A then self.replaceInput=true
        elseif k._STRING==0 then
            local off=utf8.offset(self.draft,-1)
            self.draft=not self.replaceInput and off and self.draft:sub(1,off-1) or ''
            self.replaceInput=false
        elseif k._STRING and k._STRING>=32 and k._STRING<127 then
            local cap=({search=32,preset=24,title=64,id=48,version=48,numeric=10})[self.typing]
            if self.replaceInput then self.draft='';self.replaceInput=false end
            if #self.draft<cap then self.draft=self.draft..string.char(k._STRING) end
        end
        return true
    end
    if self.rename and self.page=='manage' and not (k._MOUSE_L or k._MOUSE_R) then
        if k.LEAVESCREEN then self.rename=nil;self.message='layer'
        elseif k.SELECT then self:action('confirmname')
        elseif k._STRING==0 then
            local off=utf8.offset(self.rename,-1)
            self.rename=off and self.rename:sub(1,off-1) or ''
        elseif k._STRING and k._STRING>=32 and k._STRING<127 and utf8.len(self.rename)<16 then
            self.rename=self.rename..string.char(k._STRING)
        end
        return true
    end
    if k.LEAVESCREEN then
        if self.page=='params' then self:action('mix')
        elseif self.page=='presets' then self:action('params')
        elseif self.page=='effects' then self:action('manage')
        elseif self.page=='compare' or self.page=='deltas' then self:action('history')
        elseif self.page=='history' or self.page=='cover' then self:action('maker')
        elseif self.doc and self.page~='paint' then self:action('back') else self:dismiss() end
        return true
    end
    if self.job or self.error or self.paintError or not self.doc then return true end
    if k._MOUSE_L or k._MOUSE_R then click(self,k._MOUSE_R)
    elseif k.CUSTOM_CTRL_B then self:action('backups')
    elseif k.CUSTOM_CTRL_L then self:action('lang')
    elseif self.page=='shelf' and k.CUSTOM_CTRL_F then typeField(self,'search')
    elseif self.page=='shelf' and (k._MOUSE_M_UP or k._MOUSE_M_DOWN) then
        self:action('shelf',self.shelf.page+(k._MOUSE_M_UP and -1 or 1))
    elseif self.page=='manage' or self.page=='transform' or self.page=='masks' or self.page=='effects' then
        if k.CUSTOM_CTRL_Z then self:action('undo') elseif k.CUSTOM_CTRL_Y then self:action('redo') end
        return true
    elseif self.page~='paint' and self.page~='direct' then return true
    elseif k.CUSTOM_CTRL_S then self:action('apply')
    elseif k.CUSTOM_CTRL_Z then self:action('undo')
    elseif k.CUSTOM_CTRL_Y then self:action('redo')
    elseif self.page=='direct' then
        self:finish()
        if k._MOUSE_M_UP or k._MOUSE_M_DOWN then
            local v,mask=map.studioViewport(self)
            onsite.zoom(self,v,mask,k._MOUSE_M_UP and 1 or -1,self:pointer())
        elseif self.zoom then
            local dx=k.CURSOR_LEFT and -1 or k.CURSOR_RIGHT and 1 or 0
            local dy=k.CURSOR_UP and -1 or k.CURSOR_DOWN and 1 or 0
            if dx~=0 or dy~=0 then onsite.pan(self,map.studioViewport(self),dx,dy) end
        end
        return true
    elseif k.CUSTOM_CTRL_D then self:action('direct')
    elseif k.CUSTOM_CTRL_I then self:action('shelf')
    elseif k.CUSTOM_CTRL_A then self:action('auto')
    elseif k.CUSTOM_CTRL_C then self:action('tool','Box')
    elseif k.CUSTOM_CTRL_V then self:action('tool','Paste')
    elseif k.CUSTOM_CTRL_M then self:action('pickmap')
    elseif k.STANDARDSCROLL_PAGEDOWN or k._MOUSE_M_DOWN then self:action('room',1)
    elseif k.STANDARDSCROLL_PAGEUP or k._MOUSE_M_UP then self:action('room',-1)
    elseif k.CURSOR_LEFT then self.x=clamp(self.x-1,self.s.w)
    elseif k.CURSOR_RIGHT then self.x=clamp(self.x+1,self.s.w)
    elseif k.CURSOR_UP then self.y=clamp(self.y-1,self.s.h)
    elseif k.CURSOR_DOWN then self.y=clamp(self.y+1,self.s.h)
    elseif k.SELECT then self:press('tile',self.x,self.y,false);self:finish() end
    return true
end
function Studio:onDismiss()
    if self.scribe then self.scribe:cancel();self.scribe=nil end
    if self.readAhead then self.readAhead:cancel();self.readAhead=nil end
    if self.sliced then
        local rebind=reqscript(root..'rebind')
        local clear=rebind.forget_cache or rebind.forget_stage
        clear()
        if layers.clearCaches then layers.clearCaches() end
        reqscript(root..'vault').forget_regions()
    end
    self.openPreview,self.waitLayout=nil,nil
    if self.paintJob then canvas().discard(self) end
    if self.pending and not self.pending.committed then self.pending:cancel() end
    self.pending,self.continuation=nil,nil
    if self.job then self.job:cancel() end
    map.closeStudio(self)
    follow.pause(false)
    if instance==self then instance=nil end
end
function active() return instance end
function show(pick,locale,direct,regionFirst)
    if instance and instance:isActive() then return true end
    local cap,issue=map.capability()
    if not cap then return nil,issue end
    local job,why=map.scanFortJob{blocks_per_step=64}
    if not job then return nil,why end
    local screen=Studio{}
    screen.regionFirst=regionFirst
    screen.capacity=4096
    screen.sliced=true
    screen.job=job
    screen.page=direct and 'direct' or pick and 'map' or 'paint'
    local lang=locale or language or reqscript('internal/anvilweave/center-index').preference()
    screen.zh=lang=='zh' or lang=='zh-cn' or lang=='zh-tw'
    local shown,err=pcall(screen.show,screen)
    if not shown then
        job:cancel()
        if dfhack.isMapLoaded() then df.global.pause_state=screen.saved_pause_state end
        return nil,'screen_unavailable'
    end
    instance=screen
    if not regionFirst then screen.readAhead=reqscript(root..'prefetch').take() end
    follow.pause(true)
    return true
end
