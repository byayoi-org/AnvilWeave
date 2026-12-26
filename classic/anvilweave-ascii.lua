--@ module=true
-- AnvilWeave Classic ASCII map, component preview. This module is optional.
-- Registration is synchronous. The renderer consumes each batch exactly once.
API=1
VERSION='0.14.0'
local aw=reqscript('anvilweave')
local root='internal/anvilweave/'
local spatial_module
local composition_module
local function composition()
    if not composition_module then composition_module=reqscript(root..'ascii-v1/composition') end
    return composition_module
end
local function spatial()
    if not spatial_module then spatial_module=reqscript(root..'ascii-v1/spatial') end
    return spatial_module
end
local host=reqscript(root..'hosts')
local media=reqscript(root..'media-files')
local registry=reqscript(root..'registry')
local runtime=reqscript(root..'runtime')
local render=reqscript(root..'render')
local sha=reqscript(root..'sha256')
local digest='@DLL_SHA256@'
local MAX=32768
local driver,attached
local clients,slots={},{}
local service={coverage=true}
local last_rects={}
local last_batch='idle'
local busy=false
local reports={}
local turn=0
local POOL_US=2000
local function micros()
    return assert(tonumber(driver.clock_us()),'clock_unavailable')
end
local number_kind=math.type
local function int(x,lo,hi)
    local kind=number_kind(x)
    return (kind=='integer' or (kind=='float' and math.tointeger(x))) and x>=lo and x<=hi
end
local function host_check()
    local h=host.info()
    if h.platform~='windows' or h.df~='53.18' or h.dfhack~='53.18-r1'
        or _VERSION~='Lua 5.3' or string.packsize('T')~=8 or not package.loadlib
        or aw.API~=1 or not render.attach_classic or not render.reserve_classic then return nil,'unsupported_host' end
    if dfhack.screen.inGraphicsMode() then return nil,'graphics_mode' end
    if not runtime.ready() then return nil,'no_fortress' end
    local overlay=require('plugins.overlay')
    if not overlay.isOverlayEnabled('anvilweave-render.layers') then return nil,'overlay_disabled' end
    return true
end
local function locate()
    local path=dfhack.findScript('anvilweave-ascii')
    local base=path and path:gsub('\\','/'):match('^(.*/)')
    if not base then return nil,'no_component' end
    local file=base..root..'ascii-v1/aw-ascii-map.dll'
    local f=io.open(file,'rb')
    if not f then return nil,'not_installed' end
    local b=f:read(2*1024*1024+1)
    f:close()
    if not b or #b>2*1024*1024 or sha.digest(b)~=digest then return nil,'invalid_component' end
    return file
end
local function capability_inner()
    local yes,why=host_check()
    if not yes then return nil,why end
    if not driver then
        local file,err=locate()
        if not file then return nil,err end
        local init=package.loadlib(file,'luaopen_aw_ascii_map')
        if not init then return nil,'load_failed' end
        local candidate=init()
        if type(candidate)~='table' then return nil,candidate or 'unsupported_abi' end
        for _,k in ipairs{'submit','atlas','clear','status','info'} do
            if type(candidate[k])~='function' then return nil,'unsupported_abi' end
        end
        driver=candidate
    end
    if not attached then
        local ok,err=render.attach_classic(service)
        if not ok then return nil,err end
        attached=true
    end
    return true
end
function capability()
    local ok,available,why=pcall(capability_inner)
    if not ok then return nil,'host_error' end
    if not available then return nil,why end
    return {api=API,version=VERSION,limit=MAX,backend='sdl2-classic',incremental=true,
        regions=true,region_size=16,native_projection=type(driver.project)=='function',
        composition=true,terrain_watch=true,deltas=true,adaptive=type(driver.clock_us)=='function',
        shared_budget_us=POOL_US,pack_format=9,terrain4=true,terrain8=true,seasonal=true,
        pose_conditions=true,attack_phases=true,body_plan=true,corpse_layers=true,
        keyframe_tracks=true,joint_offsets=true,
        actor_spans=true,body_parts=true,animal_patterns=true,paired_roles=true,
        walk_interpolation=true,turn_blending=true,
        machine_power=true,actor_conditions=true,equipment_layers=true,
        actor_appearance=true,animal_growth=true,equipment_finish=true,hand_layers=true,
        combat_conditions=true,movement8=true,
        building_conditions=true,rectangle_animations=true,
        native_remap=type(driver.remap)=='function',
        texture_cache=type(driver.cache)=='function'}
end

