// node tools/立绘检查/更新清单.cjs
// Keep the manifest readable on file:// without a service or an engine import.
const fs = require('node:fs'), path = require('node:path')
const root = path.resolve(__dirname, '../..')
const A = 'factory/art/', R = A+'reserve/'
const exists = f => fs.existsSync(path.join(root,f))
const files = f => fs.readdirSync(path.join(root,f)).filter(n => n.endsWith('.png'))
const items = [], listed = new Set(), frames = {}
function add(group,name,a,props={},white) {
  const dir=a.startsWith(R)?R:A, file=path.parse(a).name+'.png'
  const b=white||dir+'pearl/'+file, skin=dir+'skin/'+file
  if(!exists(a))throw new Error('缺少源文件 '+a)
  if(white||exists(b)||exists(skin)){
    for(const f of [b,skin]){
      if(!exists(f))throw new Error('缺少对照图 '+f)
      listed.add(f)
    }
    items.push({group,name,a,b,skin,...props})
  }else items.push({group,name,a,b:a,...props})
}
function readFrame(text) {
  const rect = key=>text.match(new RegExp(key+' = Rect2\\(([^)]+)\\)'))?.[1].split(',').map(Number)
  const crop=rect('region'), pos=rect('margin')?.slice(0,2)
  if (crop && pos) return {crop,pos}
}
function meta(f) {
  return fs.readFileSync(path.join(root, f.replace(/\.png$/,'.tres')),'utf8')
}
const staged=files(R)
for (const name of ['拉珠','肛勾','背祷式单手套','拘束衣','震动棒','震动棒附皮带','插入式震动棒',...staged.map(n=>path.parse(n).name)]) {
  const f=R+name+'.png'
  if (!exists(f)||items.some(i=>i.a===f)) continue
  add('待接入',name,f,exists(R+name+'.tres')?readFrame(meta(f)):{})
}
add('试装', '贞操带', A+'portrait_chastity_belt.png',readFrame(meta(A+'portrait_chastity_belt.png')))
add('其他图层','铃铛项圈',A+'portrait_bell_collar.png',readFrame(meta(A+'portrait_bell_collar.png')))
add('特写','拉珠',A+'beads.png',{},A+'beads_white.png')
// The source sheet packs black and white side by side. Skin uses a single plate.
for(const [stem,label,w,h] of [['bead_sizes','拉珠 · 大小',420,270],['bead_backing','拉珠 · 底图',210,460]]){
  const f=A+stem+'.png'
  add('特写',label,f,{crop:[0,0,w,h],whiteCrop:[w,0,w,h]},f)
}
add('特写','肛勾',A+'anal_hook.png')
add('其他图层','插入式震动棒',A+'insert_solo.png')
for(const grade of [2,3,4]){
  add('其他图层','插入式震动棒 · 股绳 '+grade,A+'insert_rope_'+grade+'.png')
  add('其他图层','插入式震动棒 · 皮带 '+grade,A+'insert_belt_'+grade+'.png')
}
for(const [i,t] of meta(A+'portrait_mouth_plug.png').split('[sub_resource').slice(1).entries())
  add('试装','口部配件 '+(i+1),A+'portrait_mouth_plug.png',readFrame(t))
