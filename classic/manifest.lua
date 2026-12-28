--@ module=true
-- AW Classic ASCII data packs, formats 1 to 10. Text only.
-- The mapping compiler checks selector names against the current game's enums.
local MAX_BYTES,MAX_LINE,MAX_RULES=65536,512,1024
-- Only pin-addressed, ward-only format 10 sheets may use this envelope.
-- Keep the original limits for general terrain, actors and mixed packs.
ward_bytes=589824
local WARD_RULES,WARD_TILES,WARD_ZONES=6656,4096,2048
local function failure(reason,line,key,info)
    local where=line and ('line '..line..(key and ' ('..key..')' or '')) or key or 'aw-ascii.txt'
    return nil,reason,where..' '..info
end

local function valid_id(id)
    return type(id)=='string' and #id<=48 and id:match('^[a-z][a-z0-9_%-]*$')
end
local function valid_version(s)
    local x,y,z=s:match('^([0-9]+)%.([0-9]+)%.([0-9]+)$')
    return x and #s<=48 and not (x:find('^0%d') or y:find('^0%d') or z:find('^0%d'))
end
local function valid_image(s)
    if #s>120 or not s:match('^[A-Za-z0-9_%-][A-Za-z0-9_.%-]*%.[Pp][Nn][Gg]$')
        or s:find('..',1,true) then return false end
    local base=s:match('^[^.]+'):upper()
    return base~='CON' and base~='PRN' and base~='AUX' and base~='NUL'
        and not base:match('^COM%d$') and not base:match('^LPT%d$')
end
local function number(s,lo,hi)
    if not s or not s:match(lo<0 and '^%-?[0-9]+$' or '^[0-9]+$') then return end
    local n=tonumber(s)
    if math.type(n)=='integer' and n>=lo and n<=hi then return n end
end
local bounds={priority={0,999},layer={-32768,32767},opacity={0,255},smooth={0,12},turn={0,12},blend={0,12}}
local directions={n=true,e=true,s=true,w=true,idle=true}
local neighbors={near=true,mask=true,side=true,edge=true}
local diagonals={mask8=true,blob=true,inner=true,outer=true}
local function rect(v)
    local w,h=v:match('^([1-9]%d?)x([1-9]%d?)$')
    w,h=number(w,1,32),number(h,1,32)
    if w and h then return {w=w,h=h} end
end

local actions={idle=true,walk=true,eat=true,drink=true,sleep=true,work=true,fight=true}
local equipment={PANTS='legs',SHOES='feet',ARMOR='torso',GLOVES='hands',
    HELM='head',SHIELD='shield',WEAPON='weapon',TOOL='weapon'}
local parts={body=true}
for _,part in pairs(equipment) do parts[part]=true end
-- Extended keys are shared with the live selector compiler. No save-specific
-- codes or translated names are baked into a manifest.
local appearance_values={
    sex={female=true,male=true},age={baby=true,child=true,adult=true},
    size={tiny=true,small=true,medium=true,large=true,huge=true},
    injury={healthy=true,wounded=true,bleeding=true,unconscious=true},
    combat={attack=true,block=true,parry=true,shoot=true,dodge=true},
    hand={left=true,right=true},wear={['0']=true,['1']=true,['2']=true,['3']=true},
}
local raw_values={hair=true,beard=true,skin=true,hairstyle=true,beardstyle=true,dye=true}
local compass={ne=true,se=true,sw=true,nw=true}
function appearance_field(k,v)
    if k=='move' and compass[v] then return 'direction' end
    if k=='part' and (v=='hair' or v=='beard') then return 'overlay' end
    if (appearance_values[k] and appearance_values[k][v])
        or (raw_values[k] and v:match('^[A-Z0-9_%-]+$')) then
        if k=='wear' or k=='dye' or k=='hand' then return 'piece' end
        return 'unit'
    end
end
local overlays={tail=true,wings=true,hindlegs=true,forelegs=true,mane=true,
    markings=true,saddle=true,face=true}
local roles={carrier=true,passenger=true,mount=true,rider=true}
function stage_field(k,v)
    if k=='part' and overlays[v] then return 'overlay' end
    if k=='role' and roles[v] then return 'unit' end
    if (k=='coat' or k=='pattern' or k=='marking') and v:match('^[A-Z0-9_%-]+$') then return 'unit' end
    if k=='facing' and v~='idle' and (directions[v] or compass[v]) then return 'facing' end
    if k=='span' and v:match('^[1-8]x[1-8]$') or k=='anchor' and v:match('^[0-7]x[0-7]$') then
        return 'layout'
    end
