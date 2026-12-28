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
    const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#citadelMaker';
    const fresh=async()=>{
      await p.goto(url);
      await p.reload();
      await p.waitForFunction(()=>$('citadelMaker').open&&$('ctList').options.length===3&&$('ctHeading').textContent);
    };
    const file=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const put=async (key,data)=>{
      await p.setInputFiles('#ct'+key,data);
      await p.waitForFunction(()=>!$('citadelMaker').querySelector('.ctBody').inert);
    };
    const select=(name,n)=>p.selectOption('#ct'+name,String(n));
    const snapshot=()=>p.evaluate(()=>$('ctView').toDataURL());
    const message=()=>p.textContent('#citadelInfo');
    const shot=async suffix=>{
      if(out)await p.locator('#citadelMaker').screenshot({path:path.join(out,'fx-citadel'+suffix+'.png')});
    };
    const deliver=(name,buf)=>{
      if(!out)return;
      const target=path.join(out,name);
      if(fs.existsSync(target))assert.ok(fs.readFileSync(target).equals(buf),'Frozen package differs: '+name);
      else fs.writeFileSync(target,buf);
    };
    await fresh();
    const initial=await snapshot(),variants=new Set(),packs=new Map();
    let ordinary,workshop,config,sheet;
    for(const k of ['vault','grove','ember','frost']){
      const id=k==='vault'?'aw_citadel':'aw_citadel_'+k;
      await select('Theme',k);await p.fill('#ctId',id);
      await shot(k==='vault'?'':'-'+k);
      const zip=await save('ctZip'),full=await save('ctWorkshop'),a=zipFiles(zip),b=zipFiles(full);
      const text=a.get(id+'/aw-ascii.txt').toString(),png=a.get(id+'/tiles.png');
      assert.equal(a.size,2);assert.equal(b.size,4);
      assert.deepEqual(b.get(id+'/tiles.png'),png);
      assert.equal(b.get(id+'/aw-ascii.txt').toString(),text);
      assert.equal(text,await p.evaluate(id=>citadelText(id),id));
      assert.match(text,/^format = 10\n/);
      assert.equal(text.split('\n').filter(k=>k.startsWith('citadel[')).length,113);
      assert.doesNotMatch(text,/decor\[|rooms\[/);
      assert.match(b.get(id+'/info.txt').toString(),/AW Classic ASCII 0\.35\+/);
      assert.equal(png.readUInt32BE(16),128);assert.equal(png.readUInt32BE(20),192);
      deliver(id+'.zip',zip);deliver(id+'-workshop.zip',full);deliver(id+'-cover.png',b.get(id+'/preview.png'));
      variants.add(png.toString('base64'));packs.set(k,zip);
      if(k==='vault'){ordinary=zip;workshop=full;config=text;sheet=png}
    }
    assert.equal(variants.size,4);
    await select('Theme','vault');await p.fill('#ctId','aw_citadel');
    assert.equal(await snapshot(),initial);
    for(const [name,options] of [['Level',[51,52,53]],['Gate',['raising','raised','lowering','down']]]){
      const frames=new Set();
      for(const v of options){await select(name,v);frames.add(await snapshot())}
      assert.equal(frames.size,options.length);
    }
    await p.uncheck('#ctShade');assert.notEqual(await snapshot(),initial);await p.check('#ctShade');
    await select('Gate','raising');const moving=await snapshot();
    await p.click('#ctPlay');await p.waitForFunction(s=>$('ctView').toDataURL()!==s,moving);await p.click('#ctPlay');
    await select('Gate','down');assert.equal(await snapshot(),initial);
    await p.click('#ctSplit');assert.notEqual(await snapshot(),initial);await shot('-split');await p.click('#ctScene');
    await p.locator('#ctBoard').scrollIntoViewIfNeeded();
    const pointer=async (x,y,width=40,height=60)=>{
      const b=await p.locator('#ctBoard').boundingBox();
      await p.mouse.move(b.x+(x+.5)/width*b.width,b.y+(y+.5)/height*b.height);
    };
    const brush=key=>p.click('#ctTools [data-tool="'+key+'"]');
    const color=hex=>p.evaluate(c=>{$('ctColor').value=c;$('ctColor').dispatchEvent(new Event('input'))},hex);
    await color('#e451ba');await pointer(0,0);await p.mouse.down();await pointer(39,0);await p.mouse.up();
    assert.equal(await p.textContent('#ctCount'),'自绘 1 幅');
    const marked=await snapshot();assert.notEqual(marked,initial);
    await p.click('#ctUndo');assert.equal(await snapshot(),initial);
    await p.click('#ctRedo');assert.equal(await snapshot(),marked);
    await color('#224433');await pointer(16,0);await p.mouse.down({button:'right'});await p.mouse.up({button:'right'});
    assert.equal(await p.inputValue('#ctColor'),'#e451ba');
    const modified=zipFiles(await save('ctZip'));
    assert.equal(modified.get('aw_citadel/aw-ascii.txt').toString(),config);
    assert.ok(!modified.get('aw_citadel/tiles.png').equals(sheet));
    await p.click('#ctRestore');assert.deepEqual(await save('ctZip'),ordinary);
    await p.click('#ctBlank');await p.click('#ctZip');assert.match(await message(),/为空/);
    await brush('fill');await pointer(0,0);await p.mouse.down();await p.mouse.up();
    await brush('erase');await pointer(0,0);await p.mouse.down();await p.mouse.up();
    await p.keyboard.press('ArrowRight');await p.keyboard.press('Enter');
    const edited=await save('ctRaw');
    const verify=async (bytes,w,h)=>{
      return p.evaluate(async ([arr,w,h])=>{
        const b=await createImageBitmap(new Blob([Uint8Array.from(arr)],{type:'image/png'}));
        const a=canvasOf(w,h).getContext('2d');a.drawImage(b,0,0);b.close();
        const data=a.getImageData(0,0,w,h).data;
        return [data[3],data[7],data.filter((n,i)=>i%4===3&&n>0).length];
      },[[...bytes],w,h]);
    };
    assert.deepEqual(await verify(edited,40,60),[0,0,2398]);
    await p.click('#ctRestore');
    const custom=Buffer.from(await p.evaluate(async()=>{
      const c=canvasOf(48,48),g=c.getContext('2d');
      for(let y=0;y<4;y++)for(let x=0;x<6;x++){
        if(x===2&&y===3)continue;
        g.fillStyle='rgb('+(x*38+15)+','+(y*58+12)+',180)';g.fillRect(8*x,12*y,8,12);
        g.clearRect(8*x,12*y,1,1);
      }
      return [...new Uint8Array(await(await toPng(c)).arrayBuffer())];
    }));
    const input=file('facade.png',custom,'image/png');
    await select('Type','Workshop');await put('Image',input);
    assert.equal(await p.inputValue('#ctW'),'6');assert.equal(await p.inputValue('#ctH'),'4');
    assert.deepEqual(await save('ctRaw'),custom);
    const tiles=zipFiles(await save('ctParts'));
    assert.equal(tiles.size,24);
    for(const [name,png] of tiles){
      assert.match(name,/^row-0[1-4]-col-0[1-6]\.png$/);
      assert.equal(png.readUInt32BE(16),8);assert.equal(png.readUInt32BE(20),12);
    }
    assert.deepEqual(await verify(tiles.get('row-04-col-03.png'),8,12),[0,0,0]);
    const assembled=await p.evaluate(async rows=>{
      const c=canvasOf(48,48),a=c.getContext('2d');
      for(const [n,bytes] of rows){
        const [,y,x]=n.match(/^row-(\d+)-col-(\d+)\.png$/);
        const b=await createImageBitmap(new Blob([Uint8Array.from(bytes)],{type:'image/png'}));
        a.drawImage(b,(+x-1)*8,(+y-1)*12);b.close();
      }
      return [...new Uint8Array(await(await toPng(c)).arrayBuffer())];
    },[...tiles].map(([n,b])=>[n,[...b]]));
    assert.deepEqual(Buffer.from(assembled),custom);
    const expanded=zipFiles(await save('ctZip')),large=expanded.get('aw_citadel/tiles.png');
    const extra='citadel[kind:facade,type:Workshop,size:6x4]';
    assert.equal(expanded.get('aw_citadel/aw-ascii.txt').toString(),config+extra+' = 256\n');
    assert.equal(large.readUInt32BE(16),128);assert.equal(large.readUInt32BE(20),240);
    const crop=await p.evaluate(async arr=>{
      const c=canvasOf(48,48),b=await createImageBitmap(new Blob([Uint8Array.from(arr)],{type:'image/png'}));
      c.getContext('2d').drawImage(b,0,-192);b.close();
      return [...new Uint8Array(await(await toPng(c)).arrayBuffer())];
    },[...large]);
    assert.deepEqual(Buffer.from(crop),custom);
    await select('Scope','one');assert.equal(await p.inputValue('#ctId'),'aw_citadel_art');
    const one=await save('ctWorkshop'),standalone=zipFiles(one);
    assert.deepEqual(standalone.get('aw_citadel_art/tiles.png'),custom);
    assert.equal(standalone.get('aw_citadel_art/aw-ascii.txt').toString(),'format = 10\nid = aw_citadel_art\nname = Citadel\ntile = 8x12\n\n'+extra+' = 0\n');
    const draft=await save('ctSave');await fresh();await put('Draft',file('castle.json',draft,'application/json'));
    assert.equal(await p.inputValue('#ctScope'),'one');assert.deepEqual(await save('ctRaw'),custom);
    for(const change of [d=>d.works.push(d.works[0]),d=>d.works[0][1]='bad',d=>d.key='unknown',d=>d.works[0][0]=d.key.replace('6x4','6x5')]){
      const bad=JSON.parse(draft.toString());change(bad);
      await put('Draft',file('broken.json',Buffer.from(JSON.stringify(bad)),'application/json'));
      assert.match(await message(),/已保留/);
    }
    await put('Image',file('bad.png',Buffer.from('bad'),'image/png'));
    assert.match(await message(),/已保留/);assert.deepEqual(await save('ctRaw'),custom);
    await p.fill('#ctW','17');await p.click('#ctNew');assert.match(await message(),/16/);
    await p.fill('#ctW','16');await p.fill('#ctH','16');await p.click('#ctNew');
    assert.match(await p.textContent('#ctHeading'),/128 × 192/);
    await p.uncheck('#ctAuto');await put('Image',input);
    assert.equal((await save('ctRaw')).readUInt32BE(16),128);
    await select('List',extra);await p.click('#ctUse');await p.waitForFunction(()=>manifest?.id==='aw_citadel_art');
    assert.equal(await p.evaluate(()=>rules.size),1);
    for(const pack of [ordinary,workshop]){
      await fresh();await p.setInputFiles('#citadelArchive',file('citadel.zip',pack));
      await p.waitForFunction(()=>manifest?.id==='aw_citadel');
      assert.equal(await p.evaluate(()=>manifest.text),config);
      assert.match(await p.evaluate(()=>workshopInfo()),/AW Classic ASCII 0\.35\+/);
    }
    const key='citadel[kind:facade,type:TradeDepot,size:5x5]';
    await p.evaluate(k=>selectRule(k),key);assert.equal(await p.isVisible('[data-mode=animation]'),false);
    await p.evaluate(()=>selectRule('citadel[kind:lift,direction:W,state:lowering]'));
    assert.equal(await p.isVisible('[data-mode=animation]'),true);
    for(const bad of ['kind:facade,type:Bridge,size:5x5','kind:facade,type:Furnace,size:33x1','kind:wall,mask:16','kind:stair,type:bad',
      'kind:storey,part:upper','kind:shade,area:indoor,mask:0','kind:lift,direction:R,state:raised','kind:gate,type:Door,state:opening',
      'kind:lever,state:2','kind:link,state:linked,alpha:0','kind:link,state:moving,state:linked']){
      await assert.rejects(p.evaluate(t=>restoreProject(t),config.replace(key,'citadel['+bad+']')),bad);
    }
    for(const invalid of [config.replace('format = 10','format = 9'),config.replace(' = 144\n',' = 156\n'),
      config.replace(' = 0\n',' = 0,1@3\n'),config.replace(' = 126\n',' = 126|127\n'),
      config+'citadel[mask:0,kind:wall,alpha:148] = 17\n'])await assert.rejects(p.evaluate(t=>restoreProject(t),invalid));
    assert.equal(await p.evaluate(()=>manifest.text),config);
    await fresh();await p.click('#packDoctor summary');
    const check=async items=>{
      await p.setInputFiles('#checkFiles',items);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const zip of [...packs.values(),workshop,one])assert.match(await check([file('citadel.zip',zip)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([file('vault.zip',ordinary),file('grove.zip',packs.get('grove'))]),/通过 0 · 提醒 2 · 待修复 0/);
    await p.setViewportSize({width:375,height:900});await fresh();
    assert.ok(await p.evaluate(()=>$('citadelMaker').scrollWidth<=$('citadelMaker').clientWidth+1));
    assert.ok(!errors.length,errors[0]);
    console.log('PASS Citadel 113 rules, 4 themes, drawing, split and exact PNG reassembly, custom 6x4 and 16x16 facades, atlas stride, undo, draft recovery, ZIP round trips and checks');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,1300));process.exitCode=1});
