// Optional game test outputs as argv[2] and argv[3]. Offline Edge only.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');
(async()=>{
  const root=process.argv[2],target=process.argv[3];
  if(!root||!target)throw Error('Expected A output and second-site directory.');
  const data=n=>fs.readFileSync(path.join(root,n));
  const actual=JSON.parse(fs.readFileSync(path.join(target,'target.json')));
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
  try{
    const p=await browser.newPage({offline:true,acceptDownloads:true,reducedMotion:'reduce'});
    const errors=[];
    p.on('pageerror',e=>errors.push(e.message));
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url())});
    async function load(name,buffer,bad=false,slot='File'){
      await p.setInputFiles('#ft'+slot,{name,mimeType:'application/octet-stream',buffer});
      await p.waitForFunction(()=>!$('ftBody').inert);
      assert.equal(await p.locator('#ftStatus.bad').count(),bad?1:0,await p.textContent('#ftStatus'));
    }
    async function project(){
      const [file]=await Promise.all([p.waitForEvent('download',{timeout:8000}),p.click('#ftProject')]);
      return JSON.parse(fs.readFileSync(await file.path()));
    }
    async function fresh(){
      await p.goto('about:blank');
      await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#fortMaker');
      await p.waitForFunction(()=>$('fortMaker').open&&$('ftStats').textContent);
    }
    await fresh();
    await load('layered.json',data('editor.json'));
    assert.match(await p.textContent('#ftSource'),/合并可见图层/);
    for (const file of ['stack.json','masks.json','styled.json','terrain.json']) {
      if (!fs.existsSync(path.join(root,file))) continue;
      await fresh();
      const stack=JSON.parse(data(file));
      await load(file,data(file));
      assert.match(await p.textContent('#ftSource'),/合并可见图层/);
      const copy=await project();
      assert(!copy.stack && !copy.layers);
      assert.deepEqual(copy.tiles.sort(),stack.tiles.sort());
      assert.equal(copy.stamp,stack.stamp);
      await p.evaluate(()=>$('ftStamp').getContext('2d').fillRect(0,0,8,12));
      assert.notEqual((await project()).stamp,stack.stamp);
      console.log('PASS stack flattened in offline maker',stack.stack.length,'layers',copy.tiles.length,'visible tiles');
    }
    const share=data('aw-share-01.zip');
    const corrupt=Buffer.from(share);corrupt[66]^=1;
    await fresh();
    await load('layout.json',fs.readFileSync(path.join(target,'aw-fort.json')));
    for(const bad of [corrupt,share.subarray(0,100),data('aw_decor_01.zip')]){
      await load('invalid.zip',bad,true);
      const state=await project();
      assert.equal(state.tiles.length+state.zones.length,0);
    }
    await load('share.zip',share,false,'TemplateFile');
    const restored=await project();
    assert.deepEqual(restored.zones.sort(),actual.zones.sort());
    assert.deepEqual(restored.tiles.map(t=>t[0]).sort(),actual.tiles.map(t=>t[0]).sort());
    await load('share.zip',share);
    const again=await project();
    assert.deepEqual(again.tiles,restored.tiles);
    assert.deepEqual(errors,[]);
    console.log('PASS offline share ZIP imported on B layout, duplicate, CRC, truncation, wrong kind, layer notice');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