end

-- Fixed joint order guarantees a DAG regardless of which conditional
-- costume wins. A parent need not be drawn in every pose.
local joints={body=1,torso=2,hands=3,face=4,forelegs=5,hindlegs=6,wings=7,tail=8,mane=9,saddle=10}
local poses={stand=true,prone=true,sleep=true,unconscious=true,fly=true,swim=true,dead=true}
local contacts={ground=true,floor=true,ramp=true,stairs=true,shallow=true,dry=true}
local dead_fields={pivot=true,pose=true,race=true,part=true,span=true,anchor=true,parent=true,play=true}
local duels={attack=true,target=true,mutual=true,crowded=true}
local impacts={wound=true,block=true,parry=true,dodge=true}
function pose_field(k,v)
    if k=='duel' and duels[v] or k=='impact' and impacts[v] then return 'unit' end
    if k=='contact' and contacts[v] then return 'unit' end
    if k=='trail' and v:match('^[1-4]$') then return 'layout' end
    if k=='pivot' then
        local x,y=v:match('^(%d%d?)x(%d%d?)$')
        if x and tonumber(x)<=16 and tonumber(y)<=16 then return 'layout' end
    end
    if k=='pose' and poses[v] or k=='phase' and (v=='windup' or v=='strike' or v=='recover')
        or (k=='bone' or k=='missing') and v:match('^[A-Z0-9_%-]+$') then return 'unit' end
    if k=='parent' and joints[v] or k=='play' and (v=='once' or v=='loop') then return 'layout' end
end
function pose_valid(c,base)
    local part=c.part or 'body'
    if c.contact and ((part~='feet' and part~='forelegs' and part~='hindlegs')
            or c.pose and c.pose~='stand') then
        return nil,'contact requires feet, forelegs or hindlegs on land'
    end
    if c.trail and (part~='weapon' or c.combat and c.combat~='attack' and c.combat~='shoot'
            or c.action and c.action~='fight') then
        return nil,'trail requires a weapon and an attack-compatible action'
    end
    if c.parent and (not joints[c.parent] or joints[c.parent]>=(joints[part] or 11)) then
        return nil,'choose an earlier parent joint'
    end
    if c.bone and c.missing then return nil,'choose bone or missing' end
    if c.phase and (c.combat and c.combat~='attack' and c.combat~='shoot' or c.action and c.action~='fight') then
        return nil,'attack phase requires an attack or shot'
    end
    if c.pose=='dead' then
        if base~='creature' or not (overlays[part] or part=='body') then
            return nil,'dead requires a creature body layer'
        end
        for k in pairs(c) do
            if not dead_fields[k] then return nil,'unsupported condition for remains: '..k end
        end
    end
    return true
