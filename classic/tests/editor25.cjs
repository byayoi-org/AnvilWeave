// AW Classic ASCII 0.25. Generated views are local simulations, never gameplay evidence.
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
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-canopy'+name+'.png')});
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
    const asURL=(id='canopyMap')=>p.evaluate(id=>$(id).toDataURL(),id);
    const fits=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('canopyMaker').scrollWidth<=$('canopyMaker').clientWidth+1);
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const loadPNG=async (name,data)=>{
      await p.setInputFiles('#canopyFile',input(name,data,'image/png'));
      await p.waitForFunction(()=>$('canopyInfo').textContent&&!$('canopyZip').disabled);
      return p.textContent('#canopyInfo');
    };
    await p.click('#canopyMaker summary');
    await p.waitForFunction(()=>$('canopyArea').textContent);
    const snap=await asURL();
    const generated=await save('canopyZip'),sheet=await save('canopySheet','fx-canopy-sheet.png');
    assert.equal(sheet.readUInt32BE(16),160);
    assert.equal(sheet.readUInt32BE(20),84);
    const [variants,alphas,count,jobs]=await p.evaluate(()=>{
      const {mask,trees}=canopyTint(canopyExample(),canopyColors);
      const s=canopyAtlas(trees,mask),ctx=s.getContext('2d');
      const colors=new Set(trees.map(c=>c.toDataURL())),pixels=ctx.getImageData(0,0,160,84).data;
      const used=Array.from({length:30},(_,i)=>ctx.getImageData(i%20*8,60+Math.floor(i/20)*12,8,12).data);
      return [colors.size,Array.from(new Set(pixels.filter((_,i)=>i%4===3))).sort((a,b)=>a-b),
        used.filter(cell=>cell.some(v=>v)).length,new Set(used.slice(22).map(cell=>cell.join(','))).size];
    });
    assert.equal(variants,4);assert.deepEqual(alphas,[0,255]);assert.equal(count,30);assert.equal(jobs,8);
    await capture('canopyMaker','');
    const stamps=options=>p.evaluate(params=>{
      const c=canvasOf(192,96),ctx=c.getContext('2d'),seen=[];
      const geo={w:8,h:12,cols:20,rows:7,count:140};
      const rows=canopyRows(parseConfig(canopyText(),{naturalWidth:160,naturalHeight:84}).next);
      ctx.drawImage=(_,sx,sy,w,h,x,y)=>seen.push([sx/8+sy/12*20,x,y,Math.round(ctx.globalAlpha*255)]);
      canopyDraw(c,null,geo,rows,params.tick??36,params);
      return seen;
    },options);
    const autumn=await stamps({});
    const has=(rows,...args)=>rows.some(row=>args.every((v,i)=>row[i]===v));
    assert.ok(has(autumn,10,9,0,255)&&has(autumn,92,24,48,255));
    assert.ok(has(autumn,114)&&has(autumn,120)&&has(autumn,121));
    assert.ok(has(autumn,124)&&has(autumn,128));
    assert.ok(autumn.some(row=>row[3]===60)&&autumn.some(row=>row[3]===96));
    assert.ok(!(await stamps({avoid:false})).some(row=>row[3]===60||row[3]===96));
    assert.ok(has(await stamps({tick:38}),125)&&has(await stamps({tick:40}),126));
    const upper=await stamps({level:1,season:'spring'});
    assert.deepEqual([...new Set(upper.map(a=>a[0]))].sort(),[100,101,102,103]);
    assert.deepEqual(upper,await stamps({level:1,season:'spring',tick:14}));
    for(const [id,options] of Object.entries({canopySeason:['winter','summer','spring','autumn'],canopyLevel:['1','2','3','0']})){
      const views=new Set();
      for(const opt of options){
        await choose(id,opt);views.add(await asURL());
        if(opt!=='0'&&opt!=='autumn')await capture('canopyMap','-'+opt);
      }
      assert.equal(views.size,4);assert.equal(await asURL(),snap);
    }
    for(const id of ['canopyJobs','canopyAvoid']){
      await p.uncheck('#'+id);assert.notEqual(await asURL(),snap);
      await p.check('#'+id);assert.equal(await asURL(),snap);
    }
    await p.click('#canopyPlay');
    await p.waitForFunction(()=>Number($('canopyTime').value)!==36);
    await p.click('#canopyPlay');await range('canopyTime',36);
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits(),'generator '+width);
      if(width===390)await capture('canopyMaker','-narrow');
    }
    // A transparent padded PNG with a green canopy and unchanged trunk.
    const sample=async (width=47,height=59,empty=false,opaque=false)=>Buffer.from(await p.evaluate(([w,h,empty,opaque])=>{
      const c=canvasOf(w,h),g=c.getContext('2d');
      if(opaque){g.fillStyle='#172b3f';g.fillRect(0,0,w,h)}
      if(!empty){
        g.fillStyle='#168848';g.fillRect(12,4,16,8);
        g.fillStyle='#871d24';g.fillRect(18,12,4,24);
      }
      return c.toDataURL().split(',')[1];
    },[width,height,empty,opaque]),'base64');
    const png=await sample();
    assert.match(await loadPNG('test-tree.png',png),/5 × 5/);
    assert.match(await p.textContent('#canopySource'),/30 × 60/);
    const pixel=(x,y)=>p.evaluate(([x,y])=>[...$('canopyStrip').getContext('2d').getImageData(x,y,1,1).data],[x,y]);
    assert.deepEqual(await pixel(4,0),[0,0,0,0]);
    assert.deepEqual(await pixel(5,0),[145,198,83,255]);
    for(let i=0;i<4;i++)assert.deepEqual(await pixel(i*40+20,59),[135,29,36,255]);
    await p.check('#canopyKeep0');assert.ok(await p.isDisabled('#canopyColor0'));
    assert.deepEqual(await pixel(5,0),[22,136,72,255]);
    await range('canopyColor2','#ff2277');
    assert.deepEqual(await pixel(100,3),[255,34,119,255]);
    await choose('canopyMode','none');assert.deepEqual(await pixel(100,3),[22,136,72,255]);
    const paint=async pen=>{
      await choose('canopyPen',pen);
      const el=p.locator('#canopyMask');
      await el.scrollIntoViewIfNeeded();
      const box=await el.boundingBox();
      await p.mouse.click(box.x+20.5*box.width/40,box.y+3.5*box.height/60);
    };
    await paint('leaf');assert.deepEqual(await pixel(100,3),[255,34,119,255]);
    await paint('wood');assert.deepEqual(await pixel(100,3),[22,136,72,255]);
    await paint('auto');await choose('canopyMode','auto');assert.deepEqual(await pixel(100,3),[255,34,119,255]);
    await p.click('#canopyClear');
    const keep=await asURL('canopyStrip');
    const corrupt=Buffer.from(png);corrupt[corrupt.length-1]^=1;
    for(const data of [corrupt,Buffer.from('bad PNG'),await sample(32,32,true),await sample(2049,40)]){
      assert.match(await loadPNG('broken.png',data),/保留上一张/);
      assert.equal(await asURL('canopyStrip'),keep);
    }
    await loadPNG('opaque.png',await sample(47,59,false,true));
    assert.match(await p.textContent('#canopyArea'),/未检测到透明/);
    await p.click('#canopyReset');assert.equal(await asURL(),snap);
    await loadPNG('padded.png',png);
    await p.fill('#canopyId','../bad');await p.click('#canopyZip');
    assert.match(await p.textContent('#canopyInfo'),/图包 ID/);
    await p.fill('#canopyId','my_tree');
    await p.fill('#canopyRaw','bad:id');await p.click('#canopyZip');
    assert.match(await p.textContent('#canopyInfo'),/植物 ID/);
    await p.fill('#canopyRaw','red_willow');
    const custom=await save('canopyZip');
    assert.notDeepEqual(generated,custom);assert.equal(await text(),undefined);
    await p.click('#canopyUse');
    await p.waitForFunction(()=>manifest?.id==='my_tree');
    assert.match(await text(),/species:RED_WILLOW/);
    assert.ok(await p.isDisabled('#canopyUse'));
    await p.reload();await p.click('#canopyDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_canopy');
    const initial=await text();
    assert.equal(initial,await p.evaluate(()=>canopyText()));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.25\+/);
    const normal=await save('zip','aw_canopy.zip');
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    if(out)fs.writeFileSync(path.join(out,'fx-canopy-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
    const workshop=await save('workshopZip','aw_canopy-workshop.zip');
    await p.locator('#workshop summary').click();
    assert.equal(await restore(initial),28);
    assert.equal(await text(),initial);
    const tree='canopy[kind:tree,season:spring]';
    await open(tree);await capture('brookLab','-panel');
    assert.equal(await p.locator('#brookBind option').count(),34);
    assert.ok(await p.locator('[data-mode=animation]').isHidden());
    assert.ok(await p.locator('[data-mode=variant]').isHidden());
    for(const [key,opacity] of Object.entries({
      [tree]:255,'canopy[kind:shrub,season:spring]':230,'canopy[kind:vine]':220,
      'canopy[kind:sapling]':230,'canopy[kind:harvest]':255,'canopy[kind:fell]':255,
    })){
      await open(key);assert.match(await p.textContent('#brookLabel'),/树冠/);
      assert.equal(await p.locator('[data-mode=animation]').isVisible(),/harvest|fell/.test(key));
      assert.equal(await p.inputValue('#brookAlpha'),String(opacity),key);
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');assert.equal(await text(),initial);
    }
    for(const bad of ['kind:bloom','kind:tree,level:2','kind:trunk,level:0','kind:twig,level:256','kind:tree,season:fall',
           'kind:tree,stage:sprout','kind:tree,density:void','kind:tree,alpha:256','kind:tree,alpha:00',
           'kind:tree,species:Willow','kind:tree,species:2A','kind:tree,species:','kind:tree,species:'+('A'.repeat(49)),
           'kind:tree,kind:crown','kind:tree,species:A,species:B','kind:tree,shape:5x5']){
      await assert.rejects(restore(initial.replace(tree,'canopy['+bad+']')),bad);
    }
    await assert.rejects(restore(initial.replace('format = 10','format = 9')));
    await assert.rejects(restore(initial+'canopy[alpha:7,kind:vine] = 1\n'));
    for(const index of ['16','19','60','139','3|4','3,4@3'])await assert.rejects(restore(initial.replace('= 0\n','= '+index+'\n')));
    for(const index of ['1|2','120,140@1','3,4@0'])await assert.rejects(restore(initial.replace('122,123,124,125@2',index)));
    assert.equal(await text(),initial);
    assert.equal(await restore(initial.replace('122,123,124,125@2','122')),28);
    const special='canopy[kind:trunk,season:summer,species:OAK,level:2]';
    await restore(initial);
    await open('canopy[kind:trunk,season:summer]');
    await p.click('#canopyScope summary');
    await p.fill('#canopyZ','256');await p.click('#canopyChoose');
    assert.match(await p.textContent('#canopyStatus'),/255/);
    await p.fill('#canopyZ','2');await p.fill('#canopySpecies','bad:x');await p.click('#canopyChoose');
    assert.match(await p.textContent('#canopyStatus'),/植物 ID/);
    await p.fill('#canopySpecies','oak');await p.click('#canopyChoose');
    assert.equal(await p.inputValue('#brookBind'),special);
    assert.equal(await text(),initial);
    await p.fill('#index','6');await p.click('#brookApply');
    assert.ok((await text()).includes(special+' = 6'));
    await p.click('#brookUndo');assert.equal(await text(),initial);
    assert.equal(await p.inputValue('#brookBind'),special);
    await open('canopy[kind:vine]');
    assert.ok(await p.isHidden('#canopyHeight'));
    await choose('canopyWhen','winter');await p.fill('#canopySpecies','GRAPE');await p.click('#canopyChoose');
    assert.equal(await p.inputValue('#brookBind'),'canopy[kind:vine,season:winter,species:GRAPE]');
    await p.click('#canopyScope summary');
    const mixed=initial+special+' = 3\norchard[kind:tree] = 5\n';
    assert.equal(await restore(mixed),30);assert.equal(await text(),mixed);
    await open(special);
    assert.equal(await p.inputValue('#brookBind'),special);
    await p.fill('#index','6');await p.click('#brookApply');
    assert.ok((await text()).includes(special+' = 6'));
    await p.click('#brookUndo');assert.equal(await text(),mixed);
    await restore(initial);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const [name,data] of [['generated',generated],['standard',normal],['workshop',workshop],['custom',custom]])
      assert.match(await check([input(name+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('generated.zip',normal),input('custom.zip',custom)]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString('utf8'),/有 5 条相同条件/);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor25 offline: PNG import and trim, 5x5 root, 4 palettes, brush correction, 3 heights, shrubs, vines, 2 work animations, 28 rules, import, undo, Workshop and ZIP diagnostics');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,730));process.exitCode=1});
