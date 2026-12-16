-- Translation and font tests use only Lua 5.3, never the live game.
local loaded,modules,store,output=false,{},{},{}
local fail_write=false
local function ready() return loaded end
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
df={global={world={frame_counter=0}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function() end,persistent={getSiteData=function(k) return store[k] end,
        saveSiteData=function(k,v) if fail_write then return false end;store[k]=v end},
    utf2df=function(s) return s:gsub('é','\130'):gsub('[\194-\244][\128-\191]+','?') end,
    df2utf=function(s) return (s:gsub('\130','é')) end}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local function cmd(...) script('anvilweave',...) end
local function map(value)
    loaded=value
    dfhack.onStateChange.anvilweave(value and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function reject(...) assert(not pcall(...),'expected rejection') end
local function register(id,props)
    props.version='1.0.0'
    aw.register(id,props)
end
local function pack(id,dict)
    register(id,{language_packs={food=dict}})
end
assert(aw.LOCALIZATION_API==1 and catalog.pages()[17].id=='languages')
assert(aw.language()=='en' and #catalog.content({id='languages'})==0)
reject(aw.setLanguage,'zh')
reject(aw.languages)
for _,t in ipairs({{},false,{zh={key='x'}},{en={}},{en={bad=''}},{en={bad='missing {'}},
        {en={bad='oops}'}},{en={bad='{x.y}'}},{en={bad='\255'}},{en={bad='\237\160\128'}},
        {en={key='ok'},EN={key='duplicate'}}}) do
    reject(register,'invalid',{translations=t})
    assert(aw.unregister('invalid'))
end
reject(register,'invalid',{language_packs={['a/b']={en={key='ok'}}}})
assert(aw.unregister('invalid'))
-- Providers can precede their targets. The caller may reuse its own tables.
pack('fr_pack',{fr={low='Réserve {n}'}})
local dict={en={low='Only {n} left',braces='{{{name}}} {flag} {name}'},
    zh={low='仅剩 {n} 份'},['zh_Hant']={low='僅餘 {n} 份'}}
register('food',{translations=dict})
dict.zh.low='changed'
map(true)
local m=aw.mod('food')
assert(m:t('low',{n=0})=='Only 0 left')
assert(m:t('braces',{name='12% {n}',flag=false})=='{12% {n}} false 12% {n}')
assert(m:t('low',{n=5},'ZH-hant-TW')=='僅餘 5 份')
assert(m:t('low',{n=5},'FR_CA')=='Réserve 5' and aw.language()=='en')
assert(m:t('low',{n=5},'it')=='Only 5 left')
assert(aw.languages('food','zh').missing==1 and aw.languages('food','en-US').missing==0)
assert(not next(store))
for _,lang in ipairs({'xx/yy','zh--cn','en-','en US',false,12}) do reject(aw.setLanguage,lang) end
reject(m.t,m,'low',{n=0/0})
reject(m.t,m,'low',{n={}})
reject(m.t,m,'low',{n='\255'})
reject(m.t,m,'low',setmetatable({},{__index=function() error('unexpected') end}))
assert(aw.setLanguage('zh_CN')=='zh-cn')
fail_write=true
reject(aw.setLanguage,'fr')
assert(aw.language()=='zh-cn')
fail_write=false
local raw=m:t('low',{n=12})
assert(raw=='仅剩 12 份')
local fr=m:t('low',{n=8},'fr')
assert(m:notify(raw,{silent=true}))
local item=m:notifications().entries[1]
assert(item.text==raw and item.bitmap and item.native=='Only 12 left')
m:notify(fr,{silent=true})
item=m:notifications().entries[1]
assert(item.text==fr and not item.bitmap and item.native=='R\130serve 8')
m:notify('原文',{utf8=true,silent=true})
assert(m:notifications().entries[1].bitmap)
reject(m.notify,m,'\255',{utf8=true,silent=true})
m:notify('old \130',{silent=true})
assert(not m:notifications().entries[1].native)
assert(m:t('missing')=='[food.missing]')
assert(m:t('low')=='仅剩 {n} 份')
assert(m:t('low')=='仅剩 {n} 份')
local snapshot=aw.languages('food')
assert(snapshot.missing==1 and #snapshot.issues==3)
snapshot.issues[1].key='corrupted'
assert(aw.languages('food').issues[1].key~='corrupted')
cmd('language','fr')
cmd('languages','food','fr')
assert(table.concat(output,'\n'):find('using default language',1,true))
assert(catalog.content({id='languages'},'food')[1].language=='en')
-- A competing provider cannot override the author or win by being last.
pack('alt_pack',{fr={low='Autre {n}'},zh={low='还是 {n}'}})
assert(aw.languages('food').conflicts==2 and aw.languages('fr_pack').conflicts==1)
assert(m:t('low',{n=8})=='Only 8 left' and m:t('low',{n=8},'zh')=='仅剩 8 份')
assert(aw.check('food') and aw.diagnostics('food').warnings==2)
assert(aw.unregister('fr_pack'))
assert(m:t('low',{n=8})=='Autre 8')
pack('fr_pack',{fr={low='Réserve {n}'}})
assert(m:t('low',{n=8})=='Only 8 left')
assert(aw.unregister('alt_pack'))
assert(m:t('low',{n=8})=='Réserve 8')
pack('alt_pack',{fr={low='Réserve {n}'}})
assert(aw.languages('food').conflicts==0)
pack('alt_pack',{ja={low='wrong {x}',unrelated='unused'}})
assert(#aw.languages('alt_pack').issues==2 and m:t('low',{n=8},'ja')=='Only 8 left')
register('blocked',{requires={unknown='*'},language_packs={food={ja={low='{n} ok'}}}})
assert(m:t('low',{n=8},'ja')=='Only 8 left')
register('second',{default_language='de',translations={de={low='Noch {n}'}}})
assert(aw.mod('second'):t('low',{n=3})=='Noch 3')
local first=store
map(false)
reject(m.t,m,'low',{n=5})
store={}
map(true)
assert(aw.language()=='en' and not next(store))
map(false)
store=first
map(true)
assert(aw.language()=='fr')
assert(aw.unregister('food'))
assert(aw.languages('fr_pack').issues[1].code=='missing_target')
map(false)

-- Verify the packaged bitmap records at page boundaries and the last line.
local textures,created={},0
dfhack.screen={inGraphicsMode=function() return true end}
dfhack.textures=textures
function textures.createTileset(pixels,w,h,tw,th,reserved)
    assert(#pixels==w*h and (w==8 or w==16) and h==24 and tw==8 and th==12 and not reserved)
    local tiles={}
    for i=1,w//4 do created=created+1;tiles[i]=created end
    return tiles
end
function textures.getTexposByHandle(h) return h end
local glyphs=reqscript('internal/anvilweave/glyphs')
local text='食物库存不足，仅剩 12 份。'
local line=assert(glyphs.prepare(text))
assert(#line==15 and glyphs.height(line,26)==2 and glyphs.height(line,25)==4)
local count=created
local n=0
local dc={seek=function(self) return self end,tile=function() n=n+1 end}
glyphs.draw(dc,glyphs.prepare(text),0,0,27,2)
assert(created==count and n==52)
NEWLINE={}
local tokens=glyphs.tokens(text,26)
assert(#tokens==53 and tokens[27]==NEWLINE and tokens[1].tile.tile==1)
assert(#glyphs.tokens(text,25)==55 and #glyphs.tokens('A\nB',20)==7)
assert(glyphs.prepare(utf8.char(0,32,0x4e00,0x9fff,0xfffd)))
assert(not glyphs.prepare(utf8.char(0x1f600)))
dfhack.screen.inGraphicsMode=function() return false end
assert(not glyphs.prepare(text))
print('AnvilWeave localization, independent packs, fallback, rendering and saved language passed')
