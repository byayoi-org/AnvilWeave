const {chromium}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const {crc32}=require('node:zlib');
function entries(bytes){
  const files={};
  for(let i=0;bytes.readUInt32LE(i)===0x04034b50;){
    const n=bytes.readUInt16LE(i+26),name=bytes.toString('utf8',i+30,i+30+n);
    const from=i+30+n+bytes.readUInt16LE(i+28);
    const body=bytes.subarray(from,from+bytes.readUInt32LE(i+18));
    assert.equal(crc32(body),bytes.readUInt32LE(i+14));
    files[name]=body;i=from+body.length;
  }
  return files;
}
(async()=>{
  const out=process.env.AW_TEST_OUTPUT;
  if(out)fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({channel:'msedge',headless:true,args:['--mute-audio','--disable-background-networking']});
  try{
    const p=await browser.newPage({offline:true,acceptDownloads:true,reducedMotion:'reduce',viewport:{width:1392,height:1050}});
    const errors=[];
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack)});
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('unexpected network request')});
    p.setDefaultTimeout(12500);
    const get=async(id,name)=>{
      const [d]=await Promise.all([p.waitForEvent('download'),p.locator('#'+id).click()]);
      assert.equal(d.suggestedFilename(),name);
      if(out)await d.saveAs(path.join(out,name));
      assert.equal(await d.failure(),null);
      return entries(fs.readFileSync(await d.path()));
    };
    const text=()=>p.evaluate(()=>manifest.text);
    const restore=v=>p.evaluate(s=>restoreProject(s),v);
    const outputs=()=>p.locator('#actorLayers output').allTextContents();
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#moontrailDemo');
    const panel=p.locator('#wardrobe');
    await panel.waitFor();
    const source=await text();
    assert.match(source,/^format = 8\nid = aw_moontrail/);
    assert.equal(source.match(/^creature\[/gm).length,63);
    const pack=await get('zip','aw_moontrail.zip');
    const ink=pack['aw_moontrail/tiles.png'];
    assert.deepEqual([ink.readUInt32BE(16),ink.readUInt32BE(20)],[384,480]);
    assert.equal(pack['aw_moontrail/aw-ascii.txt'].toString(),source);
    await p.locator('#workshop summary').click();
    const workshop=await get('workshopZip','aw_moontrail-workshop.zip');
    assert.match(workshop['aw_moontrail/info.txt'].toString(),/AW Classic ASCII 0\.13\+/);
    assert.deepEqual(workshop['aw_moontrail/tiles.png'],ink);
    assert.equal(workshop['aw_moontrail/aw-ascii.txt'].toString(),source);
    assert.equal(await restore(source),63);
    assert.equal(await text(),source);
    if(out)await panel.screenshot({path:path.join(out,'moontrail-preview.png')});
    const preview=await p.evaluate(()=>{
      const pick=(id,v)=>{$(id).value=v;$(id).dispatchEvent(new Event('change'))};
      const verify=(x,rows,label)=>{
        const expected=canvasOf(48,48),ctx=expected.getContext('2d');
        for(const y of rows)ctx.drawImage(img,x*48,y*48,48,48,0,0,48,48);
        if(expected.toDataURL()!==$('doll').toDataURL())throw Error('composite '+label+' '+JSON.stringify(wardrobe.snapshot()));
      };
      const mount=[0,1,3,2,5,6,7];
      let count=0;
      for(const dir of ['e','w']){
        pick('dressFacing',dir);
        for(let f=0;f<4;f++){
          verify(f+(dir==='e'?0:4),[...mount,8],dir+f);count++;
          $('actorNext').click();
        }
      }
      pick('companion','');verify(4,mount,'without rider');
      pick('dressPattern','SPOTS');verify(4,[0,1,3,4,2,5,6,7],'coat spots');
      pick('dressRole','');pick('dressPattern','');pick('dressCoat','CHARCOAL');
      verify(4,[0,1,9,2,5,6],'dark coat');
      pick('dressRace','MULE');pick('dressCoat','');verify(4,[0,1,3,2,5,6],'mule');
      return count;
    });
    assert.equal(preview,8);
    assert.equal(await text(),source);
    await restore(source);
    await p.click('#studio summary');
    await p.locator('#stCards canvas').first().waitFor();
    await p.selectOption('#stPart','body');
    assert.equal(await p.evaluate(()=>$('stCards').querySelector('canvas').toDataURL()===$('doll').toDataURL()),true);
    await p.evaluate(()=>{$('stFrom').value='#bd5730';$('stFrom').dispatchEvent(new Event('input'))});
    assert.ok(await p.evaluate(()=>{
      const ctx=[...$('stCards').querySelectorAll('canvas')].map(x=>x.getContext('2d'));
      const a=ctx[0].getImageData(0,0,48,48).data,b=ctx[1].getImageData(0,0,48,48).data;
      return a.some((v,i)=>i>16*48*4&&b[i]!==v);
    }));
    await p.click('#studio summary');
    const header='format = 8\nid = lantern\ntile = 16\n';
    const rule='creature[race:HORSE,role:mount,facing:e,span:3x3,anchor:0x2,part:body]';
    for(const line of ['creature[span:3x3]=22','creature[span:3x3]=672','citizen[span:2x2]=0|2',
      'citizen[anchor:0x0]=0','citizen[part:tail,dye:BLUE]=0','citizen[span:3x1,anchor:3x0]=0',
      'citizen[span:9x1]=2','citizen[span:3x0]=2','creature[role:rider,role:mount]=0',
      'creature[pattern:black]=0','creature[facing:idle]=0','creature[marking:99.2]=0','creature[coat:red]=0',
      'creature[role:driver]=0','smooth=13\ncitizen=0','turn=2.3\ncitizen=0','turn=-1\ncitizen=0',
      'citizen=0\ncitizen[span:3x3]=0','layer=32744\ncitizen[role:rider,part:body]=0']){
      await assert.rejects(restore(header+line),undefined,line);
    }
    await assert.rejects(restore(source.replace('format = 8','format = 7')));
    assert.equal(await text(),source);
    const multi=header+rule+'=216,219,222,225@8\n'+rule.replace('HORSE','MULE')+'=216,219,222,225@8';
    await restore(multi);
    assert.equal(await p.inputValue('#actorSpan'),'3x3');
    assert.equal(await p.inputValue('#actorAnchor'),'0x2');
    assert.equal(await p.inputValue('#actorRole'),'mount');
    const original=await text();
    await p.click('#motionLab summary');
    await p.check('#labAll');
    const apply=async id=>{
      await p.click('#lab'+id);
      await p.waitForFunction(()=>!$('labMirror').disabled);
      assert.ok(await p.isEnabled('#labUndo'),await p.textContent('#labMessage'));
    };
    const undo=async()=>{
      await p.click('#labUndo');
      assert.equal(await text(),original);
      assert.ok(await p.isDisabled('#labUndo'));
      assert.equal(await p.evaluate(()=>geometry.rows),30);
    };
    await apply('Mirror');
    assert.equal((await text()).match(/facing:w,span:3x3,anchor:2x2,part:body\] = 720,723,726,729@8/g)?.length,2);
    assert.ok(await p.evaluate(()=>{
      if(geometry.rows!==33)return false;
      const canvas=canvasOf(48,48),ctx=canvas.getContext('2d',{willReadFrequently:true});
      for(let i=0;i<4;i++){
        ctx.clearRect(0,0,48,48);ctx.drawImage(img,192+48*i,144,48,48,0,0,48,48);
        const art=canvas.toDataURL();
        ctx.clearRect(0,0,48,48);ctx.drawImage(img,48*i,480,48,48,0,0,48,48);
        if(canvas.toDataURL()!==art)return false;
      }
      return true;
    }));
    await undo();
    await apply('Tween');
    assert.equal((await text()).match(/216,720,219,723,222,726,225,729@4/g)?.length,2);
    assert.ok(await p.evaluate(()=>{
      const canvas=canvasOf(192,48),ctx=canvas.getContext('2d',{willReadFrequently:true});
      function read(y){
        ctx.clearRect(0,0,192,48);
        ctx.drawImage(img,0,y,192,48,0,0,192,48);
        return new Uint32Array(ctx.getImageData(0,0,192,48).data.buffer);
      }
      const old=read(144),fresh=read(480),colors=new Set(old);
      return fresh.every(n=>colors.has(n))&&fresh.some((n,i)=>n!==old[i]);
    }));
    await undo();
    await p.uncheck('#labAll');
    await p.fill('#actorRace','DONKEY');
    await apply('Alias');
    assert.match(await text(),/race:DONKEY,role:mount,facing:e,span:3x3,anchor:0x2,part:body\] = 216,219,222,225@8/);
    assert.equal(await p.evaluate(()=>geometry.rows),30);
    await undo();
    await p.click('#labAlias');
    await p.waitForFunction(()=>!$('labMirror').disabled);
    assert.equal(await text(),original);
    assert.ok(await p.isDisabled('#labUndo'));
    // Distinct anchors, a cross-cell overlap and one real shared tile in the tint UI.
    await restore(header+'citizen[role:carrier,span:2x2,anchor:1x1]=216\ncreature[role:passenger,span:2x1,anchor:0x0,part:wings]=240\nfloor=217');
    assert.ok(await p.evaluate(()=>{
      const c=canvasOf(48,32),ctx=c.getContext('2d');
      ctx.drawImage(img,0,144,32,32,0,0,32,32);
      ctx.drawImage(img,0,160,32,16,16,16,32,16);
      return c.toDataURL()===$('doll').toDataURL();
    }));
    await p.click('#studio summary');
    await p.locator('#stCards canvas').first().waitFor();
    await p.selectOption('#stPart','body');
    assert.match(await p.textContent('#stInfo'),/已保护 3 个共用图块/);
    await p.click('#studio summary');
    await restore(header+'creature[coat:TAN,pattern:SPOTS,marking:GRAY,part:markings]=288');
    assert.equal(await p.inputValue('#actorMarking'),'GRAY');
    await restore(source);
    await p.setViewportSize({width:390,height:850});
    assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth));
    if(out)await panel.screenshot({path:path.join(out,'moontrail-narrow.png')});
    await p.reload();
    await p.locator('#actorMaker summary').click();
    await p.selectOption('#actorPreset','beast');
    assert.equal(await p.inputValue('#actorSpan'),'3x3');
    await p.selectOption('#actorAnchor','0x1');
    await p.fill('#smooth','5');
    await p.fill('#turn','3');
    const guide=await get('actorTemplate','aw-actor-template-12x27.zip');
    const template=guide['aw-ascii.txt'].toString();
    assert.equal(template.match(/^creature\[/gm).length,9);
    assert.match(template,/smooth = 5\nturn = 3/);
    assert.match(template,/creature\[race:HORSE,span:3x3,anchor:0x1,part:body\] = 108,111,114,117@6/);
    const input=buffer=>p.locator('#file').setInputFiles({name:'tiles.png',mimeType:'image/png',buffer});
    await input(guide['tiles.png']);
    await p.locator('#actorBind').click();
    assert.equal(await text(),template);
    await p.reload();
    await input(guide['tiles.png']);
    await p.locator('#sheet').waitFor();
    await p.selectOption('#selector','creature');
    await p.locator('#creatureEditor summary').click();
    await p.selectOption('#actorSpan','2x2');
    await p.locator('[data-mode="animation"]').click();
    await p.locator('#whole').click();
    assert.match(await text(),/creature\[span:2x2\] = 0,2,4,6@8/);
    assert.deepEqual(errors,[]);
    console.log('PASS format 8 editor | 8 exact rider composites, muzzle, legs, coat, spots, mule alias, held passenger, 3 protected cells, 4 mirrors, 4 tween frames, nine-layer 12x27 template, shared aliases and undo, import rollback, Workshop, narrow viewport');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
