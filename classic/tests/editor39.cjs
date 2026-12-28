// The whole-fortress importer and pack builder run on local files only.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
 try{
  const out=process.env.AW_TEST_OUTPUT;
  if(out)fs.mkdirSync(out,{recursive:true});
  const p=await browser.newPage({viewport:{width:1392,height:1050},offline:true,acceptDownloads:true,reducedMotion:'reduce'});
  p.setDefaultTimeout(8500);
  const errors=[];
  p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack)});
  p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
  const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href;
  let outputs=0;
  async function save(selector){
    // Avoid Chromium's automatic-download burst limit.
    if(++outputs%8===0)await p.waitForTimeout(1100);
    const [d]=await Promise.all([p.waitForEvent('download'),p.click(selector)]).catch(async e=>{console.error(selector,await p.textContent('#ftStatus'));throw e});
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
  async function bundle(id,prefix){
    const flat=await save(prefix+'Zip'),mod=await save(prefix+'Workshop');
    const a=files(flat),m=files(mod);
    assert.equal(a.size,2);assert.equal(m.size,4);
    for(const [name,bytes] of a)assert.ok(m.get(name).equals(bytes));
    const conf=a.get(id+'/aw-ascii.txt').toString(),png=a.get(id+'/tiles.png');
    const rules=(conf.match(/^keep\[/gm)||[]).length;
    console.log(id,flat.length,mod.length,png.readUInt32BE(16)+'x'+png.readUInt32BE(20),rules,'rules');
    deliver(id+'.zip',flat);deliver(id+'-workshop.zip',mod);deliver(id+'-cover.png',m.get(id+'/preview.png'));
    return {flat,mod,conf,png,rules};
  }
  if(process.env.AW_TEST_WATCH){
    await p.goto(url+'#districtMaker');
    await p.waitForFunction(()=>$('districtMaker').open&&$('ddInfo').textContent);
    await p.setInputFiles('#ddFile',process.env.AW_TEST_WATCH);
    await p.waitForFunction(()=>!$('ddBody').inert);
    assert.equal(await p.textContent('#ddSource'),'游戏布局',await p.textContent('#ddStatus'));
    assert.equal(await p.locator('#ddFacing option').count(),8);
    await p.fill('#ddId','aw_watch');
    const {conf}=await bundle('aw_watch','#dd');
    assert.match(conf,/group:7,level:4/);
    assert.deepEqual(errors,[]);
    if(process.argv.includes('--watch-only'))return;
  }
  const fresh=async()=>{
    await p.goto(url+'#fortMaker');await p.reload();
    await p.waitForFunction(()=>$('fortMaker').open&&$('ftStats').textContent);
  };
  const click=k=>p.click('#ft'+k),choose=k=>p.click('#ftTheme button[value="'+k+'"]');
  const sel=(k,n)=>p.selectOption('#ft'+k,String(n));
  const shot=async n=>{if(out)await p.locator('#fortMaker').screenshot({path:path.join(out,'fx-fort'+n+'.png')})};
  const view=()=>p.evaluate(()=>$('ftView').toDataURL());
  const restore=async data=>{
    await p.setInputFiles('#ftFile',{name:'aw-fort.json',buffer:Buffer.isBuffer(data)?data:Buffer.from(JSON.stringify(data)),mimeType:'application/json'});
    await p.waitForFunction(()=>!$('ftBody').inert);
  };
  const status=()=>p.textContent('#ftStatus');
  await fresh();
  await shot('');
  const demo=await save('#ftSave');deliver('fort-demo.json',demo);
  const sample=JSON.parse(demo),base=await view(),first=await save('#ftZip');
  assert.equal(sample.buildings.length,11);
  await click('Grid');assert.notEqual(base,await view());await click('Grid');
  await click('Step');assert.notEqual(base,await view());await sel('Wind','still');
  assert.ok(await p.isDisabled('#ftStep'));
  await click('Roof');await shot('-roof');assert.ok(await p.isDisabled('#ftWind'));
  await click('Zones');await shot('-zones');
  const bounds=await p.locator('#ftView').boundingBox();
  const scale=Math.min(bounds.width/1440,bounds.height/760);
  await p.locator('#ftView').click({position:{x:bounds.width/2-360*scale,y:bounds.height/2-205*scale}});
  assert.equal(await p.inputValue('#ftList'),'1');
  await click('Focus');await sel('Level',2);assert.equal(await p.inputValue('#ftList'),'0');
  await click('Map');await click('Flag');assert.ok(await p.isDisabled('#ftWind'));
  const noWind=files(await save('#ftZip')).get('aw_fort/aw-ascii.txt').toString();
  assert.equal((noWind.match(/^keep\[/gm)||[]).length,33);
  assert.doesNotMatch(noWind,/wind:/);await click('Flag');
  await click('Trim');assert.ok(!(await save('#ftZip')).equals(first));await click('Trim');
  assert.ok((await save('#ftZip')).equals(first));
  await sel('List',10);assert.ok(await p.isDisabled('#ftOne'));assert.ok(await p.isDisabled('#ftPublish'));
  await p.fill('#ftId','a-bad name');await click('Zip');assert.match(await status(),/ID/);
  await p.fill('#ftId','a'.repeat(46));await click('Batch');assert.match(await status(),/44/);
  await p.fill('#ftId','aw_fort');
  await fresh();
  const scan=process.env.AW_TEST_FORT,external=scan&&fs.readFileSync(scan),input=external||demo;
  await restore(input);
  assert.equal(await p.textContent('#ftSource'),'游戏要塞',await status());
  const clean=JSON.parse(await save('#ftSave'));assert.deepEqual(clean,JSON.parse(input));
  let standard;
  for(const key of ['vault','frost','ember','grove']){
    const id='aw_fort'+(key==='vault'?'':'_'+key);await choose(key);
    const pack=await bundle(id,'#ft');
    assert.equal(pack.rules,36);
    assert.equal(pack.png.readUInt32BE(16),128);assert.equal(pack.png.readUInt32BE(20),36);
    assert.match(files(pack.mod).get(id+'/info.txt').toString(),/AW Classic ASCII 0\.39\+/);
    if(key==='vault')standard=pack;
  }
  assert.ok(standard.flat.equals(first)); // Contains no coordinates or user data.
  await choose('vault');
  const qa=clean.buildings.findIndex(b=>b.x===62&&b.y===17&&b.width===7&&b.height===7);
  const pick=qa>=0?qa:0;
  await sel('List',pick);
  const id='aw_fort_'+String(pick+1).padStart(3,'0'),one=await save('#ftOne'),work=await save('#ftPublish');
  const text=files(one).get(id+'/aw-ascii.txt').toString();
  assert.match(text,/shape:[^,]+,split:1\]/);
  assert.match(files(work).get(id+'/info.txt').toString(),/AW Classic ASCII 0\.39\+/);
  for(const [key,value] of files(one))assert.ok(files(work).get(key).equals(value));
  const all=await save('#ftBatch'),batch=files(all);
  assert.ok(batch.get(id+'.zip').equals(one));
  const results=JSON.parse(batch.get('buildings.json'));
  assert.equal(results.length,clean.buildings.length);
  for(const row of results){
    const b=clean.buildings[row.building-1];
    if(b.width>32||b.height>32){assert.equal(row.skipped,'size_limit');continue}
    const name=row.filename;
    const conf=files(batch.get(name)).get(name.slice(0,-4)+'/aw-ascii.txt').toString();
    assert.ok(conf.split('\n').filter(s=>s.startsWith('keep[kind:sector,')).every(s=>s.includes(',split:1]')));
    assert.ok(row.orientations>=1&&row.orientations<=8);
    if(row.orientations===8&&b.levels.length===4)assert.match(conf,/group:7,level:4/);
  }
  if(external&&qa>=0){
    assert.equal(batch.size,12);
    deliver('fort-buildings.zip',all);
    deliver(id+'.zip',one);deliver(id+'-workshop.zip',work);deliver(id+'-cover.png',files(work).get(id+'/preview.png'));
    await shot('-real');
  }
  const prior=await view(),b=sample.buildings[0];
  const box=(width,height,depth)=>({format:sample.format,width,height,depth});
  const door={x:0,y:0,z:0,width:3,height:3,levels:[['#+#','#o#','###']]};
  const single={...box(3,3,1),buildings:[door]};
  const large={...box(128,128,4),buildings:[{...door,width:128,height:128,levels:Array(4).fill(
    Array.from({length:128},(_,j)=>!j||j===127?'#'.repeat(128):'#'+'o'.repeat(126)+'#'))}]};
  for(const bad of [null,{},[sample],{...sample,buildings:[]},{...sample,depth:2},{...sample,width:1025},
    {...sample,buildings:[b,b]},{...sample,buildings:[{...b,z:-1}]},
    {...sample,buildings:Array(513).fill(door)},{...large,buildings:[{...large.buildings[0],width:129}]},
    {...single,buildings:[{...door,levels:[['###','oo#','###']]}]},
    {...single,buildings:[{...door,levels:[['###','#?#','###']]}]}]){
    await restore(bad);assert.ok(await p.locator('#ftStatus.bad').count());assert.ok(await view()===prior);
  }
  await restore(Buffer.from('{'));assert.match(await status(),/JSON/);
  await restore(large);assert.ok(await p.isDisabled('#ftBatch'));assert.ok(await p.isDisabled('#ftOne'));
  assert.ok((await save('#ftZip')).equals(first));
  await restore({...box(640,128,4),buildings:Array.from({length:5},(_,i)=>({...large.buildings[0],x:i*128}))});
  assert.match(await status(),/262144/);
  const dense={...box(65,33,1),buildings:Array.from({length:512},(_,i)=>({...door,x:i%32*2,y:Math.floor(i/32)*2,
    levels:[['###','#o#','###']]}))};
  await restore(dense);assert.equal(await p.locator('#ftList option').count(),512);
  assert.ok((await save('#ftZip')).equals(first));
  await p.evaluate(payload=>{
    const dt=new DataTransfer();dt.items.add(new File([payload],'fort.json',{type:'application/json'}));
    $('ftPick').dispatchEvent(new DragEvent('drop',{bubbles:true,cancelable:true,dataTransfer:dt}));
  },JSON.stringify({...single,world:'ignored',buildings:[{...door,id:'private'}]}));
  await p.waitForFunction(()=>!$('ftBody').inert);
  assert.deepEqual(JSON.parse(await save('#ftSave')),single);
  await click('Use');await p.waitForFunction(()=>manifest?.id==='aw_fort');
  assert.equal(await p.evaluate(()=>manifest.text),standard.conf);
  assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.39\+/);
  assert.ok(await p.isDisabled('#brookAlpha'));
  const conf=standard.conf;
  for(const invalid of [
    conf.replace('mask:0','mask:16'),conf.replace('mask:0','mask:00'),conf.replace('mask:0','mask:1'),
    conf.replace('part:floor','part:floor,alpha:42'),conf.replace('wind:still','wind:east'),
    conf.replace('wind:still] = 41','wind:still] = 32,33@3'),conf.replace(/keep\[kind:ward.*still.*\n/,''),
    conf.replace('part:wall','part:roof')])
      await assert.rejects(p.evaluate(s=>parseConfig(s,{naturalWidth:128,naturalHeight:36}).next.size,invalid));
  const pixels=files(one).get(id+'/tiles.png');
  const readExact=text=>p.evaluate(({text,naturalWidth,naturalHeight})=>parseConfig(text,{naturalWidth,naturalHeight}).next.size,
    {text,naturalWidth:pixels.readUInt32BE(16),naturalHeight:pixels.readUInt32BE(20)});
  assert.ok(await readExact(text));
  await assert.rejects(readExact(text.replace('split:1','split:2')));
  await assert.rejects(readExact(text.replace('kind:ridge','kind:ridge,split:1')));
  await assert.rejects(p.evaluate(()=>{
    const {lines,sheet}=districtArt(districtExample());
    const mixed=districtText('mixed',lines).replace(/(kind:sector,[^\]]+)/,'$1,split:1');
    return parseConfig(mixed,{naturalWidth:sheet.width,naturalHeight:sheet.height}).next.size;
  }),/分栋条件/);
  for(const [zip,name] of [[standard.flat,'aw_fort'],[standard.mod,'aw_fort'],[one,id],[work,id]]){
    await fresh();await p.setInputFiles('#keepArchive',{name:'fort.zip',buffer:zip,mimeType:'application/zip'});
    await p.waitForFunction(name=>manifest?.id===name,name);
    assert.equal(await p.evaluate(()=>manifest.text),name===id?text:conf);
  }
  await fresh();await p.click('#packDoctor summary');
  for(const zip of [standard.flat,standard.mod,one,work]){
    await p.setInputFiles('#checkFiles',{name:'fort.zip',buffer:zip,mimeType:'application/zip'});
    await p.waitForFunction(()=>!$('checkExport').disabled);
    assert.match(await p.textContent('#checkSummary'),/通过 1 · 提醒 0 · 待修复 0/);
  }
  await p.setViewportSize({width:375,height:910});await fresh();
  assert.ok(await p.evaluate(()=>$('fortMaker').scrollWidth<=$('fortMaker').clientWidth+1));
  assert.deepEqual(errors,[]);
  console.log('PASS Fort 4 themes, 36 rules, 512 rooms, 128 x 128 x 4, individual + batch, ZIP reopen, diagnostics, narrow, scan:',scan?'external':'fixture');
 }finally{await browser.close()}
})().catch(e=>{console.error(e.stack?.slice(0,1600));process.exitCode=1});
