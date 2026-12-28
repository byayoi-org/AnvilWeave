// Headless Edge, Playwright, pngjs, Node >= 22. AW_TEST_PROJECT is required.
// AW_TEST_TEMPLATE and AW_TEST_PACK select the corresponding in-game exports.
// With neither, exercise the browser round trip only. All downloads are temporary.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),{pathToFileURL}=require('node:url');
const {crc32}=require('node:zlib'),{PNG}=require('pngjs'),{chromium}=require('playwright');
const {AW_TEST_PROJECT:source,AW_TEST_TEMPLATE:template,AW_TEST_PACK:pack}=process.env;
const read=f=>JSON.parse(fs.readFileSync(f,'utf8').replace(/^\uFEFF/,''));
const pairs=a=>Array.isArray(a)?a:(assert.deepEqual(a,{}),[]);
const raw=s=>{const b=Buffer.from(s,'base64');assert.equal(b.length,384);return b};
const counters={rgbaPixels:0,alphaZero:0,alphaPartial:0};
function pixels(a,b,where,exact=false){
  // A Canvas can round straight RGB at low alpha. Compare the actual covered
  // colour for it, and every original byte, even invisible RGB, for the game.
  assert.equal(a.length,384,where);assert.equal(b.length,384,where);
  for(let i=0;i<384;i+=4){
    const alpha=b[i+3];
    assert.equal(a[i+3],alpha,where+' alpha at '+i/4);
    for(let j=i;j<i+3;j++){
      const q=n=>exact?n:Math.round(n*alpha/255);
      if(q(a[j])!==q(b[j]))assert.fail(where+' colour mismatch at channel '+j);
    }
    counters.rgbaPixels++;
    if(!alpha)counters.alphaZero++;
    else if(alpha!==255)counters.alphaPartial++;
  }
}
function contour(b,j){
  const lines=b.levels[j];
  let left=b.width,right=0,top=b.height,bottom=0;
  lines.forEach((line,y)=>{
    const start=line.search(/[^.]/);if(start<0)return;
    left=Math.min(left,start);right=Math.max(right,line.replace(/\.+$/,'').length);
    top=Math.min(top,y);bottom=y+1;
  });
  return lines.slice(top,bottom).map(row=>row.slice(left,right));
}
// Derive portable rooms from the source without using the app's matcher.
function rooms(doc){
  const slots=new Map();
  doc.layout.buildings.forEach((b,i)=>b.levels.forEach((_,j)=>{
    slots.set(i+':'+j,{rows:contour(b,j),use:b.uses?.[j]||'Unknown',style:null,tiles:new Map()});
  }));
  for(const [key,style] of pairs(doc.zones))slots.get(key).style=style;
  for(const [key,value] of pairs(doc.tiles)){
    const [i,j,at,face]=key.split(':');
    slots.get(i+':'+j).tiles.set(at+':'+face,value);
  }
  return slots;
}
const shape=r=>r.use+':'+r.rows.join('/');
function checkTemplate(doc,t){
  const text=JSON.stringify(t);
  assert.equal(t.format,'aw-fort-template-1');
  assert.doesNotMatch(text,/"(?:anchor|site|layout|pins?|id|x|y|z|group)"\s*:/);
  for(const b of doc.layout.buildings)for(const pin of b.pins)assert.ok(!text.includes(pin));
  if(doc.layout.anchor)assert.ok(!text.includes(doc.layout.anchor.site));
  const edited=[...rooms(doc).values()].filter(r=>r.style||r.tiles.size);
  assert.ok(edited.length);assert.equal(t.rooms.length,edited.length);
  for(const r of t.rooms){
    const tiles=new Map(r.tiles);
    assert.equal(tiles.size,r.tiles.length);
    const index=edited.findIndex(p=>shape(p)===shape(r)&&p.style===r.style&&
      p.tiles.size===tiles.size&&[...p.tiles].every(([k,v])=>tiles.get(k)===v));
    assert.notEqual(index,-1,'template dropped or changed room edits');
    edited.splice(index,1);
  }
}
function checkProject(doc,result,allowExtra){
  assert.equal(result.format,'aw-fort-project-1');
  assert.deepEqual(result.layout,doc.layout);
  const before=rooms(doc),after=rooms(result);
  const edited=[...before.values()].filter(r=>r.tiles.size||r.style);
  for(const [id,r] of before){
    const out=after.get(id);
    if(!allowExtra||r.style)assert.equal(out.style,r.style,id);
    else if(out.style){
      const matched=edited.filter(e=>shape(e)===shape(r));
      const candidates=matched.length?matched:edited.filter(e=>r.use!=='Unknown'&&e.use===r.use&&e.style);
      assert.deepEqual([...new Set(candidates.map(e=>e.style))],[out.style],id+' extra style');
    }
    for(const [k,v] of r.tiles){
      assert.ok(out.tiles.has(k),id+' missing '+k);
      pixels(raw(out.tiles.get(k)),raw(v),id+':'+k);
    }
    for(const [k,v] of out.tiles)if(!r.tiles.has(k)){
      const match=allowExtra&&edited.find(e=>shape(e)===shape(r)&&e.tiles.has(k));
      assert.ok(match,id+' unexpected '+k);
      pixels(raw(v),raw(match.tiles.get(k)),id+' duplicate contour '+k);
    }
  }
}
function unpack(zip){
  const files=new Map();
  let pos=0;
  while(zip.readUInt32LE(pos)===0x04034b50){
    assert.equal(zip.readUInt16LE(pos+8),0,'expected stored ZIP entries');
    const len=zip.readUInt32LE(pos+18),n=zip.readUInt16LE(pos+26);
    assert.equal(len,zip.readUInt32LE(pos+22));
    const start=pos+30+n+zip.readUInt16LE(pos+28);
    const name=zip.toString('utf8',pos+30,pos+30+n),value=zip.subarray(start,start+len);
    assert.equal(crc32(value),zip.readUInt32LE(pos+14),name);
    assert.ok(!files.has(name));files.set(name,value);pos=start+len;
  }
  assert.equal(zip.readUInt32LE(pos),0x02014b50);
  assert.equal(zip.readUInt32LE(zip.length-22),0x06054b50);
  assert.equal(zip.readUInt16LE(zip.length-12),2);
  assert.equal(zip.readUInt32LE(zip.length-6),pos);
  const id=[...files.keys()][0].split('/')[0];
  assert.match(id,/^[a-z][a-z0-9_-]*$/);
  assert.deepEqual([...files.keys()].sort(),[id+'/aw-ascii.txt',id+'/tiles.png']);
  const conf=files.get(id+'/aw-ascii.txt').toString();
  assert.equal(conf.match(/^id\s*=\s*(\S+)$/m)?.[1],id);
  const png=files.get(id+'/tiles.png');
  assert.equal(png.readUInt32BE(16),128);assert.ok(png.readUInt32BE(20)<=2048);
  const {width,height,data}=PNG.sync.read(png,{checkCRC:true});
  const tile=n=>{
    assert.ok(Number.isInteger(n)&&n>=0&&n<width*height/96);
    const bytes=Buffer.alloc(384);
    for(let y=0;y<12;y++){
      const start=4*((Math.floor(n/16)*12+y)*width+n%16*8);
      data.copy(bytes,y*32,start,start+32);
    }
    return bytes;
  };
  const rules=new Map();
  for(const [,key,list,rate] of conf.matchAll(/^keep\[kind:ward,([^\]]+)\]\s*=\s*([\d,]+)(?:@(\d+))?$/gm)){
    assert.ok(!rules.has(key),key);
    rules.set(key,{rate,frames:list.split(',').map(v=>tile(Number(v)))});
  }
  assert.equal(rules.size,(conf.match(/^keep\[/gm)||[]).length);
  return {id,conf,width,height,rules};
}
function checkPack(doc,product,native){
  const style=[...new Set(pairs(doc.zones).map(([,v])=>v))].sort();
  const pin=k=>{const [i,j]=k.split(':');return doc.layout.buildings[i].pins[j]};
  const {rules}=product;
  assert.equal(rules.size,36*(1+style.length)+pairs(doc.zones).length+pairs(doc.tiles).length);
  for(const [id,theme] of pairs(doc.zones)){
    const key='part:zone,pin:'+pin(id)+',style:'+(style.indexOf(theme)+1);
    assert.ok(rules.has(key),key);
  }
  for(const [id,v] of pairs(doc.tiles)){
    const [,,at,face]=id.split(':');
    const key='part:tile,pin:'+pin(id)+',at:'+at+',face:'+face;
    assert.ok(rules.has(key),key);
    pixels(rules.get(key).frames[0],raw(v),key,native);
  }
}
function equivalent(left,right){
  // Atlas offsets may differ when identical patches are deduplicated.
  assert.deepEqual(new Set(left.rules.keys()),new Set(right.rules.keys()));
  for(const [key,rule] of left.rules){
    const other=right.rules.get(key);
    assert.equal(rule.rate,other.rate,key);
    assert.equal(rule.frames.length,other.frames.length,key);
    rule.frames.forEach((bytes,i)=>pixels(bytes,other.frames[i],key));
  }
}
(async()=>{
  assert.ok(source,'Set AW_TEST_PROJECT to the game project JSON');
  const doc=read(source);
  assert.equal(doc.format,'aw-fort-project-1');
  const game=pack&&unpack(fs.readFileSync(pack));
  if(game){assert.match(game.id,/^aw_decor_0[1-8]$/);checkPack(doc,game,true)}
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
  try{
    const p=await browser.newPage({offline:true,acceptDownloads:true,reducedMotion:'reduce',viewport:{width:1460,height:1140}});
    const errors=[];
    p.on('pageerror',e=>errors.push(e.message));
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url())});
    const start=async()=>{
      await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#fortMaker');
      await p.waitForFunction(()=>$('fortMaker').open&&$('ftStats').textContent);
    };
    const ready=async()=>{
      await p.waitForFunction(()=>!$('ftBody').inert);
      assert.equal(await p.locator('#ftStatus.bad').count(),0,await p.textContent('#ftStatus'));
    };
    const load=async(obj,id='File')=>{
      await p.setInputFiles('#ft'+id,{name:'input.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(obj))});
      await ready();
    };
    const save=async id=>{
      const [file]=await Promise.all([p.waitForEvent('download',{timeout:8000}),p.click('#ft'+id)]);
      await ready();return fs.readFileSync(await file.path());
    };
    const parse=async product=>{
      const {conf,width,height}=product;
      await p.evaluate(({conf,width,height})=>parseConfig(conf,{naturalWidth:width,naturalHeight:height}).next.size,
        {conf,width,height});
    };
    await start();await load(doc);
    const direct=JSON.parse(await save('Project'));
    checkProject(doc,direct,false);
    const portable=template?read(template):JSON.parse(await save('Template'));
    checkTemplate(template?doc:direct,portable);
    const zip=unpack(await save('Zip'));
    await parse(zip);checkPack(direct,zip,false);
    if(game){await parse(game);equivalent(game,zip)}
    // Start from an unpainted layout in a fresh document. Loading it over
    // the project would trigger automatic migration before the template test.
    await p.goto('about:blank');await start();await load(doc.layout);
    const empty=JSON.parse(await save('Project'));
    assert.equal(pairs(empty.tiles).length+pairs(empty.zones).length,0);
    await load(portable,'TemplateFile');
    const restored=JSON.parse(await save('Project'));
    checkProject(doc,restored,true);
    const applied=unpack(await save('Zip'));
    await parse(applied);checkPack(restored,applied,false);
    if(applied.rules.size===zip.rules.size)equivalent(game||zip,applied);
    assert.deepEqual(errors,[]);
    console.log('PASS offline studio bridge',JSON.stringify({
      template:template?'supplied':'browser',gamePack:game?.id||'not supplied',rules:zip.rules.size,
      restoredZones:pairs(restored.zones).length,restoredTiles:pairs(restored.tiles).length,...counters,
    }));
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack?.slice(0,1400));process.exitCode=1});
