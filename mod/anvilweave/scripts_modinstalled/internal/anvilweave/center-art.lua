-- AW home and shared window trim. Game sprites are resolved on opening.
--@ module=true
local host=reqscript('internal/anvilweave/host-ui')

-- x, y, width and height on the current game's INTERFACE_BITS page.
local sprites={
    secondary={32,42,5,2},secondary_on={37,42,5,2},
    scroll={0,13,2,3},find={35,0,3,3},
    frame={0,0,9,7},focus={13,0,3,3},rule={42,8,3,2},close={19,9,3,2},
    diamond={2,13,2,2},hover={4,13,2,2},overview={24,19,4,3},
}

-- Original 24px symbols for AW. Generate one small, bounded sheet on demand.
-- Repeat flat tiles at any column width without resampling the icons.
local symbols={
    anvil={
        '             Y  o  ',
        '          o  O     ',
        '             .     ',
        '       WWWWWWWWWWW ',
        ' HHHHHHHHHHHHHHHHH ',
        '  HSSSSSSSSSSSSSSS ',
        '   SSSSSKKKKKKKSSS ',
        '     KKKHSSSSSCKKK ',
        '        HSSSSC     ',
        '        HSSSSC     ',
        '       HSSSSSSC    ',
        '      HSSSSSSSSC   ',
        '    WHHHHHHHHHHHHC ',
        '    CCCCCCCCCCCCCC ',
    },
    sliders={
        '           YYy    ',
        '           Yoy    ',
        'HHHHHHHHHHHYoYHHHH',
        'KKKKKKKKKKKooOKKKK',
        '           OOO    ',
        '   YYy            ',
        '   Yoy            ',
        'HHHYoYHHHHHHHHHHHH',
        'KKKooOKKKKKKKKKKKK',
        '   OOO            ',
        '         YYy      ',
        '         Yoy      ',
        'HHHHHHHHHYoYHHHHHH',
        'KKKKKKKKKooOKKKKKK',
        '         OOO      ',
    },
    shield={
        '       YY       ',
        '    YYYoyYYY    ',
        'YYYYoyyyyoooYYYY',
        'YyCCCCCCCCCCKKKo',
        'YyCCCCCCCCCCKKKo',
        'YyCCCCCCCCCWGKKo',
        'YoCCCCCCCCWGgKKo',
        'YoCCCWCCCWGgKKKo',
        'YoCCCWWCWGgKKKKo',
        ' YyCCGWWWgKKKKo ',
        ' YoCCCGGgKKKKKo ',
        '  YoCCKgKKKKKo  ',
        '   YoCKKKKKKo   ',
        '    YoKKKKoo    ',
        '     yoKKoo     ',
        '       oo       ',
    },
    crate={
        '       YYyy       ',
        '    YYYyrooyyy    ',
        ' YYYyrooyyorroyyy ',
        'Yyrooyyyorrooyyyyo',
        'yYYYYorrooyyyrooro',
        'yrrroYYYYyyorrooOo',
        'yOrrrooroyorrooOKo',
        'yrOrrroooyorooOKro',
        'yrrOrrrooyoOOKrrro',
        'yrrrOrrooyOOKKrrro',
        'yorrOKrooyoKKOrroo',
        ' ooorKrooyorrOYoo ',
        '   oorrroyorroo   ',
        '     oooryooo     ',
        '       ooyo       ',
    },
    fort={
        '        ooYYY      ',
        '        oOOO       ',
        '        H          ',
        '      WHHHH        ',
        '      HSSSC        ',
        'WW WWHW WKSW WW WW ',
        'HHHHHHHHHHHHHHHHHH ',
        ' SSSSCSSSSSSCSSSS  ',
        ' SHSSCSSSSSSCSHSS  ',
        ' SKSSCSHWWHSCSKSS  ',
        ' SSSSCHKKKKHCSSSS  ',
        ' HHHHCHKOrKHCHHHH  ',
        ' SSSSCHKOrKHCSSSS  ',
        'HSSSSSHKOrKHSSSSSH ',
        'CCCCCCCKKKKCCCCCCC ',
    },
    code={
        ' HHHHHHHHHHHHHHHH ',
        'HCCCCCCCCCCCCCCCCS',
        'SCKKKKKKKKKKKKKKCS',
        'SKKWGKKKKKKKKKKKKS',
        'SKKKWGKKKKKKKKKKKS',
        'SKKKKWGKKKKKKKKKKS',
        'SKKKKKWGKKKKKKKKKS',
        'SKKKKWGKKKKKKKKKKS',
        'SKKKWGKKKKKKKKKKKS',
        'SKKWGKKKKYYYYYYKKS',
        'SCKKKKKKKKKKKKKKCS',
        ' SCCCCCCCCCCCCCCC ',
        '  SSSSSSSSSSSSSS  ',
    },
    layers={
        '       YY       ',
        '     YYyyYY     ',
        '   YYyyyyyyYY   ',
        ' YYyyyyyyyyyyYY ',
        'ooyyyyyyyyyyyyoo',
        '  oooyyyyyyooo  ',
        'HH   oooooo   HH',
        '  HHH      HHH  ',
        '     HHHHHH     ',
        'SS            SS',
        '  SSS      SSS  ',
        '     SSSSSS     ',
    },
    stop={
        '    RRRRRR    ',
        '  RRR    RRR  ',
        ' RR        RR ',
        ' R          R ',
        'RR          RR',
        'R            R',
        'R  RRRRRRRR  R',
        'R  RRRRRRRR  R',
        'R            R',
        'RR          RR',
        ' R          R ',
        ' RR        RR ',
        '  RRR    RRR  ',
        '    RRRRRR    ',
    },
    warn={
        '       YY       ',
        '      YYYY      ',
        '     YY  YY     ',
        '     YY  YY     ',
        '    YY    YY    ',
        '   YY  YY  YY   ',
        '   YY  YY  YY   ',
        '  YY   YY   YY  ',
        '  YY   YY   YY  ',
        ' YY          YY ',
        ' YY    YY    YY ',
        'YY            YY',
        'YYYYYYYYYYYYYYYY',
    },
    find={
        '    HHHHHH        ',
        '  HWWWSSSSHH      ',
        ' HWSCCCCCCSSH     ',
        ' HWCCCHHCCCSS     ',
        'HWSCCCHCCCCCSS    ',
        'HWSCCCCCCCCCSS    ',
        'HSSCCCCCCCCCSS    ',
        'HSSCCCCCCCCCSS    ',
        ' SSCCCCCCCCSS     ',
        ' SSCCCCCCCCSS     ',
        '  SSCCCCCCSSCy    ',
        '    SSSSSSCCYYy   ',
        '           YyyoO  ',
        '            YyyoO ',
        '             YyyoO',
        '              YyoO',
    },
}

