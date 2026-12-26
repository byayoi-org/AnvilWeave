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
    async function get(id,name){
      const [d]=await Promise.all([p.waitForEvent('download'),p.locator('#'+id).click()]);
      assert.equal(d.suggestedFilename(),name);
      if(out)await d.saveAs(path.join(out,name));
      assert.equal(await d.failure(),null);
      return unpack(fs.readFileSync(await d.path()));
    }
    await p.goto(pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href);
    await p.click('#actorDemo');
    const panel=p.locator('#wardrobe');
    await panel.waitFor();
    assert.equal(await p.locator('#actorPanelHint').textContent(),'匹配 8 层');
    if(out){
      await panel.screenshot({path:path.join(out,'actor-preview.png')});
      await p.screenshot({path:path.join(out,'ironstep.png'),fullPage:true});
    }
    const art=await get('zip','aw_ironstep.zip');
    const template=await get('actorTemplate','aw-actor-template-28x8.zip');
    await p.locator('#workshop summary').click();
    const workshop=await get('workshopZip','aw_ironstep-workshop.zip');
    const content=()=>p.evaluate(()=>manifest.text);
    const first=await content();
    assert.ok(first.startsWith('format = 6\nid = aw_ironstep'));
    assert.equal(first.match(/^citizen\[/gm)?.length,56);
    assert.match(first,/\nlayer = 8\n/);
    assert.equal(await p.evaluate(()=>manifest.actorLayer),9);
    assert.match(await p.locator('#actorLayers label').last().getAttribute('title'),/^图层 16 · /);
    const ink=art['aw_ironstep/tiles.png'];
    assert.deepEqual(ink,workshop['aw_ironstep/tiles.png']);
    assert.equal(art['aw_ironstep/aw-ascii.txt'].toString(),first);
    assert.equal(workshop['aw_ironstep/aw-ascii.txt'].toString(),first);
    assert.equal(template['aw-ascii.txt'].toString(),first);
    assert.deepEqual(Object.keys(template),['tiles.png','grid.png','guide.png','aw-ascii.txt']);
    const png=async data=>p.evaluate(async bytes=>{
      const image=await createImageBitmap(new Blob([new Uint8Array(bytes)],{type:'image/png'}));
      const {width:w,height:h}=image;
      const ctx=canvasOf(w,h).getContext('2d');
      ctx.drawImage(image,0,0);image.close();
      return [w,h,ctx.getImageData(0,0,w,h).data.some(n=>n)];
    },Array.from(data));
    assert.deepEqual(await png(template['tiles.png']),[448,128,false]);
    assert.deepEqual(await png(template['grid.png']),[448,128,true]);
    assert.deepEqual(await png(template['guide.png']),[1736,384,true]);
    assert.deepEqual(await png(workshop['aw_ironstep/preview.png']),[512,512,true]);
    const poses=['idle','walk','work','sleep','eat','drink','fight'];
    const frames=await p.evaluate(names=>{
      const pick=(id,v)=>{$(id).value=v;$(id).dispatchEvent(new Event('change'))};
      const pixels=c=>c.getContext('2d').getImageData(0,0,16,16).data;
      const result=[];
      names.forEach((name,i)=>{
        pick('dressAction',name);
        for(let f=0;f<4;f++){
          const canvas=canvasOf(16,16),ctx=canvas.getContext('2d');
          for(let layer=0;layer<8;layer++){
            const n=layer*28+i*4+f;
            ctx.drawImage(img,n%28*16,layer*16,16,16,0,0,16,16);
          }
          const actual=pixels($('doll')),expected=pixels(canvas);
          if(!expected.every((x,j)=>x===actual[j]))throw new Error('pixel mismatch '+name+' frame '+f);
          result.push($('doll').toDataURL());
          $('actorNext').click();
        }
      });
      return new Set(result).size;
    },poses);
    assert.ok(frames>=12,'animated frames should be visually distinct');
    await p.selectOption('#dressAction','walk');
    await p.locator('#poseStrip button').nth(2).click();
    assert.match(await p.locator('#actorClock').textContent(),/^3 \/ 4/);
    const outputs=()=>p.locator('#actorLayers output').allTextContents();
    assert.deepEqual(await outputs(),['#6','#34','#62','#90','#118','#146','#174','#202']);
    await p.click('#dressNone');
    assert.deepEqual(await outputs(),['#6',...Array(7).fill('隐藏')]);
    await p.check('#wear-weapon');
    assert.deepEqual(await outputs(),['#6',...Array(6).fill('隐藏'),'#202']);
    await p.click('#dressAll');
    await p.selectOption('#dressRace','HUMAN');
    assert.deepEqual(await outputs(),Array(8).fill('—'));
    await p.selectOption('#dressRace','DWARF');
    await p.click('#actorPlay');
    await p.waitForFunction(()=>document.getElementById('actorClock').textContent[0]!=='1');
    await p.click('#actorPlay');
    assert.equal(await content(),first);
    const restore=text=>p.evaluate(text=>restoreProject(text),text);
    const source='format = 6\nid = trial\ntile = 16\n';
    const profile=source+[
      'citizen[race:DWARF] = 1',
      'creature[race:DWARF,action:work] = 2',
      'creature[race:CAT] = 3',
      'citizen[action:walk,move:e,race:DWARF] = 4',
      'citizen[item:WEAPON,part:weapon,profession:MINER,material:METAL,gear:ITEM_WEAPON_PICK] = 5',
      'citizen[part:weapon] = 6',
      'citizen[part:weapon,gear:ITEM_TOOL_SCROLL,item:TOOL,action:work] = 7',
      'citizen[part:head,item:HELM] = 8',
    ].join('\n');
    assert.equal(await restore(profile),8);
    await p.selectOption('#dressAction','work');
    assert.equal((await outputs())[0],'#1');
    await p.selectOption('#dressWho','creature');
    assert.equal((await outputs())[0],'#2');
    await p.selectOption('#dressRace','CAT');
    assert.equal((await outputs())[0],'#3');
    await p.selectOption('#dressWho','citizen');
    await p.selectOption('#dressRace','DWARF');
    await p.selectOption('#dressMove','e');
    assert.equal((await outputs())[0],'#4');
    await p.locator('#rules .use[data-key*="MINER"]').click();
    assert.equal((await outputs())[7],'#5');
    assert.equal(await p.locator('#actorItem').inputValue(),'WEAPON');
    await p.selectOption('#dressProfession','FARMER');
    assert.equal((await outputs())[7],'#6');
    await p.locator('#rules .use[data-key*="SCROLL"]').click();
    assert.equal((await outputs())[7],'#7');
    await p.selectOption('#dressAction','idle');
    assert.equal((await outputs())[7],'—','do not treat a carried tool as a weapon');
    const normalized=await content();
    const bad=[
      'citizen[part:head,item:WEAPON] = 0','citizen[material:LEATHER] = 0',
      'citizen[race:elf] = 0','citizen[action:working] = 0',
      'creature[part:arm] = 0','creature[profession:miner] = 0',
      'citizen[move:se] = 0','creature[part:body,gear:ITEM_WEAPON_PICK] = 0',
      'citizen[race:DWARF,race:CAT] = 0','citizen = 0\ncitizen[part:body] = 1',
      'citizen[part:weapon,material:CREATURE.COW.LEATHER] = 0\ncitizen[material:CREATURE_MAT.COW.LEATHER,part:weapon] = 1',
      'building.GearAssembly[size:1x1,power:off] = 0','building.WaterWheel[power:active,stage:building,size:3x1] = 0',
      'citizen[part:weapon,race:'+'A'.repeat(110)+'] = 0',
    ];
    for(const row of bad)await assert.rejects(restore(source+row),undefined,row);
    await assert.rejects(restore(first.replace('layer = 8','layer = 32760')));
    await assert.rejects(restore(profile.replace('format = 6','format = 5')));
    assert.equal(await content(),normalized);
    await restore(source+[
      'building.WaterWheel[size:3x1,power:active] = 0,3@8',
      'building.WaterWheel[size:3x1,power:inactive] = 6',
      'building.WaterWheel[size:3x1] = 9',
      'building.WaterWheel[size:3x1,power:active,state:working] = 12',
    ].join('\n'));
    const index=()=>p.locator('#simStatus').getAttribute('data-index');
    await p.selectOption('#simState','idle');
    assert.equal(await index(),'0');
    await p.selectOption('#simState','working');
    assert.equal(await index(),'12');
    await p.selectOption('#simPower','inactive');
    assert.equal(await index(),'6');
    await p.selectOption('#simPower','');
    assert.equal(await index(),'9');
    await p.selectOption('#simStage','planned');
    assert.ok(await p.locator('#simPower').isDisabled());
    assert.equal(await index(),'');
    // New project. Import only the PNG. Let the binder infer the tile size.
    await p.reload();
    await p.locator('#file').setInputFiles({name:'tiles.png',mimeType:'image/png',buffer:ink});
    await p.locator('#sheet').waitFor();
    await p.fill('#pack','aw_ironstep');
    await p.fill('#name','Ironstep');
    await p.fill('#tw','8');
    await p.fill('#th','8');
    await p.evaluate(()=>{
      $('layer').value='8';
      $('layer').dispatchEvent(new Event('input'));
    });
    await p.click('#actorMaker summary');
    await p.fill('#actorFrames','5');
    await p.click('#actorBind');
    assert.ok(await p.locator('#actorMakerHint.bad').count());
    assert.ok(await p.locator('#zip').isDisabled());
    await p.fill('#actorFrames','4');
    await p.click('#actorBind');
    assert.equal(await content(),first);
    assert.ok(await p.locator('#actorBind').isDisabled());
    await p.selectOption('#actorPreset','flat');
    await p.selectOption('#actorSequence','simple');
    await p.fill('#actorFrames','1');
    await p.fill('#pack','my_first_poses');
    await p.fill('#name','My first poses');
    const threeTemplate=await get('actorTemplate','aw-actor-template-3x1.zip');
    assert.deepEqual(await png(threeTemplate['tiles.png']),[48,16,false]);
    assert.match(threeTemplate['aw-ascii.txt'].toString(),/id = my_first_poses\n/);
    assert.match(threeTemplate['aw-ascii.txt'].toString(),/action:work,part:body\] = 2/);
    await p.selectOption('#actorSequence','one');
    await p.fill('#pack','my_first_sprite');
    await p.fill('#name','My first sprite');
    const singleTemplate=await get('actorTemplate','aw-actor-template-1x1.zip');
    assert.deepEqual(await png(singleTemplate['tiles.png']),[16,16,false]);
    assert.match(singleTemplate['aw-ascii.txt'].toString(),/id = my_first_sprite\n/);
    assert.equal(singleTemplate['aw-ascii.txt'].toString().split('citizen[').length,2);
    await p.fill('#pack','aw_ironstep');
    await p.fill('#name','Ironstep');
    assert.equal(await content(),first);
    await p.selectOption('#dressAction','idle');
    await p.setViewportSize({width:390,height:850});
    if(out)await panel.screenshot({path:path.join(out,'actor-narrow.png')});
    assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth));
    assert.deepEqual(errors,[]);
    console.log('PASS actor editor | format 6, 28 exact 8-layer composites, race/profession, TOOL, direction, power + job + unknown, rollback, templates 28x8/3x1/1x1, ZIP + Workshop, narrow viewport');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
