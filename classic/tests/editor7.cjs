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
    await p.click('#wayfarerDemo');
    const panel=p.locator('#wardrobe');
    await panel.waitFor();
    const source=await text();
    assert.match(source,/^format = 7\nid = aw_wayfarer/);
    assert.equal(source.match(/^(?:citizen|creature)\[/gm)?.length,289);
    const art=await get('zip','aw_wayfarer.zip');
    const ink=art['aw_wayfarer/tiles.png'];
    assert.equal(art['aw_wayfarer/aw-ascii.txt'].toString(),source);
    assert.deepEqual([ink.readUInt32BE(16),ink.readUInt32BE(20)],[960,320]);
    const template=await get('actorTemplate','aw-actor-template-60x12.zip');
    assert.equal(template['aw-ascii.txt'].toString().match(/^citizen\[/gm).length,180);
    assert.deepEqual([template['tiles.png'].readUInt32BE(16),template['tiles.png'].readUInt32BE(20)],[960,192]);
    await p.locator('#workshop summary').click();
    const workshop=await get('workshopZip','aw_wayfarer-workshop.zip');
    assert.match(workshop['aw_wayfarer/info.txt'].toString(),/AW Classic ASCII 0\.12\+/);
    assert.deepEqual(workshop['aw_wayfarer/tiles.png'],ink);
    assert.equal(workshop['aw_wayfarer/aw-ascii.txt'].toString(),source);
    assert.equal(await restore(source),289);
    assert.equal(await text(),source);
    if(out)await panel.screenshot({path:path.join(out,'wayfarer-preview.png')});
    await p.selectOption('#actorPreset','flat');
    await p.selectOption('#actorSequence','eight');
    await p.fill('#actorFrames','1');
    await p.fill('#pack','my_first_walk');
    const flat=await get('actorTemplate','aw-actor-template-9x1.zip');
    assert.equal(flat['aw-ascii.txt'].toString().match(/^citizen\[/gm).length,9);
    assert.equal(await restore(source),289);
    // Independently compose 60 poses from the raw image, never via selectors.
    const counts=await p.evaluate(()=>{
      const pick=(id,v)=>{$(id).value=v;$(id).dispatchEvent(new Event('change'))};
      const pixels=c=>c.getContext('2d').getImageData(0,0,16,16).data;
      const headings=['','n','ne','e','se','s','sw','w','nw'];
      const combats=['attack','shoot','block','parry','dodge'];
      const results=[],poses=new Set();
      for(let i=0;i<15;i++){
        if(i<9)document.querySelector('#faceDirections [data-dir="'+headings[i]+'"]').click();
        else if(i<14)pick('dressCombat',combats[i-9]);
        else {pick('dressAction','idle');pick('dressInjury','bleeding')}
        for(let f=0;f<4;f++){
          const canvas=canvasOf(16,16),ctx=canvas.getContext('2d');
          for(const y of [0,1,2,3,4,5,6,7,8,11])ctx.drawImage(img,(i*4+f)*16,y*16,16,16,0,0,16,16);
          const actual=pixels($('doll')),expected=pixels(canvas);
          if(!expected.every((x,j)=>x===actual[j]))throw new Error('pixel mismatch '+i+' frame '+f+' '+JSON.stringify(wardrobe.snapshot()));
          if(i<9&&f===0)poses.add($('doll').toDataURL());
          results.push($('doll').toDataURL());
          $('actorNext').click();
        }
      }
      return [results.length,poses.size];
    });
    assert.equal(counts[0],60);
    assert.ok(counts[1]>=8);
    await p.selectOption('#dressInjury','');
    await p.selectOption('#dressHair','CINNAMON');
    await p.selectOption('#dressSkin','COPPER');
    await p.selectOption('#dressBeard','AMBER');
    await p.selectOption('#dressLeft','weapon');
    assert.deepEqual(await outputs(),['#720','#60','#120','#180','#240','#780','#900','#420','—','#540','—','#660']);
    await p.selectOption('#dressRight','shield');
    assert.deepEqual((await outputs()).slice(-4),['—','#540','#600','—']);
    await p.selectOption('#dressLeft','');
    await p.selectOption('#dressRight','');
    assert.deepEqual((await outputs()).slice(-4),['—','—','—','—']);
    const robe=value=>p.locator('#rules .use[data-key*="'+value+'"]').first().click();
    await robe('dye:OCHRE');
    assert.equal((await outputs())[3],'#1020');
    await robe('wear:3');
    assert.equal((await outputs())[3],'#1080');
    await robe('age:adult');
    assert.equal((await outputs())[0],'#1152');
    assert.equal(await p.inputValue('#actorSize'),'small');
    await p.selectOption('#dressAge','baby');
    assert.equal((await outputs())[0],'#1144');
    await p.selectOption('#dressAge','child');
    assert.equal((await outputs())[0],'#1148');
    await p.selectOption('#dressAge','adult');
    await p.selectOption('#dressSize','');
    assert.equal((await outputs())[0],'#1140');
    assert.equal(await text(),source);
    const header='format = 7\nid = test\ntile = 16\n';
    const key='citizen[sex:male,age:adult,size:medium,skin:COPPER,hair:CINNAMON,beard:AMBER,hairstyle:BRAIDED,beardstyle:BRAIDED,part:weapon,hand:right,wear:1,dye:OCHRE,material:METAL]';
    await restore(header+key+'=0');
    await p.locator('#rules .use').first().click();
    assert.equal((await outputs())[11],'#0');
    assert.equal(await p.inputValue('#actorSize'),'medium');
    assert.equal(await p.inputValue('#actorHand'),'right');
    assert.equal(await p.inputValue('#actorDye'),'OCHRE');
    assert.equal(await p.inputValue('#actorWear'),'1');
    assert.equal(await p.inputValue('#actorSex'),'male');
    const tied=await text();
    const bad=['sex:any','age:old','size:1x1','size:small,size:medium','injury:dead','combat:hit','move:ee','hair:bronze','part:head,wear:4','part:head,wear:02','part:head,hand:left','part:shield,hand:wrong','part:beard,item:ARMOR','part:hair,dye:BLUE','part:head,dye:black','part:head,wear:2,wear:3','race:'+'A'.repeat(250)];
    for(const c of bad)await assert.rejects(restore(header+'citizen['+c+']=0'),undefined,c);
    await assert.rejects(restore(header+'layer=32756\ncitizen[part:weapon,hand:right]=0'));
    await assert.rejects(restore(source.replace('format = 7','format = 6')));
    assert.equal(await text(),tied);
    await restore(header+'citizen[part:weapon]=1\ncitizen[part:weapon,hand:left,profession:MINER]=2\ncitizen[part:weapon,hand:right,profession:MINER]=3');
    await p.selectOption('#dressLeft','weapon');
    const both=await outputs();
    assert.deepEqual(both.slice(-4),['—','#1','—','—']);
    await p.selectOption('#dressProfession','MINER');
    assert.deepEqual((await outputs()).slice(-4),['—','#2','—','#3']);
    await p.selectOption('#dressLeft','');
    assert.deepEqual((await outputs()).slice(-4),['—','—','—','#3']);
    // Reopening an otherwise compatible format 7 sheet preserves actor offsets.
    await restore(header+'citizen[part:weapon]=7');
    assert.match(await text(),/^format = 7/);
    assert.match(await p.locator('#wear-weapon').locator('..').getAttribute('title'),/^图层 10 /);
    await restore(source);
    await p.setViewportSize({width:390,height:850});
    if(out)await panel.screenshot({path:path.join(out,'wayfarer-narrow.png')});
    assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth));
    await p.reload();
    await p.locator('#file').setInputFiles({name:'tiles.png',mimeType:'image/png',buffer:template['tiles.png']});
    await p.locator('#sheet').waitFor();
    await p.click('#actorMaker summary');
    await p.selectOption('#actorPreset','hero');
    await p.selectOption('#actorSequence','journey');
    await p.fill('#pack','aw_wayfarer');
    await p.fill('#name','Wayfarer');
    await p.evaluate(()=>{$('layer').value='8';$('layer').dispatchEvent(new Event('input'))});
    await p.click('#actorBind');
    assert.equal(await text(),template['aw-ascii.txt'].toString());
    assert.deepEqual(errors,[]);
    console.log('PASS format 7 editor | 60 exact composites, 8 directions, 5 combat states, injuries, appearance, separate hands, dyes, wear, cats, templates 60x12/9x1, Workshop, import and rollback');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
