// Replay two isolated surveys with an offline Edge. --simulate uses only
// the first file and in-memory target fixtures; never writes real QA output.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');
const read=f=>JSON.parse(fs.readFileSync(f,'utf8').replace(/^\uFEFF/,''));
const simulate=process.argv.includes('--simulate');
const {AW_TEST_PROJECT:first,AW_TEST_SECOND:second,AW_TEST_OUTPUT:out}=process.env;
function fixture(before,exact){
  const buildings=[12,10,...(exact?[0]:[])].map((index,i)=>{
    const b=structuredClone(before.layout.buildings[index]);
    if(index!==0){ // Same use, different contour
      b.levels=[['#####','#ooo#','#ooo#','#ooo#','#####']];
      b.width=b.height=5;
    }
    return {...b,x:i*9,y:0,z:0,pins:[String(i+1).padStart(16,'a')],group:i+1};
  });
  return {format:'aw-fort-1',width:25,height:7,depth:1,buildings,anchor:{site:'abcdfedcba123456',x:5,y:9,z:11}};
}
// Independent oracle for this field. The rules are deliberately derived from
// the second survey, without asking the app which rooms it matched.
function expected(before,after){
  const slots=[];
  after.buildings.forEach((b,i)=>b.levels.forEach((level,j)=>{
    const xs=level.flatMap(row=>Array.from(row,(c,x)=>c==='.'?-1:x).filter(x=>x!==-1));
    const ys=level.map((row,y)=>/[^.]/.test(row)?y:-1).filter(y=>y!==-1);
    const x=Math.min(...xs),y=Math.min(...ys),r=Math.max(...xs),d=Math.max(...ys);
    slots.push({i,j,key:i+':'+j,pin:b.pins[j],use:b.uses?.[j]||'Unknown',x:x+b.x,y:y+b.y,z:j+b.z,
      right:b.x+r,bottom:b.y+d,rows:level.slice(y,d+1).map(row=>row.slice(x,r+1))});
  }));
  slots.sort((a,b)=>a.y-b.y||a.x-b.x||a.bottom-b.bottom||a.right-b.right||a.i-b.i);
  const zones=new Map(),tiles=new Map(),source=before.layout.buildings[0].levels[0].join('/');
  let same=0,painted=0,pick;
  for(const slot of slots){
    if(slot.use==='DiningHall')zones.set(slot.key,'vault');
    if(slot.use==='Bedroom')zones.set(slot.key,'grove');
    if(slot.use!=='Unknown'||slot.rows.join('/')!==source)continue;
    same++;zones.set(slot.key,'frost');
    let n=0;
    for(const [k,pixels] of before.tiles){
      const [,,at,face]=k.split(':'),[dx,dy]=at.split('x').map(Number);
      if(face==='wall'){
        const owner=slots.find(b=>b.z===slot.z&&b.rows[slot.y+dy-b.y]?.[slot.x+dx-b.x]==='#');
        if(owner!==slot)continue;
      }
      tiles.set(slot.key+':'+at+':'+face,pixels);n++;
    }
    if(n===2){painted++;pick=slot}
  }
  assert.ok(zones.size,'Second survey has neither the painted contour nor a matching room use');
  return {zones,tiles,same,painted,slots,pick:pick||slots.find(s=>zones.has(s.key))};
}
function unzip(buf){
  const entries=new Map();
  for(let i=0;buf.readUInt32LE(i)===0x04034b50;){
    assert.equal(buf.readUInt16LE(i+8),0);
    const n=buf.readUInt16LE(i+26),begin=i+30+n+buf.readUInt16LE(i+28),end=begin+buf.readUInt32LE(i+18);
    entries.set(buf.subarray(i+30,i+30+n).toString(),buf.subarray(begin,end));i=end;
  }
  return entries;
}
(async()=>{
  assert.ok(first,'Set AW_TEST_PROJECT to the aw_studio editor-before.json');
  if(!simulate)assert.ok(second&&out,'Set AW_TEST_SECOND and AW_TEST_OUTPUT for the second game survey');
  const before=read(first);
  assert.equal(before.format,'aw-fort-project-1');assert.equal(before.base.id,'aw_studio');
  assert.equal(before.layout.buildings[0].uses[0],'Unknown');
  assert.equal(before.layout.buildings[10].uses[0],'DiningHall');
  assert.equal(before.layout.buildings[12].uses[0],'Bedroom');
  assert.deepEqual(new Map(before.zones),new Map([['0:0','frost'],['10:0','vault'],['12:0','grove']]));
  assert.equal(before.tiles.length,2);
  assert.deepEqual(before.tiles.map(([k])=>k).sort(),['0:0:1x1:floor','0:0:2x0:wall']);
  const sourceRefs=[before.layout.anchor.site,...before.layout.buildings.flatMap(b=>b.pins)];
  const excludeSource=data=>{
    const text=data.toString();
    for(const key of sourceRefs)assert.ok(!text.includes(key),'First site or room token leaked');
  };
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--disable-background-networking','--mute-audio']});
  try{
    const p=await browser.newPage({viewport:{width:1460,height:1210},offline:true,acceptDownloads:true,reducedMotion:'reduce'});
    const errors=[];
    p.on('pageerror',e=>errors.push(e.message));p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url())});
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#fortMaker');
    await p.waitForFunction(()=>$('fortMaker').open&&$('ftStats').textContent);
    const wait=()=>p.waitForFunction(()=>!$('ftBody').inert);
    const load=async(data,id='File')=>{
      await p.setInputFiles('#ft'+id,{name:'survey.json',mimeType:'application/json',
        buffer:Buffer.isBuffer(data)?data:Buffer.from(JSON.stringify(data))});await wait();
      assert.equal(await p.locator('#ftStatus.bad').count(),0,await p.textContent('#ftStatus'));
    };
    const save=async id=>{
      const [download]=await Promise.all([p.waitForEvent('download',{timeout:5000}),p.click('#ft'+id)])
        .catch(async e=>{console.error(await p.textContent('#ftStatus'));throw e});
      await wait();return fs.readFileSync(await download.path());
    };
    await load(before);
    const template=await save('Template'),doc=JSON.parse(template);
    assert.equal(doc.format,'aw-fort-template-1');assert.equal(doc.rooms.length,3);
    assert.doesNotMatch(template.toString(),/"(?:anchor|site|layout|id|pins?|group|x|y|z)"\s*:/);
    excludeSource(template);
    for(const [key,style] of before.zones){
      const b=before.layout.buildings[+key.split(':')[0]];
      const entry=doc.rooms.find(r=>r.use===b.uses[0]);
      assert.equal(entry.style,style);assert.deepEqual(entry.rows,b.levels[0]);
      const patches=before.tiles.filter(([k])=>k.startsWith(key+':')).map(([k,v])=>[k.slice(key.length+1),v]);
      assert.deepEqual(new Map(entry.tiles),new Map(patches));
    }
    for(const after of simulate?[fixture(before,true),fixture(before,false)]:[read(second)]){
      assert.equal(after.format,'aw-fort-1');assert.notEqual(after.anchor.site,before.layout.anchor.site);
      excludeSource(JSON.stringify(after));
      const exp=expected(before,after);
      // Start from the original project, proving direct import cannot perform
      // cross-site migration. Applying the portable template is explicit.
      if(simulate)await load(before);
      await load(after);
      assert.equal(await p.textContent('#ftCount'),'0 层换装 · 0 格手绘');
      assert.match(await p.textContent('#ftReport'),/要塞不同/);
      await load(template,'TemplateFile');
      await p.fill('#ftId','aw_reuse');
      await p.selectOption('#ftList',String(exp.pick.i));await p.selectOption('#ftLevel',String(exp.pick.z));
      await p.click('#ftFocus');
      const preview=await p.locator('#fortMaker').screenshot();
      const project=await save('Project'),result=JSON.parse(project);
      excludeSource(project);
      assert.equal(result.base.id,'aw_reuse');assert.deepEqual(result.layout,after);
      assert.deepEqual(new Map(result.zones),exp.zones);assert.deepEqual(new Map(result.tiles),exp.tiles);
      const zip=await save('Zip'),entries=unzip(zip);
      assert.equal(entries.size,2);
      const conf=entries.get('aw_reuse/aw-ascii.txt').toString(),png=entries.get('aw_reuse/tiles.png');
      excludeSource(conf);assert.ok(!conf.includes(after.anchor.site));
      const styles=[...new Set(exp.zones.values())].sort();
      const tags=new Map(exp.slots.map(s=>[s.key,s.pin]));
      assert.equal((conf.match(/part:zone,/g)||[]).length,exp.zones.size);
      assert.equal((conf.match(/part:tile,/g)||[]).length,exp.tiles.size);
      for(const [key,style] of exp.zones)assert.ok(conf.includes('part:zone,pin:'+tags.get(key)+',style:'+(styles.indexOf(style)+1)+']'));
      for(const key of exp.tiles.keys()){
        const [i,j,at,face]=key.split(':');
        assert.ok(conf.includes('part:tile,pin:'+tags.get(i+':'+j)+',at:'+at+',face:'+face+']'));
      }
      await p.evaluate(({conf,w,h})=>parseConfig(conf,{naturalWidth:w,naturalHeight:h}).next.size,
        {conf,w:png.readUInt32BE(16),h:png.readUInt32BE(20)});
      assert.deepEqual(errors,[]);
      if(!simulate){
        fs.mkdirSync(out,{recursive:true});
        const products={'aw_reuse.zip':zip,'aw_reuse-project.json':project,'aw_reuse-template.json':template,
          'aw_reuse-detail.png':preview};
        for(const [name,bytes] of Object.entries(products)){
          const file=path.join(out,name);
          if(fs.existsSync(file))assert.ok(fs.readFileSync(file).equals(bytes),'Output differs; use a fresh directory: '+name);
          else fs.writeFileSync(file,bytes);
        }
      }
      console.log('PASS',simulate?'simulated target':'two supplied game survey files',
        'no direct transfer, template source tokens absent, target-only pins, ZIP parsed',
        JSON.stringify({exact:exp.same,bothPatches:exp.painted,styles:exp.zones.size,
          useOnly:exp.zones.size-exp.same,tiles:exp.tiles.size}));
    }
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack?.slice(0,1600));process.exitCode=1});
