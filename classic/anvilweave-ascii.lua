--@ module=true
-- AnvilWeave Classic ASCII map, component preview. This module is optional.
-- Registration is synchronous. The renderer consumes each batch exactly once.
API=1
VERSION='0.53.0'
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
        shared_budget_us=POOL_US,pack_format=10,terrain4=true,terrain8=true,seasonal=true,
        pose_conditions=true,attack_phases=true,body_plan=true,corpse_layers=true,
        keyframe_tracks=true,joint_offsets=true,
        actor_spans=true,body_parts=true,animal_patterns=true,paired_roles=true,
        walk_interpolation=true,turn_blending=true,
        joint_rotation=type(driver.warps)=='function',joint_scale=type(driver.warps)=='function',
        action_blending=true,weapon_trails=true,foot_contact=true,
        attack_timers=true,weapon_arc_samples=true,terrain_footsteps=true,
        combat_pairs=true,impact_cues=true,projectile_animation=true,
        combat_effects=true,particles=true,flow_effects=true,spell_effects=true,environment_light=true,
        travelling_particles=true,dynamic_light=true,fire_fronts=true,weather_effects=true,
        surface_effects=true,smoke_emitters=true,sky_blend=true,environment_budget=true,
        current_direction=true,bank_mask=true,water_drop=true,contact_effects=true,linked_wind=true,wall_occlusion=true,
        water_reflection=true,water_refraction=true,water_ripples=true,wading=true,splash=true,
        snow_thaw=true,season_tint=true,
        tree_canopy=true,wind_sway=true,falling_leaves=true,petals=true,grass_steps=true,
        snow_cover=true,sun_shadows=true,
        plant_species=true,plant_stages=true,seasonal_canopy=true,growth_windows=true,
        forest_density=true,canopy_fade=true,
        tree_profile=true,canopy_levels=true,vine_rules=true,shrub_rules=true,
        harvest_animation=true,felling_animation=true,
        tree_fall=true,crown_joins=true,visible_roots=true,underground_plants=true,
        fruit_windows=true,fruit_picking=true,
        forest_wind=true,building_occlusion=true,tree_damage=true,tree_fire=true,
        fruit_drops=true,ground_piles=true,
        fire_edges=true,wild_smoke=true,ash_cover=true,vegetation_recovery=true,
        item_stacks=true,ecology_packs=true,
        forest_succession=true,ground_stains=true,item_materials=true,item_grades=true,stockpile_tiles=true,
        item_subtypes=true,container_contents=true,stockpile_categories=true,
        item_decay=true,item_wear=true,mineral_identity=true,
        furniture_tiles=true,workshop_production=true,display_contents=true,
        food_subtypes=true,drink_sources=true,pantry_contents=true,
        room_zones=true,furniture_facing=true,furniture_joins=true,building_finishes=true,
        workshop_stocks=true,gate_states=true,room_glow=true,indoor_shadows=true,
        finish_transitions=true,zone_borders=true,indoor_transitions=true,room_trim=true,
        workshop_footprints=true,table_servings=true,dining_activity=true,
        location_values=true,room_styles=true,building_extents=true,building_facades=true,furniture_actions=true,
        keep=true,castle_levels=true,roof_surfaces=true,gate_joins=true,building_condition=true,
        floor_plans=true,compound_buildings=true,pitched_roofs=true,wall_banners=true,
        fort_scan=true,ward_joins=true,split_sectors=true,observed_wind=true,
        room_purposes=true,scan_jobs=true,fort_editor=true,studio_templates=true,studio_grid=type(driver.grid)=="function",studio_zoom=true,studio_motifs=true,studio_groups=true,studio_blending=true,studio_transform=true,studio_edges=true,studio_favorites=true,studio_search=true,studio_preflight=true,studio_edge8=true,studio_masks=true,studio_brush_generator=true,studio_cover=true,studio_versions=true,studio_partitions=true,studio_capacity=4096,studio_project_bytes=33554432,studio_regions=true,studio_seamless_edits=true,studio_visible_priority=true,studio_write_behind=true,studio_recovery=true,studio_streaming=true,studio_prefetch=true,studio_lazy_layers=true,studio_adaptive_budget=true,studio_canvas_jobs=true,studio_revision_preview=true,studio_revision_diff=true,studio_aperiodic=true,studio_transitions=true,studio_pack_jobs=true,studio_project_backups=true,studio_seams=true,studio_layer_fx=true,studio_clipping=true,studio_presets=true,studio_extend=true,studio_delta=true,studio_rollback=true,studio_pack_import=true,studio_direct=true,studio_layers=true,studio_library=true,studio_share=true,studio_follow=true,studio_png=type(driver.rgba)=="function",room_groups=true,fort_zones=true,fort_paint=true,flag_regions=true,
        district_sectors=true,district_orientations=true,district_storeys=true,wind_vanes=true,layout_survey=true,
        citadel=true,bridge_states=true,vertical_joins=true,mechanism_links=true,structure_shadows=true,
        effect_tracks=4,effect_timeline_ticks=16,
        machine_power=true,actor_conditions=true,equipment_layers=true,
        actor_appearance=true,animal_growth=true,equipment_finish=true,hand_layers=true,
        combat_conditions=true,movement8=true,
        building_conditions=true,rectangle_animations=true,
        native_remap=type(driver.remap)=='function',
        texture_cache=type(driver.cache)=='function'}
