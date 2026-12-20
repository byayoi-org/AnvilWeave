-- Real launcher, registry, catalog, screen routing and glyphs. Only DFHack's
-- widgets, site storage and texture handles are simulated.
SC_WORLD_UNLOADED,SC_MAP_LOADED,SC_MAP_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,7,8
NEWLINE={}
COLOR_BLACK,COLOR_GREY,COLOR_WHITE,COLOR_YELLOW,COLOR_CYAN=0,7,15,14,3
COLOR_LIGHTCYAN,COLOR_LIGHTRED,COLOR_LIGHTGREEN=11,12,10
local site,modules,graphics=nil,{},false
local writes,calls,textures,refuse=0,0,0,false
local function loaded() return site~=nil end
dfhack={
    onStateChange={},isMapLoaded=loaded,isSiteLoaded=loaded,world={isFortressMode=loaded},
    printerr=error,
    persistent={
        getSiteData=function(k,fallback) if site[k]==nil then return fallback end return site[k] end,
        saveSiteData=function(k,v)
            if refuse then return false end
            writes=writes+1
            site[k]=v
        end,
        deleteSiteData=function(k) writes=writes+1;site[k]=nil end,
    },
    screen={inGraphicsMode=function() return graphics end},
    textures={
        createTileset=function(pixels,w,h,tw,th)
            assert(#pixels==w*h and tw==8 and th==12)
            local handles={}
            for i=1,w*h//(tw*th) do textures=textures+1;handles[i]=textures end
            return handles
        end,
        getTexposByHandle=function(h) assert(h>0 and h<=textures);return h end,
    },
}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local function change(next_site)
    site=next_site
    local event=site and SC_MAP_LOADED or SC_MAP_UNLOADED
    dfhack.onStateChange.anvilweave(event)
    dfhack.onStateChange.anvilweave_ui(event)
end

local widget={}
function widget:show() return self end
function widget:raise() return self end
function widget:updateLayout() end
function widget:dismiss() self:onDismiss() end
function widget:callback(name) return function(...) return self[name](self,...) end end
function widget:onInput() return false end
function widget:getMousePos() return self.x,self.y end
function widget:getIdxUnderMouse() end
function widget:addviews(views)
    for _,child in ipairs(views) do
        child.parent_view=self
        if child.view_id then self.subviews[child.view_id]=child end
    end
end
function widget:setText(text) self.text=text end
function widget:scrollTabIntoView() end
function widget:setChoices(choices,pos) self.parent_view.item=choices[pos] and choices[pos].item end
function defclass(_,base)
    local cls={ATTRS=function() end,super=base}
    cls.__index=cls
    return setmetatable(cls,{__index=base,__call=function(c,obj)
        obj.subviews={}
        obj.frame_body={width=92,height=30}
        setmetatable(obj,c)
        if obj.init then obj:init() end
        return obj
    end})
end
local function view(o) return setmetatable(o,{__index=widget}) end
local aw=reqscript('anvilweave')
local rt=reqscript('internal/anvilweave/runtime')
local function action() calls=calls+1 end
aw.register('alpha',{version='1.0.0',config={enabled={default=true}},
    ui={tools={title='Toolkit',buttons={{label='Run',action=action}}}}})
aw.register('missing_mod',{version='1.0.0',requires={missing_lib='*'},config={on={default=true}}})
aw.register('helper',{version='1.0.0',optional={missing_mod='*'}})
assert(not modules['internal/anvilweave/center-home'] and not package.loaded.gui)
package.loaded.gui={ZScreen=widget}
package.loaded['gui.widgets']=setmetatable({Window=widget,Widget=widget},{__index=function() return view end})
package.loaded['gui.dialogs']={}
local center=aw.show()
local model=reqscript('internal/anvilweave/center-index')
local home=reqscript('internal/anvilweave/center-home')
local manager=reqscript('internal/anvilweave/manager')
local function dashboard() return assert(center.subviews.home) end
local function detail(id)
    local w=assert(center.subviews.manager)
    assert(not center.subviews.home and w.pages[w.page].id==id)
    return w
end
local function back()
    local link=center.subviews.manager.subviews.home_link
    assert(link.key=='CUSTOM_CTRL_O')
    link.on_activate()
    return dashboard()
end
local function press(k) assert(dashboard():onInput({[k]=true}),k) end
local function click(x,y)
    local h=dashboard()
    h.x,h.y=x,y
    press('_MOUSE_L')
    h.x,h.y=nil,nil
end
local function click_group(i)
    local b=dashboard():geometry()
    click(1,b.top+(i-1)*b.group_step)
end
local function click_meter(i)
    local meter=dashboard():geometry().meters[i]
    click(meter.x+meter.w//2,1)
end
local function click_entry()
    local h=dashboard()
    local b=h:geometry()
    click(b.split+3,b.top+(h.index-h.first)*b.step)
end
local function magnifier()
    click(dashboard():geometry().find+1,1)
end
local function footer(i)
    local b=dashboard():geometry()
    click(b.actions*(i-1)+1,b.h-2)
end
local function select_row(page,owner,key)
    local h=dashboard()
    for i,r in ipairs(h.rows) do
        if r.page==page and r.owner==owner and r.key==key then h:select(i);return r end
    end
    error('No shortcut for '..page..' / '..tostring(owner))
end

-- Draw coordinates and ASCII clipping must remain valid even at minimum sizes.
local function painter(w,h,cells)
    local dc={chars={},tiles=0}
    function dc:seek(x,y)
        assert(x>=0 and x<w and y>=0 and y<h,'draw outside window')
        self.x,self.y=x,y
        return self
    end
    function dc:fill(x1,y1,x2,y2,pen)
        assert(x1>=0 and x1<=x2 and x2<w and y1>=0 and y1<=y2 and y2<h)
        assert(pen.tile>0)
        if cells then
            for y=y1,y2 do for x=x1,x2 do cells[y*w+x]=pen.tile end end
        end
    end
    function dc:string(s,pen)
        assert(self.x+#s<=w and not s:find('[\128-\255]'),'unclipped or non-native text')
        self.chars[#self.chars+1]=s
        if cells and cells.header and self.y==0 then
            for i=1,#s do cells.header[self.x+i-1]=s:sub(i,i) end
            if s=='|' then assert(pen==COLOR_YELLOW) end
        end
    end
    function dc:tile(ch,pos)
        assert(pos>0 and self.x<w)
        if cells then cells[self.y*w+self.x]=pos end
        if cells and cells.header and self.y==0 then cells.header[self.x]=string.char(ch) end
        self.tiles=self.tiles+1
        self.x=self.x+1
    end
    return dc
end
local function paint(w,h,cells)
    local dc=painter(w,h,cells)
    local panel=dashboard()
    panel.frame_body={width=w,height=h}
    local before=textures
    panel:onRenderBody(dc)
    assert(textures==before,'paint allocated textures')
    return table.concat(dc.chars,' '),dc.tiles
end

local h=dashboard()
-- The full header width must remain clickable, including the space returned
-- by a collapsed search field and the last column of each resized counter.
local function check_header(b)
    local span=b.searching and b.field or b.find
    assert(#b.meters==(span==0 and 0 or 3))
    local next_x=0
    for i,m in ipairs(b.meters) do
        assert(m.x==next_x and (m.w==span//3 or m.w==(span+2)//3))
        next_x=m.x+m.w
        for _,x in ipairs{m.x,next_x-1} do
            local area,num=h:hit(x,1,b)
            assert(area=='meter' and num==i)
        end
    end
    assert(next_x==span)
    if b.searching then
        assert(b.find-b.field>=23)
        if b.find<59 then
            assert(b.field==0)
        else
            assert(b.field>=36 and #b.meters==3)
        end
        assert(h:hit(b.field,1,b)=='field' and h:hit(b.find-1,1,b)=='field')
    end
    assert(h:hit(b.find,1,b)=='search' and h:hit(b.close-1,1,b)=='search')
    assert(h:hit(b.close,1,b)=='close' and h:hit(b.w-1,1,b)=='close')
end
assert(not h.info.loaded and h.info.registered==3 and h.info.blocked==1 and h.info.warnings==1)
assert(h.rows[1].owner=='missing_mod' and h.rows[1].state=='BLOCKED' and h.rows[2].state=='WARNING')
assert(h.info.groups[3].rows[1].page=='conflicts' and not h.info.groups[3].rows[1].locked)
assert(select_row('settings').locked)
press('SELECT')
assert(h.error and h==dashboard())
assert(not select_row('diagnostics','missing_mod').locked)
press('SELECT')
local diag=detail('diagnostics')
assert(diag.scope=='missing_mod' and diag.item.state=='BLOCKED' and diag.item.detail:find('missing_lib',1,true))
diag.subviews.repair_open.on_activate()
local advice=detail('repair')
assert(advice.item.issue.target=='missing_lib' and advice.item.action=='Diagnose')
advice:submit()
assert(detail('diagnostics').scope=='missing_mod' and writes==0 and calls==0)
h=back()
press('CUSTOM_CTRL_L')
assert(h.state.lang=='zh-cn' and not h.supported)
local text,tiles=paint(92,30)
assert(text:find('Overview') and text:find('Using English') and tiles==0)
assert(not home.heading('zh-cn','mods','Test',90))
assert(writes==0 and calls==0)
local A,B={},{}
change(A)
assert(not manager.view)
local m=aw.mod('helper')
m:toggle('enabled','启用模组',true)
m:slider('frequency','触发频率',1,100,50)
m:option('probe',{default=true},function() action();return true end,action)
center=aw.show('home')
h=dashboard()
assert(h.info.loaded and h.state.lang=='en' and h.info.version==aw.VERSION)
assert(paint(90,28):find('Versions and requirements',1,true))
assert(not paint(54,19):find('Versions and requirements',1,true))
local groups,paths={},{}
for _,g in ipairs(h.info.groups) do
    assert(not groups[g.id]);groups[g.id]=true
    for _,r in ipairs(g.rows) do
        assert(not r.locked and (r.owner~='missing_mod' or r.page=='diagnostics'))
        if not r.owner and not r.extension then paths[r.page]=true end
    end
end
local n=0
for _,p in ipairs(reqscript('internal/anvilweave/catalog').pages()) do
    if not p.owner then assert(paths[p.id],p.id);n=n+1 end
end
assert(n==34 and paths.plans and paths.repair and paths.watch and paths.conflicts and paths.impact and #h.info.groups==6)
press('KEYBOARD_CURSOR_LEFT')
assert(h.state.group==6)
press('CUSTOM_CTRL_T')
assert(h.state.group==1)
press('KEYBOARD_CURSOR_RIGHT')
assert(h.state.group==2)
press('STANDARDSCROLL_PAGEDOWN')
press('KEYBOARD_CURSOR_UP')
press('KEYBOARD_CURSOR_DOWN')
assert(h.index>1)
press('STANDARDSCROLL_PAGEUP')
assert(h.index==1)
select_row('settings','helper')
press('CUSTOM_CTRL_R')
assert(h.rows[h.index].owner=='helper')
assert(not rt.has_client('alpha') and writes==0 and calls==0)
assert(not home.layout(45,30) and not home.layout(90,16))
assert(paint(45,16):find('Enlarge'))
assert(not h:onInput({SELECT=true}))
for _,dims in ipairs{{46,17},{57,19},{58,23},{92,30},{200,70}} do
    local w,height=table.unpack(dims)
    local box=assert(home.layout(w,height))
    assert(box.count>=4 and box.top+box.count*box.step<=box.foot)
    assert(box.top+6*box.group_step<=box.foot)
    h:select(#h.rows)
    paint(w,height)
    check_header(h:geometry())
    assert(h.index>=h.first and h.index<h.first+box.count)
end
assert(writes==0 and calls==0)
select_row('panels','helper','General')
press('SELECT')
local panel=detail('panels')
assert(panel.scope=='helper' and panel.panel.page=='General' and panel.item.key=='enabled')
h=back()
assert(h.state.group==2 and h.rows[h.index].page=='panels' and h.rows[h.index].owner=='helper')
assert(select_row('alpha/tools').extension)
press('SELECT')
assert(detail('alpha/tools').item and calls==0 and writes==0)
h=back()
select_row('settings','alpha')
press('SELECT')
local settings=detail('settings')
assert(settings.scope=='alpha' and settings.item.owner=='alpha' and settings.item.setting=='enabled' and calls==0)
assert(settings.subviews.settings_filter.frame.b~=settings.subviews.reset_all.frame.b)
-- A refresh with a rebuilt tab bar preserves a scoped query. An unrelated
-- option getter must remain untouched until the player requests all mods.
settings.query='enabled'
aw.register('another',{version='1.0.0',ui={extra={title='Extra',buttons={{label='Run',action=action}}}}})
settings.subviews.refresh.on_activate()
assert(detail('settings')~=settings)
settings=detail('settings')
assert(settings.scope=='alpha' and settings.query=='enabled' and settings.item.id=='alpha/enabled' and calls==0)
aw.unregister('another')
settings:back()
assert(not settings.query and settings.scope=='alpha')
settings.subviews.settings_filter.on_activate()
assert(not settings.scope and settings.item.id=='alpha/enabled' and calls>0)
local called=calls
settings.subviews.settings_filter.on_activate()
assert(settings.scope=='alpha' and settings.item.id=='alpha/enabled' and calls==called)
settings:selectPage(1)
settings:selectPage(2)
assert(settings.scope=='alpha' and settings.item.owner=='alpha' and calls==called)
center=aw.mod('alpha'):openSettings('unknown')
assert(not detail('settings').item and detail('settings').empty:find('alpha/unknown',1,true))
center=aw.mod('alpha'):openSettings('enabled')
assert(detail('settings').item.id=='alpha/enabled' and calls==called)
center=m:openSettings('probe')
assert(detail('settings').item.option and detail('settings').item.owner=='helper')
assert(detail('settings').item.setting=='probe' and calls==called+1)
print('PASS settings owner, scope toggle, exact key, missing key and filtered refresh after tab changes')
h=back()
local after=calls
-- A status view is a shortcut from any group. Closing it takes the player
-- straight back to the selected mod without opening an options callback.
local previous=h.rows[h.index].id
click_meter(2)
assert(#h.rows==1 and h.rows[1].owner=='missing_mod')
click_meter(2)
assert(h.state.group==2 and h.rows[h.index].id==previous)
press('CUSTOM_CTRL_2')
assert(h.filter==3 and h.rows[1].owner=='missing_mod')
press('LEAVESCREEN')
assert(h.state.group==2 and h.rows[h.index].id==previous)
press('CUSTOM_CTRL_3')
assert(h.filter==4 and h.rows[1].owner=='helper')
footer(4)
assert(h.state.group==2 and h.rows[h.index].id==previous)
click_group(1)
assert(h.state.group==1)
press('CUSTOM_CTRL_1')
assert(#h.rows==3 and h.rows[1].owner=='alpha')
click_entry()
assert(detail('mods').item.owner=='alpha')
h=back()
assert(h.filter==2 and h.rows[h.index].owner=='alpha')
click_meter(3)
assert(#h.rows==1 and h.rows[1].owner=='helper' and h.rows[1].warnings==1)
click_group(1)
assert(h.filter==1 and h.rows[1].owner=='missing_mod')
click_meter(2)
assert(#h.rows==1 and h.rows[1].owner=='missing_mod')
click_entry()
assert(detail('diagnostics').scope=='missing_mod')
h=back()
local function type_keys(s)
    for i=1,#s do assert(h:onInput{_STRING=s:byte(i)}) end
end
magnifier()
assert(h:geometry().searching and not h:geometry().results)
do
    -- Without a real-time clock or textures the insertion point stays on.
    local cells={header={}}
    paint(66,25,cells)
    local b=h:geometry()
    assert(table.concat(cells.header,'',b.field+1,b.find-1)=='|Search mods and tools')
end
type_keys('TOOLKIT')
assert(h:geometry().results)
assert(#h.rows==1 and h.rows[1].page=='alpha/tools')
press('SELECT')
detail('alpha/tools')
h=back()
assert(h.state.query=='TOOLKIT' and h.filter==3)
type_keys('%[')
assert(h.index==0 and #h.rows==0 and paint(46,17):find('No results',1,true))
press('SELECT')
assert(h==dashboard())
assert(h:onInput{_STRING=0} and h:onInput{_STRING=0} and #h.rows==1)
click(h:geometry().close-2,1)
assert(not h.state.query and h.rows[1].owner=='missing_mod')
magnifier()
type_keys('yilai')
assert(h.rows[1].page=='diagnostics')
magnifier()
assert(not h:geometry().searching and h.filter==3)
press('CUSTOM_CTRL_F')
assert(h:geometry().searching)
press('LEAVESCREEN')
assert(h.filter==3 and not h.state.query)
press('CUSTOM_CTRL_F')
type_keys('helper')
assert(select_row('panels','helper','General'))
press('CUSTOM_CTRL_R')
assert(h.rows[h.index].owner=='helper' and h.rows[h.index].key=='General')
press('_MOUSE_R')
click_group(1)
assert(h:onInput{_STRING=47} and h.state.query=='')
type_keys('alpha/tools')
assert(#h.rows==1 and h.rows[1].extension)
press('LEAVESCREEN')
assert(calls==after and writes==0)

-- Center language is independent of content language and stored per fortress.
graphics=true
assert(aw.setLanguage('zh-Hant-HK')=='zh-hant-hk')
assert(model.preference()=='zh-tw')
press('CUSTOM_CTRL_D')
assert(h.supported and h.state.lang=='zh-tw')
for i=1,6 do
    h:selectGroup(i)
    local _,drawn=paint(46,17)
    assert(drawn>0)
end
assert(not home.heading('zh-tw','mods','Test',15))
magnifier()
type_keys('registered mods')
press('SELECT')
local heading=detail('mods').subviews.heading.text
assert(type(heading)=='table' and heading[1].tile and heading[#heading].text:find('Ctrl%-O'))
h=back()
assert(h.state.group==6 and h.state.lang=='zh-tw')
press('LEAVESCREEN')
press('CUSTOM_CTRL_L')
assert(h.state.lang=='en' and aw.language()=='zh-hant-hk')
press('CUSTOM_CTRL_L')
assert(h.state.lang=='zh-cn' and h.supported and model.preference()=='zh-cn')
refuse=true
press('CUSTOM_CTRL_L')
assert(h.error and h.state.lang=='zh-cn' and model.preference()=='zh-cn')
refuse=false
change(nil)
assert(not manager.view)
change(B)
center=aw.show()
h=dashboard()
assert(h.state.lang=='en' and not next(B))
press('CUSTOM_CTRL_Y')
assert(h.state.group==6)
press('CUSTOM_CTRL_L')
press('CUSTOM_CTRL_L')
assert(h.state.lang=='zh-tw' and aw.language()=='en')
change(nil)
change(A)
center=aw.show()
h=dashboard()
assert(h.state.lang=='zh-cn' and aw.language()=='zh-hant-hk')
press('CUSTOM_CTRL_D')
assert(h.state.lang=='zh-tw' and model.preference()=='zh-tw')
assert(aw.setLanguage('zh-Hans')=='zh-hans' and model.preference()=='zh-cn')
press('CUSTOM_CTRL_R')
assert(h.state.lang=='zh-cn')
assert(not pcall(model.choose,'unsupported'))
-- Emulate noncontiguous game-owned texpos. A partial or broken atlas must
-- never replace a working text screen. No lookups inside the draw loop.
local art=reqscript('internal/anvilweave/center-art')
local function missing() return -1 end
dfhack.screen.findGraphicsTile=missing
assert(not art.resolve())
dfhack.screen.findGraphicsTile=function() error('host has no page') end
assert(not art.resolve())
local lookups=0
dfhack.screen.findGraphicsTile=function(page,x,y)
    assert(page=='INTERFACE_BITS' and x>=0 and x<64 and y>=0 and y<61)
    lookups=lookups+1
    return 10000+137*y+2*x
end
center:dismiss()
center=aw.show()
h=dashboard()
local atlas=assert(h.atlas)
assert(atlas.frame[1][2]==10002 and atlas.overview[1][1]==10000+137*19+48)
local before=lookups
assert(not art.layout(67,34) and not art.layout(90,25))
-- Inspect the final tiles, so an overdrawn icon or an inset corner fails
-- even when all the expected texture handles were allocated successfully.
local function sprite_at(cells,w,x,y,rows)
    assert(#rows==2)
    for j,line in ipairs(rows) do
        assert(#line==3)
        for i,tile in ipairs(line) do
            assert(cells[(y+j-1)*w+x+i-1]==tile,'unexpected tile at '..(x+i-1)..','..(y+j-1))
        end
    end
end
local hub=assert(atlas.hub)
local function check_search(w,height,visible)
    local cells={header={}}
    paint(w,height,cells)
    local b=h:geometry()
    local tail=h.state.query:sub(-(b.find-b.field-2))
    local caret=b.field+1+#tail
    for j=1,2 do
        assert(cells[(j-1)*w+caret]==hub.field[j][visible and 3 or 2])
    end
    if #tail>0 then
        assert(table.concat(cells.header,'',b.field+1,caret-1)==tail)
    elseif h.state.lang=='en' then
        assert(table.concat(cells.header,'',caret+1,caret+21)=='Search mods and tools')
    else
        local x=caret+1
        for _,g in ipairs(h.labels.search) do
            for i,tile in ipairs(g.tiles) do
                assert(cells[x+(i-1)%g.width+(i>g.width and w or 0)]==tile)
            end
            x=x+g.width
        end
        assert(x<=b.find)
    end
end
do
    local cells={}
    local rect={x1=2,y1=1,x2=101,y2=40}
    art.border(painter(104,42,cells),rect,atlas,aw.VERSION)
    sprite_at(cells,104,2,1,hub.nw)
    sprite_at(cells,104,99,1,hub.ne)
    sprite_at(cells,104,2,39,hub.sw)
    sprite_at(cells,104,99,39,hub.se)
    for x=rect.x1+3,rect.x2-3 do
        assert(cells[rect.y1*104+x]==hub.top[1][2])
        assert(cells[rect.y2*104+x]==hub.bottom[2][2])
    end
    for y=rect.y1+2,rect.y2-2 do
        assert(cells[y*104+rect.x1]==hub.left[1][1])
        assert(cells[y*104+rect.x2]==hub.right[1][3])
    end
    for pos in pairs(cells) do
        local x,y=pos%104,pos//104
        assert(x>=rect.x1 and x<=rect.x2 and y>=rect.y1 and y<=rect.y2)
    end
    for _,over in ipairs{false,true} do
        local expected=over and hub.close_hot or hub.close
        local detail_cells={}
        art.detailButton(painter(5,3,detail_cells),atlas,nil,over)
        sprite_at(detail_cells,5,1,0,expected)
        for _,w in ipairs{46,90} do
            local body={}
            h.x,h.y=over and w-2 or nil,over and 1 or nil
            paint(w,34,body)
            h.x,h.y=nil,nil
            local b=h:geometry()
            sprite_at(body,w,b.close+(b.native and 1 or 0),0,expected)
            for dx=0,2 do assert(h:hit(w-3+dx,1,b)=='close') end
        end
    end
    -- A graphics host can still provide native art if texture uploads fail.
    atlas.hub=nil
    art.border(painter(104,42),rect,atlas,aw.VERSION)
    local fallback={}
    paint(90,34,fallback)
    sprite_at(fallback,90,87,0,atlas.close)
    atlas.hub=hub
end
local now=0xfffffff0
dfhack.getTickCount=function() return now end
for lang=1,3 do
    local counters_visible=false
    for _,dims in ipairs{{46,17},{53,20},{65,25},{66,25},{67,25},{68,26},{69,26},
            {70,28},{82,33},{89,34},{90,34},{91,34},{155,60}} do
        local w,height=table.unpack(dims)
        paint(w,height)
        for i,group in ipairs(h.info.groups) do
            click_group(i)
            assert(h.state.group==i and #h.rows==#group.rows)
            for j,row in ipairs(group.rows) do assert(h.rows[j].id==row.id) end
            local _,drawn=paint(w,height)
            local b=h:geometry()
            if w>=68 then assert(drawn>40 and b.native) end
            local zone,n=h:hit(1,b.top+(i-1)*b.group_step,b)
            assert(zone=='group' and n==i)
            for j=1,math.min(#h.rows-h.first+1,b.count) do
                local target,row=h:hit(b.split+3,b.top+(j-1)*b.step,b)
                assert(target=='row' and row==h.first+j-1)
            end
        end
        for i=1,3 do
            local b=h:geometry()
            local t=b.meters[i]
            local zone,n=h:hit(t.x+t.w//2,1,b)
            assert(zone=='meter' and n==i and t.x+t.w<=b.find)
            click_meter(i)
            assert(h.filter==i+1)
            paint(w,height)
            click_meter(i)
            assert(h.state.group==6)
        end
        local b=h:geometry()
        check_header(b)
        assert(not h:hit(-1,1,b) and not h:hit(w,1,b))
        magnifier()
        local expanded=h:geometry()
        assert(expanded.searching and expanded.find==b.find and expanded.close==b.close)
        check_header(expanded)
        if w==90 then assert(expanded.field==57) end
        assert(not counters_visible or #expanded.meters==3,'growing the window hid the counters')
        counters_visible=#expanded.meters==3
        check_search(w,height,true)
        now=(now+600)%4294967296
        check_search(w,height,false)
        click(expanded.field,1)
        check_search(w,height,true)
        now=now+600
        check_search(w,height,false)
        type_keys('helper')
        check_search(w,height,true)
        assert(h:geometry().results and #h.rows>0)
        click(b.find+1,1)
        assert(not h:geometry().searching and h.state.group==6)
        check_header(h:geometry())
    end
    press('CUSTOM_CTRL_L')
end
dfhack.getTickCount=nil
-- Resize through the compact breakpoint while typing. No hidden counter
-- may intercept the field, and closing it restores the rightmost shortcut.
paint(90,34)
magnifier()
local long_query=string.rep('x',60)..'TAIL'
type_keys(long_query)
for _,w in ipairs{46,90,155,90} do
    local cells={}
    paint(w,34,cells)
    local b=h:geometry()
    check_header(b)
    check_search(w,34,true)
    sprite_at(cells,w,b.close+(b.native and 1 or 0),0,hub.close)
    click(b.find-1,1)
    assert(h.state.query==long_query)
end
magnifier()
local last=h:geometry().find-1
click(last,1)
assert(h.filter==4 and h.rows[1].owner=='helper')
click(last,1)
assert(h.filter==1 and h.state.group==6)
h:selectGroup(5)
paint(68,26)
local box=h:geometry()
assert(#h.rows>box.count)
click(box.w-1,box.top+box.step*box.count-2)
assert(h.index==#h.rows)
click(box.w-1,box.top)
assert(h.index==#h.rows-1)
press('CUSTOM_CTRL_HOME')
assert(h.index==1)
press('CUSTOM_CTRL_END')
assert(h.index==#h.rows)
magnifier()
type_keys('not_found')
paint(68,26)
assert(h.index==0 and h:geometry().results)
press('LEAVESCREEN')
assert(h.rows[h.index]==h.rows[#h.rows])
click_group(1)
select_row('mods')
press('SELECT')
local d=detail('mods')
assert(d.atlas==atlas)
do
    local v=d.subviews
    assert(d.skin and not v.heading.visible and not v.heading_line.visible)
    assert(d.counts[1]==h.info.registered and d.counts[2]==h.info.blocked and d.counts[3]==h.info.warnings)
    local items=reqscript('internal/anvilweave/catalog').content(d.pages[d.page])
    assert(#items==d.counts[1]+1)
    local list,tab=v.list,v.tabs
    list.choices,list.page_top,list.page_size={},1,#items
    list.frame_body={width=30,height=#items*4}
    list.getIdxUnderMouse=function() return 2 end
    for i,item in ipairs(items) do
        list.choices[i]={item=item}
        if item.id=='anvilweave' then list.selected=i end
    end
    v.refresh.visible=true -- the mock does not inherit DFHack's default
    d:describe(items[assert(list.selected)])
    assert(v.mod_report.visible and not v.detail.visible and #v.mod_report.text>0)
    local cells={}
    list:onRenderBody(painter(30,list.frame_body.height,cells))
    assert(cells[(list.selected-1)*4*30]==hub.chosen[1][1])
    for _,width in ipairs{66,90,140} do
        d.frame_body={width=width,height=34}
        d:postComputeFrame(d.frame_body)
        local tiles={}
        d:onRenderBody(painter(width,34,tiles))
        assert(tiles[2*width]==hub.rule[1][1] and tiles[6*width+30]==hub.rail[1][1])
        assert(tiles[d.bar*width]==hub.rule[1][1])
        tab.frame_body={width=width-20,height=2}
        tab:onRenderBody(painter(width-20,2))
        for _,key in ipairs{v.refresh,v.diagnose,v.impact_open,v.exit} do
            local f=key.frame
            assert(key.visible and f.l+f.w<=width and f.h==2)
            key.frame_body={width=f.w,height=f.h}
            key:onRenderBody(painter(f.w,f.h))
        end
    end
    tab.x=tab.frame_body.width-2
    assert(#d.pages==6 and d.route_group=='overview')
    assert(tab:onInput{_MOUSE_L=true} and d.page==2 and d.pages[2].id=='diagnostics')
    assert(tab:onInput{CONTEXT_SCROLL_DOWN=true} and d.page==3 and d.pages[3].id=='settings')
    assert(d.item.owner=='alpha' and d.item.setting=='enabled')
    d:describe(d.item)
    assert(v.mod_report.visible and v.action.visible and v.reset.visible and v.reset_all.visible)
    assert(not v.home_link.visible and not v.next_tab.visible)
    local marked={}
    for _,button in ipairs{v.action,v.refresh,v.reset,v.reset_all,v.settings_filter} do
        local f=button.frame
        assert(f.l+f.w<=d.frame_body.width)
        for x=f.l,f.l+f.w-1 do
            local i=f.b*d.frame_body.width+x
            assert(not marked[i],'setting actions overlap')
            marked[i]=true
        end
    end
    local filter=v.settings_filter
    assert(filter.visible and filter.label=='This mod' and not v.diagnose.visible)
    assert(filter:onInput{CUSTOM_CTRL_G=true})
    assert(d.scope=='alpha' and d.item.owner=='alpha')
    d:describe(d.item)
    assert(filter.visible and filter.label=='All mods' and not v.diagnose.visible)
    d.query='enabled'
    d:selectPage(d.page)
    d:describe(d.item)
    d.frame_body={width=66,height=22}
    d:postComputeFrame(d.frame_body)
    d:onRenderBody(painter(66,22))
    assert(d.scope=='alpha' and d.entries==1)
    assert(filter:onInput{CUSTOM_CTRL_G=true} and not d.scope and d.item.id=='alpha/enabled')
    assert(tab:onInput{CUSTOM_CTRL_Y=true} and d.page==2)
    assert(tab:onInput{CUSTOM_CTRL_Y=true} and d.page==1)
    tab.x=tab.frame_body.width-22
    local host_df=df
    df={global={world={frame_counter=0},cur_year=100,cur_year_tick=0}}
    assert(tab:onInput{_MOUSE_L=true} and d.page==#d.pages and d.pages[d.page].id=='buffs')
    df=host_df
    assert(tab:onInput{CUSTOM_CTRL_T=true} and d.page==1)
    d:describe(d.item)
    assert(not v.reset.visible and not v.reset_all.visible and v.diagnose.visible)
end
-- A link outside the group may need an entirely new native tab strip.
-- Back restores the same page list, mod and position.
d:selectPage(d.page,'helper')
d:follow('impact','helper')
assert(not detail('impact').route_group)
detail('impact'):back()
d=detail('mods')
assert(d.route_group=='overview' and d.item.owner=='helper')
h=back()
click_group(3)
select_row('conflicts')
press('SELECT')
d=detail('conflicts')
assert(d.route_group=='health' and #d.pages==11)
-- The manager and editor are real. Replace just the prompt and snapshot
-- boundary so stale UI callbacks cannot create an actual file.
do
    local dialogs=package.loaded['gui.dialogs']
    local editor=reqscript('internal/anvilweave/editor')
    local conflicts=reqscript('internal/anvilweave/conflict-center')
    local old_prompt,old_prepare=dialogs.showYesNoPrompt,conflicts.prepare_export
    local prompts,saves,plans={},0,0
    local lang=d.lang
    local mode
    dialogs.showYesNoPrompt=function(title,body,color,yes,no)
        local dialog={body=body,yes=yes,no=no,isActive=function() return false end}
        prompts[#prompts+1]=dialog
        return dialog
    end
    local file='anvilweave-review-20261220-090101-100.tsv'
    conflicts.prepare_export=function(version)
        assert(version==aw.VERSION)
        plans=plans+1
        if mode=='scan' then error('D:/private/secret') end
        return {packages=9,findings=3,partial=mode=='partial',save=function()
            saves=saves+1
            if mode=='write' then error('D:/private/secret') end
            return file
        end}
    end
    local v=d.subviews
    d:describe(d.item)
    assert(v.conflict_export.visible and v.category.visible and not v.debug_save.visible)
    local ex=v.conflict_export
    assert(ex.key=='CUSTOM_CTRL_E' and v.list.row_height==4)
    local function open()
        assert(ex:onInput{CUSTOM_CTRL_E=true})
        return assert(editor.active)
    end
    d.lang='en'
    local dialog=open()
    for _,s in ipairs{'game folder','regardless of filters','offline samples','No upload',
            'command names','9 packages, 3 findings','before sharing'} do
        assert(dialog.body:find(s,1,true))
    end
    dialog.no()
    dialog.yes()
    assert(not editor.active and saves==0 and plans==1)
    local first,second=open(),open()
    first.yes()
    assert(editor.active==second and saves==0)
    d:selectPage(d.page)
    second.yes()
    assert(saves==0 and not editor.active)
    -- Even in an empty offline filter, export still describes game evidence.
    d.category,d.query='offline','ui-missing-needle'
    d:selectPage(d.page)
    d:describe(d.item)
    assert(not d.item and ex.visible)
    mode='partial'
    dialog=open()
    assert(dialog.body:find('Partial coverage',1,true))
    dialog.yes()
    dialog.yes()
    assert(saves==1 and v.message.text=='Partial   '..file)
    assert(d.category=='offline' and d.query=='ui-missing-needle')
    mode='scan'
    ex.on_activate()
    assert(not editor.active and v.message.text:find('Scan failed') and not v.message.text:find('private'))
    mode='write'
    open().yes()
    assert(saves==2 and v.message.text:find('Export failed') and not v.message.text:find('private'))
    mode=nil
    for _,locale in ipairs{'zh-cn','zh-tw'} do
        d.lang=locale
        local cn=open()
        assert(type(cn.body)=='table' and cn.body[1].tile)
        cn.yes()
        assert(type(v.message.text)=='table' and v.message.visible)
    end
    d.lang=lang
    d.category,d.query=nil,nil
    d:selectPage(d.page)
    d:describe(d.item)
    local list=v.list
    local row=d.item
    list.frame_body={width=30,height=8}
    list.selected,list.page_top,list.page_size,list.choices=1,1,2,{{item=row},{item=row}}
    list:onRenderBody(painter(30,8))
    local stale=open()
    d:selectPage(2)
    stale.yes()
    assert(not editor.active and saves==4)
    d:describe(d.item)
    assert(not ex.visible)
    d:selectPage(1)
    d:describe(d.item)
    dialogs.showYesNoPrompt,conflicts.prepare_export=old_prompt,old_prepare
    print('PASS conflict export UI, cancellation, stale callbacks, partial reports, localized prompts and failures')
end
assert(d.subviews.tabs:onInput{CUSTOM_CTRL_T=true} and detail('repair')==d)
assert(d.subviews.tabs:onInput{CUSTOM_CTRL_T=true} and detail('plans')==d)
assert(d.subviews.tabs:onInput{CUSTOM_CTRL_T=true} and detail('impact')==d)
assert(d.subviews.tabs:onInput{CUSTOM_CTRL_T=true} and detail('watch')==d)
assert(d.subviews.tabs:onInput{CUSTOM_CTRL_Y=true} and detail('impact')==d)
-- API calls opt out of category routing even when reusing an open window.
center=aw.show('mods')
d=detail('mods')
assert(not d.route_group and #d.pages>34 and d.pages[2].id=='settings')
assert(d.subviews.tabs:onInput{CUSTOM_CTRL_Y=true} and d.pages[d.page].owner)
assert(d.subviews.tabs:onInput{CUSTOM_CTRL_T=true} and d.page==1)
print('PASS grouped navigation, cross-category Back, global API pages and graphical settings controls')
-- Real manager callbacks with a simulated modal and list selection.
do
    local prev_writes,prev_calls=writes,calls
    local dialogs=package.loaded['gui.dialogs']
    local opened
    dialogs.showInputPrompt=function(title,prompt,color,input,submit,cancel)
        opened={initial=input,submit=submit,cancel=cancel,isActive=function() return false end}
        return opened
    end
    local v=d.subviews
    d:selectPage(d.page,'helper')
    d:describe(d.item)
    assert(v.impact_open.visible and v.impact_open:onInput{CUSTOM_CTRL_P=true})
    assert(detail('impact')==d and d.item.id=='helper')
    local function show()
        d:describe(d.item)
        assert(v.mod_report.visible and v.action.visible and not v.impact_open.visible)
        d:onRenderBody(painter(d.frame_body.width,d.frame_body.height))
    end
    show()
    d:find()
    opened.submit('helper')
    assert(d.item.id=='helper' and d.query=='helper')
    show()
    assert(v.action:onInput{SELECT=true})
    assert(opened.initial=='')
    opened.submit(' 2.0.0 ')
    assert(d.item.target=='2.0.0' and d.impact_plan.helper=='2.0.0' and not d.query)
    assert(d.counts[1]==1 and d.counts[2]==0 and d.counts[3]==0)
    show()
    d:submit()
    assert(opened.initial=='2.0.0')
    opened.submit('2.beta')
    assert(d.impact_plan.helper=='2.0.0' and v.message.visible)
    d:submit()
    opened.cancel()
    assert(d.impact_plan.helper=='2.0.0')
    d:selectPage(d.page,nil,'alpha')
    show()
    v.impact_remove.x=1
    assert(v.impact_remove.visible and v.impact_remove:onInput{_MOUSE_L=true})
    assert(d.impact_plan.alpha==false and d.impact_plan.helper=='2.0.0' and d.counts[1]==2)
    show()
    assert(not v.impact_remove.visible and v.impact_undo.visible)
    v.refresh.on_activate()
    assert(d.item.id=='alpha' and d.item.target==false)
    show()
    assert(v.impact_undo:onInput{CUSTOM_CTRL_D=true})
    assert(d.impact_plan.alpha==nil and d.impact_plan.helper=='2.0.0')
    d:selectPage(d.page,nil,'anvilweave')
    show()
    assert(not v.impact_remove.visible and not v.impact_undo.visible and v.impact_clear.visible)
    v.impact_clear.on_activate()
    assert(not d.impact_plan and not d.item.impact)
    d:selectPage(d.page,nil,'helper')
    d:changePlan(false)
    d:changePlan('1.0.0')
    assert(not d.impact_plan and d.item.id=='helper')
    -- A stale or ambiguous target must never display the old answers.
    d:changePlan(false)
    local registry=reqscript('internal/anvilweave/registry')
    assert(registry.declare('helper',{version='2.0.0'},'@private/test-copy'))
    v.refresh.on_activate()
    assert(not d.item and d.empty:find('ambiguous_mod',1,true))
    d:describe(nil)
    assert(v.impact_clear.visible and not v.impact_remove.visible and not v.action.visible)
    v.impact_clear.on_activate()
    d:selectPage(d.page,nil,'helper')
    local show_duplicate=d.item
    assert(not show_duplicate.action and not show_duplicate.detail:find('private',1,true))
    assert(registry.forget('helper','@private/test-copy'))
    v.refresh.on_activate()
    d:changePlan(false)
    d:submit()
    d:selectPage(1)
    opened.submit('3.0.0')
    assert(not d.impact_plan and detail('mods')==d)
    assert(calls==prev_calls and writes==prev_writes and aw.check('helper','1.0.0'))
    print('PASS impact controls, validation, search, multiple changes, undo, refresh and disposal')
end
-- Only explicit, current confirmations may update the fortress baseline.
do
    local accepted,cancelled
    local dialog=package.loaded['gui.dialogs']
    dialog.showYesNoPrompt=function(_,_,_,yes,no)
        accepted,cancelled=yes,no
        return {isActive=function() return false end}
    end
    local prior,callbacks=writes,calls
    dfhack.getDFVersion=function() return 'v0.53.18 win64 STEAM' end
    dfhack.getDFHackVersion=function() return '53.18-r1' end
    local registry=reqscript('internal/anvilweave/registry')
    local function provider(version)
        assert(registry.declare('example_watch',{version=version},'@test/watch'))
    end
    local function monitor()
        local w=detail('watch')
        w:describe(w.item)
        assert(w.subviews.mod_report.visible and w.item.id=='watch/summary')
        assert(w.counts[1]==#w.item.watch.mods+#w.item.watch.host)
        w:onRenderBody(painter(w.frame_body.width,w.frame_body.height))
        return w.subviews
    end
    center:refresh('watch')
    assert(monitor().action.visible)
    d:submit()
    cancelled()
    assert(writes==prior)
    d:submit()
    provider('1.0.0')
    assert(registry.declare('test_direct',{version='1.0.0',requires={example_watch='*'}},'@test/watch'))
    assert(registry.declare('test_block',{version='1.0.0',requires={example_watch='^1.0.0'}},'@test/watch'))
    assert(registry.declare('test_opt',{version='1.0.0',optional={example_watch='^1.0.0'}},'@test/watch'))
    accepted()
    assert(writes==prior and d.item.watch.changed)
    monitor()
    d:submit()
    accepted()
    assert(writes==prior+1 and not d.item.watch.changed and d.item.watch.mode=='saved')
    provider('2.0.0')
    for _=1,2 do
        local notices=0
        local rows=model.snapshot().groups[1].rows
        for _,row in ipairs(rows) do if row.page=='watch' then notices=notices+1 end end
        assert(notices==1 and rows[1].notice)
        local c=rows[1].review.counts
        assert(c.blocked==1 and c.lost==1 and c.check==1)
    end
    center:refresh('watch')
    local v=monitor()
    assert(v.watch_dismiss.visible and v.watch_forget.visible and v.watch_focus.visible)
    assert(v.watch_focus:onInput{CUSTOM_CTRL_B=true})
    assert(d.watch_only and d.item.id=='test_block')
    local list=reqscript('internal/anvilweave/watch-view').content(true)
    assert(#list==3 and list[2].id=='test_opt' and list[3].id=='test_direct')
    assert(list[3].review.kind=='check' and not list[3].change)
    d:describe(d.item)
    assert(v.impact_open.visible and not v.watch_forget.visible)
    d:submit()
    assert(detail('diagnostics').item.issue.target=='example_watch')
    detail('diagnostics'):back()
    assert(detail('watch').watch_only and d.item.id=='test_block')
    d.query='fuyan'
    center:refresh()
    assert(d.item.id=='test_direct' and d.watch_only and d.query=='fuyan')
    d:describe(d.item)
    v.impact_open.on_activate()
    assert(detail('impact').item.id=='example_watch')
    detail('impact'):back()
    assert(detail('watch').watch_only and d.query=='fuyan')
    d:back()
    d:back()
    assert(not d.query and not d.watch_only)
    d:selectPage(d.page,nil,'watch/summary')
    v=monitor()
    v.watch_dismiss.on_activate()
    assert(not d.item.watch.pending and d.item.watch.changed)
    assert(not model.snapshot().groups[1].rows[1].notice and writes==prior+1)
    v=monitor()
    assert(not v.watch_dismiss.visible)
    v.watch_forget.on_activate()
    cancelled()
    assert(d.item.watch.mode=='saved')
    v.watch_forget.on_activate()
    accepted()
    assert(d.item.watch.mode=='session' and not d.item.watch.changed)
    assert(not site['anvilweave.ui/compat-watch'] and calls==callbacks)
    for _,id in ipairs{'test_block','test_opt','test_direct'} do assert(registry.forget(id,'@test/watch')) end
    assert(registry.forget('example_watch','@test/watch'))
    print('PASS affected mods filter, counts, retest search, provider preview, diagnosis, Back and read-only navigation')
    center:refresh('mods')
    print('PASS version watch UI, single notice, accept, stale and canceled dialogs, dismiss and forget')
end
-- Compare each recommendation independently. The prior session baseline
-- remembers example_watch 2.0.0, before registration of the following mods.
do
    local prior,callbacks,lang=writes,calls,d.lang
    local registry=reqscript('internal/anvilweave/registry')
    local function add(id,spec)
        spec.version=spec.version or '1.0.0'
        assert(registry.declare(id,spec,'@test/advice'))
    end
    local function forget(id) assert(registry.forget(id,'@test/advice')) end
    add('example_watch',{version='3.0.0'})
    add('legacy',{requires={example_watch='^2.0.0'}})
    add('current',{requires={example_watch='^3.0.0'}})
    add('bonus',{optional={example_watch='^3.0.0'}})
    add('left',{exclusive={'shared'}})
    add('right',{exclusive={'shared'}})
    local v=d.subviews
    local function enter_from(id)
        center:refresh(id)
        d:describe(d.item)
        assert(v.repair_open.visible and v.repair_open:onInput{CUSTOM_CTRL_H=true})
        assert(detail('repair')==d and not d.impact_plan and not d.query)
    end
    local function select_preview(id)
        local rows=reqscript('internal/anvilweave/catalog').content(d.pages[d.page])
        local distinct={}
        local selected
        for _,item in ipairs(rows) do
            assert(not distinct[item.id])
            distinct[item.id]=true
            if item.preview and item.preview.id==id then selected=item.id end
        end
        d:selectPage(d.page,nil,assert(selected,id))
        d:describe(d.item)
        assert(d.item.action=='Preview' and v.action.visible and not v.repair_open.visible)
        assert(v.mod_report.visible and not v.detail.visible and v.list.row_height==4)
        assert(d.counts[1]==#d.item.repair.items and d.counts[2]==d.item.repair.blocked)
        return d.item
    end
    enter_from('watch')
    local alternatives=reqscript('internal/anvilweave/catalog').content({id='plans'})
    assert(alternatives[1].plan.status=='isolation' and alternatives[1].detail:find('Removal preview',1,true))
    local from_baseline=false
    for _,a in ipairs(alternatives) do
        assert(a.plan.status~='recommended')
        if a.detail:find('Baseline version  example_watch',1,true) then
            assert(a.plan.status=='risk')
            from_baseline=true
        end
    end
    assert(from_baseline)
    for _,locale in ipairs{'en','zh-cn','zh-tw'} do
        d.lang=locale
        local row=select_preview('example_watch')
        assert(row.preview.source=='baseline' and row.preview.fits==false)
        assert(row.detail:find('Outside the common range.',1,true))
        assert(row.detail:find('Restored / new blocks  1 / 1',1,true))
        assert(row.detail:find('Optional loss / gain  1 / 0',1,true))
        assert(row.detail:find('Newly blocked  current',1,true))
        assert(row.detail:find('Restored  legacy',1,true))
        assert(row.detail:find('Optional loss  bonus',1,true))
        d.frame_body={width=66,height=25}
        d:postComputeFrame(d.frame_body)
        d:onRenderBody(painter(66,25))
        v.tabs.frame_body={width=46,height=2}
        v.tabs:onRenderBody(painter(46,2))
        local list=v.list
        list.selected,list.page_top,list.page_size,list.choices=1,1,1,{{item=row}}
        list.frame_body={width=30,height=4}
        list:onRenderBody(painter(30,4))
    end
    d.lang=lang
    assert(v.action:onInput{SELECT=true})
    assert(detail('impact')==d and d.item.target=='2.0.0' and d.impact_plan.example_watch=='2.0.0')
    assert(d.counts[1]==1 and d.counts[2]==1 and d.counts[3]==1)
    enter_from('diagnostics')
    local removal=select_preview('left')
    assert(removal.preview.version==false and removal.detail:find('Removal preview  left',1,true))
    assert(removal.detail:find('Exclusive  shared',1,true))
    d:submit()
    assert(detail('impact')==d and d.item.id=='left' and d.item.target==false)
    assert(d.impact_plan.left==false and d.counts[1]==1 and d.impact_plan.example_watch==nil)
    enter_from('diagnostics')
    select_preview('right')
    forget('right')
    d:submit()
    assert(detail('impact')==d and not d.item and d.empty:find('unknown_mod',1,true))
    d:describe(nil)
    assert(v.impact_clear.visible and not v.action.visible)
    v.impact_clear.on_activate()
    assert(not d.impact_plan and aw.check('example_watch','3.0.0') and aw.check('left','1.0.0'))
    forget('current')
    center:refresh('repair')
    local older=select_preview('example_watch')
    assert(older.detail:find('Check for an older release within the range.',1,true))
    older.detail=older.detail..string.rep('x',4097)
    d:describe(older)
    assert(not v.mod_report.visible and v.detail.visible and v.detail.text_to_wrap==older.detail)
    forget('legacy')
    add('future',{requires={example_watch='^4.0.0'}})
    center:refresh('repair')
    local newer=select_preview('example_watch')
    assert(newer.detail:find('Check for a newer release within the range.',1,true))
    forget('future')
    add('veto',{conflicts={example_watch='3.0.0'}})
    center:refresh('repair')
    local other=select_preview('example_watch')
    assert(other.detail:find('Check for another release within the range.',1,true))
    for _,id in ipairs{'left','bonus','veto','example_watch'} do forget(id) end

    -- The first owner has a warning. The working client also has a required
    -- range, but only z_required must change to unblock this registration.
    add('library',{version='3.0.0'})
    add('a_optional',{optional={library='^2.0.0'}})
    add('b_working',{requires={library='>=2.0.0'},conflicts={library='1.0.0'}})
    add('z_required',{requires={library='^2.0.0'}})
    center:refresh('repair')
    local catalog=reqscript('internal/anvilweave/catalog')
    local selected
    for _,row in ipairs(catalog.content(d.pages[d.page])) do
        if row.issue and row.issue.target=='library' then selected=row.id end
    end
    d:selectPage(d.page,nil,assert(selected))
    assert(d.item.action=='Diagnose' and d.item.issue.owners[1]=='a_optional')
    d:submit()
    assert(detail('diagnostics').scope=='z_required' and aw.diagnostics(d.scope).blocked==1)

    -- An unavailable declaration has a version but cannot be changed or
    -- removed in previews. A dependency blocker alone must stay editable.
    add('offline',{unavailable='private startup reason'})
    center:refresh('impact','offline')
    d:describe(d.item)
    assert(d.item.unavailable and d.item.sub=='Mod unavailable')
    assert(not v.action.visible and not v.impact_remove.visible)
    assert(not d.item.detail:find('private startup reason',1,true))
    center:refresh('impact','z_required')
    d:describe(d.item)
    assert(v.action.visible and v.impact_remove.visible)
    d:changePlan('1.1.0')
    d:selectPage(d.page,nil,'offline')
    d:describe(d.item)
    assert(not v.action.visible and not v.impact_remove.visible)
    for _,id in ipairs{'offline','z_required','b_working','a_optional','library'} do forget(id) end
    center:refresh('mods')
    -- A provider left while we were on another page. The retained input
    -- is clearable, but no stale simulation can be used.
    center:refresh('impact')
    d:describe(d.item)
    assert(not d.item and d.empty:find('unknown_mod',1,true) and v.impact_clear.visible)
    v.impact_clear.on_activate()
    assert(not d.impact_plan and not center.preview_draft)
    center:refresh('mods')
    assert(writes==prior and calls==callbacks)
    print('PASS repair advice, baseline risks, three locales, independent removal previews and stale targets')
end
-- Repair plans accept several version inputs at once. Ctrl-P keeps the
-- original draft, while Enter creates a new, independently checked preview.
do
    local prior,callbacks,lang=writes,calls,d.lang
    local registry=reqscript('internal/anvilweave/registry')
    local origin='@test/combination'
    assert(registry.declare('library_a',{version='1.0.0'},origin))
    assert(registry.declare('library_b',{version='1.0.0'},origin))
    assert(registry.declare('joint_client',{version='1.0.0',requires={
        library_a='^2.0.0',library_b='^3.0.0'}},origin))
    local v=d.subviews
    local function compare(target)
        d:describe(d.item)
        assert(v.plans_open.visible and not v.impact_open.visible)
        assert(v.plans_open:onInput{CUSTOM_CTRL_P=true} and detail(target)==d)
        d:describe(d.item)
    end
    center:refresh('repair')
    compare('plans')
    assert(not d.item.plan and not v.action.visible and v.mod_report.visible)
    compare('impact')
    for _,step in ipairs{{'library_a','2.0.0'},{'library_b','3.1.0'},{'alpha',false}} do
        d:selectPage(d.page,nil,step[1])
        d:changePlan(step[2])
    end
    assert(d.impact_plan.alpha==false and d.counts[1]==3)
    compare('plans')
    local plan=d.item.plan
    assert(plan.status=='recommended' and plan.restored[1]=='joint_client')
    assert(plan.changes.library_a=='2.0.0' and plan.changes.library_b=='3.1.0' and plan.changes.alpha==nil)
    assert(#plan.steps==2 and d.counts[1]==1 and d.item.detail:find('Manual removals were ignored.',1,true))
    assert(d.item.detail:find('Preview input  library_a  1.0.0 -> 2.0.0',1,true))
    assert(d.item.detail:find('Preview input  library_b  1.0.0 -> 3.1.0',1,true))
    v.refresh.on_activate()
    assert(d.item.plan.status=='recommended')
    for _,locale in ipairs{'en','zh-cn','zh-tw'} do
        d.lang=locale
        d:describe(d.item)
        assert(v.mod_report.visible and v.action.visible and not v.impact_clear.visible)
        d.frame_body={width=66,height=25}
        d:postComputeFrame(d.frame_body)
        d:onRenderBody(painter(66,25))
        local list=v.list
        list.selected,list.page_top,list.page_size,list.choices=1,1,1,{{item=d.item}}
        list.frame_body={width=30,height=4}
        list:onRenderBody(painter(30,4))
        local f=v.plans_open.frame
        v.plans_open.frame_body={width=f.w,height=f.h}
        v.plans_open:onRenderBody(painter(f.w,f.h))
    end
    d.lang=lang
    compare('impact')
    assert(d.impact_plan.alpha==false and d.counts[1]==3)
    compare('plans')
    assert(v.action:onInput{SELECT=true} and detail('impact')==d)
    assert(d.counts[1]==2 and d.impact_plan.alpha==nil and d.item.summary.restored==1)
    compare('plans')
    assert(registry.forget('library_b',origin))
    d:submit()
    assert(detail('impact')==d and not d.item and d.empty:find('unknown_mod',1,true))
    compare('plans')
    assert(d.item.failure:find('unknown_mod',1,true) and not v.action.visible)
    compare('impact')
    assert(not d.item and v.impact_clear.visible)
    v.impact_clear.on_activate()
    assert(not d.impact_plan and aw.check('library_a','1.0.0') and not aw.check('joint_client'))
    assert(registry.forget('library_a',origin) and registry.forget('joint_client',origin))
    center:refresh('mods')
    assert(writes==prior and calls==callbacks)
    print('PASS repair plans, draft restoration, joint preview, stale inputs and three locales')
end
-- The helper link keeps a global graph but selects the dependency the player
-- was inspecting, including the second broken dependency of one client.
do
    local registry=reqscript('internal/anvilweave/registry')
    local origin='@test/context'
    local before_writes,before_calls=writes,calls
    local function add(id,requires)
        assert(registry.declare(id,{version='3.0.0',requires=requires},origin))
    end
    add('a_tools')
    add('z_tools')
    add('a_home',{a_tools='^2.0.0'})
    add('z_home',{a_tools='^2.0.0',z_tools='^2.0.0'})
    add('follower',{z_home='*'})
    center:refresh('home')
    center:refresh('conflicts')
    local w=detail('conflicts')
    local wanted
    for _,r in ipairs(reqscript('internal/anvilweave/catalog').content(w.pages[w.page])) do
        if r.owner=='z_home' and r.issue.subject=='z_tools' then wanted=r.id end
    end
    w.query='banbenbufu'
    w:selectPage(w.page,nil,assert(wanted))
    assert(w.item.id==wanted and w.item.issue.subject=='z_tools')
    do
        local host=reqscript('internal/anvilweave/host-conflict-history')
        local list,read=host.list,host.read
        local bad,first,second='anvilweave-review-20261220-030001.tsv',
            'anvilweave-review-20261220-030000.tsv','anvilweave-review-20261220-030000-2.tsv'
        local header='AWCS1\t20261220T030000Z\t1.54.19\t53.18\t53.18-r1\tworld\t0\tobserved\t1\t'
        local pkg='P\tpkg\t1\t1\t1\n'
        local fake='F\taw\tversion\tblocked\tcheck_range\tpkg\tz_home\tz_tools\t^2.0.0\t?\n'
        local data={[bad]='broken',[first]=header..'0\n'..pkg,[second]=header..'1\n'..pkg..fake}
        local n,opens=writes,0
        host.list=function() return {bad,second,first},false end
        host.read=function(file) opens=opens+1;return assert(data[file]) end
        local function check(stage,id)
            w=detail('conflicts')
            assert(w.comparison and w.comparison.stage==stage)
            if id then assert(w.item and w.item.id==id) end
            w:describe(w.item)
            assert(not w.subviews.conflict_export.visible)
            assert(w.subviews.category.visible==(stage=='results'))
        end
        local function pick(id)
            w:selectPage(w.page,nil,id)
            assert(w.item.id==id)
            w:describe(w.item)
        end
        w:describe(w.item)
        assert(w.subviews.conflict_compare:onInput{CUSTOM_CTRL_D=true})
        check('before','file/'..bad)
        assert(opens==0)
        w:submit()
        check('before','file/'..bad)
        pick('file/'..first)
        w:submit()
        check('after','current')
        assert(#w.comparison.rows==3)
        local bytes=data[first]
        data[first]=data[second]
        w:submit()
        check('after','current')
        data[first]=bytes
        pick('file/'..second)
        w:submit()
        check('results','summary')
        local r=w.comparison
        assert(r.report.counts.added==1 and not r.report.partial)
        w.subviews.category.on_activate()
        check('results')
        assert(w.item.delta.status=='added' and not w.item.action and not w.subviews.impact_open.visible)
        w:submit()
        assert(w.comparison==r)
        w:back()
        check('results','summary')
        w:back()
        check('after','file/'..second)
        pick('current')
        w:submit()
        check('results','summary')
        local chosen
        for _,row in ipairs(w.comparison.rows) do
            if row.owner=='z_home' and row.preview_id=='z_tools' then chosen=row.id end
        end
        pick(assert(chosen))
        assert(w.subviews.impact_open.visible)
        w.subviews.impact_open.on_activate()
        local preview=detail('impact')
        assert(preview.item.id=='z_tools')
        preview:back()
        check('results',chosen)
        w:submit()
        local diag=detail('diagnostics')
        assert(diag.scope=='z_home' and diag.item.issue.target=='z_tools')
        diag:back()
        check('results',chosen)
        center:refresh()
        check('results',chosen)
        w:back()
        check('after','current')
        w:back()
        check('before','file/'..first)
        w:back()
        assert(not w.comparison and w.query=='banbenbufu' and w.item.id==wanted)
        w:compareConflicts()
        pick('file/'..first)
        w:submit()
        pick('file/'..second)
        w:submit()
        data[second]=nil
        center:refresh()
        check('before','file/'..first)
        w:back()
        host.list=function() return {},false end
        w:compareConflicts()
        check('before','hint')
        w:back()
        assert(writes==n and w.item.id==wanted and not w.comparison)
        host.list,host.read=list,read
        print('PASS in-game comparison, pinned baseline, file-only isolation, live diagnosis, preview and Back')
    end
    w:submit()
    local diagnosis=detail('diagnostics')
    assert(diagnosis.scope=='z_home' and diagnosis.item.issue.target=='z_tools')
    diagnosis:back()
    w=detail('conflicts')
    assert(w.query=='banbenbufu' and w.item.id==wanted)
    -- If evidence disappears, do not default Enter to the next failing mod.
    assert(registry.forget('z_tools',origin))
    w:submit()
    assert(detail('diagnostics').item.id=='diagnostic/changed' and not detail('diagnostics').item.action)
    add('z_tools')
    print('PASS selected conflict to matching dependency, filtered Back and changed finding')
    center:refresh('home')
    center:refresh('diagnostics','z_home')
    d=detail('diagnostics')
    local cat=reqscript('internal/anvilweave/catalog')
    local v=d.subviews
    local selected
    for _,r in ipairs(cat.content(d.pages[d.page],d.scope)) do
        if r.issue and r.issue.target=='z_tools' then selected=r.id end
    end
    d:selectPage(d.page,nil,assert(selected))
    d:describe(d.item)
    v.repair_open.on_activate()
    assert(detail('repair').item.issue.target=='z_tools')
    assert(d:onInput{LEAVESCREEN=true})
    assert(detail('diagnostics').scope=='z_home' and d.item.id==selected)
    d.query='no such text'
    d:selectPage(d.page)
    assert(not d.item)
    assert(d:onInput{_MOUSE_R=true} and not d.query and d.item and d.scope=='z_home')
    assert(d:onInput{LEAVESCREEN=true} and dashboard())
    center:refresh('diagnostics','follower')
    d=detail('diagnostics')
    d:describe(d.item)
    local chain=d.item.issue.chain
    assert(chain and d.item.issue.cause_owner=='z_home')
    d.subviews.repair_open.on_activate()
    assert(detail('repair').item.issue.target==chain[#chain])
    -- A hotkey has no corresponding dependency plan: Enter cannot select
    -- a different client's repair, but the global list is still reachable.
    local rows=cat.content(d.pages[d.page])
    local id=reqscript('internal/anvilweave/repair-view').focus(rows,'z_home',{code='hotkey_conflict'})
    assert(id==rows[1].id and rows[1].sub=='No matching advice' and not rows[1].action and rows[2].issue)
    center:refresh('home')
    center:refresh('impact','z_tools')
    d=detail('impact')
    d:changePlan('2.1.0')
    assert(d.impact_plan.z_tools=='2.1.0')
    assert(d.subviews.tabs:onInput{CUSTOM_CTRL_T=true} and not d.impact_plan)
    assert(d.subviews.tabs:onInput{CUSTOM_CTRL_Y=true} and d.impact_plan.z_tools=='2.1.0')
    d.subviews.home_link.on_activate()
    assert(dashboard())
    center:refresh('impact')
    d=detail('impact')
    assert(d.impact_plan.z_tools=='2.1.0' and d.item.summary.planned==1)
    d:describe(d.item)
    d.subviews.impact_clear.on_activate()
    center:refresh('plans')
    assert(not d.impact_plan and not center.preview_draft and registry.check('z_tools','3.0.0'))
    for _,id in ipairs{'follower','z_home','a_home','z_tools','a_tools'} do assert(registry.forget(id,origin)) end
    assert(writes==before_writes and calls==before_calls)
    center:refresh('mods')
    print('PASS contextual advice, two failing dependencies, indirect cause, Back, draft lifetime and zero writes')
end
local backtab=d.subviews.back_button
backtab.x,backtab.y=1,1
assert(backtab:onInput{_MOUSE_L=true})
h=dashboard()
assert(h.atlas==atlas and lookups==before)
paint(90,34)
click(88,1)
assert(not manager.view)
dfhack.screen.findGraphicsTile=missing
center=aw.show()
assert(not dashboard().atlas and not dashboard():geometry().native)
footer(4)
assert(not manager.view)
center=aw.show('impact','helper')
assert(not detail('impact').impact_plan)
detail('impact'):changePlan(false)
assert(detail('impact').item.target==false)
change(nil)
assert(not manager.view)
center=aw.show('impact','helper')
assert(not detail('impact').impact_plan and not detail('impact').item.impact)
center:dismiss()
print('PASS AW sidebar, status shortcuts, search, scroll, 34 page links, blocked mods, CJK layout and site preferences')
