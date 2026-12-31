extends RefCounted

const K9Terms = preload("res://mods/k9/k9_terms.gd")

const GROUPS = ["体能限制","拘束规格","感官负荷","魔法干扰","警备部署","厂区管制","陷阱强化","收押规格"]
const RULES = {
	K9Terms.KEY: K9Terms.RULE,
	"weak":[0,"手臂乏力","手部受缚时，力量降低 %s",[["1点","1"],["2点","2"],["3点","3"],["4点","4"]]],
	"clumsy":[0,"步履不稳","腿部受缚时，灵巧降低 %s",[["1点","1"],["2点","2"],["3点","3"],["4点","4"]]],
	"slow":[0,"出手迟缓","近身打和飞踢的攻击间隔延长 %s",[["15%","0.5"],["30%","1"]]],
	"capacity":[0,"体力透支","体力上限降低 %s",[["10%","1.5"],["20%","2.5"],["30%","3.5"],["40%","5"]]],
	"rest":[0,"恢复迟缓","体力自然恢复速度降低 %s",[["15%","1"],["30%","2"],["45%","3.5"],["60%","4.5"]]],
	"weight":[1,"加重配件","每件腿部拘束具使移速降低 %s，最多计 4 件",[["3%","1.5"],["5%","2.5"]]],
	"effort":[1,"费力挣脱","挣扎和滑脱的体力消耗增加 %s",[["25%","1"],["50%","2"],["75%","3"]]],
	"tough":[1,"加厚材质","新佩戴的拘束具耐久 +%s",[["20%","1"],["40%","2"],["60%","3.5"]]],
	"grip":[1,"防滑内衬","滑脱伤害降低 %s",[["15%","1"],["30%","1.5"],["45%","2.5"],["60%","3"]]],
	"tight":[1,"紧密缝制","挣扎伤害降低 %s",[["15%","1"],["30%","2.5"],["45%","3.5"],["60%","5"]]],
	"retighten":[1,"自动收紧","高潮后，最近松动的一件拘束具回退 5% 滑脱进度，每轮限 2 次",[["开启","0.5"]]],
	"tag":[1,"防拆标签","收押时标记 %s拘束具。挣断或切断后，巡卫会到你当时的位置查看",[["1 件","1"],["3 件","3"]]],
	"brace_noise":[1,"支架松动","借固定挂钩滑脱或借拉手挣扎时，取得进展就会发出%s",[["中等响声","1"],["较大响声","2"]]],
	"extra_pin":[1,"双层锁芯","撬拘束具上的普通锁时，要多对准一次蓝条",[["开启","1"]]],
	"drain":[2,"虚脱","高潮时额外消耗 %s 体力",[["5点","1"],["10点","1.5"]]],
	"sensitive":[2,"敏感体质","快感上限降低 %s",[["10%","1"],["20%","2"]]],
	"retain":[2,"余温","高潮后保留快感上限的 %s",[["10%","0.5"],["20%","1"]]],
	"buildup":[2,"逐渐敏感","每次高潮后，快感获取增加 %s，最多叠加 3 次，收押后清零",[["5%","0.5"],["8%","1.5"]]],
	"arms":[2,"手软","高潮后 10 秒内，挣扎速度降低 %s",[["20%","0.5"],["35%","1"]]],
	"legs":[2,"腿软","高潮后 10 秒内，移速降低 %s",[["15%","0.5"],["25%","1.5"]]],
	"spare_cell":[2,"备用电池","每件震动装备首次耗尽电量时，自动充电 %s，收押后重置",[["15%","1"],["30%","2"]]],
	"chant":[3,"咏唱迟滞","非瞬发法术咏唱时间 +%s",[["20%","1"],["40%","1.5"],["60%","2.5"],["80%","3.5"],["100%","4"]]],
	"shared":[3,"法术干扰","施法成功后，其他法术停用 %s",[["2秒","1.5"],["4秒","3"]]],
	"cooldown":[3,"魔力滞留","法术冷却时间延长 %s",[["20%","1"],["40%","1.5"],["60%","2.5"],["80%","3.5"],["100%","4"]]],
	"feedback":[3,"神经错位","施法成功后，所耗魔力的 %s 转为快感",[["25%","1"],["50%","2"]]],
	"spell_trace":[3,"施法追踪","10 秒内在同一地点成功施法两次会引来巡卫，冷却 20 秒",[["开启","2"]]],
	"pocket_echo":[3,"空间波动","10 秒内连续存取空间背包，从第二次起发出%s",[["中等响声","1"],["较大响声","2"]]],
	"chase":[4,"高速巡卫","巡卫和铁男的追击速度提高 %s",[["10%","1.5"],["20%","2.5"],["30%","3.5"],["40%","4.5"],["50%","6"]]],
	"sight":[4,"扩大搜索","巡卫和铁男的视距增加 %s",[["15%","1"],["30%","2"],["45%","3"],["60%","4.5"],["75%","5.5"]]],
	"search":[4,"持续追踪","敌人跟丢目标后，多搜索 %s",[["5秒","0.5"],["10秒","1.5"],["20秒","2.5"],["30秒","3"]]],
	"drones":[4,"增派巡卫","起始房间外增派 %s 普通无人机",[["1台","2"],["2台","4"]]],
	"repair":[4,"快速检修","普通敌人的基础维修时间缩短 %s",[["20%","0.5"],["40%","1"]]],
	"elite":[4,"优先抢修","精英敌人的基础维修时间缩短 %s",[["30%","0.5"],["50%","1"]]],
	"echo":[4,"回响","你的声音传播范围 +%s",[["25%","1"],["50%","2"],["75%","3"],["100%","4"]]],
	"alarm":[4,"开锁警报","每次收押后，首次手动开锁成功会引来无人机",[["开启","1.5"]]],
	"zone_check":[4,"跨区复查","放行后首次进入其他巡逻区，免检剩余时间缩短 %s",[["50%","1"],["75%","2"]]],
	"gate_watch":[4,"大门布防","拿到大门钥匙卡后，一台巡卫会改道巡逻大门",[["开启","2"]]],
	"early_iron":[4,"提前唤醒","击毁 %s无人机或拘束盒后，铁男就会苏醒",[["3 台","3"],["1 台","5"]]],
	"barrage":[4,"火力压制","固定炮台跟丢目标或打空弹匣时向原方向连射 %s，每匣一次",[["3 发","1"],["6 发","2"]]],
	"dark":[5,"照明不足","视野半径缩小 %s",[["15%","1.5"],["25%","3"]]],
	"map":[5,"导航离线","小地图和大地图停用，任务目标仍可见",[["开启","2"]]],
	"floor":[5,"落地不稳","跳跃落地时，摔倒积蓄增加 %s",[["40%","1"],["80%","2"]]],
	"chest":[5,"箱盖机关","首次开箱有 %s 几率加绑，无处加绑则发出较大响声，每轮限 2 次",[["10%","0.5"],["20%","1"]]],
	"vent_noise":[5,"风管异响","离开通风管时，出口会发出较大响声",[["开启","1"]]],
	"gate_recheck":[5,"出门复检","通过安检门后，出门时会更换一项检查条件",[["开启","2"]]],
	"gate_verify":[5,"双重核验","大门刷卡后等 8 秒，随身带有档案室资料时只等 2 秒",[["开启","2"]]],
	"traps":[6,"加密布防","地板陷阱数量增加 %s",[["25%","1"],["50%","2"],["75%","2.5"],["100%","3.5"],["150%","4"]]],
	"hidden":[6,"隐蔽布防","压板、绊线和红外线更隐蔽，远处压板更淡",[["开启","1"]]],
	"plate_range":[6,"灵敏压板","地板陷阱触发范围扩大 %s",[["15%","1"],["30%","2"],["50%","2.5"]]],
	"rearm":[6,"自动复位","压板和绊线触发 %s 后复位",[["120秒","1"],["60秒","1.5"],["30秒","2"]]],
	"chain":[6,"连锁机关","陷阱有 %s 几率追加另一种陷阱效果",[["20%","1.5"],["40%","2.5"],["60%","4"]]],
	"ambush":[6,"布防升级","压板优先布置在门口、箱柜前和走廊拐角",[["开启","2.5"]]],
	"line_shift":[6,"红外线升降","红外线每次恢复供电时都会改变高度",[["开启","1"]]],
	"junction":[6,"信号上传","触发无声陷阱后，一台巡卫会到附近路口巡逻 %s",[["20 秒","1.5"],["40 秒","2.5"]]],
	"tamper":[6,"防拆装置","替身触发的陷阱仍然有效",[["开启","0.5"]]],
	"mask":[7,"遮蔽视线","佩戴眼罩",[["开启","3"]]],
	"harness":[7,"禁止咏唱","佩戴马具口球",[["开启","2"]]],
	"sleeve":[7,"双臂封锁","佩戴%s",[["单手套","3"],["加固单手套","5"]]],
	"heels":[7,"步履维艰","佩戴上锁的高跟鞋",[["开启","3"]]],
	"finger":[7,"指尖封锁","佩戴手指铐",[["开启","1"]]],
	"suit":[7,"全身封闭","佩戴全身拘束衣%s",[["Ⅰ型","5"],["Ⅱ型","8"]]],
	"snug":[7,"超额收紧","初始紧度提高 %s",[["10%","0.5"],["20%","1.5"],["30%","2.5"]]],
	"padlocks":[7,"严格上锁","给%s装备上锁",[["最多 2 件","1"],["最多 4 件","2"],["全部可上锁的","4"]]],
	"grade":[7,"特制材料","初始拘束具等级提高 %s",[["1 级","2"],["2 级","4"]]],
	"extra":[7,"额外配发","随机追加 %s拘束具",[["1 件","0.5"],["2 件","1"],["3 件","2"]]],
	"repeat":[7,"标准化收押","每次收押都按所选规格配发装备",[["开启","2"]]],
	"shock_detection":[7,"挣扎检测","戴电击项圈挣扎或滑脱时，放电倒计时继续",[["开启","1"]]],
	"weak_start":[7,"虚弱苏醒","初始体力只有上限的 %s",[["50%","0.5"],["20%","1"]]],
	"empty_mana":[7,"魔力枯竭","初始魔力为 0",[["开启","1"]]],
	"no_cargo":[7,"身无长物","无法从仓库带入物品",[["开启","1"]]],
	"permanent_mark":[7,"永久淫纹","整局快感增量 ×1.5",[["开启","5"]]],
	"early":[7,"突击检查","首次查房提前至 %s后",[["60 秒","1"],["30 秒","2"]]],
}
# Retired tiers are only used to resume or review an earlier run.
const FORMER := {
	"rest":[0,"恢复迟缓","体力自然恢复速度降低 %s",[["15%","1"],["30%","2"],["45%","3.5"],["60%","4.5"],["75%","6"]]],
	"effort":[1,"费力挣脱","挣扎和滑脱的体力消耗 +%s",[["20%","1"],["40%","2"],["60%","3"],["80%","4"],["100%","5"]]],
	"tough":[1,"加厚材质","新佩戴的拘束具耐久 +%s",[["20%","1"],["40%","2"],["60%","3.5"],["80%","4.5"],["100%","6"]]],
	"retighten":[1,"自动收紧","高潮后，一件松动的拘束具回复 5% 耐久，每轮限 2 次",[["开启","0.5"]]],
	"buildup":[2,"逐渐敏感","每次高潮后快感获取增加 5%，最多增加 %s，收押后清零",[["15%","0.5"],["25%","1.5"]]],
	"recharge":[2,"动能回收","施法成功后，所耗魔力的 %s 为一件运行中的装备充电",[["25%","0.5"],["50%","1"]]],
	"mark":[3,"纹印残留","陷阱施加的淫纹持续时间延长 %s",[["50%","0.5"],["100%","1"]]],
	"floor":[5,"地面湿滑","移动时摔倒积蓄增加 %s",[["20%","1"],["40%","2"],["60%","3"],["80%","4"]]],
	"chest":[5,"箱盖机关","首次开补给箱有 %s 几率触发拘束机关，每轮限 2 次",[["10%","0.5"],["20%","1"]]],
	"signal":[6,"信号上传","触发陷阱会引来附近的巡卫",[["开启","1.5"]]],
	"shackles":[7,"重型镣铐","%s换成金属镣铐",[["手腕","1.5"],["手腕和脚踝","3"]]],
	"padlocks":[7,"严格上锁","为%s可上锁的装备加锁",[["随机 2 件","1"],["随机 4 件","2"],["全部","4"]]],
	"shock_detection":[7,"挣扎检测","佩戴电击项圈时，挣扎和滑脱也计入放电时间",[["开启","1"]]],
	"weak_start":[7,"虚弱苏醒","初始体力为上限的 %s",[["50%","0.5"],["20%","1"]]],
}
const ADDED := ["tag","brace_noise","extra_pin","spare_cell","spell_trace","pocket_echo","zone_check","gate_watch","early_iron","barrage","vent_noise","gate_recheck","gate_verify","line_shift","junction"]
const REVISION := 1
static var _old_run := false

