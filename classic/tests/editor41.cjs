// Headless, offline. Supply AW_TEST_PROJECT + AW_TEST_FORT to replay the
// westward expansion on the isolated game field. AW_TEST_OUTPUT is optional.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');
const read=file=>JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,''));
const pin=i=>i.toString(16).padStart(16,'0');
function room(i,x=0,y=0,w=7,h=7,use='Bedroom',z=0){
  const rows=Array.from({length:h},(_,j)=>j===0||j===h-1?'#'.repeat(w):'#'+'o'.repeat(w-2)+'#');
  return {x,y,z,width:w,height:h,levels:[rows],pins:[pin(i)],uses:[use]};
}
const site='deadcafe01234567';
const anchor={site,x:1,y:1,z:1};
const scan=(buildings,origin=anchor)=>({format:'aw-fort-1',width:80,height:80,depth:8,buildings,anchor:origin});
const fill=n=>Buffer.alloc(96*4,n).map((b,i)=>i%4===3?255:b).toString('base64');
const project=layout=>({format:'aw-fort-project-1',layout,
  base:{id:'aw_ink',theme:'vault',color:'#d34443',trim:true,flags:true},
  zones:[['0:0','frost']],tiles:[['0:0:3x0:wall',fill(120)],['0:0:2x2:floor',fill(230)]]});
