// node tests/bridge53.cjs <lua5.3> <DFHack/hack/lua/json/internal.lua>
// Feed the actual game-side ZIPs into the offline editor without writing
// samples. Keep the on-disk test path for explicit media-file I/O checks.
const {execFileSync}=require('node:child_process');
const {createHash}=require('node:crypto');
const path=require('node:path');
const assert=require('node:assert/strict');
const [lua,codec]=process.argv.slice(2);
assert.ok(lua && codec, 'Expected Lua 5.3 and the DFHack JSON codec');
delete process.env.AW_TEST_OUTPUT;
const program=`
assert(_VERSION=='Lua 5.3')
arg={[0]='tests/pack52.lua',[1]=assert(os.getenv('AW_BRIDGE_CODEC'))}
local hex={}
for n=0,255 do hex[string.char(n)]=('%02x'):format(n) end
-- ASCII on the pipe avoids Windows text-mode translation of PNG/ZIP bytes.
assert(loadfile(arg[0]))('wide',function(name,bytes)
    if not name:match('%.zip$') then return end
    io.write('ZIP ',name,' ')
    for i=1,#bytes,8192 do
        io.write((bytes:sub(i,i+8191):gsub('.',hex)))
    end
    io.write('\\n')
end)
`;
const output=execFileSync(lua,['-e',program],{cwd:path.join(__dirname,'..'),
    env:{...process.env,AW_BRIDGE_CODEC:path.resolve(codec)},windowsHide:true,
    encoding:'ascii',maxBuffer:24*1024*1024});
const archives=new Map();
for(const line of output.split(/\r?\n/)){
    if(!line.startsWith('ZIP '))continue;
    const [,name,value]=line.split(' ');
    const bytes=Buffer.from(value,'hex');
    assert.ok(!archives.has(name)&&bytes.length*2===value.length);
    archives.set(name,bytes);
    console.log(name,bytes.length,createHash('sha256').update(bytes).digest('hex'));
}
assert.equal(archives.size,3);
require('./editor52.cjs')(4096,archives);
