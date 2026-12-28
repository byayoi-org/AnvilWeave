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
    const pixel=(x,y)=>p.evaluate(([x,y])=>Array.from($('fxScene').getContext('2d').getImageData(x,y,1,1).data),[x,y]);
    const workshop=()=>p.evaluate(()=>workshopInfo());
    const restore=s=>p.evaluate(s=>restoreProject(s),s);
    const head='format = 10\nid = study\ntile = 16\n';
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
    await p.click('#emberDemo');await p.waitForFunction(()=>manifest?.id==='aw_emberfall');
    const initial=await text(),png=await p.evaluate(()=>Array.from(bytes));
    assert.match(initial,/^format = 10/);
    assert.match(initial,/effect\[flow:Dragonfire,style:rise,count:7,life:12\] = 0/);
    assert.match(await workshop(),/AW Classic ASCII 0\.18\+/);
    assert.equal(await p.textContent('#fxPlay'),'播放');
    assert.equal(await p.locator('#fxBrowse option').count(),9);
    await capture('dragonfire');
    if(out){
      await save('zip','aw_emberfall.zip');
      await p.locator('#workshop summary').click();
      await p.waitForFunction(()=>!$('workshopZip').disabled);
      fs.writeFileSync(path.join(out,'fx-workshop.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
      await save('workshopZip','aw_emberfall-workshop.zip');
      await p.locator('#workshop summary').click();
    }
    const first=await scene();
    await range('fxTick',5);assert.notEqual(await scene(),first);
    await p.click('#fxPlay');
    await p.waitForFunction(()=>$('fxTick').valueAsNumber!==5);
    await p.click('#fxPlay');
    await choose('fxSource','spell');
    assert.equal(await p.inputValue('#fxCode'),"map.emitEffect(client,'EMBER_HALO',x,y,z)");
    await range('fxTick',2);await capture('spell');
    const halo=await scene();
    await p.click('[data-fx=burst]');
    await range('fxCount',8);await range('fxLife',16);
    assert.notEqual(await scene(),halo);
    assert.match(await text(),/effect\[spell:EMBER_HALO,style:burst,count:8,life:16\] = 1/);
    assert.equal((await text()).match(/spell:/g).length,1);
    for(let i=0;i<3;i++)await p.click('#fxUndo');
    assert.equal(await text(),initial);
    await choose('fxSource','event');
    await range('fxTick',1);await capture('burst');
    await p.click('[data-fx=still]');
    assert.match(await text(),/effect\[event:wound\] = 2/);
    assert.ok(await p.isHidden('#fxSliders'));
    await p.click('#fxUndo');
    await choose('fxBrowse','light[zone:outside,time:night,alpha:82]');
    const dwarf=await pixel(94,40),wall=await pixel(14,14);
    await capture('light');
    await p.click('#fxCompare');assert.notDeepEqual(await pixel(14,14),wall);
    await p.click('#fxCompare');assert.deepEqual(await pixel(14,14),wall);
    await range('fxAlpha',190);
    assert.deepEqual(await pixel(94,40),dwarf);
    assert.notDeepEqual(await pixel(14,14),wall);
    assert.match(await text(),/light\[zone:outside,time:night,alpha:190\] = 6/);
    await p.click('#fxUndo');
    await choose('fxTime','dusk');await p.fill('#index','7');await p.click('#fxApply');
    assert.match(await text(),/light\[zone:outside,time:dusk,alpha:82\] = 7/);
    await p.click('#fxUndo');
    assert.equal(await text(),initial);
    await choose('fxBrowse','effect[spell:EMBER_HALO,style:ring,count:6,life:12]');
    for(const width of [1024,390,350]){
      await p.setViewportSize({width,height:950});assert.ok(await fit(),'layout '+width);
    }
    await capture('narrow');
    await p.setViewportSize({width:1392,height:1100});
    for(const invalid of ['9BAD','X,Y','','X] = 0','A\n[B']){
      await p.fill('#fxSpell',invalid);
      assert.ok(await p.isDisabled('#fxApply'));
      assert.ok(await p.isHidden('#fxCode'));
      await p.click('#assign');assert.equal(await text(),initial);
    }
    await p.fill('#fxSpell','cold_moon');await p.click('#fxApply');
    assert.match(await text(),/effect\[spell:COLD_MOON,style:ring,count:6,life:12\] = 1/);
    await p.click('#fxUndo');assert.equal(await text(),initial);
    await p.locator('[aria-label^="移除 effect"][aria-label*="wound"]').click();
    assert.doesNotMatch(await text(),/wound/);
    await p.click('#fxUndo');assert.equal(await text(),initial);
    // Bad imports must never replace good bindings or the source atlas.
    for(const bad of ['effect=0','effect[spell:a]=1','effect[spell:0E]=1','effect[spell:'+'A'.repeat(49)+']=1',
      'effect[event:wound,spell:PARA]=1','effect[event:bogus]=1','effect[flow:FireBreath]=1','effect[flow:fire]=1',
      'effect[flow:Fire,count:1]=0','effect[flow:Fire,style:still,life:17]=0','effect[event:parry,style:ring,count:9]=1',
      'effect[spell:STAR,style:rise,life:17]=1','effect[spell:STAR,style:rise,life:1]=1','effect[event:shot,style:fire]=1',
      'effect[event:shot]=0\neffect[event:shot,style:burst]=1','effect[flow:Mist,flow:Mist]=0',
      'light=0','light[zone:other]=1','light[zone:inside,time:late]=0','light[zone:magma,alpha:0]=1','light[zone:lit,alpha:256]=1',
      'light[zone:magma]=1\nlight[alpha:70,zone:magma]=2','light[zone:inside,plane:1]=0',
      'layer=32726\neffect[flow:Mist]=1','layer=32767\nlight[zone:inside]=1\ncitizen=0']){
      await assert.rejects(load(bad),bad);assert.equal(await text(),initial);
    }
    for(const rule of ['effect[event:parry]=0','light[zone:dark]=0'])await assert.rejects(restore(head.replace('10','9')+rule));
    assert.equal(await text(),initial);
    const count=await load('effect[flow:Fire]=0,1@2\nlight[zone:inside]=6|7\neffect[event:attack,style:ring]=2\neffect[spell:ICE]=2\nprojectile=0\ncitizen[impact:wound]=3\nfloor=1');
    assert.equal(count,7);assert.equal(await p.textContent('#ruleKey'),'effect[flow:Fire]');
    assert.equal(await p.locator('#film button').count(),2);
    await p.click('[data-fx=rise]');
    assert.match(await text(),/effect\[flow:Fire,style:rise,count:6,life:12\] = 0,1@2/);
    await p.click('#fxUndo');
    await choose('fxBrowse','effect[event:attack,style:ring]');
    assert.equal(await p.inputValue('#fxCount'),'4');assert.equal(await p.inputValue('#fxLife'),'4');
    await choose('fxBrowse','light[zone:inside]');assert.equal(await p.inputValue('#fxAlpha'),'64');
    const reloaded=await text();await restore(reloaded);assert.equal(await text(),reloaded);
    assert.ok(await p.isDisabled('#fxUndo'));
    await load('light[zone:lit]=7');assert.match(await workshop(),/Classic ASCII 0\.18\+/);
    await load('effect[flow:Fire]=1');assert.match(await workshop(),/Classic ASCII 0\.18\+/);
    await load('projectile=2');assert.match(await workshop(),/Classic ASCII 0\.17\+/);
    assert.ok(await p.isHidden('#fxLab'));
    assert.deepEqual(await p.evaluate(()=>Array.from(bytes)),png);
    // A new project can use a single artist PNG with no scripting.
    const sprite=await p.evaluate(async()=>{
      const c=canvasOf(16,16);copyTile(c.getContext('2d'),0,0,0,16,16);
      return Array.from(new Uint8Array(await (await toPng(c)).arrayBuffer()));
    });
    await p.reload();
    await p.locator('#file').setInputFiles({name:'ember.png',mimeType:'image/png',buffer:Buffer.from(sprite)});
    await p.waitForFunction(()=>geometry?.count===1);
    await p.click('#fxOpen');await p.click('#fxApply');
    assert.match(await text(),/effect\[flow:Dragonfire,style:rise,count:6,life:12\] = 0/);
    await p.click('#fxOpenLight');await p.click('#fxApply');
    assert.match(await text(),/light\[zone:outside,alpha:64\] = 0/);
    await p.click('#fxUndo');await p.click('#fxUndo');
    assert.equal(await text(),undefined);assert.ok(await p.isDisabled('#zip'));
    const uneven=await p.evaluate(async()=>Array.from(new Uint8Array(await (await toPng(canvasOf(14,18))).arrayBuffer())));
    await p.locator('#file').setInputFiles({name:'sprite.png',mimeType:'image/png',buffer:Buffer.from(uneven)});
    await p.click('#fxSingle');await p.click('#fxApply');
    assert.match(await text(),/tile = 14x18/);
    assert.ok(await p.isHidden('#fxSingle'));
    assert.deepEqual(errors,[]);
    console.log('PASS format 10 effects studio | Emberfall, single PNG, playback, particles, combat, spell, light, undo, round trips, validation, narrow layout and Workshop version');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.message.slice(0,550));console.error(e.stack.split('\n').filter(s=>s.includes('editor13.cjs')).slice(-2));process.exitCode=1});