static func old_run() -> bool:
	return _old_run

static func rule_for(key: String, former := false) -> Array:
	if former and FORMER.has(key): return FORMER[key]
	return RULES[key]

# Award only tiers the recorded clear actually met. A preset can opt into
# a higher tier, but historical badges must round down.
static func cleared_level(key: String, level: int, former: bool) -> int:
	if not former: return level
	if not RULES.has(key): return 0
	match key:
		"floor": return floori(level * 20.0 / 40.0)
		"effort": return mini(3,floori(level * 20.0 / 25.0))
	return mini(level,RULES[key][3].size())

static func for_new_run(selection: Dictionary, former := false) -> Dictionary:
	var clean := {}
	for key in selection:
		if not RULES.has(key): continue
		var level: int = selection[key]
		if former and key == "floor": level = ceili(level / 2.0)
		clean[key] = mini(level,RULES[key][3].size())
	return clean

const DRAFT_SEED := &"opening_seed"
const PENDING := &"pending_terms"
static var modifiers := {}
static var active := {}
static var counters := {}
static var danger := 0.0

static func description(key: String, level := 0, former := false) -> String:
	var rule := rule_for(key,former)
	var amounts := PackedStringArray()
	for i in rule[3].size():
		if level==0 or level==i+1: amounts.append(TranslationServer.translate(rule[3][i][0]))
	return String(TranslationServer.translate(rule[2])).replace("%s"," / ".join(amounts))

