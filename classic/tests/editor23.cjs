// AW Classic ASCII 0.23. Generated views are local simulations, never gameplay evidence.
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
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-woodland'+name+'.png')});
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
    await p.click('#woodMaker summary');
    await capture('woodMaker','');
    const asURL=()=>p.evaluate(()=>$('woodMap').toDataURL());
    const fits=id=>p.evaluate(id=>document.documentElement.scrollWidth<=innerWidth&&$(id).scrollWidth<=$(id).clientWidth+1,id);
    const open=k=>p.evaluate(key=>selectRule(key),k);
    // Inspect preview draw calls independently of the synthetic terrain colours.
    const stamps=(tick,opt)=>p.evaluate(([t,params])=>{
      const seen=[],canvas=canvasOf(192,96),ctx=canvas.getContext('2d');
      const rows=new Map(Object.entries(woodKinds).map(([k,[,,alpha,list]])=>[k,{alpha,frames:[Number.parseInt(list)]}]));
      ctx.drawImage=(_,sx,sy,w,h,x,y)=>seen.push([sx/8+sy/12*6,x,y,Math.round(ctx.globalAlpha*255)]);
      woodDraw(canvas,$('woodAtlas'),{w:8,h:12,cols:6,count:24},rows,t,params);
      return seen;
    },[tick,opt]);
    const has=(rows,...args)=>rows.some(row=>args.every((v,i)=>row[i]===v));
    const dawn=await stamps(0,{sun:300}),day=await stamps(0,{sun:600}),eve=await stamps(0,{sun:899});
    assert.ok(has(dawn,4,56,36,104)&&has(dawn,4,48,48,84)&&has(dawn,4,40,60,64));
    assert.ok(has(day,4,64,36,104)&&!has(day,4,64,48));
    assert.ok(has(eve,4,32,36,104)&&has(eve,4,40,48,84)&&has(eve,4,48,60,64));
    assert.ok(!has(await stamps(0,{sun:900}),4));
    assert.ok(has(day,1,66,0)&&has(day,7,65,12)&&has(day,13,64,24));
    assert.ok(has(day,15,64,0)&&!has(day,9));
    const autumn=await stamps(6,{season:'autumn'});
    assert.ok(has(autumn,9,76,18)&&!has(autumn,15));
    const snow=await stamps(0,{snow:2});
    assert.ok(has(snow,5,66,0,110)&&!has(snow,5,58,0));
    assert.ok(has(snow,21)&&!has(snow,15)&&!has(snow,19));
    assert.ok(has(day,19,0,60,200)&&!has(day,18,0,60));
    const recovered=await stamps(12,{});
    assert.ok(!has(recovered,19,0,60)&&has(recovered,18,0,60,160));
    const img=await asURL(),packs=[],sheets=new Set(),renders=new Set();
    const input=(name,buffer)=>({name,buffer,mimeType:'application/zip'});
    const presets=['hazel','pine','maple','plum'];
    for(const name of presets){
      await p.click('#wood_'+name);
      const id=name==='hazel'?'aw_woodland':'aw_woodland_'+name;
      assert.equal(await p.inputValue('#woodId'),id);
      packs.push(input(name+'.zip',await save('woodZip',name==='hazel'?null:id+'.zip')));
      const [png,alpha]=await p.evaluate(()=>{
        const c=$('woodAtlas');
        return [c.toDataURL(),Array.from(new Set(c.getContext('2d').getImageData(0,0,48,48).data.filter((v,i)=>i%4===3))).sort((a,b)=>a-b)];
      });
      assert.deepEqual(alpha,[0,255]);
      sheets.add(png);renders.add(await asURL());
      if(name!=='hazel')await capture('woodMap','-'+name);
    }
    const sheet=await save('woodSheet');
    assert.equal(sheet.readUInt32BE(16),48);
    assert.equal(sheet.readUInt32BE(20),48);
    assert.equal(sheets.size,4);
    assert.equal(renders.size,4);
    assert.equal(await text(),undefined);
    await p.click('#wood_hazel');
    assert.equal(await asURL(),img);
    await range('woodTime',12);
    assert.notEqual(await asURL(),img);
    await p.click('#woodPlay');
    await p.waitForFunction(()=>Number($('woodTime').value)!==12);
    await p.click('#woodPlay');
    await range('woodTime',33);
    await p.locator('#woodLeaf').evaluate(el=>{el.value='#b23131';el.dispatchEvent(new Event('input'))});
    assert.notEqual(await asURL(),img);
    await p.click('#woodReset');
    assert.equal(await asURL(),img);
    for(const [id,values] of Object.entries({woodSeason:['winter','autumn','summer','spring'],woodWind:['0','1','-1','-2','2']})){
      const views=new Set();
      for(const value of values){await choose(id,value);views.add(await asURL())}
      assert.equal(views.size,values.length);
      assert.equal(await asURL(),img);
    }
    await p.uncheck('#woodWalk');assert.notEqual(await asURL(),img);await p.check('#woodWalk');
    assert.equal(await asURL(),img);
    await range('woodSun',600);
    assert.equal(await p.textContent('#woodHour'),'12:00');
    const noon=await asURL();
    await range('woodSun',1000);
    assert.notEqual(await asURL(),noon);
    await capture('woodMap','-night');
    await range('woodSun',805);
    await choose('woodSeason','autumn');await p.click('#wood_maple');
    await capture('woodMaker','-autumn');
    await range('woodSun',435);
    await choose('woodSeason','winter');await p.click('#wood_pine');
    const snows=new Set();
    for(let i=0;i<=4;i++){await range('woodSnow',i);snows.add(await asURL())}
    assert.equal(snows.size,5);
    await capture('woodMaker','-snow');
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits('woodMaker'),'generator '+width);
      if(width===390)await capture('woodMaker','-narrow');
    }
    await p.fill('#woodId','../unsafe');await p.click('#woodZip');
    assert.match(await p.textContent('#woodInfo'),/图包 ID/);
    await p.fill('#woodId','custom_wood');
    await p.click('#wood_plum');
    assert.equal(await p.inputValue('#woodId'),'custom_wood');
    await p.click('#woodUse');
    await p.waitForFunction(()=>manifest?.id==='custom_wood');
    assert.equal(await text(),await p.evaluate(()=>woodText.replace('aw_woodland','custom_wood').replace('name = Woodland','name = Woodland plum')));
    assert.ok(await p.isDisabled('#woodUse'));
    await p.reload();
    await p.click('#woodDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_woodland');
    const initial=await text();
    assert.equal(initial,await p.evaluate(()=>woodText));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.23\+/);
    const normal=await save('zip','aw_woodland.zip');
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    if(out)fs.writeFileSync(path.join(out,'fx-woodland-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
    const workshop=await save('workshopZip','aw_woodland-workshop.zip');
    await p.locator('#workshop summary').click();
    assert.equal(await restore(initial),17);
    assert.equal(await text(),initial);
    await open('grove[kind:trunk]');await capture('brookLab','-panel');
    assert.ok(await p.isDisabled('#woodUse'));
    for(const [key,opacity] of Object.entries({
      'grove[kind:trunk]':255,'grove[kind:center]':255,'grove[kind:leaf]':230,'grove[kind:petal]':238,
      'grove[kind:shadow]':104,'grove[kind:frost]':220,'grove[kind:shrub]':230,
      'meadow[kind:grass]':160,'meadow[kind:step]':200,'meadow[kind:snow]':220,
    })){
      await open(key);
      assert.match(await p.textContent('#brookLabel'),/植被/);
      assert.equal(await p.inputValue('#brookAlpha'),String(opacity),key);
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');
      assert.equal(await text(),initial);
    }
    for(const bad of ['grove[kind:leaf,alpha:0]','grove[kind:leaf,alpha:256]','grove[kind:grass]',
                    'grove[kind:nw,kind:leaf]','meadow[kind:frost]','meadow[kind:step,mask:4]',
                    'meadow[kind:fall]','grove[kind:leaf,alpha:04]','grove[kind:leaf,dir:n]']){
      await assert.rejects(restore(initial.replace('grove[kind:leaf]',bad)),bad);
    }
    await assert.rejects(restore(initial.replace('format = 10','format = 9')));
    await assert.rejects(restore(initial+'grove[alpha:7,kind:petal] = 1\n'));
    await assert.rejects(restore(initial.replace('= 21','= 24')));
    assert.equal(await text(),initial);
    const mixed=initial.replace('= 18\n','= 18|22\n')+'surface[kind:snow] = 1\nwake[kind:wade] = 4\n';
    assert.equal(await restore(mixed),19);
    assert.equal(await text(),mixed);
    await open('meadow[kind:grass]');
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.23\+/);
    await restore('format = 10\nid = light\ntile = 8x12\nmeadow[kind:grass] = 7\n');
    await open('meadow[kind:grass]');assert.equal(await p.locator('#brookBind option').count(),17);
    await choose('brookBind','grove[kind:trunk]');
    await p.fill('#index','13');await p.click('#brookApply');
    assert.match(await text(),/grove\[kind:trunk\] = 13/);
    await restore(await p.evaluate(()=>ecoText));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.22\+/);
    await restore(initial);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    assert.match(await check([input('standard.zip',normal)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('workshop.zip',workshop)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check(packs),/通过 0 · 提醒 4 · 待修复 0/);
    const logs=(await save('checkExport')).toString('utf8');
    assert.match(logs,/有 17 条相同条件/);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor23 offline: 4 woodland themes, 24 cells / 17 rules, wind, seasons, shadows, footprints, snow, import, undo, Workshop, narrow browsers and ZIP diagnostics');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,650));process.exitCode=1});
