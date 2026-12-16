-- Run with run.ps1 only, against a fresh disposable installation.
local base=assert(os.getenv('AW_RELAY_TEST_ROOT')):gsub('\\','/')
assert(base:match('/aw%-relay%-tests%-%x+$'))
local phase=assert(os.getenv('AW_RELAY_PHASE'))
local relay=assert(package.loadlib(os.getenv('AW_RELAY_DLL'),'luaopen_awrelay'))()
assert(relay.api==1)
local function rejected(code,result,reason)
    assert(result==nil and code==reason,'expected '..code..', received '..tostring(reason))
end
local first,extra='reserve\n','debit\0ok\r\n'
local full=first..extra
if phase=='compete' then
    rejected('ledger_busy',relay.lock(base))
    rejected('ledger_busy',relay.commit(base,full,'another process'))
else
    rejected('ledger_busy',relay.check(base,''))
    assert(relay.lock(base))
    assert(relay.lock(base..'/./'))
    if phase=='holder' then
        assert(relay.check(base,''))
        assert(relay.commit(base,'',first))
        assert(relay.check(base,first))
        assert(relay.commit(base,first,extra))
        assert(relay.check(base,full))
        print('LOCKED')
        io.stdout:flush()
        assert(io.stdin:read('l')=='done')
        assert(relay.check(base,full))
    elseif phase=='reopen' then
        assert(relay.check(base,full))
        rejected('ledger_changed',relay.commit(base,first,'wrong predecessor'))
        rejected('ledger_changed',relay.check(base,full:upper()))
        rejected('ledger_full',relay.commit(base,full,string.rep('x',8388608)))
        rejected('ledger_io',relay.commit(base,full,''))
        rejected('ledger_io',relay.commit(base,full,true))
        rejected('ledger_io',relay.lock(base..'\0extra'))
        assert(relay.check(base,full))
        local seen={}
        for i=1,100 do
            local n=relay.random()
            assert(#n==64 and n:match('^[a-f0-9]+$') and not seen[n])
            seen[n]=true
        end
        -- RFC 8032 section 7.1, first public verification vector.
        local key='d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a'
        local signature='e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'..
                        '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b'
        assert(relay.verify(key,'',signature)==true)
        assert(relay.verify(key,'tampered',signature)==false)
        assert(not relay.verify(key:upper(),'',signature))
        assert(not relay.verify(key,'',signature:upper()))
        assert(not relay.verify(key:sub(2),'',signature))
        assert(not relay.verify(key,'',signature..'00'))
        assert(not relay.verify(key,'',signature:sub(1,127)..'g'))
        assert(not relay.verify({},'',signature))
        assert(not relay.verify(key,1,signature))
        assert(not relay.verify(key,'',false))
        local identity='01'..('00'):rep(31)
        assert(not relay.verify(identity,'',identity..('00'):rep(32)))
        assert(not relay.verify(('00'):rep(32),'',('00'):rep(64)))
        -- Binary message signed by an independent Ed25519 implementation.
        local pub='0cc1dba9edf585945e25e1192789ae15f180b5dc9684cccc4d22b775358598a4'
        local msg='AWX1|test\0binary\n'
        local r='e02aa52edbd7c9c60f427a41fa3c19e4f86d0df59f84b038e1e0748329e72fa0'
        local s='b1defd945ec65e2e067a0a171ec0d4dbffa423dab8cca8405330587133bfad0a'
        local noncanonical='9eb2f3f178297186dc1602bafcb9b3f0ffa423dab8cca8405330587133bfad1a'
        assert(relay.verify(pub,msg,r..s))
        assert(not relay.verify(pub,msg,r..noncanonical))
        assert(not relay.verify(pub,'AWX1|test',r..s))
        assert(not relay.verify(key,msg,r..s))
    elseif phase=='blocked_replace' then
        assert(relay.check(base,full))
        rejected('ledger_io',relay.commit(base,full,'credit'))
    elseif phase=='broken' then
        rejected('ledger_corrupt',relay.check(base,first))
        rejected('ledger_corrupt',relay.check(base,''))
        rejected('ledger_corrupt',relay.commit(base,'','replay'))
    else error('unknown test phase') end
end
print('PASS '..phase)
