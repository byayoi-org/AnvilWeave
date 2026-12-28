// Plan art, editing and ZIP verification, entirely offline.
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
  const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#planMaker';
  const click=k=>p.click('#pl'+k),brush=k=>p.click('[data-plan='+k+']'),select=(k,v)=>p.selectOption('#pl'+k,v);
  const fresh=async()=>{
    await p.goto(url);await p.reload();
    await p.waitForFunction(()=>$('planMaker').open&&$('plMetrics').textContent.includes('48 墙'));
  };
  const ui=()=>p.textContent('#plStatus');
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
  const shot=async n=>{if(out)await p.locator('#planMaker').screenshot({path:path.join(out,'fx-plan'+n+'.png')})};
  const capture=()=>p.evaluate(()=>$('plView').toDataURL());
  const file=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
  async function restore(buf){
    await p.setInputFiles('#plDraft',file('test.json',buf,'application/json'));
    await p.waitForFunction(()=>!$('plBody').inert);
  }
  await fresh();
  let standard,workshop,config,atlas;
  const packs=new Set(),maps=new Set();
  for(const k of ['vault','grove','frost','ember']){
    const id='aw_bastion'+(k==='vault'?'':'_'+k);
    if(k!=='vault')await select('Theme',k);
    assert.equal(await p.inputValue('#plId'),id);
    const local=await save('Zip'),ws=await save('Workshop'),a=files(local),b=files(ws);
    assert.equal(a.size,2);assert.equal(b.size,4);
    const text=a.get(id+'/aw-ascii.txt').toString(),png=a.get(id+'/tiles.png');
    assert.equal(png.readUInt32BE(16),120);assert.equal(png.readUInt32BE(20),228);
    for(const [n,buf] of a)assert.ok(buf.equals(b.get(n)));
    assert.match(b.get(id+'/info.txt').toString(),/AW Classic ASCII 0\.37\+/);
    assert.equal(text.split('\n').filter(s=>s.startsWith('keep[')).length,4);
    const shape='size:15x9,shape:ff81ff7ffefffdfffbff07fe007c00f800';
    for(const key of ['layout,'+shape+'] = 0','pitch,'+shape+'] = 135','banner,'+shape+',at:2x8] = 270,271,272,273@3',
                      'banner,'+shape+',at:12x5] = 270,271,272,273@3'])assert.ok(text.includes('keep[kind:'+key+'\n'));
    if(k==='vault'){
      standard=local;workshop=ws;config=text;atlas=png;
      await shot('');deliver('fx-plan-view.png',await save('Snap'));
      const layers=await save('Parts');
      deliver('bastion-layers.zip',layers);
      const images=files(layers);
      assert.deepEqual([...images.keys()],['layout.png','pitch.png','banner.png']);
      const merged=await p.evaluate(async images=>{
        const c=canvasOf(120,228);
        for(const [i,buf] of images.entries()){
          const b=await createImageBitmap(new Blob([Uint8Array.from(buf)],{type:'image/png'}));
          c.getContext('2d').drawImage(b,0,i*108);b.close();
        }
        return [...new Uint8Array(await(await toPng(c)).arrayBuffer())];
      },[...images.values()].map(pic=>[...pic]));
      assert.ok(png.equals(Buffer.from(merged)));
    }
    assert.ok((await save('Sheet')).equals(png));
    packs.add(local);maps.add(png.toString('base64'));
    deliver(id+'.zip',local);deliver(id+'-workshop.zip',ws);deliver(id+'-cover.png',b.get(id+'/preview.png'));
  }
  assert.equal(maps.size,4);
  await select('Theme','vault');
  const views=new Set(),iso=await capture();
  for(let i=0;i<4;i++){views.add(await capture());await click('Turn')}
  assert.equal(views.size,4);assert.equal(await capture(),iso);
  await click('Hide');assert.ok(!views.has(await capture()));
  await click('Hide');await p.click('[data-planview=roof]');await shot('-roof');
  const sample=await save('Save');deliver('bastion-demo.json',sample);
  await p.click('[data-planview=plan]');await shot('-layout');
  const frames=new Set();
  for(let i=0;i<4;i++){frames.add(await capture());await click('Next')}
  assert.equal(frames.size,4);
  await click('Play');await p.waitForFunction(()=>$('plStep').textContent!=='1 / 4');await click('Play');
  assert.ok((await save('Zip')).equals(standard));
  const board=p.locator('#plBoard');
  const pos=async(x,y)=>{
    const a=await board.boundingBox();
    return [a.x+a.width*(x+.5)/Number(await p.inputValue('#plW')),a.y+a.height*(y+.5)/Number(await p.inputValue('#plH'))];
  };
  const tap=async(x,y)=>p.mouse.click(...await pos(x,y));
  const draw=async(a,b)=>{
    await p.mouse.move(...await pos(...a));await p.mouse.down();
    await p.mouse.move(...await pos(...b),{steps:3});await p.mouse.up();
  };
  await brush('banner');await tap(4,2);assert.match(await ui(),/没有外墙/);
  await tap(2,8);assert.ok(!(await save('Zip')).equals(standard));
  await click('Undo');assert.ok((await save('Zip')).equals(standard));
  await brush('spire');await tap(12,3);assert.ok(!(await save('Sheet')).equals(atlas));
  await click('Undo');await click('Trim');assert.ok(!(await save('Sheet')).equals(atlas));
  await click('Undo');await click('Clear');assert.ok(await p.isDisabled('#plZip'));
  await brush('box');await draw([2,1],[4,3]);
  const a=await save('Zip');
  const cfg=buf=>files(buf).get('aw_bastion/aw-ascii.txt').toString();
  assert.match(cfg(a),/size:3x3,shape:ff8/);assert.doesNotMatch(cfg(a),/banner/);
  await draw([10,1],[13,6]);await click('Auto');
  assert.match(cfg(await save('Zip')),/size:12x6/);
  await brush('erase');await tap(3,2);assert.ok(await p.isDisabled('#plZip'));
  await click('Undo');await click('Redo');assert.ok(await p.isDisabled('#plZip'));
  await restore(sample);assert.ok((await save('Zip')).equals(standard));
  for(const bad of [{plan:{rows:['1']}},{plan:{...JSON.parse(sample).plan,flags:[[1,1]]}},{theme:'bad'},{color:'0'},{turn:4}]){
    await restore(Buffer.from(JSON.stringify({...JSON.parse(sample),...bad})));
    assert.ok(await p.isVisible('#plStatus.bad'));assert.ok((await save('Zip')).equals(standard));
  }
  for(const k of ['court','twin','empty']){
    await select('Preset',k);await click('Build');
    if(k!=='empty'){assert.ok(!(await save('Zip')).equals(standard));continue}
    await brush('box');await draw([0,0],[15,15]);await click('Auto');
    const max=cfg(await save('Zip'));assert.match(max,/size:16x16,shape:f{64}/);
    await p.fill('#plW','17');await click('Resize');assert.match(await ui(),/16/);
    await p.fill('#plW','3');await p.fill('#plH','3');await click('Resize');
    assert.match(cfg(await save('Zip')),/size:3x3/);
  }
  await restore(sample);await click('Use');await p.waitForFunction(()=>manifest?.id==='aw_bastion');
  assert.equal(await p.evaluate(()=>manifest.text),config);
  for(const zip of [standard,workshop]){
    await fresh();await p.setInputFiles('#keepArchive',file('bastion.zip',zip));
    await p.waitForFunction(()=>manifest?.id==='aw_bastion');
    assert.equal(await p.evaluate(()=>manifest.text),config);
    assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.37\+/);
  }
  for(const bad of [config.replace('at:2x8','at:2x2'),config.replace('at:2x8','at:12x5'),config.replace('size:15x9','size:16x16'),
    config.replace(' = 135',' = 136'),config.replace(' = 0\n',' = 0,1@3\n'),config.replace('ff81','FF81'),config.replace('00f800','00f801')])
    await assert.rejects(p.evaluate(s=>restoreProject(s),bad));
  const shapes=await p.evaluate(()=>{
    const rows=[];
    for(let w=3;w<=9;w++)for(let h=3;h<=7;h++){
      const g=planGrid(Array.from({length:h},()=>'1'.repeat(w)));
      rows.push('keep[kind:layout,size:'+w+'x'+h+',shape:'+g.hex+'] = 0');
    }
    return rows;
  });
  const base=config.slice(0,config.indexOf('keep['));
  await p.evaluate(s=>parseConfig(s).next.size,base+shapes.slice(0,32).join('\n'));
  await assert.rejects(p.evaluate(s=>parseConfig(s).next.size,base+shapes.join('\n')),/32/);
  await fresh();await p.click('#packDoctor summary');
  for(const zip of [...packs,workshop]){
    await p.setInputFiles('#checkFiles',file('bastion.zip',zip));
    await p.waitForFunction(()=>!$('checkExport').disabled);
    assert.match(await p.textContent('#checkSummary'),/通过 1 · 提醒 0 · 待修复 0/);
  }
  await p.setViewportSize({width:375,height:910});await fresh();
  assert.ok(await p.evaluate(()=>$('planMaker').scrollWidth<=$('planMaker').clientWidth+1));
  assert.ok(!errors.length,errors[0]);
  console.log('PASS Bastion 4 themes, 90 cells, 2 flags, 4 frames, 4 rotations, roof, spire, trim, brush, undo, crop, 3x3 to 16x16, ZIP, project, pack checks');
 }finally{await b.close()}
})().catch(e=>{console.error(e.stack.slice(0,1200));process.exitCode=1});

