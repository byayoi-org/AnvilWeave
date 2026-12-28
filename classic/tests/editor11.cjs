// Artist-side motion recipes. Uses the same offline page and export path as authors.
const fs=require('node:fs');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const {chromium}=require('playwright');
(async()=>{
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
  try{
    const out=process.env.AW_TEST_OUTPUT;
    if(out)fs.mkdirSync(out,{recursive:true});
    const p=await browser.newPage({viewport:{width:1392,height:1050},offline:true,acceptDownloads:true,reducedMotion:'reduce'});
    const errors=[];
    p.on('pageerror',e=>errors.push(e.stack));
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    p.setDefaultTimeout(8500);
    const open=async()=>{
      await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
      await p.click('#harborDemo');await p.waitForFunction(()=>manifest?.id==='aw_harborwatch');
      await p.click('#clipShelf summary');await p.waitForFunction(()=>$('clipShelf').open);
    };
    const shot=async(name,id='clipShelf')=>{
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'motion-'+name+'.png')});
    };
    const text=()=>p.evaluate(()=>manifest.text);
    const load=body=>p.evaluate(s=>restoreProject(s),'format = 10\nid = study\ntile = 16\n'+body+'\n');
    const artwork=id=>p.evaluate(id=>$(id).toDataURL(),id);
    const seek=(id,n)=>p.locator('#'+id).evaluate((el,n)=>{el.value=n;el.dispatchEvent(new Event('input'))},n);
    const pick=async part=>{
      const id=await p.evaluate(s=>[...rules.keys()].find(k=>k.includes(s)),part);
      assert.ok(id);await p.selectOption('#tlTrack',id);
    };
    const count=()=>p.locator('#clipList option').count();
    const file=async data=>{
      await p.locator('#clipFile').setInputFiles({name:'aw-motion.json',mimeType:'application/json',buffer:Buffer.from(data)});
    };
    const checkStored=()=>p.evaluate(()=>localStorage.getItem('anvilweave.motion.v1'));
    await open();
    const original=await text(),png=await p.evaluate(()=>Array.from(bytes));
    assert.equal(await count(),0);
    await p.fill('#clipName','月港 · 挥斧');await p.selectOption('#clipScope','actor');
    await p.click('#clipSave');
    assert.equal(await count(),1);
    assert.equal(await text(),original);
    const [download]=await Promise.all([p.waitForEvent('download'),p.click('#clipExport')]);
    assert.equal(download.suggestedFilename(),'aw-motion.json');
    if(out)await download.saveAs(path.join(out,'aw-motion.json'));
    const json=fs.readFileSync(await download.path(),'utf8');
    const sample=JSON.parse(json);
    assert.equal(sample.name,'月港 · 挥斧');
    assert.equal(sample.layers.length,5);
    assert.match(sample.format,/^aw-motion$/);
    assert.equal(sample.version,1);
    assert.doesNotMatch(json,/tile|data:image|ITEM_WEAPON|AW_|AXEMAN|DWARF/);
    const track=sample.layers.findIndex(r=>r.part==='weapon');
    assert.equal(sample.layers[track].trail,3);
    assert.equal(sample.layers[track].keys.length,6);
    await seek('clipRange',7);
    await seek('tlScrub',7);
    const reference=await artwork('tlCanvas');
    assert.equal(await artwork('clipPreview'),reference);
    await shot('library','tlLibrary');
    await p.setViewportSize({width:390,height:880});await shot('narrow','tlLibrary');
    assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=390&&$('clipShelf').scrollWidth<=$('clipShelf').clientWidth));
    await p.setViewportSize({width:1392,height:1050});
    await p.click('#clipPlay');await p.waitForFunction(()=>$('clipRange').valueAsNumber>=10);
    await p.click('#clipPlay');
    assert.equal(await artwork('tlCanvas'),reference);
    assert.equal(await text(),original);
    // Same session and new atlas selectors. The target retains its own art.
    await load('creature[race:ELF,part:body,pivot:3x7]=2\ncreature[race:ELF,part:face,parent:body]=6\ncreature[race:ELF,part:weapon,parent:body,combat:attack,pivot:4x11]=8,9@4');
    await pick('part:weapon');
    const elf=await text();
    assert.match(await p.textContent('#clipDetails'),/跳过/);
    await p.selectOption('#clipRate','2');await p.check('#clipFlip');
    await seek('clipRange',3);const before=await artwork('clipPreview');
    await p.click('#clipApply');
    const changed=await text();
    assert.match(changed,/pivot:4x11,trail:3\] = 8:2:0:0:46:100,9:2:0:0:10:108/);
    assert.match(changed,/part:body,pivot:3x7\] = 2:5:0:0:0:100/);
    assert.match(changed,/part:face,parent:body\] = 6:5:0:0:3:100/);
    await seek('tlScrub',3);
    assert.equal(await artwork('tlCanvas'),before);
    await p.evaluate(s=>restoreProject(s),changed);
    assert.equal(await text(),changed);
    await load('creature[race:ELF,part:body,pivot:3x7]=2\ncreature[race:ELF,part:face,parent:body]=6\ncreature[race:ELF,part:weapon,parent:body,combat:attack,pivot:4x11]=8,9@4');
    await pick('part:weapon');
    await p.click('#clipApply');await p.click('#tlUndo');
    assert.equal(await text(),elf);
    await p.selectOption('#clipParts',String(track));await pick('part:face');
    await p.click('#clipApply');assert.match(await text(),/part:face,parent:body\] = 6:2:0:0:46:100/);
    assert.doesNotMatch(await text(),/trail/);
    await p.click('#tlUndo');assert.equal(await text(),elf);
    // Single-layer recipe can run on an unrelated body. It cannot attach worn gear.
    await p.selectOption('#clipScope','layer');await p.fill('#clipName','点头');await p.click('#clipSave');
    assert.equal(await count(),2);
    await load('creature[part:wings]=11');
    await p.selectOption('#clipList',{index:0});
    assert.equal(await p.isDisabled('#clipApply'),true);
    await p.selectOption('#clipList',{index:1});await p.click('#clipApply');
    assert.match(await text(),/part:wings\] = 11:/);
    await p.click('#tlUndo');assert.match(await text(),/part:wings\] = 11\n$/);
    // Short clips can retain a destination's separate drawings by splitting holds.
    await load('creature[part:wings]=11,12,13,14,15@1');
    await p.click('#clipApply');
    const retimed=await p.evaluate(()=>rules.get($('tlTrack').value));
    assert.deepEqual(retimed.frames,[11,12,13,14,15]);
    assert.equal(retimed.keys.reduce((n,k)=>n+k.ticks,0),8);
    await p.click('#tlUndo');
    assert.match(await text(),/11,12,13,14,15@1/);
    // Compare contact heights for a half-completed step across an opening.
    assert.deepEqual(await p.evaluate(()=>{
      const layers=['forelegs','hindlegs'].map(part=>({part,c:{part,contact:'ground'},frames:[0],speed:1}));
      const y=(t,state)=>poseAt(layers,t,state).map(p=>p.y);
      return [y(4,{from:'ramp',ground:'down',remaining:8}),y(8,{ground:'stairs',depth:3}),y(0,{ground:'shallow'})];
    }),[[-1,-4],[1,1],[1,1]]);
    // Count actual translucent samples of one rapid swing in the drawing pass.
    await load('creature[part:weapon,trail:3]=36:1:0:0:-70:100,36:4:0:0:95:100');
    assert.deepEqual(await p.evaluate(()=>{
      const c=$('tlCanvas').getContext('2d'),draw=c.drawImage;
      const alpha=[];
      c.drawImage=function(...args){
        if(this.globalAlpha<1)alpha.push(Math.round(this.globalAlpha*255));
        return draw.apply(this,args);
      };
      try{
        $('tlScrub').value=1;$('tlScrub').dispatchEvent(new Event('input'));
        return alpha;
      }finally{c.drawImage=draw}
    }),[96,106,117]);
    await p.evaluate(s=>restoreProject(s),'format = 10\nid = study\ntile = 16\ncreature[part:wings]=11\n');

    await p.click('#clipRemove');assert.equal(await count(),1);await p.click('#clipRestore');
    assert.equal(await count(),2);
    const saved=await checkStored();assert.ok(saved);
    await p.reload();await p.click('#harborDemo');await p.click('#clipShelf summary');
    assert.equal(await count(),2);
    await file(json);await p.waitForFunction(()=>$('clipList').length===3);
    assert.match(await p.locator('#clipList option').nth(2).textContent(),/月港 · 挥斧 2/);
    const stable=await checkStored();
    for(const corrupt of [
      {...sample,format:'invalid'}, {...sample,version:2}, {...sample,name:'\n'}, {...sample,scope:'layer'},
      {...sample,layers:[sample.layers[0],sample.layers[0]]},
      {...sample,layers:[{...sample.layers[0],part:'constructor'}]},
      {...sample,layers:[{...sample.layers[0],keys:Array(33).fill(sample.layers[0].keys[0])}]},
      ...[{tile:1},{x:17},{y:0.01},{angle:181},{angle:13,scale:null},{scale:24},{ticks:0},{ticks:1201}].map(diff=>
        ({...sample,layers:[{...sample.layers[0],keys:[{...sample.layers[0].keys[0],...diff}]}]})),
      '{"__proto__":{},"a":0}','bad json','a'.repeat(66000)
    ]){
      await p.evaluate(()=>$('clipStatus').textContent='');
      await file(typeof corrupt==='string'?corrupt:JSON.stringify(corrupt));
      await p.waitForFunction(()=>$('clipStatus').textContent&&$('clipStatus').className==='bad');
      assert.equal(await checkStored(),stable);
      assert.equal(await text(),original);
    }
    const long=structuredClone(sample);
    long.name='超长测试';
    long.layers[track].keys=Array(32).fill({x:-16,y:-16,angle:-180,scale:200,ticks:1200});
    await file(JSON.stringify(long));await p.waitForFunction(()=>$('clipList').length===4);
    assert.equal(await p.isDisabled('#clipApply'),true);
    assert.match(await p.textContent('#clipDetails'),/512/);
    assert.equal(await text(),original);
    await p.locator('#clipShelf summary').click();await pick('action:walk');await seek('tlScrub',3);
    await p.selectOption('#tlGround','down');const down=await artwork('tlCanvas');
    await p.selectOption('#tlGround','stairs');assert.notEqual(await artwork('tlCanvas'),down);
    await p.selectOption('#tlDepth','2');await p.selectOption('#tlFrom','ramp');
    await shot('steps','timeline');
    await p.click('#tlStep');await p.waitForFunction(()=>$('tlPlay').textContent==='播放');
    assert.equal(await text(),original);
    assert.deepEqual(await p.evaluate(()=>Array.from(bytes)),png);
    // Local disk files may be opened in a storage-restricted profile.
    await p.addInitScript(()=>Object.defineProperty(window,'localStorage',{get(){throw Error('test')}}));
    await p.reload();await p.click('#harborDemo');await p.click('#clipShelf summary');
    assert.equal(await count(),0);
    await file(json);await p.waitForFunction(()=>$('clipList').length===1);
    assert.match(await p.textContent('#clipHint'),/导出/);
    assert.equal(await text(),original);assert.deepEqual(errors,[]);
    console.log('PASS AW Motion v1 | local library, multi-layer & single-track reuse, independent preview, mirror, retime, JSON, rollback, actor-specific tile mapping, storage fallback, water, stair descent and narrow viewport');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.message.slice(0,400));console.error(e.stack.split('\n').filter(s=>s.includes('editor11.cjs')).slice(-2));process.exitCode=1});

