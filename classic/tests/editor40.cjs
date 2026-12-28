// Offline Edge smoke tests. --quick writes a pack for the isolated QA field.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
 try{
  const out=process.env.AW_TEST_OUTPUT;
  if(out)fs.mkdirSync(out,{recursive:true});
  const p=await browser.newPage({viewport:{width:1460,height:1120},offline:true,acceptDownloads:true,reducedMotion:'reduce'});
  const errors=[];
  p.on('pageerror',e=>errors.push(e.stack));
  p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
  const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href;
  const ready=async()=>{
    await p.goto(url+'#fortMaker');await p.reload();
    await p.waitForFunction(()=>$('fortMaker').open&&$('ftStats').textContent);
  };
  await ready();
  function deliver(name,buf){
    if(!out)return;
    const file=path.join(out,name);
    if(fs.existsSync(file))assert.ok(fs.readFileSync(file).equals(buf),'Frozen output differs: '+name);
    else fs.writeFileSync(file,buf);
  }
  const source=process.env.AW_TEST_FORT;
  const input=source?JSON.parse(fs.readFileSync(source,'utf8').replace(/^\uFEFF/,'')):null;
  if(process.argv.includes('--quick')){
    assert(input,'AW_TEST_FORT must point to the new QA survey');
    const output=await p.evaluate(async raw=>{
      const data=fortCheck(raw),slots=fortStoreys(data),zones=new Map(),tiles=new Map();
      for(const s of slots.values()){
        const theme=s.i===0?'frost':s.i===1?'grove':s.i>=data.buildings.length-2?'ember':null;
        if(theme)zones.set(s.key,theme);
      }
      for(const [key,color] of [['0:0:0x0:wall','#fdd153'],['0:0:1x1:floor','#66e5bf'],['0:3:0x0:roof','#fe6959']]){
        const tile=canvasOf(8,12),g=tile.getContext('2d');
        g.fillStyle='#252133';g.fillRect(0,0,8,12);
        g.fillStyle=color;g.fillRect(1,1,6,10);g.fillStyle='#fff2be';g.fillRect(2,2,4,1);g.fillRect(3,4,2,4);
        tiles.set(key,tile);
      }
      const art=fortCompose(fortArt(),slots,zones,tiles);
      const blob=await fortBundle('aw_facade',art);
      return {buf:Array.from(new Uint8Array(await blob.arrayBuffer())),rules:art.lines.length};
    },input);
    deliver('aw_facade.zip',Buffer.from(output.buf));console.log('PASS aw_facade',output.rules,'rules');
    assert.deepEqual(errors,[]);return;
  }
  const click=k=>p.click('#ft'+k),tool=k=>p.click('#ftModes [value="'+k+'"]'),brush=k=>p.click('#ftStyles [value="'+k+'"]');
  const status=()=>p.textContent('#ftStatus'),wait=()=>p.waitForFunction(()=>!$('ftBody').inert);
  const shot=async k=>{if(out)await p.locator('#fortMaker').screenshot({path:path.join(out,'fx-facade'+k+'.png')})};
  const save=async k=>{
    const [file]=await Promise.all([p.waitForEvent('download',{timeout:5000}),click(k)]).catch(async e=>{console.error(await status());throw e});
    await wait();
    return fs.readFileSync(await file.path());
  };
  const load=async data=>{
    await p.setInputFiles('#ftFile',{name:'survey.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(data))});await wait();
  };
  const image=async color=>{
    const png=await p.evaluate(color=>{
      const c=canvasOf(8,12),g=c.getContext('2d');
      g.fillStyle='#252133';g.fillRect(0,0,8,12);
      g.fillStyle=color;g.fillRect(1,1,6,10);g.fillStyle='#fff2be';g.fillRect(2,2,4,1);g.fillRect(3,4,2,4);
      return c.toDataURL().split(',')[1];
    },color);
    await p.setInputFiles('#ftImage',{name:'paint.png',mimeType:'image/png',buffer:Buffer.from(png,'base64')});await wait();
    assert.match(await status(),/已载入 8/);
  };
  function files(zip){
    const items=new Map();
    for(let i=0;zip.readUInt32LE(i)===0x04034b50;){
      const n=zip.readUInt16LE(i+26),start=i+30+n+zip.readUInt16LE(i+28),end=start+zip.readUInt32LE(i+18);
      items.set(zip.subarray(i+30,i+30+n).toString('utf8'),zip.subarray(start,end));i=end;
    }
    return items;
  }
  const count=()=>p.textContent('#ftCount');
  const pos=async (x,y,data)=>{
    await p.locator('#ftView').scrollIntoViewIfNeeded();
    const b=await p.locator('#ftView').boundingBox();
    const s=Math.min(b.width/1440,b.height/760)*Math.min(1340/data.width,650/data.height/1.5);
    return [b.x+b.width/2+s*(x+.5-data.width/2),b.y+b.height/2+s*1.5*(y+.5-data.height/2)];
  };
  const point=async (x,y,data=input)=>p.mouse.click(...await pos(x,y,data));
  const drag=async (x,y,end,data=input)=>{
    const [x0,y0]=await pos(x,y,data),[x1,y1]=await pos(end,y,data);
    await p.mouse.move(x0,y0);await p.mouse.down();await p.mouse.move(x1,y1,{steps:3});await p.mouse.up();
  };
  const demo=JSON.parse(await save('Save')),first=await save('Zip');
  await tool('Room');await point(2,2,demo);
  assert.match(await count(),/1 层/);
  await click('Zip');await wait();assert.match(await status(),/0\.40/);
  const preview=JSON.parse(await save('Project'));await load(preview);
  assert.match(await count(),/1 层/);await click('Reset');assert.ok((await save('Zip')).equals(first));
  // At the 512-room scan limit, one style and 512 pins must still fit.
  // Pinned format 10 wards can now cross the ordinary text and rule limits.
  const dense=await p.evaluate(async()=>{
    const layout=fortCheck({format:'aw-fort-1',width:65,height:33,depth:1,buildings:Array.from({length:512},(_,i)=>({
      x:i%32*2,y:Math.floor(i/32)*2,z:0,width:3,height:3,levels:[['###','#o#','###']],
      group:1+Math.floor(i/2),pins:[i.toString(16).padStart(16,'0')]
    }))});
    const slots=fortStoreys(layout),zones=new Map([...slots.keys()].map(k=>[k,'ember']));
    const art=fortArt('vault','#ffbf09',true,false);
    const cells=new Map(),tile=canvasOf(8,12),g=tile.getContext('2d');
    g.fillRect(0,0,8,12);
    const check=async()=>{
      const pack=fortCompose(art,slots,zones,cells);
      const blob=await fortBundle('stress',pack);
      return [blob.size,encode(fortText('stress',pack)).length,pack.lines.length];
    };
    const ok=await check();
    zones.clear();
    for(let i=0;i<491;i++){
      cells.set(i+':0:1x1:floor',tile);cells.set(i+':0:1x1:roof',tile);
    }
    const bytes=await check();
    for(let i=491;i<512;i++)cells.set(i+':0:1x1:floor',tile);
    return [ok,bytes,await check()];
  });
  assert.ok(dense.every(([size,bytes])=>size>bytes));
  assert.equal(dense[0][2],512+66);
  assert.ok(dense[1][1]>65536&&dense[1][2]<=1024);
  assert.equal(dense[2][2],1003+33);
  console.log('PASS 512 room routes, flags off, format 10 expanded text and rule limits');
  if(input){
    await load(input);assert.equal(await p.textContent('#ftSource'),'游戏要塞',await status());
    await p.fill('#ftId','aw_facade');
    assert.deepEqual(JSON.parse(await save('Save')),input);
    await tool('Group');await brush('frost');await point(1,1);
    await brush('grove');await point(13,1);
    await brush('ember');await point(64,19);
    assert.equal(await count(),'10 层换装 · 0 格手绘');
    await click('Undo');assert.match(await count(),/^8 层/);await click('Redo');
    await tool('Room');await brush('vault');await point(70,19);
    let test=JSON.parse(await save('Project'));
    assert.equal(new Map(test.zones).get('10:0'),'ember');
    assert.equal(new Map(test.zones).get('11:0'),'vault');
    await click('Undo');
    await drag(2,2,86);assert.match(await count(),/^16 层/);await click('Undo');
    await tool('Ink');
    await click('Clean');await p.locator('#ftStamp').click({position:{x:20,y:30}});
    await point(1,1);assert.match(await count(),/1 格手绘/);
    await click('Copy');await point(1,1);assert.equal(await p.getAttribute('#ftCopy','aria-pressed'),'false');
    await tool('Erase');await point(1,1);assert.equal(await count(),'10 层换装 · 0 格手绘');
    await tool('Ink');
    await image('#fdd153');await point(0,0);
    await image('#66e5bf');await point(1,1);
    await p.selectOption('#ftLevel','3');await click('Roof');await image('#fe6959');await point(0,0);
    assert.equal(await count(),'10 层换装 · 3 格手绘');
    await p.selectOption('#ftLevel','0');await click('Map');
    await shot('-brush');
    await click('Focus');await shot('-detail');await click('Focus');
    await tool('Group');await shot('');
    assert.ok(await p.isDisabled('#ftBatch'));
    const project=await save('Project');
    deliver('aw_facade-project.json',project);
    const zip=await save('Zip'),ws=await save('Workshop'),m=files(zip),w=files(ws);
    deliver('aw_facade.zip',zip);deliver('aw_facade-workshop.zip',ws);
    assert.equal(m.size,2);assert.equal(w.size,4);
    for(const [key,bytes] of m)assert.ok(bytes.equals(w.get(key)));
    const manifest=m.get('aw_facade/aw-ascii.txt').toString();
    assert.equal((manifest.match(/part:zone,/g)||[]).length,10);
    assert.equal((manifest.match(/part:tile,/g)||[]).length,3);
    assert.equal((manifest.match(/^keep\[/gm)||[]).length,157);
    assert.match(w.get('aw_facade/info.txt').toString(),/0\.40\+/);
    assert.match(manifest,/at:0x0,face:wall/);assert.match(manifest,/at:1x1,face:floor/);assert.match(manifest,/at:0x0,face:roof/);
    // The right room's west wall is shared. Zoom must not reassign it.
    const owners=await p.evaluate(raw=>{
      const data=fortCheck(raw);
      return [-1,10,11].map(focus=>{
        const {cells,key}=fortPlane(data,0,focus);
        return cells.get(key(68,18)).slot.key;
      });
    },input);
    assert.deepEqual(owners,['10:0','10:0','10:0']);
    const png=m.get('aw_facade/tiles.png');
    for(const broken of [
      manifest.replace('face:wall','face:roof,style:3'),
      manifest.replace('at:0x0','at:128x0'),
      manifest.replace('style:1','style:9'),
      manifest.replace(/(part:zone,[^\]]+\] = )0/,'$17'),
      manifest.replace(/(part:zone,pin:[a-f0-9]{16},style:)\d/,'$18'),
      manifest.replace(/part:zone,pin:[a-f0-9]{16}/,'part:zone,pin:oops'),
      manifest.replace(/keep\[kind:ward,part:wall,mask:0,style:1\].*\n/,''),
      manifest.replace(/(part:tile,[^\]]+\] = )\d+/,'$11,2@3')
    ]){
      assert.notEqual(broken,manifest);
      await assert.rejects(p.evaluate(({conf,width,height})=>parseConfig(conf,{naturalWidth:width,naturalHeight:height}).next.size,
        {conf:broken,width:png.readUInt32BE(16),height:png.readUInt32BE(20)}));
    }
    await p.evaluate((zip)=>{
      const dt=new DataTransfer();
      dt.items.add(new File([new Uint8Array(zip)],'not-a-png.png',{type:'image/png'}));
      $('ftImage').files=dt.files;
      $('ftImage').dispatchEvent(new Event('change'));
    },Array.from(zip));
    await wait();assert.match(await status(),/PNG/);
    await click('Sample');await load(JSON.parse(project));
    assert.equal(await count(),'10 层换装 · 3 格手绘');
    assert.ok((await save('Zip')).equals(zip));
    const bad=JSON.parse(project);bad.tiles[0][0]='0:0:100x0:floor';
    await load(bad);assert.ok(await p.locator('#ftStatus.bad').count());assert.equal(await count(),'10 层换装 · 3 格手绘');
    const badPins=structuredClone(input);badPins.buildings[1].pins[0]=badPins.buildings[0].pins[0];
    await load(badPins);assert.match(await status(),/重复/);
    await click('Use');await wait();
    assert.equal(await p.evaluate(()=>window.document.querySelector('#pack').value),'aw_facade',await status());
    assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.40\+/);
    await ready();await p.click('#packDoctor summary');
    await p.setInputFiles('#checkFiles',{name:'facade.zip',buffer:zip,mimeType:'application/zip'});
    await p.waitForFunction(()=>!$('checkExport').disabled);
    assert.match(await p.textContent('#checkSummary'),/通过 1 · 提醒 0 · 待修复 0/);
  }
  await p.setViewportSize({width:375,height:900});await ready();
  for(const k of ['Group','Ink','Pick']){
    await tool(k);
    assert.ok(await p.evaluate(()=>$('fortMaker').scrollWidth<=$('fortMaker').clientWidth+1));
  }
  console.log('PASS Fort paint preview, undo, narrow'+(input?', QA room, group and drag brush, PNG and ink, 3 faces, 10 zones, project reopen, Workshop, pack checks':''));

  assert.deepEqual(errors,[]);
 }finally{await browser.close()}
})().catch(e=>{console.error(e.stack?.slice(0,1600));process.exitCode=1});
