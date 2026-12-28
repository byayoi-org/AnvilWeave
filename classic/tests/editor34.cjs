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
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]);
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
    const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#estateMaker';
    const fresh=async()=>{
      await p.goto(url);
      await p.reload();
      await p.waitForFunction(()=>$('estateMaker').open&&$('esTile').options.length===224&&$('esCurrent').textContent);
    };
    const file=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const put=async (key,data)=>{
      await p.setInputFiles('#es'+key,data);
      await p.waitForFunction(()=>!$('estateMaker').querySelector('.esBody').inert);
    };
    const select=(name,n)=>p.selectOption('#es'+name,String(n));
    const theme=k=>p.click('#esThemes [data-theme="'+k+'"]');
    const screenshot=()=>p.evaluate(()=>$('esMap').toDataURL());
    const message=()=>p.textContent('#estateInfo');
    function write(name,bytes){
      if(!out)return;
      const f=path.join(out,name);
      if(fs.existsSync(f))assert.ok(fs.readFileSync(f).equals(bytes),'Frozen artifact differs: '+name);
      else fs.writeFileSync(f,bytes);
    }
    await fresh();
    const shot=async key=>{
      if(out)await p.locator('#estateMaker').screenshot({path:path.join(out,'fx-estate'+key+'.png')});
    };
    await shot('');
    const batch=await save('esBatch'),files=zipFiles(batch),variants=new Set();
    assert.equal(files.size,8);
    write('aw_estate-collection.zip',batch);
    const ordinary=files.get('aw_estate.zip'),workshop=files.get('aw_estate-workshop.zip');
    assert.deepEqual(await save('esZip'),ordinary);assert.deepEqual(await save('esWorkshop'),workshop);
    const sheet=await save('esSheet'),scene=await save('esSnap');
    if(out)fs.writeFileSync(path.join(out,'fx-estate-scene.png'),scene);
    const config=zipFiles(ordinary).get('aw_estate/aw-ascii.txt').toString();
    for(const k of ['vault','grove','ember','frost']){
      const id=k==='vault'?'aw_estate':'aw_estate_'+k;
      const zip=files.get(id+'.zip'),full=files.get(id+'-workshop.zip');
      const a=zipFiles(zip),b=zipFiles(full),png=a.get(id+'/tiles.png'),cover=b.get(id+'/preview.png');
      assert.equal(a.size,2);assert.equal(b.size,4);
      assert.deepEqual(b.get(id+'/tiles.png'),png);
      assert.deepEqual(a.get(id+'/aw-ascii.txt'),b.get(id+'/aw-ascii.txt'));
      const text=a.get(id+'/aw-ascii.txt').toString();
      assert.equal(text,await p.evaluate(([id,k])=>estateText(id,k),[id,k]));
      assert.match(text,/^format = 10\n/);
      assert.match(b.get(id+'/info.txt').toString(),/AW Classic ASCII 0\.34\+/);
      assert.equal(text.split('\n').filter(s=>s.includes('[')).length,217);
      assert.equal(text.split('\n').filter(s=>s.includes('kind:footprint')).length,64);
      assert.doesNotMatch(text,/kind:trim|kind:work,|kind:station/);
      assert.equal(png.readUInt32BE(16),128);assert.equal(png.readUInt32BE(20),324);
      assert.equal(cover.readUInt32BE(16),512);assert.equal(cover.readUInt32BE(20),512);
      write(id+'.zip',zip);write(id+'-workshop.zip',full);write(id+'-cover.png',cover);
      variants.add(png.toString('base64'));
      await theme(k);
      if(k!=='vault')await shot('-'+k);
      assert.equal(await p.textContent('#esPack'),id+'.zip');
      const inherited=await p.evaluate(k=>{
        const a=estateSheet(k).getContext('2d').getImageData(0,0,128,192).data,b=decorSheet(k).getContext('2d').getImageData(0,0,128,192).data;
        return a.every((value,i)=>value===b[i]);
      },k);
      assert.ok(inherited);
    }
    assert.equal(variants.size,4);
    assert.deepEqual(await save('esWorkshop'),files.get('aw_estate_frost-workshop.zip'));
    await theme('vault');assert.deepEqual(zipFiles(ordinary).get('aw_estate/tiles.png'),sheet);
    const initial=await screenshot(),rooms=new Set();
    for(const room of ['Bedroom','Dormitory','DiningHall','Office','Tomb','Barracks','MeetingHall']){
      await select('Room',room);rooms.add(await screenshot());
      assert.equal(await p.isEnabled('#esTier'),room==='MeetingHall');
    }
    assert.equal(rooms.size,7);
    const levels=new Set();
    for(const n of [0,264,265,266]){await select('Tier',n);levels.add(await screenshot())}
    assert.equal(levels.size,4);
    await select('Room','DiningHall');assert.equal(await screenshot(),initial);
    await select('Action',2);assert.notEqual(await screenshot(),initial);
    await select('Action',0);assert.notEqual(await screenshot(),initial);
    await select('Action',1);assert.equal(await screenshot(),initial);
    await p.click('#esPlay');await p.waitForFunction(s=>$('esMap').toDataURL()!==s,initial);await p.click('#esPlay');
    const cell=async(x,y,button='left')=>{
      await p.locator('#esMap').scrollIntoViewIfNeeded();
      const box=await p.locator('#esMap').boundingBox();
      await p.mouse.click(box.x+box.width*(x+.5)/22,box.y+box.height*(y+.5)/11,{button});
    };
    await cell(21,4);assert.equal(await p.inputValue('#esTile'),'336');
    await select('Brush',288);await cell(17,2);assert.match(await p.textContent('#esHint'),/空地/);
    await cell(13,3);await cell(13,3,'right');assert.equal(await p.inputValue('#esTile'),'288');
    await cell(13,2);await cell(13,3,'right');assert.equal(await p.inputValue('#esTile'),'289');
    await cell(13,2,'right');assert.equal(await p.inputValue('#esTile'),'292');
    await p.click('#esReset');await select('Brush','pick');
    const sample=async transparent=>Buffer.from(await p.evaluate(async transparent=>{
      const c=canvasOf(40,60),g=c.getContext('2d');
      if(!transparent){
        g.fillStyle='#21e9ae';g.fillRect(0,0,40,60);g.fillStyle='#ff7744';g.fillRect(0,0,5,5);
      }
      return [...new Uint8Array(await(await toPng(c)).arrayBuffer())];
    },transparent));
    const img=file('custom.png',await sample(false),'image/png');
    await put('Source',img);assert.equal(await p.inputValue('#esColor'),'#21e9ae');
    assert.equal(await p.locator('#esInks button').count(),2);
    await put('Source',file('empty.png',await sample(true),'image/png'));
    assert.match(await message(),/全透明.*已保留/);
    assert.ok(!sheet.equals(await save('esSheet')));
    await p.click('#esDefault');assert.deepEqual(sheet,await save('esSheet'));
    await p.click('#esInks button:nth-child(2)');assert.equal(await p.inputValue('#esColor'),'#ff7744');
    await p.click('#esUnify');await theme('grove');assert.equal(await p.inputValue('#esColor'),'#ff7744');
    await p.fill('#esId','custom');
    await select('Tile',336);await put('File',img);assert.match(await p.textContent('#esSpec'),/40 × 60.*自绘/);
    await p.uncheck('#esThemes [value="vault"]');await p.uncheck('#esThemes [value="frost"]');
    const subset=zipFiles(await save('esBatch'));
    assert.deepEqual([...subset.keys()].sort(),['custom_ember-workshop.zip','custom_ember.zip','custom_grove-workshop.zip','custom_grove.zip']);
    for(const k of ['grove','ember']){
      const entries=zipFiles(subset.get('custom_'+k+'.zip')),png=entries.get('custom_'+k+'/tiles.png');
      const exact=await p.evaluate(async ([k,bytes])=>{
        const base=estateSheet(k,'#ff7744'),g=base.getContext('2d');g.fillStyle='#21e9ae';g.fillRect(0,252,40,60);
        g.fillStyle='#ff7744';g.fillRect(0,252,5,5);
        const bmp=await createImageBitmap(new Blob([Uint8Array.from(bytes)],{type:'image/png'}));
        const a=g.getImageData(0,0,128,324).data;
        g.clearRect(0,0,128,324);g.drawImage(bmp,0,0);bmp.close();
        const b=g.getImageData(0,0,128,324).data;return a.every((v,i)=>v===b[i]);
      },[k,[...png]]);
      assert.ok(exact,k);
    }
    const json=await save('esSave'),changed=await save('esSheet');
    await fresh();await put('Json',file('draft.json',json,'application/json'));
    assert.equal(await p.inputValue('#esId'),'custom');assert.deepEqual(await save('esSheet'),changed);
    assert.deepEqual(zipFiles(await save('esBatch')),subset);
    for(const mutate of [o=>o.area[18]=304,o=>o.area[7]=12,o=>o.checked.push('bad'),o=>o.palette.grove='oops',o=>o.art.push(o.art[0]),o=>o.art[0][1]='bad']){
      const bad=JSON.parse(json.toString());mutate(bad);
      await put('Json',file('damaged.json',Buffer.from(JSON.stringify(bad)),'application/json'));
      assert.match(await message(),/已保留/);
    }
    assert.deepEqual(await save('esSheet'),changed);
    await p.click('#esRestore');assert.doesNotMatch(await p.textContent('#esSpec'),/自绘/);
    await p.uncheck('#esThemes [value="grove"]');await p.uncheck('#esThemes [value="ember"]');
    await p.click('#esBatch');assert.match(await message(),/勾选/);
    await p.check('#esThemes [value="grove"]');await p.fill('#esId','z'.repeat(48));await p.click('#esBatch');
    assert.match(await message(),/48/);
    await p.fill('#esId','custom');await p.click('#esUse');await p.waitForFunction(()=>manifest?.id==='custom_grove');
    assert.equal(await p.evaluate(()=>rules.size),217);
    for(const pack of [ordinary,workshop]){
      await fresh();await p.setInputFiles('#estateArchive',file('estate.zip',pack));
      await p.waitForFunction(()=>manifest?.id==='aw_estate');
      assert.equal(await p.evaluate(()=>manifest.text),config);
      assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.34\+/);
    }
    const key='decor[kind:facade,type:TradeDepot,size:5x5]';
    await p.evaluate(k=>selectRule(k),key);
    assert.equal(await p.isVisible('[data-mode=animation]'),false);
    await p.evaluate(()=>selectRule('decor[kind:use,action:sleep]'));
    assert.equal(await p.isVisible('[data-mode=animation]'),true);
    // Third-party footprints and variable-size facades may be absent in the included themes.
    const customRules=config.replace(key,'decor[size:3x4,kind:facade,type:Workshop]')
      +'decor[kind:footprint,type:RoadDirt,mask:0] = 272\n';
    assert.deepEqual(await p.evaluate(t=>{
      const {next}=parseConfig(t,{naturalWidth:128,naturalHeight:324});
      const k=[...next.keys()].find(k=>k.includes('kind:facade'));
      return [next.size,shapeOf(k).slice(2),brook.title(brook.parse(k))];
    },customRules),[218,['3','4'],'工坊 · 3 × 4']);
    for(const invalid of ['kind:facade,type:TradeDepot','kind:facade,type:TradeDepot,size:33x4','kind:facade,type:Kitchen,size:5x5',
      'kind:style,type:Palace','kind:value,tier:0','kind:value,tier:4','kind:footprint,type:RoadPaved,mask:16',
      'kind:footprint,type:Bridge,mask:01','kind:use,action:read','kind:use,action:sit','kind:use,action:drink,alpha:256']){
      await assert.rejects(p.evaluate(t=>restoreProject(t),config.replace(key,'decor['+invalid+']')),invalid);
    }
    for(const invalid of [config.replace(' = 336\n',' = 348\n'),config.replace(' = 336\n',' = 368\n'),
        config.replace(key,'decor[size:5x5,type:TradeDepot,kind:facade]').replace(' = 336\n',' = 348\n'),
        config.replace(' = 336\n',' = 336,337@4\n'),config.replace('416,417@4','416|417'),
        config.replace(' = 256\n',' = 256,257@4\n'),config+'decor[alpha:5,mask:0,kind:footprint,type:FarmPlot] = 302\n']){
      await assert.rejects(p.evaluate(t=>restoreProject(t),invalid));
    }
    assert.equal(await p.evaluate(()=>manifest.text),config);
    await fresh();await p.click('#packDoctor summary');
    const check=async items=>{
      await p.setInputFiles('#checkFiles',items);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const [n,data] of files)assert.match(await check([file(n,data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([file('vault.zip',ordinary),file('grove.zip',files.get('aw_estate_grove.zip'))]),/通过 0 · 提醒 2 · 待修复 0/);
    await p.setViewportSize({width:375,height:900});await fresh();
    assert.ok(await p.evaluate(()=>$('estateMaker').scrollWidth<=$('estateMaker').clientWidth+1));
    assert.ok(!errors.length,errors[0]);
    console.log('PASS Estate 217 rules, 7 rooms, 4 value states, connected areas, 5x5 facade, actions, PNG sampling, 4 themes and 8 ZIP round trips, draft recovery and batch checks');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,1300));process.exitCode=1});
