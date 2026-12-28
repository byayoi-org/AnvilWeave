// AW Classic ASCII 0.26. Generated views are local simulations, never gameplay evidence.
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
      if(out)await p.locator('#'+id).screenshot({path:path.join(out,'fx-arbor'+name+'.png')});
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
    const asURL=(id='arborMap')=>p.evaluate(id=>$(id).toDataURL(),id);
    const fits=()=>p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&$('arborMaker').scrollWidth<=$('arborMaker').clientWidth+1);
    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const loadPNG=async (name,data)=>{
      await p.setInputFiles('#arborFile',input(name,data,'image/png'));
      await p.waitForFunction(()=>$('arborInfo').textContent&&!$('arborZip').disabled);
      return p.textContent('#arborInfo');
    };
    await p.click('#arborMaker summary');
    await p.waitForFunction(()=>$('arborArea').textContent);
    const snap=await asURL();
    const generated=await save('arborZip'),sheet=await save('arborSheet','fx-arbor-sheet.png');
    assert.equal(sheet.readUInt32BE(16),160);
    assert.equal(sheet.readUInt32BE(20),432);
    await capture('arborMaker','');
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
    const layers=zipFiles(await save('arborBundle','aw_arbor-layers.zip'));
    assert.equal(layers.size,7);
    for(const [name,w,h] of [['wood',40,60],['leaves',40,60],['fruit',40,60],['tree',40,60],['join',128,12],['fall-left',400,72],['fall-right',400,72]]){
      const f=layers.get('aw_arbor-layers/'+name+'.png');
      assert.deepEqual([f.readUInt32BE(16),f.readUInt32BE(20)],[w,h]);
    }
    for(const [n,name] of ['wood','leaves','fruit'].entries()){
      assert.deepEqual(await save('arborLayer'+n),layers.get('aw_arbor-layers/'+name+'.png'));
    }
    assert.deepEqual(zipFiles(generated).get('aw_arbor/tiles.png'),sheet);
    const evidence=await p.evaluate(()=>{
      const base=arborExample(),parts=arborSplit(base),s=arborAtlas(parts),g=s.getContext('2d');
      const c=canvasOf(40,60),ctx=c.getContext('2d');
      for(const layer of parts.layers)ctx.drawImage(layer,0,0);
      const same=ctx.getImageData(0,0,40,60).data.every((v,i)=>v===base.data.data[i]);
      const alpha=Array.from(new Set(g.getImageData(0,0,160,432).data.filter((_,i)=>i%4===3))).sort((a,b)=>a-b);
      const joins=Array.from({length:16},(_,i)=>g.getImageData(i===15?40:40+i*8,i===15?12:0,8,12).data);
      const edge=(tile,x,y,w,h)=>Array.from({length:w*h},(_,n)=>{
        const k=4*((y+Math.floor(n/w))*8+x+n%w);
        return tile.slice(k,k+4).join(',');
      }).join('/');
      let seamOK=true;
      for(let i=0;i<16;i++)for(let j=0;j<16;j++){
        if(!!(i&1)===!!(j&4))seamOK&&=edge(joins[i],0,0,8,1)===edge(joins[j],0,11,8,1);
        if(!!(i&2)===!!(j&8))seamOK&&=edge(joins[i],7,0,1,12)===edge(joins[j],0,0,1,12);
      }
      const counts=[];
      let mirror=true;
      for(let j=0;j<5;j++){
        const d=g.getImageData(0,60+j*72,160,72).data;
        counts.push(d.filter((v,i)=>i%4===3&&v).length);
        for(let y=0;y<72;y++)for(let x=0;x<80;x++)for(let k=0;k<4;k++){
          if(d[4*(y*160+x)+k]!==d[4*(y*160+159-x)+k])mirror=false;
        }
      }
      return {same,alpha,seamOK,mirror,counts,joins:new Set(joins.map(x=>x.join(','))).size};
    });
    assert.ok(evidence.same&&evidence.seamOK&&evidence.mirror);
    assert.deepEqual(evidence.alpha,[0,255]);
    assert.equal(evidence.joins,16);
    assert.ok(evidence.counts.every(n=>n>0)&&evidence.counts[4]<evidence.counts[3]);
    const stamps=options=>p.evaluate(params=>{
      const c=canvasOf(192,96),ctx=c.getContext('2d'),seen=[];
      const geo={w:8,h:12,cols:20,rows:36,count:720};
      const rows=arborRows(parseConfig(arborText(),{naturalWidth:160,naturalHeight:432}).next);
      ctx.drawImage=(_,sx,sy,w,h,x,y)=>seen.push([sx/8+sy/12*20,x,y,w,h]);
      arborDraw(c,null,geo,rows,params.tick??20,params);
      return seen;
    },options);
    const has=(rows,...args)=>rows.some(row=>args.every((v,i)=>row[i]===v));
    assert.ok(has(await stamps({tick:0}),28,88,36));
    assert.ok(has(await stamps({tick:4}),29,88,36));
    for(let n=0;n<4;n++)assert.ok(has(await stamps({tick:8+n*2}),30+n,88,60));
    for(let n=0;n<5;n++)for(const side of ['left','right']){
      for(let q=0;q<2;q++)assert.ok(has(await stamps({tick:16+n*2+q,side}),100+n*120+(side==='left'?0:10),side==='left'?32:72,12,80,72));
    }
    assert.ok(has(await stamps({tick:25}),35,88,60));
    assert.ok(!has(await stamps({tick:26}),35,88,60));
    assert.ok(!has(await stamps({tick:16}),27));
    const joined=await stamps({stage:'join'});
    for(let i=0;i<16;i++)assert.ok(has(joined,i===15?25:i+5));
    const below=await stamps({stage:'root'});
    assert.ok(has(joined,34)&&has(below,26)&&has(below,27));
    for(const stage of ['join','root','fall','cycle']){
      await choose('arborStage',stage);
      if(stage!=='cycle')await capture('arborMap','-'+stage);
    }
    assert.equal(await asURL(),snap);
    await choose('arborSide','right');assert.notEqual(await asURL(),snap);
    await capture('arborMap','-right');
    const poses=new Set();
    for(let i=0;i<5;i++){
      await p.click('#arborFrame'+i);
      assert.equal(await p.getAttribute('#arborFrame'+i,'aria-pressed'),'true');
      poses.add(await asURL());
    }
    assert.equal(poses.size,5);
    await choose('arborSide','left');await choose('arborStage','cycle');
    await p.click('#arborPlay');
    await p.waitForFunction(()=>Number($('arborTime').value)!==20);
    await p.click('#arborPlay');await range('arborTime',20);
    for(const width of [320,390,720,880,890,1024,1392]){
      await p.setViewportSize({width,height:1100});
      assert.ok(await fits(),'generator '+width);
      if(width===390)await capture('arborMaker','-narrow');
    }
    const sample=async (width=47,height=59,empty=false,opaque=false)=>Buffer.from(await p.evaluate(([w,h,empty,opaque])=>{
      const c=canvasOf(w,h),g=c.getContext('2d');
      if(opaque){g.fillStyle='#172b3f';g.fillRect(0,0,w,h)}
      if(!empty){
        g.fillStyle='#168848';g.fillRect(12,4,16,8);
        g.fillStyle='#871d24';g.fillRect(18,12,4,24);
        g.fillStyle='#df233c';g.fillRect(18,6,4,4);
      }
      return c.toDataURL().split(',')[1];
    },[width,height,empty,opaque]),'base64');
    const red=await p.evaluate(()=>{
      const tree=canvasOf(40,60),g=tree.getContext('2d');
      g.fillStyle='#d32e27';g.fillRect(0,0,40,30);
      g.fillStyle='#871d24';g.fillRect(18,30,4,30);
      return arborSplit(canopyTrim(tree,40,60)).counts;
    });
    assert.deepEqual(red,[120,1200,0]);
    const png=await sample();
    assert.match(await loadPNG('test-tree.png',png),/分层/);
    assert.match(await p.textContent('#arborSource'),/30 × 60/);
    const layerPixel=(layer,x,y)=>p.evaluate(([layer,x,y])=>[...$('arborLayer'+layer).querySelector('canvas').getContext('2d').getImageData(x,y,1,1).data],[layer,x,y]);
    assert.deepEqual(await layerPixel(1,5,0),[22,136,72,255]);
    assert.deepEqual(await layerPixel(2,20,7),[223,35,60,255]);
    assert.deepEqual(await layerPixel(0,20,59),[135,29,36,255]);
    const paint=async pen=>{
      await choose('arborPen',pen);
      const el=p.locator('#arborMask');await el.scrollIntoViewIfNeeded();
      const box=await el.boundingBox();
      await p.mouse.click(box.x+20.5*box.width/40,box.y+7.5*box.height/60);
    };
    await paint('1');assert.deepEqual(await layerPixel(2,20,7),[0,0,0,0]);
    assert.deepEqual(await layerPixel(0,20,7),[223,35,60,255]);
    await p.click('#arborUndo');assert.deepEqual(await layerPixel(2,20,7),[223,35,60,255]);
    await paint('2');await paint('0');assert.deepEqual(await layerPixel(2,20,7),[223,35,60,255]);
    await choose('arborMode','manual');assert.deepEqual(await layerPixel(0,20,7),[223,35,60,255]);
    await paint('3');await p.click('#arborClear');assert.deepEqual(await layerPixel(2,20,7),[0,0,0,0]);
    await choose('arborMode','auto');
    const keep=await asURL('arborMask');
    await p.uncheck('#arborOverlay');assert.notEqual(await asURL('arborMask'),keep);
    await p.check('#arborOverlay');assert.equal(await asURL('arborMask'),keep);
    const corrupt=Buffer.from(png);corrupt[corrupt.length-1]^=1;
    for(const data of [corrupt,Buffer.from('bad PNG'),await sample(32,32,true),await sample(2049,40)]){
      assert.match(await loadPNG('broken.png',data),/保留上一张/);
      assert.equal(await asURL('arborMask'),keep);
    }
    await loadPNG('opaque.png',await sample(47,59,false,true));
    assert.match(await p.textContent('#arborArea'),/底色也会导出/);
    await p.click('#arborReset');assert.equal(await asURL(),snap);
    await loadPNG('padded.png',png);
    await p.fill('#arborId','../bad');await p.click('#arborZip');
    assert.match(await p.textContent('#arborInfo'),/图包 ID/);
    await p.fill('#arborId','my_tree');
    await p.fill('#arborRaw','bad:id');await p.click('#arborZip');
    assert.match(await p.textContent('#arborInfo'),/植物 ID/);
    await p.fill('#arborRaw','red_willow');
    const custom=await save('arborZip');
    assert.notDeepEqual(generated,custom);assert.equal(await text(),undefined);
    await p.click('#arborUse');
    await p.waitForFunction(()=>manifest?.id==='my_tree');
    assert.match(await text(),/species:RED_WILLOW/);
    assert.ok(await p.isDisabled('#arborUse'));
    await p.reload();await p.click('#arborDemo');
    await p.waitForFunction(()=>manifest?.id==='aw_arbor');
    const initial=await text();
    assert.equal(initial,await p.evaluate(()=>arborText()));
    assert.match(await p.evaluate(()=>workshopInfo()),/Classic ASCII 0\.26\+/);
    const normal=await save('zip','aw_arbor.zip');
    await p.locator('#workshop summary').click();
    await p.waitForFunction(()=>!$('workshopZip').disabled);
    if(out)fs.writeFileSync(path.join(out,'fx-arbor-cover.png'),Buffer.from(await p.evaluate(()=>$('cover').toDataURL().split(',')[1]),'base64'));
    const workshop=await save('workshopZip','aw_arbor-workshop.zip');
    await p.locator('#workshop summary').click();
    for(const b of [normal,workshop]){
      const files=zipFiles(b);
      assert.deepEqual(files.get('aw_arbor/tiles.png'),sheet);
      assert.equal(files.get('aw_arbor/aw-ascii.txt').toString('utf8'),initial);
    }
    assert.equal(await restore(initial),34);
    assert.equal(await text(),initial);
    const tree='arbor[kind:tree]',fall='arbor[kind:fall,side:right,phase:3]';
    await open(fall);await capture('brookLab','-panel');
    assert.equal(await p.locator('#brookBind option').count(),34);
    assert.ok(await p.locator('[data-mode=animation]').isHidden());
    assert.ok(await p.locator('[data-mode=variant]').isHidden());
    for(const key of [tree,'arbor[kind:join,mask:0]','arbor[kind:ripe]','arbor[kind:pick]',fall]){
      await open(key);assert.match(await p.textContent('#brookLabel'),/树木/);
      assert.equal(await p.locator('[data-mode=animation]').isVisible(),/pick/.test(key));
      assert.equal(await p.inputValue('#brookAlpha'),'255',key);
      await range('brookAlpha',210);
      assert.ok((await text()).includes(key.slice(0,-1)+',alpha:210]'));
      await p.click('#brookUndo');assert.equal(await text(),initial);
    }
    for(const bad of ['kind:bloom','kind:join','kind:join,mask:16','kind:join,mask:01','kind:tree,season:fall',
           'kind:fall,phase:1','kind:fall,side:east,phase:1','kind:fall,side:left,phase:0','kind:fall,side:left,phase:6',
           'kind:tree,mask:0','kind:tree,phase:1','kind:stump,side:right','kind:pick,alpha:256','kind:tree,alpha:00',
           'kind:tree,species:Willow','kind:tree,species:2A','kind:tree,species:','kind:tree,species:'+('A'.repeat(49)),
           'kind:tree,kind:root','kind:tree,species:A,species:B','kind:tree,shape:5x5']){
      await assert.rejects(restore(initial.replace(tree,'arbor['+bad+']')),bad);
    }
    await assert.rejects(restore(initial.replace('format = 10','format = 9')));
    await assert.rejects(restore(initial+'arbor[alpha:7,kind:bud] = 1\n'));
    for(const index of ['16','19','652','719','3|4','3,4@3'])await assert.rejects(restore(initial.replace('= 0\n','= '+index+'\n')));
    for(const index of ['11','19','620','719','3|4','3,4@3'])await assert.rejects(restore(initial.replace('= 100\n','= '+index+'\n')));
    for(const index of ['1|2','120,720@1','3,4@0'])await assert.rejects(restore(initial.replace('30,31,32,33@2',index)));
    assert.equal(await text(),initial);
    assert.equal(await restore(initial.replace('30,31,32,33@2','30')),34);
    await restore(initial);
    const special='arbor[kind:fall,side:right,phase:3,species:OAK]';
    await open(fall);
    await p.click('#canopyScope summary');
    assert.ok(await p.isHidden('#canopyHeight')&&await p.isHidden('#canopyWhen'));
    await p.fill('#canopySpecies','bad:x');await p.click('#canopyChoose');
    assert.match(await p.textContent('#canopyStatus'),/植物 ID/);
    await p.fill('#canopySpecies','oak');await p.click('#canopyChoose');
    assert.equal(await p.inputValue('#brookBind'),special);
    assert.equal(await text(),initial);
    await p.fill('#index','6');await p.click('#brookApply');
    assert.ok((await text()).includes(special+' = 6'));
    await p.click('#brookUndo');assert.equal(await text(),initial);
    assert.equal(await p.inputValue('#brookBind'),special);
    await p.click('#canopyScope summary');
    const mixed=initial+special+' = 3\ncanopy[kind:tree] = 5\n';
    assert.equal(await restore(mixed),36);assert.equal(await text(),mixed);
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
    assert.ok(!errors.length,errors[0]);
    console.log('PASS editor26 offline: 3 recombinable PNG layers, paint and undo, 16 seam masks, 5 mirrored poses, 2-tick phases, 34 rules, import, Workshop and ZIP diagnostics');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,730));process.exitCode=1});
