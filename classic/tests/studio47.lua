-- Drive the real buttons and action dispatch on a small, simulated canvas.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local env,mods,doc,next,files,root,old,oldzip,new,newzip=
    assert(loadfile(dir..'/kit47.lua'))('ui-fixture')
local function loadmod(f)
  local m=setmetatable({},{__index=env})
  assert(loadfile(dir..'/../'..f..'.lua','t',m))()
  mods['ascii-v1/'..f]=m
  return m
end
local Class={ATTRS=function()end}
env.defclass=function()return Class end
local old_req=env.require
local codec={storage={}}
function codec.encode(x)
  local k='serialized'..tostring(#codec.storage+1)
  codec.storage[#codec.storage+1]=x
  return k
end
function codec.decode(k)
  return assert(codec.storage[tonumber(k:match('%d+'))])
end
env.require=function(k)
  if k=='gui' then return {} end
  if k=='json' then return codec end
  return old_req(k)
end
local old_rs=env.reqscript
env.reqscript=function(k)
  if k=='anvilweave-ascii' then return {studioViewport=function()return {} end} end
  return old_rs(k)
end
for _,n in ipairs{'follow','pigment','onsite','shelf'} do mods['ascii-v1/'..n]={} end
mods['ascii-v1/easel']={frame=function(t,d,p,draw)
  local function noop()end
  local function width(_,str)
    local size=0
    for _,c in utf8.codes(str) do size=size+(c<128 and 8 or 16) end
    return size
  end
  local canvas={W=1152,H=752,scale=1,box=noop,rim=noop,ink=noop,
    feature=function(_,x,y,w,h,theme,id,art) if art then assert(mods['ascii-v1/brush'].pixels(art)) end end,
    width=width,text=function(s,x,y,str,clamp,max)
      local w=math.min(width(nil,str),max or math.huge)
      assert(x+w<=s.W,str)
      assert(not str:find('Action failed'),str)
    end}
  draw(canvas)
  return true
end}
local layers=loadmod('layers')
for _,f in ipairs{'workbench','mosaic','seams','paintbox','studio'} do loadmod(f) end
local ui=loadmod('studio-ui')
local b=doc.layout.buildings[1]
local room={id='0:0',x=0,y=0,w=5,h=4,u=0,v=0,z=0,i=1,j=1,b=b,rows=b.levels[1],use='Bedroom'}
local e=setmetatable({zh=true,doc=doc,meta=next,layer=1,layers=layers.open(doc),
  history={},future={},stamp=string.char(90,32,59,255):rep(96),s=room,x=1,y=1,shared={},roof=false,
  list={room},tool='Paint',zones={['0:0']='frost'},n=1,color=1,pointer=function(self)return self.mx,self.my end},{__index=Class})
e:activate(1)
local frames,actions=0,0
local function show()
  for _,lang in ipairs{false,true} do
    e.zh=lang
    assert(ui.render({screen=e},nil,nil,nil))
    frames=frames+1
    for i,v in ipairs(e.buttons) do
      assert(v.x>=0 and v.y>=0 and v.x+v.w<=1152 and v.y+v.h<=752)
      for j=1,i-1 do
        local z=e.buttons[j]
        assert(v.x>=z.x+z.w or z.x>=v.x+v.w or v.y>=z.y+z.h or z.y>=v.y+v.h,
               table.concat({e.page,v.op,tostring(v.a),z.op,tostring(z.a)},' '))
      end
    end
  end
end
local function has(op,a)
  for _,v in ipairs(e.buttons) do if v.op==op and v.a==a then return v end end
end
local function click(op,a)
  show()
  local v=assert(has(op,a),e.page..' missing '..op..'/'..tostring(a))
  e.mx,e.my=v.x+v.w/2,v.y+v.h/2
  e:onInput{_MOUSE_L=true}
  actions=actions+1
end
e:action('maker')
click('history');click('selectVersion',2);click('selectVersion',1);assert(e.page=='compare')
click('applyDelta');assert(e.message=='missing_delta');print('PASS apply before export',e.message)
click('exportDelta');assert(e.message=='exportDelta_ok')
click('applyDelta');assert(e.message=='applyDelta_ok')
local exported=e.comparison.delta
click('history');click('deltas');click('applyDelta',exported);assert(e.message=='applyDelta_ok')
click('history');click('compare');click('rollback')
assert(e.confirm=='rollback')
click('rollback')
assert(e.page=='history' and e.message=='rollback_ok' and #e.versions==3)
assert(files[root..old]==oldzip and files[root..new]==newzip)
click('selectVersion',1);click('selectVersion',2);show();assert(not has('rollback'))
click('history');click('selectVersion',1);click('selectVersion',3);show();assert(has('rollback'))
e:action('manage')
click('effects');click('clip');assert(e.message=='clip_base')
click('brightness',10);click('contrast',-10);click('saturation',-10);click('warmth',10)
click('effect','glow');click('strength',-10);click('rough');click('seam',2)
click('effects_enabled');assert(e.layers[1].effects_disabled)
click('effects_reset');assert(not e.layers[1].effect and e.layers[1].seam==2)
click('undo');click('redo');click('original');click('manage');click('layer',2)
click('effects');click('clip');assert(e.layers[2].clip)
e:action('mix')
click('stencil');click('params')
click('adj_bias',10);click('adj_contrast',-10);click('adj_opacity',-10)
click('expandArt');click('adj_variation',-5);click('size',4);click('variant',1)
click('presets');click('choosePreset',2);click('presetName')
e:onInput{_STRING=65};e:onInput{SELECT=true};click('writePreset');assert(e.message=='preset_saved')
click('readPreset');assert(e.recipe.style=='extend' and e.sample.w==4)
click('defaults');click('presets');click('choosePreset',2);click('removePreset');assert(e.confirm=='removePreset')
click('choosePreset',1);assert(not e.confirm);click('choosePreset',2);click('removePreset');click('removePreset')
assert(e.message=='preset_removed')
click('params');click('mix');click('style','grain');click('stencil');click('size',3);click('useMix')
assert(e.motif.w==3);e:action('mix');show()
assert(e.recipe.stencil and has('stencil'))
click('stencil');show()
assert(not e.recipe.stencil and not has('stencil') and e.motif and e.motif.w==3)
print('PASS cleared stencil with multi-tile brush')
assert(frames==140 and actions==66)
print('PASS studio47 simulated input, 140 localized layouts and 66 clicks')

-- A motif adds a second toolbar row. All eight layer buttons must
-- remain individually clickable at the minimum supported width.
mods['ascii-v1/onsite'].draw=function() return true end
e.page,e.capacity='direct',4096
while #e.layers<8 do e.layers[#e.layers+1]={tiles={},mask={}} end
show()
local pave,first=assert(has('tool','Pave')),assert(has('layer',1))
assert(pave.x+pave.w+8<=first.x and has('layer',8))
print('PASS narrow 8-layer map, pattern brush, bilingual toolbar')
