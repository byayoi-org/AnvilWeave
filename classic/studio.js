// AW wardrobe studio • inline in artist-tool.html. All palettes and saved looks
// are local to this project. The source image, bindings and trial stay intact.
;(()=>{
  const trial=$('wardrobe');
  const panel=document.createElement('details');
  panel.id='studio';panel.hidden=true;
  panel.innerHTML=`
    <summary>换色与批量预览 <small>一键换色 · 多方向对照 · 组合试穿</small></summary>
    <div class="stack">
      <div id="stSettings">
        <label>换色范围<select id="stPart"></select></label>
        <label>原色<input id="stFrom" type="color" aria-label="要替换的颜色"></label>
        <label>换成<input id="stTo" type="color" value="#efa43d" aria-label="目标色"></label>
        <button id="stReset">还原</button>
      </div>
      <div class="row compact"><small>从原图取色</small><div id="stInks" class="row compact"></div></div>
      <div class="row compact">
        <label class="stTick"><input type="checkbox" id="stShade" checked>保留明暗</label>
        <label class="stTick"><input type="checkbox" id="stExact">仅替换选中颜色</label>
        <button id="stAuto">自动选主色</button>
      </div>
      <small id="stInfo" role="status"></small>
      <div class="row compact spread">
        <div class="row compact" id="stModes" role="group" aria-label="批量预览"></div>
        <div class="row compact"><button id="stPlay">播放</button><button id="stStep">下一帧</button></div>
      </div>
      <div id="stCards"></div>
      <small id="stHint"></small>
      <div class="row compact spread">
        <button id="stPin">＋ 收藏当前搭配</button>
        <button id="stEmpty">清空搭配</button>
      </div>
      <div class="row compact">
        <button id="stPack" class="primary">另存换色图包</button>
        <button id="stPNG">换色 PNG</button>
        <button id="stBundle">四种配色 ZIP</button>
      </div>
      <small id="stResult" role="status"></small>
      <small>只改变所选部位的图集颜色，保留透明度和原规则。配色包沿用冲突组，安装后任选一种启用。收藏仅供本次预览，换图或关闭页面会清空。</small>
    </div>`;
  trial.after(panel);
  const style=document.createElement('style');
  style.textContent=`
    #studio{container-type:inline-size;padding:14px 16px;background:#191c20;border-top:1px solid var(--edge)}
    #studio>summary{color:var(--gold);font-size:15px}
    #studio small{overflow-wrap:anywhere}#studio .stack{gap:10px}
    #studio button{font-size:13px;padding:5px 9px}
    #studio button[aria-pressed=true]{border-color:var(--gold);background:#453724;color:var(--gold)}
    #stSettings{display:grid;grid-template-columns:minmax(0,1fr) 64px 64px auto;gap:9px;align-items:end}
    #stSettings label{font-size:13px}
    #stSettings input,#stSettings button,#stSettings select{font-size:13px;padding:3px 6px;height:34px}
    #stSettings input{padding:2px;cursor:pointer}
    #studio .stTick{display:flex;align-items:center;gap:5px;font-size:13px;margin-right:8px}
    #studio .stTick input{width:14px;height:14px;margin:0;accent-color:var(--gold)}
    #stInks{gap:4px}#studio #stInks button{padding:0;width:24px;height:24px;border:1px solid #bfc8ce4d}
    #studio #stInks button[aria-pressed=true]{outline:2px solid var(--gold);outline-offset:1px}
    #stCards{display:grid;gap:8px;grid-template-columns:repeat(3,minmax(0,1fr))}
    #stCards[data-view=move]{grid-template-columns:repeat(4,minmax(0,1fr))}
    .stLook{display:grid;grid-template-rows:auto 1fr auto;gap:3px;background:linear-gradient(140deg,#262931,#1e2027);border:1px solid #404547;border-radius:6px;padding:7px;min-width:0}
    .stLook b{color:#f1ebdd;font-size:13px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;font-weight:550}
    .stLook canvas{display:block;height:106px;max-width:100%;width:100%;object-fit:contain;image-rendering:pixelated;align-self:center}
    .stLook span{min-width:0;overflow-wrap:anywhere;font-size:12px;color:var(--muted)}
    .stLook>div{gap:4px;min-width:0;display:flex;align-items:center;justify-content:space-between}
    #studio .stLook button{font-size:12px;padding:2px 6px;flex-shrink:0}
    .stLook i{border:1px solid #ffffff38;width:10px;height:10px;border-radius:50%;margin-right:5px;display:inline-block}
    #stInfo,#stResult{color:var(--green)}#stResult:empty{display:none}#studio .stErr{color:var(--error)}
    @container (max-width:438px){
      #stCards,#stCards[data-view=move]{grid-template-columns:repeat(2,minmax(0,1fr))}
      #stSettings{grid-template-columns:minmax(0,1fr) 47px 47px auto;gap:5px}
      .stLook canvas{height:90px}#studio .stLook{padding:5px}
    }
    @container (max-width:283px){#stSettings label:first-child{grid-column:1/-1}#stSettings{grid-template-columns:repeat(3,1fr)}#stCards,#stCards[data-view=move]{grid-template-columns:1fr}}
    `;
  document.head.append(style);
  const modes={palette:'配色',action:'动作',move:'方向',combat:'战斗',looks:'搭配'};
  const colors={ruby:['石榴','#d34f46'],ocean:['靛蓝','#4281cb'],leaf:['翡翠','#4caf75'],lilac:['丁香','#a176ce']};
  const moves={n:'北 ↑',ne:'东北 ↗',e:'东 →',se:'东南 ↘',s:'南 ↓',sw:'西南 ↙',w:'西 ←',nw:'西北 ↖'};
  const combat={attack:'攻击',shoot:'射击',block:'格挡',parry:'招架',dodge:'闪避'};
  const cards=$('stCards'),source=$('stFrom'),target=$('stTo'),scope=$('stPart');
  let mode='palette',project=null,photo=null,grid=null,cache=null,looks=[],previews=[];
  let paused=matchMedia('(prefers-reduced-motion: reduce)').matches,phase=0,timer,busy=false,sequence=0;
  const notice=(message='',err=false)=>{
    $('stResult').textContent=message;
    $('stResult').classList.toggle('stErr',err);
  };
  const button=(label,title,fn)=>{
    const el=document.createElement('button');
    el.type='button';el.textContent=label;el.title=title;el.setAttribute('aria-label',title);el.onclick=fn;
    return el;
  };
  const rgb=code=>[1,3,5].map(i=>parseInt(code.slice(i,i+2),16));
  const hex=n=>'#'+n.toString(16).padStart(6,'0');
  const rgbCode=(d,i)=>d[i]<<16|d[i+1]<<8|d[i+2];
  function hsv(r,g,b){
    const v=Math.max(r,g,b),c=v-Math.min(r,g,b);
    const x=!c?0:v===r?(g-b)/c:v===g?2+(b-r)/c:4+(r-g)/c;
    return [(360+x*60)%360,c,v];
  }
  function palette(color=target.value){
    return {part:scope.value,from:source.value,to:color,exact:$('stExact').checked,shade:$('stShade').checked};
  }
  // Preserve the relative brightness of the source ramp around a chosen swatch.
  // Exact mode never edits other source RGB triples, even in the same ramp.
  function mapper(p){
    const a=rgb(p.from),b=rgb(p.to),[h,c,v]=hsv(...a),peak=Math.max(...b);
    const map=new Map();
    return (r,g,blue)=>{
      const key=r<<16|g<<8|blue;
      if(map.has(key))return map.get(key);
      const [h2,c2,v2]=hsv(r,g,blue),delta=Math.abs(h2-h);
      const hit=p.exact?r===a[0]&&g===a[1]&&blue===a[2]:
        c<20?c2<20&&Math.abs(v-v2)<=48:c2>=20&&Math.min(delta,360-delta)<=22;
      // Keep the target hue across the ramp, including fully saturated highlights.
      const shade=!p.shade||v2===v?peak:v2<v?peak*v2/v:peak+(255-peak)*(v2-v)/(255-v);
      const result=hit?b.map(t=>Math.round(peak?t*shade/peak:shade)):null;
      if(map.size<4096)map.set(key,result);
      return result;
    };
  }
  // Resolve tiles once. A shared source cell cannot be recolored for one
  // consumer in isolation. Protect it instead of modifying unrelated art.
  function ownership(){
    const refs=new Map(),other=new Set(),available=new Set();
    for(const [key,rule] of rules){
      if(actorKey(key)){
        const filter=actorProps(key),part=filter.part||'body',slot=filter.hand?part+'.'+filter.hand:part;
        available.add(part);available.add(slot);
        const {w,h}=spriteRect(filter);
        for(const start of rule.frames)for(let y=0;y<h;y++)for(let x=0;x<w;x++){
          const i=start+y*grid.cols+x;
          if(!refs.has(i))refs.set(i,new Set());
          refs.get(i).add(slot);
        }
      }else{
        const rect=shapeOf(key),w=rect?+rect[2]:1,h=rect?+rect[3]:1;
        for(const i of rule.frames)for(let y=0;y<h;y++)for(let x=0;x<w;x++)other.add(i+y*grid.cols+x);
      }
    }
    const sets=new Map();
    for(const part of ['',...available]){
      const allowed=new Set();
      let skipped=0;
      for(const [tile,owners] of refs){
        const accepts=slot=>!part||part===slot||slot.startsWith(part+'.');
        if(![...owners].some(accepts))continue;
        if(other.has(tile)||![...owners].every(accepts))skipped++;
        else allowed.add(tile);
      }
      sets.set(part,{allowed,skipped});
    }
    return sets;
  }
  function pixels(index,visit){
    const {w,h,cols}=grid,base=index%cols*w+Math.floor(index/cols)*h*photo.width,d=photo.data;
    for(let y=0;y<h;y++)for(let x=0,i=(base+y*photo.width)*4;x<w;x++,i+=4){
      if(d[i+3])visit(d,i,(y*w+x)*4);
    }
  }
  function swatches(){
    const histogram=new Map();
    for(const tile of cache.get(scope.value).allowed)pixels(tile,(data,i)=>{
      const code=rgbCode(data,i);
      // Quantize the key for very detailed art, preserving one true source RGB.
      const k=code&0xf8f8f8;
      if(!histogram.has(k))histogram.set(k,{n:0,code});
      histogram.get(k).n+=data[i+3];
    });
    const chips=[...histogram.values()];
    for(const chip of chips){
      const [,c,v]=hsv(...rgb(hex(chip.code)));
      chip.score=chip.n*(1+c/20)*(v<64?.12:1);
    }
    return chips.sort((a,b)=>b.score-a.score).slice(0,12);
  }
  function chooseSource(){
    const chips=swatches();$('stInks').replaceChildren();
    for(const {code} of chips){
      const color=hex(code);
      const el=button('',color,()=>{source.value=color;update()});
      el.dataset.code=color;el.style.backgroundColor=color;$('stInks').append(el);
    }
    source.value=chips.length?hex(chips[0].code):'#000000';
  }
  function tintTile(tile,p,recolor,out){
    if(!p||p.from===p.to||!cache.get(p.part)?.allowed.has(tile))return 0;
    let hits=0;
    pixels(tile,(d,i,j)=>{
      const c=recolor(d[i],d[i+1],d[i+2]);
      if(!c||c[0]===d[i]&&c[1]===d[i+1]&&c[2]===d[i+2])return;
      if(out)out.set(c,out.length===photo.data.length?i:j);
      hits++;
    });
    return hits;
  }
  function validPaint(p){
    if(p.from===p.to)return false;
    const f=mapper(p);
    for(const tile of cache.get(p.part).allowed)if(tintTile(tile,p,f))return true;
    return false;
  }
  // Thumbnail-sized canvases avoid allocating a full atlas per animated look.
  function paint(card){
    const {canvas,layers,p,ink}=card,ctx=canvas.getContext('2d');
    const poses=poseAt(layers,phase);
    const key=poses.map(r=>[r.tile,r.x,r.y,r.angle,r.scale].join('/')).join(',');
    if(card.key===key)return;
    card.key=key;ctx.clearRect(0,0,canvas.width,canvas.height);
    ctx.imageSmoothingEnabled=false;ctx.globalAlpha=Number($('opacity').value)/255;
    projectActor(layers,canvas.width,canvas.height,(i,offset,left,top,width,height)=>{
      const id=poses[i].tile+offset;
      if(!p||!cache.get(p.part)?.allowed.has(id)||p.from===p.to){
        copyTile(ctx,id,left,top,width,height);return;
      }
      const {w,h,cols}=grid;
      const entry=id+'/'+width+'/'+height;
      let tile=card.tiles.get(entry);
      if(!tile){
        tile=canvasOf(width,height);
        const tc=tile.getContext('2d');
        tc.imageSmoothingEnabled=false;
        const src=cache.raw.getImageData(id%cols*w,Math.floor(id/cols)*h,w,h);
        tintTile(id,p,ink,src.data);
        if(w===width&&h===height)tc.putImageData(src,0,0);
        else{
          cache.temp.getContext('2d').putImageData(src,0,0);
          tc.drawImage(cache.temp,0,0,width,height);
        }
        if(card.tiles.size>=Math.min(96,Math.floor(1024*1024/(canvas.width*canvas.height))))card.tiles.delete(card.tiles.keys().next().value);
        card.tiles.set(entry,tile);
      }
      ctx.drawImage(tile,left,top);
    },poses,ctx);
  }
  function render(){
    clearTimeout(timer);
    if(panel.hidden||!panel.open||document.hidden||!cache)return;
    let wait=Infinity;
    for(const card of previews){
      paint(card);
      for(const r of card.layers)if(r.kind==='animation')wait=Math.min(wait,samplePose(r,phase).wait);
    }
    $('stPlay').textContent=paused?'播放':'暂停';
    $('stStep').disabled=$('stPlay').disabled=!Number.isFinite(wait);
    if(paused||!Number.isFinite(wait))return;
    const start=performance.now();
    timer=setTimeout(()=>{phase+=Math.max(wait,Math.floor((performance.now()-start)/20));render()},wait*20);
  }
  function pin(look){
    if(looks.length>=10){notice('最多收藏 10 套搭配，请先移除一套。',true);return}
    looks.push(structuredClone(look));
    mode='looks';update();
  }
  function preview(look,index){
    const {snap,p,label}=look,layers=wardrobe.layers(snap);
    const root=document.createElement('div'),name=document.createElement('b'),bar=document.createElement('div');
    root.className='stLook';
    name.textContent=label;name.title=label;
    if(p){const dot=document.createElement('i');dot.style.backgroundColor=p.to;name.prepend(dot)}
    const canvas=canvasOf(...fitActor(layers,128));
    const desc=document.createElement('span');
    const specific=mode==='action'?'action':mode==='move'?'move':mode==='combat'?'combat':'';
    desc.textContent=!layers.length?'未命中':specific&&!layers.some(r=>r.c[specific]||specific==='move'&&r.c.facing)?'通用图':layers.length+' 层';
    canvas.title=layers.map(r=>r.key).join('\n')||'没有符合当前条件的图块';
    canvas.setAttribute('aria-label',label+' · '+desc.textContent);
    bar.append(desc);
    if(mode==='looks'&&index>0){
      bar.append(button('移除','移除搭配 '+index,()=>{looks.splice(index-1,1);update()}));
    }else if(mode==='palette'&&index!==1){
      bar.append(button('使用','应用'+label,()=>{target.value=p?p.to:source.value;update()}));
    }else if(mode!=='looks'){
      const save=button('收藏','收藏'+label,()=>pin(look));save.disabled=!layers.length||looks.length>=10;
      bar.append(save);
    }
    root.append(name,canvas,bar);cards.append(root);
    previews.push({layers,canvas,p,ink:p?mapper(p):null,tiles:new Map()});
  }
  function update(){
    if(!cache||!panel.open||panel.hidden)return;
    sequence++;notice();
    clearTimeout(timer);
    for(const b of $('stInks').children)b.setAttribute('aria-pressed',b.dataset.code===source.value);
    const {allowed,skipped}=cache.get(scope.value),p=palette(),snap=wardrobe.snapshot();
    const current={label:'当前',snap,p};
    let list=[current];
    if(mode==='palette'){
      list=[{label:'原图',snap,p:null},current,...Object.values(colors).map(([label,to])=>({label,snap,p:palette(to)}))];
    }else if(mode==='looks')list.push(...looks);
    else{
      const variants=mode==='action'?actions:mode==='move'?moves:combat;
      list=Object.entries(variants).filter(([id])=>id).map(([id,label])=>{
        const pose={action:'idle',move:'',combat:''};
        if(mode==='action')pose.action=id;
        if(mode==='move'){pose.action='walk';pose.move=id;pose.facing=id}
        if(mode==='combat'){pose.action='fight';pose.combat=id}
        return {label,p,snap:{...snap,...pose}};
      });
    }
    for(const b of $('stModes').children)b.setAttribute('aria-pressed',b.dataset.mode===mode);
    $('stModes').lastElementChild.textContent='搭配 '+looks.length;
    cards.dataset.view=mode;cards.replaceChildren();previews=[];phase=0;
    list.forEach(preview);
    $('stHint').textContent=mode==='looks'?'在上方试衣间改变穿戴或动作，点收藏并排对比。收藏保留当时的配色与条件。':
      mode==='palette'?'点「使用」套用配色。默认同时替换邻近色，精细调整时勾选「仅替换选中颜色」。':
      '试衣间共用同一套人物条件。通用图表示该动作或方向没有专用图层。';
    const changed=validPaint(p);
    $('stInfo').textContent=(!allowed.size?'此范围没有独立图块':source.value===target.value?'已还原配色':
      !changed?'未找到可替换的像素':source.value.toUpperCase()+' → '+target.value.toUpperCase()+' · '+allowed.size+' 个候选图块')+
      (skipped?' · 已保护 '+skipped+' 个共用图块':'');
    $('stPin').disabled=looks.length>=10||!wardrobe.layers(snap).length;
    $('stEmpty').hidden=!looks.length;
    $('stPack').disabled=$('stPNG').disabled=busy||!changed;
    $('stBundle').disabled=busy||!validPaint({...p,to:p.from==='#123456'?'#654321':'#123456'});
    render();
  }
  async function save(kind){
    if(busy||!cache||!manifest)return;
    busy=true;const token=sequence,pack=manifest.id;
    for(const id of ['stPack','stPNG','stBundle'])$(id).disabled=true;
    notice('正在生成本地文件…');
    const entries=[],bundle=kind==='bundle';
    let message='';
    try{
      const jobs=bundle?Object.entries(colors):[['tint',['换色',target.value]]];
      const canvas=canvasOf(photo.width,photo.height),ctx=canvas.getContext('2d');
      for(const [key,[label,color]] of jobs){
        const p=palette(color),recolor=mapper(p);
        const out=new ImageData(new Uint8ClampedArray(photo.data),photo.width,photo.height);
        let count=0;
        for(const tile of cache.get(p.part).allowed)count+=tintTile(tile,p,recolor,out.data);
        if(!count&&!bundle)continue;
        ctx.putImageData(out,0,0);
        const png=await toPng(canvas);
        const data=new Uint8Array(await png.arrayBuffer());
        if(sequence!==token)return;
        if(data.length>8388608)throw new Error('换色图超过 8 MiB，请缩小图集。');
        if(kind==='png'){download(pack+'-tint.png',png);message='已导出换色 PNG，重新导入时保留原配置。';break}
        let id=pack.slice(0,47-key.length)+'_'+key;
        if(id===pack)id=pack.slice(0,46-key.length)+'_2'+key;
        const form=formData(),title=[...(form.name||pack)].slice(0,55).join('')+' · '+label;
        const meta=config({...form,pack:id,name:title},rules,geometry);
        entries.push([id+'/tiles.png',data],[id+'/aw-ascii.txt',encode(meta.text)]);
      }
      if(kind!=='png'){
        if(!entries.length)throw new Error('没有可替换的颜色。');
        const filename=pack+(bundle?'-palette':'-tint')+'.zip';
        download(filename,archive(entries));
        message='已导出 '+entries.length/2+' 个独立图包。';
      }
    }catch(e){message=e}
    finally{
      busy=false;update();
      if(token+1===sequence)notice(message instanceof Error?message.message:message,message instanceof Error);
    }
  }
  function refresh(){
    clearTimeout(timer);
    sequence++;
    panel.hidden=trial.hidden||!manifest||!geometry;
    if(panel.hidden||!panel.open){
      project=null;photo=cache=grid=null;previews=[];cards.replaceChildren();return;
    }
    const next=manifest.text;
    if(project!==next||img.src!==lastSrc){
      const reset=img.src!==lastSrc;
      if(reset){
        looks=[];mode='palette';$('stExact').checked=false;$('stShade').checked=true;target.value='#efa43d';
      }
      project=next;lastSrc=img.src;grid=geometry;
      const raw=canvasOf(img.naturalWidth,img.naturalHeight).getContext('2d',{willReadFrequently:true});
      raw.drawImage(img,0,0);photo=raw.getImageData(0,0,img.naturalWidth,img.naturalHeight);
      cache=ownership();cache.raw=raw;cache.temp=canvasOf(grid.w,grid.h);
      const reuse=!reset&&cache.has(scope.value);
      const part=reuse?scope.value:cache.get('torso')?.allowed.size?'torso':'';
      scope.replaceChildren(...[...cache.keys()].map(k=>{
        const [part,hand]=k.split('.');
        return new Option((hand==='left'?'左手 · ':hand==='right'?'右手 · ':'')+(part?parts[part]:'全部人物'),k);
      }));
      scope.value=part;
      const prior=source.value;
      chooseSource();
      if(reuse)source.value=prior;
      looks=looks.filter(look=>!look.p||cache.has(look.p.part));
    }
    update();
  }
  let lastSrc;
  for(const [id,label] of Object.entries(modes)){
    const b=button(label,'按'+label+'预览',()=>{mode=id;update()});
    b.dataset.mode=id;$('stModes').append(b);
  }
  source.oninput=target.oninput=$('stShade').onchange=$('stExact').onchange=update;
  scope.onchange=$('stAuto').onclick=()=>{
    // A native details toggle is queued. A fast click can arrive before it.
    if(!cache)refresh();
    if(cache){chooseSource();update()}
  };
  $('stReset').onclick=()=>{target.value=source.value;update()};
  $('stPlay').onclick=()=>{paused=!paused;render()};
  $('stStep').onclick=()=>{
    const clocks=previews.flatMap(c=>c.layers.filter(r=>r.kind==='animation').map(r=>samplePose(r,phase).wait)).filter(Number.isFinite);
    if(!clocks.length)return;
    phase+=Math.min(...clocks);paused=true;render();
  };
  $('stPin').onclick=()=>{
    const snap=wardrobe.snapshot();
    const tag=[races[snap.race]||snap.race,actions[snap.action],moves[snap.move]].filter(Boolean).join(' · ');
    pin({label:tag||'搭配 '+(looks.length+1),snap,p:palette()});
  };
  $('stEmpty').onclick=()=>{looks=[];update()};
  $('stPack').onclick=()=>save('pack');$('stPNG').onclick=()=>save('png');$('stBundle').onclick=()=>save('bundle');
  panel.ontoggle=refresh;
  trial.addEventListener('wardrobechange',refresh);
  document.addEventListener('visibilitychange',render);
  refresh();
})();