local paper=0xff1c1c1c

-- A continuous bevel along the outer four pixels. Corner pieces use the
-- same distance from either edge so the rails meet without an inset or knot.
local function trim(add)
    local gold={0xff3078bf,0xff81dbff,0xff36aff2,0xff21496e}
    for name,edges in pairs{nw='lt',ne='rt',sw='lb',se='rb',
            top='t',bottom='b',left='l',right='r'} do
        local l,r=edges:find('l'),edges:find('r')
        local t,b=edges:find('t'),edges:find('b')
        add(name,function(x,y)
            local dx=l and x or r and 23-x or 24
            local dy=t and y or b and 23-y or 24
            local d=math.min(dx,dy)
            if d==1 and math.max(dx,dy)<8 then return 0xffb9eeff end
            return gold[d+1] or paper
        end)
    end
    -- Two little gold lozenges sit beside the title, clear of the outer rail.
    local function finial(x,y)
        local dist=math.abs(x-18)+math.abs(y-6)
        if dist<=2 then return 0xff71ceff end
        if dist==4 then return 0xff4a9add end
        if y==6 and x<12 then return x<5 and 0xff2c3e53 or 0xff376088 end
        return paper
    end
    add('title_left',finial)
    add('title_right',function(x,y) return finial(23-x,y) end)
end

local function cross(x,y,hot)
    local function inside(px,py)
        return px>=5 and px<=18 and py>=5 and py<=18 and
            math.min(math.abs(px-py),math.abs(px+py-23))<=2
    end
    if inside(x,y) then return hot and 0xffb6c0ff or 0xff6a64ef end
    if inside(x,y-1) then return 0xff2e2e84 end
    if hot and math.abs(2*x-23)+math.abs(2*y-23)<=40 then return 0xff282443 end
    return paper
