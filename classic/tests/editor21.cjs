// AW Classic ASCII 0.21. Generated views are local simulations, never gameplay evidence.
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
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-brooklight'+name+'.png')});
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
    await p.click('#brookDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_brooklight');
    const initial=await text(),png=await p.evaluate(()=>Array.from(bytes));
    assert.equal(initial,await p.evaluate(()=>brookText));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.21\+/);
    const brook=await save('zip','aw_brooklight.zip');
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    if(out)fs.writeFileSync(path.join(out,'fx-brooklight-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
    const workshop=await save('workshopZip','aw_brooklight-workshop.zip');
    await p.locator('#workshop summary').click();
    assert.equal(await restore(initial),35);assert.equal(await text(),initial);
    await p.click('#brookMaker summary');
    await capture('brookMaker','');
    const open=k=>p.evaluate(key=>selectRule(key),k);
    const fits=id=>p.evaluate(id=>document.documentElement.scrollWidth<=innerWidth&&$(id).scrollWidth<=$(id).clientWidth+1,id);
    const preview=()=>p.evaluate(()=>$('brookMap').toDataURL());
    const bar=await preview();
    await range('brookTime',4);
    assert.notEqual(await preview(),bar);
    await p.click('#brookMap',{position:{x:160,y:40}});
    assert.match(await p.textContent('#brookInspect'),/水格.*落水/);
    await p.locator('#brookSea').evaluate(el=>{el.value='#ff483b';el.dispatchEvent(new Event('input'))});
    await range('brookTime',2);
    assert.notEqual(await preview(),bar);
    for(const width of [320,390,720,920,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits('brookMaker'),'generator '+width);
      if(width===390)await capture('brookMaker','-narrow');
    }
    await p.click('#brookReset');
    assert.ok(await p.isDisabled('#brookUse'));
    await p.fill('#brookId','../unsafe');
    await p.click('#brookZip');
    assert.match(await p.textContent('#brookInfo'),/图包 ID/);
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    await p.setInputFiles('#brookFile',input('bad.png',Buffer.from('invalid'),'image/png'));
    await p.waitForFunction(()=>$('brookInfo').textContent.includes('PNG 文件头'));
    const water=await p.evaluate(async()=>{
      const c=canvasOf(8,12),g=c.getContext('2d');
      g.fillStyle='#353572';g.fillRect(0,0,8,12);
      g.fillStyle='#9494d0';g.fillRect(1,4,6,2);
      return [...new Uint8Array(await (await toPng(c)).arrayBuffer())];
    });
    await p.setInputFiles('#brookFile',input('water.png',Buffer.from(water),'image/png'));
    await p.waitForFunction(()=>$('brookInfo').textContent.includes('底纹已缩放'));
    assert.equal(await p.inputValue('#brookDeep'),'#353572');
    await p.fill('#brookId','my_brook');
    const own=await save('brookZip');
    const custom=await save('brookSheet');
    assert.notDeepEqual(custom,Buffer.from(png));
    assert.equal(initial,await text());
    assert.deepEqual(await p.evaluate(()=>Array.from(bytes)),png);
    await p.click('#brookMaker summary');
    await open('river[kind:current,dir:n]');
    await capture('brookLab','-panel');
    assert.equal(await p.locator('#brookBind option').count(),31);
    await choose('brookBind','river[kind:bank,mask:15]');
    await range('brookAlpha',71);
    assert.match(await text(),/river\[kind:bank,mask:15,alpha:71\] = 33/);
    await p.click('#brookUndo');
    assert.equal(await text(),initial);
    await choose('brookBind','contact[kind:shade]');
    assert.equal(await p.inputValue('#selector'),'contact');
    await range('brookAlpha',60);
    assert.match(await text(),/contact\[kind:shade,alpha:60\] = 44/);
    await p.click('#brookUndo');
    assert.equal(await text(),initial);
    const key=type=>initial.split('\n').find(k=>k.startsWith(type+'[')).split(' = ')[0];
    await open(key('weather'));
    assert.equal(await p.inputValue('#fxWind'),'auto');
    await choose('fxWind','-1');
    assert.match(await text(),/weather\[kind:rain,density:3,wind:-1/);
    await p.click('#fxUndo');
    await open(key('smoke'));
    assert.equal(await p.isChecked('#envFollow'),true);
    assert.equal(await p.isDisabled('#envWind'),true);
    await p.uncheck('#envFollow');
    assert.match(await text(),/smoke\[kind:Smoke,count:3,life:8,wind:0/);
    await p.click('#envUndo');
    await open(key('effect'));
    assert.equal(await p.isChecked('#fxWalls'),true);
    await p.uncheck('#fxWalls');
    assert.doesNotMatch(await text(),/occlude:/);
    await p.click('#fxUndo');
    assert.equal(await text(),initial);
    for(const bad of ['dir:nn','dir:auto','mask:0','mask:16','height:0','height:5','height:01','dir:s,dir:n','mask:2,alpha:256']){
      const kind=bad.startsWith('dir')?'current':bad.startsWith('mask')?'bank':'drop';
      await assert.rejects(restore(initial+'river[kind:'+kind+','+bad+'] = 2\n'));
    }
    for(const bad of ['contact[kind:fire]','contact[kind:steam,alpha:1]','effect[flow:Fire,occlude:walls]',
                      'effect[flow:Fire,style:glow,occlude:fluid]','weather[kind:snow,wind:halt]','smoke[kind:Mist,wind:8]']){
      await assert.rejects(restore(initial+bad+' = 0\n'));
    }
    await assert.rejects(restore(initial.replace('format = 10','format = 9')));
    assert.equal(await text(),initial);
    await restore('format = 10\nid = shore\ntile = 8x12\nriver[kind:bank,mask:1] = 1\n');
    await choose('brookBind','river[kind:bank,mask:3]');
    await p.fill('#index','7');
    await p.click('#brookApply');
    assert.match(await text(),/river\[kind:bank,mask:3\] = 7/);
    await restore(initial);
    const packageOf=async(rows)=>Buffer.from(await p.evaluate(async rows=>[...new Uint8Array(await archive(rows.map(([path,body])=>[path,body===null?bytes:encode(body)])).arrayBuffer())],rows));
    const make=text=>packageOf([['aw_brooklight/tiles.png',null],['aw_brooklight/aw-ascii.txt',text]]);
    const legacy=await packageOf([['legacy/tiles.png',null],['legacy/aw-ascii.txt','format = 1\nid = legacy\ntile = 8x12\nfloor = 0\n']]);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    const zipped=await p.evaluate(async()=>{
      const data=await archive([['old/tiles.png',bytes],['old/aw-ascii.txt',encode('format = 1\nid = old\ntile = 8x12\nfloor = 0\n')]]);
      const bytesIn=new Uint8Array(await data.arrayBuffer()),view=new DataView(bytesIn.buffer);
      // Deflate only the first member of this small ZIP, leaving its CRC intact.
      const start=30+view.getUint16(26,true),end=start+view.getUint32(18,true);
      const compressed=new Uint8Array(await new Response(new Blob([bytesIn.slice(start,end)]).stream().pipeThrough(new CompressionStream('deflate-raw'))).arrayBuffer());
      const central=view.getUint32(bytesIn.length-6,true);
      const delta=compressed.length-(end-start);
      view.setUint16(8,8,true);view.setUint32(18,compressed.length,true);
      view.setUint16(central+10,8,true);view.setUint32(central+20,compressed.length,true);
      view.setUint32(central+46+view.getUint16(central+28,true)+42,end+delta,true);
      view.setUint32(bytesIn.length-6,central+delta,true);
      return [...bytesIn.slice(0,start),...compressed,...bytesIn.slice(end)];
    });
    assert.match(await check([input('普通包.zip',brook),input('deflate.zip',Buffer.from(zipped))]),/通过 2 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('工坊版.zip',workshop)]),/通过 1/);
    const overflow=await make(initial.replace(' = 47\n',' = 48\n'));
    const duplicate=await make(initial+'contact[kind:steam,alpha:50] = 1\n');
    assert.match(await check([input('aw_brooklight.zip',brook),input('aw_brooklight-workshop.zip',workshop),input('my_brook.zip',own),input('legacy.zip',legacy),input('wrong-index.zip',overflow)]),/通过 1 · 提醒 3 · 待修复 1/);
    assert.match(await p.textContent('#packChecks'),/图包 ID 重复/);
    assert.match(await p.textContent('#packChecks'),/35 条相同条件/);
    await capture('packDoctor','-batch');
    const log=(await save('checkExport')).toString();
    assert.match(log,/wrong-index\.zip/);
    assert.match(log,/图集/);
    await p.setViewportSize({width:390,height:1000});
    assert.ok(await fits('packDoctor'));
    await p.setViewportSize({width:1392,height:1100});
    const customName=await packageOf([['own/river_v2.png',null],['own/aw-ascii.txt','format = 1\nid = own\nimage = river_v2.png\ntile = 8x12\nfloor = 0\n']]);
    assert.match(await check([input('own.zip',customName)]),/通过 1/);
    const badCRC=Buffer.from(brook);badCRC[100]^=0x55;
    const truncated=await packageOf([['aw_brooklight/tiles.png','no png'],['aw_brooklight/aw-ascii.txt',initial]]);
    const wrongID=await make(initial.replace('id = aw_brooklight','id = invalid'));
    const unsafe=await packageOf([['../tiles.png',null],['aw_brooklight/aw-ascii.txt',initial]]);
    const repeated=await packageOf([['aw_brooklight/tiles.png',null],['aw_brooklight/tiles.png',null]]);
    const missing=await packageOf([['aw_brooklight/tiles.png',null]]);
    const script=await packageOf([['aw_brooklight/script.lua','bad']]);
    const unsafe2=Buffer.from(zipped);
    unsafe2.writeUInt32LE(99999999,22);
    unsafe2.writeUInt32LE(99999999,unsafe2.readUInt32LE(unsafe2.length-6)+24);
    const badWorkshop=await packageOf([['aw_brooklight/tiles.png',null],['aw_brooklight/aw-ascii.txt',initial],['aw_brooklight/info.txt','[ID:other]'],['aw_brooklight/preview.png',null]]);
    const bad=[badCRC,truncated,duplicate,wrongID,unsafe,repeated,missing,script,unsafe2,badWorkshop,Buffer.from('bad')];
    assert.match(await check([...bad.map((buf,i)=>input('bad'+i+'.zip',buf)),input('good.zip',brook)]),/通过 1 · 提醒 0 · 待修复 11/);
    for(const match of [/ZIP 中/,/PNG 文件头/,/条件重复/,/目录名/,/路径/,/重名/,/补齐/,/大小上限/,/info\.txt 的 ID/,/ZIP 结构/])
      assert.match(await p.textContent('#packChecks'),match);
    await p.setInputFiles('#checkFiles',Array.from({length:25},(_,i)=>input('test'+i+'.zip',brook)));
    assert.match(await p.textContent('#checkSummary'),/分批检查/);
    assert.equal(await p.isDisabled('#checkExport'),true);
    await p.click('#checkClear');
    assert.equal(await p.textContent('#checkSummary'),'');
    assert.equal(await text(),initial);
    assert.deepEqual(await p.evaluate(()=>Array.from(bytes)),png);
    await p.reload();
    await p.click('#brookMaker summary');
    await p.fill('#brookId','studio_turn');
    await p.click('#brookUse');
    await p.waitForFunction(()=>manifest?.id==='studio_turn');
    assert.equal(await text(),initial.replace('aw_brooklight','studio_turn'));
    assert.equal(await p.isDisabled('#brookUse'),true);

    assert.deepEqual(errors,[]);
    console.log('PASS editor21 offline: Brooklight 48 cells / 35 rules, new selectors, PNG generator, ordinary + Workshop + Deflate ZIP, batch diagnostics and 11 invalid packages');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});

