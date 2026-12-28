// Offline catalogue and interior authoring tests, independent of native screen captures.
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
    const capture=async(name,target='#definitionBook')=>{
      if(out)await p.locator(target).screenshot({path:path.join(out,'fx-interior'+name+'.png')});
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
      assert.equal(await p.inputValue('#goodsId'),id);
      const normal=await save('goodsZip'),workshop=await save('goodsWorkshop'),sheet=await save('goodsSheet');
      for(const data of [normal,workshop]){
        const files=zipFiles(data);
        assert.deepEqual(files.get(id+'/tiles.png'),sheet);
        assert.equal(files.get(id+'/aw-ascii.txt').toString('utf8'),expected);
      }
      const files=zipFiles(workshop);
      assert.match(files.get(id+'/info.txt').toString('utf8'),/AW Classic ASCII 0\.31\+/);
      if(out){
        for(const [suffix,data] of [['.zip',normal],['-workshop.zip',workshop],['-cover.png',files.get(id+'/preview.png')]]){
          const file=path.join(out,id+suffix);
          if(!fs.existsSync(file)||!fs.readFileSync(file).equals(data))fs.writeFileSync(file,data);
        }
      }
      return {normal,workshop,sheet,expected,id};
    };
    const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href;
    const open=async()=>{
      await p.goto(url+'#interiorMaker');
      await p.reload();
      await p.waitForFunction(()=>$('goodsList').children.length===96);
    };
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const read=async(files,field='goodsPNG')=>{
      await p.setInputFiles('#'+field,files);
      await p.waitForFunction(()=>!$('goodsAdd').disabled);
      return p.textContent('#goodsInfo');
    };
    await open();
    const baseline=await p.evaluate(()=>goodsText('aw_interiors',interiorKeys,'Interiors'));
    const sample=await checkPack('aw_interiors',baseline);
    await capture('','#goodsMaker');
    const indexes=[0,1,9,10,16,17,48,83];
    const names=['Chair','Bed','DisplayFurniture','Weaponrack','Kitchen','Still','ITEM_FOOD_BISCUITS','pantry_DRINK_MUSHROOM_HELMET_PLUMP'];
    const parts=await p.evaluate(indexes=>indexes.map(i=>$('goodsList').children[i].querySelector('canvas').toDataURL().split(',')[1]),indexes);
    const png=(name,i=0)=>input(name+'.png',Buffer.from(parts[i],'base64'),'image/png');
    const batch=names.map(png);
    if(out){
      const dir=path.join(out,'decor-input');
      fs.mkdirSync(dir,{recursive:true});
      for(const {name,buffer} of batch)fs.writeFileSync(path.join(dir,name),buffer);
    }
    assert.match(await read(batch),/唯一规则/);
    const expected=await p.evaluate(indexes=>goodsText('aw_decor',indexes.map(i=>interiorKeys[i]),'Decor'),indexes);
    const custom=await checkPack('aw_decor',expected);
    await capture('-batch','#goodsMaker');
    const facts=await p.evaluate(()=>{
      const catalog=collectionCatalog(goodsVanilla),match=(n,s)=>catalog.match(n+'.png',s);
      const c=interiorAtlas().getContext('2d'),tiles=interiorKeys.map((key,i)=>{
        const pixels=c.getImageData(i%16*8,Math.floor(i/16)*12,8,12).data;
        return [...pixels.filter((v,j)=>j%4===3)];
      });
      return [interiorKeys.length,new Set(interiorKeys).size,
        tiles.every(a=>a.some(Boolean)&&a.every(x=>!x||x===255)),
        interiorKeys.every(k=>interiorShape(interiorParse(k))===k&&catalog.byKey.has(k)),
        catalog.byKey.size,match('ITEM_FOOD_BISCUITS'),match('饼干','interior'),match('头盔菇酒'),match('桶内头盔菇饮料'),
        match('展示柜'),match('武器架'),match('厨房'),match('生产中'),match('展品武器'),match('地面餐饮饼干'),match('容器餐饮饼干')];
    });
    assert.deepEqual(facts,[96,96,true,true,575,['goods[kind:item,type:FOOD,subtype:ITEM_FOOD_BISCUITS]'],
      ...(await p.evaluate(()=>[48,83,83,9,10,16,35,38,48,80].map(n=>[interiorKeys[n]])))]);
    await p.click('#bookShortcut');
    const coverage=()=>p.textContent('#bookCoverage');
    const category=value=>p.selectOption('#bookGroup',value);
    const inspect=async pack=>{
      await p.setInputFiles('#bookZIP',input(pack.id+'.zip',pack.workshop));
      await p.waitForFunction(()=>!$('bookInspect').disabled);
    };
    assert.match(await coverage(),/已有 4 · 待补 12 · 冲突 0/);
    await capture('-catalog');
    const missing=(await save('bookExport')).toString('utf8');
    assert.equal(missing.trim().split(/\r?\n/).length,13);
    assert.match(missing,/fixture_Table.png/);
    assert.ok(!missing.includes('fixture_Chair'));
    await p.selectOption('#bookFilter','needs');
    assert.equal(await p.locator('#bookGrid .bookCard').count(),12);
    await p.fill('#bookQuery','Table');
    assert.equal(await p.locator('#bookGrid .bookCard').count(),1);
    await p.click('#bookAdd');
    await category('production');
    await p.fill('#bookQuery','生产中');
    await p.click('#bookAdd');
    await p.click('#bookPlan');
    assert.match(await coverage(),/已有 0 · 待补 2/);
    await p.evaluate(buffer=>{
      const dataTransfer=new DataTransfer();
      dataTransfer.items.add(new File([new Uint8Array(buffer)],'new.png',{type:'image/png'}));
      document.querySelector('#bookGrid button').dispatchEvent(new DragEvent('drop',{bubbles:true,cancelable:true,dataTransfer}));
    },[...batch[0].buffer]);
    await p.waitForFunction(()=>!$('goodsAdd').disabled);
    assert.match(await coverage(),/已有 1 · 待补 1/);
    const [file]=await Promise.all([p.waitForEvent('filechooser'),p.click('#bookGrid [data-status=needs] button')]);
    await file.setFiles(png('art',1));await p.waitForFunction(()=>!$('goodsAdd').disabled);
    assert.match(await coverage(),/已有 2 · 待补 0/);assert.ok(await p.isDisabled('#bookExport'));
    const changed=zipFiles(await save('goodsZip')).get('aw_decor/aw-ascii.txt').toString('utf8');
    assert.match(changed,/interior\[kind:fixture,type:Table\] = 8/);
    assert.match(changed,/interior\[kind:production,state:working\] = 9/);
    await p.click('#bookEmpty');
    await category('decorDemo');await inspect(sample);
    assert.match(await coverage(),/已有 96 · 待补 0/);
    assert.ok(await p.isVisible('#bookBack'));
    await p.click('#bookNext');assert.equal(await p.textContent('#bookPage'),'2 / 7');
    await p.click('#bookPrev');
    await category('fixture');await inspect(custom);
    const empty=await p.evaluate(async()=>{
      const sheet=interiorAtlas();
      sheet.getContext('2d').clearRect(0,0,8,12);
      const project={sheet,id:'blank_chair',keys:interiorKeys,title:'Blank chair'};
      return [...new Uint8Array(await(await goodsBundle(project,false)).arrayBuffer())];
    });
    await inspect({id:'blank_chair',workshop:Buffer.from(empty)});
    assert.match(await coverage(),/已有 15 · 待补 1/);
    assert.equal(await p.locator('.bookCard[data-status=needs]').count(),1);
    assert.match(await p.locator('.bookCard[data-status=needs]').textContent(),/透明空格/);
    await p.setInputFiles('#bookZIP',input('corrupt.zip',Buffer.from('bad')));
    await p.waitForFunction(()=>!$('bookInspect').disabled);
    assert.match(await p.textContent('#bookMessage'),/原项目保留/);
    assert.match(await coverage(),/已有 15 · 待补 1/);
    await inspect(custom);
    assert.match(await coverage(),/已有 4 · 待补 12/);
    await p.click('#bookBack');assert.match(await coverage(),/已有 5 · 待补 11/);
    await read([batch[0]]);
    assert.match(await coverage(),/冲突 1/);
    await p.selectOption('#bookFilter','conflict');assert.equal(await p.locator('.bookCard').count(),1);
    await p.click('.bookCard button');assert.ok(await p.isChecked('#goodsPending'));
    await p.click('#goodsSkip');assert.match(await coverage(),/冲突 0/);
    await category('item.WEAPON');
    await p.click('#goodsReset');
    assert.match(await coverage(),/已有 6 · 待补 19/);
    await capture('-book');
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('goodsMaker').scrollWidth<=$('goodsMaker').clientWidth+1),'overflow at '+width);
    }
    await category('all');
    // Every proposed filename must be unambiguous in automatic mode.
    const inspected=await p.evaluate(()=>{
      const catalog=collectionCatalog(goodsVanilla),keys=new Set(),bad=[];
      for(let page=0;page<100;page++){
        for(const card of document.querySelectorAll('.bookCard')){
          const name=card.querySelector('button').title.split('\n')[0],matches=catalog.match(name);
          keys.add(card.dataset.key);
          if(matches.length!==1||matches[0]!==card.dataset.key)bad.push(name);
        }
        if($('bookNext').disabled)break;
        $('bookNext').click();
      }
      return [keys.size,bad];
    });
    assert.deepEqual(inspected,[575,[]]);
    await p.fill('#bookQuery','ITEM_WEAPON_AXE_BATTLE');
    assert.equal(await p.locator('.bookCard').count(),1);
    await p.click('#goodsClear');await p.selectOption('#goodsMatchScope','auto');
    await category('items');
    await read([png('ITEM_FOOD_BISCUITS')]);
    assert.match(await coverage(),/已有 1 · 待补 111/);
    await p.selectOption('#goodsMatchScope','interior');
    assert.match(await coverage(),/已有 0 · 待补 112/);
    await category('food');
    assert.match(await coverage(),/已有 1 · 待补 31/);
    await p.click('#goodsClear');await p.selectOption('#goodsMatchScope','auto');await category('all');
    await read([png('战斧'),png('展示柜'),png('头盔菇酒')]);
    assert.match(await p.textContent('#goodsStats'),/可导出 3 · 待处理 0/);
    assert.match(await coverage(),/已有 3/);
    const mixed=zipFiles(await save('goodsWorkshop'));
    assert.match(mixed.get('aw_goods_batch/info.txt').toString(),/0\.31\+/);
    assert.match(mixed.get('aw_goods_batch/aw-ascii.txt').toString(),/goods\[kind:item,type:WEAPON/);
    const known='interior[kind:fixture,type:Chair]';
    await open();
    await p.setInputFiles('#goodsArchive',input('interiors.zip',sample.workshop));
    await p.waitForFunction(()=>manifest?.id==='aw_interiors');
    assert.equal(await p.evaluate(()=>manifest.text),baseline);
    const restore=text=>p.evaluate(text=>restoreProject(text),text);
    for(const bad of ['fixture,type:Piano','station,type:kitchen','station,group:Kitchen','production,state:busy',
      'exhibit,group:tools','exhibit,group:drink,alpha:0','food,type:DRINK,source:abc','pantry,type:BAD',
      'food,type:MEAT,source:COW,subtype:STEAK','food,type:DRINK,alpha:00','food,type:DRINK,type:PLANT','pantry,type:MIXED,source:PLANT']){
      await assert.rejects(restore(baseline.replace(known,'interior[kind:'+bad+']')),bad);
    }
    for(const text of [baseline.replace('format = 10','format = 9'),baseline+'interior[alpha:85,type:Chair,kind:fixture] = 0\n',
        baseline.replace(' = 0\n',' = 1,2@5\n')])await assert.rejects(restore(text));
    assert.equal(await p.evaluate(()=>manifest.text),baseline);
    await p.evaluate(k=>selectRule(k),known);await p.fill('#index','55');await p.click('#brookApply');
    assert.ok(await p.evaluate(k=>manifest.text.includes(k+' = 55'),known));
    await p.click('#brookUndo');assert.equal(await p.evaluate(()=>manifest.text),baseline);
    await p.reload();await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const pack of [sample,custom])for(const data of [pack.normal,pack.workshop])
      assert.match(await check([input(pack.id+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('interiors.zip',sample.normal),input('decor.zip',custom.normal)]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString('utf8'),/有 8 条相同条件/);
    const probe=async(id,keys,group='terrain')=>{
      const bytes=await p.evaluate(async({id,keys,group})=>{
        const text=goodsText(id,keys,'Coverage')+'group = '+group+'\n';
        return [...new Uint8Array(await archive([[id+'/tiles.png',new Uint8Array(await(await toPng(goodsAtlas())).arrayBuffer())],
          [id+'/aw-ascii.txt',encode(text)]]).arrayBuffer())];
      },{id,keys,group});
      return input(id+'.zip',Buffer.from(bytes));
    };
    const original=await probe('aw_goods',await p.evaluate(()=>goodsKeys));
    const full=input('interiors.zip',sample.normal);
    const warning=async(files,patterns)=>{
      assert.match(await check(files),new RegExp('通过 0 · 提醒 '+files.length+' · 待修复 0'));
      const report=(await save('checkExport')).toString('utf8');
      for(const term of patterns)assert.match(report,term);
    };
    const clean=async files=>assert.match(await check(files),new RegExp('通过 '+files.length+' · 提醒 0 · 待修复 0'));
    await warning([full,original],[/地面食物可能同格重复绘制/,/容器内餐饮与原有内容图标可能重叠/,/请分开启用 aw_goods 和 aw_interiors/]);
    const item='goods[kind:item,type:FOOD,subtype:ITEM_FOOD_STEW]';
    const food='interior[kind:food,type:FOOD,subtype:ITEM_FOOD_STEW]';
    const pantry='interior[kind:pantry,type:DRINK,source:MUSHROOM_HELMET_PLUMP]';
    const barrel='goods[kind:item,type:BARREL]',inside='goods[kind:inside,content:drink]';
    await warning([await probe('both',[item,food,pantry,inside])],[/本包中地面食物/,/容器内餐饮/]);
    await warning([await probe('base',[item]),await probe('floor',['interior[kind:food,type:FOOD]'],'extra')],[/地面食物/]);
    await clean([await probe('disjoint',[item,food.replace('STEW','ROAST'),pantry,barrel,'goods[kind:inside,content:seed]'])]);
    await clean([await probe('ale',[pantry]),await probe('shell',[barrel])]);
    await clean([await probe('source',['interior[kind:food,type:FOOD,source:PLANT]']),await probe('rock',['goods[kind:item,type:FOOD,mineral:IRON]'])]);
    const kitchen='interior[kind:station,type:Kitchen]',working='interior[kind:production,state:working]';
    const display='interior[kind:fixture,type:DisplayFurniture]',weapon='interior[kind:exhibit,group:weapon]';
    const frames=await probe('frames',[kitchen,display]),symbols=await probe('symbols',[working,weapon]);
    await warning([frames,symbols],[/工坊与生产状态/,/家具与展品/,/合入同包或设置不同的 group/]);
    await clean([frames,await probe('overlay',[working,weapon],'extra')]);
    await clean([await probe('merged',[kitchen,working,display,weapon])]);
    await clean([await probe('bed',['interior[kind:fixture,type:Bed]']),symbols]);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor31 offline: 96 interior rules, 8 standalone PNGs, 575 unambiguous suggested filenames, scoped coverage, missing art, transparent audit, Workshop, ZIP round trips, same-tile food and fixture overlap hints');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,1300));process.exitCode=1});
