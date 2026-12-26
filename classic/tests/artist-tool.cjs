// node tests/artist-tool.cjs with Playwright + installed Edge. No web server.
const { chromium }=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const {crc32}=require('node:zlib');
const root=path.resolve(__dirname,'..');
const fixture=fs.readFileSync(path.join(root,'example/aw_ascii_demo/scripts_modinstalled/stripe.png'));
const out=process.env.AW_TEST_OUTPUT;
if(out) fs.mkdirSync(out,{recursive:true});

function verifyZip(buf,expected) {
  const end=buf.length-22;
  assert.equal(buf.readUInt32LE(end),0x06054b50);
  assert.equal(buf.readUInt16LE(end+10),expected.length);
  let offset=0, cd=buf.readUInt32LE(end+16);
  assert.equal(cd+buf.readUInt32LE(end+12),end);
  for (const [name,data] of expected) {
    assert.equal(buf.readUInt32LE(offset),0x04034b50);
    assert.equal(buf.readUInt32LE(cd),0x02014b50);
    assert.equal(buf.readUInt32LE(cd+42),offset);
    assert.equal(buf.readUInt16LE(offset+8),0);
    assert.equal(buf.readUInt32LE(offset+14),crc32(data));
    assert.equal(buf.readUInt32LE(offset+18),data.length);
    assert.equal(buf.readUInt32LE(offset+22),data.length);
    assert.deepEqual(buf.subarray(offset+4,offset+30),buf.subarray(cd+6,cd+32));
    offset+=30;cd+=46;
    for (const start of [offset,cd]) assert.equal(buf.toString('utf8',start,start+name.length),name);
    offset+=name.length;cd+=name.length;
    assert.deepEqual(buf.subarray(offset,offset+data.length),data);
    offset+=data.length;
  }
  assert.equal(offset,buf.readUInt32LE(end+16));
  assert.equal(cd,end);
}

