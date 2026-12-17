--@ module=true
-- DFHack presentation boundary. Keep GUI packages lazy for headless clients.
function gui() return require('gui') end
function widgets() return require('gui.widgets') end
function dialogs() return require('gui.dialogs') end
function overlay() return require('plugins.overlay') end
function dwarfmode() return require('gui.dwarfmode') end
function window_size() return dfhack.screen.getWindowSize() end
function interface_rect() return gui().get_interface_rect() end
function viewport() return dwarfmode().Viewport.get() end
function mouse_down()
    local down=df.global.enabler.mouse_lbut_down
    return down~=nil and down~=false and down~=0
end

function hotkeys() return dfhack.hotkey end

-- A queued native shortcut can run after a text field has gained focus.
local function editing()
    local mi=df and df.global and df.global.game and df.global.game.main_interface
    if not mi then return false end
    local vs=mi.view_sheets
    return mi.entering_building_name or (vs and (vs.building_entering_nickname or
        vs.unit_overview_entering_nickname or vs.unit_overview_entering_profession_nickname or
        vs.entering_building_job_filter or vs.entering_gen_work_order_num or vs.entering_wq_number))
end

function text_entry()
    local ok,active=pcall(editing)
    return not ok or not not active
end

function input_allowed()
    if not dfhack.gui or not dfhack.gui.getCurFocus then return false end
    local ok,focus=pcall(dfhack.gui.getCurFocus)
    return ok and type(focus)=='table' and focus[1]=='dwarfmode/Default' and not text_entry()
end
function mouse_pos() return dfhack.screen.getMousePos() end

function graphics()
    local ok,value=pcall(function() return dfhack.screen.inGraphicsMode() end)
    return ok and not not value
end

-- Resolve an individual tile from the player's active interface. Texture
-- positions need not be consecutive, and change when a world is unloaded.
function interface_tile(x,y)
    if not (dfhack.screen and dfhack.screen.findGraphicsTile) then return end
    local ok,pos=pcall(dfhack.screen.findGraphicsTile,'INTERFACE_BITS',x,y)
    if ok and type(pos)=='number' and pos>0 then return pos end
end

function has_tiles()
    return graphics() and dfhack.textures and dfhack.textures.createTileset
        and dfhack.textures.getTexposByHandle
end

function create_tiles(pixels,width)
    local ok,tiles=pcall(dfhack.textures.createTileset,pixels,width,24,8,12,false)
    if ok then return tiles end
end

-- loadTileset caches by path even after deletion on 53.17-r1/r2. Only
-- createTileset gives each pool entry its own handles and grid.
function create_sheet(pixels,w,h,tw,th)
    local t=dfhack.textures
    if not (t and t.createTileset and t.getTexposByHandle and t.deleteHandle) then return nil,'unsupported' end
    local ok,handles=pcall(t.createTileset,pixels,w,h,tw,th,false)
    if ok and type(handles)=='table' and #handles>0 then return handles end
    return nil,'decode_failed'
end

-- 53.17-r1 can crash inside deleteHandle even after a multi-frame delay.
-- Keep unverified releases on the bounded process cache until validated.
function texture_lifetime()
    local release=reqscript('internal/anvilweave/hosts').release()
    return release=='53.17-r2' and 'dynamic' or 'process'
end

function release_sheet(handles)
    if texture_lifetime()~='dynamic' then return false end
    local t=dfhack.textures
    if not (t and t.deleteHandle) then return false end
    local ok,result=pcall(t.deleteHandle,handles)
    return ok and result~=false
end

function texpos(handle)
    local textures=dfhack.textures
    if not textures then return end
    local ok,value=pcall(textures.getTexposByHandle,handle)
    if ok and type(value)=='number' and value>0 then return value end
end

function utf_label(s)
    if utf8.len(s) then return s end
    local ok,text=pcall(dfhack.df2utf,s)
    if ok and type(text)=='string' and utf8.len(text) then return text end
    return '?'
end

function native(text)
    if not text:find('[\128-\255]') then return text end
    if not dfhack.utf2df or not dfhack.df2utf then return end
    local ok,s=pcall(dfhack.utf2df,text)
    if not ok or type(s)~='string' or s:find('%c') then return end
    local back,utf=pcall(dfhack.df2utf,s)
    if back and utf==text then return s end
end

local function pen(color)
    return {fg=color%8,bold=color>=8}
end

function text(x,y,s,color)
    dfhack.screen.paintString(pen(color),x,y,s,false)
end

function tile(x,y,pos,color)
    dfhack.screen.paintTile(pen(color),x,y,32,pos,false)
end

function mark(x,y,char,color,graphical)
    local pos
    if graphical and dfhack.screen.findGraphicsTile then
        local ok,t=pcall(dfhack.screen.findGraphicsTile,'CURSORS',4,3)
        if ok and type(t)=='number' and t>0 then pos=t end
    end
    dfhack.screen.paintTile(pen(color),x,y,char:byte(),pos,true)
end

function announce(text,color,x,y,z)
    if x and dfhack.gui.showZoomAnnouncement then
        return dfhack.gui.showZoomAnnouncement(df.announcement_type.REACHED_PEAK,
            xyz2pos(x,y,z),text,color%8,color>=8)
    end
    return dfhack.gui.showAnnouncement(text,color%8,color>=8)
end

function reveal(x,y,z)
    return dfhack.gui.revealInDwarfmodeMap(x,y,z,true,true)
end

-- DFHack owns shown screens. A client only needs weak references for cleanup.
local windows=setmetatable({},{__mode='k'})
function window(client,title,body)
    local view=dialogs().showMessage(title,body,COLOR_WHITE)
    if view and type(view)=='table' and view.dismiss then
        windows[client]=windows[client] or setmetatable({},{__mode='k'})
        windows[client][view]=true
    end
    return view
end

local function dismiss(view)
    if view.isActive and not view:isActive() then return false end
    view:dismiss()
    return true
end

function close(client)
    local owned,n=windows[client],0
    windows[client]=nil
    for view in pairs(owned or {}) do
        local ok,closed=pcall(dismiss,view)
        if ok and closed then n=n+1 end
    end
    return n
end
