// AW Classic ASCII 0.24. Generated views are local simulations, never gameplay evidence.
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
    p.on('console',m=>{if(m.type()==='error'){errors.push(m.text());console.error(m.text().slice(0,240))}});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    const capture=async(id,name)=>{
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-orchard'+name+'.png')});
    };
    const text=()=>p.evaluate(()=>manifest?.text);
    const restore=s=>p.evaluate(s=>restoreProject(s),s);
    const choose=(id,value)=>p.selectOption('#'+id,value);
    const range=(id,n)=>p.locator('#'+id).evaluate((el,n)=>{
      el.value=n;el.dispatchEvent(new Event('input'));el.dispatchEvent(new Event('change'));
    },n);
    const save=async(id,file)=>{
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]);
      const buf=fs.readFileSync(await download.path());
      if(out&&file)fs.writeFileSync(path.join(out,file),buf);
      return buf;
    };
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#orchardMaker summary');
    // The details toggle is queued after the click. The clock is written
    // after orchardDraw finishes, so the baseline must be a rendered frame.
    await p.waitForFunction(()=>$('orchardMaker').open&&$('orchardClock').textContent==='42 刻');
    const asURL=()=>p.evaluate(()=>$('orchardMap').toDataURL());
    const fits=id=>p.evaluate(id=>document.documentElement.scrollWidth<=innerWidth&&$(id).scrollWidth<=$(id).clientWidth+1,id);
    const open=k=>p.evaluate(key=>selectRule(key),k);
    const input=(name,buffer)=>({name,buffer,mimeType:'application/zip'});
    const snap=await asURL();
    const generated=await save('orchardZip');
    const sheet=await save('orchardSheet');
    assert.equal(sheet.readUInt32BE(16),96);
    assert.equal(sheet.readUInt32BE(20),336);
    if(out)fs.writeFileSync(path.join(out,'fx-orchard-sheet.png'),sheet);
    const [variants,alphas,count]=await p.evaluate(()=>{
      const s=orchardAtlas(),ctx=s.getContext('2d');
      const glyphs=new Set(),pixels=ctx.getImageData(0,0,s.width,s.height).data;
      for(let y=0;y<9;y++)for(let x=0;x<4;x++){
        glyphs.add(ctx.getImageData(x*24,y*36,24,36).data.join(','));
      }
      return [glyphs.size,Array.from(new Set(pixels.filter((_,i)=>i%4===3))).sort((a,b)=>a-b),
        Array.from({length:7},(_,i)=>ctx.getImageData(i*8,324,8,12).data.some(v=>v)).filter(Boolean).length];
    });
    assert.equal(variants,36);
    assert.deepEqual(alphas,[0,255]);
    assert.equal(count,7);
    await capture('orchardMaker','');
    const stamps=opt=>p.evaluate(params=>{
      const canvas=canvasOf(192,96),ctx=canvas.getContext('2d'),seen=[];
      const geo={w:8,h:12,cols:12,rows:28,count:336};
      const rows=orchardRows(parseConfig(orchardText(),{naturalWidth:96,naturalHeight:336}).next);
      ctx.drawImage=(_,sx,sy,w,h,x,y)=>seen.push([sx/8+sy/12*12,x,y,Math.round(ctx.globalAlpha*255)]);
      orchardDraw(canvas,orchardAtlas(),geo,rows,42,params);
      return seen;
    },opt);
    const autumn=await stamps({});
    const has=(rows,...args)=>rows.some(row=>args.every((v,i)=>row[i]===v));
    assert.ok(has(autumn,42,11,12,255)); // Date palm top left in autumn
    assert.ok(has(autumn,324)&&has(autumn,329)&&has(autumn,326));
    assert.ok(autumn.some(row=>row[3]===160));
    assert.ok(autumn.some(row=>row[3]===60)&&autumn.some(row=>row[3]===96));
    assert.ok(!(await stamps({avoid:false})).some(row=>row[3]===60||row[3]===96));
    assert.ok((await stamps({stage:'sapling'})).every(row=>row[0]===324));
    assert.ok(has(await stamps({stage:'young',season:'winter'}),330));
    assert.ok(has(await stamps({season:'spring'}),325)&&!has(autumn,325));
    for(const [id,values] of Object.entries({
      orchardSeason:['winter','spring','summer','autumn'],orchardDensity:['dense','sparse','mixed'],
      orchardGrowth:['none','bloom','fruit'],orchardStage:['sapling','young','mature','mixed']})){
      const views=new Set();
      for(const value of values){
        await choose(id,value);
        views.add(await asURL());
        if(id==='orchardSeason'&&value!=='autumn')await capture('orchardMap','-'+value);
      }
      assert.equal(views.size,values.length);
      if(id==='orchardGrowth')await choose(id,'auto');
      assert.equal(await asURL(),snap);
    }
    await p.uncheck('#orchardAvoid');assert.notEqual(await asURL(),snap);
    await p.check('#orchardAvoid');assert.equal(await asURL(),snap);
    await p.click('#orchardPlay');
    await p.waitForFunction(()=>Number($('orchardTime').value)!==42);
    await p.click('#orchardPlay');await range('orchardTime',42);
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits('orchardMaker'),'generator '+width);
      if(width===390)await capture('orchardMaker','-narrow');
    }
    await p.click('#orchard_0');
    assert.ok(await p.isDisabled('#orchardRaw'));
    await p.click('#orchard_1');
    await p.locator('#orchardColor2').evaluate(el=>{el.value='#fd0088';el.dispatchEvent(new Event('input'))});
    assert.notEqual(await asURL(),snap);
    await p.click('#orchardReset');
    assert.equal(await asURL(),snap);
    await p.fill('#orchardId','../bad');await p.click('#orchardZip');
    assert.match(await p.textContent('#orchardInfo'),/图包 ID/);
    await p.fill('#orchardId','my_orchard');
    await p.fill('#orchardRaw','TEA');await p.click('#orchardZip');
    assert.match(await p.textContent('#orchardInfo'),/重复/);
    await p.click('#orchard_1');await p.click('#orchardReset');
    await p.click('#orchard_6');await p.click('#orchardReset');
    await p.click('#orchard_8');await p.fill('#orchardRaw','bad:is');
    await p.click('#orchardZip');assert.match(await p.textContent('#orchardInfo'),/植物 ID/);
    await p.fill('#orchardRaw','red_willow');
    const custom=await save('orchardZip');
    assert.notDeepEqual(generated,custom);assert.equal(await text(),undefined);
    await p.click('#orchardUse');
    await p.waitForFunction(()=>manifest?.id==='my_orchard');
    assert.match(await text(),/species:RED_WILLOW/);
    assert.ok(await p.isDisabled('#orchardUse'));
    await p.reload();await p.click('#orchardDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_orchard');
    const initial=await text();
    assert.equal(initial,await p.evaluate(()=>orchardText()));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.24\+/);
    const normal=await save('zip','aw_orchard.zip');
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    if(out)fs.writeFileSync(path.join(out,'fx-orchard-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
    const workshop=await save('workshopZip','aw_orchard-workshop.zip');
    await p.locator('#workshop summary').click();
    assert.equal(await restore(initial),43);
    assert.equal(await text(),initial);
    const palm='orchard[kind:tree,season:spring,species:DATE_PALM]';
    await open(palm);await capture('brookLab','-panel');
    assert.equal(await p.locator('#brookBind option').count(),45);
    assert.ok(await p.locator('[data-mode=animation]').isHidden());
    assert.ok(await p.locator('[data-mode=variant]').isHidden());
    for(const [key,opacity] of Object.entries({
      [palm]:255,'orchard[kind:young,season:spring]':255,'orchard[kind:sapling]':230,
      'orchard[kind:bloom]':255,'orchard[kind:fruit]':255,
    })){
      await open(key);assert.match(await p.textContent('#brookLabel'),/林木/);
      assert.equal(await p.inputValue('#brookAlpha'),String(opacity),key);
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');assert.equal(await text(),initial);
    }
    for(const bad of ['kind:wheat','kind:young,stage:young','kind:fruit,density:sparse','kind:tree,season:fall',
           'kind:tree,stage:sprout','kind:tree,density:void','kind:tree,alpha:256','kind:tree,alpha:00',
           'kind:tree,species:Willow','kind:tree,species:2A','kind:tree,species:','kind:tree,species:'+('A'.repeat(49)),
           'kind:tree,kind:bloom','kind:tree,species:A,species:B','kind:tree,shape:3x3']){
      await assert.rejects(restore(initial.replace(palm,'orchard['+bad+']')),bad);
    }
    await assert.rejects(restore(initial.replace('format = 10','format = 9')));
    await assert.rejects(restore(initial+'orchard[alpha:7,kind:bloom] = 1\n'));
    for(const index of ['10','11','312','334','3|4','3,4@3'])await assert.rejects(restore(initial.replace('= 36\n','= '+index+'\n')));
    assert.equal(await text(),initial);
    const special='orchard[kind:tree,season:summer,species:OAK,stage:young,density:sparse]';
    const mixed=initial+special+' = 3\nmeadow[kind:grass] = 5\n';
    assert.equal(await restore(mixed),45);assert.equal(await text(),mixed);
    await open(special);
    assert.equal(await p.inputValue('#brookBind'),special);
    await p.fill('#index','6');await p.click('#brookApply');
    assert.ok((await text()).includes(special+' = 6'));
    await p.click('#brookUndo');assert.equal(await text(),mixed);
    await restore(await p.evaluate(()=>woodText));await open('grove[kind:n]');
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.23\+/);
    assert.ok(await p.locator('[data-mode=animation]').isVisible());
    await restore(initial);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const [name,data] of [['generated',generated],['standard',normal],['workshop',workshop],['custom',custom]])
      assert.match(await check([input(name+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('generated.zip',normal),input('custom.zip',custom)]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString('utf8'),/有 39 条相同条件/);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor24 offline: 8 species, 36 seasonal trees, 7 overlays, young growth, opacity, density, custom raw, 43 rules, editing, import, undo, Workshop and ZIP diagnostics');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,730));process.exitCode=1});