end

local function layout(editing)
    if not runtime.ready() or dfhack.screen.inGraphicsMode() then return nil,'not_classic' end
    local g=df.global
    local mi=g.game.main_interface
    local focus=dfhack.gui.getCurFocus()
    if editing then
        if not editing:hasFocus() or not df.viewscreen_dwarfmodest:is_instance(editing._native.parent)
            or dfhack.gui.getCurFocus(true)[1]~='dfhack/lua/anvilweave/studio' then return nil,'ui' end
    elseif #focus~=1 or focus[1]~='dwarfmode/Default'
        or not df.viewscreen_dwarfmodest:is_instance(dfhack.gui.getCurViewscreen()) then return nil,'ui' end
    if mi.options.open or mi.squads.open or mi.bottom_mode_selected~=-1 then return nil,'ui' end
    if mi.hover_instructions_on or mi.current_hover_alert or mi.hover_announcement_alert
        or mi.current_hover~=-1 then return nil,'hover' end
    local r,c,p=g.enabler.renderer,g.world.viewport.corner,g.gps
    if p.top_in_use and not editing then return nil,'ui_layer' end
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
-- Active zone ID. A verified linked location is the scope of the returned
-- value, even if it has several zones. No private room estimate.
function roomValue(zone_id)
    local ok,record,reason=pcall(function()
        return reqscript(root..'ascii-v1/decor').room_value(zone_id)
    end)
    if not ok then return nil,'host_error' end
    return record,reason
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
    local dx,dy,cut,warp
    -- Private sublayer: stable during a turn even if the old facing is
    -- reinserted after clipping. External API rows retain integer layers.
    if state.surface then layer=layer+0.125 end
    if state.meadow then layer=layer+(3+t.meadow_pass)/256 end
    local edge_opacity
    if state.keep then
        local pass=t.keep_pass
        if not int(pass,0,2) then return nil,'tile' end
        layer=layer+(4026+pass)/32768
    end
    if state.citadel then
        local pass=t.citadel_pass
        if not int(pass,0,2) then return nil,'tile' end
        layer=layer+(4023+pass)/32768
    end
    if state.decor then
        local pass=t.decor_pass
        if not int(pass,0,8) then return nil,'tile' end
        -- Material, seams, border and trim below room shadows. Place large
        -- machines below their badges and meal cues above furniture.
        layer=layer+(pass==8 and 100.5 or pass<=4 and (100+pass) or pass==5 and 4019 or (4022.25+(pass-6)*0.25))/32768
    end
    if state.rooms then
        if not int(t.rooms_pass,0,8) then return nil,'tile' end
        -- Floors below item overlays, furniture and progress above the frame,
        -- keeping the display badge free. All nine slices stay below fire.
        layer=layer+(t.rooms_pass<3 and (106+t.rooms_pass) or (4021.30+(t.rooms_pass-3)*0.10))/32768
    end
    if state.interior then
        if not int(t.interior_pass,0,2) then return nil,'tile' end
        -- Keep detailed food above the ordinary shell, below wear and rot.
        layer=layer+(4021.25+t.interior_pass*0.75)/32768
    end
    if state.goods then
        if not int(t.goods_pass,0,5) then return nil,'tile' end
        -- Zone floors behind items, badges above inventory. Fire cells are skipped.
        layer=layer+(t.goods_pass==0 and 13/4096 or (4020+t.goods_pass)/32768)
    end
    if state.habitat then
        if not int(t.habitat_pass,0,4) then return nil,'tile' end
        -- Habitat ground below trees, items above the ground and below fire.
        layer=layer+(t.habitat_pass<3 and (10+t.habitat_pass)/4096 or (1001+t.habitat_pass)/8192)
    end
    if state.wild then
        if not int(t.wild_pass,0,8) then return nil,'tile' end
        -- Low ground cover sits behind whole trees; fire and smoke over them.
        layer=layer+(t.wild_pass<2 and (1+t.wild_pass)/1024 or (498+t.wild_pass)/4096)
    end
    if state.forest then
        if not int(t.forest_pass,0,10) or not int(t.edge_opacity,1,255) then return nil,'tile' end
        layer=layer+(488+t.forest_pass)/4096
        edge_opacity=t.edge_opacity
    end
    if state.arbor then
        if not int(t.arbor_pass,0,10) then return nil,'tile' end
        layer=layer+(232+t.arbor_pass)/2048
    end
    if state.canopy then
        if not int(t.canopy_pass,0,8) or not int(t.edge_opacity,1,255) then return nil,'tile' end
        layer=layer+(20+t.canopy_pass)/256
        edge_opacity=t.edge_opacity
    end
    if state.orchard then
        if not int(t.orchard_pass,0,4) or not int(t.edge_opacity,1,255) then return nil,'tile' end
        layer=layer+(15+t.orchard_pass)/256
        edge_opacity=t.edge_opacity
    end
    if state.grove then layer=layer+(7+t.grove_pass)/256 end
    if state.optics then layer=layer+(33+t.optics_pass)/256 end
    if state.wake then layer=layer+(57+t.wake_pass)/256 end
    if state.climate then layer=layer+(60+t.climate_pass)/256 end
    if state.river then layer=layer+(9+t.river_pass)/64 end
    if state.contact then layer=layer+(12+t.contact_pass)/64 end
    if state.light then layer=layer+0.25 end
    if state.tint then layer=layer+0.28125+t.sky_pass/32 end
    if state.smoke then layer=layer-0.75 end
    if state.effect or state.weather then
        local track=t.fx_track or 1
        if not int(track,1,4) then return nil,'tile' end
        -- catalog reserves top+42. Leave room for trail samples below
        -- each track. Light stays above ambient tint but below actors.
        if t.glow and state.effect then
            layer=layer-42+0.375+(track-1)/16
        elseif state.weather then
            layer=layer-0.625+(track-1)/8
        else
            layer=layer+(track-1)/4
        end
    end
    if state.parent and t.turning==true then layer=layer+0.5 end
    if state.parent and t.trail_age then
        -- Fractional ages order the samples between adjacent game
        -- ticks independently of provider insertion and block order.
        if type(t.trail_age)~='number' or not (t.trail_age>0 and t.trail_age<=4) then return nil,'tile' end
        layer=layer-t.trail_age/8
    end
    if state.interpolate then
        if state.parent and t.warp then
            local f=t.warp
            if type(f)~='table' or getmetatable(f) or not int(f.w,1,8) or not int(f.h,1,8)
                    or not int(f.px,0,f.w*16) or not int(f.py,0,f.h*16)
                    or not int(f.x,-32768,32767) or not int(f.y,-32768,32767)
                    or not int(f.angle,-180,180) or not int(f.scale,25,200) then return nil,'tile' end
            -- Value snapshot for retained deltas. A shared Lua table can be
            -- mutated by a provider after validation, a byte string cannot.
            warp=string.pack('<BBI2I2i2i2i2I2',f.w,f.h,f.px,f.py,f.x,f.y,f.angle,f.scale)
        end
        dx,dy,cut=t.dx or 0,t.dy or 0,t.cut or 0
        if not int(dx,-15,15) or not int(dy,-15,15) or not int(cut,0,7) then return nil,'tile' end
    end
    return {id=t.id,x=t.x,y=t.y,z=t.z,index=t.index,atlas=t.atlas,layer=layer,opacity=opacity,dx=dx,dy=dy,cut=cut,warp=warp,edge_opacity=edge_opacity}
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
            old.index~=t.index or old.opacity~=t.opacity or old.edge_opacity~=t.edge_opacity or old.layer~=t.layer or
            old.dx~=t.dx or old.dy~=t.dy or old.cut~=t.cut or old.warp~=t.warp then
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
        bucket[#bucket+1]=string.pack('<I2I2I2I2I2BB',v.ox+x*v.cell_w,v.oy+y*v.cell_h,w,h,t.index,a.slot,
            x~=t.x and t.edge_opacity or t.opacity)
        block.visible=block.visible+1
    end
    block.min=math.min(block.min or cell,cell)
    block.max=math.max(block.max or cell,cell)
