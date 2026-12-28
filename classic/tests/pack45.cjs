// Offline. Open the actual in-game ZIP in the independent artist tool.
const {chromium}=require('playwright'),path=require('path'),assert=require('node:assert/strict'),{pathToFileURL}=require('url');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
 try{
  const p=await browser.newPage(),errors=[];
  await p.route(/^https?:/,r=>r.abort());
  p.on('pageerror',e=>errors.push(e.message));
  await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
  await p.setInputFiles('#checkFiles',path.resolve(process.argv[2]));
  await p.waitForFunction(()=>document.getElementById('checkSummary').textContent.includes('共 1 包'),null,{timeout:12000});
  const label=await p.locator('#checkSummary').textContent();
  assert.equal(label,'共 1 包 · 通过 1 · 提醒 0 · 待修复 0');
  assert.deepEqual(errors,[]);
  console.log('PASS standalone maker preflight',label);
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})

