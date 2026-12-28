// AW Classic ASCII 0.29. Generated views are local simulations, never gameplay evidence.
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
    p.setDefaultTimeout(8500);
    const errors=[];
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack.slice(0,700))});
    p.on('console',m=>{if(m.type()==='error'){errors.push(m.text());console.error(m.text().slice(0,240))}});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    const capture=async(id,name)=>{
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-habitat'+name+'.png')});
    };
    const text=()=>p.evaluate(()=>manifest?.text);
    const restore=s=>p.evaluate(s=>restoreProject(s),s);
    const choose=(id,value)=>p.selectOption('#'+id,value);
    const range=(id,n)=>p.locator('#'+id).evaluate((el,n)=>{
      el.value=n;el.dispatchEvent(new Event('input'));el.dispatchEvent(new Event('change'));
    },n);
    const save=async(id,file)=>{
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]);
      const buf=fs.readFileSync(await download.path());
      if(out&&file)fs.writeFileSync(path.join(out,file),buf);
      return buf;
    };
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    const open=k=>p.evaluate(key=>selectRule(key),k);
    const asURL=(id='habitatMap')=>p.evaluate(id=>$(id).toDataURL(),id);
    const fits=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('habitatMaker').scrollWidth<=$('habitatMaker').clientWidth+1);
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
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
    async function start(){
      await p.click('#habitatMaker > summary');
      await p.waitForFunction(()=>$('habitatSource').textContent);
    }
    await start();
    const full=await save('habitatZip'),workshop=await save('habitatWorkshop');
    const sheet=await save('habitatSheet','fx-habitat-sheet.png');
    const baseline=await p.evaluate(()=>habitatText());
    await capture('habitatMaker','');
    await choose('habitatMode','items');
    const items=await save('habitatZip'),portable=await save('habitatWorkshop');
    const itemText=await p.evaluate(()=>habitatText('aw_variants',true));
    for(const [id,normal,ws,description] of [['aw_habitat',full,workshop,baseline],['aw_variants',items,portable,itemText]]){
      for(const data of [normal,ws]){
        const files=zipFiles(data);
        assert.deepEqual(files.get(id+'/tiles.png'),sheet);
        assert.equal(files.get(id+'/aw-ascii.txt').toString('utf8'),description);
      }
      const pair=zipFiles(ws);
      const cover=pair.get(id+'/preview.png');
      assert.match(pair.get(id+'/info.txt').toString('utf8'),/Classic ASCII 0\.29\+/);
      assert.deepEqual([cover.readUInt32BE(16),cover.readUInt32BE(20)],[512,512]);
      if(out)for(const [suffix,data] of [['.zip',normal],['-workshop.zip',ws],['-cover.png',cover]]){
        const filename=path.join(out,id+suffix);
        if(!fs.existsSync(filename)||!fs.readFileSync(filename).equals(data))fs.writeFileSync(filename,data);
      }
    }
    assert.equal(sheet.readUInt32BE(16),160);assert.equal(sheet.readUInt32BE(20),144);
    assert.equal(baseline.split('\n').filter(k=>k.startsWith('habitat[')).length,228);
    assert.equal(itemText.split('\n').filter(k=>k.startsWith('habitat[')).length,189);
    assert.match(baseline,/habitat\[kind:item,material:mixed,quality:6,tier:3\] = 188\n/);
    assert.match(baseline,/habitat\[kind:zone,mask:15\] = 204\n/);
    assert.match(baseline,/habitat\[kind:load,tier:0\] = 205\n/);
    assert.match(baseline,/habitat\[kind:stain,fluid:blood,tier:1\] = 209\n/);
    assert.match(baseline,/habitat\[kind:stage,stage:tree\] = 227\n/);
    const stats=await p.evaluate(()=>{
      const sheet=habitatAtlas(),ctx=sheet.getContext('2d');
      const cells=Array.from({length:228},(_,n)=>[...ctx.getImageData(n%20*8,Math.floor(n/20)*12,8,12).data]);
      const alpha=c=>c.filter((v,i)=>i%4===3);
      const counts=cells.map(c=>alpha(c).filter(a=>a).length);
      const text=habitatText().split('\n').filter(habitatKey);
      const seams=cells.slice(189,205).every((c,m)=>{
        const a=alpha(c);
        return [a[2],a[3*8+7],a[11*8+2],a[3*8]].every((v,i)=>!v===!!(m&(1<<i)));
      });
      return {
        ink:Math.min(...counts)>0,binary:cells.every(c=>alpha(c).every(a=>a===0||a===255)),seams,
        mapping:text.every((k,i)=>habitatIndex(habitatParse(k.split(' = ')[0]))===i),
        distinct:new Set(cells.map(a=>a.join(','))).size,
        tiers:counts.slice(0,189).every((x,i)=>i%3===0||x>counts[i-1]),
        stains:counts.slice(209,221).every((x,i)=>i%3===0||x>counts[i+208])
      };
    });
    assert.deepEqual(stats,{ink:true,binary:true,seams:true,mapping:true,distinct:228,tiers:true,stains:true});
    assert.ok(await p.isHidden('#habitatTab_all'));
    assert.equal(await p.inputValue('#habitatId'),'aw_variants');
    await choose('habitatMode','all');
    assert.equal(await p.inputValue('#habitatId'),'aw_habitat');
    const scenes=new Set();
    for(const key of ['materials','quality','all','zones','ground']){
      await p.click('#habitatTab_'+key);
      scenes.add(await asURL());await capture('habitatMap','-'+key);
    }
    assert.equal(scenes.size,5);
    await p.click('#habitatTab_materials');
    const choices=new Set();
    for(const k of ['autumn','glacier','hearth']){
      await choose('habitatTheme',k);
      choices.add(await asURL());await capture('habitatMap','-'+k);
    }
    assert.equal(choices.size,3);
    await p.click('#habitatTab_quality');
    const before=await asURL();
    await range('habitatShine',12);assert.notEqual(await asURL(),before);
    await range('habitatShine',100);assert.equal(await asURL(),before);
    await range('habitatTint',40);assert.notEqual(await asURL(),before);
    await range('habitatTint',92);assert.equal(await asURL(),before);
    await p.locator('#habitatSwatches input').nth(2).fill('#e9370a');assert.notEqual(await asURL(),before);
    await p.click('#habitatReset');assert.deepEqual(await save('habitatSheet'),sheet);
    await p.fill('#habitatIndex','227');assert.match(await p.textContent('#habitatPart'),/树下植被/);
    await p.fill('#habitatIndex','228');assert.ok(await p.isDisabled('#habitatPatch'));
    await p.fill('#habitatIndex','42');assert.match(await p.textContent('#habitatPart'),/铁 · 普通/);
    await p.click('#habitatFull summary');
    await capture('habitatFull','-sheet-view');
    await p.click('#habitatFull summary');
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits(),'generator '+width);
      if(width===390)await capture('habitatMaker','-narrow');
    }
    const png=async type=>Buffer.from(await p.evaluate(type=>{
      const c=canvasOf(8,12),g=c.getContext('2d');
      if(type==='axe'){
        g.fillStyle='#5b3a2e';g.fillRect(2,2,2,9);
        g.fillStyle='#d89641';g.fillRect(3,2,1,8);
        g.fillStyle='#766d89';g.fillRect(2,3,5,2);
        g.fillStyle='#ada9be';g.fillRect(5,2,2,4);
        g.fillStyle='#f1fafa';g.fillRect(6,2,1,4);
        g.fillStyle='rgba(113,170,140,.5)';g.fillRect(4,2,1,1);
      }else if(type==='patch'){g.fillStyle='#be22ef';g.fillRect(0,0,8,12)}
      return c.toDataURL().split(',')[1];
    },type),'base64');
    const margin=Buffer.from(await p.evaluate(()=>{
      const c=canvasOf(256,256),g=c.getContext('2d');
      g.fillStyle='#bc8953';g.fillRect(110,90,3,5);
      return c.toDataURL().split(',')[1];
    }),'base64');
    await p.setInputFiles('#habitatPNG',input('margin.png',margin,'image/png'));
    await p.waitForFunction(()=>$('habitatSource').textContent.includes('已去除透明留白')&&!$('habitatZip').disabled);
    assert.notDeepEqual(await save('habitatSheet'),sheet);
    const axe=await png('axe');
    await p.setInputFiles('#habitatPNG',input('axe.png',axe,'image/png'));
    await p.waitForFunction(()=>$('habitatSource').textContent.includes('axe.png')&&!$('habitatZip').disabled);
    const customImage=await save('habitatSheet');
    assert.notDeepEqual(customImage,sheet);
    assert.ok(await p.evaluate(()=>{
      const seed=$('habitatSeedView'),atlas=habitatAtlas(seed),g=atlas.getContext('2d');
      const mask=(ctx,x=0,y=0)=>[...ctx.getImageData(x,y,8,12).data].filter((_,i)=>i%4===3).join(',');
      const a=mask(seed.getContext('2d'));
      for(let n=0;n<189;n+=3)if(mask(g,n%20*8,Math.floor(n/20)*12)!==a)return false;
      return a.includes('128');
    }));
    await choose('habitatGroup','gear');
    await p.click('#habitatTab_materials');await capture('habitatMap','-axe');
    await p.fill('#habitatId','test_axe');
    const custom=await save('habitatZip');
    if(out)fs.writeFileSync(path.join(out,'fx-habitat-source.png'),axe);
    assert.match(zipFiles(custom).get('test_axe/aw-ascii.txt').toString('utf8'),/quality:0,tier:1,group:gear\] = 0\n/);
    await p.setInputFiles('#habitatPNG',input('empty.png',await png('empty'),'image/png'));
    await p.waitForFunction(()=>$('habitatInfo').textContent.includes('保留')&&!$('habitatZip').disabled);
    assert.deepEqual(await save('habitatSheet'),customImage);
    await p.setInputFiles('#habitatPNG',input('broken.png',Buffer.from('bad image'),'image/png'));
    await p.waitForFunction(()=>$('habitatInfo').textContent.includes('文件头')&&!$('habitatZip').disabled);
    assert.deepEqual(await save('habitatSheet'),customImage);
    await p.setInputFiles('#habitatCellPNG',input('custom.png',await png('patch'),'image/png'));
    await p.waitForFunction(()=>!$('habitatUndo').disabled);
    assert.notDeepEqual(await save('habitatSheet'),customImage);
    await p.click('#habitatUndo');assert.deepEqual(await save('habitatSheet'),customImage);
    await p.fill('#habitatId','../bad');await p.click('#habitatZip');
    assert.match(await p.textContent('#habitatInfo'),/图包 ID/);
    await p.fill('#habitatId','test_axe');await p.click('#habitatUse');
    await p.waitForFunction(()=>manifest?.id==='test_axe');
    assert.equal(await text(),zipFiles(custom).get('test_axe/aw-ascii.txt').toString('utf8'));
    assert.ok(await p.isDisabled('#habitatOpen'));
    await p.reload();await start();
    const corrupt=Buffer.from(workshop);corrupt[115]^=1;
    await p.setInputFiles('#habitatArchive',input('bad.zip',corrupt));
    await p.waitForFunction(()=>$('habitatInfo').textContent.includes('保留'));
    assert.equal(await text(),undefined);
    for(const [data,expected] of [[custom,zipFiles(custom).get('test_axe/aw-ascii.txt').toString('utf8')],[items,itemText],[portable,itemText],[full,baseline],[workshop,baseline]]){
      await p.reload();await start();
      await p.setInputFiles('#habitatArchive',input('pack.zip',data));
      await p.waitForFunction(()=>!!manifest&&!$('habitatMaker').open);
      assert.equal(await text(),expected);
      assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.29\+/);
      const first=[...zipFiles(data).keys()][0];
      assert.deepEqual(zipFiles(await save('zip')).get(first),zipFiles(data).get(first));
    }
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    const restored=zipFiles(await save('workshopZip')),published=zipFiles(workshop);
    assert.deepEqual(restored.get('aw_habitat/info.txt'),published.get('aw_habitat/info.txt'));
    assert.deepEqual(restored.get('aw_habitat/preview.png'),published.get('aw_habitat/preview.png'));
    await p.locator('#workshop summary').click();
    assert.equal(await restore(baseline),228);
    assert.equal(await text(),baseline);
    const first='habitat[kind:item,material:wood,quality:0,tier:1]';
    const keys=[first,'habitat[kind:item,material:iron,quality:4,tier:3]','habitat[kind:zone,mask:8]',
      'habitat[kind:load,tier:0]','habitat[kind:stain,fluid:blood,tier:3]','habitat[kind:stage,stage:sapling]'];
    for(const key of keys){
      await open(key);
      if(key===keys[1])await capture('brookLab','-panel');
      assert.equal(await p.locator('#brookBind option').count(),228);
      assert.match(await p.textContent('#brookLabel'),/物品/);
      assert.ok(await p.isHidden('#canopyScope'));
      assert.ok(await p.locator('[data-mode=animation]').isHidden());
      assert.ok(await p.locator('[data-mode=variant]').isHidden());
      assert.equal(await p.inputValue('#brookAlpha'),'255');
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');assert.equal(await text(),baseline);
    }
    for(const bad of ['kind:bad','kind:stage,stage:seed','kind:stage,stage:ash,tier:1','kind:item,material:wood,tier:1',
      'kind:item,material:wood,quality:7,tier:1','kind:item,material:iron,quality:0,tier:0','kind:item,material:iron,quality:0,tier:1,group:wrong',
      'kind:item,material:iron,quality:0,tier:1,group:gear,group:bar','kind:item,material:silver,quality:0,tier:1',
      'kind:zone,mask:16','kind:zone,mask:01','kind:zone','kind:load,tier:4','kind:stain,fluid:water,tier:1','kind:stain,fluid:mud,tier:0',
      'kind:load,tier:1,alpha:256','kind:stage,stage:ash,alpha:00','kind:zone,mask:3,fluid:blood']){
      await assert.rejects(restore(baseline.replace(first,'habitat['+bad+']')),bad);
    }
    await assert.rejects(restore(baseline.replace('format = 10','format = 9')));
    await assert.rejects(restore(baseline+'habitat[alpha:4,kind:stage,stage:tree] = 1\n'));
    for(const index of ['240','3|4','3,4@3'])await assert.rejects(restore(baseline.replace(' = 0\n',' = '+index+'\n')));
    assert.equal(await text(),baseline);
    await open(first);await p.fill('#index','122');await p.click('#brookApply');
    assert.ok((await text()).includes(first+' = 122'));
    await p.click('#brookUndo');assert.equal(await text(),baseline);
    await p.reload();await p.click('#habitatDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_habitat');
    assert.equal(await text(),baseline);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const [name,data] of [['standard',full],['workshop',workshop],['custom',custom],['items',items],['portable',portable]])
      assert.match(await check([input(name+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('full.zip',full),input('items.zip',items)]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString('utf8'),/有 189 条相同条件/);
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#habitatMaker');
    await p.reload();
    await p.waitForFunction(()=>$('habitatMaker').open && $('habitatSource').textContent);
    assert.deepEqual(await save('habitatZip'),full);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor29 offline: 9 materials, 7 grades, 3 sizes, 16 joins, stains, stages, custom PNG, 228/189 rules, ZIP reopen and Workshop');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,950));process.exitCode=1});
