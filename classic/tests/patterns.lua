-- Stock Lua 5.3. Real text parser, selector compiler, variant provider and
-- fallback remapper. No game script loader, native renderer or display.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local tick=0
local clock={tick=function() return tick end}
local block={tiletype={},designation={},occupancy={}}
local host={tile_block=function() return block end}
local df={tiletype_shape={[0]='FLOOR',FLOOR=0,[1]='WALL',WALL=1},
    tiletype_material={[0]='STONE',STONE=0},
    tiletype={attrs={[0]={shape=0,material=0},[1]={shape=1,material=0}}}}
local function script(file)
    local env=setmetatable({df=df,reqscript=function(key)
        if key=='internal/anvilweave/host-time' then return clock end
        if key=='internal/anvilweave/hosts' then return host end
        error(key)
    end},{__index=_G})
    assert(loadfile(dir..'/../'..file..'.lua','t',env))()
    return env
end
local manifest,patterns,mapping=script('manifest'),script('patterns'),script('mapping')
local function parse(text)
    return manifest.parse(text,'test_pack')
end
local function valid(body)
    return assert(parse('format=2\n'..body))
end
local function reject(body,reason,line)
    local spec,why,detail=parse(body)
    assert(not spec and why==reason and detail:find('line '..line,1,true),body..' '..tostring(why))
end
local function header(w,h)
    return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',w,h)..string.rep('\0',9)
end
local function repeated(n,sep)
    return ('0'..sep):rep(n-1)..'65535'
end

-- Format 1 stays on its physical-index path. Advanced syntax must opt in.
local basic=assert(parse('floor=0'))
local aliases,wrap,track=patterns.prepare(basic,basic.rules)
assert(aliases==basic.rules and not wrap and not track)
reject('floor=0|1','format_required',1)
reject('format=1\nwall=0,1@8','format_required',2)
reject('floor[outside:no]=0\nformat=1','format_required',1)
assert(parse('wall=0,1@8\nformat=2'))
for _,case in ipairs{
    {'0,1@0','animation_speed'},{'0,1@1201','animation_speed'},
    {'0,1@1.5','invalid_sequence'},{'0,1','invalid_sequence'},
    {'0|1@3','invalid_sequence'},{'0|1,2@3','invalid_sequence'},
    {'0|','invalid_index'},{'|1','invalid_index'},{'0||1','invalid_index'},
    {'0,,1@2','invalid_index'},{'0,@2','invalid_index'},{'0@9','sequence_length'},
    {'65536|0','invalid_index'},{'0,65536@1','invalid_index'},
    {repeated(65,'|'),'sequence_length'},{repeated(65,',')..'@1','sequence_length'},
} do reject('format=2\nwall='..case[1],case[2],2) end
for _,selector in ipairs{'citizen','item','item.BAR','opacity','id','tile'} do
    reject('format=2\n'..selector..'[outside:yes]=0','invalid_condition',2)