local function layout()
    if not runtime.ready() or dfhack.screen.inGraphicsMode() then return nil,'not_classic' end
    local g=df.global
    local mi=g.game.main_interface
    local focus=dfhack.gui.getCurFocus()
    if #focus~=1 or focus[1]~='dwarfmode/Default'
        or not df.viewscreen_dwarfmodest:is_instance(dfhack.gui.getCurViewscreen())
        or mi.options.open or mi.squads.open or mi.bottom_mode_selected~=-1 then return nil,'ui' end
    if mi.hover_instructions_on or mi.current_hover_alert or mi.hover_announcement_alert
        or mi.current_hover~=-1 then return nil,'hover' end
    local r,c,p=g.enabler.renderer,g.world.viewport.corner,g.gps
    if p.top_in_use then return nil,'ui_layer' end
    local width,height=p.screen_pixel_x,p.screen_pixel_y
    local tw,th=p.tile_pixel_x,p.tile_pixel_y
    if not r or tw<=0 or th<=0 or c.x~=g.window_x or c.y~=g.window_y or c.z~=g.window_z
        or r.origin_x<0 or r.origin_y<0 or r.cur_w~=width or r.cur_h~=height
        or r.dispx_z~=tw or r.dispy_z~=th
        or r.origin_x+p.dimx*tw>width or r.origin_y+p.dimy*th>height then
        return nil,'transition'
    end
    local mw,mh,depth=host.dimensions()
    local dims=dfhack.gui.getDwarfmodeViewDims()
    -- Centered interfaces can move the vanilla sidebars well inside the
    -- physical screen. Keep the base gutters relative to both boundaries.
    local ui=require('gui').get_interface_rect()
    local x1=math.max(0,c.x+8+math.max(0,ui.x1),c.x+dims.map_x1)
    local x2=math.min(mw-1,c.x+math.min(p.dimx,ui.x1+ui.width)-31,c.x+dims.map_x2)
    local y1=math.max(0,c.y+7+math.max(0,ui.y1),c.y+dims.map_y1)
    local y2=math.min(mh-1,c.y+math.min(p.dimy,ui.y1+ui.height)-10,c.y+dims.map_y2)
    if x1>x2 or y1>y2 or c.z<0 or c.z>=depth then return nil,'no_area' end
    return {x1=x1,x2=x2,y1=y1,y2=y2,z=c.z,cell_w=tw,cell_h=th,
        width=width,height=height,ox=r.origin_x-c.x*tw,oy=r.origin_y-c.y*th,
        left=c.x,top=c.y,mouse_x=p.mouse_x+c.x,mouse_y=p.mouse_y+c.y,
        cols=p.dimx,rows=p.dimy,ui_x=ui.x1,ui_y=ui.y1,ui_w=ui.width,ui_h=ui.height,
        map_w=mw,map_h=mh,depth=depth}
end
function viewport()
    local ok,v,why=pcall(layout)
    if not ok then return nil,'host_error' end
    return v,why
end

-- Called by any opt-in HUD author inside an ordinary AW render callback.
function reserve(frame,x,y,w,h)
    if not render.reserve_classic then return nil,'unsupported_host' end
    return render.reserve_classic(frame,x,y,w,h)
end

local function matches(name)
    if name=='all' or name=='dwarfmode' or name=='viewscreen_dwarfmodest' then return true end
    if type(name)~='string' then return false end
    local f=name:gsub('^viewscreen_dwarfmodest/','dwarfmode/')
    return f:sub(1,10)=='dwarfmode/' and dfhack.gui.matchFocusString(f,dfhack.gui.getCurViewscreen())
end
local function relevant(screens)
    if type(screens)~='table' then return matches(screens) end
    for _,s in ipairs(screens) do if matches(s) then return true end end
    return false
end

-- The suspendmanager cache includes every construction job, even jobs
-- which are active or have just finished. Its marker only appears on a
-- suspended construction. Unknown host layouts keep the protected cell.
local building_host
local function clear_marker(id,pos,v)
    local x,y=pos.x+v.left,pos.y+v.top
    if x<v.x1 or x>v.x2 or y<v.y1 or y>v.y2 then return true end
    if not int(id,0,2147483647) then return false end
    local block=host.tile_block(x,y,v.z)
    if not block then return false end
    local hidden=block.designation[x%16][y%16].hidden
    if hidden~=false and hidden~=0 then return false end
    building_host=building_host or reqscript(root..'host-buildings')
    local b=building_host.find(id)
    if not b or b.centerx~=x or b.centery~=y or b.z~=v.z then return false end
    if #b.jobs==0 then return building_host.complete(b) end
    if #b.jobs~=1 then return false end
    local j=b.jobs[0]
    if j.job_type~=df.job_type.ConstructBuilding then return building_host.complete(b) end
    return j.flags.suspend==false or j.flags.suspend==0
end