end
local function person(spec,base,body,name)
    local condition={}
    for pair in (body..','):gmatch('([^,]*),') do
        local k,v=pair:match('^([a-z]+):([%w_.%-]+)$')
        if not k or condition[k] then return nil,'missing or duplicate actor condition' end
        local extra=appearance_field(k,v)
        local valid
        if pose_field(k,v) then
            spec.rig=spec.rig or name
            valid=true
        elseif stage_field(k,v) then
            spec.stage=spec.stage or name
            valid=true
        elseif extra then
            valid=true
            spec.portrait=spec.portrait or name
        elseif k=='action' then valid=actions[v]
        elseif k=='move' then valid=directions[v]
        elseif k=='part' then valid=parts[v]
        elseif k=='race' or k=='gear' then valid=v:match('^[A-Z0-9_%-]+$')
        elseif k=='profession' then valid=v:match('^[A-Z][A-Z0-9_]*$')
        elseif k=='item' then valid=equipment[v]
        elseif k=='material' then valid=v:match('^[A-Z][A-Z0-9_%.%-]*$') end
        if not valid then return nil,'unknown actor condition '..pair end
        condition[k]=v
    end
    local part=condition.part or 'body'
    local valid,why=pose_valid(condition,base)
    if not valid then return nil,why end
    if condition.pose then spec.poses=spec.poses+1 end
    if condition.phase then spec.phases=spec.phases+1 end
    if condition.duel then spec.duels=spec.duels+1 end
    if condition.impact then spec.impacts=spec.impacts+1 end
    if condition.pivot or condition.trail or condition.contact or condition.duel or condition.impact then spec.transform=spec.transform or name end
    if condition.pivot then spec.pivots=spec.pivots+1 end
    if condition.trail then spec.trails=spec.trails+1 end
    if condition.contact then spec.contacts=spec.contacts+1 end
    if condition.parent then spec.joints=spec.joints+1 end
    if condition.bone or condition.missing then spec.bones=spec.bones+1 end
    local naked=part=='body' or part=='hair' or part=='beard' or overlays[part]
    local size=condition.span and rect(condition.span)
    if condition.anchor then
        local x,y=condition.anchor:match('^(%d)x(%d)$')
        if not size or tonumber(x)>=size.w or tonumber(y)>=size.h then
            return nil,'anchor requires a zero-based cell inside span'
        end
    end
    if size then
        spec.rectangles[name]=size
        spec.footprints=spec.footprints+1
    end
    if condition.role then spec.roles=spec.roles+1 end
    if overlays[part] then spec.parts=spec.parts+1 end
    if condition.coat or condition.pattern or condition.marking then spec.coats=spec.coats+1 end
    if (condition.item and equipment[condition.item]~=part) or
            (naked and (condition.gear or condition.material or condition.wear or condition.dye)) or
            (condition.hand and part~='shield' and part~='weapon') then
        return nil,'choose the matching equipment part'
    end
    if condition.move or condition.facing then spec.directions=spec.directions+1 end
    if condition.action then spec.actions=spec.actions+1 end
    if not naked then spec.outfits=spec.outfits+1 end
    if condition.sex or condition.age or condition.size or condition.hair or condition.beard or condition.skin
        or condition.hairstyle or condition.beardstyle or part=='hair' or part=='beard' then
        spec.appearances=spec.appearances+1
    end
    if condition.dye or condition.wear then spec.finishes=spec.finishes+1 end
    if condition.hand then spec.hands=spec.hands+1 end
    if condition.combat or condition.injury or condition.duel or condition.impact then spec.combat=spec.combat+1 end
    if base~='citizen' or not body:match('^move:%a+$') then spec.dynamic=spec.dynamic or name end
    return true,true
end

-- Count rules once. The compilers resolve host-specific values.
local function classify(spec,base,body,name)
    if base:match('^building%.') then
        local size,seen=nil,{}
        for part in (body..','):gmatch('([^,]*),') do
            local k,v=part:match('^([a-z]+):([%w_%.%-]+)$')
            if not k or seen[k] then return nil,'missing or duplicate building condition' end
            seen[k]=true
            if k=='size' then size=rect(v)
            elseif k=='power' then
                if v~='active' and v~='inactive' then return nil,'expected power:active or power:inactive' end
                spec.dynamic=spec.dynamic or name
                spec.power_rules=spec.power_rules+1
            elseif k~='stage' and k~='state' and k~='subtype' and k~='material' then
                return nil,'unknown building condition'
            end
        end
        if not size then return nil,'expected building.Workshop[size:3x3]' end
        if body:find(',',1,true) then
            spec.structure=spec.structure or name
            spec.building_conditions=spec.building_conditions+1
        end
        spec.buildings=spec.buildings+1
        spec.rectangles[name]=size
        spec.modern=spec.modern or name
        return true
    end
    if base=='citizen' or base=='creature' then
        return person(spec,base,body,name)
    end
    local joined,seasonal=false,false
    for part in body:gmatch('[^,]+') do
        local key,value=part:match('^(%w+):(.+)$')
        if key=='move' then return end
        if diagonals[key] or key=='plane' or key=='alpha' or key=='repeat' then
            spec.modern=spec.modern or name
            if diagonals[key] then
                joined=true
                spec.corners=spec.corners+1
            elseif key=='plane' then
                local n=number(value,1,3)
                if not n then return nil,'expected plane:1 to plane:3' end
                spec.top_plane=math.max(spec.top_plane,n)
                spec.planes=spec.planes+1
            elseif key=='repeat' then
                local size=rect(value)
                if not size then return nil,'expected repeat:WxH, sides 1-32' end
                spec.rectangles[name]=size
                spec.repeats=spec.repeats+1
            elseif not number(value,1,255) then return nil,'expected alpha:1 to alpha:255' end
        end
        if neighbors[key] then joined=true end
        if key=='season' then seasonal=true end
    end
    if joined then spec.joins=spec.joins+1 end
    if seasonal then spec.seasons=spec.seasons+1 end
    return true,joined or seasonal
