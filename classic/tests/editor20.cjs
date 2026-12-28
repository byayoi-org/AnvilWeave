// Exercise the actual standalone editor in an offline, muted browser.
// The valley and smoke are an artistic simulation, not live evidence.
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
    const p=await browser.newPage({viewport:{width:1392,height:1100},offline:true,acceptDownloads:true,reducedMotion:'reduce'});
    p.setDefaultTimeout(8500);
    const errors=[];
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack.slice(0,700))});
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    const capture=async name=>{
      if(out)await p.locator('#envLab').screenshot({path:path.join(out,'fx-'+name+'.png')});
    };
    const text=()=>p.evaluate(()=>manifest?.text);
    const scene=()=>p.evaluate(()=>$('envScene').toDataURL());
    const workshop=()=>p.evaluate(()=>workshopInfo());
    const restore=s=>p.evaluate(s=>restoreProject(s),s);
    const head='format = 10\nid = study\ntile = 8x12\n';
    const load=body=>restore(head+body+'\n');
    const choose=(id,value)=>p.selectOption('#'+id,value);
    const range=(id,n)=>p.locator('#'+id).evaluate((el,n)=>{
      el.value=n;el.dispatchEvent(new Event('input'));el.dispatchEvent(new Event('change'));
    },n);
    const fit=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('envLab').scrollWidth<=$('envLab').clientWidth);
    const save=async(id,file)=>{
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]);
      await download.saveAs(path.join(out,file));
    };
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#riverlightDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_riverlight');
    const initial=await text(),png=await p.evaluate(()=>Array.from(bytes));
    assert.equal(initial,await p.evaluate(()=>riverlightText));
    assert.match(await workshop(),/Classic ASCII 0\.20\+/);
    if(out){
      await save('zip','aw_riverlight.zip');
      await p.locator('#workshop summary').click();
      await p.waitForFunction(()=>!$('workshopZip').disabled);
      fs.writeFileSync(path.join(out,'fx-riverlight-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
      await save('workshopZip','aw_riverlight-workshop.zip');
      await p.locator('#workshop summary').click();
    }
    assert.equal(await restore(initial),12);assert.equal(await text(),initial);
    assert.deepEqual(await p.evaluate(()=>Array.from(bytes)),png);
    assert.ok(await fit());await capture('riverlight');
    const base=await scene();
    await p.click('#envCompare');assert.notEqual(await scene(),base);
    await p.click('#envCompare');assert.equal(await scene(),base);
    const four=[];
    for(const time of [300,600,900,1100]){
      await p.click('[data-sun="'+time+'"]');
      assert.equal(await p.inputValue('#envTick'),String(time));
      four.push(await scene());
    }
    assert.equal(new Set(four).size,4);
    await p.click('#envPlay');
    await p.waitForFunction(()=>+$('envTick').value>1100);await p.click('#envPlay');
    await range('envTick',900);assert.equal(await scene(),base);
    await p.locator('#envScene').scrollIntoViewIfNeeded();
    const b=await p.locator('#envScene').boundingBox();
    await p.mouse.move(b.x+b.width*18.5/24,b.y+b.height*1.5/7);
    await p.mouse.down();
    await p.mouse.move(b.x+b.width*15.5/24,b.y+b.height*2.5/7,{steps:6});
    await p.mouse.up();
    assert.match(await text(),/kind:Smoke,count:5,life:12,wind:-2,rise:2,alpha:205/);
    assert.notEqual(await scene(),base);
    await p.click('#envUndo');assert.equal(await text(),initial);
    await range('envLife',16);await range('envCount',8);await range('envAlpha',126);
    assert.match(await text(),/kind:Smoke,count:8,life:16,wind:1,rise:3,alpha:126/);
    await choose('envPreset','falls');assert.equal(await p.inputValue('#envKind'),'Mist');
    assert.equal(await p.inputValue('#envLife'),'10');
    await capture('riverlight-falls');
    await choose('envKind','water');assert.ok(await p.isHidden('#envEmitter'));
    assert.equal(await p.evaluate(()=>mode),'animation');
    await range('envAlpha',218);
    assert.match(await text(),/surface\[kind:water,alpha:218\] = 0,1@3/);
    await choose('envKind','dawn');
    assert.equal(await p.inputValue('#envTick'),'300');
    await range('envAlpha',198);
    assert.match(await text(),/sky\[kind:dawn,alpha:198\] = 11/);
    await restore(initial);assert.equal(await text(),initial);
    await choose('envPreset','forge');
    for(const width of [1024,720,390,320]){
      await p.setViewportSize({width,height:960});assert.ok(await fit(),'layout '+width);
      if(width===390)await capture('riverlight-narrow');
    }
    await p.setViewportSize({width:1392,height:1100});
    for(const invalid of ['smoke[kind:mist]','smoke[kind:Smoke,wind:-3]','smoke[kind:Smoke,count:0]',
      'smoke[kind:Steam,rise:4]','smoke[kind:Steam,rise:2,rise:2]','smoke[kind:Steam,life:1]',
      'smoke[kind:Steam,life:17]','smoke[kind:Mist,count:9]','smoke[kind:Mist,wind:00]',
      'smoke[kind:Smoke]=0\nsmoke[kind:Smoke,rise:3]','surface[kind:water,count:2]',
      'surface[kind:snow,alpha:0]','surface[kind:ice]','surface[kind:water]=0\nsurface[kind:water,alpha:200]',
      'sky[kind:dusk,alpha:256]','sky[kind:noon]','sky[kind:day]=0\nsky[kind:day,alpha:6]']){
      await assert.rejects(load(invalid+'=0'),invalid);assert.equal(await text(),initial);
    }
    assert.equal(await load('surface[kind:water]=0,1@3\nsky[kind:dawn]=4\nweather[kind:rain]=7\nsmoke[kind:Steam]=8'),4);
    await choose('envKind','Steam');assert.equal(await p.inputValue('#envCount'),'3');
    await choose('envKind','dawn');assert.equal(await p.inputValue('#envAlpha'),'48');
    await choose('envKind','puddle');
    await p.fill('#index','6');await p.click('#envApply');
    assert.match(await text(),/surface\[kind:puddle\] = 6/);
    await p.click('#envUndo');assert.doesNotMatch(await text(),/puddle/);
    const sprite=await p.evaluate(async()=>{
      const c=canvasOf(8,12);copyTile(c.getContext('2d'),8,0,0,8,12);
      return Array.from(new Uint8Array(await (await toPng(c)).arrayBuffer()));
    });
    await p.reload();
    await p.locator('#file').setInputFiles({name:'smoke.png',mimeType:'image/png',buffer:Buffer.from(sprite)});
    await p.waitForFunction(()=>!!bytes);
    await p.click('#envOpen');
    if(await p.isVisible('#fxSingle'))await p.click('#fxSingle');
    await p.waitForFunction(()=>geometry?.count===1);
    await p.click('#envRecipe');
    assert.equal((await text()).match(/smoke\[/g).length,3);
    assert.equal((await text()).match(/ = 0\n/g).length,3);
    assert.ok(await p.isDisabled('#envRecipe'));
    await choose('envPreset','falls');await p.click('#envRecipe');
    assert.equal((await text()).match(/ = 0\n/g).length,5);
    assert.equal((await text()).match(/kind:Mist/g).length,1);
    await p.click('#envUndo');assert.equal((await text()).match(/ = 0\n/g).length,3);
    await p.click('#envUndo');assert.equal(await text(),undefined);
    assert.deepEqual(errors,[]);
    console.log('PASS Riverlight | format 10, four scene templates, emitter drag, single sprite recipes, preview, day phases, animations, undo, rollback, narrow and Workshop');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