-- Build one bounded cell mask for the entire frame AFTER all AW producers
-- have run. No per-tile GUI calls, no execution of foreign visibility hooks.
local function occlusion(v,rects)
    local seen,mask={},{}
    local left,right=v.x1-v.left,v.x2-v.left
    local top,bottom=v.y1-v.top,v.y2-v.top
    local function add(x,y,w,h,source)
        if not (int(x,-65535,65535) and int(y,-65535,65535) and
            int(w,0,65535) and int(h,0,65535)) then error('bad layout') end
        local x1,y1=math.max(x,left),math.max(y,top)
        local x2,y2=math.min(x+w-1,right),math.min(y+h-1,bottom)
        if x1>x2 or y1>y2 then return end
        local key=((y1*v.cols+x1)*v.rows+y2)*v.cols+x2
        if seen[key] then return end
        if #last_rects>=2048 then error('coverage limit') end
        seen[key]=true
        last_rects[#last_rects+1]={x=x1,y=y1,w=x2-x1+1,h=y2-y1+1,source=source}
        for row=y1,y2 do
            local offset=row*v.cols
            for col=x1,x2 do mask[offset+col]=true end
        end
    end
    for _,rect in ipairs(rects) do add(rect[1],rect[2],rect[3],rect[4],'aw') end
    local state=require('plugins.overlay').get_state()
    for name,entry in pairs(state.db) do
        local widget=entry.widget
        if state.config[name].enabled and widget.visible~=false and relevant(widget.viewscreens) then
            local f,p=widget.frame_rect,widget.frame_parent_rect
            if not f or not p then return nil,'overlay_layout' end
            -- Our own banner's visibility function is known. Do not run
            -- arbitrary mod code a second time just to recover 48x5 cells.
            if name~='anvilweave-text.translations' or reqscript(root..'glyphs').visible() then
                add(f.x1+p.x1,f.y1+p.y1,f.width,f.height,name)
            end
            -- These two DFHack overlays also draw outside their widget
            -- rectangles. Reuse their published screen caches, without
            -- iterating the world or calling into their rendering code.
            if df.global.pause_state then
                if name=='notes.map_notes' then
                    for _,note in pairs(widget.visible_notes or {}) do
                        local pos=note.screen_pos
                        add(pos.x,pos.y,1,1,name)
                    end
                elseif name=='suspendmanager.overlay' then
                    for id,pos in pairs(widget.screen_buildings or {}) do
                        local ok,clear=pcall(clear_marker,id,pos,v)
                        if not ok or not clear then add(pos.x,pos.y,1,1,name) end
                    end
                end
            end
        end
    end
    return mask
end
function coverage()
    local result={}
    local v,guard=viewport()
    if not v then return result,guard end
    for i,r in ipairs(last_rects) do
        result[i]={x=r.x,y=r.y,w=r.w,h=r.h,source=r.source}
    end
    return result,last_batch
end

-- Retained rows use stable insertion order. IDs do not affect painter order.
-- Patch cost scales with the delta. Repack only the affected 128-command
-- spans unless the camera, projection, atlas or protected UI has changed.
local BLOCK=128
local function dense(list)
    if type(list)~='table' or getmetatable(list)~=nil then return nil,'batch' end
    local n=#list
    if n>MAX then return nil,'capacity' end
    local count=0
    for k in pairs(list) do
        if not int(k,1,n) then return nil,'sparse' end
        count=count+1
    end
    if count~=n then return nil,'sparse' end
    return n
end
local function valid_id(id)
    return int(id,0,2147483647) or
        (type(id)=='string' and #id<=64 and id:match('^[%w_.%-]+$'))
end
local function copy_tile(state,t,region)
    if type(t)~='table' or getmetatable(t)~=nil then return nil,'tile' end
    if not region and not valid_id(t.id) then return nil,'id' end
    local a=state.atlases[t.atlas]
    if not a then return nil,'unknown_atlas' end
    local layer,opacity=t.layer,t.opacity
    if layer==nil then layer=0 end
    if opacity==nil then opacity=255 end
    if not int(t.x,0,2147483647) or not int(t.y,0,2147483647) or not int(t.z,0,2147483647)
        or not int(t.index,0,a.n-1) or not int(layer,-32768,32767) or not int(opacity,0,255) then
        return nil,'tile'
    end
    local dx,dy,cut
    -- Private sublayer: stable during a turn even if the old facing is
    -- reinserted after clipping. External API rows retain integer layers.
    if state.parent and t.turning==true then layer=layer+0.5 end
    if state.interpolate then
        dx,dy,cut=t.dx or 0,t.dy or 0,t.cut or 0
        if not int(dx,-15,15) or not int(dy,-15,15) or not int(cut,0,7) then return nil,'tile' end
    end
    return {id=t.id,x=t.x,y=t.y,z=t.z,index=t.index,atlas=t.atlas,layer=layer,opacity=opacity,dx=dx,dy=dy,cut=cut}
end
local function new_scene()
    return {index={},rows={},blocks={},count=0,entered=0,exited=0,projections=0}
end
local function invalidate(scene)
    if not scene then return end
    if scene.provider then spatial().reset(scene);return end
    scene.view=nil;scene.layers=nil;scene.output=nil;scene.blocks={}
    scene.world=nil;scene.spatial=nil;scene.regions=0;scene.candidates=0
end
local function changed(scene,pos)
    if scene.spatial then scene.spatial.dirty[(pos-1)//BLOCK+1]=true end
    scene.blocks[(pos-1)//BLOCK+1]=nil
    scene.layers=nil
    scene.output=nil
end
local function patch(state,scene,upserts,removals)
    local nu,err=dense(upserts)
    if not nu then return nil,err end
    local nr,why=dense(removals)
    if not nr then return nil,why end
    local seen,changes={},{}
    local count=scene.count
    for i=1,nr do
        local id=removals[i]
        if not valid_id(id) then return nil,'id' end
        if seen[id] then return nil,'duplicate_id' end
        seen[id]=true
        if scene.index[id] then count=count-1 end
    end
    for i=1,nu do
        local t,code=copy_tile(state,upserts[i])
        if not t then return nil,code end
        if seen[t.id] then return nil,'duplicate_id' end
        seen[t.id]=true
        if not scene.index[t.id] then count=count+1 end
        changes[i]=t
    end
    if count>MAX then return nil,'capacity' end
    -- Publish only after all validation. False tombstones preserve #rows.
    for i=1,nr do
        local id=removals[i]
        local pos=scene.index[id]
        if pos then
            scene.rows[pos]=false
            scene.index[id]=nil
            changed(scene,pos)
        end
    end
    for i=1,nu do
        local t=changes[i]
        local pos=scene.index[t.id] or (#scene.rows+1)
        local old=scene.rows[pos]
        if not old or old.x~=t.x or old.y~=t.y or old.z~=t.z or old.atlas~=t.atlas or
            old.index~=t.index or old.opacity~=t.opacity or old.layer~=t.layer or
            old.dx~=t.dx or old.dy~=t.dy or old.cut~=t.cut then
            scene.rows[pos]=t
            scene.index[t.id]=pos
            changed(scene,pos)
        end
    end
    scene.count=count
    if #scene.rows>math.max(BLOCK,count+count//2) then
        local compact={}
        for _,t in ipairs(scene.rows) do
            if t then compact[#compact+1]=t;scene.index[t.id]=#compact end
        end
        scene.rows=compact
        invalidate(scene)
    end
    return true
end

local function join(list)
    if #list==1 then return list[1] end
    return table.concat(list)
end
-- Preserve the destination cell as the composition key. At most four
-- fragments can land inside independently protected map cells. Only
-- moving data-pack rows use a tag in the unused upper size range.
local function axis(side,d)
    if d==0 then return side end
    local skip=(side*d+8)//16
    if math.abs(skip)>=side then return end
    return 0x8000 | ((d+16)<<10) | side
end
local function revealed(x,y,z)
    local b=host.tile_block(x,y,z)
    if not b then return false end
    local hidden=b.designation[x%16][y%16].hidden
    return hidden==false or hidden==0
end
local function fragment(block,v,mask,t,a,x,y,w,h,moving)
    if x<v.x1 or x>v.x2 or y<v.y1 or y>v.y2 then return end
    local cell=(y-v.top)*v.cols+x-v.left
    if mask[cell] or (moving and not revealed(x,y,v.z)) then
        if x~=v.mouse_x or y~=v.mouse_y then block.occluded=block.occluded+1 end
    else
        local bucket=block.layers[t.layer]
        if not bucket then bucket={};block.layers[t.layer]=bucket end
        bucket[#bucket+1]=string.pack('<I2I2I2I2I2BB',v.ox+x*v.cell_w,v.oy+y*v.cell_h,w,h,t.index,a.slot,t.opacity)
        block.visible=block.visible+1
    end
    block.min=math.min(block.min or cell,cell)
    block.max=math.max(block.max or cell,cell)
end
local function encode_block(state,scene,first,v,mask)
    local block={layers={},visible=0,occluded=0}
    local tw,th=v.cell_w,v.cell_h
    for i=first,math.min(#scene.rows,first+BLOCK-1) do
        local t=scene.rows[i]
        if t then
            -- Recheck the current binding after replacement or slot reuse,
            -- even for rows that are presently hidden.
            local a=state.atlases[t.atlas]
            if not a then return nil,'unknown_atlas' end
            if t.index>=a.n then return nil,'tile' end
            local x,y=t.x,t.y
            if t.opacity>0 and t.z==v.z and x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 then
                if t.dx and (t.dx~=0 or t.dy~=0) and tw<1024 and th<1024 then
                    block.moving=true
                    local sx,sy=t.dx<0 and -1 or 1,t.dy<0 and -1 or 1
                    for j=0,t.dy==0 and 0 or sy,sy do
                        local h=axis(th,t.dy-j*16)
                        if h then
                            for k=0,t.dx==0 and 0 or sx,sx do
                                local w=axis(tw,t.dx-k*16)
                                local bit=j==0 and (k==0 and 0 or 1) or (k==0 and 2 or 4)
                                if w and (t.cut & bit)==0 then fragment(block,v,mask,t,a,x+k,y+j,w,h,true) end
                            end
                        end
                    end
                else
                    fragment(block,v,mask,t,a,x,y,tw,th,false)
                end
            end
        end
    end
    for layer,bucket in pairs(block.layers) do block.layers[layer]=join(bucket) end
    return block
end
local function mouse_cell(v)
    if v.mouse_x>=v.x1 and v.mouse_x<=v.x2 and v.mouse_y>=v.y1 and v.mouse_y<=v.y2 then
        return (v.mouse_y-v.top)*v.cols+v.mouse_x-v.left
    end
end
local function touches(block,cell)
    return cell and block.min and cell>=block.min and cell<=block.max
end
local function compile(state,v,mask,signature)
    local scene=state.scene
    if scene.provider or (driver.project and not state.interpolate) then
        return spatial().compile(state,v,mask,signature,driver.project)
    end
    local prev=scene.view
    if prev then
        for k,value in pairs(v) do
            if k~='mouse_x' and k~='mouse_y' and prev[k]~=value then prev=nil;break end
        end
    end
    local mouse=mouse_cell(v)
    if mouse then mask[mouse]=true end
    if not prev or scene.signature~=signature then
        invalidate(scene)
    elseif scene.mouse~=mouse or state.interpolate then
        for i,block in pairs(scene.blocks) do
            if block.moving or (scene.mouse~=mouse and (touches(block,scene.mouse) or touches(block,mouse))) then
                scene.blocks[i]=nil
                scene.layers=nil
                scene.output=nil
            end
        end
    end
    scene.view,scene.signature,scene.mouse=v,signature,mouse
    if scene.layers then state.reused=state.reused+1;return scene end
    local layers={}
    local visible,occluded=0,0
    for first=1,#scene.rows,BLOCK do
        local idx=(first-1)//BLOCK+1
        local block=scene.blocks[idx]
        if not block then
            local err
            block,err=encode_block(state,scene,first,v,mask)
            if not block then return nil,err end
            scene.blocks[idx]=block
            state.rebuilt=state.rebuilt+1
        end
        visible,occluded=visible+block.visible,occluded+block.occluded
        if visible>MAX then return nil,'capacity' end
        for layer,data in pairs(block.layers) do
            local bucket=layers[layer]
            if not bucket then bucket={};layers[layer]=bucket end
            bucket[#bucket+1]=data
        end
    end
    for layer,bucket in pairs(layers) do layers[layer]=join(bucket) end
    scene.layers,scene.visible,scene.occluded=layers,visible,occluded
    return scene
end

local function free(slot)
    slots[slot]=nil
    driver.atlas(slot,'',1,1)
end
function service.release(client)
    -- Pack channels share AW's client but own separate slots and render keys.
    for owner,s in pairs(clients) do
        if s.parent==client then service.release(owner) end
    end
    local state=clients[client]
    if not state then return end
    clients[client]=nil
    reports={}
    if composition_module then composition_module.clear() end
    for _,a in pairs(state.atlases) do free(a.slot) end
    state.atlases={}
    state.scene=nil
    state.visible,state.occluded,state.suppressed=0,0,0
    state.error='closed'
    if not next(clients) then last_batch='idle';last_rects={};driver.submit('',0,0) end
end
local function load_atlas(state,key,path,tw,th,bytes)
    if type(key)~='string' or #key>64 or not key:match('^[%w_%.%-]+$') or
        not int(tw,1,2048) or not int(th,1,2048) then return nil,'argument' end
    local ok,rel=pcall(media.relative,path,'.png')
    if not ok then return nil,'invalid_path' end
    local b,why=bytes,nil
    if not b then b,why=media.read_file(state.origin,rel,8388608,'invalid_png') end
    if not b then return nil,why end
    if #b<33 or b:sub(1,16)~='\137PNG\r\n\26\n\0\0\0\13IHDR' then return nil,'invalid_png' end
    local w,h=string.unpack('>I4I4',b,17)
    if w<1 or w>2048 or h<1 or h>2048 or w%tw~=0 or h%th~=0 then return nil,'dimensions' end
    local old=state.atlases[key]
    local slot=old and old.slot
    if not slot then
        for i=0,63 do if not slots[i] then slot=i;break end end
    end
    if not slot then return nil,'capacity' end
    local hash=sha.digest(b)
    if old and old.path==rel and old.tw==tw and old.th==th and old.digest==hash then return old.n end
    local err=driver.atlas(slot,b,tw,th)
    if err then return nil,err end
    local n=(w//tw)*(h//th)
    state.atlases[key]={slot=slot,n=n,tw=tw,th=th,path=rel,digest=hash}
    invalidate(state.scene)
    state.rev=state.rev+1
    slots[slot]=true
    return n
end
local function collect(state,rows,v)
    local size,err=dense(rows)
    if not size then return nil,err end
    local layers,n={},0
    local tw,th=v.cell_w,v.cell_h
    local last_layer,bucket
    for i=1,size do
        local t=rows[i]
        if type(t)~='table' or getmetatable(t)~=nil then return nil,'tile' end
        local a=state.atlases[t.atlas]
        if not a then return nil,'unknown_atlas' end
        local layer,opacity=t.layer,t.opacity
        if layer==nil then layer=0 end
        if opacity==nil then opacity=255 end
        local x,y,z=t.x,t.y,t.z
        if not int(x,0,2147483647) or not int(y,0,2147483647) or not int(z,0,2147483647)
            or not int(t.index,0,a.n-1) or not int(layer,-32768,32767) or not int(opacity,0,255) then
            return nil,'tile'
        end
        if opacity>0 and z==v.z and x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2
            and not (x==v.mouse_x and y==v.mouse_y) then
            if layer~=last_layer then
                bucket=layers[layer] or {}
                layers[layer]=bucket
                last_layer=layer
            end
            bucket[#bucket+1]=(y-v.top)*v.cols+x-v.left
            bucket[#bucket+1]=string.pack('<I2I2I2I2I2BB',v.ox+x*tw,v.oy+y*th,tw,th,t.index,a.slot,opacity)
            n=n+1
        end
    end
    return {state=state,rev=state.rev,layers=layers,n=n,view=v}
end

-- A rotating first turn prevents a slow pack from always running before
-- another pack. Zero-grant owners still update the camera and clip stale cells.
local function schedule(batches,v)
    local lanes={}
    for _,b in ipairs(batches) do
        if b.adaptive then lanes[#lanes+1]=b end
    end
    local n=#lanes
    if n==0 then return end
    local remaining=POOL_US
    for i=1,n do
        local b=lanes[(turn+i-1)%n+1]
        local st=b.state
        if clients[st.owner]==st and st.rev==b.rev then
            local s=st.scene
            local grant=math.min(s.cfg.budget_us,remaining//(n-i+1))
            local started=micros()
            local ok,ready,why=pcall(spatial().prepare,s,v,st,dense,copy_tile,micros,grant)
            remaining=math.max(0,remaining-(micros()-started))
            if not ok or not ready then
                st.error=ok and why or 'callback_failed'
                b.skip=true
            end
        end
    end
    turn=(turn+1)%n
end
function conflicts()
    local out={}
    for i,r in ipairs(reports) do
        out[i]={group=r.group,winner=r.winner,loser=r.loser,count=r.count}
    end
    return out
end
local function flush(batches,covered,rects)
    reports={}
    for _,state in pairs(clients) do state.visible,state.occluded,state.suppressed=0,0,0 end
    if covered then return 'aw_ui' end
    local v,err=layout()
    if not v then return err end
    if not rects then return 'overlay_layout' end
    if #batches==0 then return 'empty' end
    for _,b in ipairs(batches) do
        for k,value in pairs(v) do if b.view[k]~=value then return 'transition' end end
    end
    schedule(batches,v)
    local mask,why=occlusion(v,rects)
    if not mask then return why end
    local layers,order,total={},{},0
    local signature,sole
    local entries,grouped={},false
    for _,b in ipairs(batches) do
        local state=b.state
        if not b.skip and clients[state.owner]==state and state.rev==b.rev then
            local n,compiled=0,nil
            if b.retained then
                if not signature then
                    local keys={}
                    for i,r in ipairs(last_rects) do
                        keys[i]=string.pack('<I4I4I4I4',r.x,r.y,r.w,r.h)
                    end
                    if #keys>1 then table.sort(keys) end
                    signature=table.concat(keys)
                end
                local scene,why=compile(state,v,mask,signature)
                state.error=why
                if scene then
                    compiled,n=scene.layers,scene.visible
                    if state.timeline then
                        local frame_error
                        compiled,frame_error=state.timeline.apply(scene,driver.remap)
                        if not compiled then n=0;scene.output=nil;state.error=frame_error end
                    end
                    state.occluded=scene.occluded
                    -- Even this fast path submits only to this presentation.
                    -- We have already verified focus, camera, HUD and owner.
                    if #batches==1 and compiled then
                        sole=scene
                        if sole.output then
                            state.visible=n
                            return driver.submit(sole.output,v.width,v.height) or 'submitted'
                        end
                    end
                end
            else
                compiled=b.layers
                for layer,packets in pairs(compiled) do
                    local write=0
                    for i=1,#packets,2 do
                        if not mask[packets[i]] then
                            write=write+1
                            packets[write]=packets[i+1]
                        end
                    end
                    compiled[layer]=table.concat(packets,'',1,write)
                    n=n+write
                end
                state.occluded=b.n-n
            end
            if compiled and n>0 then
                grouped=grouped or (state.policy and state.policy.group)
                entries[#entries+1]={id=state.owner.id,policy=state.policy,state=state,layers=compiled,n=n}
            end
        end
    end
    if grouped and #entries>1 then entries,reports=composition().resolve(entries,MAX) end
    for _,e in ipairs(entries) do
        local state=e.state
        state.suppressed=e.suppressed or 0
        if e.error or total+e.n>MAX then state.error=e.error or 'capacity'
        elseif e.n>0 then
            total=total+e.n
            state.visible=e.n
            for layer,data in pairs(e.layers) do
                local bucket=layers[layer]
                if not bucket then
                    bucket={}
                    layers[layer]=bucket
                    order[#order+1]=layer
                end
                bucket[#bucket+1]=data
            end
        end
    end
    if total==0 then return 'empty' end
    -- Sort distinct layers only. AW already orders providers deterministically.
    if #order>1 then table.sort(order) end
    local out={}
    for i,layer in ipairs(order) do out[i]=join(layers[layer]) end
    local output=join(out)
    if sole then sole.output=output end
    return driver.submit(output,v.width,v.height) or 'submitted'
end
function service.present(batches,covered,rects)
    if not next(clients) then return end
    last_rects={}
    busy=true
    local ok,state=pcall(flush,batches,covered,rects)
    busy=false
    last_batch=ok and state or 'host_error'
    if last_batch~='submitted' then driver.submit('',0,0) end
end
function stats()
    if not driver then return nil,'not_started' end
    local out={last_batch=last_batch}
    local k={'state','width','height','drawn','frames','submitted','active','draws','us','peak_us','cached_pixels'}
    local i=1
    for x in driver.status():gmatch('%S+') do out[k[i]]=tonumber(x) or x;i=i+1 end
    if i~=#k+1 then return nil,'unsupported_abi' end
    local name,flags,id,gen,wf,clipped=driver.info():match('^(%S+) (%d+) (%d+) (%d+) (%d+) (%d+)$')
    if not name then return nil,'unsupported_abi' end
    out.driver,out.driver_flags,out.window_id=name,tonumber(flags),tonumber(id)
    out.generation,out.window_flags,out.clipped=tonumber(gen),tonumber(wf),tonumber(clipped)
    out.protected_rects=#last_rects
    local v,guard=viewport()
    if not v then out.guard=guard;out.protected_rects=0 end
    if driver.cache then
        local fields={'textures','pixels','budget','uploads','hits','evictions','invalidations','alpha_changes','idle_limit'}
        local j=1
        out.cache={}
        for x in driver.cache():gmatch('%S+') do
            if not fields[j] or not tonumber(x) then return nil,'unsupported_abi' end
            out.cache[fields[j]]=tonumber(x)
            j=j+1
        end
        if j~=#fields+1 then return nil,'unsupported_abi' end
    end
    out.mean_us=out.us/math.max(1,out.active)
    return out
end
local function channel(client,pack,png)
    if busy then return nil,'drawing' end
    if type(client)~='table' or type(client.id)~='string' or not aw.check(client.id) or
        not runtime.has_client(client.id) then return nil,'not_registered' end
    local ok,owner=pcall(aw.mod,client.id,1)
    if not ok or owner~=client then return nil,'stale_session' end
    local origin=pack or registry.script_origin(client.id)
    if not origin then return nil,'no_origin' end
    local cap,why=capability()
    if not cap then return nil,why end
    local key='anvilweave.ascii.v1'
    if pack then
        owner={id='@'..pack.id..'/'..pack.kind}
        key=key..'.art.'..pack.id..'.'..pack.kind..'.'..pack.slot
    elseif clients[owner] then return clients[owner].handle end
    local h={}
    local state={handle=h,owner=owner,origin=origin,atlases={},visible=0,occluded=0,rev=0,rebuilt=0,reused=0}
    clients[owner]=state
    if pack then state.parent,state.timeline,state.interpolate=client,pack.timeline,pack.interpolate end
    local function writable()
        if clients[owner]~=state then return false,'closed' end
        if busy then return false,'drawing' end
        return true
    end
    function h:atlas(name,path,w,hgt)
        local valid,err=writable()
        if not valid then return nil,err end
        local n,why=load_atlas(state,name,path,w,hgt,png)
        png=nil
        -- This private channel stores palette indices until projection. The
        -- catalog checks all physical indices before binding the image.
        if n and state.timeline then state.atlases[name].n=state.timeline.size end
        return n,why
    end
    function h:composition(opts)
        local valid,err=writable()
        if not valid then return nil,err end
        local policy,why=composition().policy(opts)
        if not policy then return nil,why end
        state.policy=policy
        state.rev=state.rev+1
        return true
    end
    function h:remove(name)
        local valid,err=writable()
        if not valid then return nil,err end
        local a=state.atlases[name]
        if not a then return nil,'unknown_atlas' end
        free(a.slot)
        state.atlases[name]=nil
        invalidate(state.scene)
        state.rev=state.rev+1
        return true
    end
    local function run(frame,fn)
        state.visible,state.occluded=0,0
        local v,err=viewport()
        if not v then state.error=err;return end
        if not fn then
            local s=state.scene
            local adaptive=s.provider and s.cfg.budget_us
            if s.provider and not adaptive then
                local ok,why=spatial().prepare(s,v,state,dense,copy_tile)
                if not ok then state.error=why;return end
            elseif s.delta then
                local view={}
                for k,x in pairs(v) do view[k]=x end
                local ok,edits,deletes=pcall(s.delta,view)
                if clients[owner]~=state then return end
                if not ok then state.error='callback_failed';return end
                if edits~=nil or deletes~=nil then
                    local applied,why=patch(state,s,edits,deletes)
                    if not applied then state.error=why;return end
                    state.rev=state.rev+1
                    s.updates=(s.updates or 0)+1
                end
            end
            render.stage_classic(frame,client,{state=state,rev=state.rev,retained=true,view=v,adaptive=adaptive})
            return
        end
        local public={}
        for k,x in pairs(v) do public[k]=x end
        local rows=fn(public)
        if clients[owner]~=state then return end
        local batch,why=collect(state,rows,v)
        state.error=why
        if batch then render.stage_classic(frame,client,batch) end
    end
    local function bind(fn,scene)
        client:onRender(key,function(frame)
            busy=true
            local ok,msg=pcall(run,frame,fn)
            busy=false
            if not ok then
                state.error='callback_failed'
                error(msg,0) -- use AW's normal layer fault isolation
            end
        end)
        state.scene=scene
        state.mode=scene and (scene.provider and 'regions' or 'retained') or 'callback'
        state.rev=state.rev+1
        state.error=nil
        return true
    end
    function h:onFrame(fn)
        local valid,err=writable()
        if not valid then return nil,err end
        if type(fn)~='function' then return nil,'callback' end
        return bind(fn,nil)
    end
    function h:setTiles(rows)
        local valid,err=writable()
        if not valid then return nil,err end
        local scene=new_scene()
        local ok,why=patch(state,scene,rows,{})
        if not ok then return nil,why end
        if state.mode~='retained' then return bind(nil,scene) end
        state.scene=scene
        state.rev=state.rev+1
        state.error=nil
        return true
    end
    function h:onDelta(fn)
        local valid,err=writable()
        if not valid then return nil,err end
        if fn~=nil and type(fn)~='function' then return nil,'callback' end
        if state.mode~='retained' then
            if not fn then return nil,'not_retained' end
            bind(nil,new_scene())
        end
        state.scene.delta=fn
        state.rev=state.rev+1
        return true
    end
    function h:patchTiles(upserts,removals)
        local valid,err=writable()
        if not valid then return nil,err end
        if state.mode~='retained' then return nil,'not_retained' end
        local ok,why=patch(state,state.scene,upserts,removals)
        if not ok then return nil,why end
        state.rev=state.rev+1
        return true
    end
    function h:clearTiles()
        local valid,err=writable()
        if not valid then return nil,err end
        if state.mode~='retained' then return nil,'not_retained' end
        return self:setTiles({})
    end
    function h:onRegion(fn,opts)
        local valid,err=writable()
        if not valid then return nil,err end
        local scene,why=spatial().stream(fn,opts)
        if not scene then return nil,why end
        local cfg=scene.cfg
        if cfg.budget_us and type(driver.clock_us)~='function' then return nil,'unsupported_clock' end
        if cfg.seasonal then scene.season_reader=reqscript(root..'ascii-v1/terrain').season end
        if cfg.watch=='terrain' or cfg.watch=='terrain4' or cfg.watch=='terrain8' then
            local terrain=reqscript(root..'ascii-v1/terrain')
            scene.reader=cfg.watch=='terrain8' and terrain.snapshot8
                or cfg.watch=='terrain4' and terrain.snapshot4 or terrain.snapshot
        else scene.reader=cfg.watch end
        return bind(nil,scene)
    end
    function h:invalidateArea(x1,y1,x2,y2,z)
        local valid,err=writable()
        if not valid then return nil,err end
        if state.mode~='regions' then return nil,'not_regions' end
        local n,why=spatial().drop_area(state.scene,x1,y1,x2,y2,z)
        if not n then return nil,why end
        if n>0 then state.rev=state.rev+1 end
        return n
    end
    function h:invalidateRegion(x,y,z)
        local valid,err=writable()
        if not valid then return nil,err end
        if state.mode~='regions' then return nil,'not_regions' end
        local ok,why=spatial().drop(state.scene,x,y,z)
        if not ok then return nil,why end
        state.rev=state.rev+1
        return true
    end
    function h:invalidateRegions()
        local valid,err=writable()
        if not valid then return nil,err end
        if state.mode~='regions' then return nil,'not_regions' end
        spatial().reset(state.scene)
        state.rev=state.rev+1
        return true
    end
    function h:status()
        local s=state.scene or {}
        local policy=state.policy or {}
        return {error=state.error,visible=state.visible,occluded=state.occluded,closed=clients[owner]~=state,
            group=policy.group,priority=policy.priority,suppressed=state.suppressed or 0,
            dynamic=s.delta~=nil,updates=s.updates or 0,checks=s.checks or 0,watch_errors=s.watch_errors or 0,
            frame_changes=state.timeline and state.timeline.changes or 0,
            season=s.season or nil,season_changes=s.season_changes or 0,
            budget_us=s.cfg and s.cfg.budget_us,granted_us=s.granted or 0,spent_us=s.spent or 0,
            quota=s.quota or 0,load_us=s.load_us or 0,overruns=s.overruns or 0,deferred=s.deferred or 0,
            mode=state.mode,retained=s.count or 0,regions=s.regions or 0,
            region_loads=s.loads or 0,region_evictions=s.evictions or 0,pending=s.pending or 0,
            candidates=s.candidates or 0,entered=s.entered or 0,exited=s.exited or 0,projections=s.projections or 0,
            rebuilt_blocks=state.rebuilt,reused_frames=state.reused}
    end
    function h:stop()
        local valid,err=writable()
        if not valid then return nil,err end
        -- During map unload the runtime clears its render entries itself.
        -- The two state callbacks may run in either order.
        if runtime.ready() then client:offRender(key) end
        service.release(owner)
        return true
    end
    return h
end

function open(client)
    return channel(client)
end

local manager
function packs()
    if not manager then
        manager=reqscript(root..'ascii-v1/art').new(function(pack,bytes)
            return channel(aw.mod('anvilweave',1),pack,bytes)
        end,function() return busy end)
        reqscript(root..'ascii-v1/boot').track(manager.reset)
    end
    return manager
end