static func points(selection: Dictionary, former := false) -> float:
	var total := 0.0
	for key in selection:
		total += float(rule_for(key,former)[3][selection[key]-1][1])
	return total

const STEP := 5

const ALERT_STEPS := {20:2,40:5,70:12,90:6,100:6}

static func alert_points(alert: int) -> int:
	var score := floori(alert/10.0)*5
	for threshold in ALERT_STEPS:
		if alert>=threshold: score+=ALERT_STEPS[threshold]
	return score

static func effective(raw: float, hardcore: bool) -> float:
	return raw+40 if hardcore else raw

static func whole_score(score: float) -> bool:
	return score==floorf(score)

static func score_text(score: float) -> String:
	return String.num(score,0 if whole_score(score) else 1)

# Rows predating score snapshots used rank as points except for these clauses.
const LEGACY_POINTS := {
	"retighten":[2],"drones":[2,3],"alarm":[2],"map":[2],"rearm":[2,3,4],
	"chain":[2,3,5],"ambush":[3],"signal":[2],"tamper":[2],"mask":[3],
	"harness":[2],"sleeve":[3,5],"heels":[3],"shackles":[2,4],"finger":[2],
	"suit":[4,6],"padlocks":[2,3,5],"grade":[2,4],"repeat":[3],"empty_mana":[2],
	"no_cargo":[2],"permanent_mark":[5],"early":[2,3],K9Terms.KEY:[0,0,0],
}