const sets={
  '基础立绘':{hero_base:'站姿',hero_unbound:'双臂自由',title_character:'标题画面',hero_latex_suit:'乳胶全身拘束衣 · 正面',hero_latex_suit_black:'黑色乳胶全身拘束衣 · 正面',hero_latex_suit_back:'乳胶全身拘束衣 · 背面',jacket:'拘束衣',jacket_light:'拘束衣 · 上身解开',jacket_open:'拘束衣 · 手腕解开',prayer_armbinder:'背祷式单手套'},
  '绳缚':{portrait_rope_back_japanese:'日式后手',portrait_rope_back_prayer:'后手观音',portrait_rope_back_straight:'直臂后手',portrait_rope_front:'上身绳',portrait_rope_legs:'腿绳',portrait_rope_crotch:'股绳'},
  '动作图集':{fall_atlas:'摔倒',leg_atlas:'腿部挣扎',arm_atlas:'手臂挣扎',recline_atlas:'仰躺 · 皮带',rope_climax_atlas:'仰躺 · 绳缚',raised_feet:'抬腿',armbinder_atlas:'单手套',armbinder_leather:'单手套 · 替换层',unbound_atlas:'自由站姿 · 背面'},
  '腿脚':{portrait_legs:'腿带 · 红',portrait_legs_black:'腿带 · 黑',portrait_legs_navy:'腿带 · 蓝',portrait_ankle_cuffs:'脚踝皮铐',portrait_ankle_cuffs_navy:'脚踝皮铐 · 蓝',portrait_ankle_shackles:'金属踝铐',portrait_high_heels:'高跟鞋',portrait_high_heels_navy:'高跟鞋 · 蓝',portrait_toe_cuffs:'趾铐',portrait_spread_feet:'双脚分开'},
  '其他图层':{garter_front_arms:'吊带 · 前手',garter_back_arms:'吊带 · 后手',portrait_eggs:'跳蛋',portrait_rings:'乳环',portrait_tension_rings:'牵拉乳环',portrait_expressions:'表情',portrait_bit:'口衔',portrait_mark:'印记',portrait_mark_unbound:'印记 · 自由站姿'},
  '原始图集':{portrait_layers:'肩带与腰带',portrait_chest:'胸带',portrait_navy:'蓝色皮带',portrait_face:'头部与项圈',standing_legs:'站姿 · 腿带',standing_cuffs:'站姿 · 脚踝皮铐',standing_shoes:'站姿 · 高跟鞋与踝铐'}
}
for (const [group,names] of Object.entries(sets)){
  for(const [stem,title] of Object.entries(names)){
    const f=[A+stem+'.png', A+'qte/'+stem+'.webp',A+'qte/'+stem+'.png','pixel_top/'+stem+'.png'].find(exists)
    if(!f) throw new Error(stem)
    if(stem==='fall_atlas') add(group,'摔倒 · 衣装',f,{crop:[788,0,275,950]})
    add(group,title,f)
  }
}
for (const sheet of ['layers','chest','face','navy']) {
  const f=A+'portrait_'+sheet+'.png'
  for (const text of meta(f).split('[sub_resource').slice(1)){
    const id=text.match(/id="([^"]+)"/)?.[1]
    if(id) frames[id]={f,...readFrame(text)}
  }
}
for(const [suffix,colour] of [['','红'],['Black','黑'],['Navy','蓝']]){
  for(const [id,label] of Object.entries({ArmsLow:'上胸带',ArmsHigh:'双胸带',ArmsFull:'肩带组合',Chest:'下胸带',ChestFull:'下胸带 · 组合',Belt:'股间皮带',BeltFull:'股间皮带 · 组合',Collar:'项圈'})){
    const {f,crop,pos}=frames[id+suffix]
    add('皮带',label+' · '+colour,f,{crop,pos})
  }
}
for(const dir of [A,R])for(const fabric of ['pearl/','skin/']){
  for(const n of files(dir+fabric))if(!listed.has(dir+fabric+n))throw new Error('请为新素材指定原图和名称 '+dir+fabric+n)
}
const groups=['待接入','试装','基础立绘','皮带','绳缚','腿脚','动作图集','特写','其他图层','原始图集']
items.sort((a,b)=>groups.indexOf(a.group)-groups.indexOf(b.group))
for(const item of items) item.key=path.parse(item.a).name+(item.crop?'_'+item.crop.join('_'):'')
if (new Set(items.map(i=>i.key)).size!==items.length) throw new Error('重复条目')
fs.writeFileSync(path.join(__dirname,'图录.js'),'window.plates = '+JSON.stringify(items,null,1)+';\n')
console.log(items.length+' 项，白衣、肉丝各 '+listed.size/2+' 张对照贴图')
