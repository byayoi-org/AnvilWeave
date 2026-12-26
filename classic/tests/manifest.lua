-- Stock Lua 5.3. Exercise the parser and atlas preflight without DFHack or SDL.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local m=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../manifest.lua','t',m))()
local parse,check=m.parse,m.check_image
local id='small_pack-1'
local passed,rejected=0,0
local function valid(text)
    local spec,reason,detail=parse(text,id)
    assert(spec,(reason or '')..' '..(detail or ''))
    passed=passed+1
    return spec
end
local function expect(reason,where,result,code,detail)
    assert(result==nil and code==reason,('expected %s, got %s'):format(reason,tostring(code)))
    assert(type(detail)=='string' and detail:find(where,1,true),tostring(detail))
    rejected=rejected+1
end
local function reject(reason,where,text)
    expect(reason,where,parse(text,id))
end

local basic=valid('floor = 0')
local cast=valid([[
creature[race:CAT]=1
citizen[race:DWARF,profession:MINER,action:walk,move:w,part:weapon,item:WEAPON,gear:ITEM_WEAPON_PICK,material:METAL]=2,3@6
citizen[part:torso,material:INORGANIC.STEEL]=4
building.GearAssembly[size:1x1,power:inactive]=5
building.Windmill[size:3x3,power:active]=6,9@5
format=6
]])
assert(cast.actor_rules==3 and cast.actions==1 and cast.directions==1 and cast.outfits==2)
assert(cast.power_rules==2 and cast.buildings==2 and cast.rectangle_animations==1)
for _,rule in ipairs{'creature','citizen[race:DWARF]','citizen[part:head]','citizen[action:walk]',
        'building.Windmill[size:3x3,power:active]'} do
    reject('format_required','format = 6',rule..'=0\nformat=5')
end
for _,clause in ipairs{'action:walk,action:eat','part:legs,item:SHOES','item:TOOL','part:body,material:STONE',
        'part:helmet','profession:miner','race:cat','action:swim','move:up'} do
    reject('invalid_condition','line 2','format=6\ncitizen['..clause..']=0')
end
reject('invalid_condition','line 2','format=6\nbuilding.Windmill[size:3x3,power:unknown]=1')
assert(basic.id==id and basic.name==id and basic.version=='1.0.0' and basic.format==1)
assert(basic.image=='tiles.png' and basic.tw==16 and basic.th==16 and basic.layer==0)
assert(basic.priority==0 and basic.opacity==255 and basic.group=='terrain')
assert(basic.rules.floor==0 and basic.lines.floor==1 and basic.rule_count==1)
local custom=assert(parse('\239\187\191  # 起始行\r\n\r\nformat = 1\rid = copper-1\n'..
    'name = 铁砧 = 2 # literal  \rversion=10.0.23\nimage=Atlas_1.a-P.PnG\n'..
    'tile = 16X8\ngroup=Ter_rain-1.0\npriority=999\nlayer=-32768\nopacity=0\n'..
    '\ttile.StoneFloor1\t=\t0\t\nshape.FLOOR=1\nmaterial.STONE=1\nitem.BAR=0\ncitizen=0\n'))
