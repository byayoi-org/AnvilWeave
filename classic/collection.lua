--@ module=true
-- The eight library slots hold portable, data-only templates and independent
-- AW packs. They never derive file names from projects or install a pack.
local json=require('json')
local root='internal/anvilweave/ascii-v1/'
local geometry=reqscript(root..'rebind')
local config='dfhack-config/'
local function paths(slot)
    if type(slot)~='number' or not math.tointeger(slot) or slot<1 or slot>8 then return end
    local n=('%02d'):format(slot)
    return config..'aw-template-'..n..'.json',config..'aw_decor_'..n..'.zip','aw_decor_'..n
end
local function full(name) return dfhack.getDFPath()..'/'..name end
local exists=dfhack.filesystem.exists

function list()
    local slots={}
    for i=1,8 do
        local name,zip=paths(i)
        slots[i]={slot=i,template=exists(full(name)),zip=exists(full(zip))}
    end
    return slots
end

local limit=8*1024*1024
-- Includes the 4,096-stamp sheet, manifest and generated 288px cover.
-- Keep this separate from the 8 MiB file/portable-template limit.
local max_zip=3*1024*1024
local function read(path)
    if not exists(path) then return nil,'missing' end
    local f=io.open(path,'rb')
    if not f then return nil,'read_failed' end
    local bytes=f:read(limit+1)
    f:close()
    if bytes and #bytes>limit then return nil,'read_failed' end
    return bytes or ''
end


-- Each scheduled task owns a coroutine. Direct users of the original API
-- have no scheduling state and never yield. Never leave a handle open over
-- a yield, and never pause once the final file verification has started.
local running=setmetatable({},{__mode='k'})
local function context()
    return running[coroutine.running()]
end
local function checkpoint(phase,index,total)
    local ctx=context()
    if not ctx or ctx.final then return end
    local job=ctx.job
    if phase then
        job.phase,job.index,job.total=phase,index or 0,total or 0
    end
    -- Even if the timer advances only once per frame, split long byte
    -- loops and still let a directory with mostly empty slots finish soon.
    ctx.work=ctx.work+(phase and 1 or 8)
    local dt=ctx.clock and ctx.clock()-ctx.start
    if dt and (dt<0 or dt>=ctx.ms) or ctx.work>=ctx.limit then coroutine.yield() end
end
local function callback()
    return context() and checkpoint or nil
end
local function milliseconds() return 1000*os.clock() end

-- Remember only the snapshots needed by a writer. A full history contains
-- at most 99 files of 3 MiB each. Readers never retain this collection.
local function observe(ctx,path,raw)
    local prev=ctx.observed[path]
    if prev~=nil and prev~=(raw or false) then ctx.stale=true end
    ctx.observed[path]=raw or false
end
local function publishing()
    local ctx=context()
    if ctx and ctx.observed then return ctx end
end
local function read_installed(media,origin,leaf)
    local cap=leaf=='aw-ascii.txt' and reqscript(root..'manifest').ward_bytes
        or leaf=='info.txt' and 65536 or leaf=='tiles.png' and 2097152 or 1048576
    return media.read_file(origin,leaf,cap,'invalid_history')
end

local function commit_ready()
    local ctx=publishing()
    if not ctx then return true end
    local job=ctx.job
    job.phase,job.index,job.total='commit',0,0
    -- Last cancellation point. Check exact bytes, not coarse file times.
    coroutine.yield()
    ctx.final=true
    if ctx.stale then return false end
    for path,previous in pairs(ctx.observed) do
        local raw,err=read(path)
        if err and err~='missing' or (raw or false)~=previous
            or exists(path..'.awtmp') or exists(path..'.awbak') then return false end
    end
    if ctx.pack then
        local inventory=reqscript(root..'catalog').scan()
        if not inventory then return false end
        local row=inventory.index[ctx.pack]
        if not ctx.origin then
            if row or exists(full('mods/'..ctx.pack)) then return false end
        else
            if not row or row.error or row.source~='mods' or row.origin~=ctx.origin
               or row.dir~=ctx.pack then return false end
            local media=reqscript('internal/anvilweave/media-files')
            for leaf,previous in pairs(ctx.media) do
                if read_installed(media,ctx.origin,leaf)~=previous then return false end
            end
        end
    end
    return true
end

-- Never truncate an existing file. The previous slot is retired only after
-- a verified replacement, and an interrupted transaction blocks reuse.
local function install(name,bytes,overwrite,recognized)
    if not commit_ready() then return nil,'stale_update' end
    local path=full(name)
    local old,why=read(path)
    if old then
        if not overwrite then return nil,'exists' end
        if not recognized(old) then return nil,'foreign_file' end
    elseif why~='missing' then return nil,why end
    local tmp,bak=path..'.awtmp',path..'.awbak'
    if exists(tmp) or exists(bak) then return nil,'overwrite_failed' end
    local f=io.open(tmp,'wb')
    if not f then return nil,'write_failed' end
    local wrote=f:write(bytes)
    if not f:close() or not wrote or read(tmp)~=bytes then
        os.remove(tmp)
        return nil,'write_failed'
    end
    local check,err=read(path)
    if check~=old or (not old and err~='missing') then
        os.remove(tmp)
        return nil,'changed'
    end
    if old and not os.rename(path,bak) then os.remove(tmp);return nil,'overwrite_failed' end
    if not os.rename(tmp,path) then
        if old and not exists(path) then os.rename(bak,path) end
        os.remove(tmp)
        return nil,'overwrite_failed'
    end
    if old and read(bak)==old then os.remove(bak) end
    return name
end

-- Generated stamps go to a new shelf entry. The caller cannot supply a
-- path, silently replace the artist's input, or label a partial sheet.
local grid_suffix={['1x1']=true,['2x2']=true,['3x3']=true,['4x4']=true,['8x6']=true}
function save_brush(bytes,suffix)
    if not grid_suffix[suffix] then return nil,'invalid_png' end
    local w,h=reqscript(root..'workshop').image_size(bytes)
    if w~=tonumber(suffix:sub(1,1))*8 or h~=tonumber(suffix:sub(3))*12 then
        return nil,'invalid_png'
    end
    local dir=config..'aw-brushes'
    if not exists(full(dir)) then
        local fs=dfhack.filesystem
        -- Older hosts expose only mkdir_recursive. Limit even that call
        -- to a single new child under an existing configuration folder.
        local mkdir=fs.mkdir or (exists(full('dfhack-config')) and fs.mkdir_recursive)
        local ok=mkdir and pcall(mkdir,full(dir))
        if not ok or not exists(full(dir)) then return nil,'write_failed' end
    end
    for i=1,99 do
        local name=dir..('/aw_tile_%02d_%s.png'):format(i,suffix)
        local path=full(name)
        if not exists(path) and not exists(path..'.awtmp') and not exists(path..'.awbak') then
            return install(name,bytes,false)
        end
    end
    return nil,'share_full'