end

local function sequence(v)
    local list,speed=v:match('^([0-9,]+)@([0-9]+)$')
    local ticks,sep
    if list then
        ticks,sep=number(speed,1,1200),','
        if not ticks then return nil,'animation_speed','expected 1-1200 ticks' end
    elseif v:match('^[0-9|]+$') then list,sep=v,'|'
    else return nil,'invalid_sequence','expected 0|1 or 0,1@8' end
    local frames={}
    for value in (list..sep):gmatch('([^'..sep..']*)'..sep) do
        local n=number(value,0,65535)
        if not n then return nil,'invalid_index','expected an index 0-65535 for every frame' end
        frames[#frames+1]=n
    end
    if #frames<2 or #frames>64 then return nil,'sequence_length','expected 2-64 tiles' end
    return {frames=frames,ticks=ticks,text=v}
end
local function track(v)
    local t={frames={},keys={},duration=0,text=v}
    for piece in (v..','):gmatch('([^,]*),') do
        if #t.frames>=32 then return nil,'sequence_length','maximum 32 keyframes' end
        local i,s,x,y,a,z=piece:match('^(%d+):(%d+):(%-?%d+):(%-?%d+):(%-?%d+):(%d+)$')
        if i then
            a,z=number(a,-180,180),number(z,25,200)
            if not a or not z then return nil,'invalid_sequence','angle -180..180, scale 25..200 percent' end
            t.transforms=(t.transforms or 0)+1
        else
            i,s,x,y=piece:match('^(%d+):(%d+):(%-?%d+):(%-?%d+)$')
        end
        i,s,x,y=number(i,0,65535),number(s,1,1200),number(x,-16,16),number(y,-16,16)
        if not i or not s or not x or not y then
            return nil,'invalid_sequence','expected tile:ticks:x:y[:angle:scale], ticks 1-1200 and x/y -16 to 16'
        end
        t.frames[#t.frames+1]=i
        t.keys[#t.keys+1]={index=i,ticks=s,dx=x,dy=y,angle=a,scale=z}
        t.duration=t.duration+s
    end
    return t
end
local function field(spec,line,k,v,wardOnly)
    local function bad(code,detail) return failure(code,line,k,detail) end
    if spec.lines[k] then return bad('duplicate_key','first set on line '..spec.lines[k]) end
    if v=='' then return bad('empty_value','needs a value') end
    spec.lines[k]=line
    if k=='format' then
        if v~='10' and not v:match('^[1-9]$') then return bad('unsupported_format','expected 1 to 10') end
        spec.format=tonumber(v)
    elseif k=='id' then
        if not valid_id(v) then return bad('invalid_id','expected a lowercase pack ID') end
        spec.id=v
    elseif k=='name' then
        if v:find('\t') or utf8.len(v)>64 then return bad('invalid_name','expected 1-64 characters') end
        spec.name=v
    elseif k=='version' then
        if not valid_version(v) then return bad('invalid_version','expected X.Y.Z') end
        spec.version=v
    elseif k=='image' then
        if not valid_image(v) then return bad('invalid_path','expected a local PNG filename') end
        spec.image=v
    elseif k=='tile' then
        local w,h=v:match('^([0-9]+)[xX]([0-9]+)$')
        w,h=number(w or v,1,2048),number(h or v,1,2048)
        if not w or not h then return bad('invalid_tile','expected 16 or 16x24, sides 1-2048') end
        spec.tw,spec.th=w,h
    elseif k=='group' then
        if #v>64 or not v:match('^[A-Za-z0-9_.%-]+$') then
            return bad('invalid_group','expected an ASCII identifier of 1-64 bytes')
        end
        spec.group=v
    elseif bounds[k] then
        if k=='blend' then spec.transform=spec.transform or k end
        if k=='smooth' or k=='turn' then spec.stage=spec.stage or k end
        local lo,hi=table.unpack(bounds[k])
        local n=number(v,lo,hi)
        if not n then return bad('range',('expected an integer from %d to %d'):format(lo,hi)) end
        spec[k]=n
    else
        if spec.rule_count>=MAX_RULES and not wardOnly then return bad('rule_limit','maximum 1024 rules') end
        if spec.rule_count>=WARD_RULES then return bad('rule_limit','maximum 6656 ward rules') end
        local index=number(v,0,65535)
        if v:find(':',1,true) then
            local actor=k:match('^(%a+)%[') or k
            if actor~='creature' and actor~='citizen' then return bad('invalid_sequence','actor keyframes only') end
            local seq,code,why=track(v)
            if not seq then return bad(code,why) end
            spec.rig=spec.rig or k
            if seq.transforms then
                spec.transform=spec.transform or k
                spec.transforms=spec.transforms+seq.transforms
            end
            spec.tracks[k]=seq
            spec.timelines=spec.timelines+1
            spec.keyframes=spec.keyframes+#seq.frames
            if #seq.frames>1 then
                spec.animations=spec.animations+1
                if spec.rectangles[k] then spec.rectangle_animations=spec.rectangle_animations+1 end
            end
            index=seq.frames[1]
        elseif k:match('[%[,]play:') then
            return bad('invalid_sequence','play requires keyframes')
        elseif not index and v:find('[|,@]') then
            if spec.rectangles[k] and v:find('|',1,true) then
                return bad('invalid_index','rectangles accept only static or timed frames')
            end
            local seq,code,why=sequence(v)
            if not seq then return bad(code,why) end
            if spec.rectangles[k] then
                spec.motion=spec.motion or k
                spec.rectangle_animations=spec.rectangle_animations+1
            end
            spec.effects[k]=seq
            -- Drop and sprout clocks start on local ground transitions. Reserve all
            -- physical frames in the palette, without a shared animation clock.
            if k:match('^forest%[') and k:match('[%[,]kind:drop[,%]]')
                or k:match('^wild%[') and k:match('[%[,]kind:sprout[,%]]') then spec.tracks[k]=seq end
            index=seq.frames[1]
            if seq.ticks then spec.animations=spec.animations+1
            else spec.variants=spec.variants+1 end
        end
        if k:find('[',1,true) then spec.conditions=spec.conditions+1 end
        if spec.effects[k] or k:find('[',1,true) then spec.advanced=spec.advanced or k end
        if not index then return bad('invalid_index','expected a tile number from 0 to 65535') end
        spec.rules[k]=index
        spec.rule_count=spec.rule_count+1
    end
    return true
end

function parse(text,fallback_id,checkpoint)
    if type(text)~='string' then return failure('argument',nil,nil,'expected text') end
    local large=#text>MAX_BYTES
    if #text>ward_bytes or large and
        (not text:find('keep[',1,true) or not text:find('kind:ward',1,true) or not text:find('pin:',1,true)) then
        return failure('too_large',nil,nil,'maximum 65536 bytes or 589824 for pinned ward packs')
    end
    local wards,tiles,zones=0,0,0
    local spec={id=fallback_id,format=1,version='1.0.0',image='tiles.png',tw=16,th=16,
        group='terrain',priority=0,layer=0,opacity=255,lines={},rules={},rule_count=0,
        animations=0,variants=0,conditions=0,joins=0,seasons=0,directions=0,effects={},
        corners=0,planes=0,top_plane=0,buildings=0,repeats=0,rectangles={},
        rectangle_animations=0,building_conditions=0,actor_rules=0,actions=0,outfits=0,power_rules=0,
        appearances=0,finishes=0,hands=0,combat=0,duels=0,impacts=0,projectiles=0,
        fx_rules=0,particles=0,lights=0,weather=0,keep=0,citadel=0,decor=0,rooms=0,interior=0,goods=0,habitat=0,wild=0,forest=0,arbor=0,canopy=0,orchard=0,grove=0,meadow=0,optics=0,wake=0,climate=0,river=0,contact=0,auto_wind=0,wall_glows=0,surface=0,smoke=0,sky=0,glows=0,fronts=0,travelling=0,fx_tracks=0,spells=0,spell_tokens={},
        blend=0,transforms=0,pivots=0,contacts=0,trails=0,
        smooth=0,turn=0,footprints=0,roles=0,parts=0,coats=0,
        tracks={},timelines=0,keyframes=0,joints=0,poses=0,phases=0,bones=0}
    text=text:gsub('^\239\187\191',''):gsub('\r\n','\n'):gsub('\r','\n')
    local line=0
    local extended,long_key
    for raw in (text..'\n'):gmatch('([^\n]*)\n') do
        line=line+1
        if checkpoint and line%32==0 then checkpoint() end
        if #raw>MAX_LINE then return failure('line_limit',line,nil,'maximum 512 bytes') end
        -- Lua 5.3 utf8.len also accepts UTF-16 surrogate code points.
        if not utf8.len(raw) or raw:find('\237[\160-\191]') or raw:find('[%z\1-\8\11-\31\127]') then
            return failure('encoding',line,nil,'expected UTF-8 text')
        end
        local s=raw:match('^[ \t]*(.*)$')
        if s~='' and s:sub(1,1)~='#' then
            local key,value=s:match('^([^= \t]+)[ \t]*=[ \t]*(.-)[ \t]*$')
            local base,body
            if key then
                base,body=key:match('^([^%[]+)%[([a-zA-Z0-9_:,%-]+)%]$')
                if not base then
                    base,body=key:match('^(building%.[%w_]+)%[([a-zA-Z0-9_:,%.%-]+)%]$')
                    if not base then
                        local actor,filters=key:match('^(%a+)%[([a-zA-Z0-9_:,%.%-]+)%]$')
                        if actor=='citizen' or actor=='creature' then base,body=actor,filters end
                    end
                end
            end
            local token=base or key
            local actor=base=='citizen' or base=='creature'
            if actor and #key>128 then spec.portrait=spec.portrait or key end
            if not key or #key>(actor and 256 or base=='effect' and 192 or base and 128 or 96) or not (token:match('^[a-z][a-z0-9_]*$') or
                token:match('^[a-z][a-z0-9_]*%.[A-Za-z0-9_]+$')) then
                return failure('syntax',line,nil,'expected key = value')
            end
            if base and (bounds[base] or base=='id' or base=='format' or base=='version' or
                base=='name' or base=='tile' or base=='image' or base=='group' or
                base=='item' or base:match('^item%.')) then
                return failure('invalid_condition',line,key,'conditions require terrain, actors or buildings')
            end
            if token=='citizen' or token=='creature' then
                spec.actor_rules=spec.actor_rules+1
                if token=='creature' then spec.dynamic=spec.dynamic or key end
            end
            if token=='keep' or token=='citadel' or token=='decor' or token=='rooms' or token=='interior' or token=='goods' or token=='habitat' or token=='wild' or token=='forest' or token=='arbor' or token=='canopy' or token=='orchard' or token=='grove' or token=='meadow' or token=='optics' or token=='wake' or token=='climate' or token=='river' or token=='contact' or token=='surface' or token=='smoke' or token=='sky' then
                local r=reqscript('internal/anvilweave/ascii-v1/'..token).parse(key)
                if not r then
                    return failure('invalid_condition',line,key,'invalid '..token..' kind or parameters')
                end
                if token=='keep' and r.kind=='ward' then
                    wards=wards+1
                    if r.pin then
                        if r.part=='zone' then zones=zones+1 else tiles=tiles+1 end
                        if zones>WARD_ZONES or tiles>WARD_TILES then
                            return failure('rule_limit',line,key,'maximum 4096 pinned tiles and 2048 zones')
                        end
                    end
                end
                spec.transform=spec.transform or key
                if token=='orchard' then
                    if not number(value,0,65535) then
                        return failure('invalid_index',line,key,'orchard needs one static top-left index')
                    end
                    if r.kind=='tree' then spec.rectangles[key]={w=3,h=3} end
                end
                if (token=='interior' or token=='goods' or token=='habitat') and not number(value,0,65535) then
                    return failure('invalid_index',line,key,token..' rules need one static tile')
                end
                if token=='keep' and r.w then spec.rectangles[key]={w=r.w,h=r.h} end
                if (token=='decor' or token=='citadel') and (r.kind=='shop' or r.kind=='facade') then
                    spec.rectangles[key]={w=r.w or 3,h=r.h or 3}
                end
                if (token=='rooms' or token=='decor' or token=='citadel' or token=='keep' or token=='wild') and not number(value,0,65535)
                    and not (r.animated and value:match('^[%d,]+@%d+$')) then
                    return failure('invalid_index',line,key,'this '..token..' rule needs a static tile')
                end
                if token=='forest' then
                    local animated=r.kind=='flame' or r.kind=='ember' or r.kind=='drop'
                    if not number(value,0,65535) and not (animated and value:match('^[%d,]+@%d+$')) then
                        return failure('invalid_index',line,key,'only flame, ember and drop accept timed frames')
                    end
                    if r.kind=='tree' or r.kind=='damaged' or r.kind=='burning' or r.kind=='dead' then
                        spec.rectangles[key]={w=5,h=5}
                    end
                    spec.particle_key=key
                end
                if token=='arbor' then
                    if not number(value,0,65535) and not (r.kind=='pick' and value:match('^[%d,]+@%d+$')) then
                        return failure('invalid_index',line,key,'arbor accepts static art or timed picking frames')
                    end
                    if r.kind=='tree' then spec.rectangles[key]={w=5,h=5}
                    elseif r.kind=='fall' then spec.rectangles[key]={w=10,h=6} end
                end
                if token=='canopy' then
                    local work=r.kind=='harvest' or r.kind=='fell'
                    if not number(value,0,65535) and not (work and value:match('^[%d,]+@%d+$')) then
                        return failure('invalid_index',line,key,'canopy accepts single indices or timed work frames')
                    end
                    if r.kind=='tree' then spec.rectangles[key]={w=5,h=5} end
                end
                if token=='smoke' or token=='grove' or token=='orchard' or token=='canopy' then spec.particle_key=key end
                if r.wind=='auto' then spec.auto_wind=spec.auto_wind+1 end
                spec[token]=spec[token]+1
            elseif token=='weather' then
                local selector=reqscript('internal/anvilweave/ascii-v1/weather').parse(key)
                if not selector then
                    return failure('invalid_condition',line,key,'expected rain or snow, density, wind and valid timing')
                end
                spec.transform=spec.transform or key
                spec.particle_key=key
                if selector.wind=='auto' then spec.auto_wind=spec.auto_wind+1 end
                spec.weather=spec.weather+1
                spec.fx_tracks=math.max(spec.fx_tracks,selector.track or 1)
            elseif token=='effect' or token=='light' then
                local path=token=='effect' and 'effects' or 'light'
                local selector=reqscript('internal/anvilweave/ascii-v1/'..path).parse(key)
                if not selector then
                    return failure('invalid_condition',line,key,token=='effect'
                        and 'choose one event, flow or spell and a valid style' or 'expected zone with optional time and alpha')
                end
                spec.transform=spec.transform or key
                if token=='light' then
                    spec.lights=spec.lights+1
                    if selector.time then spec.timed=true end
                else
                    if selector.occlude then spec.wall_glows=spec.wall_glows+1 end
                    spec.fx_rules=spec.fx_rules+1
                    if selector.spell then
                        spec.spell_tokens[selector.spell]=true
                        spec.spells=spec.spells+1
                    end
                    spec.fx_tracks=math.max(spec.fx_tracks,selector.track or 1)
                    if selector.front then spec.fronts=spec.fronts+1 end
                    if selector.reach then spec.travelling=spec.travelling+1 end
                    if selector.style=='glow' then
                        spec.glows=spec.glows+1
                    elseif selector.style~='still' then
                        spec.particles=spec.particles+1
                        spec.particle_key=key
                    end
                end
            elseif token=='projectile' then
                local selector=reqscript('internal/anvilweave/ascii-v1/projectile').parse(key)
                if not selector then
                    return failure('invalid_condition',line,key,'expected projectile with item, ammo, dir or trail')
                end
                spec.transform=spec.transform or key
                spec.projectiles=spec.projectiles+1
                if selector.dir=='auto' then spec.rotate_projectile=key end
                if selector.dir then spec.directions=spec.directions+1 end
                if selector.trail then spec.trails=spec.trails+1 end
            elseif base then
                local valid,advanced=classify(spec,base,body,key)
                if not valid then
                    return failure('invalid_condition',line,key,advanced or 'use citizen[move:n], e, s, w or idle')
                end
                if advanced then extended=extended or key end
                if #key>96 then long_key=long_key or key end
            end
            local ok,code,detail=field(spec,line,key,value,wards==spec.rule_count+1)
            if not ok then return nil,code,detail end
        end
    end
    -- The format declaration is allowed after any rule.
    if (large or spec.rule_count>MAX_RULES) and
        (spec.format~=10 or wards~=spec.rule_count or tiles+zones==0) then
        return failure(large and 'too_large' or 'rule_limit',nil,nil,'extended limits require a pinned ward-only format 10 pack')
    end
    spec.ward_tiles=tiles
    if spec.transform and spec.format<10 then
        return failure('format_required',spec.lines[spec.transform],spec.transform,'add format = 10')
    end
    if spec.particle_key and (spec.tw>1023 or spec.th>1023) then
        return failure('range',spec.lines[spec.particle_key],spec.particle_key,'moving particles require tile sides <= 1023')
    end
    if spec.rotate_projectile and (spec.tw>1023 or spec.th>1023) then
        return failure('range',spec.lines[spec.rotate_projectile],spec.rotate_projectile,'auto rotation requires tile sides <= 1023')
    end
    if spec.rig and spec.format<9 then
        return failure('format_required',spec.lines[spec.rig],spec.rig,'add format = 9')
    end
    if spec.stage and spec.format<8 then
        return failure('format_required',spec.lines[spec.stage],spec.stage,'add format = 8')
    end
    if spec.portrait and spec.format<7 then
        local key=spec.portrait
        if key:match('^citizen%[move:[ns][ew]%]$') then
            return failure('invalid_condition',spec.lines[key],key,'diagonal movement requires format = 7')
        end
        return failure('format_required',spec.lines[key],key,'add format = 7')
    end
    if spec.dynamic and spec.format<6 then
        return failure('format_required',spec.lines[spec.dynamic],spec.dynamic,'add format = 6')
    end
    if spec.motion and spec.format<5 then
        return failure('invalid_index',spec.lines[spec.motion],spec.motion,'animated rectangles require format = 5')
    end
    if spec.structure and spec.format<5 then
        return failure('format_required',spec.lines[spec.structure],spec.structure,'add format = 5')
    end
    if spec.modern and spec.format<4 then
        return failure('format_required',spec.lines[spec.modern],spec.modern,'add format = 4')
    end
    if long_key and spec.format<3 then
        return failure('syntax',spec.lines[long_key],long_key,'maximum 96 bytes before format 3')
    end
    if extended and spec.format<3 then
        return failure('format_required',spec.lines[extended],extended,'add format = 3')
    end
    if spec.advanced and spec.format<2 then
        return failure('format_required',spec.lines[spec.advanced],spec.advanced,'add format = 2')
    end
    if not valid_id(spec.id) then return failure('invalid_id',nil,'id','set a lowercase pack ID') end
    if spec.rule_count==0 then return failure('no_rules',nil,nil,'add a mapping such as floor=0') end
    spec.name=spec.name or spec.id
    return spec
end

local function side(n)
    return math.type(n)=='integer' and n>=1 and n<=2048
end
function check_image(spec,bytes)
    if type(spec)~='table' or not side(spec.tw) or not side(spec.th) or type(spec.rules)~='table' then
        return failure('argument',nil,nil,'expected a parsed manifest')
    end
    local lines=spec.lines or {}
    local function bad(code,key,info) return failure(code,lines[key],key,info) end
    if type(bytes)~='string' then return bad('missing','image','PNG unavailable') end
    if #bytes>8388608 then return bad('too_large','image','maximum 8 MiB') end
    if #bytes<33 or bytes:sub(1,16)~='\137PNG\r\n\26\n\0\0\0\13IHDR' then
        return bad('invalid_png','image','expected a PNG header')
    end
    -- Match native atlas geometry. CRC and pixel decoding remain with SDL.
    local w,h=string.unpack('>I4I4',bytes,17)
    if not side(w) or not side(h) then return bad('dimensions','image','expected sides of 1-2048 pixels') end
    if w%spec.tw~=0 or h%spec.th~=0 then
        return bad('dimensions','tile',('%dx%d image does not divide into %dx%d tiles'):format(w,h,spec.tw,spec.th))
    end
    local columns,rows=w//spec.tw,h//spec.th
    local count=columns*rows
    if count>65536 then return bad('dimensions','tile','maximum 65536 tiles') end
    local first
    for key,index in pairs(spec.rules) do
        local invalid=math.type(index)~='integer' or index<0 or index>=count
        local size=spec.rectangles and spec.rectangles[key]
        if size and not invalid then
            invalid=index%columns+size.w>columns or index//columns+size.h>rows
        end
        local seq=spec.effects and spec.effects[key] or spec.tracks and spec.tracks[key]
        if seq then
            for _,tile in ipairs(seq.frames) do
                if tile>=count or size and (tile%columns+size.w>columns or tile//columns+size.h>rows) then
                    invalid=true;break
                end
            end
        end
        if invalid then
            if not first or (lines[key] or math.huge)<(lines[first] or math.huge) then first=key end
        end
    end
    if first then
        if spec.rectangles and spec.rectangles[first] then
            return bad('rectangle_bounds',first,('rectangle must fit a %dx%d grid'):format(columns,rows))
        end
        return bad('invalid_index',first,('expected 0-%d for %dx%d tiles'):format(count-1,columns,rows))
    end
    spec.columns=columns
    return count
end
