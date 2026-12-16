-- Run explicitly with a verified local Windows build in a disposable Lua 5.3
-- runner. This exercises the actual XAudio2 queues with digital silence only.
local path=assert(os.getenv('AW_TEST_AUDIO_DLL'))
local open=assert(package.loadlib(path,'luaopen_anvilweave_audio'))
local driver=assert(open())
local silence=string.rep('\0',32000)
local function reject(...)
    local ok,why=driver.play(...)
    assert(ok==false and why=='invalid_pcm')
end
reject(0,silence,8000,1,1)
reject(9,silence,8000,1,1)
reject(1,'',8000,1,1)
reject(1,'abc',8000,2,1)
reject(1,silence,7999,1,1)
reject(1,silence,48001,1,1)
reject(1,silence,8000,3,1)
reject(1,silence,8000,1,0/0)
reject(1,silence,8000,1,1.01)
reject(1,string.rep('\0',80002),8000,1,1)
for i=1,8 do
    assert(driver.play(i,silence,8000,1,i/8))
end
collectgarbage('collect')
for i=1,8 do
    assert(driver.active(i) and driver.volume(i,0.5))
    assert(not driver.volume(i,-1) and not driver.volume(i,0/0))
    assert(select(2,driver.play(i,silence,8000,1,1))=='busy')
end
assert(driver.stop(2) and not driver.active(2) and driver.active(3))
assert(driver.play(2,string.rep('\0',192000),48000,2,0.25))
driver.close()
driver.close()
for i=1,8 do assert(not driver.active(i) and not driver.volume(i,1)) end
assert(driver.play(1,silence,8000,1,0.5) and driver.active(1))
driver=nil
collectgarbage('collect')
local fresh=assert(open())
assert(fresh.play(1,silence,8000,1,0.5) and fresh.stop(1))
fresh.close()
print('PASS native audio: invalid PCM, eight silent voices, volume, reuse, stereo, close, GC and reopen')
