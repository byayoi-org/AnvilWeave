// Survey import and pre-generated district ZIPs, entirely offline.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');
(async()=>{
 const b=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
 try{
  const out=process.env.AW_TEST_OUTPUT;
  if(out)fs.mkdirSync(out,{recursive:true});
  const p=await b.newPage({viewport:{width:1392,height:1030},offline:true,acceptDownloads:true,reducedMotion:'reduce'});
  p.setDefaultTimeout(6000);
  const errors=[];
  p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack)});
  p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
  const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#districtMaker';
  const click=k=>p.click('#dd'+k),select=(k,v)=>p.selectOption('#dd'+k,v);
  const fresh=async()=>{
    await p.goto(url);await p.reload();
    await p.waitForFunction(()=>$('districtMaker').open&&$('ddInfo').textContent.includes('8 个朝向'));
  };
  const ui=()=>p.textContent('#ddStatus');
  async function save(id){
    await p.waitForTimeout(155); // Avoid Chromium’s burst-download limit.
    const [d]=await Promise.all([p.waitForEvent('download'),click(id)]).catch(async e=>{console.error(id,await ui());throw e});
    return fs.readFileSync(await d.path());
  }
  function files(zip){
    const items=new Map();
    for(let i=0;zip.readUInt32LE(i)===0x04034b50;){
      assert.equal(zip.readUInt16LE(i+8),0);
      const n=zip.readUInt16LE(i+26),start=i+30+n+zip.readUInt16LE(i+28),end=start+zip.readUInt32LE(i+18);
      items.set(zip.subarray(i+30,i+30+n).toString('utf8'),zip.subarray(start,end));i=end;
    }
    return items;
  }
  function deliver(name,buf){
    if(!out)return;
    const file=path.join(out,name);
    if(fs.existsSync(file))assert.ok(fs.readFileSync(file).equals(buf),'Frozen output differs: '+name);
    else fs.writeFileSync(file,buf);
  }
  const shot=async n=>{if(out)await p.locator('#districtMaker').screenshot({path:path.join(out,'fx-district'+n+'.png')})};
  const capture=()=>p.evaluate(()=>$('ddView').toDataURL());
  const file=buffer=>({name:'aw-layout.json',buffer,mimeType:'application/json'});
  async function restore(buffer){
    await p.setInputFiles('#ddFile',file(buffer));await p.waitForFunction(()=>!$('ddBody').inert);
  }
  await fresh();
  const layout=await p.evaluate(()=>districtExample());
  const src=process.env.AW_TEST_SURVEY;
  await restore(src?fs.readFileSync(src):Buffer.from(JSON.stringify(layout)));
  assert.equal(await p.textContent('#ddSource'),'游戏布局');
  const saved=await save('Save');
  assert.deepEqual(JSON.parse(saved),layout);deliver('district-demo.json',saved);
  await shot('');
  let standard,workshop;
  for(const theme of ['vault','frost','ember','grove']){
    const id='aw_district'+(theme==='vault'?'':'_'+theme);
    if(theme!=='vault')await select('Theme',theme);
    assert.equal(await p.inputValue('#ddId'),id);
    const zip=await save('Zip'),mod=await save('Workshop');
    const a=files(zip),m=files(mod);
    assert.equal(a.size,2);assert.equal(m.size,4);
    for(const [name,bytes] of a)assert.ok(m.get(name).equals(bytes));
    const conf=a.get(id+'/aw-ascii.txt').toString(),png=a.get(id+'/tiles.png');
    assert.equal(png.readUInt32BE(16),1216);assert.equal(png.readUInt32BE(20),696);
    assert.equal((conf.match(/^keep\[/gm)||[]).length,152);
    assert.equal((conf.match(/^keep\[kind:vane,.*@3$/gm)||[]).length,32);
    deliver(id+'.zip',zip);deliver(id+'-workshop.zip',mod);deliver(id+'-cover.png',m.get(id+'/preview.png'));
    console.log(id,zip.length,mod.length,'bytes (standard / workshop)');
    if(theme==='vault'){standard=zip;workshop=mod}
  }
  await select('Theme','vault');await p.click('#ddFloor button[value="2"]');await shot('-roof');
  await p.click('#ddFloor button[value="-1"]');await shot('-view');
  // Previewing layers, reverse wind or a rotated view never changes a pack.
  await p.click('#ddFloor button[value="0"]');
  const original=await capture();
  await click('Grid');assert.ok(original!==await capture());await click('Grid');
  await click('Next');assert.equal(await p.inputValue('#ddFacing'),'1');assert.ok(original!==await capture());
  await click('Prev');assert.ok(original===await capture());
  await click('Step');assert.ok(original!==await capture());
  await select('Wind','west');assert.ok(original!==await capture());
  await select('Wind','still');assert.ok(await p.isDisabled('#ddStep'));
  assert.ok((await save('Zip')).equals(standard));
  await select('Variants','4');assert.equal(await p.locator('#ddFacing option').count(),4);
  await select('Variants','1');assert.ok(await p.isDisabled('#ddNext'));
  await click('Flag');
  const noWind=files(await save('Zip')).get('aw_district/aw-ascii.txt').toString();
  assert.doesNotMatch(noWind,/wind:|group:1/);assert.equal((noWind.match(/^keep\[/gm)||[]).length,13);
  await click('Flag');await select('Variants','8');
  await p.fill('#ddId','a_bad name');await click('Zip');assert.match(await ui(),/ID/);
  await p.fill('#ddId','aw_district');
  const prior=await capture();
  for(const bad of [null,{},[layout],{...layout,width:18},{...layout,width:33},{...layout,height:1},
    {...layout,levels:[]},{...layout,levels:Array(5).fill(layout.levels[0])},
    {...layout,levels:[layout.levels[0].map(r=>r.replaceAll('o','.'))]},
    {...layout,levels:[layout.levels[0].map(r=>r.replaceAll('o','?'))]},
    {...layout,levels:[layout.levels[0].map(r=>r.replace(/^#/ ,'.'))]}]){
    await restore(Buffer.from(JSON.stringify(bad)));
    assert.ok(await p.locator('#ddStatus.bad').count(),'invalid input '+await ui());
    assert.ok(prior===await capture());
  }
  await restore(Buffer.alloc(65537,32));assert.match(await ui(),/64 KiB/);
  await restore(Buffer.from('{'));assert.match(await ui(),/JSON/);
  const padded={...layout,width:21,height:11,site:'private',levels:layout.levels.map(rows=>['.'.repeat(21),...rows.map(row=>'.'+row+'.'),'.'.repeat(21)])};
  await p.evaluate(payload=>{
    const dt=new DataTransfer();dt.items.add(new File([payload],'layout.json',{type:'application/json'}));
    $('ddPick').dispatchEvent(new DragEvent('drop',{bubbles:true,cancelable:true,dataTransfer:dt}));
  },JSON.stringify(padded));
  await p.waitForFunction(()=>!$('ddBody').inert);
  assert.deepEqual(JSON.parse(await save('Save')),layout);
  assert.ok((await save('Zip')).equals(standard));
  const small={...layout,width:3,height:3,levels:[['#+#','#o#','###']]};
  await restore(Buffer.from(JSON.stringify(small)));
  assert.equal(await p.locator('#ddFacing option').count(),1);
  const smallText=files(await save('Zip')).get('aw_district/aw-ascii.txt').toString();
  assert.match(smallText,/size:3x3,shape:55954/);
  const holes={...layout,width:5,height:5,levels:[['##+##','#ooo#','#o.o#','#ooo#','#####']]};
  await restore(Buffer.from(JSON.stringify(holes)));
  assert.deepEqual(JSON.parse(await save('Save')),holes);
  const stress=size=>{
    const rows=Array.from({length:size},(_,i)=>!i||i===size-1?'#'.repeat(size):'#'+'o'.repeat(size-2)+'#');
    rows[2]='#oo.'+rows[2].slice(4);
    return {...layout,width:size,height:size,levels:Array(4).fill(rows)};
  };
  await restore(Buffer.from(JSON.stringify(stress(32))));
  assert.match(await p.textContent('#ddNotice'),/缩减/);
  const large=files(await save('Zip')),largeText=large.get('aw_district/aw-ascii.txt').toString();
  assert.equal((largeText.match(/kind:sector/g)||[]).length,256);
  assert.ok(largeText.includes('group:3,level:4,at:24x24')&&!largeText.includes('group:4'));
  const largeSheet=large.get('aw_district/tiles.png');
  assert.ok(largeSheet.readUInt32BE(16)*largeSheet.readUInt32BE(20)<=40960*96);
  await restore(Buffer.from(JSON.stringify(stress(31))));
  assert.equal(await p.locator('#ddFacing option').count(),8);
  const maxText=files(await save('Zip')).get('aw_district/aw-ascii.txt').toString();
  assert.equal((maxText.match(/kind:sector/g)||[]).length,512);
  await fresh();await click('Use');await p.waitForFunction(()=>manifest?.id==='aw_district');
  const config=files(standard).get('aw_district/aw-ascii.txt').toString();
  assert.equal(await p.evaluate(()=>manifest.text),config);
  assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.38\+/);
  assert.ok(await p.isDisabled('#brookAlpha'));
  for(const invalid of [
    config.replace(/shape:./,'shape:f'),config.replace(/shape:./,'shape:'),config.replace('group:0','group:8'),
    config.replace('level:1','level:0'),config.replace('at:0x0','at:1x0'),config.replace('at:0x0','at:00x0'),
    config.replace('size:8x8','size:8x7'),config.replace('size:19x9','size:19x8'),config.replace('wind:still','wind:none'),
    config.replaceAll('at:2x8,wind:','at:2x2,wind:'),config.replace('wind:east','wind:east,alpha:2'),
    config.replace(/keep\[kind:vane.*still.*\n/,''),config.replace(/keep\[kind:sector.*\n/,''),
    config.replace(/shape:[a-f0-9]{32}/,'shape:'+'a'.repeat(32))])
    await assert.rejects(p.evaluate(text=>parseConfig(text).next.size,invalid));
  for(const zip of [standard,workshop]){
    await fresh();await p.setInputFiles('#keepArchive',{name:'district.zip',buffer:zip,mimeType:'application/zip'});
    await p.waitForFunction(()=>manifest?.id==='aw_district');
    assert.equal(await p.evaluate(()=>manifest.text),config);
  }
  await fresh();await p.click('#packDoctor summary');
  for(const zip of [standard,workshop]){
    await p.setInputFiles('#checkFiles',{name:'district.zip',buffer:zip,mimeType:'application/zip'});
    await p.waitForFunction(()=>!$('checkExport').disabled);
    assert.match(await p.textContent('#checkSummary'),/通过 1 · 提醒 0 · 待修复 0/);
  }
  await p.setViewportSize({width:375,height:910});await fresh();
  assert.ok(await p.evaluate(()=>$('districtMaker').scrollWidth<=$('districtMaker').clientWidth+1));
  assert.deepEqual(errors,[]);console.log('PASS District editor OK, survey:',src?'external':'fixture');
 }finally{await b.close()}
})().catch(e=>{console.error(e.stack?.slice(0,1400));process.exitCode=1});
