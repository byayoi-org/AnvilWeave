--@ module=true
-- Use only the local brush inventory or a verified data-pack catalog row.
-- No file handles or decoder state persist between UI actions.
local per_page,limit=12,8*1024*1024
local function allowed(name)
    if type(name)~='string' or #name>255 or name:sub(1,1)=='.'
       or not name:lower():match('^.+%.png$') or name:find('[%c:/\\*?"<>|]')
       or not utf8.len(name) then return false end
    -- Even with an extension Windows can treat these as devices.
    local base=name:match('^([^.]+)'):upper():gsub(' +$','')
    if base=='AUX' or base=='NUL' or base=='CON' or base=='PRN'
       or base:match('^COM%d$') or base:match('^LPT%d$') then return false end
    for _,cp in utf8.codes(name) do
        if cp>=0xd800 and cp<=0xdfff or cp>=0x202a and cp<=0x202e
           or cp>=0x2066 and cp<=0x2069 then return false end
    end
    return true
end

-- Source names stay in the validated directory entry set, never in the
-- category UI. An explicit WxH suffix is a tile grid, not a pixel size.
categories={'all','wall','floor','plant','decor','other','large'}
local english={
    wall='wall walls roof roofs tower rampart battlement masonry parapet facade fence fortification',
    floor='floor floors flooring ground tile tiles paving pavement path road plaza carpet rug',
    plant='tree trees leaf leaves bush flower flowers plant plants grass vine shrub sapling grove garden forest arbor orchard meadow canopy',
    decor='decor decoration ornament pattern motif emblem badge mosaic banner flag lamp statue trim furniture door window rooms room interior building',
}
local zh={
    {'wall','墙','牆','城垛','屋顶','屋頂','塔楼','塔樓','围栏','圍欄'},
    {'floor','地面','地板','地砖','地磚','铺地','鋪地','路面','地毯'},
    {'decor','花纹','花紋','装饰','裝飾','纹样','紋樣','徽记','徽記','图案','圖案','徽章','旗','图腾','家具','门','門','窗','灯','燈','雕像'},
    {'plant','植物','树','樹','草','花','藤','枝','灌木','葉','叶'},
}
local words={}
for k,names in pairs(english) do for word in names:gmatch('[a-z]+') do words[word]=k end end
local function classify(text)
    local name=text:lower()
    -- Prefer a manifest surface to more general selector names like decor.
    local face=name:match('part:(%a+)') or name:match('face:(%a+)')
    if face and not (face=='tile' or face=='zone') and words[face] then return words[face] end
    face=name:match('face:(%a+)')
    if words[face] then return words[face] end
    for _,group in ipairs(zh) do
        for i=2,#group do if name:find(group[i],1,true) then return group[1] end end
    end
    for word in name:gmatch('[a-z]+') do if words[word] then return words[word] end end
    return 'other'
end
local function dimensions(name)
    local w,h=name:lower():match('[_%-%s](%d+)x(%d+)%.png$')
    if not w then return 1,1 end
    w,h=tonumber(w),tonumber(h)
    if w<1 or w>8 or h<1 or h>8 then return 1,1,'grid_limit' end
    return w,h
end
-- A favorite is a local RGBA snapshot, independent of its source pack.
-- Use stable source keys, not positions in filtered lists.
local function key(pack,p)
    return pack and ('@'..pack..'/'..p.index) or ('#'..p.name)
end
local function dense(a,limit)
    if type(a)~='table' or #a>limit then return false end
    local n=0
    for i in pairs(a) do
        if type(i)~='number' or i%1~=0 or i<1 or i>#a then return false end
        n=n+1
    end
    return n==#a
end
local function valid(p)
    if type(p)~='table' or type(p.name)~='string' or #p.name>255 or not utf8.len(p.name)
        or p.name:find('[%c]') or p.name=='' then return false end
    if p.pack then
        if type(p.pack)~='string' or #p.pack>48 or not p.pack:match('^[a-z][a-z0-9_-]*$')
           or math.type(p.index)~='integer' or p.index<0 or p.index>65535 then return false end
    elseif not allowed(p.name) then return false end
    if not (english[p.category] or p.category=='other') or math.type(p.w)~='integer'
       or math.type(p.h)~='integer' or p.w<1 or p.w>8 or p.h<1 or p.h>8
       or not dense(p.data,64) or #p.data~=p.w*p.h then return false end
    for _,s in ipairs(p.data) do
        if type(s)~='string' or #s~=512 or s:find('[^+/a-zA-Z0-9]') then return false end
    end
    return true
end
function favorites(doc)
    if not doc or type(doc)~='table' or doc.format~='aw-brush-favorites-1'
       or not dense(doc.items,128) then return nil,'favorites_invalid' end
    local f={by={},list=doc.items,count=0}
    for _,p in ipairs(f.list) do
        if not valid(p) then return nil,'favorites_invalid' end
        local k=key(p.pack,p)
        f.count=f.count+#p.data
        if f.by[k] or f.count>512 then return nil,'favorites_invalid' end
        f.by[k]=p
    end
    return f