end

local function build_sheet()
    local colors={W=0xfffff8ee,H=0xffe2d5bd,S=0xffb5a389,C=0xff6a5c4a,K=0xff332924,
        Y=0xff92dbff,y=0xff55a7ec,o=0xff326cbc,O=0xff244679,r=0xff325c8b,
        R=0xff768bff,G=0xffade693,g=0xff6baf66}
    local chips,parts={},{}
    local function add(key,draw)
        parts[key]=#chips*3+1
        chips[#chips+1]=draw
    end
    local function icon(key,lines,dim)
        local w=0
        for _,s in ipairs(lines) do w=math.max(w,#s) end
        local left,top=(24-w)//2,(24-#lines)//2
        add(key,function(x,y)
            local s=lines[y-top+1]
            if s and x>=left then
                local color=colors[s:sub(x-left+1,x-left+1)]
                if color then return dim and 0xff928e88 or color end
            end
            return 0
        end)
    end
    for _,key in ipairs{'anvil','sliders','shield','crate','fort','code','layers','stop','warn','find'} do
        icon(key,symbols[key])
    end
    icon('quiet_stop',symbols.stop,true)
    icon('quiet_warn',symbols.warn,true)
    trim(add)
    add('close',function(x,y) return cross(x,y,false) end)
    add('close_hot',function(x,y) return cross(x,y,true) end)
    add('divider',function(x,y)
        if x==7 and y>=4 and y<=19 then return 0xff484246 end
        return paper
    end)
    local function band(key,background,accent)
        add(key,function(x,y)
            if x<2 then return accent end
            return background
        end)
    end
    band('chosen',0xff343039,0xff5acafa)
    band('cursor',0xff242e36,0xff649bcc)
    band('hover',0xff2b2b2b,0xff676562)
    -- The first two columns form the field. Reuse its spare tile for the
    -- insertion point so that blinking never uploads another texture.
    add('field',function(x,y)
        if x>=17 and x<=18 and y>=3 and y<=20 then return 0xff5acafa end
        return 0xff141414
    end)
    add('rule',function(x,y)
        if y==6 then return 0xff484246 end
        return paper
    end)
    add('rail',function(x)
        if x==3 then return 0xff484246 end
        return paper
    end)
    local pixels={}
    for y=0,23 do
        for _,draw in ipairs(chips) do
            for x=0,23 do pixels[#pixels+1]=draw(x,y) end
        end
    end
    local width=24*#chips
    local handles=host.create_tiles(pixels,width)
    if handles and #handles==width//4 then
        return {handles=handles,pixels=pixels,width=width,parts=parts}
    end
end

local function resolve_hub()
    if not host.has_tiles() then return end
    if hub_sheet==nil then hub_sheet=build_sheet() or false end
    if not hub_sheet then return end
    local out={}
    for key,first in pairs(hub_sheet.parts) do
        local rows={{},{}}
        for j=1,2 do
            for i=1,3 do
                local handle=hub_sheet.handles[first+(j-1)*(hub_sheet.width//8)+i-1]
                local pos=host.texpos(handle)
                if not pos then return end
                rows[j][i]=pos
            end
        end
        out[key]=rows
    end
    return out
end

function resolve()
    if not host.graphics() then return end
    local atlas={}
    for key,s in pairs(sprites) do
        local rows={}
        for dy=0,s[4]-1 do
            local row={}
            for dx=0,s[3]-1 do
                local pos=host.interface_tile(s[1]+dx,s[2]+dy)
                if not pos then return end
                row[#row+1]=pos
            end
            rows[#rows+1]=row
        end
        atlas[key]=rows
    end
    local ok,hub=pcall(resolve_hub)
    if ok then atlas.hub=hub end
    return atlas
end

-- Left rail and content share a baseline. Reserve six targets even when the
-- details have to collapse. Coordinates are also used by Home:hit.
function geometry(w,h,native,searching)
    if w<46 or h<17 then return end
    local top=native and (h>=32 and 4 or 3) or (h>=20 and 3 or 2)
    local foot=h-(native and 3 or 2)
    local space=foot-top-1
    local step=math.min(4,space//6)
    local split=native and math.min(25,math.max(20,w//4)) or math.min(21,math.max(14,w//4))
    local close=w-(native and 4 or 3)
    -- Take up to three cells of button padding before dropping counters.
    -- Crossing the compact/normal height threshold must not hide them again.
    local min_span=3*12+23
    local find=math.min(w-7,math.max(min_span,w-10))
    -- Share the entire space up to the stationary search button. Reserve
    -- 21 cells plus padding for the prompt and 12 per compact counter.
    local meters,field={}
    if searching then
        field=find>=min_span and find-math.max(23,find*2//7) or 0
    end
    local span=field or find
    if span>0 then
        for i=1,3 do
            local x=(i-1)*span//3
            meters[i]={x=x,w=i*span//3-x}
        end
    end
    return {w=w,h=h,native=native,step=step,group_step=step,top=top,
        split=split,header=native and 3 or 2,foot=foot,actions=w//4,
        count=space//step,close=close,find=find,meters=meters,searching=searching,field=field}
end

function layout(w,h,searching)
    if w>=68 and h>=26 then return geometry(w,h,true,searching) end
end

local white={fg=COLOR_WHITE,keep_lower=true}
local function sprite(dc,x,y,rows)
    for dy,row in ipairs(rows) do
        dc:seek(x,y+dy-1)
        for _,pos in ipairs(row) do dc:tile(32,pos,white) end
    end
end

-- Fallback for a host that exposes vanilla tiles but no custom texture page.
local function surround(dc,x,y,w,h,rows)
    local sx,sy=#rows[1]//2,#rows//2
    for j,line in ipairs(rows) do
        local y1=y+j-1+(j>sy+1 and h-#rows or 0)
        local y2=y1+(j==sy+1 and h-#rows or 0)
        for i,pos in ipairs(line) do
            if i~=sx+1 or j~=sy+1 then
                local x1=x+i-1+(i>sx+1 and w-#line or 0)
                local x2=x1+(i==sx+1 and w-#line or 0)
                dc:fill(x1,y1,x2,y2,{ch=32,tile=pos,fg=COLOR_WHITE})
            end
        end
    end
end

local function rule(dc,tile,x1,y1,x2,y2)
    dc:fill(x1,y1,x2,y2,{ch=32,tile=tile,fg=COLOR_WHITE})
end

function border(dc,rect,atlas,version)
    local x,y=rect.x1,rect.y1
    local w,h=rect.x2-x+1,rect.y2-y+1
    local title='AnvilWeave  '..version
    local left=x+(w-#title)//2
    local hub=atlas.hub
    if hub then
        local right,bottom=rect.x2,rect.y2
        rule(dc,hub.top[1][2],x+3,y,right-3,y)
        rule(dc,hub.bottom[2][2],x+3,bottom,right-3,bottom)
        rule(dc,hub.left[1][1],x,y+2,x,bottom-2)
        rule(dc,hub.right[1][3],right,y+2,right,bottom-2)
        sprite(dc,x,y,hub.nw)
        sprite(dc,right-2,y,hub.ne)
        sprite(dc,x,bottom-1,hub.sw)
        sprite(dc,right-2,bottom-1,hub.se)
        sprite(dc,left-4,y+1,hub.title_left)
        sprite(dc,left+#title+1,y+1,hub.title_right)
    else
        surround(dc,x,y,w,h,atlas.frame)
        rule(dc,atlas.frame[4][5],left-3,y,left+#title+2,y+2)
        sprite(dc,left-3,y,atlas.diamond)
        sprite(dc,left+#title+1,y,atlas.diamond)
    end
    dc:seek(left,y+1):string('AnvilWeave',COLOR_YELLOW)
    dc:seek(left+12,y+1):string(version,COLOR_WHITE)
end

local function close_button(dc,x,a,over)
    local hub=a.hub
    sprite(dc,x,0,hub and (over and hub.close_hot or hub.close) or a.close)
end

-- The detail pages retain DFHack's horizontal tab widget and a fixed Home link.
function detailButton(dc,a,home,over,glyphs)
    if not home then
        close_button(dc,1,a,over)
        if not a.hub and over then surround(dc,0,0,5,3,a.focus) end
        return
    end
    local skin=over and a.secondary_on or a.secondary
    local glyph=over and home.selected or home.idle
    for j=1,2 do
        local pen={fg=over and COLOR_BLACK or COLOR_WHITE,
            write_to_lower=true,top_of_text=j==1,bottom_of_text=j==2}
        dc:seek(0,j-1)
        for k=0,9 do
            local pos=k<2 and k+1 or k>=8 and k-4 or 3
            local ch=not glyph and k>=3 and home.title:byte(k-2) or 32
            dc:tile(ch,skin[j][pos],pen)
        end
    end
    if glyph then glyphs.draw(dc,glyph,3,0,4,2) end
end

local function scroll(dc,b,a,index,count,over)
    local len=b.count*b.step
    local x,y=b.w-2,b.top
    local offset=1+((index-1)*(len-4))//(count-1)
    if not a then
        for j=0,len-1 do
            local mark=j==0 and '^^' or j==len-1 and 'vv' or j==offset and '<>' or ' |'
            dc:seek(x,y+j):string(mark,j==offset and COLOR_YELLOW or COLOR_GREY)
        end
        return
    end
    for j=0,len-1 do
        local row=a.scroll[j==0 and 1 or j==len-1 and 3 or 2]
        dc:seek(x,y+j):tile(32,row[1],white)
        dc:tile(32,row[2],white)
    end
    sprite(dc,x,y+offset,over and a.hover or a.diamond)
end

local counters={'registered','blocked','warnings'}
local counter_short={'short_reg','short_block','short_warn'}
local counter_art={'layers','stop','warn'}
local group_art={'anvil','sliders','shield','crate','fort','code'}
local buttons={{'Enter','open'},{'Ctrl-R','refresh'},{'Ctrl-L','language'},{'Esc','close'}}

-- Stretch a flat, two-cell-high field. A narrow colour line stays at its
-- original width. Text is painted on top without erasing the background.
local function band(dc,skin,x,y,w)
    for j=1,2 do
        dc:seek(x,y+j-1):tile(32,skin[j][1],white)
        dc:fill(x+1,y+j-1,x+w-1,y+j-1,{ch=32,tile=skin[j][2],fg=COLOR_WHITE,write_to_lower=true})
    end
    return skin[1][2]
end

local function header(self,dc,b,a,hub,bg,hover,num,label,text,names)
    local q=self.state.query
    local function cells(key)
        if self.state.lang=='en' or not self.supported then return #names[key][1] end
        return 2*utf8.len(names[key][2])
    end
    for i,m in ipairs(b.meters) do
        local key=counters[i]
        local n=self.info[key]
        local selected=not b.results and self.filter==i+1
        local hot=hover=='meter' and num==i
        local pen=(selected or hot) and COLOR_YELLOW or COLOR_WHITE
        local ink=i==1 and COLOR_WHITE or n==0 and COLOR_GREY
            or i==2 and COLOR_LIGHTRED or COLOR_YELLOW
        local count=tostring(n)
        local show_icon=hub and m.w>=18
        local lead=show_icon and 4 or 0
        local room=m.w-lead-#count-2
        local name=room>cells(key) and key or counter_short[i]
        local width=math.min(cells(name),room-1)
        local gap=math.min(2,room-width)
        local x=m.x+math.max(1,(m.w-lead-width-gap-#count)//2)
        local paper=bg
        if hub and (selected or hot) then
            paper=band(dc,selected and hub.chosen or hub.hover,m.x,0,m.w-1)
        end
        if hub and (i<3 or not b.searching) then
            local edge=m.x+m.w-1
            rule(dc,hub.divider[1][1],edge,0,edge,0)
            rule(dc,hub.divider[2][1],edge,1,edge,1)
        end
        if show_icon then
            local icon=counter_art[i]
            if i>1 and n==0 and not hot and not selected then icon='quiet_'..icon end
            sprite(dc,x,0,hub[icon])
            x=x+4
        elseif selected then text(dc,m.x,0,'>',COLOR_YELLOW,1,bg) end
        label(self,dc,x,0,name,pen,width,paper)
        text(dc,x+width+gap,0,count,ink,#count,paper)
    end
    if q then
        local x,width=b.field,b.find-b.field
        local field=hub and band(dc,hub.field,x,0,width) or bg
        local caret=x+1+b.pos-b.offset
        if #q==0 then
            label(self,dc,x+2,0,'search',COLOR_GREY,width-2,field)
        else
            text(dc,x+1,0,q:sub(b.offset+1,b.pos),COLOR_WHITE,b.pos-b.offset,field)
            text(dc,caret+1,0,q:sub(b.pos+1,b.offset+b.capacity),COLOR_WHITE,b.find-caret-1,field)
        end
        if b.caret~=false then
            if hub then
                for j=1,2 do dc:seek(caret,j-1):tile(32,hub.field[j][3],white) end
            else
                text(dc,caret,0,'|',COLOR_YELLOW,1,field)
            end
        end
    end
    if hub then
        if hover=='search' then band(dc,hub.hover,b.find,0,b.close-b.find-1) end
        sprite(dc,b.find+(b.native and 1 or 0),0,hub.find)
    elseif a and b.top>2 then sprite(dc,b.find,0,a.find)
    else text(dc,b.find,0,'[/]',q and COLOR_YELLOW or COLOR_WHITE,3) end
    if a then
        close_button(dc,b.w-3,a,hover=='close')
        if not hub and hover=='close' and b.native then surround(dc,b.close-1,0,5,3,a.focus) end
    else text(dc,b.close,0,'[x]',COLOR_LIGHTRED,3) end
end

local function groups(self,dc,b,hub,bg,hover,num,label,text)
    for i,group in ipairs(self.info.groups) do
        local y=b.top+(i-1)*b.group_step+(b.group_step==4 and 1 or 0)
        local active=i==self.state.group and not b.results and not self.state.status
        local hot=hover=='group' and num==i
        local pen=(active or hot) and COLOR_YELLOW or COLOR_WHITE
        local x,paper=2,bg
        if hub then
            if active or hot then
                paper=band(dc,active and hub.chosen or hub.hover,0,y,b.split-1)
            end
            if b.native then
                sprite(dc,2,y,hub[group_art[i]])
                x=6
            end
        elseif active or hot then
            text(dc,0,y,'>',pen,1,bg)
        end
        local key=group.id
        if b.split-x-1<13 and (i==2 or i==3) then key='short_'..key end
        label(self,dc,x,y,key,pen,b.split-x-1,paper)
    end
end

local function item(self,dc,b,hub,bg,row,i,over,label,text,names)
    local selected=i==self.index
    local endx=b.w-(b.scrollable and 3 or 0)
    local y=b.top+(i-self.first)*b.step+(b.step==4 and 1 or 0)
    local x=b.split+3
    if hub and (selected or over) then
        bg=band(dc,selected and hub.cursor or hub.hover,b.split+2,y,endx-b.split-2)
    elseif selected or over then
        text(dc,b.split+1,y,'>',COLOR_YELLOW,1,bg)
    end
    if hub then x=x+1 end
    local pen=(selected or over) and COLOR_YELLOW or COLOR_WHITE
    local available=endx-x-1
    local key=row.label or row.extension and 'extension' or row.page
    local help=row.notice and 'watch_notice' or 'help_'..key
    local english=self.state.lang=='en' or not self.supported
    if row.review and not row.review.unavailable then
        local counts=row.review.counts
        local tag=counts.blocked>0 and 'watch_blocked' or counts.lost>0 and 'watch_lost'
            or counts.check>0 and 'watch_check'
        if tag then
            local count=counts.blocked>0 and counts.blocked or counts.lost>0 and counts.lost or counts.check
            local size=english and #names[tag][1] or 2*utf8.len(names[tag][2])
            local ink=counts.blocked>0 and COLOR_LIGHTRED or COLOR_YELLOW
            local start=endx-size-#tostring(count)-3
            if start-x>=15 then
                label(self,dc,x,y,key,COLOR_YELLOW,start-x-1,bg)
                label(self,dc,start,y,tag,ink,size,bg)
                text(dc,start+size+1,y,tostring(count),ink,#tostring(count),bg)
                return
            end
        end
    end
    if row.caption then
        -- Lead with the actual mod, keeping its status or destination visible
        -- even when the identifier has to be clipped.
        local tag,ink=key,COLOR_GREY
        if row.state=='BLOCKED' then tag,ink='blocked',COLOR_LIGHTRED
        elseif row.state=='WARNING' then tag,ink='warnings',COLOR_YELLOW
        elseif b.results and row.page=='mods' then tag='profile'
        elseif row.state=='READY' then tag,ink='ready',COLOR_LIGHTGREEN end
        if tag=='settings' then tag='short_settings' end
        local side=english and #names[tag][1] or 2*utf8.len(names[tag][2])
        local suffix=row.warnings and 'x'..row.warnings or row.version
        if suffix and #suffix+side+14>available then suffix=nil end
        local span=available-side-(suffix and #suffix+2 or 0)-2
        text(dc,x,y,row.display,pen,span,bg)
        if suffix then text(dc,x+span+1,y,suffix,COLOR_GREY,#suffix,bg) end
        label(self,dc,endx-1-side,y,tag,ink,side,bg)
    else
        local span=english and 24 or 19
        local hint=row.locked and 'locked' or available>=44 and names[help] and help
        if hint then
            local need=english and #names[hint][1] or 2*utf8.len(names[hint][2])
            if available<span+need then hint=nil end
        end
        label(self,dc,x,y,key,row.locked and COLOR_GREY or row.notice and COLOR_YELLOW or pen,hint and span-1 or available,bg)
        if hint then label(self,dc,x+span,y,hint,COLOR_GREY,available-span,bg)
        elseif row.locked then text(dc,endx-2,y,'-',COLOR_GREY,1,bg) end
    end
end

function paint(self,dc,b,hover,num,label,text,names)
    local a=b.native and self.atlas
    local hub=self.atlas and self.atlas.hub
    local bg=self.atlas and self.atlas.frame[4][5]
    local bar=b.foot-1
    if hub or a then
        local edge=hub and hub.rule[1][1] or a.rule[1][1]
        if b.top>2 then rule(dc,edge,0,2,b.w-1,2) end
        rule(dc,edge,0,bar,b.w-1,bar)
        rule(dc,hub and hub.rail[1][1] or a.rule[1][2],b.split,b.top,b.split,bar-1)
    else
        if b.top>2 then text(dc,0,2,string.rep('-',b.w),COLOR_GREY,b.w) end
        for y=b.top,bar-1 do text(dc,b.split,y,'|',COLOR_GREY,1) end
        text(dc,0,bar,string.rep('-',b.w),COLOR_GREY,b.w)
    end
    header(self,dc,b,self.atlas,hub,bg,hover,num,label,text,names)
    groups(self,dc,b,hub,bg,hover,num,label,text)
    for i=self.first,math.min(#self.rows,self.first+b.count-1) do
        item(self,dc,b,hub,bg,self.rows[i],i,hover=='row' and num==i,label,text,names)
    end
    if #self.rows==0 then
        local empty=b.results and 'no_hits' or self.filter==3 and 'no_blocked'
            or self.filter==4 and 'no_warnings' or self.filter==2 and 'no_mods' or 'empty'
        local y=b.top+(bar-b.top)//2-1
        label(self,dc,b.split+3,y,empty,COLOR_WHITE,b.w-b.split-4,bg)
    end
    if b.scrollable then
        scroll(dc,b,self.atlas,self.index,#self.rows,hover=='scroll' or hover=='up' or hover=='down')
    end
    local note=self.error or (not self.supported and 'No bitmap font. Using English.')
    if note=='locked' then text(dc,1,bar,'Load a fortress first',COLOR_YELLOW,b.w-2)
    elseif note then text(dc,1,bar,note,COLOR_LIGHTRED,b.w-2) end
    local y=b.h-2
    for i,f in ipairs(buttons) do
        local x=(i-1)*b.actions
        local over=hover=='footer' and num==i
        local key=f[1]
        if b.actions<17 and (i==2 or i==3) then key='C-'..key:sub(-1) end
        local name=f[2]
        if b.actions<14 and i==3 then name='lang_short' end
        if i==4 and (self.state.query or self.state.status) then name='exit_search' end
        text(dc,x+1,y,key,over and COLOR_YELLOW or COLOR_LIGHTGREEN,6,bg)
        label(self,dc,x+2+#key,y,name,over and COLOR_YELLOW or COLOR_WHITE,b.actions-2-#key,bg)
    end
end

-- Shared drawing primitives for the detail pages and quick menu.
drawSprite,drawBand,drawRule,drawClose=sprite,band,rule,close_button
