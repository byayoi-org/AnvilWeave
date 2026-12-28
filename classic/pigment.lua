--@ module=true
-- File selection belongs to Studio. The native sampler receives bounded PNG
-- bytes and returns 8x12 RGBA stamps independent of map textures.
local signature='\137PNG\r\n\26\n\0\0\0\13IHDR'
local function dimensions(bytes)
    if type(bytes)~='string' then return nil,'invalid_png' end
    if #bytes>8388608 then return nil,'png_limit' end
    if #bytes<57 or bytes:sub(1,16)~=signature then return nil,'invalid_png' end
    local w,h=string.unpack('>I4I4',bytes,17)
    if w<1 or h<1 or w>2048 or h>2048 then return nil,'png_limit' end
    return w,h
end
local function sample(driver,key,size,...)
    if type(driver)~='table' or type(driver[key])~='function' then return nil,'png_unavailable' end
    local ok,rgba,why=pcall(driver[key],...)
    if not ok then return nil,'png_decode' end
    if type(rgba)=='string' and #rgba==size then return rgba end
    if why=='invalid_png' or why=='png_limit' or why=='invalid_grid' and key=='grid' then return nil,why end
    return nil,'png_decode'
end
function import(bytes,driver)
    local w,h=dimensions(bytes)
    if not w then return nil,h end
    return sample(driver,'rgba',384,bytes)
end
local function bounded(v,lo,hi)
    return type(v)=='number' and math.tointeger(v) and v>=lo and v<=hi
end
-- first is a zero-based cell index. Without span read a linear page. An
-- explicit span reads a rectangle and never wraps past its right edge.
function grid(bytes,driver,cols,rows,first,count,span)
    local w,h=dimensions(bytes)
    if not w then return nil,h end
    if not bounded(cols,1,w) or not bounded(rows,1,h) or not bounded(count,1,64)
        or cols*rows>65536 or not bounded(first,0,cols*rows-count)
        or w%cols~=0 or h%rows~=0 then return nil,'invalid_grid' end
    if span~=nil then
        if not bounded(span,1,cols) or count%span~=0 or first%cols+span>cols
            or first//cols+count//span>rows then return nil,'invalid_grid' end
        return sample(driver,'grid',384*count,bytes,cols,rows,first,count,span)
    end
    return sample(driver,'grid',384*count,bytes,cols,rows,first,count)
end

local function level(r,g,b)
    return (30*r+59*g+11*b+50)//100
end

-- Place the shadow, accent and highlight from each AW maker palette at
-- their own luminance. Interpolate between them to keep the lightness
-- differences in a drawing, including antialiased lines.
local ramps={}
local function ramp(theme)
    if ramps[theme] then return ramps[theme] end
    local colors=reqscript('internal/anvilweave/ascii-v1/brush-atlas').sheets[theme].colors
    local result={}
    local x,r,g,b=0,0,0,0
    for _,p in ipairs{colors[4],colors[12],colors[9],0xffffffff} do
        local red,green,blue=(p>>24)&255,(p>>16)&255,(p>>8)&255
        local stop=level(red,green,blue)
        local length=stop-x
        for i=0,length do
            local function mix(a,b) return (a*(length-i)+b*i+length//2)//length end
            result[x+i]=string.char(mix(r,red),mix(g,green),mix(b,blue))
        end
        x,r,g,b=stop,red,green,blue
    end
    ramps[theme]=result
    return result
end

function tint(pixels,theme)
    if type(pixels)~='string' or #pixels~=384 then return nil,'invalid_pixels' end
    if theme~='ember' and theme~='frost' and theme~='grove' and theme~='vault' then
        return nil,'invalid_theme'
    end
    local lookup,out=ramp(theme),{}
    for i=1,384,4 do
        local r,g,b,a=pixels:byte(i,i+3)
        out[#out+1]=a==0 and pixels:sub(i,i+3) or lookup[level(r,g,b)]..string.char(a)
    end
    return table.concat(out)
end

-- Classic default foreground colours. This quantization is for the GUI
-- only. Project files and exported atlases always keep the full RGBA.
local palette={
    {0,0,0},{32,125,241},{162,220,52},{113,187,176},
    {255,17,58},{167,60,213},{215,155,45},{192,192,192},
    {160,160,160},{140,102,255},{19,253,101},{18,254,207},
    {255,113,17},{232,17,255},{255,225,17},{255,255,255},
}
function nearest(r,g,b)
    local best,score=0,math.huge
    for i,c in ipairs(palette) do
        local x,y,z=r-c[1],g-c[2],b-c[3]
        local d=30*x*x+59*y*y+11*z*z
        if d<score then best,score=i-1,d end
    end
    return best
end
