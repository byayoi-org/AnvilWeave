// Offline room layout and pack tests, independent of native screen captures.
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
    p.setDefaultTimeout(6100);
    const errors=[];
    p.on('pageerror',e=>{errors.push(e.stack);console.error(e.stack.slice(0,700))});
    p.on('console',m=>{if(m.type()==='error'){errors.push(m.text());console.error(m.text().slice(0,240))}});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('network '+r.url())});
    const save=async id=>{
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#'+id)]);
      return fs.readFileSync(await download.path());
    };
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
    const url=pathToFileURL(path.resolve(__dirname,'../artist-tool.html')).href+'#roomMaker';
    const open=async()=>{
      await p.goto(url);
      await p.reload();
      await p.waitForFunction(()=>$('roomMaker').open&&$('rmTile').options.length===96&&$('rmHover').textContent);
    };
    await open();
    if(out)await p.locator('#roomMaker').screenshot({path:path.join(out,'fx-rooms.png')});
    const ordinary=await save('rmZip'),workshop=await save('rmWorkshop'),sheet=await save('rmSheet');
    const manifest0=await p.evaluate(()=>roomText('aw_rooms'));
    const image=await save('rmSnap');
    assert.equal(manifest0.trim().split('\n').filter(k=>k.startsWith('rooms[')).length,95);
    assert.match(manifest0,/rooms\[kind:work,state:working\] = 77,78@4/);
    assert.equal(sheet.readUInt32BE(16),128);
    assert.equal(sheet.readUInt32BE(20),72);
    for(const zip of [ordinary,workshop]){
      const contents=zipFiles(zip);
      assert.deepEqual(contents.get('aw_rooms/tiles.png'),sheet);
      assert.equal(contents.get('aw_rooms/aw-ascii.txt').toString('utf8'),manifest0);
      assert.equal(contents.size,zip===ordinary?2:4);
    }
    const full=zipFiles(workshop);
    assert.match(full.get('aw_rooms/info.txt').toString('utf8'),/AW Classic ASCII 0\.32\+/);
    if(out){
      for(const [filename,data] of [
        ['aw_rooms.zip',ordinary],['aw_rooms-workshop.zip',workshop],['aw_rooms-cover.png',full.get('aw_rooms/preview.png')],
        ['fx-rooms-scene.png',image]
      ]){
        const target=path.join(out,filename);
        if(!fs.existsSync(target)||!fs.readFileSync(target).equals(data))fs.writeFileSync(target,data);
      }

    }
    await p.check('#rmShutters');
    assert.equal(await p.inputValue('#rmId'),'aw_shutters');
    const curtains=await save('rmZip'),curtainWork=await save('rmWorkshop');
    const animated=zipFiles(curtains);
    const curtainText=animated.get('aw_shutters/aw-ascii.txt').toString();
    assert.equal(curtainText,manifest0.replace('aw_rooms','aw_shutters')
      .replace('rooms[kind:base,type:WindowGlass] = 24','building.WindowGlass[size:1x1] = 24,96,97,96@20')
      .replace('rooms[kind:base,type:WindowGem] = 25','building.WindowGem[size:1x1] = 25,98,99,98@20'));
    assert.equal(animated.get('aw_shutters/tiles.png').readUInt32BE(20),84);
    assert.deepEqual(animated.get('aw_shutters/tiles.png'),zipFiles(curtainWork).get('aw_shutters/tiles.png'));
    if(out){
      for(const [filename,data] of [['aw_shutters.zip',curtains],['aw_shutters-workshop.zip',curtainWork],['aw_shutters-cover.png',zipFiles(curtainWork).get('aw_shutters/preview.png')]]){
        const target=path.join(out,filename);
        if(!fs.existsSync(target)||!fs.readFileSync(target).equals(data))fs.writeFileSync(target,data);
      }
    }
    await p.uncheck('#rmShutters');
    assert.equal(await p.inputValue('#rmId'),'aw_rooms');
    assert.deepEqual(await save('rmZip'),ordinary);

    const input=(name,buffer,mimeType='application/zip')=>({name,buffer,mimeType});
    const px=async (x,y)=>p.evaluate(([x,y])=>{
      const g=$('rmMap').getContext('2d');
      return [...g.getImageData(x*32,y*48,32,48).data].join(',');
    },[x,y]);
    const cursor=async(x,y,button='left')=>{
      await p.locator('#rmMap').scrollIntoViewIfNeeded();
      const b=await p.locator('#rmMap').boundingBox();
      await p.mouse.click(b.x+b.width*(x+.5)/19,b.y+b.height*(y+.5)/10,{button});
    };
    const brush=n=>p.click('#rmBrush button[value="'+n+'"]');
    const slot=()=>p.inputValue('#rmTile');
    const set=(id,value)=>p.selectOption('#rm'+id,String(value));
    const canvas=()=>p.evaluate(()=>$('rmMap').toDataURL());
    const scene=await canvas();
    await p.check('#rmShutters');
    const glass=[],gem=[];
    for(let i=0;i<4;i++){
      await set('Phase',i);
      glass.push(await px(3,0));gem.push(await px(7,0));
      if(i===2&&out)await p.locator('#roomMaker').screenshot({path:path.join(out,'fx-rooms-shutters.png')});
    }
    for(const phases of [glass,gem]){
      assert.equal(new Set(phases).size,3);
      assert.equal(phases[1],phases[3]);
    }
    await p.click('#rmPlay');
    await p.waitForFunction(()=>$('rmPhase').value==='0');
    await p.click('#rmPlay');
    assert.equal(await px(3,0),glass[0]);
    assert.equal(await px(7,0),gem[0]);
    await set('Phase',2);
    const layout=await save('rmSave');
    await p.uncheck('#rmShutters');
    await p.setInputFiles('#rmJson',input('shutters.json',layout,'application/json'));
    await p.waitForFunction(()=>!$('rmSave').disabled);
    assert.equal(await p.inputValue('#rmPhase'),'2');
    assert.equal(await px(3,0),glass[2]);
    assert.equal(await px(7,0),gem[2]);
    const legacy=JSON.parse(layout.toString());
    delete legacy.shutters;delete legacy.phase;legacy.id='aw_rooms';
    await p.setInputFiles('#rmJson',input('static.json',Buffer.from(JSON.stringify(legacy)),'application/json'));
    await p.waitForFunction(()=>!$('rmSave').disabled);
    assert.equal(await p.isChecked('#rmShutters'),false);
    assert.equal(await px(7,0),gem[0]);
    await open();
    const checkChange=async(id,value,x,y)=>{
      const old=await px(x,y);await set(id,value);
      assert.notEqual(await px(x,y),old,id+' did not repaint');
    };
    await checkChange('Room',9,9,7);
    await checkChange('Gate',60,9,9);
    await checkChange('Finish',66,3,1);
    await checkChange('Work',75,11,2);
    await checkChange('Input',81,11,2);
    await checkChange('Output',86,11,2);
    for(const id of ['Light','Shadow']){
      const old=await canvas();await p.click('#rm'+id);assert.notEqual(await canvas(),old);
    }
    await set('Preset','lab');
    const first=await px(3,2);
    await p.click('#rmPlay');
    await p.waitForFunction(old=>{
      const pixels=$('rmMap').getContext('2d').getImageData(96,96,32,48).data;
      return [...pixels].join(',')!==old;
    },first);
    await p.click('#rmPlay');
    const stopped=await canvas();await p.waitForTimeout(480);assert.equal(await canvas(),stopped);
    await set('Preset','bed');
    if(out)await p.locator('#roomMaker').screenshot({path:path.join(out,'fx-rooms-bedroom.png')});
    await brush(-4);await cursor(3,2);assert.equal(await slot(),'56');
    await set('Preset','empty');
    await brush(14);await cursor(4,3);assert.equal(await slot(),'36');
    await cursor(5,3);assert.equal(await slot(),'44');
    await brush(-4);await cursor(4,3);assert.equal(await slot(),'38');
    await brush(12);await cursor(3,3);assert.equal(await slot(),'53');
    await brush(14);await cursor(2,3);
    await brush(-4);await cursor(3,3);assert.equal(await slot(),'12');
    await cursor(4,3,'right');assert.equal(await p.getAttribute('#rmBrush button[value="14"]','aria-pressed'),'true');
    await brush(-1);await cursor(2,3);
    await brush(-4);await cursor(3,3);assert.equal(await slot(),'53');
    await brush(13);await p.focus('#rmMap');await p.keyboard.press('ArrowDown');await p.keyboard.press('Enter');
    await brush(15);await cursor(4,4);
    await brush(-4);await cursor(3,4);assert.equal(await slot(),'57');
    const initial=JSON.parse((await save('rmSave')).toString());
    assert.equal(initial.cells[4*19+3],13);
    await p.click('#rmUndo');
    await brush(-4);await cursor(3,4);assert.equal(await slot(),'13');
    await p.click('#rmGrid');await p.click('#rmGrid');
    await brush(18);await cursor(10,5);await p.mouse.move(0,0);
    const lit=await px(12,5);await brush(-2);await cursor(11,5);await p.mouse.move(0,0);
    assert.notEqual(await px(12,5),lit);
    await p.click('#rmUndo');assert.equal(await px(12,5),lit);
    await set('Preset','hall');
    await p.mouse.move(0,0);assert.equal(await canvas(),scene);
    const png=async color=>Buffer.from(await p.evaluate(color=>{
      const c=canvasOf(8,12),g=c.getContext('2d');g.fillStyle=color;g.fillRect(0,0,8,12);
      return c.toDataURL().split(',')[1];
    },color),'base64');
    const swap=async(file)=>{
      await p.setInputFiles('#rmFile',file);
      await p.waitForFunction(()=>!$('rmSave').disabled);
    };
    await p.check('#rmShutters');await p.check('#rmOwn');await set('Tile',24);
    await swap(input('glass.png',await png('#1cddff'),'image/png'));
    const oneWindow=await save('rmWorkshop');
    const single=zipFiles(oneWindow).get('aw_shutters/aw-ascii.txt').toString();
    assert.equal(single,'format = 10\nid = aw_shutters\nname = Rooms\ntile = 8x12\n\nbuilding.WindowGlass[size:1x1] = 0,1,2,1@20\n');
    await open();
    for(const [pack,expected] of [[oneWindow,single],[curtains,curtainText],[curtainWork,curtainText]]){
      await p.setInputFiles('#roomArchive',input('shutters.zip',pack));
      await p.waitForFunction(()=>manifest?.id==='aw_shutters');
      assert.equal(await p.evaluate(()=>manifest.text),expected);
      await open();
    }
    await set('Tile',19);
    const original=await px(3,1);
    await swap(input('blank.png',await png('#0000'),'image/png'));
    assert.match(await p.textContent('#roomInfo'),/透明/);
    assert.equal(await px(3,1),original);
    await swap(input('shelf.png',await png('#42f5de'),'image/png'));
    assert.notEqual(await px(3,1),original);
    await p.fill('#rmId','aw_study');
    const changed=await save('rmSheet');
    assert.notDeepEqual(changed,sheet);
    const custom=zipFiles(await save('rmWorkshop'));
    assert.deepEqual(custom.get('aw_study/tiles.png'),changed);
    assert.equal(custom.get('aw_study/aw-ascii.txt').toString(),manifest0.replace('aw_rooms','aw_study'));
    const json=await save('rmSave');
    await p.click('#rmRestore');assert.deepEqual(await save('rmSheet'),sheet);
    const restore=async data=>{
      await p.setInputFiles('#rmJson',input('room.json',data,'application/json'));
      await p.waitForFunction(()=>!$('rmSave').disabled);
    };
    await open();await restore(json);
    assert.equal(await slot(),'19');
    assert.equal(await p.inputValue('#rmId'),'aw_study');
    assert.deepEqual(await save('rmSheet'),changed);
    const damaged=JSON.parse(json.toString());damaged.cells[3]=1000;
    await restore(Buffer.from(JSON.stringify(damaged)));
    assert.match(await p.textContent('#roomInfo'),/已保留/);
    assert.deepEqual(await save('rmSheet'),changed);
    assert.equal(await p.textContent('#rmCount'),'1');
    await p.check('#rmOwn');
    const one=zipFiles(await save('rmWorkshop'));
    assert.equal(one.get('aw_study/tiles.png').readUInt32BE(16),8);
    assert.equal(one.get('aw_study/aw-ascii.txt').toString(),'format = 10\nid = aw_study\nname = Rooms\ntile = 8x12\n\nrooms[kind:base,type:Bookcase] = 0\n');
    await set('Tile',77);await swap(input('work1.png',await png('#dd2700'),'image/png'));
    const working=async()=>zipFiles(await save('rmZip')).get('aw_study/aw-ascii.txt').toString();
    assert.match(await working(),/state:working\] = 1\n$/);
    await set('Tile',78);await swap(input('work2.png',await png('#fdd900'),'image/png'));
    assert.match(await working(),/state:working\] = 1,2@4\n$/);
    await restore(json);
    assert.equal(await p.isChecked('#rmOwn'),false);
    await p.click('#rmUse');await p.waitForFunction(()=>manifest?.id==='aw_study');
    assert.equal(await p.evaluate(()=>manifest.text),manifest0.replace('aw_rooms','aw_study'));
    for(const pack of [ordinary,workshop]){
      await open();await p.setInputFiles('#roomArchive',input('rooms.zip',pack));
      await p.waitForFunction(()=>manifest?.id==='aw_rooms');
      assert.equal(await p.evaluate(()=>manifest.text),manifest0);
    }
    const text='rooms[kind:zone,type:Bedroom]';
    for(const bad of ['zone,type:Bar','finish,material:wood,tier:3','lamp,type:Still','glow,tier:4','shade,tier:02',
      'input,group:drink','output,group:wood','join,type:Table,mask:16','join,type:Chair,mask:00','gate,type:WindowGlass,state:open',
      'facing,type:Chair,dir:NE','base,type:Chair,alpha:256','work,state:working,state:working','station,type:missing']){
      await assert.rejects(p.evaluate(t=>restoreProject(t),manifest0.replace(text,'rooms[kind:'+bad+']')),bad);
    }
    for(const invalid of [manifest0.replace('format = 10','format = 9'),manifest0.replace(' = 0\n',' = 0,1@3\n'),
      manifest0.replace(' = 77,78@4',' = 77|78'),manifest0+'rooms[type:Bedroom,alpha:99,kind:zone] = 2\n']){
      await assert.rejects(p.evaluate(t=>restoreProject(t),invalid));
    }
    assert.equal(await p.evaluate(()=>manifest.text),manifest0);
    await p.evaluate(k=>selectRule(k),text);await p.fill('#index','55');await p.click('#brookApply');
    assert.ok(await p.evaluate(k=>manifest.text.includes(k+' = 55'),text));
    await p.click('#brookUndo');assert.equal(await p.evaluate(()=>manifest.text),manifest0);
    await p.evaluate(()=>selectRule('rooms[kind:work,state:working]'));
    assert.equal(await p.isVisible('[data-mode=animation]'),true);
    await open();await p.click('#packDoctor summary');
    const check=async files=>{
      await p.setInputFiles('#checkFiles',files);
      await p.waitForFunction(()=>!$('checkExport').disabled);
      return p.textContent('#checkSummary');
    };
    for(const pack of [ordinary,workshop,oneWindow,curtains,curtainWork])assert.match(await check([input('rooms.zip',pack)]),/通过 1 · 提醒 0 · 待修复 0/);
    assert.match(await check([input('rooms.zip',ordinary),input('shutters.zip',curtains)]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString(),/窗扇与房间静态窗/);
    const interior=await p.evaluate(async()=>[...new Uint8Array(await(await goodsBundle({sheet:interiorAtlas(),id:'aw_interiors',keys:interiorKeys,title:'Interiors'},false)).arrayBuffer())]);
    assert.match(await check([input('rooms.zip',ordinary),input('interiors.zip',Buffer.from(interior))]),/通过 0 · 提醒 2 · 待修复 0/);
    assert.match((await save('checkExport')).toString(),/陈设与房间/);
    await p.setViewportSize({width:375,height:900});await open();
    assert.ok(await p.evaluate(()=>$('roomMaker').scrollWidth<=$('roomMaker').clientWidth+1));
    assert.ok(!errors.length,errors[0]);
    console.log('PASS rooms 95 rules and 96 cells, optional two-window four-phase decorative loop, single custom sheet and animated pair, layout, poses, adjacency, lighting, production, animated workshop, room imports and ZIP round trips');
  }finally{await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,1300));process.exitCode=1});
