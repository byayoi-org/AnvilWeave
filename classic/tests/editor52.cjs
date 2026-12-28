// Offline Edge. Optional argv[2] is the output directory from pack52.lua.
// AW_TEST_OUTPUT collects exports and a screenshot, without touching game files.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url'),{chromium}=require('playwright');
const {PNG}=require('pngjs');
const save=(file,buffer)=>{
  if(process.env.AW_TEST_OUTPUT)fs.writeFileSync(path.join(process.env.AW_TEST_OUTPUT,file),buffer);
};
const json=object=>Buffer.from(JSON.stringify(object));
function survey(N){
  const buildings=Array.from({length:512},(_,i)=>{
    const [x,y,width,height]=i?[80+i%32*4,Math.floor(i/32)*4,3,3]:[0,0,66,2+N/64];
    const rows=Array.from({length:height},(_,n)=>n&&n<height-1?'#'+'o'.repeat(width-2)+'#':'#'.repeat(width));
    const pins=Array.from({length:4},(_,j)=>(i*4+j+1).toString(16).padStart(16,'0'));
    return {x,y,z:0,width,height,levels:[rows,rows,rows,rows],pins,...(i?{}:{uses:['DiningHall','Bedroom','Office','Workshop']})};
  });
  return {format:'aw-fort-1',width:224,height:80,depth:4,anchor:{site:'1234567890abcdef',x:20,y:16,z:4},buildings};
}
function project(N){
  const layout=survey(N);
  const tiles=Array.from({length:N},(_,i)=>{
    const pixel=Buffer.alloc(4);
    pixel.writeUInt32BE((i+1)*256+255);
    return ['0:0:'+(i%64+1)+'x'+(Math.floor(i/64)+1)+':floor',Buffer.alloc(384,pixel).toString('base64')];
  });
  const zones=Array.from({length:2048},(_,i)=>[Math.floor(i/4)+':'+i%4,['vault','frost','grove','ember'][i%4]]);
  const mask=tiles.map(([id])=>[id,'ff'.repeat(96)]);
  const stack=Array.from({length:8},()=>({tiles,mask,opacity:100,visible:true,locked:false}));
  return {format:'aw-fort-project-1',layout,base:{id:'aw_studio',theme:'vault',color:'#d34443',trim:true,flags:true},tiles,zones,stack};
}
function parts(zip){
  const result={};
  for(let i=0;zip.readUInt32LE(i)===0x04034b50;){
    const n=zip.readUInt16LE(i+26),start=i+30+n+zip.readUInt16LE(i+28),end=start+zip.readUInt32LE(i+18);
    const name=zip.subarray(i+30,i+30+n).toString().split('/').pop();
    result[name]=zip.subarray(start,end);i=end;
  }
  return result;
}
const suite=(N,source=process.argv[2])=>(async()=>{
 assert.ok(N===2048||N===4096);
 const wide=N===4096,ruleCount=N+2048+180,cols=wide?32:16,sheetHeight=Math.ceil((N+240)/cols)*12;
 const requirement=wide?/ASCII 0\.53\+/:/ASCII 0\.52\+/;
 const out=process.env.AW_TEST_OUTPUT;
 if(out)fs.mkdirSync(out,{recursive:true});
 const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
 try{
  const p=await browser.newPage({viewport:{width:1520,height:1200},offline:true,acceptDownloads:true,reducedMotion:'reduce'});
  // Decoding an eight-layer 32 MiB fixture can exceed 30s on a busy host.
  p.setDefaultTimeout(120000);
  const errors=[];
  p.on('pageerror',e=>errors.push(e.stack));
  p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url())});
  const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#fortMaker';
  const fresh=async()=>{
    await p.goto('about:blank');await p.goto(url);
    await p.waitForFunction(()=>$('fortMaker').open&&$('ftStats').textContent);
  };
  const upload=async(buffer,name='project.json',bad=false,slot='File')=>{
    await p.setInputFiles('#ft'+slot,{name,buffer,mimeType:'application/octet-stream'});
    await p.waitForFunction(()=>!$('ftBody').inert);
    assert.equal(await p.locator('#ftStatus.bad').count(),+bad,await p.textContent('#ftStatus'));
  };
  async function download(button){
    const [file]=await Promise.all([p.waitForEvent('download',{timeout:10000}),p.click('#ft'+button)])
      .catch(async e=>{console.error(await p.textContent('#ftStatus'));throw e});
    const buf=fs.readFileSync(await file.path());
    if(button!=='Project')save(file.suggestedFilename(),buf);
    return buf;
  }
  async function preflight(buffer,bad=false){
    await p.setInputFiles('#checkFiles',{name:'solo.zip',buffer,mimeType:'application/zip'});
    await p.waitForFunction(()=>!$('checkFiles').disabled&&$('checkSummary').textContent.includes('共 1 包'));
    assert.equal(await p.locator('#packChecks '+(bad?'.bad':'.ok')).count(),1,await p.textContent('#packChecks'));
    if(!bad)assert.match(await p.textContent('#packChecks'),new RegExp(ruleCount+' 条规则'));
  }
  const data=project(N),raw=json(data),width=33554432;
  assert.ok(raw.length>8388608&&raw.length<width);
  save(wide?'project53.json':'project52.json',raw);
  await fresh();
  await upload(Buffer.concat([raw,Buffer.alloc(width-raw.length,32)]));
  assert.match(await p.textContent('#ftSource'),/合并可见图层/);
  assert.match(await p.textContent('#ftCount'),new RegExp('2048 层换装.*'+N+' 格手绘'));
  if(out)await p.locator('#fortMaker').screenshot({path:path.join(out,wide?'fort53.png':'fort52.png')});
  const copy=JSON.parse(await download('Project'));
  assert.deepEqual(copy.tiles,data.tiles);assert.deepEqual(copy.zones,data.zones);
  assert.ok(!copy.stack&&!copy.layers);
  save('project-flat.json',json(copy));
  const extra=['0:0:0x0:wall',data.tiles[0][1]];
  await upload(Buffer.alloc(width+1,32),'over.json',true);
  await upload(Buffer.concat([json(data.layout),Buffer.alloc(8388608,32)]),'scan.json',true);
  if(wide)await upload(json({...copy,tiles:[...copy.tiles,extra]}),'4097.json',true);
  await upload(json({...copy,stack:Array(9).fill({tiles:[]})}),'nine.json',true);
  if(wide)await upload(json({...copy,stack:[{tiles:[extra],visible:false,opacity:100,locked:false}]}),'hidden.json',true);
  if(wide)await upload(json({...copy,stack:[{tiles:[],mask:[[extra[0],'ff'.repeat(96)]]}]}),'mask.json',true);
  assert.deepEqual(JSON.parse(await download('Project')),copy);
  console.log('PASS 8 layers with',N*8,'stamps and masks,',raw.length,'bytes + padding to exactly 32 MiB, flat copy, rollback');
  if(wide){
    // A 2049th position reusing a stamp still requires 0.53. It does not
    // enlarge the sheet and is below both 0.52 byte and rule thresholds.
    const tiles=copy.tiles.slice(0,2048);
    tiles.push([copy.tiles[2048][0],tiles[0][1]]);
    await upload(json({...copy,tiles,zones:[]}));
    const repeated=parts(await download('Workshop')),tilesPng=repeated['tiles.png'];
    assert.match(repeated['info.txt'].toString(),requirement);
    assert.ok(repeated['aw-ascii.txt'].length<393216);
    assert.deepEqual([tilesPng.readUInt32BE(16),tilesPng.readUInt32BE(20)],[128,1572]);
    await upload(json(copy));
    console.log('PASS 2049 positions, repeated stamp, 0.53 metadata and compact atlas');
  }
  const template=JSON.parse(await download('Template'));
  assert.equal(template.rooms.reduce((s,r)=>s+r.tiles.length,0),N);
  assert.doesNotMatch(JSON.stringify(template),/"(?:pins?|anchor)"|aw_studio/);
  const zip=await download('Zip'),workshop=await download('Workshop');
  const files=parts(workshop),text=files['aw-ascii.txt'].toString(),png=files['tiles.png'];
  assert.deepEqual(Object.keys(files).sort(),['aw-ascii.txt','info.txt','preview.png','tiles.png']);
  assert.deepEqual(parts(zip),{'tiles.png':png,'aw-ascii.txt':files['aw-ascii.txt']});
  assert.match(files['info.txt'].toString(),requirement);
  assert.match(text,/^format = 10\n/);assert.ok(text.length>65536&&text.length<=589824);
  assert.equal(text.match(/^keep\[/gm).length,ruleCount);
  assert.equal(new Set([...text.matchAll(/part:tile,.* = (\d+)$/gm)].map(m=>m[1])).size,N);
  assert.equal(text.match(/part:zone,/g).length,2048);
  assert.deepEqual([png.readUInt32BE(16),png.readUInt32BE(20)],[cols*8,sheetHeight]);
  const atlas=PNG.sync.read(png);
  const pixels=new Map(data.tiles);
  for(const [,x,y,index] of text.matchAll(/part:tile,pin:0000000000000001,at:(\d+)x(\d+),face:floor\] = (\d+)/g)){
    const key='0:0:'+x+'x'+y+':floor',raw=Buffer.from(pixels.get(key),'base64');
    for(let row=0;row<12;row++){
      const start=((Math.floor(+index/cols)*12+row)*cols*8+(+index%cols)*8)*4;
      assert.ok(raw.subarray(row*32,row*32+32).equals(atlas.data.subarray(start,start+32)));
    }
    pixels.delete(key);
  }
  assert.equal(pixels.size,0);
  await preflight(zip);await preflight(workshop);
  console.log('PASS ordinary and workshop ZIPs',zip.length,workshop.length,'bytes, ',N,'unique stamps + 2048 pins, all',N*96,'pixels,',text.length,'manifest bytes');
  const limits=await p.evaluate(({text,cols,sheetHeight})=>{
    const test=s=>{
      try{return parseConfig(s,{naturalWidth:cols*8,naturalHeight:sheetHeight}).next.size}
      catch(e){return e.message}
    };
    const pad=(s,n)=>s+('#\n'.repeat(n)).slice(0,n-s.length);
    const base=text.replace(/^keep\[.*pin:.*\n/gm,'');
    const mixed=text+'floor = 2\n';
    const fake='format = 10\nid = solo\ntile = 8x12\nfloor = 1\n# keep[kind:ward,part:tile,pin:ffffffffffffffff]\n';
    return [test(pad(text,589824)),test(pad(text,589825)),test(mixed),test(text.replace('format = 10','format = 9')),
      test(pad(base,65537)),test(pad(fake,65537)),test(pad(fake,65536)),
      test(text+'keep[kind:ward,part:tile,pin:ffffffffffffffff,at:1x1,face:wall] = 1\n'),
      test(text+'keep[kind:ward,part:zone,pin:ffffffffffffffff,style:1] = 0\n'),test(text+'#'.repeat(513))];
  },{text,cols,sheetHeight});
  assert.equal(limits[0],ruleCount);assert.equal(limits[6],1);
  assert.equal(typeof limits[7],wide?'string':'number');
  for(const i of [1,2,3,4,5,8,9])assert.equal(typeof limits[i],'string','case '+i+' '+limits[i]);
  console.log('PASS 576 KiB pinned ward only; legacy 64 KiB, mixed, comments, tile/zone boundary, line limit');
  // After the failed imports, exercise a true pointer drag across room boundaries.
  await p.click('#ftReset');
  await p.click('#ftModes [value="Ink"]');await p.click('#ftFill');
  await p.locator('#ftView').scrollIntoViewIfNeeded();
  const b=await p.locator('#ftView').boundingBox();
  const scale=Math.min(b.width/1440,b.height/760)*Math.min(1340/data.layout.width,650/data.layout.height/1.5);
  const pt=(x,y)=>[b.x+b.width/2+scale*(x+.5-data.layout.width/2),b.y+b.height/2+scale*1.5*(y+.5-data.layout.height/2)];
  const drag=async(x,y,toX,toY)=>{
    await p.mouse.move(...pt(x,y));await p.mouse.down();
    await p.mouse.move(...pt(toX,toY),{steps:5});await p.mouse.up();
  };
  await drag(85,1,89,1);
  const keys=JSON.parse(await download('Project')).tiles.map(([id])=>id);
  assert.ok(keys.includes('1:0:1x1:floor')&&keys.includes('2:0:1x1:floor'),keys.join(','));
  await p.click('#ftUndo');assert.equal(JSON.parse(await download('Project')).tiles.length,0);
  await p.click('#ftRedo');assert.equal(JSON.parse(await download('Project')).tiles.length,keys.length);
  await p.click('#ftReset');await upload(json(template),'template.json',false,'TemplateFile');
  assert.deepEqual(JSON.parse(await download('Project')).tiles.sort(),data.tiles.slice().sort());
  await p.click('#ftModes [value="Ink"]');await p.mouse.click(...pt(85,1));
  if(wide)assert.match(await p.textContent('#ftStatus'),/4096/);
  else assert.equal(JSON.parse(await download('Project')).tiles.length,2049);
  console.log('PASS cross-room brush, undo/redo, template import and capacity');
  if(wide){
    // Start one stamp below the limit with both sides of history populated.
    await upload(json({...copy,tiles:copy.tiles.slice(0,-2)}));
    await p.click('#ftModes [value="Ink"]');await p.click('#ftFill');
    await p.locator('#ftView').scrollIntoViewIfNeeded();
    const count=async n=>assert.match(await p.textContent('#ftCount'),new RegExp(n+' 格手绘'));
    await count(4094);
    await p.mouse.click(...pt(85,5));await count(4095);
    await p.mouse.click(...pt(89,5));await count(4096);
    const full=await download('Project');
    await p.click('#ftUndo');await count(4095);
    const before=await download('Project');
    await drag(85,1,89,1);
    assert.match(await p.textContent('#ftStatus'),/4096.*整笔已撤销/);
    await count(4095);
    assert.ok(before.equals(await download('Project')),'overflow kept part of the stroke');
    assert.ok(await p.isEnabled('#ftUndo')&&await p.isEnabled('#ftRedo'));
    await p.click('#ftRedo');await count(4096);
    assert.ok(full.equals(await download('Project')),'overflow replaced the old redo entry');
    // At capacity even overwrites earlier in a failed stroke must roll back.
    await drag(62,64,64,64);
    assert.match(await p.textContent('#ftStatus'),/4096.*整笔已撤销/);
    assert.ok(full.equals(await download('Project')),'overflow changed an existing stamp');
    await p.click('#ftUndo');await count(4095);
    await p.click('#ftUndo');await count(4094);
    assert.ok(await p.isDisabled('#ftUndo'));
    console.log('PASS overflow at 4095 and 4096, entire stroke undone and undo/redo history preserved');
  }
  await upload(json(copy));
  await p.click('#ftUse');await p.waitForFunction(()=>!$('ftBody').inert);
  assert.equal(await p.evaluate(()=>rules.size),ruleCount,await p.textContent('#ftStatus'));
  assert.match(await p.evaluate(()=>workshopInfo()),requirement);
  await p.setInputFiles('#configFile',{name:'aw-ascii.txt',mimeType:'text/plain',buffer:files['aw-ascii.txt']});
  await p.waitForFunction(n=>$('importNote').textContent.includes(n),ruleCount);
  const restored=await p.evaluate(n=>{
    const key=[...rules.keys()].find(k=>k.includes('part:tile,'));
    selectRule(key);
    const value=rules.get(key).frames[0];
    rules.delete(key);assign(value);
    return rules.size===n&&rules.get(key)?.frames[0]===value&&manifest?.id==='aw_studio';
  },ruleCount);
  assert.ok(restored,await p.textContent('#error'));
  console.log('PASS standalone rule editor import, reload and reassign');
  async function reopen(buffer,id){
    await fresh();
    await p.setInputFiles('#keepArchive',{name:'pack.zip',buffer,mimeType:'application/zip'});
    await p.waitForFunction(n=>($('importNote').textContent.includes(n)||$('keepInfo').textContent.includes('原项目已保留')),ruleCount);
    assert.equal(await p.evaluate(()=>manifest?.id),id,await p.textContent('#keepInfo'));
    assert.equal(await p.evaluate(()=>rules.size),ruleCount);
  }
  await reopen(workshop,'aw_studio');
  if(source){
    const bytes=n=>source instanceof Map ? assertBytes(n) : fs.readFileSync(path.join(source,n));
    function assertBytes(n){const b=source.get(n);assert.ok(Buffer.isBuffer(b),n);return b}
    await fresh();await upload(json(data.layout));
    await upload(bytes('aw-share-01.zip'),'share.zip',false,'TemplateFile');
    assert.deepEqual(JSON.parse(await download('Project')).tiles.sort(),data.tiles.slice().sort());
    await preflight(bytes('aw-pack-aw_hero-01.zip'));await preflight(bytes('aw_decor_01.zip'));
    await reopen(bytes('aw-pack-aw_hero-01.zip'),'aw_hero');
    console.log('PASS game share ZIP + 2-file and 4-file game packs');
  }
  assert.deepEqual(errors,[]);console.log('PASS offline Edge',browser.version());
 }finally{await browser.close()}
})().catch(e=>{console.error(e.stack?.slice(0,1600));process.exitCode=1});
module.exports=suite;
if(require.main===module)suite(2048);
