--@ module=true
-- Six 32x36 buttons in one immutable 16x3 grid of DF text cells.
local host=reqscript('internal/anvilweave/host-ui')
local width,height=32,36
local ink={fg=COLOR_WHITE,keep_lower=true}

-- Molten edge, polished face, forged steel and an inset shadow. Colors
-- are packed ABGR, as in the management center's tile sheet.
local colors={
    W=0xfffffcf2,H=0xffeee0c8,S=0xffd2b59a,B=0xffaa8c6d,
    C=0xff76593f,D=0xff4e3727,K=0xff211610,
    Y=0xffb9eeff,y=0xff59c2ff,o=0xff2e86eb,O=0xff26579b,
}
local anvil={
    '          y',
    '    o    yYy',
    '     y    y     o',
    '              oy',
    '       o    o',
    '          y',
    '        KKKKKKKKKKKKKKKKK',
    '        KyyyYWWWWWWWWWWHK',
    ' KKKKKKKHooooyyHHHHHHHHSK',
    ' KWHHHHHHSSSSSSSSSSSSSSBK',
    '  KHHSSSSBBBBBBBBBBBBBBCK',
    '   KSSSBBCCCCCCCCCCCCCCDK',
    '    KBBCCDDDDDDDDDDDDDDDK',
    '     KKKKCHHBBBBBCCCDKKKK',
    '         KSHHSSSSBBCDK',
    '          KHHSSSSBCDK',
    '          KHHSSSSBCDK',
    '          KHHSSSSBCDK',
    '         KSHHSSSSBBCDK',
    '        KSHHSSSSSSBBCDK',
    '      KKHHSSSSSSSSSSBDKK',
    '     KWHHHHHHHHHHHHHHHHSK',
    '     KSBBBBBBBBBBBBBBBBCK',
    '     KCDDDDDDDDDDDDDDDDDK',
    '     KKKKKKKKKKKKKKKKKKKK',
}
local badge={
    '   kkkk',
    '  krrrsk',
    ' krWWrrsk',
    ' krWrrrsk',
    ' krrrrrsk',
    ' krrrrssk',
    '  kssssk',
    '   kkkk',
}
local ruby={k=0xff151429,r=0xff4635ff,s=0xff3019af,W=0xffcbdeff}
local amber={k=0xff17243e,r=0xff42c4ff,s=0xff1471b9,W=0xffceffff}
local function pixel(x,y,hot,marker)
    local edge=math.min(x,y,width-1-x,height-1-y)
    if edge==0 then return 0xff21496e end
    if edge==1 then
        if hot or x+y<9 then return colors.Y end
        return (x==1 or y==1) and 0xff81dbff or 0xff36aff2
    end
    if edge==2 then return hot and 0xff3078bf or 0xff251e1c end
    if marker and x>=19 then
        local row=badge[y-2]
        local c=row and marker[row:sub(x-18,x-18)]
        if c then return c end
    end
    local row=anvil[y-4]
    local c=row and colors[row:sub(x-2,x-2)]
    if c then return c end
    if x+y<26 then return hot and 0xff334456 or 0xff33282d end
    return hot and 0xff273341 or 0xff251f20
end

local function build()
    local pixels={}
    for y=0,height-1 do
        for variant=0,5 do
            for x=0,width-1 do
                pixels[#pixels+1]=pixel(x,y,variant%2==1,variant>=4 and amber or variant>=2 and ruby)
            end
        end
    end
    local handles=host.create_sheet(pixels,6*width,height,8,12)
    if handles and #handles==72 then
        return {pixels=pixels,width=6*width,height=height,handles=handles}
    end
end

-- Rebind after loading a world. Numeric texture positions can change
-- while the underlying handles remain valid.
function resolve()
    if not host.has_tiles() then return end
    if launcher_sheet==nil or launcher_sheet and launcher_sheet.width~=6*width then launcher_sheet=build() or false end
    if not launcher_sheet then return end
    local atlas={}
    for variant=0,5 do
        local rows={{},{},{}}
        for y=0,2 do
            for x=1,4 do
                local pos=host.texpos(launcher_sheet.handles[24*y+4*variant+x])
                if not pos then return end
                rows[y+1][x]=pos
            end
        end
        atlas[variant+1]=rows
    end
    return atlas
end

function paint(dc,atlas,hot,blocked,changed)
    if not atlas then
        local color=hot and COLOR_YELLOW or COLOR_WHITE
        dc:seek(0,0):string('+--+',color)
        dc:seek(0,1):string('|AW|',color)
        dc:seek(0,2):string('+--+',color)
        if blocked or changed then dc:seek(3,0):string('!',blocked and COLOR_LIGHTRED or COLOR_YELLOW) end
        return
    end
    local rows=atlas[1+(hot and 1 or 0)+(blocked and 2 or changed and 4 or 0)]
    for y,row in ipairs(rows) do
        dc:seek(0,y-1)
        for _,pos in ipairs(row) do dc:tile(32,pos,ink) end
    end
end
