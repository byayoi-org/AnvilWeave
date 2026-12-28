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
    const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#decorMaker';
    const fresh=async()=>{
      await p.goto(url);
      await p.reload();
      await p.waitForFunction(()=>$('decorMaker').open&&$('drTile').options.length===144&&$('drHover').textContent);
    };
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const put=async (key,file)=>{
      await p.setInputFiles('#dr'+key,file);
      await p.waitForFunction(()=>!$('decorMaker').querySelector('.drBody').inert);
    };
    const select=(name,n)=>p.selectOption('#dr'+name,String(n));
    const theme=k=>p.click('#drThemes [data-key="'+k+'"]');
    const files={};
    function deliver(name,bytes){
      if(!out)return;
      const f=path.join(out,name);
      if(fs.existsSync(f))assert.ok(fs.readFileSync(f).equals(bytes),'Existing artifact differs: '+name);
      else fs.writeFileSync(f,bytes);
    }
    await fresh();
    let ordinary,workshop,config,sheet,scene;
    const variants=new Set();
    for(const key of ['vault','frost','grove','ember']){
      const id=key==='vault'?'aw_decorum':'aw_decorum_'+key;
      await theme(key);
      assert.equal(await p.inputValue('#drId'),id);
      if(out)await p.locator('#decorMaker').screenshot({path:path.join(out,key==='vault'?'fx-decor.png':'fx-decor-'+key+'.png')});
      const zip=await save('drZip'),full=await save('drWorkshop'),raw=zipFiles(zip),extra=zipFiles(full);
      const text=raw.get(id+'/aw-ascii.txt').toString('utf8'),png=raw.get(id+'/tiles.png');
      assert.equal(raw.size,2);assert.equal(extra.size,4);
      assert.deepEqual(extra.get(id+'/tiles.png'),png);
      assert.equal(extra.get(id+'/aw-ascii.txt').toString(),text);
      assert.equal(text,await p.evaluate(id=>decorText(id),id));
      assert.match(extra.get(id+'/info.txt').toString(),/AW Classic ASCII 0\.33\+/);
      assert.match(text,/^format = 10\n/);
      assert.equal(text.split('\n').filter(line=>line.startsWith('rooms[')).length,69);
      assert.equal(text.split('\n').filter(line=>line.startsWith('decor[')).length,72);
      assert.doesNotMatch(text,/rooms\[kind:(?:work|station|zone)[,\]]/);
      assert.equal(png.readUInt32BE(16),128);assert.equal(png.readUInt32BE(20),192);
      variants.add(png.toString('base64'));
      deliver(id+'.zip',zip);deliver(id+'-workshop.zip',full);deliver(id+'-cover.png',extra.get(id+'/preview.png'));
      if(key==='vault'){
        ordinary=zip;workshop=full;config=text;sheet=png;
        scene=await save('drSnap');
        if(out)fs.writeFileSync(path.join(out,'fx-decor-scene.png'),scene);
      }
      files[key]=zip;
    }
    assert.equal(variants.size,4);
    await theme('vault');
    const snapshot=()=>p.evaluate(()=>drMap.toDataURL());
    const initial=await snapshot();
    assert.deepEqual(await save('drSheet'),sheet);
    for(const [key,alt,orig] of [['Work',0,1],['Action',112,111],['Tier',128,175],['Meal',0,110],['Wall',107,102],['Floor',100,97]]){
      await select(key,alt);assert.notEqual(initial,await snapshot(),key);await select(key,orig);
    }
    assert.equal(initial,await snapshot());

    const frame=await snapshot();
    await p.click('#drPlay');
    await p.waitForFunction(f=>$('drMap').toDataURL()!==f,frame);
    await p.click('#drPlay');await select('Work',0);await select('Work',1);
    const cell=async(x,y,button='left')=>{
      const box=await p.locator('#drMap').boundingBox();
      await p.mouse.click(box.x+(x+.5)*box.width/19,box.y+(y+.5)*box.height/10,{button});
    };
    await p.locator('#drMap').scrollIntoViewIfNeeded();
    await cell(12,2,'right');assert.equal(await p.inputValue('#drTile'),'172');
    await p.click('#drTools [value="169"]');await cell(0,0);
    assert.match(await p.textContent('#decorInfo'),/3 × 3/);
    await p.click('#drTools [value="-1"]');await cell(12,2);
    assert.ok(!scene.equals(await save('drSnap')));
    await p.click('#drUndo');assert.deepEqual(scene,await save('drSnap'));
    await p.click('#drTools [value="15"]');await cell(8,4);
    const changed=await save('drSnap');assert.ok(!changed.equals(scene));
    await p.click('#drReset');assert.deepEqual(scene,await save('drSnap'));
    await p.click('#drUndo');assert.deepEqual(changed,await save('drSnap'));
    await p.fill('#drId','test_lodge');
    await theme('frost');assert.equal(await p.inputValue('#drId'),'test_lodge');
    const recolor=async color=>p.evaluate(v=>{$('drColor').value=v;$('drColor').dispatchEvent(new Event('input'))},color);
    await recolor('#41ef83');
    const custom=await save('drSheet');assert.ok(!variants.has(custom.toString('base64')));
    const png=Buffer.from(await p.evaluate(async()=>{
      const c=canvasOf(24,36),g=c.getContext('2d');
      g.fillStyle='#4444ee';g.fillRect(0,0,24,36);
      return [...new Uint8Array(await(await toPng(c)).arrayBuffer())];
    }));
    await select('Tile',172);await put('File',input('kitchen.png',png,'image/png'));
    assert.match(await p.textContent('#drSpec'),/24 × 36.*自绘/);
    await select('Tile',19);await put('File',input('books.png',png,'image/png'));
    await theme('grove');assert.match(await p.textContent('#drSpec'),/自绘.*2 张/);
    await theme('frost');await recolor('#41ef83');
    const patched=await save('drSheet');
    const changes=await p.evaluate(async a=>{
      const c=canvasOf(128,192),g=c.getContext('2d'),indices=new Set();
      const scan=async bytes=>{
        const bmp=await createImageBitmap(new Blob([Uint8Array.from(bytes)],{type:'image/png'}));
        g.clearRect(0,0,128,192);g.drawImage(bmp,0,0);bmp.close();return g.getImageData(0,0,128,192).data;
      };
      const first=await scan(a[0]),second=await scan(a[1]);
      for(let i=0;i<first.length;i++)if(first[i]!==second[i])indices.add(Math.floor(i/4/128/12)*16+Math.floor(i/4%128/8));
      return [...indices];
    },[[...custom],[...patched]]);
    assert.deepEqual(changes,[19,172,173,174,188,189,190,204,205,206]);
    const json=await save('drSave'),snap=await save('drSnap');
    await fresh();await put('Json',input('draft.json',json,'application/json'));
    assert.equal(await p.inputValue('#drId'),'test_lodge');
    assert.deepEqual(await save('drSheet'),patched);assert.deepEqual(await save('drSnap'),snap);
    for(const mutate of [o=>o.cells[0]=169,o=>o.settings.Action=0.1,o=>o.art[0][1]='bad',o=>o.art.push(o.art[0])]){
      const bad=JSON.parse(json.toString());mutate(bad);
      await put('Json',input('invalid.json',Buffer.from(JSON.stringify(bad)),'application/json'));
      assert.match(await p.textContent('#decorInfo'),/已保留/);
      assert.deepEqual(await save('drSheet'),patched);
    }
    await p.click('#drRestore');await select('Tile',172);await p.click('#drRestore');
    assert.deepEqual(await save('drSheet'),custom);
    await p.click('#drUse');await p.waitForFunction(()=>manifest?.id==='test_lodge');
    assert.equal(await p.evaluate(()=>rules.size),141);
    for(const pack of [ordinary,workshop]){
      await fresh();await p.setInputFiles(pack===workshop?'#decorArchive':'#roomArchive',input('decor.zip',pack));
      await p.waitForFunction(()=>manifest?.id==='aw_decorum');
      assert.equal(await p.evaluate(()=>manifest.text),config);
    }
    const key='decor[kind:shop,type:Kitchen,state:working]';
    await p.evaluate(k=>selectRule(k),key);
    assert.equal(await p.isVisible('[data-mode=animation]'),true);
    assert.equal(await p.inputValue('#selector'),'decor');
    const malformed=['kind:shop,type:kitchen,state:working','kind:shop,type:Kitchen,state:broken','kind:floor,material:glass',
      'kind:meal,action:sleep','kind:threshold,mask:0','kind:seam,mask:16','kind:border,mask:04','kind:trim,tier:4',
      'kind:wall,material:wood,alpha:0','kind:floor,material:wood,alpha:256','kind:serving,group:both,kind:meal'];
    for(const bad of malformed)await assert.rejects(p.evaluate(t=>restoreProject(t),config.replace(key,'decor['+bad+']')),bad);
    for(const invalid of [config.replace('format = 10','format = 9'),config.replace('172,208@4','172,207@4'),
        config.replace('172,208@4','172,224@4'),config.replace(key,'decor[type:Kitchen,kind:shop,state:working]').replace('172,208@4','172,224@4'),config.replace(' = 96\n',' = 96,97@4\n'),config.replace(' = 96\n',' = 96|97\n'),
        config+'decor[material:wood,kind:floor,alpha:200] = 97\n']){
      await assert.rejects(p.evaluate(t=>restoreProject(t),invalid),invalid.slice(0,40));
    }
    assert.equal(await p.evaluate(()=>manifest.text),config);
    await fresh();await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const pack of [ordinary,workshop,files.frost,files.ember,files.grove])
      assert.match(await check([input('decor.zip',pack)]),/通过 1 · 提醒 0 · 待修复 0/);
    const rooms=await p.evaluate(async()=>[...new Uint8Array(await(await roomBundle('aw_rooms',roomAtlas(),roomText('aw_rooms'),false)).arrayBuffer())]);
    assert.match(await check([input('decor.zip',ordinary),input('rooms.zip',Buffer.from(rooms))]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString(),/三格工坊/);
    await p.setViewportSize({width:375,height:900});await fresh();
    assert.ok(await p.evaluate(()=>$('decorMaker').scrollWidth<=$('decorMaker').clientWidth+1));
    assert.ok(!errors.length,errors[0]);
    console.log('PASS Decor 4 offline themes, 141 rules, 144 artwork slots, 3x3 animation, adjacency, preview, custom art, safe draft restore, ZIP round trip and overlap checks');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,1300));process.exitCode=1});
