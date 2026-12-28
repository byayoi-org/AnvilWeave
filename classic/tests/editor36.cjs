// Offline theme tests. The scene uses a local layout, not a captured game map.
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
    p.setDefaultTimeout(6100);
    const errors=[];
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack.slice(0,700))});
    p.on('console',m=>{if(m.type()==='error'){errors.push(m.text());console.error(m.text().slice(0,240))}});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    const save=async id=>{
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]).catch(async e=>{console.error(id,await message(), await number(), await p.inputValue('#kpId'));throw e});
      return fs.readFileSync(await download.path());
    };
    const zipFiles=buffer=>{
      const files=new Map();
      for(let i=0;buffer.readUInt32LE(i)===0x04034b50;){
        assert.equal(buffer.readUInt16LE(i+8),0);
        const n=buffer.readUInt16LE(i+26),start=i+30+n+buffer.readUInt16LE(i+28);
        const end=start+buffer.readUInt32LE(i+18);
        files.set(buffer.subarray(i+30,i+30+n).toString('utf8'),buffer.subarray(start,end));
        i=end;
      }
      return files;
    };
    const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#keepMaker';
    const fresh=async()=>{
      await p.goto(url);
      await p.reload();
      await p.waitForFunction(()=>$('keepMaker').open&&$('kpList').children.length===4&&$('kpHeading').textContent);
    };
    const file=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const put=async (key,data)=>{
      await p.setInputFiles('#kp'+key,data);
      await p.waitForFunction(()=>!$('keepMaker').querySelector('.kpBody').inert);
    };
    const select=(name,n)=>p.selectOption('#kp'+name,String(n));
    const snapshot=()=>p.evaluate(()=>$('kpView').toDataURL());
    const message=()=>p.textContent('#keepInfo');
    const shot=async suffix=>{
      if(out)await p.locator('#keepMaker').screenshot({path:path.join(out,'fx-keep'+suffix+'.png')});
    };
    const deliver=(name,buf)=>{
      if(!out)return;
      const target=path.join(out,name);
      if(fs.existsSync(target))assert.ok(fs.readFileSync(target).equals(buf),'Frozen package differs: '+name);
      else fs.writeFileSync(target,buf);
    };
    await fresh();
    const click=key=>p.click('#kp'+key),at=n=>p.click('#kpList button:nth-child('+n+')');
    const number=()=>p.locator('#kpList button').count();
    const readScope=()=>p.inputValue('#kpScope');
    const gap=value=>p.evaluate(v=>{const e=$('kpGap');e.value=v;e.dispatchEvent(new Event('input'))},value);
    const initial=await snapshot(),packs=new Map(),variant=new Set();
    let ordinary,workshop,one,config,sheet;
    for(const k of ['vault','frost','grove','ember']){
      const id=k==='vault'?'aw_keep':'aw_keep_'+k;
      if(k!=='vault'){await select('Theme',k);await click('Build')}
      assert.equal(await p.inputValue('#kpId'),id);
      await shot(k==='vault'?'':'-'+k);
      const zip=await save('kpZip'),full=await save('kpWorkshop'),a=zipFiles(zip),b=zipFiles(full);
      const text=a.get(id+'/aw-ascii.txt').toString(),png=a.get(id+'/tiles.png');
      assert.equal(a.size,2);assert.equal(b.size,4);
      assert.deepEqual(b.get(id+'/tiles.png'),png);
      assert.equal(b.get(id+'/aw-ascii.txt').toString(),text);
      assert.equal(text,await p.evaluate(id=>keepText(id),id));
      assert.match(text,/^format = 10\n/);
      assert.equal(text.split('\n').filter(k=>k.startsWith('keep[')).length,67);
      assert.equal((text.match(/@3/g)||[]).length,6);
      assert.doesNotMatch(text,/citadel\[|decor\[|rooms\[/);
      assert.match(b.get(id+'/info.txt').toString(),/AW Classic ASCII 0\.36\+/);
      assert.equal(png.readUInt32BE(16),128);assert.equal(png.readUInt32BE(20),192);
      deliver(id+'.zip',zip);deliver(id+'-workshop.zip',full);deliver(id+'-cover.png',b.get(id+'/preview.png'));
      packs.set(k,zip);variant.add(png.toString('base64'));
      if(k==='vault'){ordinary=zip;workshop=full;config=text;sheet=png}
    }
    assert.equal(variant.size,4);
    await fresh();
    assert.ok((await save('kpSheet')).equals(sheet));
    const layerZip=await save('kpParts'),layers=zipFiles(layerZip);
    assert.deepEqual([...layers.keys()],['floor-01.png','floor-02.png','floor-03.png','roof.png']);
    deliver('keep-layers.zip',layerZip);deliver('fx-keep-view.png',await save('kpSnap'));
    await select('Scope','art');assert.equal(await p.inputValue('#kpId'),'aw_keep_art');
    one=await save('kpZip');const singleWorkshop=await save('kpWorkshop'),compact=zipFiles(one);
    const lines=compact.get('aw_keep_art/aw-ascii.txt').toString();
    assert.equal(lines,'format = 10\nid = aw_keep_art\nname = Keep\ntile = 8x12\n\n'+
      'keep[kind:floor,size:7x5,level:1] = 0\nkeep[kind:floor,size:7x5,level:2] = 35\n'+
      'keep[kind:floor,size:7x5,level:3] = 70\nkeep[kind:cap,size:7x5] = 105\n');
    const simple=compact.get('aw_keep_art/tiles.png');
    assert.equal(simple.readUInt32BE(16),56);assert.equal(simple.readUInt32BE(20),240);
    deliver('aw_keep_art.zip',one);deliver('aw_keep_art-workshop.zip',singleWorkshop);
    deliver('aw_keep_art-cover.png',zipFiles(singleWorkshop).get('aw_keep_art/preview.png'));
    const assembled=await p.evaluate(async images=>{
      const c=canvasOf(56,240);
      for(const [i,data] of images.entries()){
        const b=await createImageBitmap(new Blob([Uint8Array.from(data)],{type:'image/png'}));
        c.getContext('2d').drawImage(b,0,60*i);b.close();
      }
      return [...new Uint8Array(await(await toPng(c)).arrayBuffer())];
    },[...layers.values()].map(b=>[...b]));
    assert.ok(simple.equals(Buffer.from(assembled)));
    const views=new Set();
    for(let n=0;n<4;n++){views.add(await snapshot());await click('Right')}
    assert.equal(views.size,4);assert.ok(await snapshot()===initial);
    await click('Left');await click('Hide');const open=await snapshot();assert.ok(!views.has(open));
    await at(2);await click('Cut');const cut=await snapshot();assert.ok(cut!==open);
    await gap(1.52);assert.ok(cut!==await snapshot());await shot('-cut');
    assert.ok(one.equals(await save('kpZip')));
    const draft=await save('kpSave'),view=await snapshot();deliver('keep-demo.json',draft);
    await fresh();await put('Draft',file('keep.json',draft,'application/json'));
    assert.equal(await readScope(),'art');assert.ok(view===await snapshot());
    assert.ok((await save('kpRaw')).equals(layers.get('floor-02.png')));
    for(const change of [d=>d.levels.push(d.levels[0]),d=>d.levels[3].png='bad',d=>d.w=6,d=>d.h=17,d=>d.active=-1,
      d=>d.preset='unknown',d=>d.turn=4,d=>d.levels[0].cap=true,d=>d.levels=[]]){
      const bad=JSON.parse(draft.toString());change(bad);
      await put('Draft',file('broken.json',Buffer.from(JSON.stringify(bad)),'application/json'));
      assert.ok(await p.isVisible('#keepInfo.bad'));assert.ok(view===await snapshot());
    }
    await at(1);const first=await save('kpRaw');await click('Copy');
    assert.equal(await number(),5);assert.ok(first.equals(await save('kpRaw')));
    await click('Clear');await click('Zip');assert.match(await message(),/为空/);
    const board=p.locator('#kpBoard');await board.focus();await p.keyboard.press('Enter');
    const edited=await save('kpRaw');assert.ok(!first.equals(edited));await at(1);assert.ok(first.equals(await save('kpRaw')));
    await at(2);await click('Undo');await click('Redo');assert.ok(edited.equals(await save('kpRaw')));
    await click('Up');await at(2);assert.ok((await save('kpRaw')).equals(layers.get('floor-02.png')));
    await at(3);assert.ok(edited.equals(await save('kpRaw')));await click('Down');await click('Remove');
    assert.equal(await number(),4);assert.ok(one.equals(await save('kpZip')));
    await at(4);assert.ok(await p.isDisabled('#kpCopy'));await click('Remove');
    assert.doesNotMatch(zipFiles(await save('kpZip')).get('aw_keep_art/aw-ascii.txt').toString(),/kind:cap/);
    await click('Roof');assert.equal(await number(),4);
    await fresh();await select('Scope','art');
    const images=[...layers].map(([name,data])=>file(name,data,'image/png')).reverse();
    await put('Image',images);assert.ok(one.equals(await save('kpZip')));
    await put('Image',[images[1],file('bad.png',Buffer.from('bad'),'image/png')]);
    assert.ok(await p.isVisible('#keepInfo.bad'));assert.ok(one.equals(await save('kpZip')));
    await put('Image',images[0]);assert.ok((await save('kpRaw')).equals(layers.get('roof.png')));
    await click('Undo');assert.ok(one.equals(await save('kpZip')));
    const box=await board.boundingBox();
    await p.mouse.move(box.x+1,box.y+1);await p.mouse.down();
    await p.mouse.move(box.x+box.width-2,box.y+box.height-2,{steps:4});await p.mouse.up();
    assert.ok(!(await save('kpRaw')).equals(first));await click('Undo');assert.ok(first.equals(await save('kpRaw')));
    await p.fill('#kpW','17');await click('Build');assert.match(await message(),/16/);
    await p.fill('#kpW','3');await p.fill('#kpH','3');await click('Build');
    assert.match(await p.textContent('#kpHeading'),/24 × 36/);
    for(let i=0;i<2;i++)await click('Remove');
    assert.equal(await number(),2);assert.ok(await p.isDisabled('#kpRemove'));
    assert.match(zipFiles(await save('kpZip')).get('aw_keep_art/aw-ascii.txt').toString(),/size:3x3/);
    await select('Scope','all');
    await p.fill('#kpW','16');await p.fill('#kpH','16');await click('Build');
    for(let i=0;i<7;i++)await click('New');
    assert.equal(await number(),9);assert.ok(await p.isDisabled('#kpNew'));assert.ok(await p.isDisabled('#kpCopy'));
    const maximum=await save('kpZip'),max=zipFiles(maximum),txt=max.get('aw_keep/aw-ascii.txt').toString();
    assert.match(txt,/keep\[kind:floor,size:16x16,level:8\] = 1872/);
    assert.match(txt,/keep\[kind:cap,size:16x16\] = 2128/);assert.doesNotMatch(txt,/size:7x5/);
    assert.equal(max.get('aw_keep/tiles.png').readUInt32BE(20),1788);
    await click('Use');await p.waitForFunction(()=>manifest?.id==='aw_keep');
    assert.equal(await p.evaluate(()=>rules.size),72);
    for(const pack of [one,ordinary,workshop]){
      await fresh();await p.setInputFiles('#keepArchive',file('keep.zip',pack));
      await p.waitForFunction(()=>manifest?.id?.startsWith('aw_keep'));
      assert.equal(await p.evaluate(()=>manifest.text),pack===one?lines:config);
      assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.36\+/);
    }
    const key='keep[kind:floor,size:7x5,level:1]';
    await p.evaluate(k=>selectRule(k),key);assert.equal(await p.isVisible('[data-mode=animation]'),false);
    await p.evaluate(()=>selectRule('keep[kind:gate,axis:EW,state:opening]'));assert.equal(await p.isVisible('[data-mode=animation]'),true);
    for(const bad of ['kind:floor,size:7x5,level:0','kind:floor,size:7x5,level:9','kind:floor,size:2x5,level:1',
      'kind:cap,size:7x5,level:1','kind:floor,size:7x5','kind:wall,mask:16','kind:roof,mask:01',
      'kind:tier,part:upper','kind:gate,axis:N,state:opening','kind:gate,axis:NS,state:raised',
      'kind:condition,state:repairing,alpha:0','kind:condition,state:damaged,state:critical']){
      await assert.rejects(p.evaluate(t=>restoreProject(t),config.replace(key,'keep['+bad+']')),bad);
    }
    for(const invalid of [config.replace('format = 10','format = 9'),config.replace(' = 80\n',' = 90\n'),
      config.replace(' = 0\n',' = 0,1@3\n'),config.replace(' = 64\n',' = 64|65\n'),
      config+'keep[mask:0,kind:wall,alpha:148] = 17\n'])await assert.rejects(p.evaluate(t=>restoreProject(t),invalid));
    assert.equal(await p.evaluate(()=>manifest.text),config);
    await fresh();await p.click('#packDoctor summary');
    const check=async items=>{
      await p.setInputFiles('#checkFiles',items);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const zip of [...packs.values(),workshop,one,maximum])assert.match(await check([file('keep.zip',zip)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([file('vault.zip',ordinary),file('grove.zip',packs.get('grove'))]),/通过 0 · 提醒 2 · 待修复 0/);
    await p.setViewportSize({width:375,height:900});await fresh();
    assert.ok(await p.evaluate(()=>$('keepMaker').scrollWidth<=$('keepMaker').clientWidth+1));
    assert.ok(!errors.length,errors[0]);
    console.log('PASS Keep 67 rules, four presets, standalone floor + roof, drawing, copy and move, undo, reassembly, 4 rotations, cutaway, roof, spacing, project restore, 3x3 to 16x16, 8 floors, ZIP checks');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,1300));process.exitCode=1});
