-- Local component timings only. Run on a paused, portable Classic ASCII QA
-- copy with the AW button fully visible and no client layers active.
-- DFHack lua -f tests/fortress-idle-paint.lua test-copy
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert((...)=='test-copy' and dfhack.isSiteLoaded())
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
assert(not dfhack.screen.inGraphicsMode())
assert(df.global.pause_state and dfhack.gui.getCurFocus()[1]=='dwarfmode/Default')
local ov=require('plugins.overlay').get_state()
local gui=require('gui')
local launcher=ov.db['anvilweave-render.launcher'].widget
local layers=ov.db['anvilweave-render.layers'].widget
local banner=ov.db['anvilweave-text.translations'].widget
assert(launcher.visible() and not layers.visible() and not banner.visible())
local rect=gui.ViewRect{rect=gui.get_interface_rect()}
local f=launcher.frame_body
local function read()
 local out={}
 for y=f.y1,f.y2 do for x=f.x1,f.x2 do
  local v=dfhack.screen.readTile(x,y,false)
  out[#out+1]=table.concat({v.ch,v.fg,v.bg,tostring(v.bold)},':')
 end end
 return table.concat(out,' ')
end
assert(f.width==4 and f.height==3 and f:inClipGlobalXY(f.x1,f.y1) and f:inClipGlobalXY(f.x2,f.y2))
local before=read()
local function normal() gui.View.render(launcher,gui.Painter.new(rect)) end
local function direct() launcher:render(gui.Painter.new(rect)) end
local function cost(fn,n)
 local t=os.clock()
 for i=1,n do fn(i) end
 return (os.clock()-t)*1e6/n
end
-- Include the guards normally called by DFHack and the ordinary button
-- cadence at 50 graphical frames per second. Excludes the rest of DFHack.
local function all(i)
 if launcher.visible() then direct() end
 if i%24==0 then launcher:overlay_onupdate() end
 if layers.active() then layers:overlay_onupdate() end
 layers.visible()
 banner.visible()
end
normal()
local ref=read()
direct()
assert(read()==ref and ref==before)
for i=1,7 do
 local a,b
 if i%2==0 then a,b=cost(normal,6000),cost(direct,6000)
 else b,a=cost(direct,6000),cost(normal,6000) end
 local c=cost(all,6000)
 print('paint_us',i,a,b,c)
end
assert(read()==before,'Button changed during timing')
print('PASS parent and nested painter output, 7 rounds, 6000 iterations per case')
