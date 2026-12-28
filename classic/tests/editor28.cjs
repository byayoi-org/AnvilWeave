// AW Classic ASCII 0.28. Generated views are local simulations, never gameplay evidence.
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
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-wild'+name+'.png')});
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
    const asURL=(id='wildMap')=>p.evaluate(id=>$(id).toDataURL(),id);
    const fits=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('wildMaker').scrollWidth<=$('wildMaker').clientWidth+1);
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    await p.click('#wildMaker summary');
    await p.waitForFunction(()=>$('wildSource').textContent);
    const snap=await asURL();
    const generated=await save('wildZip'),sheet=await save('wildSheet','fx-wild-sheet.png');
    assert.equal(sheet.readUInt32BE(16),160);
    assert.equal(sheet.readUInt32BE(20),120);
    await capture('wildMaker','');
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
    const normal=await save('wildZip','aw_wild.zip');
    const workshop=await save('wildWorkshop','aw_wild-workshop.zip');
    assert.deepEqual(generated,normal);
    const baseline=await p.evaluate(()=>wildText());
    const fxBaseline=await p.evaluate(()=>wildText('aw_wild_fx',true));
    const evidence=await p.evaluate(()=>{
      const s=wildAtlas(),g=s.getContext('2d');
      const alpha=[...new Set(g.getImageData(0,0,160,120).data.filter((_,i)=>i%4===3))].sort((a,b)=>a-b);
      const compare=forestAtlas().getContext('2d').getImageData(0,0,160,72).data;
      const same=g.getImageData(0,0,160,72).data.every((v,i)=>v===compare[i]);
      const cells=Array.from({length:80},(_,i)=>g.getImageData(i%20*8,72+12*Math.floor(i/20),8,12).data);
      const edge=(tile,x,y,w,h)=>Array.from({length:w*h},(_,n)=>{
        const k=4*((y+Math.floor(n/w))*8+x+n%w);
        return tile.slice(k,k+4).join(',');
      }).join('/');
      let seams=true;
      for(let i=0;i<16;i++)for(let j=0;j<16;j++){
        if(!!(i&1)===!!(j&4))seams&&=edge(cells[i],0,0,8,1)===edge(cells[j],0,11,8,1);
        if(!!(i&2)===!!(j&8))seams&&=edge(cells[i],7,0,1,12)===edge(cells[j],0,0,1,12);
      }
      return {same,alpha,seams,distinct:new Set(cells.map(c=>c.join(','))).size,used:cells.filter(c=>c.some(v=>v)).length};
    });
    assert.deepEqual(evidence,{same:true,alpha:[0,255],seams:true,distinct:80,used:80});
    const stamps=view=>p.evaluate(view=>{
      const c=canvasOf(192,96),ctx=c.getContext('2d'),seen=[];
      const grid={w:8,h:12,cols:20,rows:10,count:200};
      const rows=wildRows(parseConfig(wildText(),{naturalWidth:160,naturalHeight:120}).next);
      ctx.drawImage=(_,sx,sy,w,h,x,y)=>seen.push([sx/8+sy/12*20,x/8,y/12,Math.round(ctx.globalAlpha*255)]);
      wildDraw(c,null,grid,rows,view.tick||0,view);
      return seen;
    },view);
    const has=(rows,...args)=>rows.some(row=>args.every((v,i)=>row[i]===v));
    const front=await stamps({stage:'front'});
    for(let i=0;i<16;i++)assert.ok(has(front,120+i,1+3*(i%8),1+4*Math.floor(i/8)));
    for(let i=0;i<4;i++){
      const t=i*2;
      const thin=await stamps({stage:'burn',density:49,tick:t});
      const dense=await stamps({stage:'burn',density:50,tick:t});
      assert.ok(has(thin,140+i,8,2,195)&&has(dense,144+i,8,2,130));
      assert.ok(has(thin,136+i,8,4));
      assert.ok(thin.some(([tile,,,a])=>tile===190+i&&a===220));
      assert.ok(has(await stamps({stage:'ash',tick:t}),148+i,6,4,180));
      assert.ok(has(await stamps({stage:'ash',tick:t}),194+i,6,4,170));
      assert.ok(has(await stamps({stage:'recover',tick:t}),152+i,1,4));
    }
    assert.ok(!(await stamps({stage:'burn',wind:0})).some(([tile])=>tile>=190&&tile<194));
    assert.ok(!(await stamps({stage:'recover',tick:8})).some(([tile])=>tile>=152&&tile<156));
    assert.ok(has(await stamps({stage:'recover',tick:31}),157,1,4,205));
    assert.ok(has(await stamps({stage:'recover',tick:32}),158,1,4,150));
    const stacks=await stamps({stage:'stacks'});
    for(let i=0;i<30;i++)assert.ok(has(stacks,160+i,2+2*Math.floor(i/3),2+(i%3)*2));
    for(const units of [1,2,4,5,9]){
      const n=units===1?0:units<=4?1:2;
      assert.ok(has(await stamps({units}),160+n,2,7));
    }
    const views=new Set();
    for(const stage of ['green','burn','front','ash','recover','stacks','overview']){
      await p.click('#wildScene_'+stage);
      await range('wildTime',4);
      views.add(await asURL());await capture('wildMap','-'+stage);
    }
    assert.equal(views.size,7);assert.equal(await asURL(),snap);
    await p.click('#wildPlay');
    await p.waitForFunction(()=>$('wildTime').value!=='4');
    await p.click('#wildPlay');await range('wildTime',4);
    const packs=new Set();
    for(const theme of ['dune','frost','maple','grove']){
      await choose('wildTheme',theme);packs.add(await asURL('wildStrip'));
      if(theme==='frost')await capture('wildMap','-frost');
    }
    assert.equal(packs.size,4);assert.equal(await asURL(),snap);
    await range('wildFire','#36a3ef');assert.notEqual(await asURL(),snap);
    await p.click('#wildReset');assert.equal(await asURL(),snap);
    const png=async type=>Buffer.from(await p.evaluate(type=>{
      const c=canvasOf(40,60),g=c.getContext('2d');
      if(type==='seed'){
        g.fillStyle='#46c880';g.fillRect(6,5,28,20);
        g.fillStyle='#562514';g.fillRect(17,25,6,31);
      }else if(type==='patch'){g.fillStyle='#cd02ff';g.fillRect(0,0,40,60)}
      return c.toDataURL().split(',')[1];
    },type),'base64');
    const seed=await png('seed');
    await p.setInputFiles('#wildPNG',input('test-tree.png',seed,'image/png'));
    await p.waitForFunction(()=>!$('wildShape').disabled);
    assert.equal(await p.inputValue('#wildLeaf'),'#46c880');
    const palette=await asURL('wildStrip');
    await p.check('#wildShape');assert.notEqual(await asURL('wildStrip'),palette);
    const custom=await save('wildZip');
    const prior=await asURL('wildStrip');
    await p.setInputFiles('#wildPNG',input('broken.png',Buffer.from('bad image'),'image/png'));
    await p.waitForFunction(()=>$('wildInfo').textContent.includes('保留'));
    assert.equal(await asURL('wildStrip'),prior);await p.click('#wildReset');
    await p.fill('#wildIndex','199');
    await p.setInputFiles('#wildCellPNG',input('patch.png',await png('patch'),'image/png'));
    await p.waitForFunction(()=>!$('wildUndo').disabled);
    assert.notDeepEqual(await save('wildSheet'),sheet);
    await p.click('#wildUndo');assert.deepEqual(await save('wildSheet'),sheet);
    await p.fill('#wildIndex','119');assert.ok(await p.isDisabled('#wildPatch'));
    await p.fill('#wildIndex','120');
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits(),'generator '+width);
      if(width===390)await capture('wildMaker','-narrow');
    }
    await choose('wildMode','fx');
    assert.equal(await p.inputValue('#wildId'),'aw_wild_fx');
    assert.notEqual(await asURL(),snap);
    await capture('wildMaker','-fx');
    const fx=await save('wildZip','aw_wild_fx.zip'),fxWorkshop=await save('wildWorkshop','aw_wild_fx-workshop.zip');
    for(const [id,plain,full,config] of [['aw_wild',normal,workshop,baseline],['aw_wild_fx',fx,fxWorkshop,fxBaseline]]){
      for(const b of [plain,full]){
        const files=zipFiles(b);
        assert.deepEqual(files.get(id+'/tiles.png'),sheet);
        assert.equal(files.get(id+'/aw-ascii.txt').toString('utf8'),config);
      }
      const files=zipFiles(full),cover=files.get(id+'/preview.png');
      assert.match(files.get(id+'/info.txt').toString('utf8'),/Classic ASCII 0\.28\+/);
      assert.deepEqual([cover.readUInt32BE(16),cover.readUInt32BE(20)],[512,512]);
      if(out)fs.writeFileSync(path.join(out,id+'-cover.png'),cover);
    }
    assert.equal(fxBaseline.split('\n').filter(l=>l.startsWith('wild[')).length,59);
    assert.ok(!fxBaseline.includes('forest['));
    await p.fill('#wildId','../bad');await p.click('#wildZip');
    assert.match(await p.textContent('#wildInfo'),/图包 ID/);
    await p.fill('#wildId','aw_wild_fx');
    await p.click('#wildUse');
    await p.waitForFunction(()=>manifest?.id==='aw_wild_fx');
    assert.equal(await text(),fxBaseline);
    assert.ok(await p.isDisabled('#wildOpen'));
    await p.reload();await p.click('#wildMaker summary');
    const corrupt=Buffer.from(fxWorkshop);corrupt[130]^=1;
    await p.setInputFiles('#wildArchive',input('bad.zip',corrupt));
    await p.waitForFunction(()=>$('wildInfo').textContent.includes('保留'));
    assert.equal(await text(),undefined);
    for(const [data,expected] of [[fx,fxBaseline],[fxWorkshop,fxBaseline],[normal,baseline],[workshop,baseline]]){
      await p.reload();await p.click('#wildMaker summary');
      await p.setInputFiles('#wildArchive',input('pack.zip',data));
      await p.waitForFunction(()=>!!manifest&&!$('wildMaker').open);
      assert.equal(await text(),expected);
      assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.28\+/);
      assert.deepEqual(zipFiles(await save('zip')).get(expected===fxBaseline?'aw_wild_fx/tiles.png':'aw_wild/tiles.png'),sheet);
    }
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    const restored=zipFiles(await save('workshopZip')),published=zipFiles(workshop);
    assert.deepEqual(restored.get('aw_wild/info.txt'),published.get('aw_wild/info.txt'));
    assert.deepEqual(restored.get('aw_wild/preview.png'),published.get('aw_wild/preview.png'));
    await p.locator('#workshop summary').click();
    assert.equal(await restore(baseline),74);
    assert.equal(await text(),baseline);
    const fire='wild[kind:front,mask:0]',pile='wild[kind:stack,group:wood,tier:2]';
    await open(pile);await capture('brookLab','-panel');
    assert.equal(await p.locator('#brookBind option').count(),59);
    assert.ok(await p.isHidden('#canopyScope'));
    for(const [key,opacity] of [[fire,255],[pile,255],['wild[kind:smoke]',195],['wild[kind:plume]',130],
      ['wild[kind:ash]',180],['wild[kind:cinder]',170],['wild[kind:spark]',220],['wild[kind:grass]',150],
      ['wild[kind:litter]',135],['wild[kind:newgrass]',205],['wild[kind:sprout]',255]]){
      await open(key);assert.match(await p.textContent('#brookLabel'),/生态/);
      assert.equal(await p.locator('[data-mode=animation]').isVisible(),/blaze|plume|smoke|ash|cinder|spark|sprout/.test(key));
      assert.ok(await p.locator('[data-mode=variant]').isHidden());
      assert.equal(await p.inputValue('#brookAlpha'),String(opacity),key);
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');assert.equal(await text(),baseline);
    }
    for(const bad of ['kind:bloom','kind:char,mask:1','kind:front','kind:front,mask:16','kind:front,mask:01',
        'kind:stack','kind:stack,tier:0,group:wood','kind:stack,tier:4,group:wood','kind:stack,tier:1,group:bad',
        'kind:char,tier:1','kind:char,group:gear','kind:grass,alpha:256','kind:ash,alpha:00','kind:plume,species:OAK']){
      await assert.rejects(restore(baseline.replace(fire,'wild['+bad+']')),bad);
    }
    await assert.rejects(restore(baseline.replace('format = 10','format = 9')));
    await assert.rejects(restore(baseline+'wild[alpha:7,kind:litter] = 1\n'));
    for(const index of ['200','3|4','3,4@3'])await assert.rejects(restore(baseline.replace('= 120\n','= '+index+'\n')));
    for(const index of ['1|2','1,200@1','3,4@0'])await assert.rejects(restore(baseline.replace('136,137,138,139@2',index)));
    assert.equal(await text(),baseline);
    assert.equal(await restore(baseline.replace('136,137,138,139@2','136')),74);
    await restore(baseline);
    await open(fire);
    await p.fill('#index','122');await p.click('#brookApply');
    assert.ok((await text()).includes(fire+' = 122'));
    await p.click('#brookUndo');assert.equal(await text(),baseline);
    await p.reload();await p.click('#wildDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_wild');
    assert.equal(await text(),baseline);
    await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const [name,data] of [['standard',normal],['workshop',workshop],['custom',custom],['fx',fx],['fxWorkshop',fxWorkshop]])
      assert.match(await check([input(name+'.zip',data)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('all.zip',normal),input('fx.zip',fx)]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString('utf8'),/有 59 条相同条件/);
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor28 offline: 4 themes, seed and cell PNG, 16 joins, 10 stack groups, fire, smoke, ash, regrowth, 74/59 rules, ZIP reopen and Workshop');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,730));process.exitCode=1});