assert(custom.id=='copper-1' and custom.name=='铁砧 = 2 # literal' and custom.version=='10.0.23')
assert(custom.image=='Atlas_1.a-P.PnG' and custom.tw==16 and custom.th==8)
assert(custom.group=='Ter_rain-1.0' and custom.priority==999 and custom.layer==-32768 and custom.opacity==0)
assert(custom.rule_count==5 and custom.rules['tile.StoneFloor1']==0 and custom.rules.citizen==0)
assert(custom.lines['tile.StoneFloor1']==13 and custom.lines['item.BAR']==16)
assert(valid('tile=2048\nwall=0').th==2048)
assert(valid('tile=1x2048\nwall=0').tw==1)
assert(valid('layer=32767\nopacity=255\npriority=0\nfloor=0').layer==32767)
assert(valid('id='..('a'):rep(48)..'\nname='..('石'):rep(64)..'\nwall=1').name==('石'):rep(64))
assert(valid('group='..('g'):rep(64)..'\nimage='..('p'):rep(116)..'.png\nfloor=0').rules.floor==0)
assert(valid(('a'):rep(96)..'=0').rule_count==1) -- token resolution belongs to the compiler
local maxtext=('#'..('z'):rep(511)..'\n'):rep(127)..'floor=0\n'
maxtext=maxtext..('#'):rep(65536-#maxtext)
assert(valid(maxtext).lines.floor==128)
reject('too_large','aw-ascii.txt',maxtext..'!')
reject('line_limit','line 2','wall=0\n#'..('a'):rep(512))
local rules={}
for i=1,1024 do rules[i]='tile.Key'..i..'=0' end
local many=table.concat(rules,'\n')
assert(valid(many).rule_count==1024)
reject('rule_limit','line 1025 (floor)',many..'\nfloor=0')

expect('invalid_id','id',parse('wall=1'))
expect('invalid_id','id',parse('wall=1','Big Folder'))
assert(parse('id=x\nwall=1','Big Folder').id=='x')
reject('argument','aw-ascii.txt',false)
reject('no_rules','aw-ascii.txt','')
reject('no_rules','aw-ascii.txt',' # comment\nformat=1\nid=empty')
reject('unsupported_format','line 1 (format)','format=10\nwall=0')
reject('empty_value','line 2 (name)','wall=1\nname=\t  ')
reject('duplicate_key','line 3 (floor)','floor=0\n#...\nfloor = 0')
reject('duplicate_key','first set on line 1','id=a\nid=b\nwall=1')
for _,bad in ipairs{'other','bad key=1','FLOOR=0','_bad=0','tile.=0','tile.a.b=0',
    '=3','1=4',('a'):rep(97)..'=0','return os.exit()'} do
    reject('syntax','line 2','floor=0\n'..bad)
end
for _,bad in ipairs{'\0','\1','\11','\12','\27','\127','\128','\192\128','\237\160\128',
    '\237\191\191','\244\144\128\128','\240\159\152'} do
    reject('encoding','line 2','floor=0\n#'..bad)
end
local function invalid_values(field,code,values)
    for _,v in ipairs(values) do
        reject(code,'line 2 ('..field..')','wall=0\n'..field..' = '..v)
    end
end
invalid_values('id','invalid_id',{'0x','A','a.b','测试','mine pack','-x',('a'):rep(49)})
invalid_values('name','invalid_name',{'a\tb',('石'):rep(65)})
invalid_values('version','invalid_version',{'1.2','1.2.3.4','01.2.3','1.01.0','1.2.00','1.2.3-a',
    ('1'):rep(45)..'.0.0'})
invalid_values('image','invalid_path',{'foo.jpg','/root.png','../test.png','..\\test.png',
    'part/file.png','part\\file.png','C:\\tiles.png','file:tiles.png','.hidden.png','a..b.png',
    'a b.png','con.png','Aux.2.png','NUL.png','prn.PNG','COM9.png','lpt1.png',('a'):rep(117)..'.png'})
invalid_values('tile','invalid_tile',{'0','2049','1x0','1x2049','x16','16x','1x1x1','16 x 8','16.0'})
invalid_values('group','invalid_group',{'a b','a/b',('g'):rep(65)})
invalid_values('priority','range',{'-1','1000','+1','0.2','0x1','1e2'})
invalid_values('layer','range',{'-32769','32768','--2','1.5'})
invalid_values('opacity','range',{'-1','256','100%'})
invalid_values('floor','invalid_index',{'-1','65536','+4','1.0','0x1','1e1','9 # comment',
    '1; os.exit()',('9'):rep(100)})

-- Header validation deliberately excludes decoding and CRC checks.
local function header(w,h)
    return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',w,h)..'\8\6\0\0\0\0\0\0\0'
end
-- Geometric checks use the real row stride even when format appears last.
for _,rule in ipairs{'wall[mask8:16]','wall[blob:46]','floor[inner:ne]','floor[outer:se]',
        'floor[plane:1]','floor[alpha:192]','floor[repeat:2x2]','building.Workshop[size:3x3]'} do
    reject('format_required','line 1',rule..'=0\nformat=3')
    local v4=valid(rule..'=0\nformat=4')
    assert(check(v4,header(128,128))==64 and v4.columns==8)
end
for _,rule in ipairs{'building.any[size:2x3]','floor[repeat:2x3]'} do
    for _,n in ipairs{7,48} do
        local rectangle=valid('format=4\n'..rule..'='..n)
        expect('rectangle_bounds','line 2',check(rectangle,header(128,128)))
    end
    for _,seq in ipairs{'1,2@8','1|2'} do
        reject('invalid_index','line 2','format=4\n'..rule..'='..seq)
    end
end
for _,qualifier in ipairs{'repeat:0x1','repeat:33x1','plane:4','plane:0','alpha:0','alpha:256'} do
    reject('invalid_condition','line 2','format=4\nfloor['..qualifier..']=0')
end
local file=assert(io.open(dir..'/../example/aw_ascii_demo/scripts_modinstalled/stripe.png','rb'))
local stripe=file:read('*a')
file:close()
assert(check(basic,stripe)==1 and check(custom,stripe)==2)
assert(check(custom,header(2048,2048))==32768)
local single=valid('tile=1\nfloor=65535')
assert(check(single,header(256,256))==65536)
local maximum=header(16,16)..('\0'):rep(8388608-33)
assert(check(basic,maximum)==1)
expect('too_large','image',check(basic,maximum..'!'))
expect('argument','aw-ascii.txt',check(nil,stripe))
expect('argument','aw-ascii.txt',check({tw=0,th=16,rules={}},stripe))
expect('argument','aw-ascii.txt',check({tw=1,th=16},stripe))
expect('missing','line 7 (image)',check(custom,nil))
local png=header(16,16)
for _,bytes in ipairs{'',png:sub(1,32),'a'..png:sub(2),png:gsub('IHDR','IDAT',1)..''} do
    expect('invalid_png','line 7 (image)',check(custom,bytes))
end
for _,n in ipairs{0,2049,0xffffffff} do
    expect('dimensions','line 7 (image)',check(custom,header(n,16)))
    expect('dimensions','line 7 (image)',check(custom,header(16,n)))
end
expect('dimensions','line 8 (tile)',check(custom,header(17,16)))
expect('dimensions','line 8 (tile)',check(custom,header(16,9)))
expect('dimensions','maximum 65536 tiles',check(single,header(257,256)))
local invalid=valid('tile=8\nfloor=4\nwall=9')
expect('invalid_index','line 2 (floor)',check(invalid,stripe))
expect('invalid_index','expected 0-3 for 2x2 tiles',check(invalid,stripe))
for _,n in ipairs{-1,1.1,'1'} do
    expect('invalid_index','floor',check({tw=1,th=1,rules={floor=n}},stripe))
end
print(('PASS manifest formats 1-7, %d parsed fixtures, PNG preflight, %d expected errors'):format(passed,rejected))
