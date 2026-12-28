// Exercise mixing and rig suggestions through the offline editor controls.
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
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack.slice(0,700))});
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    p.setDefaultTimeout(8500);
    const shot=async(name,id='mixLab')=>{
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'motion-'+name+'.png')});
    };
    const text=()=>p.evaluate(()=>manifest.text);
    const head='format = 10\nid = study\ntile = 16\n';
    const restore=s=>p.evaluate(s=>restoreProject(s),s);
    const load=body=>restore(head+body+'\n');
    const art=id=>p.evaluate(id=>$(id).toDataURL(),id);
    const seek=(id,n)=>p.locator('#'+id).evaluate((el,n)=>{el.value=n;el.dispatchEvent(new Event('input'))},n);
    const fit=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('mixLab').scrollWidth<=$('mixLab').clientWidth);
    const options=(a,b)=>Promise.resolve().then(()=>p.selectOption('#mixA',a)).then(()=>p.selectOption('#mixB',b));
    const drop=async data=>{
      const old=await p.locator('#clipList option').count();
      await p.locator('#clipFile').setInputFiles({name:'aw-motion.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(data))});
      await p.waitForFunction(n=>$('clipList').length>n,old);
    };
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#harborDemo');await p.waitForFunction(()=>manifest?.id==='aw_harborwatch');
    const original=await text(),png=await p.evaluate(()=>Array.from(bytes));
    await p.click('#mixLab summary');
    await p.waitForFunction(()=>$('mixSummary').textContent.length);
    assert.match(await p.textContent('#mixSummary'),/混合预览/);
    await seek('mixWeight',0);
    assert.ok(await p.isDisabled('#mixApply'));
    await seek('mixSeek',5);
    assert.equal(await art('mixBefore'),await art('mixResult'));
    await seek('mixWeight',100);await seek('mixSeek',5);
    assert.equal(await art('mixAfter'),await art('mixResult'));
    await seek('mixWeight',35);await seek('mixSeek',9);
    assert.notEqual(await art('mixBefore'),await art('mixResult'));
    assert.notEqual(await art('mixAfter'),await art('mixResult'));
    const expected=await art('mixResult');
    await shot('mix');
    await p.setViewportSize({width:390,height:900});
    assert.ok(await fit());await shot('mix-narrow');
    await p.setViewportSize({width:1392,height:1050});
    await p.click('#mixPlay');await p.waitForFunction(()=>$('mixSeek').valueAsNumber>=12);await p.click('#mixPlay');
    assert.equal(await text(),original);
    await seek('mixSeek',9);
    await p.click('#mixApply');
    const result=await text();
    assert.notEqual(result,original);
    assert.match(result,/part:weapon,parent:hands,play:once,pivot:15x9,trail:3/);
    assert.equal(await art('mixResult'),expected);
    assert.ok(await p.isDisabled('#mixApply'));
    await seek('tlScrub',9);assert.equal(await art('tlCanvas'),expected);
    await p.click('#mixSave');
    const saved=await p.evaluate(()=>JSON.parse(localStorage.getItem('anvilweave.motion.v1'))[0].layers[0]);
    assert.deepEqual(saved.keys,await p.evaluate(()=>rules.get($('tlTrack').value).keys));
    await p.click('#clipShelf summary');await p.click('#clipRemove');await p.click('#clipShelf summary');
    await p.click('#mixUndo');assert.equal(await text(),original);
    await restore(result);assert.equal(await text(),result);
    await restore(original);
    // Blend a multi-track favorite and a built-in without touching the art.
    await p.click('#clipShelf summary');
    await p.fill('#clipName','守卫');await p.selectOption('#clipScope','actor');await p.click('#clipSave');
    await options('saved0','strike');await p.click('#mixSave');
    const [file]=await Promise.all([p.waitForEvent('download'),p.click('#clipExport')]);
    const sample=JSON.parse(fs.readFileSync(await file.path(),'utf8'));
    assert.equal(sample.scope,'actor');assert.equal(sample.layers.length,5);
    assert.equal(sample.format,'aw-motion');assert.equal(sample.version,1);
    assert.doesNotMatch(JSON.stringify(sample),/tile|data:image|ITEM_WEAPON|AXEMAN|DWARF/);
    if(out)await file.saveAs(path.join(out,'aw-motion-mix.json'));
    await options('saved0','saved1');
    await p.click('#mixApply');assert.notEqual(await text(),original);
    await p.click('#mixUndo');assert.equal(await text(),original);
    await drop(sample);
    assert.match(await p.textContent('#mixA'),/混合动作 2/);
    // Blend across the angle seam without an unintended 340 degree sweep.
    const clip=angle=>({name:'角度 '+angle,format:'aw-motion',version:1,scope:'layer',
      layers:[{part:'weapon',play:'',keys:[{angle,ticks:8,x:1,y:-2,scale:110}]}]});
    await load('creature[part:face]=2,3,4@3');
    await drop(clip(-170));await drop(clip(170));
    await options('saved3','saved4');await seek('mixWeight',50);await p.click('#mixApply');
    const actor=await p.evaluate(()=>rules.get($('tlTrack').value));
    assert.deepEqual(actor.frames,[2,3,4]);
    assert.ok(actor.keys.every(k=>Math.abs(k.angle)===180&&k.x===1&&k.y===-2&&k.scale===110));
    await p.click('#mixUndo');
    const old=await text();
    const huge=clip(37);
    huge.layers[0].keys=Array(32).fill({ticks:1200,x:-16,y:-16,angle:180,scale:200});
    await drop(huge);await options('saved5','current');await seek('mixWeight',0);
    assert.ok(await p.isDisabled('#mixApply'));
    assert.equal(await text(),old);
    // Derive the same character's joints from the original layered drawings.
    const unbound=original.replaceAll(/,parent:[a-z]+|,pivot:\d+x\d+/g,'');
    await restore(unbound);await p.click('#bindMode');
    const boxes=p.locator('#bindRows input:enabled');
    assert.equal(await boxes.count(),4);
    assert.match(await p.textContent('#bindRows'),/手持 → 手套/);
    assert.match(await p.textContent('#bindRows'),/估计/);
    await seek('mixSeek',6);
    await shot('bind');
    await boxes.first().uncheck();
    assert.match(await p.textContent('#mixSummary'),/3 \/ 4/);
    assert.equal(await text(),unbound);
    await p.click('#mixApply');
    const bound=await text();
    assert.equal(bound.match(/parent:/g).length,3);
    assert.match(bound,/part:weapon,parent:hands/);
    assert.doesNotMatch(bound,/BIRD_DUCK.*parent:/);
    await p.click('#mixUndo');assert.equal(await text(),unbound);
    await p.setViewportSize({width:390,height:900});
    assert.ok(await fit());await p.setViewportSize({width:1392,height:1050});
    await load('creature[part:body]=1\ncreature[part:face,pivot:3x4]=2\ncreature[part:hands,parent:body,pivot:6x1]=3\ncreature[part:weapon,hand:right]=4');
    await p.selectOption('#tlTrack','creature[part:weapon,hand:right]');
    await p.click('#mixApply');
    assert.match(await text(),/part:face,parent:body,pivot:3x4/);
    assert.match(await text(),/part:hands,parent:body,pivot:6x1/);
    assert.match(await text(),/part:weapon,parent:hands.*hand:right/);
    assert.ok(await p.isDisabled('#mixApply'));
    await load('creature[role:mount,part:body]=0\ncreature[role:rider,part:weapon]=3');
    assert.ok(await p.isDisabled('#mixApply'));
    // Authoring and import use the same format 10 selectors.
    const actions=[
      'creature[duel:target,phase:strike,impact:block,part:body]=0',
      'citizen[duel:mutual,facing:w,part:hands]=1',
      'creature[impact:wound]=3,5@2','creature[duel:crowded]=7',
      'projectile=0','projectile[item:AMMO,ammo:ITEM_AMMO_BOLTS,dir:e,trail:2]=1',
      'projectile[dir:auto]=2,3@4','projectile[item:BOULDER]=5|6'
    ].join('\n');
    await load(actions);
    const battle=await text();
    for(const selector of ['creature[duel:attack]','citizen[part:face,impact:wound]','projectile']){
      await load(selector+'=0');
      assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.17\+/);
    }
    await restore(battle);
    assert.match(battle,/format = 10/);assert.match(battle,/dir:auto/);
    await restore(battle);assert.equal(await text(),battle);
    for(const bad of ['projectile[dir:idle]=1','projectile[dir:n,dir:e]=1','projectile[unknown:a]=1','projectile[item:AMMO,trail:5]=1',
        'projectile[item:BOULDER,ammo:ITEM_AMMO_BOLTS]=1','projectile=1\nprojectile[trail:1]=2','projectile[ammo:ITEM_AMMO_BOLTS]=1\nprojectile[item:AMMO,ammo:ITEM_AMMO_BOLTS]=2',
        'creature[duel:other]=0','creature[impact:other]=1','creature[pose:dead,impact:wound]=2','layer=32727\nprojectile=1']){
      await assert.rejects(load(bad));assert.equal(await text(),battle);
    }
    for(const rule of ['projectile=2','citizen[impact:wound]=1','creature[duel:target]=3'])await assert.rejects(restore(head.replace('10','9')+rule));
    await p.selectOption('#selector','projectile');
    await p.fill('#shotKind','ammo');await p.fill('#shotAmmo','item_ammo_bolts');
    await p.selectOption('#shotDir','auto');await p.selectOption('#shotTrail','3');
    assert.equal(await p.textContent('#ruleKey'),'projectile[item:AMMO,ammo:ITEM_AMMO_BOLTS,dir:auto,trail:3]');
    await p.fill('#index','4');await p.click('#assign');
    assert.match(await text(),/projectile\[item:AMMO,ammo:ITEM_AMMO_BOLTS,dir:auto,trail:3\] = 4/);
    assert.ok(await p.isVisible('#shotDial'));
    await p.selectOption('#selector','creature');
    await p.evaluate(()=>$('poseEditor').open=true);
    await p.selectOption('#actorDuel','mutual');await p.selectOption('#actorImpact','parry');
    await p.fill('#index','5');await p.click('#assign');
    assert.match(await text(),/duel:mutual,impact:parry/);
    assert.deepEqual(await p.evaluate(()=>Array.from(bytes)),png);assert.deepEqual(errors,[]);
    // A single transparent arrow pointing east is enough for auto rotation.
    await p.reload();
    await p.click('#skyboltDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_skybolt');
    assert.match(await text(),/projectile\[item:AMMO,dir:auto,trail:3\] = 0/);
    assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.17\+/);
    await shot('shot','shotControls');
    assert.equal(await p.evaluate(()=>new Set(Array.from($('shotDial').querySelectorAll('canvas'),c=>c.toDataURL())).size),8);
    if(out){
      const [zip]=await Promise.all([p.waitForEvent('download'),p.click('#zip')]);
      await zip.saveAs(path.join(out,'aw_skybolt.zip'));
      await p.locator('#workshop summary').click();
      const [work]=await Promise.all([p.waitForEvent('download'),p.click('#workshopZip')]);
      await work.saveAs(path.join(out,'aw_skybolt-workshop.zip'));
    }
    assert.deepEqual(errors,[]);
    console.log('PASS format 10 visual mixer | source previews, weighted short arcs, saved combinations, reusable clips, assisted rig, pivots, undo, narrow layout, duel/impact and projectile rules');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.message.slice(0,400));console.error(e.stack.split('\n').filter(s=>s.includes('editor12.cjs')).slice(-2));process.exitCode=1});
