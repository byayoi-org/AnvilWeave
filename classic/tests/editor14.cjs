// Exercise the actual standalone editor in an offline, muted browser.
// The gatehouse and player are an artistic simulation, not live evidence.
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
      if(out)await p.locator('#fxLab').screenshot({path:path.join(out,'fx-'+name+'.png')});
    };
    const text=()=>p.evaluate(()=>manifest?.text);
    const scene=()=>p.evaluate(()=>$('fxScene').toDataURL());
    const workshop=()=>p.evaluate(()=>workshopInfo());
    const restore=s=>p.evaluate(s=>restoreProject(s),s);
    const head='format = 10\nid = study\ntile = 8x12\n';
    const load=body=>restore(head+body+'\n');
    const choose=(id,value)=>p.selectOption('#'+id,value);
    const range=(id,n)=>p.locator('#'+id).evaluate((el,n)=>{
      el.value=n;el.dispatchEvent(new Event('input'));el.dispatchEvent(new Event('change'));
    },n);
    const fit=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('fxLab').scrollWidth<=$('fxLab').clientWidth);
    const save=async(id,file)=>{
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]);
      await download.saveAs(path.join(out,file));
    };
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#stormDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_stormlight');
    const initial=await text(),png=await p.evaluate(()=>Array.from(bytes));
    assert.equal(initial,await p.evaluate(()=>stormlightText));
    assert.equal(await p.locator('.bar').count(),4);
    assert.match(await workshop(),/Classic ASCII 0\.19\+/);
    if(out){
      await save('zip','aw_stormlight.zip');
      await p.locator('#workshop summary').click();
      await p.waitForFunction(()=>!$('workshopZip').disabled);
      fs.writeFileSync(path.join(out,'fx-storm-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
      await save('workshopZip','aw_stormlight-workshop.zip');
      await p.locator('#workshop summary').click();
    }
    await range('fxTick',5);await capture('storm');
    const base=await scene();
    await p.check('#fxSolo');assert.notEqual(await scene(),base);
    await p.uncheck('#fxSolo');assert.equal(await scene(),base);
    await p.click('#fxNext');assert.equal(await p.inputValue('#fxTick'),'6');
    assert.notEqual(await scene(),base);
    await p.click('#fxBack');assert.equal(await scene(),base);
    await p.click('#fxCompare');assert.notEqual(await scene(),base);await p.click('#fxCompare');
    await p.locator('.pick').nth(2).click();
    assert.equal(await p.inputValue('#fxReach'),'2');
    await range('fxReach',3);assert.match(await text(),/track:3,delay:2,style:ring,count:8,life:12,reach:3/);
    assert.notEqual(await scene(),base);
    await p.click('#fxUndo');assert.equal(await text(),initial);
    await p.evaluate(()=>$('fxTracks').scrollIntoView({block:'center'}));
    const bar=await p.locator('.bar').nth(2).boundingBox();
    const unit=(await p.locator('.bars').first().boundingBox()).width/16;
    await p.mouse.move(bar.x+10,bar.y+10);await p.mouse.down();
    await p.mouse.move(bar.x+10+2*unit,bar.y+10,{steps:8});await p.mouse.up();
    assert.match(await text(),/track:3,delay:4,style:ring/);
    await p.click('#fxUndo');assert.equal(await text(),initial);
    await p.click('#fxRemove');assert.equal(await p.locator('.bar').count(),3);
    await p.click('#fxDuplicate');assert.equal(await p.locator('.bar').count(),4);
    await p.click('#fxUndo');await p.click('#fxUndo');assert.equal(await text(),initial);
    await p.locator('.pick').first().click();
    await range('fxRadius',4);assert.match(await text(),/radius:4/);
    await p.click('#fxUndo');assert.equal(await text(),initial);
    const pickRule=rx=>choose('fxBrowse',initial.split('\n').find(l=>rx.test(l)).split(' = ')[0]);
    await pickRule(/flow:Dragonfire.*front:edge/);
    await range('fxTick',4);await capture('front');
    await choose('fxFront','new');assert.match(await text(),/Dragonfire.*front:new/);
    await p.click('#fxUndo');assert.equal(await text(),initial);
    await pickRule(/kind:rain/);assert.ok(await p.isVisible('#fxWeather'));
    const rain=await scene();
    await range('fxTick',3);assert.notEqual(await scene(),rain);
    await capture('rain');
    await choose('fxKind','snow');
    assert.equal(await p.inputValue('#fxWind'),'-1');
    await range('fxTick',3);await capture('snow');
    await choose('fxWind','2');await range('fxDensity',20);
    assert.match(await text(),/kind:snow,density:20,wind:2/);
    await range('fxDelay',10);
    assert.match(await text(),/kind:snow.*life:6.*delay:10/);
    await p.click('#fxNew');assert.equal(await p.locator('.bar').count(),2);
    await p.click('#fxRecipe');assert.equal(await p.locator('.bar').count(),2);
    await restore(initial);assert.equal(await text(),initial);
    for(const width of [1024,720,390,320]){
      await p.setViewportSize({width,height:960});assert.ok(await fit(),'layout '+width);
      if(width===390)await capture('storm-narrow');
    }
    await p.setViewportSize({width:1392,height:1100});
    assert.equal(await load('effect[flow:Fire,style:still,life:4]=0'),1);
    assert.ok(!await p.isChecked('#fxHold'));
    await range('fxLife',1);assert.match(await text(),/life:1\]/);
    await p.check('#fxHold');assert.equal(await text(),head+'\neffect[flow:Fire] = 0\n');
    await p.uncheck('#fxHold');assert.match(await text(),/life:1\]/);
    assert.match(await workshop(),/Classic ASCII 0\.19\+/);
    await p.click('#fxRecipe');
    assert.equal(await p.locator('.bar').count(),3);
    await p.click('#fxNew');assert.equal(await p.locator('.bar').count(),4);
    assert.ok(await p.isDisabled('#fxDuplicate'));
    const saved=await text();await restore(saved);assert.equal(await text(),saved);
    for(const invalid of [
      'effect[flow:Fire,style:still,life:17]','effect[flow:Fire,style:glow,radius:5]','effect[flow:Fire,radius:2]',
      'effect[flow:Fire,style:glow,count:2]','effect[flow:Steam,front:edge]','effect[spell:TEST,front:new]',
      'effect[flow:Fire,track:0]','effect[flow:Fire,track:5]','effect[flow:Fire,style:ring,reach:0]',
      'effect[flow:Fire,style:ring,reach:4]','effect[flow:Fire,style:ring,delay:15,life:2]','effect[flow:Fire,life:16,delay:1]',
      'effect[event:shot]=0\neffect[event:shot,track:1]','weather[kind:rain,density:101]','weather[kind:rain,wind:-3]',
      'weather[kind:sleet]','weather[kind:rain,life:1]','weather[kind:rain,alpha:0]','weather[kind:snow,delay:14,life:3]',
      'weather[kind:snow,track:1]=0\nweather[kind:snow,track:1,wind:1]','weather[kind:rain,style:glow]'
    ]){
      await assert.rejects(load(invalid+'=0'),invalid);assert.equal(await text(),saved);
    }
    const key='effect[spell:'+'A'.repeat(48)+',track:3,delay:1,style:burst,count:6,life:13,reach:2,alpha:125]';
    assert.equal(await load(key+'=0,1@3'),1);assert.match(await text(),/0,1@3/);
    assert.deepEqual(await p.evaluate(()=>Array.from(bytes)),png);
    // A loose PNG and one click should suffice for a layered effect.
    const sprite=await p.evaluate(async()=>{
      const c=canvasOf(8,12);copyTile(c.getContext('2d'),1,0,0,8,12);
      return Array.from(new Uint8Array(await (await toPng(c)).arrayBuffer()));
    });
    await p.reload();
    await p.locator('#file').setInputFiles({name:'snowflake.png',mimeType:'image/png',buffer:Buffer.from(sprite)});
    await p.waitForFunction(()=>!!bytes);
    await p.click('#fxOpen');
    if(await p.isVisible('#fxSingle'))await p.click('#fxSingle');
    await p.waitForFunction(()=>geometry?.count===1);
    await p.click('#fxRecipe');
    assert.equal(await p.locator('.bar').count(),3);
    assert.equal((await text()).match(/ = 0\n/g).length,3);
    await p.click('#fxUndo');assert.equal(await text(),undefined);
    await p.click('#fxOpenWeather');await p.click('#fxRecipe');
    assert.equal(await p.locator('.bar').count(),2);
    assert.equal((await text()).match(/weather\[kind:rain/g).length,2);
    await restore(await text());assert.equal(await p.locator('.bar').count(),2);
    assert.deepEqual(errors,[]);
    console.log('PASS Stormlight | 4 tracks, 16 ticks, draggable offsets, duplicate and undo, fire fronts, cross-cell particles, glow, rain/snow, narrow layouts, rollback and Workshop');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
