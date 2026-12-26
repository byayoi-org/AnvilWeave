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
    await p.click('#riverDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_riverwing');
    const original=await text();
    const shot=async suffix=>{
      if(out)await p.locator('#timeline').screenshot({path:path.join(out,'riverwing-'+suffix+'.png')});
    };
    const rows=()=>p.locator('#tlRows .tlRow > button').allTextContents();
    const val=id=>p.locator('#tl'+id).inputValue();
    const edit=async(id,value)=>{
      const el=p.locator('#tl'+id);await el.fill(String(value));await el.press('Tab');
    };
    assert.deepEqual(await rows(),['翅膀','身体','面部']);
    await shot('preview');
    await p.setViewportSize({width:390,height:920});
    await shot('narrow');
    await p.setViewportSize({width:1392,height:1050});
    const pack=await get('zip','aw_riverwing.zip');
    const ink=pack['aw_riverwing/tiles.png'];
    assert.deepEqual([ink.readUInt32BE(16),ink.readUInt32BE(20)],[192,144]);
    assert.equal(pack['aw_riverwing/aw-ascii.txt'].toString(),original);
    assert.match(original,/^format = 9\nid = aw_riverwing/);
    assert.equal(original.match(/^creature\[/gm).length,19);
    await p.locator('#workshop summary').click();
    const ws=await get('workshopZip','aw_riverwing-workshop.zip');
    assert.match(ws['aw_riverwing/info.txt'].toString(),/AW Classic ASCII 0\.14\+/);
    assert.deepEqual(ws['aw_riverwing/tiles.png'],ink);
    assert.equal(ws['aw_riverwing/aw-ascii.txt'].toString(),original);
    assert.equal(await restore(original),19);
    assert.equal(await text(),original);

    const click=id=>p.locator('#tl'+id).click();
    const select=(id,v)=>p.selectOption('#tl'+id,v);
    const scrub=n=>p.locator('#tlScrub').evaluate((el,n)=>{el.value=n;el.dispatchEvent(new Event('input'))},n);
    const current=()=>p.evaluate(()=>rules.get($('tlTrack').value));
    const matrix=(key,tick)=>p.evaluate(([key,t])=>{
      const list=wardrobe.clip(key),pose=poseAt(list,t);
      return Object.fromEntries(list.map((r,i)=>[r.part,[pose[i].tile,pose[i].x,pose[i].y]]));
    },[key,tick]);
    const initial=await val('Track');
    assert.equal(initial,'creature[race:BIRD_DUCK,pose:fly,span:3x3,part:body]');
    assert.deepEqual(await matrix(initial,0),{body:[0,0,1],face:[3,0,1],wings:[6,0,1]});
    assert.deepEqual(await matrix(initial,5),{body:[0,0,-2],face:[3,1,-1],wings:[9,0,-2]});
    assert.deepEqual(await matrix(initial,8),{body:[0,0,-3],face:[3,0,-3],wings:[9,0,-4]});
    assert.deepEqual(await matrix(initial,20),await matrix(initial,0));
    assert.equal(await p.locator('#tlParent').isDisabled(),true);
    await click('Forward');assert.equal(await val('Scrub'),'5');assert.equal(await val('Y'),'-2');
    await click('Back');
    await scrub(2);await click('Split');
    assert.deepEqual((await current()).keys.slice(0,2),[{ticks:2,x:0,y:1},{ticks:3,x:0,y:0}]);
    await click('Undo');assert.equal(await text(),original);
    await click('Duplicate');assert.equal((await current()).frames.length,5);
    await edit('X',4);await edit('Y',-3);await edit('Ticks',9);await edit('Tile',3);
    assert.deepEqual((await current()).keys[1],{ticks:9,x:4,y:-3});
    assert.equal((await current()).frames[1],3);
    await click('Later');assert.equal((await current()).frames[2],3);
    await click('Earlier');await click('Remove');assert.equal(await text(),original);
    await edit('X',17);assert.equal(await text(),original);assert.match(await p.locator('#tlNote').innerText(),/16/);
    await edit('Ticks',0);assert.equal(await text(),original);assert.match(await p.locator('#tlNote').innerText(),/1200/);
    await edit('Tile',11);assert.equal(await text(),original);
    await p.locator('#tlRows .tlRow:first-child .tlLane button').nth(1).click();
    assert.match(await val('Track'),/part:wings/);
    assert.equal(await val('Parent'),'body');
    await select('Parent','');assert.equal(await val('Parent'),'');
    assert.deepEqual((await matrix(initial,5)).wings,[9,0,0]);
    await click('Undo');assert.equal(await text(),original);
    await select('Loop','once');assert.match(await val('Track'),/play:once/);
    const changed=await text();
    await restore(changed);assert.equal(await text(),changed);
    assert.equal(await p.locator('#tlUndo').isDisabled(),true);
    await restore(original);
    await click('Guides');
    await p.locator('#tlCanvas').press('ArrowRight');
    assert.equal(await val('X'),'1');await click('Undo');assert.equal(await text(),original);
    const box=await p.locator('#tlCanvas').boundingBox(),x=box.x+box.width/2,y=box.y+box.height/2;
    await p.mouse.move(x,y);await p.mouse.down();await p.mouse.move(x+20,y+10,{steps:4});await p.mouse.up();
    assert.ok(+await val('X')>0&&+await val('Y')>1);
    await click('Undo');assert.equal(await text(),original);
    await click('Play');await p.waitForFunction(()=>Number($('tlScrub').value)>1);
    await click('Play');assert.equal(await text(),original);
    const choices=await p.locator('#tlTrack option').evaluateAll(nodes=>nodes.map(n=>n.value));
    for(const k of choices){
      await select('Track',k);
      assert.equal(await val('Track'),k);
      assert.equal(await p.evaluate(()=>selection()),k);
    }
    const pick=async name=>select('Track',choices.find(k=>k.includes(name)));
    await pick('pose:dead');assert.deepEqual(await rows(),['身体']);
    await pick('pose:swim');assert.ok((await rows()).length>=3);
    await pick('phase:recover');assert.equal(await val('Loop'),'once');
    await click('Play');
    await p.waitForFunction(()=>$('tlPlay').textContent==='播放');
    assert.equal(await val('Scrub'),'5');
    assert.equal(await text(),original);
    await p.evaluate(()=>{
      window.stages=[];
      const observe=new MutationObserver(()=>{
        const s=$('tlNote').textContent;
        if(s.startsWith('慢放'))window.stages.push(s.split(' · ')[1]);
      });
      observe.observe($('tlNote'),{childList:true});
    });
    await click('Combo');
    await p.waitForFunction(()=>$('tlPlay').textContent==='播放');
    assert.deepEqual(await p.evaluate(()=>window.stages),['起手','出招','收势']);
    assert.match(await val('Track'),/phase:recover/);
    assert.equal(await val('Scrub'),'5');
    assert.equal(await text(),original);
    await pick('bone:HD');assert.equal(await p.evaluate(()=>$(actorFields.bone).value),'HD');
    // Invalid imports are rejected before resetting the existing project.
    const bad=await p.evaluate(()=>{
      const invalid=[
        'creature[pose:wat]=0','citizen[pose:dead]=0','creature[pose:dead,part:torso]=0',
        'creature[pose:dead,phase:windup]=0','creature[bone:HD,missing:HD]=0',
        'creature[phase:windup,action:sleep]=0','creature[phase:strike,combat:parry]=0',
        'creature[part:tail,parent:tail]=0','creature[part:face,parent:tail]=0',
        'citizen[parent:face]=0','creature[play:once]=0,1@4','citizen[play:forever]=1:12:0:0',
        'citizen=0:0:0:0','citizen=0:1201:0:0','citizen=0:4:-17:0','creature=1:2:0:17',
        'creature=1:2:0','creature=1:2:0:0,','creature='+Array(33).fill('0:4:0:0').join(','),
        'wall=1:4:0:0'
      ];
      const accepted=[];
      for(const line of invalid){
        try{restoreProject('format = 9\nid = reject\ntile = 16\n'+line+'\n');accepted.push(line)}catch{}
      }
      return accepted;
    });
    assert.deepEqual(bad,[]);assert.equal(await text(),original);
    const demo=body=>'format = 9\nid = sample\ntile = 16\n'+body+'\n';
    const chain=demo('creature=1:2:0:0,2:2:16:-8\ncreature[part:wings,parent:body]=3:1:8:-4\ncreature[part:tail,parent:wings]=4\ncreature[missing:HD,part:face,parent:body]=5');
    await restore(chain);
    assert.deepEqual((await matrix('creature',1)).tail,[4,16,-8]);
    assert.deepEqual((await matrix('creature',2)).tail,[4,24,-12]);
    assert.equal(await restore(demo('creature[part:tail,parent:wings]=4:2:0:0,5:2:-1:-3')),1);
    const orphan=await val('Track');
    assert.deepEqual((await matrix(orphan,1)).tail,[4,0,-1]);
    await restore(demo('citizen[play:once]=0:4:0:0,1:4:0:-2'));
    assert.deepEqual((await matrix(await val('Track'),100)).body,[1,0,-2]);
    await restore(demo('citizen='+Array(32).fill('0:4:0:0').join(',')));
    assert.equal(await p.locator('#tlDuplicate').isDisabled(),true);
    await restore('format = 6\nid = plain\ntile = 16\ncreature = 0\n');
    const plain=await text();await click('Float');
    assert.match(await text(),/^format = 9/);assert.equal((await current()).frames.length,4);
    await click('Undo');assert.equal(await text(),plain);
    await restore(original);assert.equal(await text(),original);

    assert.deepEqual(errors,[]);
    console.log('PASS format 9 Riverwing | 19 tracks, poses and joint transforms, parent fallback, three-phase attack rehearsal, absent head, corpse filter, playback, split, drag and undo, rollback, old pack upgrade, Workshop and ZIP CRC32');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