end

-- A storey may be set back from the lower storey. Both browsers and the
-- game address tiles relative to the first nonempty column and row.
local function contour(lines)
    local x,y,right,bottom=129,129,0,0
    for i,line in ipairs(lines) do
        local j=line:find('[^.]')
        if j then
            x,y=math.min(x,j),math.min(y,i)
            right,bottom=math.max(right,#line:gsub('%.+$','')),i
        end
    end
    local out={}
    for i=y,bottom do out[#out+1]=lines[i]:sub(x,right) end
    return out
end

local function make_template(doc)
    local rooms,refs={},{}
    local function room(id)
        if refs[id] then return refs[id] end
        local i,j=id:match('^(%d+):(%d+)$')
        local b=doc.layout.buildings[i+1]
        local r={use=b.uses and b.uses[j+1] or 'Unknown',rows=contour(b.levels[j+1]),
            style='\0',tiles={}}
        rooms[#rooms+1]=r
        refs[id]=r
        return r
    end
    for _,p in ipairs(doc.zones) do room(p[1]).style=p[2] end
    for _,p in ipairs(doc.tiles) do
        local id,at=p[1]:match('^(%d+:%d+):(.+)$')
        local unit=room(id)
        unit.tiles[#unit.tiles+1]={at,p[2]}
    end
    if #rooms==0 then return nil,'empty_template' end
    -- DFHack JSON encodes empty integer lists as [] and explicit null
    -- using the provided sentinel. A paint-only room must keep style:null.
    return json.encode({format='aw-fort-template-1',rooms=rooms},{pretty=false,null='\0'})
end

local function fields(t,allowed)
    assert(type(t)=='table')
    for k in pairs(t) do assert(allowed[k]) end
end
local function array(t,min,max)
    assert(type(t)=='table' and #t>=min and #t<=max)
    local n=0
    for i in pairs(t) do
        assert(type(i)=='number' and math.tointeger(i) and i>=1 and i<=#t)
        n=n+1
    end
    assert(n==#t)
    return n
end

local function parse(raw)
    -- No valid string in this ASCII-only data format contains brackets.
    -- Bound nesting before decoding JSON from the player's template folder.
    local depth=0
    for c in raw:gmatch('[%[%]{}]') do
        depth=depth+((c=='[' or c=='{') and 1 or -1)
        assert(depth>=0 and depth<=5)
    end
    assert(depth==0)
    local doc=json.decode(raw)
    fields(doc,{format=true,rooms=true})
    assert(doc.format=='aw-fort-template-1')
    array(doc.rooms,1,2048)
    local exact,styles={},{}
    local cells,tiles=0,0
    for _,r in ipairs(doc.rooms) do
        fields(r,{use=true,rows=true,style=true,tiles=true})
        local n=array(r.tiles,0,4096)
        tiles=tiles+n
        assert(tiles<=4096 and (r.style~=nil or n>0))
        cells=cells+array(r.rows,3,128)*#r.rows[1]
        assert(cells<=262144 and geometry.contour_valid(r.rows,r.use,r.style))
        local signature,seen={r.style or ''},{}
        for _,p in ipairs(r.tiles) do
            array(p,2,2)
            local key,art=p[1],p[2]
            assert(type(art)=='string' and #art==512 and not art:find('[^A-Za-z0-9+/]'))
            assert(type(key)=='string' and #key<=13 and not seen[key])
            seen[key]=true
            local x,y,face=key:match('^(%d+)x(%d+):(%a+)$')
            assert(x and #x<=3 and #y<=3 and tostring(tonumber(x))==x and tostring(tonumber(y))==y)
            x,y=tonumber(x),tonumber(y)
            local c=r.rows[y+1]:byte(x+1)
            assert((c==35 or c==111) and (face=='roof' or face==(c==35 and 'wall' or 'floor')))
            signature[#signature+1]=key..'='..art
        end
        table.sort(signature)
        r.signature=table.concat(signature,'|')
        local key=r.use..':'..table.concat(r.rows,'/')
        if exact[key]==nil then exact[key]=r
        elseif exact[key] and exact[key].signature~=r.signature then exact[key]=false end
        if r.use~='Unknown' and r.style then
            if styles[r.use]==nil then styles[r.use]=r.style
            elseif styles[r.use]~=r.style then styles[r.use]=false end
        end
    end
    return {exact=exact,styles=styles}
end
local function template(raw)
    local ok,parsed=pcall(parse,raw)
    if ok then return parsed end
end

function save(doc,slot,overwrite)
    local name=paths(slot)
    if not name then return nil,'invalid_slot' end
    local clean,why=geometry.validated_project(doc,callback())
    if not clean then return nil,why end
    local raw,reason=make_template(clean)
    if not raw then return nil,reason end
    return install(name,raw,overwrite==true,template)
end

function remove(slot)
    local name=paths(slot)
    if not name then return nil,'invalid_slot' end
    local path=full(name)
    local raw,why=read(path)
    if not raw then return nil,why end
    if not template(raw) then return nil,'foreign_file' end
    if read(path)~=raw then return nil,'changed' end
    if not os.remove(path) then return nil,'delete_failed' end
    return true
end

function apply(doc,slot,maxTiles)
    local capacity=(maxTiles==4096 or maxTiles==2048) and maxTiles or 512
    local name=paths(slot)
    if not name then return nil,'invalid_slot' end
    local raw,why=read(full(name))
    if not raw then return nil,why end
    local library=template(raw)
    if not library then return nil,'invalid_template' end
    local out,err,owns=geometry.validated_project(doc,callback())
    if not out then return nil,err end
    local edited={}
    for _,p in ipairs(out.zones) do edited[p[1]]=true end
    for _,p in ipairs(out.tiles) do edited[p[1]]=true end
    local stats={zones=0,tiles=0,skipped=0,ambiguous=0,unmatched=0}
    for i,b in ipairs(out.layout.buildings) do
        for j,lines in ipairs(b.levels) do
            local id=(i-1)..':'..(j-1)
            local use=b.uses and b.uses[j] or 'Unknown'
            local r=library.exact[use..':'..table.concat(contour(lines),'/')]
            local style
            if r==nil then style=library.styles[use]
            elseif r then style=r.style end
            if r==false or style==false then
                stats.ambiguous=stats.ambiguous+1
            elseif not r and not style then
                stats.unmatched=stats.unmatched+1
            else
                if style and not edited[id] then
                    out.zones[#out.zones+1]={id,style}
                    stats.zones=stats.zones+1
                end
                if r then
                    for _,pair in ipairs(r.tiles) do
                        local key=id..':'..pair[1]
                        local x,y,face=pair[1]:match('^(%d+)x(%d+):(%a+)$')
                        if edited[key] or not owns(id,tonumber(x),tonumber(y),face) then
                            stats.skipped=stats.skipped+1
                        elseif #out.tiles>=capacity then return nil,'too_many_tiles'
                        else
                            out.tiles[#out.tiles+1]={key,pair[2]}
                            stats.tiles=stats.tiles+1
                        end
                    end
                end
            end
        end
    end
    return out,nil,stats
end

-- ZIP32, stored entries, fixed date 1980-01-01. No shell command, script,
-- save, workshop metadata, or original artwork path goes into the archive.
local crc={}
for i=0,255 do
    local n=i
    for _=1,8 do n=(n>>1)~((n&1)==1 and 0xedb88320 or 0) end
    crc[i]=n
end
local function checksum(bytes)
    local ctx=#bytes>16384 and context()
    if ctx then
        -- Two exact large values, usually tiles.png and preview.png. Old
        -- versions often differ by only a handful of rules and metadata.
        if ctx.crc1==bytes then return ctx.sum1 end
        if ctx.crc2==bytes then return ctx.sum2 end
    end
    local c=0xffffffff
    for start=1,#bytes,16384 do
        checkpoint()
        for i=start,math.min(start+16383,#bytes) do c=(c>>8)~crc[(c~bytes:byte(i))&255] end
    end
    c=c~0xffffffff
    if ctx then
        ctx.crc2,ctx.sum2=ctx.crc1,ctx.sum1
        ctx.crc1,ctx.sum1=bytes,c
    end
    return c
end
local function zip_files(entries)
    local files,listing={},{}
    local offset=0
    for _,entry in ipairs(entries) do
        local path,data=entry[1],entry[2]
        local shared=string.pack('<I2I2I2I2I2I4I4I4I2I2',20,0,0,0,33,
            checksum(data),#data,#data,#path,0)
        files[#files+1]='PK\3\4'..shared..path..data
        listing[#listing+1]='PK\1\2'..string.pack('<I2',20)..shared
            ..string.pack('<I2I2I2I4I4',0,0,0,0,offset)..path
        offset=offset+#files[#files]
    end
    local directory=table.concat(listing)
    return table.concat(files)..directory..'PK\5\6'..string.pack('<I2I2I2I2I4I4I2',0,0,#entries,#entries,#directory,offset,0)
end
local function archive(id,manifest,png)
    return zip_files{{id..'/aw-ascii.txt',manifest},{id..'/tiles.png',png}}
end
local function title(id) return 'format = 10\nid = '..id..'\nname = Fortress Studio '..id:sub(-2)..'\n' end

-- Only replace our own two-entry, byte-for-byte recognized archives.
-- An unrelated file with the same basename must never be overwritten.
local function ours(bytes,id)
    local function entry(offset,name)
        if bytes:sub(offset,offset+3)~='PK\3\4' or #bytes<offset+29 then return end
        local size=string.unpack('<I4',bytes,offset+18)
        if size>limit then return end
        local start=offset+30+#id+1+#name
        return bytes:sub(start,start+size-1),start+size
    end
    local text,next_pos=entry(1,'aw-ascii.txt')
    if not text or text:sub(1,#title(id))~=title(id) then return false end
    local png=entry(next_pos,'tiles.png')
    return png and png:sub(1,8)=='\137PNG\r\n\26\n' and archive(id,text,png)==bytes
end

function export(doc,slot,overwrite)
    local _,zip,id=paths(slot)
    if not zip then return nil,'invalid_slot' end
    local clean,why=geometry.validated_project(doc,callback())
    if not clean then return nil,why end
    for _,b in ipairs(clean.layout.buildings) do if not b.pins then return nil,'missing_pin' end end
    local text,png=reqscript(root..'brush').compile(clean)
    if not text then return nil,png end
    text=text:gsub('^format = 10\nid = aw_studio\nname = Fortress Studio\n',title(id),1)
    local format=reqscript(root..'manifest')
    if #text>format.ward_bytes then return nil,'rule_limit' end
    local spec=format.parse(text,id,callback())
    if not spec or spec.id~=id or not format.check_image(spec,png) then return nil,'invalid_project' end
    return install(zip,archive(id,text,png),overwrite==true,function(old)return ours(old,id) end)
end

-- A contact sheet of the decorations only. Don't reproduce the survey,
-- the editor palette, hidden layers or file metadata in this image.
local function swatches(doc)
    local brush=reqscript(root..'brush')
    local atlas=reqscript(root..'brush-atlas').sheets
    local stamps,seen={},{}
    for _,p in ipairs(doc.tiles) do
        if not seen[p[2]] then
            seen[p[2]]=true
            stamps[#stamps+1]=brush.pixels(p[2])
        end
    end
    local used={}
    for _,p in ipairs(doc.zones) do used[p[2]]=true end
    for _,name in ipairs(brush.themes) do
        if used[name] then
            local sheet,colors,rows=atlas[name],{},{}
            for i,c in ipairs(sheet.colors) do colors[('%x'):format(i-1)]=string.pack('>I4',c) end
            for row in sheet.pixels:gmatch('%x+') do rows[#rows+1]=row end
            for _,id in ipairs{10,32} do -- horizontal wall, floor
                local strip={}
                for y=1,12 do
                    local x=(id%16)*8
                    strip[y]=rows[(id//16)*12+y]:sub(x+1,x+8):gsub('%x',colors)
                end
                stamps[#stamps+1]=table.concat(strip)
            end
        end
    end
    -- The uncompressed 2x contact sheet plus a full template can exceed
    -- 8 MiB. Use native pixels once the old swatch count is exceeded.
    local zoom=#stamps<=128 and 4 or #stamps<=2056 and 2 or 1
    local maxRows=2048//(12*zoom)
    local columns=math.min(#stamps,math.max(12,(#stamps+maxRows-1)//maxRows))
    local rows,empty={},string.rep('\0',384)
    for start=1,#stamps,columns do
        for y=0,11 do
            local line={'\0'}
            for i=start,start+columns-1 do
                local art=stamps[i] or empty
                for x=1,32,4 do
                    local k=y*32+x
                    line[#line+1]=art:sub(k,k+3):rep(zoom)
                end
            end
            local expanded=table.concat(line)
            for _=1,zoom do rows[#rows+1]=expanded end
        end
    end
    return brush.png(rows,columns*8*zoom,callback())
end

local instructions=[[AnvilWeave Classic ASCII 0.43 · 装修模板 / Room decorations

1. 在游戏目录 dfhack-config 中找一个空的模板槽位（01 至 08）。
2. 只需复制 aw-template-01.json，将文件名中的 01 改成空槽编号。请保留已有文件。
3. 在要塞地图运行 aw-art edit zh，打开「模板与导出」，选对应槽位，点「套用模板」。
4. 核对预览，Ctrl-Z 撤销，Ctrl-S 保存。也可在离线制作器中套用 JSON。

预览图包含手绘图案和所用风格的墙面、地板样本。手绘已合并可见图层，按用途和房间轮廓匹配。
无需将此 ZIP 放入 mods。

1. Pick a free template slot (01 to 08) in the game's dfhack-config folder.
2. Copy only aw-template-01.json there. Replace 01 with the free slot number. Keep existing files.
3. Run aw-art edit en on the fortress map. Open Templates, select that slot and apply it.
4. Check the result. Ctrl-Z undoes the edit. Ctrl-S saves it. The offline maker also accepts this JSON.

The preview shows custom stamps and samples of each wall and floor style.
Paint combines visible layers and matches by room use and shape. Keep this ZIP outside mods.
]]

-- Share across installations without touching the eight local template slots.
function share(doc)
    local clean,why=geometry.validated_project(doc,callback())
    if not clean then return nil,why end
    local raw,reason=make_template(clean)
    if not raw then return nil,reason end
    if not template(raw) then return nil,'invalid_template' end
    for i=1,99 do
        local name=config..('aw-share-%02d.zip'):format(i)
        local path=full(name)
        if not exists(path) and not exists(path..'.awtmp') and not exists(path..'.awbak') then
            local bytes=zip_files{{'aw-template-01.json',raw},{'preview.png',swatches(clean)},
                                  {'README.txt',#clean.tiles>2048 and instructions:gsub('0%.43','0.53',1) or instructions}}
            return install(name,bytes,false)
        end
    end
    return nil,'share_full'
end

-- Data-only Workshop drafts. Preview the same in-memory files used by
-- export. Never write a staging mod to mods/, subscribe or upload anything.
local function draft_info(id,name,version,number,file_id,text,spec)
    -- The old requirement is part of the exact metadata signature of
    -- previous releases. Raise it only when an older reader cannot load this pack.
    local minimum=(spec.ward_tiles>2048 or #text>393216 or spec.rule_count>4608) and '0.53'
        or (#text>65536 or spec.rule_count>1024) and '0.52' or '0.40'
    local desc='Adaptive walls, floors and roofs. Custom finishes target the original fortress. Requires DFHack and AW Classic ASCII '..minimum..'+ (AnvilWeave). Enable in aw-art.'
    return table.concat({
        '[ID:'..id..']','[NUMERIC_VERSION:'..number..']','[DISPLAYED_VERSION:'..version..']',
        '[NAME:'..name..']','[DESCRIPTION:'..desc..']','[STEAM_TITLE:'..name..']',
        '[STEAM_DESCRIPTION:'..desc..']','[STEAM_TAG:dfhack]',file_id and '[STEAM_FILE_ID:'..file_id..']\n' or ''
    },'\n')
end

-- A small showroom with joined walls, finished samples and a fixed floor
-- plan. Never draw the actual survey or any hidden layers onto the cover.
local function cover(doc,brush,options)
    if options==nil then options={} end
    if type(options)~='table' then return nil,'invalid_cover' end
    local zoom=options.zoom==nil and 1 or options.zoom
    local stamp,frame=options.stamp,options.frame
    local theme=options.theme
    if theme==nil then theme=doc.zones[1] and doc.zones[1][2] or 'vault' end
    local sheet=reqscript(root..'brush-atlas').sheets[theme]
    if not sheet or type(zoom)~='number' or zoom%1~=0 or zoom<1 or zoom>6
       or stamp~=nil and (type(stamp)~='string' or #stamp~=384)
       or options.center~=nil and type(options.center)~='boolean'
       or frame~=nil and type(frame)~='boolean' then return nil,'invalid_cover' end
    local palette,lines,cache={},{},{}
    for i,col in ipairs(sheet.colors) do palette[('%x'):format(i-1)]=string.pack('>I4',col) end
    for row in sheet.pixels:gmatch('%x+') do lines[#lines+1]=row end
    local function tile(id)
        if not cache[id] then
            local pixels={}
            for y=1,12 do
                local offset=id%16*8
                pixels[y]=lines[(id//16)*12+y]:sub(offset+1,offset+8):gsub('%x',palette)
            end
            cache[id]=table.concat(pixels)
        end
        return cache[id]
    end
    local samples,seen={},{}
    if stamp then samples[1]=stamp end
    for _,pair in ipairs(doc.tiles) do
        if stamp then break end
        if not seen[pair[2]] then
            seen[pair[2]]=true
            samples[#samples+1]=brush.pixels(pair[2])
            if #samples==60 then break end
        end
    end
    local rows={}
    for j=0,7 do
        local strip={}
        for i=0,11 do
            local edge=frame~=false and (i==0 or i==11 or j==0 or j==7)
            local rim=j==0 and (i==0 and 6 or i==11 and 12 or 10)
                or j==7 and (i==0 and 3 or i==11 and 9 or 10) or 5
            local background=tile(edge and rim or 32)
            for y=1,12 do
                local pixels={}
                for x=1,8 do
                    local off=((y-1)*8+x-1)*4+1
                    local r,g,b,a=background:byte(off,off+3)
                    if not edge and #samples>0 then
                        local u=(i*8+x-1-(frame==false and 0 or 8))//zoom
                        local v=(j*12+y-1-(frame==false and 0 or 12))//zoom
                        local cols=((frame==false and 12 or 10)+zoom-1)//zoom
                        local art=samples[((v//12)*cols+u//8)%#samples+1]
                        if options.center then
                            u=(i*8+x-1-48)//zoom+4
                            v=(j*12+y-1-48)//zoom+6
                            art=u>=0 and u<8 and v>=0 and v<12 and samples[1]
                        end
                        if art then
                            local at=(v%12*8+u%8)*4+1
                            local R,G,B,A=art:byte(at,at+3)
                            r=(r*(255-A)+R*A+127)//255
                            g=(g*(255-A)+G*A+127)//255
                            b=(b*(255-A)+B*A+127)//255
                            a=255
                        end
                    end
                    pixels[x]=string.char(r,g,b,a)
                end
                strip[y]=(strip[y] or '')..table.concat(pixels)
            end
        end
        for _,row in ipairs(strip) do rows[#rows+1]=row end
    end
    return table.concat(rows)
end

-- Raw 96 x 96 RGBA, small enough for a cached in-game preview. The ZIP
-- uses these same pixels, each enlarged to a 3 x 3 nearest-neighbour block.
function cover_preview(doc,opts)
    if opts~=nil and type(opts)~='table' then return nil,'invalid_cover' end
    local clean,why=geometry.validated_project(doc,callback())
    if not clean then return nil,why end
    if opts==nil then opts={} end
    return cover(clean,reqscript(root..'brush'),opts.cover)
end

local function enlarged(raw,brush)
    local rows={}
    for offset=1,#raw,384 do
        local line='\0'..raw:sub(offset,offset+383):gsub('....','%0%0%0')
        for i=1,3 do rows[#rows+1]=line end
    end
    return brush.png(rows,288,callback())
end

local function safe_id(id)
    return type(id)=='string' and #id<=48 and id:match('^[a-z][a-z0-9_%-]*$')
        and id~='con' and id~='prn' and id~='aux' and id~='nul' and not id:match('^com%d$')
        and not id:match('^lpt%d$') and id~='aw_studio' and id~='anvilweave'
end

local function output(id,i) return config..('aw-pack-%s-%02d.zip'):format(id,i) end

-- Only our four stored entries, in their original order. No path from
-- the file is ever opened. Re-encoding also verifies every CRC, offset,
-- directory entry and the exact end of file.
local function recognize(id,bytes,filename)
    if not bytes or #bytes>max_zip then return end
    local entries,pos={},1
    for i,leaf in ipairs{'aw-ascii.txt','tiles.png','info.txt','preview.png'} do
        local name=id..'/'..leaf
        local start=pos+30+#name
        if start>#bytes or bytes:sub(pos,pos+3)~='PK\3\4'
            or bytes:sub(pos+30,start-1)~=name then return end
        local size=string.unpack('<I4',bytes,pos+18)
        if size<1 or start+size>#bytes then return end
        entries[i]={name,bytes:sub(start,start+size-1)}
        pos=start+size
    end
    if zip_files(entries)~=bytes then return end
    local text,png,info,preview=entries[1][2],entries[2][2],entries[3][2],entries[4][2]
    local format=reqscript(root..'manifest')
    checkpoint()
    local spec=format.parse(text,nil,callback())
    if not spec or spec.id~=id or spec.format~=10 or spec.image~='tiles.png'
        or not format.check_image(spec,png) then return end
    local prefix='format = 10\nid = '..id..'\nname = '..spec.name..'\nversion = '..spec.version..'\ntile = 8x12\n'
    if text:sub(1,#prefix)~=prefix or not text:sub(#prefix+1):match('^keep%[') then return end
    local workshop=reqscript(root..'workshop')
    if not workshop.image_size(png,callback(),true) then return end
    local r=workshop.inspect_bytes(spec,info,preview,callback())
    if not r.ready or r.width~=288 or r.height~=288
        or info~=draft_info(id,spec.name,spec.version,r.numeric,r.file_id,text,spec) then return end
    return {id=id,title=spec.name,version=spec.version,numeric=r.numeric,filename=filename,
        file_id=r.file_id},entries,spec
end

-- Components in old manifests can be longer than an accurately
-- representable number. Compare and increment their decimal strings.
local function newer(a,b)
    local next_b=b:gmatch('%d+')
    for part in a:gmatch('%d+') do
        local other=next_b()
        if #part~=#other then return #part>#other end
        if part~=other then return part>other end
    end
    return false
end
local function increment(s)
    local i=#s
    while i>0 and s:byte(i)==57 do i=i-1 end
    local start=i==0 and '1' or s:sub(1,i-1)..string.char(s:byte(i)+1)
    return start..('0'):rep(#s-i)
end

local function versions(id)
    if not safe_id(id) then return nil,'invalid_id' end
    local writer=publishing()
    local rows,latest,source={}
    for i=1,99 do
        checkpoint('history',i,99)
        local filename=output(id,i)
        local path=full(filename)
        if exists(path..'.awtmp') or exists(path..'.awbak') then return nil,'invalid_history' end
        local bytes,why=read(path)
        if writer then observe(writer,path,bytes) end
        if bytes then
            local row=recognize(id,bytes,filename)
            if not row then return nil,'invalid_history' end
            rows[#rows+1]=row
            if not latest or row.numeric>latest.numeric then latest,source=row,bytes end
        elseif why~='missing' then return nil,'invalid_history' end
    end
    table.sort(rows,function(a,b)
        if a.numeric~=b.numeric then return a.numeric>b.numeric end
        return a.filename<b.filename
    end)
    for i=2,#rows do
        local a,b=rows[i-1],rows[i]
        if a.numeric==b.numeric then
            if read(full(a.filename))~=read(full(b.filename)) then return nil,'history_conflict' end
        elseif not newer(a.version,b.version) or b.file_id and a.file_id~=b.file_id then
            return nil,'history_conflict'
        end
    end
    checkpoint('verify')
    return rows,nil,source
end

function history(id)
    local ok,rows,issue=pcall(versions,id)
    if not ok then return nil,'invalid_history' end
    return rows,issue
end

-- A subscription or a same-named folder is never evidence of ownership.
-- Carry the optional ID only from an explicit local mods/<id> installation
-- whose manifest and both images match a checked studio ZIP exactly.
local function installed(id,inventory,rows)
    local writer=publishing()
    if writer then writer.pack=id end
    local row=inventory.index[id]
    if not row then
        if exists(full('mods/'..id)) then return nil,'duplicate_id' end
        if rows[1].file_id then return nil,'stale_update' end
        return {}
    end
    if row.error or row.dir~=id or row.source~='mods' then return nil,'duplicate_id' end
    local workshop=reqscript(root..'workshop')
    local r=workshop.inspect(row.origin,row.spec,row.dir,callback())
    if not r.ready then return nil,'duplicate_id' end
    if rows[1].file_id and rows[1].file_id~=r.file_id then return nil,'stale_update' end
    for _,old in ipairs(rows) do
        if old.numeric==r.numeric and old.version==row.spec.version then
            local _,entries,spec=recognize(id,read(full(old.filename)),old.filename)
            if not entries then return nil,'stale_update' end
            local media=reqscript('internal/anvilweave/media-files')
            if writer then writer.origin,writer.media=row.origin,{} end
            for i,leaf in ipairs{'aw-ascii.txt','tiles.png','info.txt','preview.png'} do
                local raw=read_installed(media,row.origin,leaf)
                if writer then writer.media[leaf]=raw end
                if i==3 and raw then
                    raw=raw:gsub('^\239\187\191',''):gsub('\r\n','\n')
                    if r.file_id then raw=raw:gsub('%[STEAM_FILE_ID:%d+%]\n?','') end
                    if raw~=draft_info(id,old.title,old.version,old.numeric,nil,entries[1][2],spec) then return nil,'duplicate_id' end
                elseif raw~=entries[i][2] then return nil,'duplicate_id' end
            end
            return {filename=old.filename,file_id=r.file_id}
        end
    end
    return nil,'duplicate_id'
end

-- Keep the selection in memory, not in saved projects. Re-read the archive
-- and installed source at export, even if preflight previously succeeded.
local selections=setmetatable({},{__mode='k'})
local function propose(id,kind)
    local rows,why,bytes=versions(id)
    if not rows then return nil,why end
    local base=rows[1]
    if not base then return nil,'no_history' end
    local at=({patch=3,minor=2,major=1})[kind or 'patch']
    if not at then return nil,'invalid_version' end
    local parts={base.version:match('^(%d+)%.(%d+)%.(%d+)$')}
    parts[at]=increment(parts[at])
    for i=at+1,3 do parts[i]='0' end
    local version=table.concat(parts,'.')
    if #version>48 or base.numeric>=2147483647 then return nil,'version_limit' end
    local inventory=reqscript(root..'catalog').scan()
    if not inventory then return nil,'inventory_unavailable' end
    local origin,err=installed(id,inventory,rows)
    if not origin then return nil,err end
    base.file_id=origin.file_id
    selections[base]={bytes=bytes,file_id=origin.file_id,installed=origin.filename}
    return {id=id,title=base.title,version=version,numeric=tostring(base.numeric+1),managed=true,update=base}
end

function upgrade(id,kind)
    local ok,meta,issue=pcall(propose,id,kind)
    if not ok then return nil,'inventory_unavailable' end
    return meta,issue
end

local function verify_update(id,opts,inventory,version,number)
    local rows,err,bytes=versions(id)
    if not rows then return nil,err end
    local latest=rows[1]
    if not opts.update then
        if latest then return nil,'update_required' end
        if inventory.index[id] or exists(full('mods/'..id)) then return nil,'duplicate_id' end
        return {}
    end
    local expected=selections[opts.update]
    if not expected or not latest or expected.bytes~=bytes or opts.update.filename~=latest.filename
        or opts.update.version~=latest.version or opts.update.numeric~=latest.numeric
        or opts.update.id~=id or opts.update.file_id~=expected.file_id then return nil,'stale_update' end
    if number<=latest.numeric or not newer(version,latest.version) then return nil,'version_not_newer' end
    local origin,why=installed(id,inventory,rows)
    if not origin then return nil,why end
    if origin.file_id~=expected.file_id or origin.filename~=expected.installed then return nil,'stale_update' end
    return origin
end

local function draft(doc,opts)
    local r={ready=false,rules=0,tiles=0,zones=0,bytes=0}
    local function reject(issue,detail)
        r.issue,r.detail=issue,detail
        return r
    end
    if opts==nil then opts={} end
    if type(opts)~='table' then return reject('invalid_project') end
    local id=opts.id==nil and 'my_decor' or opts.id
    local name=opts.title==nil and 'My Decor' or opts.title
    local version=opts.version==nil and '1.0.0' or opts.version
    local number=opts.numeric==nil and 1 or opts.numeric
    if not safe_id(id) then return reject('invalid_id') end
    if type(name)~='string' or #name>256 or not utf8.len(name) or utf8.len(name)>64
        or name:find('[%c%[%]]') or name:find('\237[\160-\191]') or not name:find('%S')
        or name:find('^ ') or name:find(' $') then return reject('invalid_name') end
    for _,cp in utf8.codes(name) do
        if cp>=127 and cp<=160 or cp==0x3000 or cp>=0x2000 and cp<=0x200f or cp>=0x2028 and cp<=0x202e
            or cp>=0x2060 and cp<=0x206f or cp==0xfeff then return reject('invalid_name') end
    end
    if type(version)~='string' or #version>48 or not version:match('^%d+%.%d+%.%d+$') then
        return reject('invalid_version')
    end
    if type(number)=='string' and #number<=10 and number:match('^%d+$') then number=tonumber(number) end
    if type(number)~='number' or not math.tointeger(number) or number<1 or number>2147483647 then
        return reject('invalid_numeric_version')
    end
    number=math.tointeger(number)
    r.id,r.title,r.version,r.numeric=id,name,version,number
    checkpoint('check')
    local clean,why=geometry.validated_project(doc,callback())
    if not clean then return reject(why) end
    r.tiles,r.zones=#clean.tiles,#clean.zones
    if r.tiles+r.zones==0 then return reject('empty_template') end
    for _,b in ipairs(clean.layout.buildings) do if not b.pins then return reject('missing_pin') end end
    local brush=reqscript(root..'brush')
    checkpoint()
    local text,png=brush.compile(clean,callback())
    if not text then return reject(png) end
    local catalog=reqscript(root..'catalog')
    -- Exercise the live compiler as well as the manifest and PNG checks.
    checkpoint()
    local live,problem=catalog.studio_row(text,png,callback())
    if not live then return reject(problem or 'invalid_project') end
    local header='format = 10\nid = aw_studio\nname = Fortress Studio\n'
    if text:sub(1,#header)~=header then return reject('invalid_project') end
    text='format = 10\nid = '..id..'\nname = '..name..'\nversion = '..version..'\n'..text:sub(#header+1)
    local format=reqscript(root..'manifest')
    if #text>format.ward_bytes then return reject('rule_limit') end
    checkpoint()
    local spec,reason,detail=format.parse(text,nil,callback())
    if not spec then return reject(reason,detail) end
    if spec.id~=id or spec.name~=name or spec.version~=version or not format.check_image(spec,png) then
        return reject('invalid_project')
    end
    r.rules=spec.rule_count
    checkpoint()
    local ok,inventory=pcall(catalog.scan)
    if not ok or not inventory then return reject('inventory_unavailable') end
    local writer=publishing()
    if writer then writer.pack=id end
    if opts.managed or opts.update then
        local origin,err=verify_update(id,opts,inventory,version,number)
        if not origin then return reject(err) end
        r.file_id=origin.file_id
    elseif inventory.index[id] or exists(full('mods/'..id)) then return reject('duplicate_id') end
    for i=1,99 do
        local file=output(id,i)
        local path=full(file)
        if not exists(path) and not exists(path..'.awtmp') and not exists(path..'.awbak') then
            r.filename=file
            break
        end
    end
    if not r.filename then return reject('share_full') end
    local info=draft_info(id,name,version,number,r.file_id,text,spec)
    checkpoint('verify')
    local image,issue=cover(clean,brush,opts.cover)
    if not image then return reject(issue) end
    checkpoint()
    local preview=enlarged(image,brush)
    local result=reqscript(root..'workshop').inspect_bytes(spec,info,preview,callback())
    if not result.ready then return reject(result.issue,result.detail) end
    local bytes=zip_files{{id..'/aw-ascii.txt',text},{id..'/tiles.png',png},
        {id..'/info.txt',info},{id..'/preview.png',preview}}
    if #bytes>max_zip then return reject('rule_limit') end
    r.ready,r.bytes,r.width,r.height=true,#bytes,result.width,result.height
    return r,bytes
end

local function checked(doc,opts)
    local ok,r,bytes=pcall(draft,doc,opts)
    if not ok then return {ready=false,issue='invalid_project',rules=0,tiles=0,zones=0,bytes=0} end
    return r,bytes
end

function preflight(doc,opts)
    local report=checked(doc,opts)
    return report
end

function publish_zip(doc,opts)
    -- Never accept a report as authority: recheck the current project,
    -- catalog, metadata and available output names at the time of export.
    local r,bytes=checked(doc,opts)
    if not r.ready then return nil,r end
    local file,why=install(r.filename,bytes,false)
    if not file then r.ready,r.issue=false,why end
    return file,r
end

-- Version comparisons are short-lived editor selections. Keep the verified
-- bytes private so a stale UI row cannot silently write a different release.
local comparisons=setmetatable({},{__mode='k'})
local function guarded(code,fn,...)
    local ok,result,reason=pcall(fn,...)
    if not ok then return nil,code end
    return result,reason
end
local function release(rows,n)
    for _,row in ipairs(rows) do
        if row.numeric==n then return row end
    end
end
local function number(n)
    return math.type(n)=='integer' and n>=1 and n<=2147483647
end
local function label(id,from,to)
    return ('%s-%d-%d'):format(id,from,to)
end
local function delta_name(id,from,to)
    return 'aw-delta-'..label(id,from,to)..'.awdelta'
end
local function numbers(id,name)
    if type(name)~='string' or #name>96 then return end
    local a,b=name:match('%-(%d+)%-(%d+)%.awdelta$')
    a,b=tonumber(a),tonumber(b)
    if number(a) and number(b) and a<b and name==delta_name(id,a,b) then return a,b end
end
function delta_list(id)
    if not safe_id(id) then return nil,'invalid_id' end
    local ok,items=pcall(dfhack.filesystem.listdir_recursive,full('dfhack-config'),0,false)
    if not ok or type(items)~='table' then return nil,'read_failed' end
    if #items>4096 then return nil,'inventory_limit' end
    local list={}
    for n,entry in ipairs(items) do
        if n%64==0 then checkpoint() end
        if not entry.isdir and numbers(id,entry.path) then list[#list+1]=entry.path end
    end
    table.sort(list,function(a,b)
        local x,y=numbers(id,a)
        local u,v=numbers(id,b)
        return y>v or y==v and x>u
    end)
    return list
end

-- AWDP v1 contains fixed-order replacements, never filenames to extract.
-- Copy untouched spans directly from the old entry. A gap <= 8 bytes costs
-- no less than a new record, so coalesce it. Bound fragmentation and size.
local magic='AWDP\1'
local function changes(old,new)
    local edits={}
    local start,last
    local function flush()
        edits[#edits+1]=string.pack('<I4s4',start-1,new:sub(start,last))
        start=nil
    end
    if old~=new then
        for i=1,#new do
            if i%8192==0 then checkpoint() end
            if old:byte(i)~=new:byte(i) then
                if start and i-last>9 then flush() end
                if #edits>=4096 then
                    return string.pack('<I4I4I4s4',#new,1,0,new)
                end
                start,last=start or i,i
            end
        end
        if start then flush() end
    end
    return string.pack('<I4I4',#new,#edits)..table.concat(edits)
end
local function digest(bytes)
    if not context() then return reqscript('internal/anvilweave/sha256').digest(bytes) end
    return reqscript(root..'sha256').digest(bytes,checkpoint)
end
local function describe(id,a,b)
    if not number(a) or not number(b) or a>=b then return nil,'invalid_compare' end
    local rows,why=versions(id)
    if not rows then return nil,why end
    local from,to=release(rows,a),release(rows,b)
    if not from or not to then return nil,'invalid_compare' end
    local bytes0,bytes1=read(full(from.filename)),read(full(to.filename))
    local f,left=recognize(id,bytes0)
    local g,right=recognize(id,bytes1)
    if not f or not g or f.numeric~=a or g.numeric~=b or f.version~=from.version or g.version~=to.version then
        return nil,'stale_update'
    end
    checkpoint('compare')
    local chunks={magic,string.pack('<s1I4I4',id,a,b),digest(bytes0),digest(bytes1)}
    local report={from=from,to=to,files={},added=0,removed=0,modified=0,
        total=#bytes1,latest=rows[1].numeric==b,delta=delta_name(id,a,b)}
    for i,old in ipairs(left) do
        local x,y=old[2],right[i][2]
        local data=changes(x,y)
        chunks[#chunks+1]=data
        report.files[i]={name=old[1]:sub(#id+2),before=#x,after=#y,changed=x~=y,bytes=#data-8}
    end
    local rules={}
    for key,value in left[1][2]:gmatch('\n(keep%[[^%]\n]+%]) = ([^\n]+)') do rules[key]=value end
    for key,value in right[1][2]:gmatch('\n(keep%[[^%]\n]+%]) = ([^\n]+)') do
        if not rules[key] then report.added=report.added+1
        elseif rules[key]~=value then report.modified=report.modified+1 end
        rules[key]=nil
    end
    for _ in pairs(rules) do report.removed=report.removed+1 end
    local body=table.concat(chunks)
    local patch=body..string.pack('<I4',checksum(body))
    report.bytes=#patch
    comparisons[report]={id=id,a=a,b=b,old=bytes0,new=bytes1,patch=patch,
        file0=from.filename,file1=to.filename,head=rows[1].numeric,delta=report.delta}
    return report
end
function compare(id,from,to)
    return guarded('invalid_history',describe,id,from,to)
end

local function recheck(report)
    local c=comparisons[report]
    if not c or type(report.from)~='table' or type(report.to)~='table' or
        report.from.numeric~=c.a or report.to.numeric~=c.b or report.delta~=c.delta then
        return nil,'stale_update'
    end
    local rows,why=versions(c.id)
    if not rows then return nil,why end
    if not rows[1] or rows[1].numeric~=c.head or read(full(c.file0))~=c.old
        or read(full(c.file1))~=c.new then return nil,'stale_update' end
    return c
end
local function keep_copy(path,bytes)
    if read(full(path))==bytes then return path end
    return install(path,bytes,false)
end
local function make_delta(report)
    local c,why=recheck(report)
    if not c then return nil,why end
    return keep_copy(config..c.delta,c.patch)
end
function export_delta(report)
    return guarded('write_failed',make_delta,report)
end

local function free_pack(id,bytes)
    for i=1,99 do
        local file=output(id,i)
        local path=full(file)
        if not exists(path) and not exists(path..'.awtmp') and not exists(path..'.awbak') then
            return install(file,bytes,false)
        end
    end
    return nil,'share_full'
end

-- A rollback reissues the old artwork under a new version. Existing drafts,
-- installed mods and the active editable project are never written here.
local function restore(report)
    local c,why=recheck(report)
    if not c then return nil,why end
    if c.head~=c.b then return nil,'stale_update' end
    local opts,err=propose(c.id,'patch')
    if not opts then return nil,err end
    if selections[opts.update].bytes~=c.new then return nil,'stale_update' end
    local old,entries,spec=recognize(c.id,c.old)
    local manifest=entries[1][2]
    local before=manifest:match('^(.-\nversion = [%d%.]+\n)')
    if not before then return nil,'invalid_history' end
    entries[1][2]=before:gsub('\nversion = [%d%.]+\n','\nversion = '..opts.version..'\n')..manifest:sub(#before+1)
    if #entries[1][2]>reqscript(root..'manifest').ward_bytes then return nil,'rule_limit' end
    entries[3][2]=draft_info(c.id,old.title,opts.version,tonumber(opts.numeric),opts.update.file_id,entries[1][2],spec)
    local bytes=zip_files(entries)
    local recovered=recognize(c.id,bytes)
    if not recovered or recovered.version~=opts.version or recovered.numeric~=tonumber(opts.numeric) then
        return nil,'invalid_history'
    end
    if read(full(c.file0))~=c.old or read(full(c.file1))~=c.new then return nil,'stale_update' end
    return free_pack(c.id,bytes)
end
function rollback(report)
    return guarded('invalid_history',restore,report)
end

local function rebuild(id,filename)
    if not safe_id(id) then return nil,'invalid_id' end
    local a,b=numbers(id,filename)
    if not a then return nil,'invalid_delta' end
    local raw,problem=read(full(config..filename))
    local writer=publishing()
    if writer then observe(writer,full(config..filename),raw) end
    if not raw and problem=='missing' then return nil,'missing_delta' end
    if not raw or #raw<180 or #raw>max_zip+4096 or raw:sub(1,#magic)~=magic
        or checksum(raw:sub(1,-5))~=string.unpack('<I4',raw,-4) then return nil,'invalid_delta' end
    local pack,x,y,oldhash,newhash,pos=string.unpack('<s1I4I4c64c64',raw,#magic+1)
    if pack~=id or x~=a or y~=b then return nil,'invalid_delta' end
    local rows,why=versions(id)
    if not rows then return nil,why end
    local from,to=release(rows,a),release(rows,b)
    if not from then return nil,'delta_base' end
    local original=read(full(from.filename))
    if not original or digest(original)~=oldhash then return nil,'delta_base' end
    local base,entries=recognize(id,original)
    if not base or base.numeric~=a then return nil,'delta_base' end
    local total=0
    for _,entry in ipairs(entries) do
        local size,n
        size,n,pos=string.unpack('<I4I4',raw,pos)
        total=total+size
        if n>4096 or size==0 or total>max_zip then return nil,'invalid_delta' end
        local data,old,cursor={},entry[2],0
        for j=1,n do
            if j%128==0 then checkpoint() end
            local offset,len
            offset,len,pos=string.unpack('<I4I4',raw,pos)
            if len==0 or offset<cursor or offset+len>size or (offset>cursor and offset>#old)
                or pos+len>#raw-3 then return nil,'invalid_delta' end
            data[#data+1]=old:sub(cursor+1,offset)
            data[#data+1]=raw:sub(pos,pos+len-1)
            pos,cursor=pos+len,offset+len
        end
        if cursor<size then data[#data+1]=old:sub(cursor+1,size) end
        entry[2]=table.concat(data)
        if #entry[2]~=size then return nil,'invalid_delta' end
    end
    if pos~=#raw-3 then return nil,'invalid_delta' end
    local bytes=zip_files(entries)
    if digest(bytes)~=newhash then return nil,'invalid_delta' end
    local target=recognize(id,bytes)
    if not target or target.numeric~=b or not newer(target.version,base.version) then return nil,'invalid_delta' end
    if to then
        -- Local verification copy, separate from the editable history.
        if read(full(to.filename))~=bytes then return nil,'delta_conflict' end
        return keep_copy(config..'aw-rebuilt-'..label(id,a,b)..'.zip',bytes)
    end
    if rows[1].numeric~=a then return nil,'stale_update' end
    -- Never trust a Workshop association supplied by an imported patch.
    local inventory=reqscript(root..'catalog').scan()
    if not inventory then return nil,'inventory_unavailable' end
    local origin,err=installed(id,inventory,rows)
    if not origin then return nil,err end
    if target.file_id~=origin.file_id then return nil,'delta_conflict' end
    if read(full(from.filename))~=original then return nil,'stale_update' end
    return free_pack(id,bytes)
end
function apply_delta(id,filename)
    return guarded('invalid_delta',rebuild,id,filename)
end


-- A caller steps this once per rendered frame, including when the simulation
-- is paused. The budget is cooperative: disk operations, parsing and the final
-- stale-file check with atomic installation are indivisible.
local operations={
    history=history,compare=compare,upgrade=upgrade,preflight=preflight,
    publish_zip=publish_zip,delta_list=delta_list,export_delta=export_delta,
    apply_delta=apply_delta,rollback=rollback,
}
local writes={publish_zip=true,export_delta=true,apply_delta=true,rollback=true}
local pending=setmetatable({},{__mode='k'})
local Job={}
Job.__index=Job
local function finish(job,first,second)
    pending[job]=nil
    job.done,job.first,job.second=true,first,second
    return true,first,second
end
function Job:cancel()
    if self.done then return false end
    finish(self,nil,'cancelled')
    return true
end
function Job:step(ms)
    if self.done then return true,self.first,self.second end
    local ctx=pending[self]
    if not ctx then return finish(self,nil,'job_failed') end
    self.steps=self.steps+1
    ctx.work,ctx.ms=0,math.max(1,math.min(50,tonumber(ms) or 10))
    ctx.start=ctx.clock and ctx.clock()
    running[ctx.co]=ctx
    local ok,first,second=coroutine.resume(ctx.co)
    running[ctx.co]=nil
    if not ok then return finish(self,nil,'job_failed') end
    if coroutine.status(ctx.co)=='dead' then return finish(self,first,second) end
    return false
end
function begin_job(op,...)
    local fn=operations[op]
    if not fn then return nil,'invalid_operation' end
    local args=table.pack(...)
    local job=setmetatable({phase='check',index=0,total=0,steps=0},Job)
    local clock=dfhack.getTickCount or (os and os.clock and milliseconds)
    local ctx={job=job,clock=clock,limit=clock and 128 or 4}
    if writes[op] then ctx.observed={} end
    ctx.co=coroutine.create(function()
        coroutine.yield()
        return fn(table.unpack(args,1,args.n))
    end)
    pending[job]=ctx
    return job
end
