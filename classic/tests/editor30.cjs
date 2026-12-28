// AW Classic ASCII 0.30 offline authoring checks, separate from live render evidence.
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
    p.setDefaultTimeout(6500);
    const errors=[];
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack.slice(0,700))});
    p.on('console',m=>{if(m.type()==='error'){errors.push(m.text());console.error(m.text().slice(0,240))}});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    const capture=async name=>{
      if(out)await p.locator('#goodsMaker').screenshot({path:path.join(out,'fx-goods'+name+'.png')});
    };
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
    const checkPack=async(id,expected)=>{
      const normal=await save('goodsZip'),workshop=await save('goodsWorkshop'),sheet=await save('goodsSheet');
      for(const data of [normal,workshop]){
        const files=zipFiles(data);
        assert.deepEqual(files.get(id+'/tiles.png'),sheet);
        assert.equal(files.get(id+'/aw-ascii.txt').toString('utf8'),expected);
      }
      const files=zipFiles(workshop);
      assert.match(files.get(id+'/info.txt').toString('utf8'),/AW Classic ASCII 0\.30\+/);
      if(out){
        for(const [suffix,data] of [['.zip',normal],['-workshop.zip',workshop],['-cover.png',files.get(id+'/preview.png')]]){
          const file=path.join(out,id+suffix);
          if(!fs.existsSync(file)||!fs.readFileSync(file).equals(data))fs.writeFileSync(file,data);
        }
      }
      return {normal,workshop,sheet,expected,id};
    };
    const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href;
    await p.goto(url);
    const open=async()=>{
      await p.click('#goodsMaker > summary');
      await p.waitForFunction(()=>$('goodsList').children.length===91);
    };
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const read=async(files,field='goodsPNG')=>{
      await p.setInputFiles('#'+field,files);
      await p.waitForFunction(()=>!$('goodsAdd').disabled);
      return p.textContent('#goodsInfo');
    };
    await open();
    const baseline=await p.evaluate(()=>goodsText());
    const sample=await checkPack('aw_goods',baseline);
    await capture('');
    const indexes=[0,1,2,10,22,40,44,46];
    const filenames=['战斧.png','war hammer.png','ITEM_WEAPON_SWORD_SHORT.png','弩箭.png','barrel.png','赤铁矿.png','孔雀石.png','红宝石.png'];
    const parts=await p.evaluate(indexes=>indexes.map(i=>$('goodsList').children[i].querySelector('canvas').toDataURL().split(',')[1]),indexes);
    const png=(name,index=0)=>input(name,Buffer.from(parts[index],'base64'),'image/png');
    const batch=filenames.map((name,i)=>png(name,i));
    if(out){
      const dir=path.join(out,'goods-input');
      fs.mkdirSync(dir,{recursive:true});
      for(const {name,buffer} of batch)fs.writeFileSync(path.join(dir,name),buffer);
    }
    assert.match(await read(batch),/唯一规则/);
    const expected=await p.evaluate(indexes=>goodsText('aw_goods_batch',indexes.map(i=>goodsKeys[i]),'Goods Batch'),indexes);
    const custom=await checkPack('aw_goods_batch',expected);
    await capture('-batch');

    const stats=await p.evaluate(()=>{
      const catalog=goodsCatalog(),sheet=goodsAtlas(),ctx=sheet.getContext('2d');
      const cells=Array.from({length:96},(_,i)=>[...ctx.getImageData(i%16*8,Math.floor(i/16)*12,8,12).data]);
      const alpha=c=>c.filter((_,i)=>i%4===3);
      return {
        nonempty:cells.filter(c=>alpha(c).some(Boolean)).length,
        binary:cells.every(c=>alpha(c).every(a=>a===0||a===255)),
        unique:new Set(cells.map(a=>a.join(','))).size,
        canonical:goodsKeys.every(k=>goodsShape(goodsParse(k))===k&&catalog.byKey.has(k)),
        items:goodsVanilla.filter(r=>r[1].startsWith('ITEM_')).length,
        matches:['sword.png','斧头.png','skirt.png','mystery.png','cut ruby.png','short-sword.png','item_weapon_sword_short.PNG','铁锭.png']
          .map(name=>catalog.match(name).length)
      };
    });
    const marks=await p.evaluate(()=>{
      const catalog=goodsCatalog();
      return ['容器饮料','食品储藏区','磨损2','腐烂','数量3','箱内嵌套','矿石通用','zone_food','inside_drink']
          .map(n=>catalog.match(n+'.png'));
    });
    assert.deepEqual(marks,['inside,content:drink','zone,class:food','wear,level:2','rot','fill,tier:3',
      'inside,content:nested','family,family:ore','zone,class:food','inside,content:drink']
      .map(v=>['goods[kind:'+v+']']));
    assert.deepEqual(stats,{nonempty:91,binary:true,unique:92,canonical:true,items:112,matches:[4,3,3,0,1,1,1,1]});
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('goodsMaker').scrollWidth<=$('goodsMaker').clientWidth+1),'overflow at '+width);
    }
    const text=()=>p.evaluate(()=>manifest?.text);
    const restore=s=>p.evaluate(s=>restoreProject(s),s);
    await p.fill('#goodsId','../bad');await p.click('#goodsZip');
    assert.match(await p.textContent('#goodsInfo'),/图包 ID/);
    await p.fill('#goodsId',custom.id);
    const blank=Buffer.from(await p.evaluate(()=>canvasOf(8,12).toDataURL().split(',')[1]),'base64');
    for(const bad of [Buffer.from('not a png'),blank]){
      assert.match(await read([png('弓.png'),input('bad.png',bad,'image/png')]),/已保留/);
      assert.deepEqual(await save('goodsZip'),custom.normal);
    }
    await p.click('#goodsUse');await p.waitForFunction(()=>manifest?.id==='aw_goods_batch');
    assert.equal(await text(),expected);assert.ok(await p.isDisabled('#goodsOpen'));
    await p.reload();await open();
    const corrupt=Buffer.from(sample.workshop);corrupt[115]^=1;
    await p.setInputFiles('#goodsArchive',input('bad.zip',corrupt));
    await p.waitForFunction(()=>$('goodsInfo').textContent.includes('保留'));
    assert.equal(await text(),undefined);
    for(const pack of [custom,sample]){
      for(const data of [pack.normal,pack.workshop]){
        await p.reload();await open();
        await p.setInputFiles('#goodsArchive',input('pack.zip',data));
        await p.waitForFunction(()=>!!manifest&&!$('goodsMaker').open);
        assert.equal(await text(),pack.expected);
        assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.30\+/);
        assert.deepEqual(zipFiles(await save('zip')).get(pack.id+'/tiles.png'),pack.sheet);
      }
      await p.locator('#workshop summary').click();
      await p.waitForFunction(()=>!$('workshopZip').disabled);
      const restored=zipFiles(await save('workshopZip')),published=zipFiles(pack.workshop);
      for(const suffix of ['/info.txt','/preview.png'])assert.deepEqual(restored.get(pack.id+suffix),published.get(pack.id+suffix));
    }
    assert.equal(await restore(baseline),91);
    const first='goods[kind:item,type:WEAPON,subtype:ITEM_WEAPON_AXE_BATTLE]';
    const keys=[first,'goods[kind:item,type:ROUGH,mineral:RUBY]','goods[kind:family,family:ore]','goods[kind:inside,content:nested]',
      'goods[kind:fill,tier:1]','goods[kind:wear,level:3]','goods[kind:rot]','goods[kind:zone,class:finished_goods]'];
    for(const key of keys){
      await p.evaluate(k=>selectRule(k),key);
      assert.equal(await p.locator('#brookBind option').count(),91);
      assert.match(await p.textContent('#brookLabel'),/物品/);
      assert.ok(await p.isHidden('#canopyScope'));
      assert.ok(await p.locator('[data-mode=animation]').isHidden());
      assert.ok(await p.locator('[data-mode=variant]').isHidden());
      assert.equal(await p.inputValue('#brookAlpha'),'255');
    }
    for(const bad of ['kind:bad','kind:item','kind:item,subtype:FOO','kind:item,type:weapon','kind:item,type:2FOO',
      'kind:item,type:WEAPON,subtype:AXE,mineral:GOLD','kind:item,type:ROUGH,mineral:ruby','kind:item,type:BAR,type:BAR',
      'kind:item,type:BAR,material:IRON','kind:item,type:BAR,subtype:'+'A'.repeat(81),'kind:fill,tier:0','kind:fill,tier:4',
      'kind:wear,level:4','kind:wear,tier:2','kind:zone,class:bad','kind:zone','kind:family,family:coal','kind:inside,content:drink,level:1',
      'kind:inside,content:bad','kind:rot,level:1','kind:rot,alpha:256','kind:rot,alpha:0','kind:rot,alpha:02']){
      await assert.rejects(restore(baseline.replace(first,'goods['+bad+']')),bad);
    }
    await assert.rejects(restore(baseline.replace('format = 10','format = 9')));
    await assert.rejects(restore(baseline+'goods[alpha:38,kind:rot] = 0\n'));
    for(const token of ['96','1|2','1,2@5'])await assert.rejects(restore(baseline.replace(' = 0\n',' = '+token+'\n')));
    assert.equal(await text(),baseline);
    await p.evaluate(k=>selectRule(k),first);
    await p.fill('#index','57');await p.click('#brookApply');
    assert.ok((await text()).includes(first+' = 57'));
    await p.click('#brookUndo');assert.equal(await text(),baseline);

    await p.reload();await open();
    // Drag in a partial set, resolving collisions explicitly instead of guessing.
    const drag=async(names,bytes)=>{
      await p.evaluate(({names,bytes})=>{
        const dt=new DataTransfer();
        for(const name of names)dt.items.add(new File([new Uint8Array(bytes)],name,{type:'image/png'}));
        for(const type of ['dragover','drop'])$('goodsDrop').dispatchEvent(new DragEvent(type,{bubbles:true,cancelable:true,dataTransfer:dt}));
      },{names,bytes:[...bytes]});
      await p.waitForFunction(()=>!$('goodsAdd').disabled);
    };
    await drag(['sword.png','unknown.png','赤铁矿.png','hematite.png'],batch[0].buffer);
    assert.ok(await p.isDisabled('#goodsWorkshop'));
    assert.match(await p.textContent('#goodsStats'),/待处理 4/);
    await p.check('#goodsPending');
    await p.fill('#goodsSearch','短剑');
    const shortSword='goods[kind:item,type:WEAPON,subtype:ITEM_WEAPON_SWORD_SHORT]';
    await p.selectOption('#goodsChoice',shortSword);
    assert.match(await p.textContent('#goodsStats'),/待处理 3/);
    await p.fill('#goodsSearch','cut ruby');
    await p.selectOption('#goodsChoice','goods[kind:item,type:SMALLGEM,mineral:RUBY]');
    assert.match(await p.textContent('#goodsStats'),/待处理 2/);
    await p.click('#goodsSkip');
    assert.match(await p.textContent('#goodsStats'),/可导出 3 · 待处理 0 · 已跳过 1/);
    const manual=zipFiles(await save('goodsZip')).get(custom.id+'/aw-ascii.txt').toString('utf8');
    assert.ok(manual.includes(shortSword+' = 0'));
    assert.match(manual,/type:SMALLGEM,mineral:RUBY\] = 1/);
    assert.match(manual,/type:BOULDER,mineral:HEMATITE\] = 2/);
    await p.click('#goodsList button[data-i="2"]');await p.click('#goodsSkip');
    assert.ok(await p.isDisabled('#goodsZip'));
    await p.click('#goodsSkip');
    await p.click('#goodsList button[data-i="1"]');await p.click('#goodsAuto');
    assert.match(await p.textContent('#goodsStats'),/待处理 1/);
    await p.click('#goodsSkip');
    const raw=s=>input('item_tool.txt',Buffer.from(s),'text/plain');
    assert.match(await read([raw('no definitions')],'goodsRawFiles'),/未导入/);
    const extra='[ITEM_TOOL:ITEM_TOOL_AW_TEST]\n[NAME:AW tester:AW testers]\n[INORGANIC:AW_TEST_STONE]\n[STATE_NAME_ADJ:ALL_SOLID:AW test stone]';
    await read([png('aw-tester.png'),png('aw test stone.png')]);
    assert.match(await p.textContent('#goodsStats'),/待处理 2/);
    assert.match(await read([raw(extra)],'goodsRawFiles'),/补充 2/);
    const extended=zipFiles(await save('goodsZip')).get(custom.id+'/aw-ascii.txt').toString('utf8');
    assert.ok(extended.includes(shortSword+' = 0'));
    assert.match(extended,/type:TOOL,subtype:ITEM_TOOL_AW_TEST\] = 2/);
    assert.match(extended,/type:BOULDER,mineral:AW_TEST_STONE\] = 3/);
    await p.click('#goodsClear');assert.ok(await p.isDisabled('#goodsZip'));
    const large=Buffer.from(await p.evaluate(()=>{
      const c=canvasOf(120,180),g=c.getContext('2d');
      g.fillStyle='rgba(130,105,72,0.5)';g.fillRect(50,32,16,24);
      return c.toDataURL().split(',')[1];
    }),'base64');
    await drag(['pick.png'],large);
    assert.equal(await p.evaluate(()=>$('goodsSelected').getContext('2d').getImageData(0,0,8,12).data.filter((_,i)=>i%4===3).every(a=>a===128)),true);
    await p.click('#goodsReset');
    assert.deepEqual(await save('goodsZip'),sample.normal);
    await p.reload();await p.click('#goodsDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_goods');
    assert.equal(await text(),baseline);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const pack of [sample,custom])for(const data of [pack.normal,pack.workshop])
      assert.match(await check([input(pack.id+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('sample.zip',sample.normal),input('batch.zip',custom.normal)]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString('utf8'),/有 8 条相同条件/);
    await p.goto(url+'#goodsMaker');await p.reload();
    await p.waitForFunction(()=>$('goodsMaker').open && $('goodsList').children.length===91);
    assert.deepEqual(await save('goodsZip'),sample.normal);
    // With a local vanilla folder, verify that all shipped tuples still correspond
    // to definitions and that names loaded from RAW behave like the offline index.
    const vanilla=process.env.AW_TEST_VANILLA;
    if(vanilla){
      const contents=[];
      for(const [dir,prefix] of [['vanilla_items','item_'],['vanilla_materials','inorganic_']]){
        const folder=path.join(vanilla,dir,'objects');
        for(const name of fs.readdirSync(folder).sort())if(name.startsWith(prefix)&&name.endsWith('.txt'))
          contents.push(fs.readFileSync(path.join(folder,name),'latin1'));
      }
      const actual=await p.evaluate(contents=>{
        const loaded=contents.flatMap(goodsRaw).filter(r=>r.length>2);
        return [loaded.length,JSON.stringify(loaded)===JSON.stringify(goodsVanilla)];
      },contents);
      assert.deepEqual(actual,[305,true]);
    }
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor30 offline: 91 rules, 8 individual PNG matches, Workshop, re-open, aliases, duplicates, drag-and-drop, RAW import and preflight');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,1300));process.exitCode=1});