(async()=>{
  const browser=await chromium.launch({headless:true,channel:'msedge',args:['--mute-audio','--disable-background-networking']});
  try {
    const ctx=await browser.newContext({offline:true,viewport:{width:1280,height:860}});
    const page=await ctx.newPage(),errors=[];
    page.setDefaultTimeout(2500);
    page.on('pageerror',e=>errors.push(e.message));
    page.on('console',m=>{if(m.type()==='error')errors.push(m.text());});
    page.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('Network request');});
    const el=id=>page.locator('#'+id);
    const load=buffer=>el('file').setInputFiles({name:'art.png',mimeType:'image/png',buffer});
    const download=async(id,name)=>{
      const [file]=await Promise.all([page.waitForEvent('download'),el(id).click()]);
      assert.equal(file.suggestedFilename(),name);
      const data=fs.readFileSync(await file.path());
      if(out)fs.writeFileSync(path.join(out,name),data);
      return data;
    };
    await page.goto(pathToFileURL(path.join(root,'artist-tool.html')).href);
    assert(await el('zip').isDisabled());
    assert(await el('reopen').isDisabled());
    if(out)await page.screenshot({path:path.join(out,'empty.png')});
    await load(Buffer.from([42]));
    await el('error').waitFor({state:'visible'});
    assert(await el('zip').isDisabled());
    await load(fixture);
    await el('sheet').waitFor({state:'visible'});
    await el('pack').fill('artist_test');
    await el('name').fill('远山');
    await el('th').fill('8');
    await el('sheet').click({position:{x:10,y:10}});
    await el('selector').selectOption('wall');
    const r=await el('sheet').boundingBox();
    await el('sheet').click({position:{x:10,y:r.height*.75}});
    assert.equal(await el('count').textContent(),'2');
    assert(await el('zip').isEnabled());
    const text=await download('text','aw-ascii.txt');
    assert.equal(text.toString(),'format = 1\nid = artist_test\nname = 远山\ntile = 16x8\n\nfloor = 0\nwall = 1\n');
    const buf=await download('zip','artist_test.zip');
    verifyZip(buf,[['artist_test/tiles.png',fixture],['artist_test/aw-ascii.txt',text]]);
    await el('pack').fill('con');
    assert(await el('zip').isDisabled());
    await el('pack').fill('artist_test');
    await el('th').fill('7');
    assert(await el('zip').isDisabled());
    await el('th').fill('16');
    assert(await el('zip').isDisabled());
    await el('th').fill('8');
    assert(await el('zip').isEnabled());
    await el('selector').selectOption('item.');
    await el('token').fill('bar');
    await el('assign').click();
    assert.equal(await el('count').textContent(),'2');
    assert(await el('error').isVisible());
    await el('token').fill('BAR');
    await el('index').fill('0');
    await el('assign').click();
    assert.equal(await el('count').textContent(),'3');
    await el('index').fill('1');
    await el('assign').click();
    assert.equal(await el('count').textContent(),'3');
    assert.match(await page.locator('pre').textContent(),/item\.BAR = 1/);
    await page.locator('[aria-label="移除 item.BAR"]').click();
    assert.equal(await el('count').textContent(),'2');
    await el('selector').selectOption('floor');
    for(const width of [1280,820,390]){
      await page.setViewportSize({width,height:860});
      await el('plus').click();
      await el('fit').click();
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      assert(await page.evaluate(()=>[...document.querySelectorAll('#export button,#assign')].every(el=>el.scrollWidth<=el.clientWidth)));
      if(out)await page.screenshot({path:path.join(out,width+'.png'),fullPage:true});
    }
    await page.setViewportSize({width:1280,height:900});
    await el('pack').fill('flow_demo');
    await el('name').fill('Amber Tide');
    await el('selector').selectOption('water');
    await page.locator('#conditions summary').click();
    await el('depth').selectOption('4-7');
    const mode=key=>page.locator('[data-mode="'+key+'"]').click();
    const tile=async i=>{
      const rect=await el('sheet').boundingBox();
      await el('sheet').click({position:{x:10,y:rect.height*(i?.75:.25)}});
    };
    await mode('animation');
    await tile(1);
    assert(await el('zip').isDisabled());
    await tile(0);await tile(1);
    await el('cut').click();
    await el('earlier').click();
    await el('speed').fill('0');
    assert(await el('zip').isDisabled());
    await el('speed').fill('8');
    assert.match(await page.locator('pre').textContent(),/water\[depth:4-7\] = 0,1@8/);
    await el('later').click();
    await el('resetSeq').click();
    assert.equal(await el('count').textContent(),'2');
    await tile(0);await tile(1);
    await el('selector').selectOption('floor');
    await el('material').selectOption('STONE');
    await el('outside').selectOption('no');
    await mode('variant');
    await tile(0);await tile(1);
    const expected=Buffer.from('format = 2\nid = flow_demo\nname = Amber Tide\ntile = 16x8\n\nfloor = 0\nwall = 1\nwater[depth:4-7] = 0,1@8\nfloor[material:STONE,outside:no] = 0|1\n');
    const local=[['flow_demo/tiles.png',fixture],['flow_demo/aw-ascii.txt',expected]];
    verifyZip(await download('zip','flow_demo.zip'),local);
    await el('shape').selectOption('WALL');
    await tile(0);
    assert(await el('zip').isDisabled());
    assert.match(await el('status').textContent(),/相互冲突/);
    await page.locator('#rules .mapping').last().locator('button:last-child').click();
    assert(await el('zip').isEnabled());
    await el('selector').selectOption('citizen');
    assert(await el('conditions').isHidden());
    await page.locator('[data-key="water[depth:4-7]"]').click();
    await page.locator('#workshop summary').click();
    await el('release').fill('0');
    assert(await el('workshopZip').isDisabled());
    await el('release').fill('7');
    await el('description').fill('Bad [tag]');
    assert(await el('workshopZip').isDisabled());
    await el('description').fill('Amber Tide');
    const info=Buffer.from('[ID:flow_demo]\n[NUMERIC_VERSION:7]\n[DISPLAYED_VERSION:1.0.0]\n[NAME:Amber Tide]\n'+
      '[DESCRIPTION:Amber Tide Requires DFHack and AW Classic ASCII 0.7+ (AnvilWeave). Enable in aw-art.]\n'+
      '[STEAM_TITLE:Amber Tide]\n[STEAM_DESCRIPTION:Amber Tide Requires DFHack and AW Classic ASCII 0.7+ (AnvilWeave). Enable in aw-art.]\n[STEAM_TAG:dfhack]\n');
    const cover=Buffer.from(await el('cover').evaluate(canvas=>canvas.toDataURL().split(',')[1]),'base64');
    assert.equal(cover.readUInt32BE(16),512);
    verifyZip(await download('workshopZip','flow_demo-workshop.zip'),[...local,['flow_demo/info.txt',info],['flow_demo/preview.png',cover]]);
    for(const width of [1280,820,390]){
      await page.setViewportSize({width,height:920});
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      assert(await el('rules').evaluate(el=>el.scrollWidth<=el.clientWidth));
      if(out)await page.screenshot({path:path.join(out,'flow'+width+'.png'),fullPage:true});
    }
    const reopen=async (value,ok=true)=>{
      await el('configFile').setInputFiles({name:'aw-ascii.txt',mimeType:'text/plain',buffer:Buffer.from(value)});
      await page.waitForFunction(ok=>document.getElementById('importNote').textContent.includes(ok?'已载入':'原配置已保留'),ok);
    };
    await el('th').fill('16');
    assert(await el('reopen').isEnabled());
    await reopen('\uFEFF'+text.toString().replaceAll('\n','\r\n'));
    assert.equal(await page.locator('pre').textContent(),text.toString());
    assert.equal(await el('pack').inputValue(),'artist_test');
    assert.equal(await el('th').inputValue(),'8');
    await reopen(expected);
    assert.equal(await page.locator('pre').textContent(),expected.toString());
    await page.locator('[data-key="water[depth:4-7]"]').click();
    assert.equal(await el('speed').inputValue(),'8');
    await el('speed').fill('17');
    const edited=expected.toString().replace('@8','@17');
    assert.equal(await page.locator('pre').textContent(),edited);
    const badPrefix='format=2\nname=Wrong\nid=bad\ntile=16x8\npriority=100\n';
    for (const bad of ['floor=2','floor=1,0@0','wall=0\nwall=1','floor[depth:8]=1','item[building:no]=0',
        'unknown=0','floor=1\npriority=0','floor[shape:WALL]=1','floor=1\nopacity=900','floor=1\nversion=a']) {
      await reopen(badPrefix+bad,false);
      assert.equal(await page.locator('pre').textContent(),edited);
      assert.equal(await el('priority').inputValue(),'0');
      assert.equal(await el('pack').inputValue(),'flow_demo');
      assert.equal(await el('speed').inputValue(),'17');
    }
    await reopen(Buffer.from([255,254]),false);
    await reopen(Buffer.alloc(65537),false);
    await reopen(edited.replace('format = 2','format = 1'),false);
    assert.equal(await page.locator('pre').textContent(),edited);
    await load(Buffer.alloc(8388609));
    await el('error').waitFor({state:'visible'});
    assert(await el('zip').isDisabled());
    await page.reload();
    await page.setViewportSize({width:1360,height:1050});
    await el('example').click();
    await page.waitForFunction(()=>document.getElementById('count').textContent==='2');
    assert.equal(await el('pack').inputValue(),'aw_underriver');
    assert.match(await page.locator('pre').textContent(),/0,1,2,3@8/);
    assert.match(await page.locator('pre').textContent(),/4\|5\|6\|7/);
    assert(await el('example').isHidden());
    await download('zip','aw_underriver.zip');
    if(out)await page.screenshot({path:path.join(out,'underriver.png'),fullPage:true});
    await page.locator('#workshop summary').click();
    await download('workshopZip','aw_underriver-workshop.zip');
    await page.reload();
    await el('terrainDemo').click();
    await page.waitForFunction(()=>document.getElementById('count').textContent==='21');
    assert.equal(await el('pack').inputValue(),'aw_reedbank');
    const demoText=await page.locator('pre').textContent();
    assert.match(demoText,/^format = 3/);
    for(let i=0;i<16;i++)assert(demoText.includes('floor[material:SOIL,depth:0,near:water,mask:'+i+'] = '+(8+i)+'\n'));
    assert(demoText.includes('grass[depth:0,season:winter] = 7'));
    const demoPng=Buffer.from(await page.evaluate(()=>Array.from(bytes)));
    const demoLocal=[['aw_reedbank/tiles.png',demoPng],['aw_reedbank/aw-ascii.txt',Buffer.from(demoText)]];
    verifyZip(await download('zip','aw_reedbank.zip'),demoLocal);
    await page.evaluate(()=>window.scrollTo(0,0));
    if(out)await page.screenshot({path:path.join(out,'reedbank.png'),fullPage:true});
    const scene=await el('scene').evaluate(c=>c.toDataURL());
    await el('batchSeason').selectOption('winter');
    assert.notEqual(scene,await el('scene').evaluate(c=>c.toDataURL()));
    assert.equal(demoText,await page.locator('pre').textContent());
    await page.locator('#workshop summary').click();
    await page.waitForFunction(()=>!document.getElementById('workshopZip').disabled);
    const info3=Buffer.from(await page.evaluate(()=>workshopInfo()));
    assert.match(info3.toString(),/ASCII 0\.8\+/);
    const preview3=Buffer.from(await el('cover').evaluate(canvas=>canvas.toDataURL().split(',')[1]),'base64');
    verifyZip(await download('workshopZip','aw_reedbank-workshop.zip'),[...demoLocal,['aw_reedbank/info.txt',info3],['aw_reedbank/preview.png',preview3]]);
    for(const width of [1280,820,390]){
      await page.setViewportSize({width,height:920});
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      assert(await el('rules').evaluate(el=>el.scrollWidth<=el.clientWidth));
      if(out)await page.screenshot({path:path.join(out,'reedbank'+width+'.png'),fullPage:true});
    }
    await page.setViewportSize({width:1320,height:940});
    const source=()=>page.locator('pre').textContent();
    const prefix='format=3\nid=mist\ntile=16\n';
    await reopen(demoText);
    assert.equal(await source(),demoText);
    for(const key of ['floor[season:fall]', 'floor[near:citizen]', 'floor[mask:16]', 'floor[mask:1,side:w]',
      'tree[edge:e,side:n]','wall[edge:r]','citizen[move:s,season:spring]','citizen[season:spring]',
      'water[move:n]','floor[side:e]\nfloor[near:floor,side:e]','item[move:idle]']){
      await reopen(prefix+key.replace('\n','=0\n')+'=0',false);
      assert.equal(await source(),demoText);
    }
    await reopen(demoText.replace('format = 3','format = 2'),false);
    assert.equal(await source(),demoText);
    await page.locator('[data-bit="1"]').click();
    await page.locator('[data-bit="2"]').click();
    assert.equal(await el('mask').inputValue(),'3');
    assert.equal(await el('index').inputValue(),'11');
    await page.locator('[data-bit="4"]').click();
    await page.locator('[data-bit="8"]').click();
    assert.equal(await el('mask').inputValue(),'15');
    assert.equal(await el('index').inputValue(),'23');
    await el('selector').selectOption('wall');
    const assign=async i=>{await el('index').fill(''+i);await el('assign').click()};
    await el('neighborMode').selectOption('edge');
    await el('edge').selectOption('w');
    await assign(1);
    await el('neighborMode').selectOption('side');
    await el('side').selectOption('n');
    await assign(2);
    await el('selector').selectOption('citizen');
    assert(await el('geometryBox').isHidden());
    for(const [i,d] of ['n','e','s','w','idle'].entries()){
      await el('move').selectOption(d);
      await assign(i);
      assert((await source()).includes('citizen[move:'+d+'] = '+i));
    }
    const richer=await source();
    assert.match(richer,/wall\[edge:w\] = 1\nwall\[side:n\] = 2/);
    await reopen(richer);
    assert.equal(await source(),richer);
    await page.locator('[data-key="citizen[move:w]"]').click();
    assert.equal(await el('move').inputValue(),'w');
    await el('selector').selectOption('tree');
    await el('openCraft').click();
    const pickBatch=id=>page.locator('[data-batch="'+id+'"]').click();
    await pickBatch('season');
    await el('first').fill('22');
    assert(await el('batchApply').isDisabled());
    await el('first').fill('4');
    await el('batchApply').click();
    assert.equal((await source()).split('tree[season:').length,5);
    assert.match(await source(),/tree\[season:winter\] = 7/);
    assert(await el('batchApply').isDisabled());
    await el('undoBatch').click();
    assert.equal(await source(),richer);
    await el('selector').selectOption('water');
    await pickBatch('join');
    await el('first').fill('8');
    await el('batchApply').click();
    assert.match(await source(),/water\[mask:15\] = 23/);
    await el('undoBatch').click();
    assert.equal(await source(),richer);
    await page.reload();
    await load(fixture);
    await el('sheet').waitFor({state:'visible'});
    await el('th').fill('8');
    await el('selector').selectOption('wall');
    await assign(1);
    await page.locator('#geometryBox summary').click();
    await el('openCraft').click();
    await el('second').fill('0');
    assert(await el('batchApply').isDisabled());
    await el('first').fill('0');
    await tile(0);await tile(1);
    assert.equal(await el('count').textContent(),'1');
    assert(await el('batchApply').isEnabled());
    const before=await source();
    await el('batchApply').click();
    await page.waitForFunction(()=>document.getElementById('count').textContent==='17');
    const sample=()=>page.evaluate(()=>{
      const target=canvasOf(geometry.w,geometry.h),ctx=target.getContext('2d',{willReadFrequently:true});
      const pixels=(i,x,y)=>{
        copyTile(ctx,i,0,0,geometry.w,geometry.h);
        return [...ctx.getImageData(x,y,1,1).data];
      };
      const a=pixels(0,8,4).join(),b=pixels(1,8,4).join();
      const sides=[[8,0],[15,4],[8,7],[0,4]];
      return Array.from({length:16},(_,i)=>sides.map(([x,y])=>{
        const id=pixels(i+2,x,y).join();return id===a?0:id===b?1:2;
      }));
    });
    const edges=await sample();
    for(const [m,entry] of edges.entries())assert.deepEqual(entry,[1,2,4,8].map(bit=>(bit&m)?0:1));
    assert.match(await source(),/wall = 1\nwall\[mask:0\] = 2/);
    await el('undoBatch').click();
    assert.equal(await source(),before);
    assert.deepEqual(Buffer.from(await page.evaluate(()=>Array.from(bytes))),fixture);
    await el('selector').selectOption('floor');
    await el('near').selectOption('water');
    await pickBatch('blend');
    await el('batchApply').click();
    await page.waitForFunction(()=>document.getElementById('count').textContent==='17');
    for(const [m,entry] of (await sample()).entries())assert.deepEqual(entry,[1,2,4,8].map(bit=>(bit&m)?1:0));
    const combined=await source();
    const generated=Buffer.from(await page.evaluate(()=>Array.from(bytes)));
    verifyZip(await download('zip','my_pack.zip'),[['my_pack/tiles.png',generated],['my_pack/aw-ascii.txt',Buffer.from(combined)]]);
    await page.reload();
    await load(generated);
    await el('reopen').waitFor();
    await page.waitForFunction(()=>!document.getElementById('reopen').disabled);
    await reopen(combined);
    assert.equal(await source(),combined);
    // Format 4. The reference sheet uses a multi-row atlas and multiple styles at once.
    await page.reload();
    await page.setViewportSize({width:1392,height:920});
    await el('millDemo').click();
    await page.waitForFunction(()=>document.getElementById('count').textContent==='51');
    const forge=await source();
    assert.match(forge,/^format = 4/);
    assert.match(forge,/building\.Workshop\[size:3x3\] = 4/);
    assert.match(forge,/floor\[repeat:2x2\] = 2/);
    for(let i=0;i<47;i++)assert(forge.includes('wall[near:water,blob:'+i+',plane:1,alpha:190] = '+(24+i)+'\n'));
    const forgePng=Buffer.from(await page.evaluate(()=>Array.from(bytes)));
    const forgeFiles=[['aw_embermill/tiles.png',forgePng],['aw_embermill/aw-ascii.txt',Buffer.from(forge)]];
    assert(await el('facade').isVisible());
    assert.equal(await el('facade').evaluate(c=>c.width),48);
    await page.evaluate(()=>window.scrollTo(0,0));
    if(out)await page.screenshot({path:path.join(out,'embermill.png'),fullPage:true});
    verifyZip(await download('zip','aw_embermill.zip'),forgeFiles);
    await page.locator('#workshop summary').click();
    await page.waitForFunction(()=>!document.getElementById('workshopZip').disabled);
    const info4=Buffer.from(await page.evaluate(()=>workshopInfo()));
    assert.match(info4.toString(),/ASCII 0\.9\+/);
    const preview4=Buffer.from(await el('cover').evaluate(canvas=>canvas.toDataURL().split(',')[1]),'base64');
    verifyZip(await download('workshopZip','aw_embermill-workshop.zip'),[...forgeFiles,['aw_embermill/info.txt',info4],['aw_embermill/preview.png',preview4]]);
    for (const width of [820,390]) {
      await page.setViewportSize({width,height:920});
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      assert(await el('rules').evaluate(el=>el.scrollWidth<=el.clientWidth));
      if(out)await page.screenshot({path:path.join(out,'embermill'+width+'.png'),fullPage:true});
    }
    await page.setViewportSize({width:1392,height:920});
    const shapes=await page.evaluate(()=>{
      const report=[];
      for(const k of ['blob','mask8']) for(const near of [false,true]){
        const unique=new Set();
        makeEdges(16,16,0,1,near,(i,c)=>unique.add(c.toDataURL()),img,geometry,k);
        report.push(unique.size);
      }
      return report;
    });
    assert.deepEqual(shapes,[47,47,256,256]);
    await reopen(forge);
    assert.equal(await source(),forge);
    await reopen(forge.replace('format = 4','format = 3'),false);
    assert.equal(await source(),forge);
    const prefix4='format=4\nid=mist\ntile=16\n';
    for(const row of ['building.any=0','building.Stockpile[size:3x3]=0','building.Civzone[size:1x1]=1','building.Workshop[size:3x3]=6','building.any[size:3x3]=56',
        'building.any[size:0x1]=1','building.Bed[size:1x1]=1|2','floor[repeat:2x2]=1,2@2',
        'floor[repeat:33x1]=0','wall[mask8:256]=7','wall[blob:47]=0','wall[inner:n]=0',
        'floor[outer:se,side:s]=1','floor[plane:4]=0','floor[alpha:0]=0','floor[alpha:256]=1',
        'floor[alpha:9]=0\nfloor[alpha:3]=1','layer=32767\nwall[plane:1]=0']){
      await reopen(prefix4+row,false);
      assert.equal(await source(),forge,row);
    }
    const bit=n=>page.locator('[data-bit="'+n+'"]');
    assert(await bit(16).isDisabled());
    await bit(1).click();await bit(2).click();
    assert.equal(await el('blob').inputValue(),'3');
    await bit(16).click();assert.equal(await el('blob').inputValue(),'16');
    assert.equal(await el('index').inputValue(),'40');
    await bit(2).click();assert.equal(await el('blob').inputValue(),'1');
    await el('inspectFacade').click();
    assert.equal(await el('token').inputValue(),'Workshop');
    assert(await el('wholePreview').isVisible());
    assert.equal(await el('wholePreview').evaluate(c=>c.toDataURL()),await el('facade').evaluate(c=>c.toDataURL()));
    assert(await el('modes').isVisible());
    assert(await page.locator('[data-mode="variant"]').isHidden());
    await assign(6);assert(await el('error').isVisible());
    assert.equal(await source(),forge);
    await el('selector').selectOption('soil');
    await el('plane').selectOption('2');
    await el('alpha').fill('144');
    await el('neighborMode').selectOption('mask8');
    await bit(128).click();
    await assign(11);
    assert.match(await source(),/soil\[mask8:128,plane:2,alpha:144\] = 11/);
    for (const k of ['inner','outer']) {
      await el('neighborMode').selectOption(k);
      await el(k).selectOption('sw');
      await assign(8);
      assert((await source()).includes('soil['+k+':sw,plane:2,alpha:144] = 8'));
    }
    await el('selector').selectOption('stone');
    await el('extent').selectOption('repeat');
    await el('areaX').fill('2');await el('areaY').fill('3');
    await assign(4);
    assert.match(await source(),/stone\[repeat:2x3\] = 4/);
    await el('whole').click();
    assert.match(await el('error').textContent(),/已有绑定/);
    const mixed=await source();
    await reopen(mixed);
    assert.equal(await source(),mixed);
    await page.reload();
    await page.locator('#sliceBox summary').click();
    await el('layoutType').selectOption('8x6');
    const template=await download('template','aw-template-8x6.zip');
    // Templates always have a separate, entirely transparent working canvas.
    const entries=[];
    let pos=0;
    while(template.readUInt32LE(pos)===0x04034b50){
      const len=template.readUInt16LE(pos+26),n=template.readUInt32LE(pos+18);
      const p=pos+30+len;
      entries.push([template.toString('utf8',pos+30,p),template.subarray(p,p+n)]);
      pos=p+n;
    }
    verifyZip(template,entries);
    assert.deepEqual(entries.map(e=>e[0]),['tiles.png','grid.png','guide.png']);
    assert.equal(entries[0][1].readUInt32BE(16),128);
    assert.equal(entries[0][1].readUInt32BE(20),96);
    const inks=await page.evaluate(async buffers=>{
      const out=[];
      for(const png of buffers){
        const image=await createImageBitmap(new Blob([new Uint8Array(png)],{type:'image/png'}));
        const m=canvasOf(image.width,image.height).getContext('2d');
        m.drawImage(image,0,0);
        out.push(m.getImageData(0,0,image.width,image.height).data.some((v,i)=>i%4===3&&v>0));
      }
      return out;
    },entries.map(e=>[...e[1]]));
    assert.deepEqual(inks,[false,true,true]);
    const spaced=await page.evaluate(()=>{
      const c=canvasOf(72,32),p=c.getContext('2d');
      for(let i=0;i<6;i++)p.fillRect(i%3*24+2,Math.floor(i/3)*16+1,20,14);
      return c.toDataURL().split(',')[1];
    });
    await load(Buffer.from(spaced,'base64'));
    await el('suggest').click();
    assert.equal(await el('cutsX').inputValue(),'3');
    assert.equal(await el('cutsY').inputValue(),'2');
    assert.equal(await el('tw').inputValue(),'16');
    await el('slice').click();
    assert.equal(await el('tw').inputValue(),'24');
    await load(forgePng);
    await page.waitForFunction(()=>!document.getElementById('slice').disabled);
    await el('cutsX').fill('7');
    await el('slice').click();
    assert.match(await el('sliceMessage').textContent(),/整数/);
    await el('cutsX').fill('8');await el('cutsY').fill('9');
    await el('slice').click();
    assert.match(await el('sliceMessage').textContent(),/16 × 16/);
    await el('selector').selectOption('building.');
    await el('areaX').fill('4');await el('areaY').fill('3');
    await el('whole').click();
    assert.match(await source(),/tile = 32x48\n\nbuilding\.Workshop\[size:4x3\] = 0/);
    assert.deepEqual(Buffer.from(await page.evaluate(()=>Array.from(bytes))),forgePng);
    await page.reload();
    await load(fixture);
    await el('sheet').waitFor({state:'visible'});
    await el('th').fill('8');
    await el('selector').selectOption('wall');
    await page.locator('#geometryBox summary').click();
    await el('openCraft').click();
    for(const [key,n] of [['blob',47],['mask8',256]]){
      await pickBatch('blend');
      await el('topology').selectOption(key);
      await el('batchApply').click();
      await page.waitForFunction(n=>document.getElementById('count').textContent===String(n),n);
      assert.match(await source(),/^format = 4/);
      assert((await source()).includes('wall['+key+':'+(n-1)+'] = '+(n+1)+'\n'));
      await el('undoBatch').click();
      assert.deepEqual(Buffer.from(await page.evaluate(()=>Array.from(bytes))),fixture);
    }
    assert.deepEqual(errors,[]);
    // Format 5. Export both local and distribution archives then restore the
    // configuration without altering the source pixels or losing conditions.
    await page.reload();
    await page.setViewportSize({width:1392,height:920});
    await el('forgeDemo').click();
    await page.waitForFunction(()=>document.getElementById('count').textContent==='8');
    const yard=await source();
    assert.match(yard,/^format = 5\nid = aw_forgeyard/);
    assert.match(yard,/building\.Workshop\[size:3x3,subtype:Carpenters,state:working\] = 0,3,6,9@8/);
    assert.match(yard,/water\[repeat:2x2\] = 74,76,78,80@10/);
    assert.equal(await el('subtype').inputValue(),'Carpenters');
    assert.equal(await el('state').inputValue(),'working');
    assert.equal(await page.locator('#film canvas').count(),4);
    assert.equal(await page.evaluate(()=>new Set([...document.querySelectorAll('#film canvas')].map(c=>c.toDataURL())).size),4);
    await page.waitForFunction(()=>document.querySelectorAll('#overlay .mark.current').length===4);
    const yardPng=Buffer.from(await page.evaluate(()=>Array.from(bytes)));
    assert.equal(yardPng.readUInt32BE(16),192);
    assert.equal(yardPng.readUInt32BE(20),128);
    const yardFiles=[['aw_forgeyard/tiles.png',yardPng],['aw_forgeyard/aw-ascii.txt',Buffer.from(yard)]];
    await page.evaluate(()=>window.scrollTo(0,0));
    if(out)await page.screenshot({path:path.join(out,'forgeyard.png'),fullPage:true});
    verifyZip(await download('zip','aw_forgeyard.zip'),yardFiles);
    await page.locator('#workshop summary').click();
    await page.waitForFunction(()=>!document.getElementById('workshopZip').disabled);
    const info5=Buffer.from(await page.evaluate(()=>workshopInfo()));
    assert.match(info5.toString(),/ASCII 0\.10\+/);
    const preview5=Buffer.from(await el('cover').evaluate(canvas=>canvas.toDataURL().split(',')[1]),'base64');
    verifyZip(await download('workshopZip','aw_forgeyard-workshop.zip'),[...yardFiles,['aw_forgeyard/info.txt',info5],['aw_forgeyard/preview.png',preview5]]);
    for(const width of [1280,820,390]){
      await page.setViewportSize({width,height:920});
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      assert(await el('rules').evaluate(el=>el.scrollWidth<=el.clientWidth));
      if(out)await page.screenshot({path:path.join(out,'forgeyard'+width+'.png'),fullPage:true});
    }
    await page.setViewportSize({width:1392,height:920});
    await reopen(yard.replace('size:3x3,subtype:Carpenters,state:working','state:working,subtype:Carpenters,size:3x3'));
    assert.equal(await source(),yard);
    const limit=await page.evaluate(()=>{
      const oversized=new Map();
      for(let i=0;i<17;i++)oversized.set('building.Workshop[size:32x32,stage:'+i+']',
        {kind:'animation',speed:8,frames:Array(64).fill(0)});
      try{config(formData(),oversized,{w:1,h:1,count:1024,cols:32,rows:32})}catch(e){return e.message}
    });
    assert.match(limit,/动画占用/);
    await reopen(yard.replace('format = 5','format = 4'),false);
    const prefix5='format=5\nid=mist\ntile=16\n';
    for (const row of ['building.Workshop[size:3x3]=0,10@8','water[repeat:2x2]=0,84@8',
        'building.Workshop[size:3x3]=0|3','building.Workshop[size:3x3,stage:planned,state:working]=0',
        'building.Workshop[size:3x3,stage:01]=0','building.Workshop[size:3x3,stage:65536]=0',
        'building.Workshop[size:3x3,state:busy]=0','building.Workshop[size:3x3,stage:idle]=0',
        'building.Workshop[size:3x3,material:stone]=0','building.Workshop[size:3x3,material:PLANT.OAK.WOOD]=0\nbuilding.Workshop[size:3x3,material:PLANT_MAT.OAK.WOOD]=3',
        'building.Bed[size:3x3,subtype:Carpenters]=0','building.any[stage:planned]=0','building.Workshop[size:3x3,subtype:Custom.]=0',
        'building.Workshop[size:3x3,alpha:128]=0','building.Workshop[size:3x3,size:3x3]=0','floor[subtype:Still]=0']){
      await reopen(prefix5+row,false);
      assert.equal(await source(),yard,row);
    }
    await el('buildingType').selectOption('Furnace');
    await el('subtype').selectOption('Smelter');
    await el('stage').selectOption('building');
    assert(await el('state').isDisabled());
    assert.equal(await el('state').inputValue(),'');
    await el('buildMat').selectOption('STONE');
    await mode('single');
    await assign(39);
    assert.match(await source(),/building\.Furnace\[size:3x3,subtype:Smelter,stage:building,material:STONE\] = 39/);
    await el('subtype').selectOption('_other');
    await el('subtypeCode').fill('Custom.MY_KILN');
    await el('stage').selectOption('_other');
    await el('stageNo').fill('2');
    await el('buildMat').selectOption('_other');
    await el('matCode').fill('INORGANIC.LIMESTONE');
    await assign(42);
    const modified=await source();
    assert.match(modified,/building\.Furnace\[size:3x3,subtype:Custom\.MY_KILN,stage:2,material:INORGANIC\.LIMESTONE\] = 42/);
    await reopen(modified);
    assert.equal(await source(),modified);
    await page.locator('[data-key*="MY_KILN"]').click();
    assert.equal(await el('stageNo').inputValue(),'2');
    assert.equal(await el('subtypeCode').inputValue(),'Custom.MY_KILN');
    assert.equal(await el('matCode').inputValue(),'INORGANIC.LIMESTONE');
    await el('matCode').fill('STONE,state:idle');
    await assign(42);assert(await el('error').isVisible());
    assert.equal(await source(),modified);
    for(const horizontal of [true,false]){
      await page.reload();
      const strip=await page.evaluate(async ({png,horizontal})=>{
        const img=await createImageBitmap(new Blob([new Uint8Array(png)],{type:'image/png'}));
        const c=canvasOf(horizontal?192:48,horizontal?48:192),ctx=c.getContext('2d');
        for(let i=0;i<4;i++)ctx.drawImage(img,i*48,0,48,48,horizontal?i*48:0,horizontal?0:i*48,48,48);
        return c.toDataURL().split(',')[1];
      },{png:[...yardPng],horizontal});
      await load(Buffer.from(strip,'base64'));
      await el('sheet').waitFor({state:'visible'});
      await el('selector').selectOption('building.');
      await el('subtype').selectOption('Carpenters');
      await el('state').selectOption('working');
      await mode('animation');
      await el('stripAxis').selectOption(horizontal?'row':'column');
      await el('whole').click();
      const made=await source();
      assert(made.includes('building.Workshop[size:3x3,subtype:Carpenters,state:working] = '+(horizontal?'0,3,6,9':'0,9,18,27')+'@8'));
      assert.equal(await page.locator('#film canvas').count(),4);
      await el('stripCount').fill('3');await el('whole').click();
      assert(await el('error').isVisible());
      assert.equal(await source(),made);
      if(horizontal){
        await page.locator('#sliceBox summary').click();
        await el('layoutType').selectOption('12x3');
        await download('template','aw-template-12x3.zip');
        await el('selector').selectOption('water');
        await page.locator('#surface summary').click();
        await el('extent').selectOption('repeat');
        await mode('animation');
        await el('stripCount').fill('4');
        await el('whole').click();
        assert.match(await source(),/water\[repeat:3x3\] = 0,3,6,9@8/);
        const double=await source();
        await reopen(double);
        assert.equal(await source(),double);
      }
    }
    assert.deepEqual(errors,[]);
    console.log('PASS offline artist tool | formats 1-5, reopen + rollback, 16/47/256 masks, corners, alpha planes, building subtypes/stages/work/material, animated rectangles, strip slicing in both axes, transparent templates, workshop, ZIP CRC32, undo, 1392/1280/820/390px');
  } finally { await browser.close(); }
})().catch(e=>{console.error(e);process.exitCode=1;});
