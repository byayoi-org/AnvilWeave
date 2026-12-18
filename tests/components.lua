-- Actual SHA-256, missing/partial/corrupt optional packages, and a clean
-- profile simulation. No native module is loaded, even in the positive case.
local root='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
local function module(name,env)
    env=setmetatable(env or {},{__index=_G})
    assert(loadfile(root..name..'.lua','t',env))()
    return env
end
local sha=module('sha256')
assert(sha.digest('')=='e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')
assert(sha.digest('abc')=='ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad')
assert(sha.digest('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')==
    '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1')
local profile='unit-renderer-v1'
local a,w='dwarf-actions-renderer.dll','dwarf-step-native.dll'
local ok1='37b366b14cbf3ded4d2e7a0e499446cb515d1c50c6541f60b5b6808c850e4935'
local ok2='c01410f783f58c752881fefc248f570cd2dd750aaa40a65bca02c03fff640be5'
local function verify(files,expected,bad,marker)
    if marker==nil then marker=profile..'\n' end
    local opens,closes,reads=0,0,0
    local fs={open=function(path,mode)
        if path=='C:/mods/scripts/internal/anvilweave/component-mode.txt' then
            assert(mode=='rb')
            if not marker then return end
            return {read=function(_,limit) assert(limit==64);return marker:sub(1,limit) end,
                close=function() end}
        end
        local file=path:match('^C:/mods/scripts/internal/anvilweave/unit%-renderer%-v1/([^/]+)$')
        assert(mode=='rb' and (file==a or file==w))
        if files==false then error('read denied') end
        if not files[file] then return end
        opens=opens+1
        return {read=function(_,limit)
            assert(limit==2097153)
            reads=reads+1
            return files[file]
        end,close=function() closes=closes+1 end}
    end}
    local cache={sha256={digest=function(bytes) return bytes end}}
    local function resolve(name) return assert(cache[name:match('([^/]+)$')]) end
    local env={reqscript=resolve,io=fs,dfhack={findScript=function(name)
        assert(name=='anvilweave')
        return 'C:\\mods\\scripts\\anvilweave.lua'
    end}}
    cache.components=module('components',env)
    local status=cache.components.report()
    assert(status[profile].state==expected and status[profile].file==bad)
    if expected=='verified' then
        local abi=status[profile].abi
        assert(abi.actions=='0.8.2' and abi.walking=='0.2.15')
        abi.actions='untrusted'
        assert(cache.components.report()[profile].abi.actions=='0.8.2')
    else
        assert(status[profile].abi==nil)
    end
    status[profile].state='mutated'
    assert(cache.components.status(profile)==expected and not cache.components.status('../untrusted'))
    cache['host-policies']=module('host-policies',{reqscript=resolve})
    local hosts=module('hosts',{reqscript=resolve})
    local h={df='53.17',df_raw='53.17',platform='windows'}
    assert(hosts.known(profile))
    assert(hosts.accepts(profile,h,'53.17-r1')==(expected=='verified'))
    assert(hosts.accepts(profile,h,'53.17-r2')==(expected=='verified'))
    assert(not hosts.accepts(profile,h,'53.17-r3'))
    local newer={df='53.18',df_raw='v0.53.18 win64 STEAM',platform='windows'}
    assert(hosts.accepts(profile,newer,'53.18-r1')==(expected=='verified'))
    assert(not hosts.accepts(profile,newer,'53.18-r2'))
    assert(not hosts.accepts(profile,newer,'53.17-r2'))
    assert(not hosts.accepts(profile,h,'53.18-r1'))
    newer.platform='linux'
    assert(not hosts.accepts(profile,newer,'53.18-r1'))
    assert(hosts.accepts('smooth-movement',h,'53.17-r2'))
    h.platform='linux'
    assert(not hosts.accepts(profile,h,'53.17-r1'))
    assert(opens==closes and reads<=2)
    if expected=='disabled' then assert(reads==0) else assert(closes==reads) end
end
verify({},'absent',nil,'standard\n')
verify({},'absent',nil,false)
verify({},'incomplete')
for _,marker in ipairs{'standard\n',false,'',profile..'\nextra',profile..string.rep(' ',65)} do
    verify({[a]=ok1,[w]=ok2},'disabled',a,marker)
end
verify({[a]=ok1,[w]=ok2},'verified',nil,profile..'\r\n')
verify({[a]='e809ac844d007f3fea62b1357e4f673392c12f98e0a4e67517e6fb3516e66a8f',[w]=ok2},'invalid',a)
verify({[a]=ok1,[w]='a07b940774429ea798142f1894dd0d3987189716468f9b2c85dfe672e912e6b8'},'invalid',w)
-- The previous pair has the same ABI but lacks the newer plugin layout.
verify({[a]='01c8013eb652ce14d32bc9d3923d04dd66e409285c5259c2e219013483d792f0',[w]=ok2},'invalid',a)
verify({[a]=ok1,[w]='ed1db4cbab4bc2ba6ea5560d3c99c86298e2fa42e51bc62249a1b4ad4e25b271'},'invalid',w)
verify(false,'unreadable')
verify({[a]=ok1},'incomplete')
verify({[w]=ok2},'incomplete')
verify({[a]=ok1,[w]='wrong'},'invalid',w)
verify({[a]=ok2,[w]=ok1},'invalid',a)
verify({[a]=ok1,[w]=ok2},'verified')
print('PASS component profile, SHA-256, cache, failure isolation and exact host checks')
