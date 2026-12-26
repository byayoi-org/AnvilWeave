// Offline browser integration. Run node tests/preview-test.cjs with Playwright and Edge installed.
const assert=require('node:assert/strict');
const {chromium}=require('playwright');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const doc=path.resolve(__dirname,process.argv[2]||'../artist-tool.html');
const out=process.env.AW_TEST_OUTPUT;
(async()=>{
  const browser=await chromium.launch({headless:true,channel:'msedge',args:['--disable-background-networking','--mute-audio']});
  try{
    const ctx=await browser.newContext({offline:true,viewport:{width:1392,height:980},reducedMotion:'reduce'});
    const page=await ctx.newPage(),errors=[];
    page.setDefaultTimeout(5000);
    page.on('pageerror',e=>errors.push(e.message));
    page.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('External request')});
    const el=id=>page.locator('#'+id);
    const shot=async name=>{if(out)await el('simPanel').screenshot({path:path.join(out,name+'.png')})};
    const scene=async demo=>{
      await page.goto(pathToFileURL(doc).href);
      assert(await el('simPanel').isHidden());
      await el(demo).click();
      await page.waitForSelector('#simPanel:not([hidden])');
      assert.equal(await el('simPlay').getAttribute('aria-pressed'),'false');
    };
    const set=(id,value)=>el(id).selectOption(value);
    const index=async n=>assert.equal(await el('simStatus').getAttribute('data-index'),String(n));
    const tile=async(x,y)=>{
      const {width:w,height:h}=await el('simMap').boundingBox();
      await el('simMap').click({position:{x:(x+.5)*w/13,y:(y+.5)*h/7}});
    };
    const restore=text=>page.evaluate(text=>restoreProject('format = 5\nid = test_map\ntile = 16\n'+text),text);
    await scene('forgeDemo');
    const before=await page.evaluate(()=>manifest.text);
    await shot('simulation');
    // Independent composites for all 9 cells of the workshop on a 2x2 floor,
    // plus a 2x2 water region. No screenshot scaling or CSS sampling.
    const pixels=async(top,water)=>{
      const result=await page.evaluate(([top,water])=>{
        const map=$('simMap'),w=map.width/13,h=map.height/7;
        const target=canvasOf(w,h).getContext('2d',{willReadFrequently:true});
        const raw=map.getContext('2d'),bad=[];
        const compare=(x,y,base,over)=>{
          target.clearRect(0,0,w,h);
          copyTile(target,base,0,0,w,h);
          if(over!=null)copyTile(target,over,0,0,w,h);
          const expected=target.getImageData(0,0,w,h).data;
          const actual=raw.getImageData(x*w,y*h,w,h).data;
          if(expected.some((v,i)=>v!==actual[i]))bad.push([x,y]);
        };
        for(let y=2;y<=4;y++)for(let x=4;x<=6;x++)
          compare(x,y,72+x%2+12*(y%2),top+(x-4)+12*(y-2));
        for(let y=2;y<=3;y++)for(let x=7;x<=8;x++)compare(x,y,water+x%2+12*(y%2));
        return bad;
      },[top,water]);
      assert.deepEqual(result,[]);
    };
    for(const [n,water] of [[0,74],[3,74],[6,76],[9,78],[0,80]]){
      await index(n);await pixels(n,water);await el('simStep').click();
    }
    await set('simStage','planned');await index(36);assert(await el('simState').isDisabled());
    await set('simStage','building');await index(39);await shot('simulation-construction');
    await set('simStage','complete');await index(0);
    await set('simState','idle');await index(45);
    await set('simState','queued');await index(45);
    await set('simMaterial','WOOD');await index(42);
    await set('simMaterial','PLANT.OAK.WOOD');await index(42);
    await set('simState','working');await index(0);
    await set('simSite','Workshop//3x3');await index(42);
    await page.locator('#rules .use[data-key*="stage:planned"]').click();await index(36);
    await page.locator('#rules .use[data-key*="state:working"]').click();await index(0);
    await el('simReset').click();await index(0);
    await el('simPlay').click();
    await page.waitForFunction(()=>$('simStatus').dataset.index!=='0');
    await el('simPlay').click();
    const frozen=await el('simStatus').getAttribute('data-index');
    await page.waitForTimeout(240);await index(frozen);
    await el('simReset').click();await tile(5,3);await index(13);
    await el('simStep').click();await index(16);
    await set('simBrush','wall');await tile(0,0);await index(82);
    await el('simGrid').click();await el('simReset').click();
    assert(!(await el('simGrid').isChecked()));
    assert.equal(await page.evaluate(()=>manifest.text),before);
    for(const width of [960,820,390]){
      await page.setViewportSize({width,height:900});
      assert(await page.evaluate(()=>['simPanel','simBuilding','simStatus','simViewport'].every(id=>$(id).scrollWidth<=$(id).clientWidth)));
      if(width===390)await shot('simulation-narrow');
    }
    await restore('building.any[size:3x3,stage:any] = 9\nbuilding.Workshop[size:3x3,stage:2] = 3\nbuilding.Workshop[size:3x3,material:INORGANIC.GRANITE] = 0\nbuilding.Workshop[size:3x3] = 6');
    await set('simSite','Workshop//3x3');await index(0);
    await set('simStage','2');await index(3);
    await set('simStage','planned');await index(9);
    await restore('building.Workshop[size:3x3,stage:planned] = 0');
    await set('simStage','complete');await index('');
    assert(await el('simPlay').isDisabled());
    await page.setViewportSize({width:1392,height:960});
    await scene('millDemo');await tile(6,0);await index(2);
    await tile(7,0);
    assert.match(await el('simStatus').getAttribute('data-rule'),/^wall\[near:water,blob:\d+,plane:1,alpha:190\]$/);
    await scene('terrainDemo');await tile(0,0);
    await page.locator('#rules .use[data-key*="season:winter"]').click();assert.equal(await el('simSeason').inputValue(),'winter');
    for(const [i,s] of ['spring','summer','autumn','winter'].entries()){
      await set('simSeason',s);
      await tile(0,0);await index(i+4);
    }
    await scene('example');await tile(7,3);await index(0);await el('simStep').click();await index(1);
    assert.deepEqual(errors,[]);
    console.log('PASS simulated map | 65 exact tile composites, subtype, stage, job, material, fallback, joins, seasons, brush, clock, narrow layouts, no project mutation');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