static func settlement_danger(row: Dictionary, new_run := false) -> float:
	var saved = row.get("danger")
	if saved is int or saved is float: return maxf(0.0,saved)
	var former: bool = row.get("term_revision",REVISION if new_run else 0)==0
	if not valid(row.get("terms"),former): return 0
	var opening = row.get("alert_danger",0)
	if not opening is int: return 0
	var hard: bool = row.get("hard",false)==true
	if new_run: return effective(points(row.terms,former)+opening,hard)
	var raw := int(opening)
	for key in row.terms:
		var level: int = row.terms[key]
		raw += LEGACY_POINTS[key][level-1] if LEGACY_POINTS.has(key) else level
	return raw*2 if hard else raw

# Only loot quality stops advancing. Records and medals retain the full score.
const MAX_QUALITY := 20

static func quality_step(score: float) -> int:
	return clampi(floori(score / STEP),0,MAX_QUALITY)

static func valid(data: Variant, former := false) -> bool:
	if not data is Dictionary or not K9Terms.compatible(data): return false
	for key in data:
		if not RULES.has(key) and not (former and FORMER.has(key)): return false
		if former and key in ADDED: return false
		if not data[key] is int or data[key]<1 or data[key]>rule_for(key,former)[3].size(): return false
	return true

static func install(selection := {}, progress := {}, former := false) -> void:
	_old_run = former
	modifiers.clear()
	for key in selection:
		var text: String = rule_for(key,former)[3][selection[key]-1][0]
		if key in ["search","rearm"]: modifiers[key]=float(text.trim_suffix("秒"))
		if text.ends_with("%"): modifiers[key]=float(text.trim_suffix("%"))/100.0
	if former and selection.has("buildup"): modifiers.buildup = 0.05
	active = selection.duplicate()
	danger = points(active,former)
	counters = progress.duplicate()

static func rank(key: String) -> int:
	return active.get(key,0)

static func factor(key: String) -> float:
	return modifiers.get(key,0.0)

static func count(key: String) -> int:
	return counters.get(key,0)

static func limit(key: String, selection: Dictionary, former := false) -> int:
	if not selection.has(key): return 0
	match key:
		"retighten","chest": return 2
		"alarm": return 1
		"buildup": return 5 if former and selection[key]==2 else 3
	return 0

static func use(key: String) -> bool:
	if count(key)>=limit(key,active,_old_run): return false
	counters[key] = count(key)+1
	return true
