// AW Classic ASCII 0.27. Generated views are local simulations, never gameplay evidence.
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
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-forest'+name+'.png')});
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
    const asURL=(id='forestMap')=>p.evaluate(id=>$(id).toDataURL(),id);
    const fits=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('forestMaker').scrollWidth<=$('forestMaker').clientWidth+1);
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    await p.click('#forestMaker summary');
    await p.waitForFunction(()=>$('forestFill').textContent);
    const snap=await asURL();
    const generated=await save('forestZip'),sheet=await save('forestSheet','fx-forest-sheet.png');
    assert.equal(sheet.readUInt32BE(16),160);
    assert.equal(sheet.readUInt32BE(20),72);
    await capture('forestMaker','');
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
    const evidence=await p.evaluate(()=>{
      const s=forestAtlas(),g=s.getContext('2d');
      const alpha=[...new Set(g.getImageData(0,0,160,72).data.filter((_,i)=>i%4===3))].sort((a,b)=>a-b);
      const trees=Array.from({length:4},(_,i)=>g.getImageData(40*i,0,40,60).data.join(','));
      const cell=Array.from({length:20},(_,i)=>g.getImageData(8*i,60,8,12).data);
      return {alpha,trees:new Set(trees).size,distinct:new Set(cell.map(d=>d.join(','))).size,used:cell.filter(d=>d.some(v=>v)).length};
    });
    assert.deepEqual(evidence,{alpha:[0,255],trees:4,distinct:20,used:20});
    const stamps=params=>p.evaluate(view=>{
      const canvas=canvasOf(192,96),ctx=canvas.getContext('2d'),seen=[];
      const {rows,grid}=forestBuild([['',new Map()]],forestPack);
      ctx.drawImage=(_,sx,sy,w,h,x,y)=>seen.push([sx/8+sy/12*20,x,y,Math.round(ctx.globalAlpha*255)]);
      forestDraw(canvas,null,grid,rows,view.t??36,view);
      return seen;
    },params);
    const has=(rows,...args)=>rows.some(row=>args.every((v,i)=>row[i]===v));
    const windy=await stamps({t:2,wind:0});
    assert.ok(has(windy,0,2,0)&&has(windy,5,41,0));
    assert.ok(has(windy,10,80,0)&&has(windy,15,152,0));
    const quiet=await stamps({wind:0,t:0});
    assert.ok(has(quiet,0,0,0)&&has(quiet,82,16,48));
    const normalView=await stamps({});
    assert.ok(normalView.some(row=>row[3]===80)&&normalView.some(row=>row[3]===60));
    assert.ok((await stamps({avoid:false})).every(row=>row[3]===255));
    for(const n of [1,2,4,5,9]){
      const v=await stamps({units:n}),offset=n===1?0:n<=4?1:2;
      assert.ok(has(v,108+offset,56,72)&&has(v,111+offset,64,84));
    }
    for(let i=0;i<4;i++){
      const state=await stamps({t:i*2});
      assert.ok(has(state,100+i)&&has(state,104+i)&&has(state,114+i,104,72));
    }
    assert.ok(!has(await stamps({t:8}),114));
    assert.ok(has(await stamps({stage:'upper'}),118));
    const capacity=await p.evaluate(()=>{
      const groups=Array.from({length:28},(_,i)=>['TREE_'+String(i).padStart(43,'0'),new Map()]);
      const {rows,sheet,text}=forestBuild(groups,forestPack);
      return [rows.length,sheet.height,text.length];
    });
    assert.deepEqual(capacity,[420,2016,36000]);
    await assert.rejects(p.evaluate(()=>forestBuild(Array(29).fill(['',new Map()]),forestPack)));
    for(const value of ['upper','ground','mixed']){
      await choose('forestStage',value);
      if(value!=='mixed')await capture('forestMap','-'+value);
    }
    assert.equal(await asURL(),snap);
    await range('forestWind',-3);assert.notEqual(await asURL(),snap);
    await range('forestWind',1);assert.equal(await asURL(),snap);
    await p.uncheck('#forestAvoid');assert.notEqual(await asURL(),snap);
    await p.check('#forestAvoid');assert.equal(await asURL(),snap);
    await p.click('#forestPlay');
    await p.waitForFunction(()=>$('forestTime').value!=='36');
    await p.click('#forestPlay');await range('forestTime',36);
    const sample=async name=>Buffer.from(await p.evaluate(name=>{
      const c=canvasOf(name==='strip'?32:24,name==='strip'?12:36),g=c.getContext('2d');
      if(name==='TEA'||name==='MACADAMIA'){
        g.drawImage(orchardAtlas(),24,name==='TEA'?216:72,24,36,0,0,24,36);
      }else if(name==='green'){
        g.fillStyle='#168848';g.fillRect(3,4,18,15);
        g.fillStyle='#871d24';g.fillRect(10,19,4,14);
      }else if(name==='red'){
        g.fillStyle='#fe372a';g.fillRect(4,14,16,14);
        g.fillStyle='#36cd68';g.fillRect(11,10,4,4);
      }else if(name==='strip'){
        g.drawImage(forestAtlas(),0,60,32,12,0,0,32,12);
      }else if(name==='fruit'){
        g.drawImage(forestAtlas(),64,60,8,12,0,0,24,36);
      }else if(name==='block'){
        g.fillStyle='#484e99';g.fillRect(3,6,12,12);
      }
      return c.toDataURL().split(',')[1];
    },name),'base64');
    const png=(name,data)=>input(name,data,'image/png');
    const read=async files=>{
      await p.setInputFiles('#forestFiles',files);
      await p.waitForFunction(()=>!$('forestPick').disabled);
    };
    const drop=async files=>{
      await p.evaluate(files=>{
        const transfer=new DataTransfer();
        for(const [name,bytes] of files)transfer.items.add(new File([new Uint8Array(bytes)],name,{type:'image/png'}));
        $('forestImport').dispatchEvent(new DragEvent('drop',{dataTransfer:transfer,bubbles:true,cancelable:true}));
      },files.map(([name,b])=>[name,[...b]]));
      await p.waitForFunction(()=>!$('forestPick').disabled);
    };
    const mac=await sample('MACADAMIA'),tea=await sample('TEA');
    const red=await sample('red'),green=await sample('green'),block=await sample('block');
    await p.fill('#forestId','aw_forest_multi');
    if(out){
      const inputs=path.join(out,'forest-input');
      fs.mkdirSync(inputs,{recursive:true});
      fs.writeFileSync(path.join(inputs,'TEA__tree.png'),tea);
      fs.writeFileSync(path.join(inputs,'MACADAMIA__tree.png'),mac);
    }
    await read([png('TEA__tree.png',tea),png('MACADAMIA__tree.png',mac)]);
    await p.waitForFunction(()=>!$('forestZip').disabled);
    const row=n=>p.locator('#forestQueue article').nth(n);
    assert.equal(await row(0).locator('input').inputValue(),'TEA');
    assert.equal(await row(1).locator('select').inputValue(),'tree');
    const multi=await save('forestZip','multi.zip'),all=zipFiles(multi);
    const rules=all.get('aw_forest_multi/aw-ascii.txt').toString('utf8');
    assert.equal(all.get('aw_forest_multi/tiles.png').readUInt32BE(20),144);
    assert.match(rules,/forest\[kind:tree,species:MACADAMIA\] = 0/);
    assert.match(rules,/forest\[kind:tree,species:TEA\] = 120/);
    assert.match(rules,/forest\[kind:drop,species:TEA\] = 234,235,236,237@2/);
    const first=await asURL();
    await choose('forestGroup','TEA');assert.notEqual(await asURL(),first);
    const split=zipFiles(await save('forestBatch','aw_forest-packs.zip'));
    assert.equal(split.size,4);
    for(const name of ['aw_forest_multi_macadamia','aw_forest_multi_tea']){
      const preview=split.get('preview/'+name+'.png');
      assert.deepEqual([preview.readUInt32BE(16),preview.readUInt32BE(20)],[768,384]);
      assert.ok(zipFiles(split.get('packs/'+name+'.zip')).has(name+'/aw-ascii.txt'));
    }
    await drop([['MACADAMIA__fruit.png',await sample('fruit')],['TEA__flame.png',await sample('strip')]]);
    assert.equal(await p.locator('#forestQueue article').count(),4);
    assert.match(await row(3).textContent(),/四帧/);
    await capture('forestMaker','-batch');
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits(),'generator '+width);
      if(width===390)await capture('forestMaker','-narrow');
    }
    await read([png('TEA__tree.png',tea)]);
    assert.ok(await p.isDisabled('#forestZip')&&await p.isDisabled('#forestUse'));
    assert.match(await row(0).textContent(),/冲突/);
    assert.match(await row(4).textContent(),/冲突/);
    await capture('forestMaker','-conflict');
    await row(4).locator('select').selectOption('damaged');
    assert.ok(await p.isEnabled('#forestZip'));
    await p.click('#forestReset');
    assert.equal(await asURL(),snap);
    await drop([['portrait.png',green],['unknown.png',red],['<img>.png',block]]);
    assert.equal(await row(0).locator('select').inputValue(),'tree');
    assert.equal(await row(1).locator('select').inputValue(),'fruit');
    assert.equal(await row(2).locator('select').inputValue(),'');
    assert.equal(await p.locator('#forestQueue img').count(),0);
    assert.match(await row(2).textContent(),/待选/);
    await row(2).locator('select').selectOption('ember');
    await row(2).locator('input').fill('bad:id');
    await p.waitForFunction(()=>$('forestQueue').textContent.includes('ID 无效'));
    await row(2).locator('input').fill('oak');
    await p.waitForFunction(()=>!$('forestZip').disabled);
    await p.fill('#forestId','../bad');
    await p.waitForFunction(()=>$('forestInfo').textContent.includes('图包 ID'));
    await p.fill('#forestId','my_woods');
    await p.waitForFunction(()=>!$('forestZip').disabled);
    const corrupt=Buffer.from(mac);corrupt[corrupt.length-1]^=1;
    await read([png('bad.png',corrupt),png('empty.png',await sample('blank'))]);
    assert.ok(await p.isDisabled('#forestZip'));
    assert.match(await row(3).textContent(),/校验/);
    await row(4).locator('button').click();await row(3).locator('button').click();
    const inherits=await p.evaluate(()=>{
      const sheet=$('forestStrip'),ctx=sheet.getContext('2d');
      const generic=ctx.getImageData(0,0,40,60).data;
      $('forestGroup').value='OAK';$('forestGroup').dispatchEvent(new Event('input'));
      const specific=ctx.getImageData(0,0,40,60).data;
      return generic.every((v,i)=>v===specific[i]);
    });
    assert.ok(inherits);
    const custom=await save('forestZip');
    assert.notDeepEqual(generated,custom);
    assert.match(zipFiles(custom).get('my_woods/aw-ascii.txt').toString('utf8'),/forest\[kind:ember,species:OAK\] = 224\n/);
    await p.click('#forestUse');
    await p.waitForFunction(()=>manifest?.id==='my_woods');
    assert.ok(await p.isDisabled('#forestUse'));
    await p.reload();await p.click('#forestDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_forest');
    const initial=await text();
    assert.equal(initial,await p.evaluate(()=>forestText()));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.27\+/);
    const normal=await save('zip','aw_forest.zip');
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    if(out)fs.writeFileSync(path.join(out,'fx-forest-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
    const workshop=await save('workshopZip','aw_forest-workshop.zip');
    await p.locator('#workshop summary').click();
    for(const b of [generated,normal,workshop]){
      const files=zipFiles(b);
      assert.deepEqual(files.get('aw_forest/tiles.png'),sheet);
      assert.equal(files.get('aw_forest/aw-ascii.txt').toString('utf8'),initial);
    }
    assert.equal(await restore(initial),15);
    assert.equal(await text(),initial);
    const tree='forest[kind:tree]';
    await open(tree);await capture('brookLab','-panel');
    assert.equal(await p.locator('#brookBind option').count(),15);
    for(const key of [tree,'forest[kind:dead]','forest[kind:fruit]','forest[kind:flame]','forest[kind:ember]','forest[kind:drop]']){
      await open(key);assert.match(await p.textContent('#brookLabel'),/森林/);
      assert.equal(await p.locator('[data-mode=animation]').isVisible(),/flame|ember|drop/.test(key));
      assert.ok(await p.locator('[data-mode=variant]').isHidden());
      assert.equal(await p.inputValue('#brookAlpha'),'255',key);
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');assert.equal(await text(),initial);
    }
    for(const bad of ['kind:bloom','kind:tree,mask:1','kind:dead,season:fall','kind:tree,phase:1','kind:tree,alpha:256',
           'kind:tree,species:Willow','kind:tree,species:2A','kind:tree,species:','kind:tree,species:'+('A'.repeat(49)),
           'kind:tree,kind:dead','kind:tree,species:A,species:B','kind:tree,shape:5x5']){
      await assert.rejects(restore(initial.replace(tree,'forest['+bad+']')),bad);
    }
    await assert.rejects(restore(initial.replace('format = 10','format = 9')));
    await assert.rejects(restore(initial+'forest[alpha:7,kind:fruit] = 1\n'));
    for(const index of ['16','19','40','119','3|4','3,4@3'])await assert.rejects(restore(initial.replace('= 0\n','= '+index+'\n')));
    for(const index of ['1|2','1,120@1','3,4@0'])await assert.rejects(restore(initial.replace('100,101,102,103@2',index)));
    assert.equal(await text(),initial);
    assert.equal(await restore(initial.replace('100,101,102,103@2','100')),15);
    await restore(initial);
    const special='forest[kind:tree,species:OAK]';
    await open(tree);
    await p.click('#canopyScope summary');
    assert.ok(await p.isHidden('#canopyHeight')&&await p.isHidden('#canopyWhen'));
    await p.fill('#canopySpecies','oak');await p.click('#canopyChoose');
    assert.equal(await p.inputValue('#brookBind'),special);
    await p.fill('#index','6');await p.click('#brookApply');
    assert.ok((await text()).includes(special+' = 6'));
    await p.click('#brookUndo');assert.equal(await text(),initial);
    await p.click('#canopyScope summary');
    const mixed=initial+special+' = 3\ncanopy[kind:tree] = 5\narbor[kind:tree] = 10\n';
    assert.equal(await restore(mixed),18);assert.equal(await text(),mixed);
    await restore(initial);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const [name,data] of [['generated',generated],['standard',normal],['workshop',workshop],['custom',custom]])
      assert.match(await check([input(name+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    for(const [name,data] of [['multi',multi],['mac',split.get('packs/aw_forest_multi_macadamia.zip')],['tea',split.get('packs/aw_forest_multi_tea.zip')]])
      assert.match(await check([input(name+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor27 offline: 4 states, wind and occlusion, grouped drops, batch PNG import, image and filename hints, species conflicts, combined and split ZIPs, workshop and undo');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,730));process.exitCode=1});
