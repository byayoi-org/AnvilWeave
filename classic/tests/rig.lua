-- Offline format 9 keys, including the maximum duration, mixed global and
-- per-unit sequences, compact palette remap and corrupt configuration.
local folder=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local tick=0
local function module(name)
    local m=setmetatable({reqscript=function(k)
        assert(k:match('/host%-time$'))
        return {tick=function()return tick end}
    end},{__index=_G})
    assert(loadfile(folder..name..'.lua','t',m))()
    return m
end
local rig,manifest,patterns=module('rig'),module('manifest'),module('patterns')
local function parse(text)
    return manifest.parse(text..'\nformat=9\ntile=1','bench')
end
local head='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',16,16)..string.rep('\0',9)
local invalid=0
for _,k in ipairs{'creature=0:1:0:0,','creature=4:1:0','citizen=0:0:0:0','creature=9:1201:1:1',
    'citizen=1:2:-17:2','creature=0:2:16:17','creature=65536:1:0:0','creature=1:1:0:0|1:2:2:2',
    'item=0:1:0:0','building.Workshop=0:1:0:0','wall=0:1:0:0','creature[play:loop]=0,1@1',
    'creature[pose:dead,bone:HD]=0','creature[pose:dead,part:head]=0','creature[phase:strike,combat:parry]=0',
    'creature[phase:recover,action:work]=0','creature[part:tail,parent:tail]=1','creature[part:wings,parent:mane]=1',
    'creature=1:1:0:0'..(',1:1:0:0'):rep(32)} do
    assert(not parse(k),k)
    invalid=invalid+1
end
local bad=assert(parse('creature[span:2x2]=0:1:0:0,15:2:0:0'))
local ok,why=manifest.check_image(bad,head)
assert(not ok and why=='rectangle_bounds')
local text='creature=0:1200:16:-16'..(',1:1200:0:0'):rep(31)
local big=assert(parse(text))
assert(big.tracks.creature.duration==38400 and big.keyframes==32)
local long={body={track=big.tracks.creature,index=0}}
assert(rig.sample(long,38399).body.index==1)
assert(rig.sample(long,38400).body.index==0)
-- A terminal overlay may follow the entire ten-joint chain. Request it
-- first so the depth guard is exercised even when hash iteration varies.
local chain={'body','torso','hands','face','forelegs','hindlegs','wings','tail','mane','saddle','markings'}
local hierarchy,rows,keys={},{},{}
for i,slot in ipairs(chain) do
    local parent=chain[i-1]
    keys[i]='creature[part:'..slot..(parent and ',parent:'..parent or '')..']'
    rows[i]=keys[i]..'=0:1:1:-1'
end
local tree=assert(parse(table.concat(rows,'\n')))
assert(tree.joints==10)
for i,slot in ipairs(chain) do
    hierarchy[slot]={index=0,parent=chain[i-1],track=tree.tracks[keys[i]]}
end
setmetatable(hierarchy,{__pairs=function()return next,{markings=true},nil end})
local last=rig.sample(hierarchy,0).markings
assert(last.dx==11 and last.dy==-11)
local a=assert(parse([[creature=0:3:16:-16,4:7:-16:16
creature[part:wings,parent:body,play:once]=1:2:0:-1,2:5:8:0
creature[part:face,parent:body]=10,11@2
creature[part:tail,parent:wings]=4|5|6]]))
assert(manifest.check_image(a,head)==256)
local ids,wrap,animation=patterns.prepare(a,a.rules)
local body='creature'
local wing='creature[part:wings,parent:body,play:once]'
local face='creature[part:face,parent:body]'
local tail='creature[part:tail,parent:wings]'
local layers={body={track=a.tracks[body],index=ids[body]},wings={track=a.tracks[wing],
    index=ids[wing],play='once',parent='body'},face={index=ids[face],parent='body'},
    tail={index=ids[tail],parent='wings'}}
local f=wrap(function()
    local p=rig.sample(layers,tick)
    local x=tick%10
    local u=x<3 and (16-32*x/3) or (-16+32*(x-3)/7)
    local d=math.floor(u+0.5)
    assert(p.body.dx==d and p.body.dy==-d)
    assert(p.face.dx==d and p.tail.dx==d+math.min(tick,2)*4)
    local rows={}
    for k,v in pairs(p) do rows[#rows+1]={id=k,index=v.index} end
    return rows
end)
local variant
for i=0,8191 do
    tick=i
    local raw={}
    for _,row in ipairs(f()) do raw[row.id]=string.pack('<I8I2I2',0,row.index,0) end
    local pixels=assert(animation.apply{layers=raw})
    local function tile(k)return string.unpack('<I2',pixels[k],9) end
    assert(tile('body')==(i%10<3 and 0 or 4))
    assert(tile('wings')==(i<2 and 1 or 2))
    assert(tile('face')==10+(i//2)%2)
    variant=variant or tile('tail')
    assert(tile('tail')==variant and variant>=4 and variant<=6)
end
assert(not pcall(rig.sample,{a={index=1,parent='b'},b={index=2,parent='a'}},42))
assert(rig.sample({x={index=2,parent='absent'}},5).x.dx==0)
print(('PASS 8192 mixed timeline samples, 38400-tick loop, single play, nested offsets, %d invalid inputs and guard rails'):format(invalid+1))