end
local largest=valid('tile=1\nwater='..repeated(64,',')..'@1200\nwall='..repeated(64,'|'))
assert(manifest.check_image(largest,header(256,256))==65536)
assert(largest.effects.water.ticks==1200 and #largest.effects.wall.frames==64)
-- Check each frame, including each possible position of a bad non-leading
-- index, rather than merely checking the first tile used for preflight.
for _,sep in ipairs{',','|'} do
    local frames={}
    for i=1,64 do frames[i]=0 end
    for i=1,64 do
        frames[i]=2
        local text='wall='..table.concat(frames,sep)..(sep==',' and '@1' or '')
        local spec=valid('floor=0\n'..text..'\nwater=0,2@10')
        local n,why,detail=manifest.check_image(spec,header(32,16))
        assert(not n and why=='invalid_index' and detail:find('line 3 (wall)',1,true),i)
        frames[i]=0
    end
end

-- Independent, byte-exact comparison of all fields in the 12-byte commands.
local function packet(i,x)
    return string.pack('<I2I2I2I2I2BB',x or 401,293,8,12,i,63,179)
end
local anim=valid('tile=1\nfloor=0,65535,7@2\nwall=65535\nwater=9,10@1\nopen=0')
assert(manifest.check_image(anim,header(256,256))==65536)
local keys,_,timeline=patterns.prepare(anim,anim.rules)
assert(timeline.size==4 and timeline.changes==0)
local src=packet(keys.floor)..packet(keys.wall,409)..packet(keys.open,417)
local scene={layers={[-3]=src,[8]=packet(keys.water),[1]=''}}
local last,prev
for _,time in ipairs{0,0,1,2,3,4,5,6,6,7,13,2,2,1,0,3000000000} do
    tick=time
    scene.output='cached'
    local before=timeline.changes
    local drawn=assert(timeline.apply(scene))
    local floor=({0,65535,7})[(time//2)%3+1]
    local water=9+time%2
    assert(drawn[-3]==packet(floor)..packet(65535,409)..packet(0,417))
    assert(drawn[8]==packet(water) and drawn[1]=='')
    assert(scene.layers[-3]==src and scene.layers[8]==packet(keys.water))
    local same=prev and prev.floor==floor and prev.water==water
    if same then
        assert(drawn==last and scene.output=='cached' and timeline.changes==before)
    else
        assert(drawn~=last and not scene.output and timeline.changes==before+1)
    end
    last,prev=drawn,{floor=floor,water=water}
end
local before=timeline.changes
scene.layers={[0]=packet(keys.open,999)}
assert(timeline.apply(scene)[0]==packet(0,999) and timeline.changes==before)
local slow,_,slowtrack=patterns.prepare(largest,{water=0})
local stream={layers={[0]=packet(slow.water)}}
for _,time in ipairs{0,1199,1200,75599,75600,76799,76800,75600,0} do
    tick=time
    assert(slowtrack.apply(stream)[0]==packet(time//1200%64==63 and 65535 or 0))
end

-- Position-derived variants must be independent of read order, view origin,
-- projection, camera panning, and whether a channel also has animations.
local variants=valid('tile=1\nwall=0|1|2|65535\ncitizen=0|1|2|65535\nitem=65535')
local function pick(spec,rule)
    local keys,adapt,moving=patterns.prepare(spec,spec.rules)
    assert(not moving)
    local removed={'u91'}
    local read=adapt(function(p)
        if p.empty then return nil,removed end
        return {{x=p.x,y=p.y,z=p.z,id=p.id,index=keys[rule]}},removed
    end)
    local rows,ids=read{empty=true}
    assert(not rows and ids==removed)
    return function(p)
        local list,deleted=read(p)
        assert(deleted==removed)
        return list[1].index
    end
end
local ground,person=pick(variants,'wall'),pick(variants,'citizen')
assert(pick(variants,'item')({x=1,y=2,z=3})==65535)
local known,people,coverage={},{},{}
for x=1,256 do
    known[x]=ground{x=x,y=21,z=4,left=1}
    people[x]=person{x=44,y=22,z=4,id='u'..x}
    coverage[known[x]]=true
end
assert(coverage[0] and coverage[1] and coverage[2] and coverage[65535])
local reread=pick(valid('wall=0|1|2|65535'), 'wall')
for x=256,1,-1 do
    assert(reread{x=x,y=21,z=4,left=x-2}==known[x])
    assert(person{x=2*x,y=x,z=9,id='u'..x}==people[x])
end

-- Use the actual terrain compiler with simultaneous static, animated and
-- variant rules sharing a single compact palette. Hidden cells never draw.
local mixed=valid('tile=1\nfloor=65535\nfloor[outside:yes]=0,1@4\nwall=0|1|2|65535\ncitizen=0|1')
assert(mixed.animations==1 and mixed.variants==2 and mixed.conditions==1)
local rules={}
for k,v in pairs(mixed.rules) do if k~='citizen' then rules[k]=v end end
local logical,adapt,active=patterns.prepare(mixed,rules)
local supply=adapt(assert(mapping.compile{rules=logical,lines=mixed.lines}))
for x=0,3 do
    block.tiletype[x]={[0]=x==1 and 1 or 0}
    block.occupancy[x]={[0]={building=0}}
    block.designation[x]={[0]={outside=x==2,hidden=x==3,flow_size=0}}
end
local rows=supply{x1=0,y1=0,x2=3,y2=0,z=4}
assert(#rows==3)
local data=packet(rows[1].index)..packet(rows[2].index)..packet(rows[3].index)
local stable=packet(65535)..packet(ground{x=1,y=0,z=4})
local view={layers={[0]=data}}
for _,time in ipairs{0,3,4,7,8,4} do
    tick=time
    assert(active.apply(view)[0]==stable..packet(time//4%2))
end
local _,_,actor_clock=patterns.prepare(mixed,{citizen=0})
assert(not actor_clock)

-- Reject out-of-palette and malformed commands like the native remapper.
-- A failed attempt must not leave the previous frame pinned.
for _,bad in ipairs{packet(timeline.size),packet(65535),string.rep('\0',1),string.rep('\0',9),
                    string.rep('\0',10),string.rep('\0',11),string.rep('\0',13),packet(0):rep(32769)} do
    local data,why=timeline.apply{layers={[0]=bad}}
    assert(not data and why=='animation_index')
    assert(timeline.apply(scene)[0]==packet(0,999))
end
assert(timeline.apply{layers={[0]=packet(keys.open):rep(32768)}}[0]==packet(0):rep(32768))
print('PASS patterns: clock reuse and rewind, 128 index checks, mixed selectors, stable markers, fallback remapping')