function files(zip){
  const entries=new Map();
  for(let i=0;zip.readUInt32LE(i)===0x04034b50;){
    const n=zip.readUInt16LE(i+26),start=i+30+n+zip.readUInt16LE(i+28),end=start+zip.readUInt32LE(i+18);
    entries.set(zip.subarray(i+30,i+30+n).toString('utf8'),zip.subarray(start,end));i=end;
  }
  return entries;
}
(async()=>{
  const out=process.env.AW_TEST_OUTPUT,quick=process.argv.includes('--quick');
  if(out)fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
  try{
    const p=await browser.newPage({offline:true,acceptDownloads:true,viewport:{width:1460,height:1210},reducedMotion:'reduce'});
    const errors=[];
    p.on('pageerror',e=>errors.push(e.message));
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url())});
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#fortMaker');
    await p.waitForFunction(()=>$('fortMaker').open&&$('ftStats').textContent);
    const click=k=>p.click('#ft'+k),text=k=>p.textContent('#ft'+k),wait=()=>p.waitForFunction(()=>!$('ftBody').inert);
    const status=()=>text('Status'),report=()=>text('Report');
    const load=async(data,bad=false,id='File')=>{
      await p.setInputFiles('#ft'+id,{name:'scan.json',buffer:Buffer.from(JSON.stringify(data)),mimeType:'application/json'});
      await wait();
      assert.equal(await p.locator('#ftStatus.bad').count(),Number(bad),await status());
    };
    const save=async k=>{
      const [file]=await Promise.all([p.waitForEvent('download',{timeout:5000}),click(k)]).catch(async e=>{
        console.error(await status());throw e;
      });
      await wait();
      return fs.readFileSync(await file.path());
    };
    // Inspect frequent checkpoints in memory. Real downloads are exercised
    // separately for all four file types in expansion().
    const snapshot=()=>p.evaluate(async()=>{
      const save=download;
      let blob;
      try{
        download=(_,file)=>{blob=file};
        await $('ftProject').onclick();
        return JSON.parse(await blob.text());
      }finally{download=save}
    });
    const shot=async name=>{if(out)await p.locator('#fortMaker').screenshot({path:path.join(out,name+'.png')})};
    const deliver=(name,buf)=>{
      if(!out)return;
      const file=path.join(out,name);
      if(fs.existsSync(file))assert.ok(fs.readFileSync(file).equals(buf),'Output differs, use a fresh directory: '+name);
      else fs.writeFileSync(file,buf);
    };
    async function expansion(before,after,real){
      await load(before);
      assert.deepEqual((await snapshot()).tiles,before.tiles);
      await load(after);
      assert.match(await report(),/已迁移.*未迁移 0 层、0 格/);
      const id=real?'aw_moved':'aw_simulation';
      await p.fill('#ftId',id);
      const raw=await save('Project'),moved=JSON.parse(raw);
      assert.deepEqual(moved.layout,after);
      assert.deepEqual(moved.base,{...before.base,id});
      assert.equal(moved.zones.length,before.zones.length);
      assert.equal(moved.tiles.length,before.tiles.length);
      assert.ok(moved.tiles.length>=2);
      const dest=moved.tiles[0][0].split(':').slice(0,2).join(':');
      const [i,j]=dest.split(':').map(Number);
      const target=after.buildings[i],tag=target.pins[j];
      assert.equal(target.width,10);
      assert.equal(target.height,7);
      for(const [k,pixels] of before.tiles){
        const [,,at,face]=k.split(':'),[x,y]=at.split('x').map(Number);
        const key=dest+':'+(x+3)+'x'+y+':'+face;
        assert.equal(new Map(moved.tiles).get(key),pixels,key);
      }
      assert.ok(moved.tiles.some(([k])=>k.endsWith(':floor')));
      assert.ok(moved.tiles.some(([k])=>k.endsWith(':wall')));
      assert.deepEqual(JSON.parse(await save('Save')),after);
      await p.selectOption('#ftList',String(i));await click('Focus');
      await shot(id+'-detail');
      const template=await save('Template'),doc=JSON.parse(template);
      assert.equal(doc.format,'aw-fort-template-1');
      assert.doesNotMatch(template.toString(),/"(?:anchor|pins?|site|group|x|y|z|id|layout)"\s*:/);
      const zip=await save('Zip'),entries=files(zip);
      const manifest=entries.get(id+'/aw-ascii.txt').toString();
      assert.equal((manifest.match(/part:tile,/g)||[]).length,moved.tiles.length);
      for(const [k] of moved.tiles){
        const [,,at,face]=k.split(':');
        assert.ok(manifest.includes('part:tile,pin:'+tag+',at:'+at+',face:'+face+']'));
      }
      const png=entries.get(id+'/tiles.png');
      await p.evaluate(({conf,width,height})=>parseConfig(conf,{naturalWidth:width,naturalHeight:height}).next.size,
        {conf:manifest,width:png.readUInt32BE(16),height:png.readUInt32BE(20)});
      await click('Restore');await wait();
      const prior=await snapshot();
      assert.deepEqual(prior.layout,before.layout);
      assert.deepEqual(prior.tiles,before.tiles);
      await load(moved);
      assert.ok((await save('Zip')).equals(zip));
      if(real){
        deliver(id+'.zip',zip);deliver(id+'-template.json',template);deliver(id+'-project.json',raw);
      }
      console.log('PASS',real?'supplied game files':'synthetic','west expansion +3, restore, project, template, ZIP',
        moved.zones.length,'styles,',moved.tiles.length,'patches');
    }
    const source=process.env.AW_TEST_PROJECT,survey=process.env.AW_TEST_FORT;
    if(source||quick){
      assert.ok(source&&survey,'AW_TEST_PROJECT and AW_TEST_FORT must both be provided');
      await expansion(read(source),read(survey),true);
    }
    if(quick){assert.deepEqual(errors,[]);return}
    await click('Sample');await wait();
    assert.match(await text('Detail'),/酒馆/);
    await p.selectOption('#ftLevel','1');assert.match(await text('Detail'),/图书馆/);
    await click('Auto');
    const demo=await snapshot();
    assert.equal(demo.zones.length,15);
    assert.deepEqual([...new Set(demo.zones.map(x=>x[1]))].sort(),['ember','frost','grove','vault']);
    await click('Undo');assert.equal((await snapshot()).zones.length,0);
    await click('Redo');await shot('aw-uses');
    console.log('PASS 15 uses, 4 styles, building/level selection, undo/redo (example)');
    const original=project(scan([room(1),room(2,30)]));
    const next=scan([room(2,33,2,7,7,'Bedroom',1),room(3,0,2,10,7,'Bedroom',1)],{site,x:4094,y:4095,z:0});
    await expansion(original,next,false);
    // Simulate unknown provenance, malformed input, and a changed owner of a shared wall.
    const check=async(from,to,nz,nt)=>{
      await load(from);await load(to);
      const r=await snapshot();assert.equal(r.zones.length,nz);assert.equal(r.tiles.length,nt);
      return r;
    };
    const foreign=scan([room(1)],{...anchor,site:pin(500)});
    await check(original,foreign,0,0);assert.match(await report(),/要塞不同/);
    await click('Restore');await wait();assert.deepEqual((await snapshot()).tiles,original.tiles);
    const legacy=structuredClone(original);
    delete legacy.layout.anchor;for(const b of legacy.layout.buildings)delete b.uses;
    const transferred=await check(legacy,next,1,2);
    assert.equal(transferred.tiles[0][0],'1:0:6x0:wall');
    await check(legacy,scan([room(3)]),0,0);assert.match(await report(),/缺少共同/);
    await check(legacy,scan([room(1),room(2,31)]),0,0);assert.match(await report(),/不一致/);
    await check(original,scan([room(1,2)]),0,0);assert.match(await report(),/不一致/);
    // A padded upper storey becomes an independent, unpadded room, with
    // the same physical NW corner. Neither padding nor level index is an offset.
    const tower=room(17,0,0,11,11);
    const inset=room(18,2,2,7,7,'Unknown',1),blank='.'.repeat(11);
    tower.levels.push([blank,blank,...inset.levels[0].map(r=>'..'+r+'..'),blank,blank]);
    tower.pins.push(pin(18));tower.uses.push('Unknown');
    const upper=project(scan([tower]));
    upper.zones[0][0]='0:1';upper.tiles.forEach(t=>t[0]=t[0].replace('0:0:','0:1:'));
    assert.deepEqual((await check(upper,scan([inset]),1,2)).tiles,original.tiles);
    const shape=JSON.parse(await save('Template'));
    await load(scan([room(52,15,7,7,7,'Unknown')],{...anchor,site:pin(800)}));await load(shape);
    assert.deepEqual((await snapshot()).tiles,original.tiles);
    const blocked=project(scan([room(1,0,6)]));
    await check(blocked,scan([room(1,0,6),room(2)]),1,1);
    const gate=scan([room(4)]);gate.buildings[0].levels[0][0]='###+###';
    await check(original,gate,1,1);
    const changed=structuredClone(original);changed.tiles.push(['0:0:0x3:wall',fill(99)],['0:0:0x3:roof',fill(40)]);
    await check(changed,next,1,2);
    await check(original,scan([room(4,4)]),0,0); // small sliver
    await check(original,scan([room(4,0,0,4),room(5,3,0,4)]),0,0);
    const split=project(scan([room(1,0,0,4),room(2,3,0,4)]));
    await check(split,scan([room(4)]),0,0);
    const empty={...original,tiles:{},zones:{}};await load(empty);
    assert.deepEqual((await snapshot()).tiles,[]);
    await load(original);
    for(const bad of [scan([room(1)],{...anchor,x:4096}),scan([room(1)],{...anchor,site:3}),
        scan([room(1,0,0,7,7,'Trolley')]),scan([{...room(1),uses:[]}]),{...original,tiles:[['0:0:0x0:floor',fill(31)]]}]){
      await load(bad,true);assert.deepEqual((await snapshot()).tiles,original.tiles);
    }
    console.log('PASS simulated ambiguity both ways, fringe overlap, foreign site, common and conflicting pins, wall ownership, gate, roof, malformed input');
    const template=JSON.parse(await save('Template'));
    assert.equal(template.rooms.length,1);
    const other=scan([room(33),room(34,15,0,9),room(35,30,0,7,7,'Tomb'),room(36,45,0,7,7,'Unknown')],{...anchor,site:pin(700)});
    await load(other);await load(template,false,'TemplateFile');
    const result=await snapshot();
    assert.deepEqual(result.zones,[['0:0','frost'],['1:0','frost']]);
    assert.deepEqual(result.tiles,original.tiles);
    const manifest=files(await save('Zip')).get('aw_ink/aw-ascii.txt').toString();
    assert.ok(manifest.includes('pin:'+pin(33)));assert.ok(!manifest.includes('pin:'+pin(1)+','));
    await shot('aw-template-simulated');
    await click('Undo');assert.equal((await snapshot()).tiles.length,0);await click('Redo');
    await click('Auto');assert.equal((await snapshot()).zones.length,3);await click('Undo');
    const variant=structuredClone(template.rooms[0]);variant.style='ember';variant.tiles[1][1]=fill(45);
    await load({...template,rooms:[variant]});
    const kept=await snapshot();assert.deepEqual(kept.tiles,result.tiles);assert.deepEqual(kept.zones,result.zones);
    await click('Reset');
    await load({...template,rooms:[variant,...template.rooms]});
    assert.match(await report(),/模板冲突/);assert.equal((await snapshot()).tiles.length,0);
    await load({...template,rooms:[...template.rooms,...template.rooms]});
    assert.deepEqual((await snapshot()).tiles,original.tiles);
    const bad=structuredClone(template);bad.rooms[0].tiles[0][0]='1x1:wall';
    await load(bad,true);assert.deepEqual((await snapshot()).tiles,original.tiles);
    await load(foreign,true,'TemplateFile');assert.deepEqual((await snapshot()).layout,other);
    console.log('PASS synthetic cross-site template with exact and style-only matches, conflicts, manual priority, malformed template, target pins only');
    const large=await p.evaluate(()=>{
      const rooms=Array.from({length:512},(_,i)=>({x:i%32*22,y:Math.floor(i/32)*22,z:0,width:22,height:22,
        levels:[Array.from({length:22},(_,y)=>y===0||y===21?'#'.repeat(22):'#'+'o'.repeat(20)+'#')]}));
      const a=fortCheck({format:'aw-fort-1',width:704,height:352,depth:1,buildings:rooms,anchor:{site:'badc0ffee1e2e3e4',x:0,y:0,z:0}});
      const old=fortStoreys(a),fresh=fortStoreys({...a,buildings:rooms.reverse()});
      const start=performance.now(),m=fortOverlap(old,fresh,{x:0,y:0,z:0});
      return {count:m.size,first:m.get('0:0')?.key,ms:Math.round(performance.now()-start)};
    });
    assert.equal(large.count,512);assert.equal(large.first,'511:0');
    await p.setViewportSize({width:375,height:900});
    assert.ok(await p.evaluate(()=>$('fortMaker').scrollWidth<=$('fortMaker').clientWidth+1));
    console.log('PASS synthetic sparse overlap 512 rooms, 247808 cells',large.ms+' ms, 375 px, offline');
    assert.deepEqual(errors,[]);
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack?.slice(0,1600));process.exitCode=1});