end
function toggle(screen,f,page,i)
    local old=page.items[i]
    if not old or not f then return nil,'favorites_invalid' end
    local k=key(old.pack or page.pack,old)
    local doc={format='aw-brush-favorites-1',items={}}
    for _,v in ipairs(f.list) do
        if v~=f.by[k] then table.insert(doc.items,v) end
    end
    if f.by[k] then return doc,'unstarred' end
    if #f.list>=128 or f.count+old.w*old.h>512 then return nil,'favorites_limit' end
    local p,err=pick(screen,page,i)
    if not p then return nil,err end
    local brush=reqscript('internal/anvilweave/ascii-v1/brush')
    local item={name=p.name,category=p.category,w=p.w,h=p.h,pack=page.pack,index=p.index,data={}}
    for j,v in ipairs(p.cells or {p.raw}) do item.data[j]=brush.encode(v) end
    if not valid(item) then return nil,'favorites_invalid' end
    table.insert(doc.items,1,item)
    return doc,'starred'
end
local tags={wall='墙 屋顶',floor='地面 地板 地砖',plant='植被 植物',decor='装饰',other='其他'}
local function matches(result,p)
    if result.query=='' then return true end
    local text=table.concat({p.name,p.category,tags[p.category] or '',p.pack or result.pack or '',
        p.w..'x'..p.h,p.w*p.h>1 and 'large 多格' or ''},' '):lower()
    for token in result.query:gmatch('%S+') do
        if not text:find(token,1,true) then return false end
    end
    return true
