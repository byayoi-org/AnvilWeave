--@ module=true
-- One temporary binding per inspector. Never mount onto the target client,
-- start a gameplay timeline, or change the selected provider to inspect it.
local animation=reqscript('internal/anvilweave/animation')
local assets=reqscript('internal/anvilweave/assets')
local time=reqscript('internal/anvilweave/host-time')
local ui=reqscript('internal/anvilweave/host-ui')
local Preview={}
Preview.__index=Preview

function new(renderer,sounds)
    return setmetatable({renderer=renderer,sounds=sounds,owner={id='@preview'}},Preview)
end

function Preview:close()
    self.cmd,self.track,self.started=nil,nil,nil
    self.renderer.assets:clear(self.owner)
    self.sounds:clear(self.owner)
end

local function file(slot,patch)
    if patch then return patch.origin,patch.value end
    return slot.origin,slot.base.path
end

local function image(self,slot,patch,fade)
    local origin,path=file(slot,patch)
    return self.renderer.assets:register(self.owner,origin,'image',path,slot.base.opts,fade,slot.base.tiles)
end

local function open(self,index,path,source)
    local slot=index.slots[path]
    if not slot then return nil,'unknown_resource' end
    local patch
    if source~=slot.target then
        patch=slot.options[source]
        if not patch then return nil,'unknown_provider' end
        if patch.invalid then return nil,'resource_animation' end
    end
    if slot.kind=='translations' then
        local entry=patch and patch.value or slot.base
        return {label=source,text=entry.text}
    elseif slot.kind=='sounds' then
        local origin,wav=file(slot,patch)
        local ok,why=self.sounds:register(self.owner,origin,'sound',wav,slot.base.opts)
        if not ok then return nil,why end
        ok,why=self.sounds:play(self.owner,'sound')
        if not ok then return nil,why end
        local ms=self.sounds:binding(self.owner,'sound').sample.duration
        return {label=source..' / '..ms..' ms'}
    end
    local label=source
    local track
    if slot.kind=='animations' then
        track=animation.validate(self.renderer.name,slot.key,patch and patch.value or slot.base)
        slot=index.slots[slot.target..'/images/'..track.image]
        if not slot then return nil,'missing_image' end
        patch=slot.patch
        label=label..' / '..track.duration..' '..track.clock
    end
    local ok,why=image(self,slot,patch,track and track.fade)
    -- A missing dependency should not prevent inspecting the preset.
    -- A direct image request, however, must show the exact file or fail.
    if not ok and track and patch then
        ok,why=image(self,slot,nil,track.fade)
        label=label..' / original image'
    end
    if not ok then return nil,why end
    self.cmd=self.renderer.assets:command(self.owner,'image')
    if track then
        self.track,self.started=track,time.milliseconds()
    else
        local sheet=self.cmd.binding.sheet
        label=label..' / '..sheet.w..'x'..sheet.h
    end
    return {label=label}
end

function Preview:start(index,path,source)
    self:close()
    local ok,result,why=pcall(open,self,index,path,source)
    if not result or not ok then
        self:close()
        if not ok then return nil,tostring(result) end
    end
    return result,why
end

-- Center the motion envelope and fit long travel to the inspector pane.
local function offset(size,extent,travel,position)
    local space=size-extent
    if space<=0 or travel==0 then return space//2 end
    local distance=math.min(space,math.abs(travel))
    if travel<0 then distance=-distance end
    return (space-distance)//2+math.floor(position*distance/travel+0.5)
end

function Preview:draw(dc,width,height)
    local cmd,t=self.cmd,self.track
    if not cmd or width<=0 or height<=0 then return end
    local p
    if t then
        p=animation.preview_pose(t,(time.milliseconds()-self.started)&0xffffffff)
        if p.level==0 then return end
        cmd.index,cmd.level=p.tile,p.level
    end
    local cells,cols,rows=assets.resolve(cmd,ui.graphics())
    if not cells then
        dc:seek(0,0):string(cols:sub(1,width),COLOR_WHITE)
        return
    end
    local x=offset(width,cols,t and t.dx or 0,p and p.dx)
    local y=offset(height,rows,t and t.dy or 0,p and p.dy)
    for i,pos in ipairs(cells) do
        local cx,cy=x+(i-1)%cols,y+(i-1)//cols
        if cx>=0 and cy>=0 and cx<width and cy<height then
            dc:seek(cx,cy):tile(32,pos,COLOR_WHITE)
        end
    end
end
