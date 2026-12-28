// AW Classic ASCII 0.22. Generated views are local simulations, never gameplay evidence.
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
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-ecoscape'+name+'.png')});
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
    await p.click('#ecoMaker summary');
    await capture('ecoMaker','');
    const asURL=()=>p.evaluate(()=>$('ecoMap').toDataURL());
    const fits=id=>p.evaluate(id=>document.documentElement.scrollWidth<=innerWidth&&$(id).scrollWidth<=$(id).clientWidth+1,id);
    const open=k=>p.evaluate(key=>selectRule(key),k);
    const img=await asURL();
    const packs=[],sheets=new Set(),renders=new Set();
    const input=(name,buffer)=>({name,buffer,mimeType:'application/zip'});
    for(const name of ['birch','fjord','sunset','lotus']){
      await p.click('#eco_'+name);
      assert.equal(await p.inputValue('#ecoId'),'my_'+name);
      const id=name==='birch'?'my_birch':'aw_ecoscape_'+name;
      await p.fill('#ecoId',id);
      packs.push(input(name+'.zip',await save('ecoZip',name==='birch'?null:id+'.zip')));
      await p.fill('#ecoId','my_'+name);
      const sheet=await save('ecoSheet');
      assert.equal(sheet.readUInt32BE(16),48);
      assert.equal(sheet.readUInt32BE(20),36);
      sheets.add(sheet.toString('base64'));
      renders.add(await asURL());
    }
    assert.equal(sheets.size,4);
    assert.equal(renders.size,4);
    assert.equal(await text(),undefined);
    await p.click('#eco_birch');
    assert.equal(await asURL(),img);
    await range('ecoTime',12);
    assert.notEqual(await asURL(),img);
    await range('ecoYear',720);
    assert.match(await p.textContent('#ecoSeason'),/冬色.*春色/);
    const winter=await asURL();
    await range('ecoYear',840);
    assert.notEqual(await asURL(),winter);
    assert.match(await p.textContent('#ecoSeason'),/50%/);
    await p.click('#ecoPlay');
    await p.waitForFunction(()=>Number($('ecoTime').value)!==12);
    await p.click('#ecoPlay');
    await range('ecoTime',24);await range('ecoYear',0);
    await p.locator('#ecoDeep').evaluate(el=>{el.value='#b23131';el.dispatchEvent(new Event('input'))});
    assert.notEqual(await asURL(),img);
    await p.click('#ecoReset');
    assert.equal(await asURL(),img);
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits('ecoMaker'),'generator '+width);
      if(width===390)await capture('ecoMaker','-narrow');
    }
    await p.fill('#ecoId','../unsafe');await p.click('#ecoZip');
    assert.match(await p.textContent('#ecoInfo'),/图包 ID/);
    await p.fill('#ecoId','custom_eco');
    await p.click('#eco_fjord');
    assert.equal(await p.inputValue('#ecoId'),'custom_eco');
    await p.click('#ecoUse');
    await p.waitForFunction(()=>manifest?.id==='custom_eco');
    assert.equal(await text(),await p.evaluate(()=>ecoText.replace('aw_ecoscape','custom_eco').replace('name = Ecoscape','name = Ecoscape fjord')));
    assert.ok(await p.isDisabled('#ecoUse'));
    await p.reload();
    await p.click('#ecoDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_ecoscape');
    const initial=await text();
    assert.equal(initial,await p.evaluate(()=>ecoText));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.22\+/);
    const normal=await save('zip','aw_ecoscape.zip');
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    if(out)fs.writeFileSync(path.join(out,'fx-ecoscape-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
    const workshop=await save('workshopZip','aw_ecoscape-workshop.zip');
    await p.locator('#workshop summary').click();
    assert.equal(await restore(initial),12);
    assert.equal(await text(),initial);
    await open('optics[kind:reflection]');await capture('brookLab','-panel');
    assert.ok(await p.isDisabled('#ecoUse'));
    for(const [key,opacity] of Object.entries({
      'optics[kind:reflection]':158,'optics[kind:refraction]':130,'wake[kind:ripple]':160,'wake[kind:wade]':176,
      'wake[kind:splash]':220,'climate[kind:thaw]':200,'climate[kind:spring]':38,'climate[kind:winter]':38,
    })){
      await open(key);
      assert.match(await p.textContent('#brookLabel'),/生态/);
      assert.equal(await p.inputValue('#brookAlpha'),String(opacity),key);
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');
      assert.equal(await text(),initial);
    }
    for(const bad of ['wake[kind:splash,alpha:0]','wake[kind:splash,alpha:256]','wake[kind:wind]',
                    'wake[kind:ripple,kind:wade]','climate[kind:reflection]','climate[kind:thaw,mask:4]',
                    'climate[kind:fall]','optics[kind:reflection,alpha:04]','optics[kind:reflection,dir:n]']){
      await assert.rejects(restore(initial.replace('wake[kind:splash]',bad)),bad);
    }
    await assert.rejects(restore(initial.replace('format = 10','format = 9')));
    await assert.rejects(restore(initial+'wake[alpha:7,kind:wade] = 1\n'));
    await assert.rejects(restore(initial.replace('= 17','= 18')));
    assert.equal(await text(),initial);
    await restore('format = 10\nid = light\ntile = 8x12\nwake[kind:wade] = 7\n');
    await open('wake[kind:wade]');assert.equal(await p.locator('#brookBind option').count(),10);
    await choose('brookBind','climate[kind:thaw]');
    await p.fill('#index','12');await p.click('#brookApply');
    assert.match(await text(),/climate\[kind:thaw\] = 12/);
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
    assert.match(logs,/有 12 条相同条件/);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor22 offline: 4 ecosystem presets, 18 cells / 12 rules, season and wake preview, import, setup, undo, Workshop, narrow browsers and ZIP diagnostics');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,650));process.exitCode=1});