end
local function collect(result,items,number)
    local c=result.counts
    local filtered={}
    for _,p in ipairs(items) do
        if matches(result,p) then
            c.all=c.all+1
            c[p.category]=c[p.category]+1
            local large=p.w*p.h>1
            if large then c.large=c.large+1 end
            if result.category=='all' or result.category==p.category or result.category=='large' and large then
                p.starred=result.stars and result.stars.by[key(p.pack or result.pack,p)]~=nil
                filtered[#filtered+1]=p
            end
        end
    end
    result.total=#filtered
    result.pages=math.max(1,(result.total+per_page-1)//per_page)
    result.page=math.min(result.pages,math.max(1,math.tointeger(number) or 1))
    local first=(result.page-1)*per_page+1
    for i=first,math.min(#filtered,first+per_page-1) do
        result.items[#result.items+1]=filtered[i]
    end
end

local function split(raw,n)
    if type(raw)~='string' or #raw~=n*384 then return end
    local cells={}
    for i=1,n do cells[i]=raw:sub(1+(i-1)*384,i*384) end
    return cells
end
local function grid(screen,bytes,cols,rows,first,n,width)
    local map=reqscript('anvilweave-ascii')
    if not map.importStudioGrid then return nil,'png_unavailable' end
    local raw,why
    if width then raw,why=map.importStudioGrid(screen,bytes,cols,rows,first,n,width)
    else raw,why=map.importStudioGrid(screen,bytes,cols,rows,first,n) end
    local data=split(raw,n)
    if not data then return nil,why or 'png_decode' end
    return data
end
local function thumbnail(screen,path,item)
    local f=io.open(path,'rb')
    if not f then return nil,'read_failed' end
    local ok,bytes=pcall(f.read,f,limit+1)
    f:close()
    if not ok then return nil,'read_failed' end
    if not bytes then return nil,'invalid_png' end
    if #bytes>limit then return nil,'png_limit' end
    if item.w*item.h>1 then
        local stamps,err=grid(screen,bytes,item.w,item.h,0,item.w*item.h)
        if not stamps then return nil,err end
        item.cells=stamps
        return stamps[1]
    end
    return reqscript('anvilweave-ascii').importStudioPNG(screen,bytes)
end

local function from_disk(screen,number,result)
    local dir=dfhack.getDFPath()..'/dfhack-config/aw-brushes'
    local fs=dfhack.filesystem
    if not fs.exists(dir) then
        if not fs.mkdir_recursive(dir) then return result,'write_failed' end
    end
    local ok,entries=pcall(fs.listdir_recursive,dir,0,false)
    if not ok or type(entries)~='table' then return result,'read_failed' end
    if #entries>4096 then return result,'inventory_limit' end
    local names={}
    for _,entry in ipairs(entries) do
        if not entry.isdir and allowed(entry.path) then
            local w,h,err=dimensions(entry.path)
            names[#names+1]={name=entry.path,w=w,h=h,category=classify(entry.path),error=err}
        end
    end
    table.sort(names,function(a,b)return a.name<b.name end)
    collect(result,names,number)
    for _,item in ipairs(result.items) do
        if not item.error then
            local loaded,raw,err=pcall(thumbnail,screen,dir..'/'..item.name,item)
            if not loaded then raw,err=nil,'read_failed' end
            item.raw,item.error=raw,err
        end
    end
    return result
end

-- Always go through the same selected versions, conflict checks and image
-- rules as the pack manager. The shelf does not activate packs, run package
-- scripts or write to either Steam content or the user's brush folder.
local function inventory()
    local catalog=reqscript('internal/anvilweave/ascii-v1/catalog')
    local ok,cat,why=pcall(catalog.scan)
    if not ok or not cat then return nil,ok and why or 'read_failed' end
    return cat,catalog
end
local function stamps(spec)
    local by_index={}
    for key,index in pairs(spec.rules) do
        local rect=spec.rectangles[key]
        local w,h=rect and rect.w or 1,rect and rect.h or 1
        if w<=8 and h<=8 then
            local line=spec.lines[key]
            local function add(n)
                -- Some atlas indices have multiple uses. Prefer the earliest
                -- declaration, so names and filters are stable across reloads.
                if not by_index[n] or line<by_index[n].line then
                    by_index[n]={line=line,w=w,h=h,category=classify(key),index=n,
                                 name=('#%d  %s'):format(n,key:match('part:(%a+)') or key:match('^%a+') or 'tile')}
                end
            end
            local seq=spec.effects[key] or spec.tracks[key]
            if seq then for _,n in ipairs(seq.frames) do add(n) end else add(index) end
        end
    end
    local items={}
    for _,p in pairs(by_index) do items[#items+1]=p end
    table.sort(items,function(a,b)return a.index<b.index end)
    return items
end

local priority={workshop=1,installed=2,mods=3}
function packs()
    local cat,why=inventory()
    if not cat then return {},why end
    local out={}
    for _,row in ipairs(cat.rows) do
        if not row.error and priority[row.source] then
            local count=#stamps(row.spec)
            if count>0 then
                out[#out+1]={id=row.id,source=row.source,count=count,name=row.spec.name or row.id}
            end
        end
    end
    table.sort(out,function(a,b)
        if a.source==b.source then return a.id<b.id end
        return priority[a.source]<priority[b.source]
    end)
    return out
end

-- Retain only the PNG used for the current page of multi-cell stamps.
-- The editor may not see a different image if Steam updates it mid-click.
local pending=setmetatable({},{__mode='k'})
local function from_pack(screen,number,result)
    local cat,catalog=inventory()
    if not cat then return result,catalog end
    local row=cat.index[result.pack]
    if not row or row.error or not priority[row.source] then return result,'pack_missing' end
    result.source=row.source
    collect(result,stamps(row.spec),number)
    if #result.items==0 then return result end
    local ok,bytes,why=pcall(catalog.image,row)
    if not ok or not bytes then
        result.items={}
        return result,ok and why or 'read_failed'
    end
    local cols=row.spec.columns
    local rows=string.unpack('>I4',bytes,21)//row.spec.th
    -- A page of 12 neighboring cells requires one decode. Sparse filters
    -- are split into bounded windows, never decoding the entire atlas to Lua.
    local i=1
    while i<=#result.items do
        local first=result.items[i].index
        local j=i
        while j<#result.items and result.items[j+1].index-first<64 do j=j+1 end
        local loaded,data,err=pcall(grid,screen,bytes,cols,rows,first,result.items[j].index-first+1)
        if not loaded or not data then
            result.items={}
            return result,loaded and err or 'png_decode'
        end
        for k=i,j do
            local p=result.items[k]
            p.raw=data[p.index-first+1]
            if p.w*p.h>1 then pending[result]={bytes=bytes,cols=cols,rows=rows} end
        end
        i=j+1
    end
    return result
end

function page(screen,number,category,pack,query,stars,saved)
    local counts={}
    for _,id in ipairs(categories) do counts[id]=0 end
    local result={items={},page=1,pages=1,total=0,counts=counts,category=category or 'all',pack=pack}
    if counts[result.category]==nil then result.category='all' end
    result.query=(query or ''):lower()
    result.stars,result.saved=stars,saved
    if saved then
        if not stars then return result,'favorites_invalid' end
        local copies={}
        for _,p in ipairs(stars.list) do
            copies[#copies+1]={name=p.name,category=p.category,w=p.w,h=p.h,pack=p.pack,index=p.index,data=p.data}
        end
        collect(result,copies,number)
        local brush=reqscript('internal/anvilweave/ascii-v1/brush')
        for _,p in ipairs(result.items) do
            p.cells={}
            for i,v in ipairs(p.data) do p.cells[i]=brush.pixels(v) end
            p.raw=p.cells[1]
        end
        return result
    end
    if pack then return from_pack(screen,number,result) end
    return from_disk(screen,number,result)
end

function pick(screen,result,index)
    local item=result and result.items and result.items[index]
    if not item or not item.raw then return nil,item and item.error or 'read_failed' end
    if item.w*item.h>1 and not item.cells then
        local p=pending[result]
        if not p then return nil,'read_failed' end
        local ok,data,why=pcall(grid,screen,p.bytes,p.cols,p.rows,item.index,item.w*item.h,item.w)
        if not ok or not data then return nil,ok and why or 'png_decode' end
        item.cells=data
    end
    return item
end