end
local function encode_block(state,scene,first,v,mask,transforms)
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
                if t.warp then
                    if not driver.warps or tw>1023 or th>1023 then return nil,'unsupported_transform' end
                    -- Keep composition and palette commands at 12 bytes.
                    -- A reserved width tag selects per-slot rows. Rebuild
                    -- *all* tagged blocks together, even on a paused frame.
                    block.moving=true
                    local list=transforms[a.slot]
                    if not list then list={atlas=a};transforms[a.slot]=list end
                    local count=block.visible
                    fragment(block,v,mask,t,a,x,y,0x8000|tw,#list+1,true)
                    if block.visible~=count then list[#list+1]=t.warp..string.pack('<I2',th) end
                elseif t.dx and (t.dx~=0 or t.dy~=0) and tw<1024 and th<1024 then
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
    local layers,transforms={},{}
    local visible,occluded=0,0
    for first=1,#scene.rows,BLOCK do
        local idx=(first-1)//BLOCK+1
        local block=scene.blocks[idx]
        if not block then
            local err
            block,err=encode_block(state,scene,first,v,mask,transforms)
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
    for slot,records in pairs(transforms) do
        local a=records.atlas
        local payload=table.concat(records)
        if a.transforms~=payload then
            local err=driver.warps(slot,payload)
            if err then invalidate(scene);return nil,err end
            a.transforms=payload
        end
    end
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
    local entries,grouped,effects,weather,lights={},false,{},{},{}
    local surfaces,smoke,skies={},{},{}
    local rivers,contacts={},{}
    local groves,meadows,orchards,canopies,arbors,forests,wilds,habitats,goods,interiors,rooms,decor,citadel,keeps={},{},{},{},{},{},{},{},{},{},{},{},{},{}
    local optics,wakes,climates={},{},{}
    -- Packet metadata belongs to one presentation, including cached batches.
    -- Compensate for the pixel origin so distortion follows the world.
    local lenses
    local function submit(data)
        return driver.submit(data,v.width,v.height,lenses and string.char(table.unpack(lenses))) or 'submitted'
    end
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
                    if state.optics and n>0 then
                        if not lenses then
                            lenses={}
                            for i=1,64 do lenses[i]=0 end
                        end
                        local t=reqscript(root..'host-time').tick()
                        lenses[1+state.atlases.art.slot]=1+((t//2-v.ox//v.cell_w-2*(v.oy//v.cell_h))%8)
                    end
                    if state.timeline then
                        local frame_error
                        compiled,frame_error=state.timeline.apply(scene,driver.remap)
                        if not compiled then n=0;scene.output=nil;state.error=frame_error end
                    end
                    if state.tint and compiled then
                        local tinted,why=state.tint(compiled)
                        if tinted~=scene.tinted then scene.output=nil;scene.tinted=tinted end
                        compiled=tinted
                        if not compiled then n=0;state.error=why end
                    end
                    state.occluded=scene.occluded
                    -- Even this fast path submits only to this presentation.
                    -- We have already verified focus, camera, HUD and owner.
                    if #batches==1 and compiled then
                        sole=scene
                        if sole.output then
                            state.visible=n
                            return submit(sole.output)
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
                local dst=state.keep and keeps or state.citadel and citadel or state.decor and decor or state.rooms and rooms or state.interior and interiors or state.goods and goods or state.habitat and habitats or state.wild and wilds or state.forest and forests or state.arbor and arbors or state.canopy and canopies or state.orchard and orchards or state.grove and groves or state.meadow and meadows
                    or state.optics and optics or state.wake and wakes or state.climate and climates
                    or state.river and rivers or state.contact and contacts or state.surface and surfaces or state.smoke and smoke or state.tint and skies
                    or state.light and lights or state.weather and weather or state.effect and effects or entries
                dst[#dst+1]={id=state.owner.id,policy=state.policy,state=state,layers=compiled,n=n}
            end
        end
    end
    -- Admit cosmetic overlays last so neither particles nor a full-screen
    -- tint displaces terrain, projectiles or actors under frame pressure.
    for _,e in ipairs(effects) do entries[#entries+1]=e end
    for _,e in ipairs(surfaces) do entries[#entries+1]=e end
    for _,e in ipairs(decor) do entries[#entries+1]=e end
    for _,e in ipairs(citadel) do entries[#entries+1]=e end
    for _,e in ipairs(keeps) do entries[#entries+1]=e end
    for _,e in ipairs(rooms) do entries[#entries+1]=e end
    for _,e in ipairs(interiors) do entries[#entries+1]=e end
    for _,e in ipairs(goods) do entries[#entries+1]=e end
    for _,e in ipairs(habitats) do entries[#entries+1]=e end
    for _,e in ipairs(wilds) do entries[#entries+1]=e end
    for _,e in ipairs(forests) do entries[#entries+1]=e end
    for _,e in ipairs(arbors) do entries[#entries+1]=e end
    for _,e in ipairs(canopies) do entries[#entries+1]=e end
    for _,e in ipairs(orchards) do entries[#entries+1]=e end
    for _,e in ipairs(groves) do entries[#entries+1]=e end
    for _,e in ipairs(meadows) do entries[#entries+1]=e end
    for _,e in ipairs(wakes) do entries[#entries+1]=e end
    for _,e in ipairs(optics) do entries[#entries+1]=e end
    for _,e in ipairs(rivers) do entries[#entries+1]=e end
    for _,e in ipairs(contacts) do entries[#entries+1]=e end
    for _,e in ipairs(smoke) do entries[#entries+1]=e end
    for _,e in ipairs(weather) do entries[#entries+1]=e end
    for _,e in ipairs(lights) do entries[#entries+1]=e end
    for _,e in ipairs(climates) do entries[#entries+1]=e end
    for _,e in ipairs(skies) do entries[#entries+1]=e end
    -- Prefer intact map and actor batches over cosmetic overlays. Let
    -- composition arbitrate first so another pack can supply missing cells.
    for _,e in ipairs(entries) do
        if e.state.tint or e.state.weather or e.state.smoke or e.state.surface or e.state.river or e.state.contact
            or e.state.keep or e.state.citadel or e.state.decor or e.state.rooms or e.state.interior or e.state.goods or e.state.habitat or e.state.wild or e.state.forest or e.state.arbor or e.state.canopy or e.state.orchard or e.state.grove or e.state.meadow or e.state.optics or e.state.wake or e.state.climate then e.requested=e.n end
    end
    if grouped and #entries>1 then entries,reports=composition().resolve(entries,MAX) end
    for _,e in ipairs(entries) do
        local state=e.state
        state.suppressed=e.suppressed or 0
        if e.requested and (e.error=='capacity' or total+e.n>MAX) then
            state.budget_skipped=e.requested
        elseif e.error or total+e.n>MAX then state.error=e.error or 'capacity'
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
    return submit(output)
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
    if driver.warp_stats then
        local names={'entries','pixels','hits','samples','updates','evictions','rows','source_pixels','capacity'}
        local j=1
        out.transforms={}
        for n in driver.warp_stats():gmatch('%S+') do
            if not names[j] or not tonumber(n) then return nil,'unsupported_abi' end
            out.transforms[names[j]]=tonumber(n)
            j=j+1
        end
        if j~=#names+1 then return nil,'unsupported_abi' end
    end
    out.mean_us=out.us/math.max(1,out.active)
    return out
end
local function current_client(client)
    if busy then return nil,'drawing' end
    if type(client)~='table' or type(client.id)~='string' or not aw.check(client.id) or
        not runtime.has_client(client.id) then return nil,'not_registered' end
    local ok,owner=pcall(aw.mod,client.id,1)
    if not ok or owner~=client then return nil,'stale_session' end
    return owner
end
local function channel(client,pack,png)
    local owner,err=current_client(client)
    if not owner then return nil,err end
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
    if pack then
        state.parent,state.timeline,state.interpolate=client,pack.timeline,pack.interpolate
        state.tint=pack.tint
        state.smoke=pack.kind=='smoke'
        state.keep=pack.kind=='keep'
        state.citadel=pack.kind=='citadel'
        state.decor=pack.kind=='decor'
        state.rooms=pack.kind=='rooms'
        state.interior=pack.kind=='interior'
        state.goods=pack.kind=='goods'
        state.habitat=pack.kind=='habitat'
        state.wild=pack.kind=='wild'
        state.forest=pack.kind=='forest'
        state.arbor=pack.kind=='arbor'
        state.canopy=pack.kind=='canopy'
        state.orchard=pack.kind=='orchard'
        state.grove=pack.kind=='grove'
        state.meadow=pack.kind=='meadow'
        state.optics=pack.kind=='optics'
        state.wake=pack.kind=='wake'
        state.climate=pack.kind=='climate'
        state.river=pack.kind=='river'
        state.contact=pack.kind=='contact'
        state.surface=pack.kind=='surface'
        state.light=pack.kind=='lights'
        state.effect=pack.kind=='effects'
        state.weather=pack.kind=='weather'
    end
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
        state.visible,state.occluded,state.budget_skipped=0,0,0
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
        if state.light and pack.timed then scene.season_reader=reqscript(root..'ascii-v1/light').phase end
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
            group=policy.group,priority=policy.priority,suppressed=state.suppressed or 0,budget_skipped=state.budget_skipped or 0,
            dynamic=s.delta~=nil,updates=s.updates or 0,checks=s.checks or 0,watch_errors=s.watch_errors or 0,
            frame_changes=state.timeline and state.timeline.changes or 0,
            season=not state.light and s.season or nil,season_changes=not state.light and s.season_changes or 0,
            light_phase=state.light and s.season or nil,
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

-- Only the foreground, paused editor can use the three transient sheets.
-- Occupy real allocator slots and clear on dismissal, including a failed frame.
local studio
function closeStudio(screen)
    if not studio or (screen and studio.screen~=screen) then return end
    for _,slot in ipairs(studio.slots) do free(slot) end
    studio=nil
end
-- Keep the module environments only, never a screen, save, or renderer.
-- Rechecking focus and the active instance is still mandatory every frame.
local studio_module,studio_ui
local function front(screen)
    studio_module=studio_module or reqscript(root..'ascii-v1/studio')
    return df.global.pause_state and not dfhack.screen.inGraphicsMode()
        and studio_module.active()==screen and screen:hasFocus()
        and dfhack.gui.getCurFocus(true)[1]=='dfhack/lua/anvilweave/studio'
end
function studioClockUs()
    if driver and driver.clock_us then return micros() end
end
function paintStudio(screen)
    if not front(screen) then return nil,'not_focused' end
    if not driver then
        local ok,err=capability()
        if not ok then return nil,err end
    end
    if not studio or studio.screen~=screen then
        closeStudio()
        local avail={}
        for i=63,0,-1 do
            if not slots[i] then avail[#avail+1]=i end
            if #avail==3 then break end
        end
        if #avail<3 then return nil,'capacity' end
        for _,i in ipairs(avail) do slots[i]=true end
        studio={screen=screen,slots=avail}
    end
    local p=df.global.gps
    local renderer=df.global.enabler.renderer
    if not renderer or renderer.cur_w~=p.screen_pixel_x or renderer.cur_h~=p.screen_pixel_y then
        return nil,'transition'
    end
    studio_ui=studio_ui or reqscript(root..'ascii-v1/studio-ui')
    return studio_ui.render(studio,driver,p,renderer)
end
function importStudioPNG(screen,bytes)
    if not front(screen) or not driver then return nil,'not_focused' end
    return reqscript(root..'ascii-v1/pigment').import(bytes,driver)
end
function importStudioGrid(screen,bytes,cols,rows,first,count,span)
    if not front(screen) or not driver then return nil,'not_focused' end
    return reqscript(root..'ascii-v1/pigment').grid(bytes,driver,cols,rows,first,count,span)
end
function studioViewport(screen)
    if not front(screen) then return nil,'ui' end
    local v,why=layout(screen)
    if not v then return nil,why end
    local saved=last_rects
    last_rects={}
    local ok,mask=pcall(occlusion,v,{})
    last_rects=saved
    if not ok or not mask then return nil,'overlay_layout' end
    v.revealed=revealed
    return v,mask
end
local manager,signals
-- On-demand, visible-only inspection. Never loads a renderer.
function treeProfile(x,y,z)
    if not reqscript(root..'host-site').loaded() then return nil,'no_fortress' end
    return reqscript(root..'ascii-v1/canopy').profile(x,y,z)
end
function scanFort()
    if not runtime.ready() or dfhack.screen.inGraphicsMode() then return nil,'not_classic' end
    if busy then return nil,'drawing' end
    local ok,data,reason=pcall(function()return reqscript(root..'ascii-v1/keep').scan_fort()end)
    if not ok then return nil,'host_error' end
    return data,reason
end
-- The job owns its coroutine. Keep absolute survey origins private.
function scanFortJob(opts)
    if not runtime.ready() or dfhack.screen.inGraphicsMode() then return nil,'not_classic' end
    if busy then return nil,'drawing' end
    packs()
    local job,why=reqscript(root..'ascii-v1/keep').scan_job(opts)
    if not job then return nil,why end
    return {
        cancel=function() return job:cancel() end,
        step=function()
            if busy then return nil,'drawing' end
            if not runtime.ready() or dfhack.screen.inGraphicsMode() then
                job:cancel()
                return nil,'not_classic'
            end
            local data,reason,status=job:step()
            return data,reason,status
        end,
    }
end
function projectionStatus()
    return reqscript(root..'ascii-v1/keep').projection_status()
end
function observedWind(...)
    if not reqscript(root..'host-site').loaded() then return nil,'no_fortress' end
    return reqscript(root..'ascii-v1/wind').observed(...)
end
function setWindProvider(client,callback)
    local owner,why=current_client(client)
    if not owner then return nil,why end
    if not reqscript(root..'host-site').loaded() then return nil,'no_fortress' end
    packs() -- install the map-unload hook even if no artwork is enabled
    return reqscript(root..'ascii-v1/wind').set_provider(owner.id,callback)
end
function visualWind()
    if not reqscript(root..'host-site').loaded() then return nil,'no_fortress' end
    return reqscript(root..'ascii-v1/wind').sample()
end
-- Cosmetic, opt-in one-shot. Never starts a renderer, reads a hidden
-- location on behalf of a caller, or authorizes a gameplay action.
function emitEffect(client,token,x,y,z)
    local owner,why=current_client(client)
    if not owner then return nil,why end
    if type(token)~='string' or #token>48 or not token:match('^[A-Z][A-Z0-9_]*$')
        or not int(x,0,32767) or not int(y,0,32767) or not int(z,0,32767) then return nil,'argument' end
    if not manager or not manager.accepts_effect(token) then return nil,'no_effect' end
    local v,err=viewport()
    if not v then return nil,err end
    if z~=v.z or x<v.x1 or x>v.x2 or y<v.y1 or y>v.y2 then return nil,'not_visible' end
    local ok,hidden,tick=pcall(function()
        local b=host.tile_block(x,y,z)
        return b and b.designation[x%16][y%16].hidden,reqscript(root..'host-time').tick()
    end)
    if not ok or not int(tick,0,math.maxinteger) then return nil,'host_error' end
    if hidden~=false and hidden~=0 then return nil,'not_visible' end
    signals=signals or reqscript(root..'ascii-v1/signals')
    return signals.push(owner.id,token,x,y,z,tick)
end
-- Read a relative snapshot without enabling packs or writing a file.
function survey(x,y,z,width,height,levels)
    if not runtime.ready() or dfhack.screen.inGraphicsMode() then return nil,'not_classic' end
    if x==nil and y==nil and z==nil then
        local v,why=viewport()
        if not v then return nil,why end
        local c=df.global.cursor
        local cursor=c and c.x>=0 and c.y>=0 and c.x<v.map_w and c.y<v.map_h
        width,height=math.min(32,v.map_w),math.min(32,v.map_h)
        local cx,cy=cursor and c.x or (v.x1+v.x2)//2,cursor and c.y or (v.y1+v.y2)//2
        x=math.max(0,math.min(v.map_w-width,cx-width//2))
        y=math.max(0,math.min(v.map_h-height,cy-height//2))
        z=cursor and c.z or v.z
    end
    local ok,data,reason=pcall(function()
        return reqscript(root..'ascii-v1/keep').inspect_layout(x,y,z,width,height,levels or 1)
    end)
    if not ok then return nil,'host_error' end
    return data,reason
end

function packs()
    if not manager then
        manager=reqscript(root..'ascii-v1/art').new(function(pack,bytes)
            return channel(aw.mod('anvilweave',1),pack,bytes)
        end,function() return busy end)
        reqscript(root..'ascii-v1/boot').track(function()
            if signals then signals.clear() end
            reqscript(root..'ascii-v1/wind').clear_provider()
            reqscript(root..'ascii-v1/keep').cancel_jobs()
            reqscript(root..'ascii-v1/follow').stop()
            closeStudio()
            manager.reset()
        end)
    end
    return manager
end
