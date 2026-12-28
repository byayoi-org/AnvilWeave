const {chromium}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const {crc32}=require('node:zlib');
function entries(bytes){
  const files={};
  for(let i=0;bytes.readUInt32LE(i)===0x04034b50;){
    const n=bytes.readUInt16LE(i+26),name=bytes.toString('utf8',i+30,i+30+n);
    const from=i+30+n+bytes.readUInt16LE(i+28);
    const body=bytes.subarray(from,from+bytes.readUInt32LE(i+18));
    assert.equal(crc32(body),bytes.readUInt32LE(i+14));
    files[name]=body;i=from+body.length;
  }
  return files;
}
(async()=>{
  const out=process.env.AW_TEST_OUTPUT;
  if(out)fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
  try{
    const p=await browser.newPage({offline:true,acceptDownloads:true,reducedMotion:'reduce',viewport:{width:1392,height:1050}});
    const errors=[];
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack)});
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('unexpected network request')});
    p.setDefaultTimeout(12500);
    const get=async(id,name)=>{
      const [d]=await Promise.all([p.waitForEvent('download'),p.locator('#'+id).click()]);
      assert.equal(d.suggestedFilename(),name);
      if(out)await d.saveAs(path.join(out,name));
      assert.equal(await d.failure(),null);
      return entries(fs.readFileSync(await d.path()));
    };
    const text=()=>p.evaluate(()=>manifest.text);
    const restore=v=>p.evaluate(s=>restoreProject(s),v);
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#harborDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_harborwatch');
    const original=await text();
    const val=id=>p.locator('#tl'+id).inputValue();
    const click=id=>p.locator('#tl'+id).click();
    const select=(id,v)=>p.selectOption('#tl'+id,v);
    const current=()=>p.evaluate(()=>rules.get($('tlTrack').value));
    const pick=async part=>{
      const id=await p.evaluate(s=>[...rules.keys()].find(k=>k.includes(s)),part);
      assert.ok(id,part);await select('Track',id);
    };
    const edit=async(id,value)=>{
      const el=p.locator('#'+id);await el.fill(String(value));await el.press('Tab');
    };
    const tool=name=>p.click('[data-tool="'+name+'"]');
    const scrub=n=>p.locator('#tlScrub').evaluate((el,n)=>{el.value=n;el.dispatchEvent(new Event('input'))},n);
    const shot=async suffix=>{
      if(out)await p.locator('#timeline').screenshot({path:path.join(out,'harborwatch-'+suffix+'.png')});
    };
    const art=()=>p.evaluate(()=>$('tlCanvas').toDataURL());
    const canvas=p.locator('#tlCanvas');
    const stop=async()=>{if(await p.locator('#tlPlay').textContent()==='暂停')await click('Play')};
    const gesture=async(x,y,x2=x,y2=y)=>{
      await canvas.scrollIntoViewIfNeeded();
      const b=await canvas.boundingBox();
      const move=(x,y)=>p.mouse.move(b.x+x*b.width/320,b.y+y*b.height/128);
      await move(x,y);await p.mouse.down();await move(x2,y2);await p.mouse.up();
    };
    // Demo is a normal pack. Exporting with scene tools on does not bake guides into it.
    assert.match(original,/^format = 10\nid = aw_harborwatch/);
    assert.equal(original.match(/^creature\[/gm).length,12);
    assert.match(original,/^blend = 4$/m);
    assert.equal(await val('Angle'),'-46');
    await scrub(7);const swung=await art();await click('Combat');
    assert.notEqual(await art(),swung);
    await click('Combat');assert.equal(await art(),swung);
    await tool('spin');await shot('preview');
    await p.setViewportSize({width:390,height:920});await shot('narrow');
    assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=390));
    await p.setViewportSize({width:1392,height:1050});
    await tool('move');
    const pack=await get('zip','aw_harborwatch.zip'),ink=pack['aw_harborwatch/tiles.png'];
    assert.deepEqual([ink.readUInt32BE(16),ink.readUInt32BE(20)],[192,144]);
    assert.equal(pack['aw_harborwatch/aw-ascii.txt'].toString(),original);
    await p.locator('#workshop summary').click();
    const ws=await get('workshopZip','aw_harborwatch-workshop.zip');
    assert.match(ws['aw_harborwatch/info.txt'].toString(),/AW Classic ASCII 0\.15\+/);
    assert.deepEqual(ws['aw_harborwatch/tiles.png'],ink);
    assert.equal(ws['aw_harborwatch/aw-ascii.txt'].toString(),original);
    assert.equal(await restore(original),12);assert.equal(await text(),original);
    await pick('combat:attack');await click('Blend');
    await p.waitForFunction(()=>$('tlPlay').textContent==='播放');
    assert.equal(await val('Scrub'),'4');
    assert.match(await p.locator('#tlNote').textContent(),/模拟切换/);
    assert.equal(await text(),original);
    await edit('blend',13);assert.equal(await text(),original);
    await edit('blend',9);assert.match(await text(),/^blend = 9$/m);
    await click('Undo');assert.equal(await text(),original);
    await select('Trail','4');assert.match(await val('Track'),/trail:4/);
    await click('Undo');assert.equal(await text(),original);
    await scrub(1);await click('Split');
    assert.equal((await current()).keys[1].angle,-34);
    await click('Undo');assert.equal(await text(),original);
    await pick('part:wings');await tool('link');await scrub(6);await shot('duck');
    await tool('move');
    await pick('action:walk');const plain=await art();
    await select('Ground','ramp');assert.notEqual(await art(),plain);
    assert.equal(await text(),original);
    await select('Contact','stairs');assert.match(await val('Track'),/contact:stairs/);
    await click('Undo');assert.equal(await text(),original);
    const invalid=[
      'creature=0:5:0:0:181:100','creature=0:5:0:0:-181:100','creature=0:5:0:0:35',
      'creature=0:5:0:0:10:0','creature=0:5:0:0:10:24','creature=0:5:0:0:10:201',
      'creature=0:5:0:0:10:100:1','creature[pivot:17x0]=1','creature[pivot:9x-1]=2',
      'creature[part:weapon,trail:0]=1','creature[part:weapon,trail:5]=1','creature[trail:2]=1',
      'creature[part:weapon,action:walk,trail:2]=1','creature[part:weapon,combat:parry,trail:2]=1',
      'creature[part:wings,contact:floor]=1','creature[part:feet,contact:lake]=2',
      'creature[part:feet,pose:fly,contact:floor]=1','blend=13\ncreature=1',
      'creature=1\ncreature[pivot:6x5]=2','creature[part:weapon,trail:2]=1\ncreature[part:weapon]=3'
    ];
    const rejected=await p.evaluate(lines=>{
      const accepted=[];
      for(const line of lines){
        try{restoreProject('format = 10\nid = reject\ntile = 16\n'+line+'\n');accepted.push(line)}catch{}
      }
      for(const line of ['creature=1:1:0:0:0:100','creature[pivot:2x6]=1','blend=0\ncreature=1']){
        try{restoreProject('format = 9\nid = reject\ntile = 16\n'+line+'\n');accepted.push(line)}catch{}
      }
      return accepted;
    },invalid);
    assert.deepEqual(rejected,[]);assert.equal(await text(),original);
    const demo=lines=>'format = 10\nid = sample\ntile = 16\n'+lines+'\n';
    await restore(demo('creature=0:4:0:0:170:100,1:4:0:0:-170:200,2:4:0:0'));
    assert.deepEqual(await p.evaluate(()=>[2,6].map(t=>{
      const {angle,scale}=samplePose(rules.get('creature'),t);return [angle,scale];
    })),[[-180,150],[-85,150]]);
    await restore(demo('creature[pivot:4x4]=0:6:1:2:90:150\ncreature[part:wings,pivot:8x4,parent:body]=1:6:0:2:45:160\ncreature[part:hindlegs,parent:body,contact:ground]=2:6:0:0'));
    assert.deepEqual(await p.evaluate(()=>{
      const list=wardrobe.clip($('tlTrack').value);
      const ps=poseAt(list,6,{ground:'ramp',walk:true});
      return Object.fromEntries(list.map(({part},i)=>{
        const {x,y,angle,scale}=ps[i];return [part,[x,y,angle,scale]];
      }));
    }),{body:[1,2,90,150],wings:[-6,8,135,200],hindlegs:[-9,-8,90,150]});
    // Old project, static PNG. Bind two layers visually and then undo to original bytes.
    await restore('format = 8\nid = sample\ntile = 16\ncreature=0\ncreature[part:wings]=1\n');
    const flat=await text();
    await pick('part:wings');await tool('pin');await gesture(184,64);
    assert.match(await val('Track'),/pivot:12x8/);
    assert.equal((await current()).kind,'single');
    await tool('link');await gesture(178,64,160,64);
    assert.equal(await val('Parent'),'body');
    await tool('spin');await gesture(209,64,182,100);
    assert.ok(Number(await val('Angle'))>65&&Number(await val('Angle'))<115);
    assert.ok(Number(await val('Scale'))>115);
    await edit('tlAngle',179);await edit('tlScale',197);
    assert.match(await text(),/:179:197$/m);
    await edit('tlScale',210);assert.equal(await val('Scale'),'197');
    for(let n=0;n<5;n++)await click('Undo');
    assert.equal(await text(),flat);
    await tool('move');
    const buttons=p.locator('#tlPresets button');
    assert.equal(await buttons.count(),8);
    for(let i=0;i<8;i++){
      await buttons.nth(i).click();await stop();
      const row=await current();assert.ok(row.keys.length>=3);
      assert.ok(row.frames.every(tile=>tile===1));
      assert.match(await text(),/^format = 10/);
      await click('Undo');assert.equal(await text(),flat);
    }
    assert.deepEqual(Buffer.from(await p.evaluate(()=>Array.from(bytes))),ink);
    assert.deepEqual(errors,[]);
    console.log('PASS format 10 Harborwatch | 12 tracks, rotation, inherited scale, mixed keys, trails, contact, transitions, pivot and link gestures, 8 presets, undo, narrow viewport, Workshop and ZIP CRC32');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});

