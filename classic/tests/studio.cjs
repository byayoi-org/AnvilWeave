// Run this editor-only suite with Playwright and an installed Edge browser.
const {chromium}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const {crc32}=require('node:zlib');
function unpack(zip){
  const files={};
  let i=0;
  while(zip.readUInt32LE(i)===0x04034b50){
    const length=zip.readUInt32LE(i+18),size=zip.readUInt16LE(i+26);
    const key=zip.toString('utf8',i+30,i+30+size);
    const start=i+30+size+zip.readUInt16LE(i+28);
    const data=zip.subarray(start,start+length);
    assert.equal(zip.readUInt16LE(i+8),0);
    assert.equal(crc32(data),zip.readUInt32LE(i+14));
    files[key]=data;
    i=start+length;
  }
  assert.equal(zip.readUInt32LE(i),0x02014b50);
  return files;
}
const out=process.env.AW_TEST_OUTPUT;
if(out)fs.mkdirSync(out,{recursive:true});

(async()=>{
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
  try{
    const p=await browser.newPage({offline:true,acceptDownloads:true,reducedMotion:'reduce',viewport:{width:1392,height:980}});
    const errors=[];
    p.on('pageerror',e=>errors.push(e.stack));
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('unexpected network request')});
    p.setDefaultTimeout(12500);
    async function download(id,name){
      const [d]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]).catch(async e=>{ console.error(id, await p.locator('#stResult').textContent(), errors); throw e });
      assert.equal(d.suggestedFilename(),name);
      if(out)await d.saveAs(path.join(out,name));
      assert.equal(await d.failure(),null);
      const data=fs.readFileSync(await d.path());
      return name.endsWith('.zip')?unpack(data):data;
    }
    const read=()=>p.evaluate(()=>manifest.text);
    const mode=id=>p.click('#stModes button[data-mode="'+id+'"]');
    const rgb=async(id,value)=>p.evaluate(([id,value])=>{$(id).value=value;$(id).dispatchEvent(new Event('input'))},[id,value]);
    const shot=async name=>{if(out)await p.locator('#studio').screenshot({path:path.join(out,name+'.png')})};
    const pixels=()=>p.locator('#stCards canvas').evaluateAll(canvases=>canvases.map(c=>[...c.getContext('2d').getImageData(0,0,c.width,c.height).data]));
    const unpackPNG=b=>p.evaluate(async bytes=>{
      const bitmap=await createImageBitmap(new Blob([Uint8Array.from(bytes)],{type:'image/png'}));
      const {width:w,height:h}=bitmap,c=canvasOf(w,h),g=c.getContext('2d');
      g.drawImage(bitmap,0,0);bitmap.close();
      return [...g.getImageData(0,0,w,h).data];
    },Array.from(b));
    const restore=text=>p.evaluate(text=>restoreProject(text),text);
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#actorDemo');
    await p.locator('#studio summary').click();
    // The details element populates the panel on its asynchronous toggle event.
    await p.locator('#stCards canvas').first().waitFor({state:'visible'});
    const first=await read();
    assert.equal(await p.locator('#stPart').inputValue(),'torso');
    const palettes=await pixels();
    assert.equal(palettes.length,6);
    assert.notDeepEqual(palettes[0],palettes[1]);
    await shot('studio-palette');
    await p.click('#stPin');
    const pinned=(await pixels())[1];
    assert.deepEqual(pinned,palettes[1]);
    await p.click('#dressNone');
    await p.selectOption('#dressAction','walk');
    await p.click('#stPin');
    await p.click('#dressAll');
    await p.selectOption('#dressAction','fight');
    const looks=await pixels();
    assert.equal(looks.length,3);
    assert.deepEqual(looks[1],pinned);
    assert.notDeepEqual(looks[2],pinned);
    await p.click('#stStep');
    assert.notDeepEqual(await pixels(),looks);
    await shot('studio-looks');
    await p.click('#stCards .stLook:nth-child(2) button');
    assert.equal((await pixels()).length,2);
    await p.click('#stEmpty');
    assert.equal((await pixels()).length,1);
    await mode('action');
    const poses=await pixels();
    assert.equal(poses.length,7);
    await shot('studio-poses');
    await p.click('#stPlay');
    await p.waitForTimeout(200);
    await p.click('#stPlay');
    await mode('move');assert.equal((await pixels()).length,8);
    await mode('combat');assert.equal((await pixels()).length,5);
    await mode('palette');
    await p.click('#stReset');
    const same=await pixels();
    assert.deepEqual(same[0],same[1]);
    assert.ok(await p.isDisabled('#stPack'));
    await p.click('#stCards .stLook:nth-child(4) button');
    assert.equal(await p.locator('#stTo').inputValue(),'#4281cb');
    const batch=await download('stBundle','aw_ironstep-palette.zip');
    const files=Object.keys(batch);
    assert.equal(files.length,8);
    const hashes=new Set();
    for(const name of files){
      const id=name.split('/')[0];
      assert.match(id,/^aw_ironstep_(ruby|leaf|ocean|lilac)$/);
      if(name.endsWith('.txt')){
        const text=batch[name].toString();
        assert.match(text,/^format = 6/);
        assert.ok(text.includes('id = '+id+'\n'));
        assert.equal(text.slice(text.indexOf('tile =')),first.slice(first.indexOf('tile =')));
      }else hashes.add(crc32(batch[name]));
    }
    assert.equal(hashes.size,4);
    const png=await download('stPNG','aw_ironstep-tint.png');
    assert.deepEqual(png,batch['aw_ironstep_ocean/tiles.png']);
    const pack=await download('stPack','aw_ironstep-tint.zip');
    assert.equal(Object.keys(pack).length,2);
    assert.deepEqual(pack['aw_ironstep_tint/tiles.png'],png);
    assert.equal(await read(),first);
    const before=await download('zip','aw_ironstep.zip');
    const original=await unpackPNG(before['aw_ironstep/tiles.png']);
    const tinted=await unpackPNG(png);
    let changed=0;
    for(let i=0;i<original.length;i++){
      if(original[i]===tinted[i])continue;
      assert.ok(i%4!==3 && Math.floor(i/(448*16*4))===3,'only torso RGB may change');
      changed++;
    }
    assert.ok(changed>100);
    await p.setViewportSize({width:390,height:860});
    await shot('studio-narrow');
    assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth&&$('studio').clientWidth>=$('studio').scrollWidth));
    await p.setViewportSize({width:1392,height:980});

    const moving=['n','ne','e','se','s','sw','w','nw'];
    const strikes=['attack','shoot','block','parry','dodge'];
    const special=[
      'format = 7','id = special','tile = 16','citizen=0',
      ...moving.map((d,n)=>'citizen[action:walk,move:'+d+'] = '+(4+n)),
      ...strikes.map((c,n)=>'citizen[combat:'+c+'] = '+(24+n)),
      'citizen[part:weapon,hand:left]=196',
      'citizen[part:weapon,hand:right]=197',
      'citizen[part:shield,hand:left]=168'
    ].join('\n');
    await restore(special);
    await p.selectOption('#stPart','weapon.right');
    await p.click('#stReset');
    await mode('move');
    const cardTitles=()=>p.locator('#stCards canvas').evaluateAll(canvases=>canvases.map(c=>c.title));
    assert.deepEqual((await cardTitles()).map(title=>title.match(/move:(\w+)/)[1]),moving);
    await mode('combat');
    assert.deepEqual((await cardTitles()).map(title=>title.match(/combat:(\w+)/)[1]),strikes);
    await p.selectOption('#dressLeft','weapon');
    assert.ok((await cardTitles()).every(title=>/hand:left/.test(title)&&/hand:right/.test(title)));
    await p.click('#stPin');
    await p.selectOption('#dressLeft','');
    const current=await cardTitles();
    assert.ok(!/hand:left/.test(current[0])&&/hand:left/.test(current[1]));
    await mode('palette');
    await p.click('#stCards .stLook:nth-child(4) button');
    const right=await download('stPack','special-tint.zip');
    const rightArt=await unpackPNG(right['special_tint/tiles.png']);
    let hits=0;
    for(let i=0;i<rightArt.length;i++)if(rightArt[i]!==original[i]){
      assert.equal(Math.floor(i/(448*16*4))*28+Math.floor((i/4%448)/16),197);hits++;
    }
    assert.ok(hits);
    assert.match(right['special_tint/aw-ascii.txt'].toString(),/^format = 7/);
    const fixture=await p.evaluate(async()=>{
      const c=canvasOf(8,1),ctx=c.getContext('2d');
      ctx.putImageData(new ImageData(new Uint8ClampedArray([
        200,0,0,255,100,0,0,255,255,0,0,127,0,0,0,0,
        200,0,0,255,100,0,0,255,255,0,0,127,0,0,0,0
      ]),8,1),0,0);
      await load(new File([await toPng(c)],'colors.png',{type:'image/png'}));
      return true;
    });
    assert.ok(fixture);
    const spec='format = 6\nid = duo\ntile = 4x1\ncitizen=0\ncitizen[part:torso]=1\n';
    await restore(spec);
    if(!(await p.evaluate(()=>$('studio').open)))await p.click('#studio summary');
    await p.selectOption('#stPart','torso');
    await rgb('stFrom','#c80000');await rgb('stTo','#0000c8');
    const tintedPixels=(await pixels())[1];
    assert.deepEqual(tintedPixels,[0,0,200,255,0,0,100,255,85,0,170,191,0,0,0,0]);
    const result=await unpackPNG(await download('stPNG','duo-tint.png'));
    assert.deepEqual(result,[200,0,0,255,100,0,0,255,255,0,0,127,0,0,0,0,0,0,200,255,0,0,100,255,0,0,255,127,0,0,0,0]);
    await p.check('#stExact');
    const precise=await unpackPNG(await download('stPNG','duo-tint.png'));
    assert.deepEqual(precise.slice(16),[0,0,200,255,100,0,0,255,255,0,0,127,0,0,0,0]);
    await restore(spec+'floor = 1');
    assert.ok(await p.isDisabled('#stPack'));
    assert.match(await p.locator('#stInfo').textContent(),/保护 1/);
    await restore(spec.replace('torso]=1','torso]=0'));
    assert.ok(await p.isDisabled('#stPack'));
    await p.selectOption('#stPart','');
    assert.ok(await p.isEnabled('#stPack'));
    await restore('format = 1\nid = ground\ntile = 4x1\nfloor = 1');
    assert.ok(await p.isHidden('#studio'));
    assert.deepEqual(errors,[]);
    console.log('PASS studio | non-destructive tint, transparency, shading, exact RGB, shared cells, 4 packs, poses, directions, wardrobe combinations and narrow layouts');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
