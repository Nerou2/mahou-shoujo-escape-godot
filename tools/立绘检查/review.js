'use strict'
const $=id=>document.getElementById(id)
const icons={
  keyboard:'M2 5h20v14H2z M5 9h.5m3 0H9m3 0h.5m3 0h.5m3 0h.5 M5 12h.5m3 0H9m3 0h.5m3 0h.5m3 0h.5 M8 15h8',
  search:'M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0 M15.5 15.5 21 21',
  check:'M4 12l5 5 11-11',flag:'M5 21V4q4-3 8 0t7 0v10q-3 3-7 0t-8 0',
  x:'M6 6l12 12M6 18 18 6',menu:'M3 6h18M3 12h18M3 18h18',
  left:'M15 5l-7 7 7 7',right:'M9 5l7 7-7 7', pair:'M2 4h8v16H2zM14 4h8v16h-8z',
  split:'M8 5H3v14h5m8 0h5V5h-5M12 2v20M6 12h12m-9-3-3 3 3 3m6-6 3 3-3 3',
  sun:'M16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0 M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1 1m12 12 1 1M5 19l1-1M18 6l1-1',
  moon:'M20 14A9 9 0 0 1 10 3a9 9 0 1 0 10 11Z',
  diff:'M15 12a6.5 6.5 0 1 0-13 0 6.5 6.5 0 1 0 13 0M22 12a6.5 6.5 0 1 0-13 0 6.5 6.5 0 1 0 13 0',
  layers:'M2 7l10-5 10 5-10 5zM2 12l10 5 10-5M2 17l10 5 10-5',
  expand:'M3 9V3h6M15 3h6v6M21 15v6h-6M9 21H3v-6',
  fit:'M2 9V4h5M17 4h5v5M22 15v5h-5M7 20H2v-5M7 9h10v6H7z',
  out:'M14 4h6v6m0-6-10 10m0-9H4v15h15v-6',
  image:'M3 4h18v16H3zM3 17l5-5 4 4 3-3 6 6M16 9h.01',
  mouse:'M5 9a7 7 0 1 1 14 0v6a7 7 0 1 1-14 0zM12 6v4',
  plus:'M4 12h16M12 4v16',minus:'M4 12h16',download:'M12 2v13m-5-5 5 5 5-5M4 16v5h16v-5'
}
function icon(name){
  return '<svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="'+icons[name]+'"/></svg>'
}
for(const el of document.querySelectorAll('[data-icon]')){
  el.insertAdjacentHTML('afterbegin',icon(el.dataset.icon))
  if(el.title) el.setAttribute('aria-label',el.title)
}
const all=window.plates
const base=all.find(i=>i.key==='hero_base')
const localFile=path=>'../../'+path
const storageKey='portrait-review:1'
let fabric='b'
const fabricName=()=>$('fabric').querySelector('.selected').textContent
const comparison=i=>i[fabric]||i.a
const comparisonCrop=i=>fabric==='b'&&i.whiteCrop||i.crop
const shared=i=>i.a===comparison(i)&&!i.whiteCrop
// Keep existing white review keys readable.
const recordKey=i=>fabric==='b'?i.key:'skin:'+i.key
const clip=(v,min,max)=>Math.max(min,Math.min(v,max))
const status={new:'未看',todo:'待修',pass:'通过'}
let current=all.find(i=>encodeURIComponent(i.key)===location.hash.slice(1))||all[0]
let records={},filter='all',mode='side',bg=0,blend=false,peek=false,ratio=.5,view=null
let result=all, rows=[],focusPoint=null,draft=null,rev=0,toastTimer
try{records=JSON.parse(localStorage.getItem(storageKey))||{}}catch{}
const state=i=>records[recordKey(i)]?.state||'new'
function toast(text){
  clearTimeout(toastTimer)
  $('toast').textContent=text
  $('toast').hidden=false
  toastTimer=setTimeout(()=>$('toast').hidden=true,2200)
}
function save(data){
  if(data) records[recordKey(current)]=data
  else delete records[recordKey(current)]
  try{localStorage.setItem(storageKey,JSON.stringify(records))}catch{toast('本次记录未能保存到浏览器，请导出')}
  refreshList()
  updateStatus()
  redraw()
}
function updateStatus(){
  const record=records[recordKey(current)]
  const marked=record?.state==='todo'
  $('mark').classList.toggle('active',marked)
  $('pass').classList.toggle('active',record?.state==='pass')
  $('pass').innerHTML=icon('check')+(record?.state==='pass'?'已通过':'通过')
  $('noteBar').hidden=!marked
  $('editNote').innerHTML=icon('flag')+'<span></span>'
  $('editNote').lastChild.textContent=record?.note||'待修 · 编辑备注'
}
function askNote(p){
  const old=records[recordKey(current)]
  draft=p||old?.p||null
  $('where').textContent=current.name+(draft?'　X '+draft.x+'　Y '+draft.y:'')
  $('comment').value=old?.note||''
  $('note').showModal()
  $('comment').focus()
}
$('form').onsubmit=e=>{
  e.preventDefault()
  $('note').close()
  save({state:'todo',note:$('comment').value.trim(),p:draft})
}
$('mark').onclick=$('editNote').onclick=()=>askNote()
$('clear').onclick=()=>save()
$('pass').onclick=()=>{
  const prev=records[recordKey(current)]
  if(prev?.state==='todo' && prev.note && !confirm('将「'+current.name+'」改为通过并移除备注？'))return
  save(prev?.state==='pass'?null:{state:'pass'})
}
$('export').onclick=()=>{
  const lines=['立绘检查记录 · '+fabricName()+'　'+new Date().toLocaleString('zh-CN')]
  for(const s of ['todo','pass','new']){
    const subset=all.filter(i=>state(i)===s)
    lines.push('',status[s]+'（'+subset.length+'）')
    for(const item of subset){
      const record=records[recordKey(item)],p=record?.p
      lines.push(item.group+' / '+item.name+(p?(p.base?'　叠底图':'　单图')+'　X '+p.x+'　Y '+p.y:'')+(record?.note?'　'+record.note:''))
      if(s==='todo')lines.push('  '+item.a,'  '+comparison(item)+(item.crop?'　图集区域 '+comparisonCrop(item).join(', '):''))
    }
  }
  const a=document.createElement('a')
  a.href=URL.createObjectURL(new Blob(['\ufeff'+lines.join('\r\n')],{type:'text/plain;charset=utf-8'}))
  a.download='立绘检查记录-'+fabricName()+'.txt'
  a.click()
  setTimeout(()=>URL.revokeObjectURL(a.href),3000)
}
// Thumbnails are decoded on demand. No fetch, pixel reads or cross-origin requests.
const lazy=new IntersectionObserver(entries=>{
  for(const {target, isIntersecting} of entries){
    if(!isIntersecting)continue
    lazy.unobserve(target)
    const item=all[Number(target.dataset.idx)]
    const path=comparison(item)
    const img=new Image()
    img.decoding='async'
    img.onload=()=>{
      if(path!==comparison(item))return
      const r=comparisonCrop(item)||[0,0,img.width,img.height]
      const scale=Math.min(96/r[2],94/r[3])
      const cv=document.createElement('canvas')
      cv.width=Math.max(1,Math.round(r[2]*scale));cv.height=Math.max(1,Math.round(r[3]*scale))
      cv.getContext('2d').drawImage(img,...r,0,0,cv.width,cv.height)
      target.replaceChildren(cv)
    }
    img.src=localFile(path)
  }
},{root:$('list'),rootMargin:'120px'})
const sections=[]
for(const group of new Set(all.map(i=>i.group))){
  const d=document.createElement('details')
  const heading=document.createElement('summary')
  heading.innerHTML=icon('right')+group+'<small></small>'
  d.append(heading)
  d.open=group===current.group
  for(const item of all.filter(i=>i.group===group)){
    const el=document.createElement('button')
    el.className='entry'
    el.innerHTML='<span class="thumb"></span><span></span><i></i>'
    el.children[1].textContent=item.name
    el.title=item.name
    el.firstChild.dataset.idx=all.indexOf(item)
    lazy.observe(el.firstChild)
    el.onclick=()=>{select(item);document.body.classList.remove('open')}
    d.append(el)
    rows.push({item,el})
  }
  const entry=new Option(group,group)
  $('jump').append(entry)
  sections.push(d)
  $('list').append(d)
}
$('jump').onchange=()=>{
  const group=$('jump').value
  if(!group)return
  $('q').value=''
  $('filters').firstElementChild.click()
  select(all.find(item=>item.group===group),true)
  $('jump').value=''
  $('jump').blur()
}
$('list').insertAdjacentHTML('beforeend','<p id="empty" hidden>没有符合条件的差分</p>')
function refreshList(){
  const q=$('q').value.trim().toLowerCase()
  result=[]
  for(const {item,el} of rows){
    const s=state(item)
    el.hidden=(filter!=='all'&&filter!==s)||![item.name,item.group,item.a,comparison(item)].join(' ').toLowerCase().includes(q)
    if(!el.hidden)result.push(item)
    el.dataset.state=s
    el.lastChild.innerHTML=s==='new'?'<span class="dot"></span>':icon(s==='pass'?'check':'flag')
    el.setAttribute('aria-label',item.name+' '+status[s])
  }
  for(const d of sections){
    const n=d.querySelectorAll('button:not([hidden])').length
    d.hidden=!n
    d.querySelector('small').textContent=n
    if(q||filter!=='all')d.open=true
  }
  $('empty').hidden=result.length>0
  const pass=all.filter(i=>state(i)==='pass').length,todo=all.filter(i=>state(i)==='todo').length
  $('good').style.width=pass*100/all.length+'%'
  $('bad').style.width=todo*100/all.length+'%'
  $('progress').textContent=(pass+todo)+' / '+all.length
  $('filters').querySelector('[data-filter=todo]').textContent='待修'+(todo?' '+todo:'')
  position()
}
function position(reveal=false){
  const idx=result.indexOf(current)
  $('count').textContent=(idx<0?'–':String(idx+1).padStart(2,'0'))+' / '+result.length
  $('prev').disabled=$('next').disabled=!result.length||(result.length===1&&idx===0)
  for(const {item,el} of rows){
    if(item!==current){el.removeAttribute('aria-current');continue}
    el.setAttribute('aria-current','true')
    if(reveal&&!el.hidden){
      el.parentNode.open=true
      el.scrollIntoView({block:'nearest'})
    }
  }
}
function move(delta){
  if(!result.length)return
  const n=result.indexOf(current)
  const next=n>=0?result[(n+delta+result.length)%result.length]:
    (delta===1?result.find(i=>all.indexOf(i)>all.indexOf(current))||result[0]:
      result.findLast(i=>all.indexOf(i)<all.indexOf(current))||result.at(-1))
  select(next,true)
}
$('next').onclick=()=>move(1)
$('prev').onclick=()=>move(-1)
function search(){
  refreshList()
  if(result.length&&!result.includes(current))select(result[0],true)
}
$('q').oninput=search
for(const btn of $('filters').children)btn.onclick=()=>{
  filter=btn.dataset.filter
  for(const b of $('filters').children)b.classList.toggle('selected',btn===b)
  search()
}
const stage=$('stage'),cv=$('art'),ctx=cv.getContext('2d',{alpha:false})
const layers=[document.createElement('canvas'),document.createElement('canvas')]
function loadImg(path){
  return new Promise((resolve,reject)=>{
    const img=new Image()
    img.onload=()=>resolve(img)
    img.onerror=()=>reject(new Error('无法读取 '+path))
    img.src=localFile(path)
  })
}
const matte=document.createElement('canvas')
let W=0,H=0,device=1,fitScale=1,z=1,center={x:0,y:0},queued=false
const active=()=>peek&&mode!=='side'?'a':mode
const width=()=>active()==='side'?W/2:W
async function select(item,reveal=false,keepView=false){
  const ticket=++rev
  if(!item.pos)blend=false
  current=item
  if(shared(item)&&mode==="diff")mode="side"
  view=null
  if(!keepView)ratio=.5
  focusPoint=null
  $('coords').hidden=true
  $('base').hidden=!item.pos
  $('detail').hidden=!blend
  $('base').classList.toggle('selected',blend)
  $('groupName').textContent=item.group
  $('name').textContent=item.name
  $('name').title=item.name
  $('linkA').href=localFile(item.a)
  $('linkB').href=localFile(comparison(item))
  $('kind').textContent=shared(item)?'共用素材':item.crop?'图集切片':''
  $('kind').hidden=!$('kind').textContent
  $('size').textContent=''
  $('error').hidden=true
  document.title=item.name+' · 立绘检查'
  try{history.replaceState(null,'','#'+encodeURIComponent(item.key))}catch{}
  position(reveal)
  updateStatus()
  layout()
  try{
    const urls=[item.a,comparison(item)]
    if(blend)urls.push(base.a,comparison(base))
    const images=await Promise.all(urls.map(loadImg))
    if(ticket!==rev)return
    const [original,alt]=images
    const columns=item.whiteCrop&&fabric==='skin'?2:1
    if(original.width!==alt.width*columns||original.height!==alt.height)throw Error('两张图尺寸不同，无法对齐')
    const crop=item.crop||[0,0,original.width,original.height]
    const w=blend?images[2].width:crop[2],h=blend?images[2].height:crop[3]
    for(const [i,layer] of layers.entries()){
      const r=i===0?crop:comparisonCrop(item)||crop
      if(r[0]+r[2]>images[i].width||r[1]+r[3]>images[i].height)throw Error('图集切片超出原图范围')
      layer.width=w;layer.height=h
      const l=layer.getContext('2d')
      if(blend)l.drawImage(images[i+2],0,0)
      l.drawImage(images[i],...r,...(blend?item.pos:[0,0]),crop[2],crop[3])
    }
    view={w,h,crop}
    matte.width=matte.height=1
    $('size').textContent=w+' × '+h+' px'
    $('size').title=comparison(item)
    if(keepView)redraw()
    else reset()
  }catch(e){if(ticket===rev){$('error').textContent=e.message;$('error').hidden=false}}
}
for(const btn of $('fabric').children)btn.onclick=()=>{
  if(fabric===btn.dataset.fabric)return
  fabric=btn.dataset.fabric
  for(const b of $('fabric').children){
    b.classList.toggle('selected',b===btn)
    b.setAttribute('aria-pressed',b===btn)
  }
  lazy.disconnect()
  for(const {el} of rows){
    el.firstChild.replaceChildren()
    lazy.observe(el.firstChild)
  }
  refreshList()
  select(current,false,!!view)
}
$('base').onclick=()=>{blend=!blend;select(current)}
$('detail').onclick=()=>{
  if(!view||!current.pos||!blend)return
  const [, ,w,h]=view.crop
  center={x:current.pos[0]+w/2,y:current.pos[1]+h/2}
  z=clip(Math.min((width()-50)/w,(H-95)/h)*.83,fitScale,6)
  clampPosition()
}
function resize(){
  W=stage.clientWidth;H=stage.clientHeight
  device=Math.min(2,window.devicePixelRatio||1)
  cv.width=Math.round(W*device);cv.height=Math.round(H*device)
  ctx.setTransform(device,0,0,device,0,0)
  layout()
  reset()
}
function reset(){
  if(!view)return
  fitScale=Math.max(.01,Math.min((width()-26)/view.w,(H-78)/view.h,4))
  z=fitScale
  center={x:view.w/2,y:view.h/2}
  redraw()
}
function layout(){
  const m=active(),side=m==='side'
  $('labelA').hidden=m==='b'||m==='diff'
  $('labelB').hidden=m==='a'||m==='diff'
  $('labelB').style.left=side?'calc(50% + 12px)':m==='split'?'auto':'12px'
  $('labelB').style.right=m==='split'?'12px':'auto'
  $('labelB').querySelector('span').textContent=peek?'原图':shared(current)?'共用':fabricName()
  $('line').hidden=m!=='split'
  for(const b of $('modes').children){
    b.classList.toggle('selected',b.dataset.mode===m)
    b.setAttribute('aria-pressed',b.dataset.mode===m)
    b.disabled=shared(current)&&b.dataset.mode==='diff'
  }
  redraw()
}
function changeMode(m){
  if(m==='diff'&&shared(current))return
  const scale=z/fitScale,oldCenter=center
  mode=m
  layout()
  reset()
  if(scale>1.001){z=fitScale*scale;center=oldCenter}
}
for(const btn of $('modes').children)btn.onclick=()=>changeMode(btn.dataset.mode)
for(const [i,b] of [...$('background').children].slice(1).entries())b.onclick=()=>{
  bg=i
  for(const el of $('background').querySelectorAll('button'))el.classList.toggle('selected',b===el)
  redraw()
}
function redraw(){
  if(!queued){queued=true;requestAnimationFrame(draw)}
}
function draw(){
  queued=false
  const m=active(),pw=width(),split=ratio*W
  $('line').style.left=split+'px'
  ctx.fillStyle=['#353542','#373745','#eeeaf1','#0c0d12'][bg]
  ctx.fillRect(0,0,W,H)
  if(bg===1){
    ctx.fillStyle='#454553'
    for(let y=0;y<H;y+=14) for(let x=y%28?14:0;x<W;x+=28)ctx.fillRect(x,y,14,14)
  }else if(bg===0){
    ctx.fillStyle='#ffffff0e'
    for(let y=10;y<H;y+=22)for(let x=10;x<W;x+=22)ctx.fillRect(x,y,1,1)
  }
  if(!view)return
  $('percent').textContent=(z<.1?(z*100).toFixed(1):Math.round(z*100))+'%'
  const x=pw/2-center.x*z,y=H/2+10-center.y*z
  const w=view.w*z,h=view.h*z
  ctx.imageSmoothingEnabled=z<3
  ctx.imageSmoothingQuality=z<1?'high':'low'
  function render(i,left,clipX,clipW){
    ctx.save()
    ctx.beginPath();ctx.rect(clipX,0,clipW,H);ctx.clip()
    ctx.drawImage(layers[i],x+left,y,w,h)
    ctx.restore()
  }
  if(m==='diff'){
    ctx.fillStyle='#0d0d12';ctx.fillRect(0,0,W,H)
    ctx.fillStyle='#000';ctx.fillRect(x,y,w,h)
    ctx.drawImage(layers[0],x,y,w,h)
    // Match both images against black before comparing semitransparent edges.
    if(matte.width!==view.w||matte.height!==view.h){
      matte.width=view.w;matte.height=view.h
      const c=matte.getContext('2d',{alpha:false})
      c.fillStyle='#000';c.fillRect(0,0,view.w,view.h)
      c.drawImage(layers[1],0,0)
    }
    ctx.globalCompositeOperation='difference'
    ctx.drawImage(matte,x,y,w,h)
    ctx.globalCompositeOperation='source-over'
  }else if(m==='split'){
    render(0,0,0,split);render(1,0,split,W-split)
  }else if(m==='side'){
    render(0,0,0,pw);render(peek?0:1,pw,pw,pw)
    ctx.fillStyle='#13141b';ctx.fillRect(pw-2,0,4,H)
  }else render(m==='a'?0:1,0,0,W)
  const pin=records[recordKey(current)]?.p
  for(const offset of m==='side'?[0,pw]:[0]){
    ctx.save();ctx.beginPath();ctx.rect(offset,0,pw,H);ctx.clip()
    const marker=(point,fixed)=>{
      const px=x+offset+point.x*z,py=y+point.y*z
      ctx.lineWidth=fixed?2:1.2
      ctx.strokeStyle=fixed?'#ffb497':'#fff'
      ctx.shadowColor='#130f24';ctx.shadowBlur=3
      ctx.beginPath()
      ctx.arc(px,py,fixed?10:6,0,Math.PI*2)
      ctx.stroke()
      if(fixed){
        ctx.fillStyle='#ff8f6a';ctx.beginPath();ctx.arc(px,py,3,0,Math.PI*2);ctx.fill()
      }
    }
    if(pin&&(pin.base===blend||current.pos)){
      const pos=pin.base===blend?pin:{x:pin.x+(blend?1:-1)*current.pos[0],y:pin.y+(blend?1:-1)*current.pos[1]}
      marker(pos,true)
    }
    if(focusPoint&&m==='side'&&offset!==focusPoint.offset)marker(focusPoint,false)
    ctx.restore()
  }
}
function local(e){const r=cv.getBoundingClientRect();return {x:e.clientX-r.left,y:e.clientY-r.top}}
function sourcePos(p){
  const pw=width(),offset=active()==='side'&&p.x>=pw?pw:0
  return {x:center.x+(p.x-offset-pw/2)/z,y:center.y+(p.y-H/2-10)/z,offset}
}
function inside(p){return view&&p.x>=0&&p.y>=0&&p.x<view.w&&p.y<view.h}
function clampPosition(){
  center.x=clip(center.x,0,view.w)
  center.y=clip(center.y,0,view.h)
  focusPoint=null
  $('coords').hidden=true
  redraw()
}
function zoom(next,at){
  if(!view)return
  const before=at?sourcePos(at):center
  next=clip(next,Math.min(fitScale,.10),24)
  center={x:before.x+(center.x-before.x)*z/next,y:before.y+(center.y-before.y)*z/next}
  z=next
  clampPosition()
}
$('less').onclick=()=>zoom(z/1.25)
$('more').onclick=()=>zoom(z*1.25)
$('percent').onclick=()=>zoom(1)
$('fit').onclick=reset
cv.onwheel=e=>{
  e.preventDefault()
  zoom(z*Math.exp(-clip(e.deltaY*(e.deltaMode?16:1),-230,230)*.0023),local(e))
}
const contacts=new Map()
let drag=null,pinch=null,clickTimer
const gap=(a,b)=>Math.hypot(a.x-b.x,a.y-b.y)
function gesture(){
  const [a,b]=contacts.values()
  return {dist:Math.max(1,gap(a,b)),mid:{x:(a.x+b.x)/2,y:(a.y+b.y)/2}}
}
function nearLine(p){return active()==='split'&&Math.abs(p.x-W*ratio)<18}
cv.onpointerdown=e=>{
  if(e.button!==0||!view)return
  clearTimeout(clickTimer)
  const p=local(e)
  contacts.set(e.pointerId,p)
  cv.setPointerCapture(e.pointerId)
  drag={start:p,center:{...center},slider:nearLine(p),moved:false}
  if(contacts.size>=2){pinch=gesture();drag=null}
}
cv.onpointermove=e=>{
  if(!view)return
  const p=local(e)
  if(contacts.has(e.pointerId))contacts.set(e.pointerId,p)
  cv.style.cursor=nearLine(p)||drag?.slider?'ew-resize':drag?'grabbing':'grab'
  if(contacts.size>=2){
    const now=gesture()
    zoom(z*now.dist/pinch.dist,now.mid)
    center.x-=(now.mid.x-pinch.mid.x)/z
    center.y-=(now.mid.y-pinch.mid.y)/z
    clampPosition()
    pinch=now
  }else if(drag){
    if(gap(p,drag.start)>3)drag.moved=true
    if(drag.slider){
      ratio=clip(p.x/W,.01,.99);redraw()
    }else if(drag.moved){
      center.x=drag.center.x-(p.x-drag.start.x)/z
      center.y=drag.center.y-(p.y-drag.start.y)/z
      clampPosition()
    }
  }else{
    const point=sourcePos(p)
    focusPoint=inside(point)&&!nearLine(p)?point:null
    $('coords').hidden=!focusPoint
    if(focusPoint)$('coords').textContent='X '+Math.floor(point.x)+'   Y '+Math.floor(point.y)
    redraw()
  }
}
function release(e){
  if(!contacts.delete(e.pointerId))return
  if(e.type==='pointerup'&&drag&&!drag.moved&&!drag.slider&&view){
    const p=sourcePos(local(e))
    const ticket=rev
    if(inside(p))clickTimer=setTimeout(()=>{
      if(ticket===rev&&!document.querySelector('dialog[open]'))askNote({x:Math.floor(p.x),y:Math.floor(p.y),base:blend})
    },250)
  }
  drag=null;pinch=null
}
cv.onpointerup=cv.onpointercancel=cv.onlostpointercapture=release
cv.onpointerleave=()=>{focusPoint=null;$('coords').hidden=true;redraw()}
cv.ondblclick=e=>{
  clearTimeout(clickTimer)
  if(nearLine(local(e))){ratio=.5;redraw();return}
  if(Math.abs(z-1)<.001)reset()
  else zoom(1,local(e))
}
$('menu').onclick=()=>{document.body.classList.add('open');position(true)}
$('close').onclick=$('veil').onclick=()=>document.body.classList.remove('open')
$('focus').onclick=()=>{
  document.body.classList.toggle('focus')
  $('focus').classList.toggle('selected',document.body.classList.contains('focus'))
}
$('help').onclick=()=>$('keys').showModal()
for(const el of document.querySelectorAll('[data-dismiss]'))el.onclick=()=>el.closest('dialog').close()
function peekOriginal(down){
  if(peek===down)return
  peek=down
  layout()
}
window.addEventListener('keydown',e=>{
  if(document.querySelector('dialog[open]')){
    if(e.ctrlKey&&e.key==='Enter'&&$('note').open)$('form').requestSubmit()
    return
  }
  if(e.ctrlKey||e.altKey||e.metaKey)return
  if(e.target===$('jump'))return
  if(e.target===$('q')){
    if(e.key==='Escape'){$('q').value='';$('q').blur();search()}
    if(e.key==='Enter'&&result.length){select(result[0],true);$('q').blur();document.body.classList.remove('open')}
    return
  }
  if(e.key==='ArrowLeft')move(-1)
  else if(e.key==='ArrowRight')move(1)
  else if(e.key==='0')reset()
  else if(e.key==='+'||e.key==='=')zoom(z*1.25)
  else if(e.key==='-')zoom(z/1.25)
  else if(e.key===' ')peekOriginal(true)
  else if(e.key==='/'){
    document.body.classList.remove('focus')
    if(innerWidth<=980)document.body.classList.add('open')
    $('q').focus()
  }
  else if(e.key==='Escape'){
    document.body.classList.remove('open')
    if(document.body.classList.contains('focus'))$('focus').click()
  }
  else if(e.key==='?'&&!e.repeat)$('help').click()
  else if(e.key.toLowerCase()==='f'&&!e.repeat)$('mark').click()
  else if(e.key.toLowerCase()==='v'&&!e.repeat)$('pass').click()
  else if(e.key.toLowerCase()==='z'&&!e.repeat)$('focus').click()
  else if(/^[1-5]$/.test(e.key))changeMode(['side','split','a','b','diff'][+e.key-1])
  else return
  e.preventDefault()
})
window.addEventListener('keyup',e=>{if(e.key===' ')peekOriginal(false)})
window.addEventListener('blur',()=>peekOriginal(false))
new ResizeObserver(resize).observe(stage)
refreshList()
resize()
select(current,true)
