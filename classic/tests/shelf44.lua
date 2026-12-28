-- Offline. Exercise the real catalog, manifest and geometry checks with
-- synthetic mount points, unchanged content and a deterministic grid decoder.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local base='Q:/fixture'
local loose,installed,workshop=base..'/mods',base..'/data/installed_mods','../../workshop/content/975370'
local brushes=base..'/dfhack-config/aw-brushes'
local folders,contents,brushesFound,localReads={},{},{},0
local sample=workshop..'/4900000044'
local workshopInfo='[ID:art]\n[NUMERIC_VERSION:4]\n'
local mounts={{id='art',path=sample..'/.'},{id='other',path=installed..'/other (1)/.'}}
local function png(w,h)return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',w,h)..string.rep('\0',9) end
local function add(path,id,rules,info)
    contents[path]={['info.txt']=info,['aw-ascii.txt']='format=10\nid='..id..'\ntile=8x12\n'..rules,
                    ['tiles.png']=png(128,96)}
    if path:sub(1,#loose)==loose then folders[#folders+1]={isdir=true,path=path:match('([^/]+)$')} end
end
add(sample,'art','wall=0\nfloor[repeat:2x2]=3\ntree=65,67@5\n',workshopInfo)
add(loose..'/handmade','loose','floor=0')
add(loose..'/art (4)','art','floor=0',workshopInfo)
add(installed..'/other (1)','other','water=1','[ID:other]\n[NUMERIC_VERSION:1]\n')
add(loose..'/bad','bad','image=../../x.png\nfloor=0')
local reads,decodes,screen=0,0,{}
local modules={['media-files']={},['hosts']={},['host-time']={tick=function()return 0 end},['host-items']={}}
local function modulesRead(origin,name,limit)
    local folder=origin:match('^@(.+)/aw%-ascii%.txt$')
    assert(contents[folder] and (name=='aw-ascii.txt' or name=='tiles.png' or name=='info.txt'))
    if name=='tiles.png' then reads=reads+1 end
    local d=contents[folder][name]
    if not d then return nil,'missing' end
    return d
end
modules['media-files'].read_file=modulesRead
local fs={}
function fs.exists(path) assert(path==brushes);return true end
function fs.listdir_recursive(path,depth,prefix)
    assert(depth==0 and not prefix)
    if path==loose then return folders end
    assert(path==brushes)
    return brushesFound
end
local api={}
function api.importStudioPNG(u,bytes) assert(screen==u);return ('X'):rep(384) end
function api.importStudioGrid(u,bytes,cols,rows,first,n,span)
    assert(screen==u and n>=1 and n<=64)
    decodes=decodes+1
    if bytes=='bad' then return nil,'invalid_png' end
    local out={}
    for i=0,n-1 do
        local at=first+(span and i%span+i//span*cols or i)
        assert(at<cols*rows)
        out[#out+1]=string.char(at%256):rep(384)
    end
    return table.concat(out)
end
local fromBrush={}
for _,name in ipairs{'manifest','patterns','mapping','markers','catalog','shelf'} do
    local env=setmetatable({df={tiletype_shape={FLOOR=0,[0]='FLOOR'}},dfhack={getDFPath=function()return base end,filesystem=fs},
        require=function(k)
            assert(k=='script-manager')
            return {get_mod_paths=function(s) assert(s=='.');return mounts end}
        end,
        io={open=function(path,mode)
            assert(mode=='rb')
            local b=fromBrush[path]
            if b then localReads=localReads+1
            else b=assert(contents[path:match('^(.+)/tiles%.png$')])['tiles.png'] end
            return {close=function()end,read=function(_,n)return b:sub(1,n)end,seek=function()return #b end}
        end},
        reqscript=function(k)
            if k=='anvilweave-ascii' then return api end
            return assert(modules[k:match('internal/anvilweave/(.*)')],k)
        end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    modules['ascii-v1/'..name]=env
end
local shelf=modules['ascii-v1/shelf']
local function brush(name,body)
    fromBrush[brushes..'/'..name]=body or 'local'
    brushesFound[#brushesFound+1]={path=name}
end
brush('floor_2x2.png');brush('墙砖.PNG');brush('plant-green.png');brush('花纹.png')
brush('ornament 2X3.png');brush('屋顶-4x1.PNG');brush('broken_0x8.png');brush('wrong_9x9.png')
brush('plain.png');brush('flower_3x2.png','bad');brush('../other.png')
local c=shelf.page(screen,1)
assert(c.counts.decor==2 and c.counts.plant==2)
assert(c.counts.all==10 and c.counts.floor==1 and c.counts.wall==2 and c.counts.large==4)
localReads=0
local large=shelf.page(screen,1,'large')
assert(large.total==4 and localReads==4)
assert(shelf.pick(screen,large,1).name=='floor_2x2.png')
local square=large.items[1]
assert(square.w==2 and square.h==2 and #square.cells==4 and square.cells[4]==string.char(3):rep(384))
assert(not shelf.pick(screen,large,2) and large.items[2].error=='invalid_png')
for _,v in ipairs(c.items) do
    if v.name=='broken_0x8.png' or v.name=='wrong_9x9.png' then assert(v.error=='grid_limit' and not v.raw) end
end
assert(shelf.page(screen,1,'wall').total==2)
assert(shelf.page(screen,1,'other').total==3)
local list=assert(shelf.packs())
assert(#list==3 and list[1].id=='art' and list[1].count==4 and list[1].source=='workshop')
assert(list[2].source=='installed' and list[3].source=='mods' and reads==0)
decodes=0
local stamps=assert(shelf.page(screen,1,'all','art'))
assert(stamps.source=='workshop' and stamps.total==4 and reads==1 and decodes==2)
assert(stamps.counts.wall==1 and stamps.counts.floor==1 and stamps.counts.plant==2 and stamps.counts.large==1)
assert(stamps.items[4].index==67)
assert(shelf.pick(screen,stamps,3).raw==string.char(65):rep(384))
local tile=shelf.pick(screen,stamps,2)
assert(tile.index==3 and tile.w==2 and tile.h==2 and reads==1 and decodes==3)
for i,n in ipairs{3,4,19,20} do assert(tile.cells[i]==string.char(n):rep(384)) end
assert(shelf.page(screen,1,'decor','art').total==0 and reads==1)
assert(shelf.page(screen,1,'floor','art').items[1].index==3)
local _,err=shelf.page(screen,1,'all','../../outside')
assert(err=='pack_missing')
contents[sample]['tiles.png']='broken'
_,err=shelf.page(screen,1,'all','art')
assert(err=='pack_missing')
contents[sample]['tiles.png']=png(128,96)
add(loose..'/collision','art','wall=3')
_,err=shelf.page(screen,1,'all','art')
assert(err=='pack_missing')
print('PASS shelf44 categories, local grids, supported pack sources, atlas selection, rectangle & animation indices, conflict isolation')
