extends RefCounted

const K9Terms = preload("res://mods/k9/k9_terms.gd")

const GROUPS = ["体能限制","拘束规格","感官负荷","魔法干扰","警备部署","厂区管制","陷阱强化","收押规格"]
const RULES = {
	K9Terms.KEY: K9Terms.RULE,
	"weak":[0,"手臂乏力","手部受缚时，力量降低 %s",[["1点","1"],["2点","2"],["3点","3"],["4点","4"]]],
	"clumsy":[0,"步履不稳","腿部受缚时，灵巧降低 %s",[["1点","1"],["2点","2"],["3点","3"],["4点","4"]]],
	"slow":[0,"出手迟缓","近身打和飞踢的攻击间隔延长 %s",[["15%","1"],["30%","2"]]],
	"capacity":[0,"体力透支","体力上限降低 %s",[["10%","1"],["20%","2"],["30%","3"],["40%","4"]]],
	"rest":[0,"恢复迟缓","体力自然恢复速度降低 %s",[["15%","1"],["30%","2"],["45%","3"],["60%","4"],["75%","5"]]],
	"weight":[1,"加重配件","每件腿部拘束具使移速降低 %s，最多计 4 件",[["3%","1"],["5%","2"]]],
	"effort":[1,"费力挣脱","挣扎和滑脱消耗的体力增加 %s",[["20%","1"],["40%","2"],["60%","3"],["80%","4"],["100%","5"]]],
	"tough":[1,"加厚材质","新佩戴的拘束具耐久提高 %s",[["20%","1"],["40%","2"],["60%","3"],["80%","4"],["100%","5"]]],
	"grip":[1,"防滑内衬","滑脱伤害降低 %s",[["15%","1"],["30%","2"],["45%","3"],["60%","4"]]],
	"tight":[1,"紧密缝制","挣扎伤害降低 %s",[["15%","1"],["30%","2"],["45%","3"],["60%","4"]]],
	"retighten":[1,"自动收紧","高潮后，一件松动的拘束具回复 5% 耐久，每轮限 2 次",[["开启","2"]]],
	"drain":[2,"虚脱","高潮时额外消耗 %s 体力",[["5点","1"],["10点","2"]]],
	"sensitive":[2,"敏感体质","快感上限降低 %s",[["10%","1"],["20%","2"]]],
	"retain":[2,"余温","高潮后保留快感上限的 %s",[["10%","1"],["20%","2"]]],
	"buildup":[2,"逐渐敏感","每次高潮后快感获取增加 5%，最多增加 %s，收押后清零",[["15%","1"],["25%","2"]]],
	"arms":[2,"手软","高潮后 10 秒内，挣扎速度降低 %s",[["20%","1"],["35%","2"]]],
	"legs":[2,"腿软","高潮后 10 秒内，移速降低 %s",[["15%","1"],["25%","2"]]],
	"recharge":[2,"动能回收","施法成功后，消耗魔力的 %s 转为一件运行中装备的电量",[["25%","1"],["50%","2"]]],
	"chant":[3,"咏唱迟滞","非瞬发法术的咏唱时间延长 %s",[["20%","1"],["40%","2"],["60%","3"],["80%","4"],["100%","5"]]],
	"shared":[3,"法术干扰","施法成功后，其他法术停用 %s",[["2秒","1"],["4秒","2"]]],
	"cooldown":[3,"魔力滞留","法术冷却时间延长 %s",[["20%","1"],["40%","2"],["60%","3"],["80%","4"],["100%","5"]]],
	"feedback":[3,"神经错位","施法成功后，消耗魔力的 %s 转为快感",[["25%","1"],["50%","2"]]],
	"mark":[3,"纹印残留","陷阱施加的淫纹持续时间延长 %s",[["50%","1"],["100%","2"]]],
	"chase":[4,"高速巡卫","无人机和拘束盒的追击速度提高 %s",[["10%","1"],["20%","2"],["30%","3"],["40%","4"],["50%","5"]]],
	"sight":[4,"扩大搜索","无人机和拘束盒的视距增加 %s",[["15%","1"],["30%","2"],["45%","3"],["60%","4"],["75%","5"]]],
	"search":[4,"持续追踪","敌人跟丢目标后，多搜索 %s",[["5秒","1"],["10秒","2"],["20秒","3"],["30秒","4"]]],
	"drones":[4,"增派巡卫","起始房间外增派 %s 普通无人机",[["1台","2"],["2台","3"]]],
	"repair":[4,"快速检修","普通敌人的首次维修时间缩短 %s",[["20%","1"],["40%","2"]]],
	"elite":[4,"优先抢修","精英敌人的首次维修时间缩短 %s",[["30%","1"],["50%","2"]]],
	"echo":[4,"回响","你发出的声音传得更远，范围增加 %s",[["25%","1"],["50%","2"],["75%","3"],["100%","4"]]],
	"alarm":[4,"开锁警报","每次收押后，首次手动开锁成功会引来无人机",[["开启","2"]]],
	"dark":[5,"照明不足","视野半径缩小 %s",[["15%","1"],["25%","2"]]],
	"map":[5,"导航离线","关闭小地图和放大地图，保留任务目标",[["开启","2"]]],
	"floor":[5,"地面湿滑","移动时摔倒积蓄增加 %s",[["20%","1"],["40%","2"],["60%","3"],["80%","4"]]],
	"chest":[5,"箱盖机关","首次开补给箱有 %s 几率触发拘束机关，每轮限 2 次",[["10%","1"],["20%","2"]]],
	"traps":[6,"加密布防","地板陷阱数量增加 %s",[["25%","1"],["50%","2"],["75%","3"],["100%","4"],["150%","5"]]],
	"hidden":[6,"隐蔽布防","压板、绊线和红外线更难察觉，远处的压板更淡",[["开启","1"]]],
	"plate_range":[6,"灵敏压板","地板陷阱触发范围扩大 %s",[["15%","1"],["30%","2"],["50%","3"]]],
	"rearm":[6,"自动复位","压板和绊线触发 %s 后复位",[["120秒","2"],["60秒","3"],["30秒","4"]]],
	"chain":[6,"连锁机关","触发陷阱时，有 %s 几率追加另一种陷阱效果",[["20%","2"],["40%","3"],["60%","5"]]],
	"ambush":[6,"布防升级","压板优先布置在门口、箱柜前和走廊拐角",[["开启","3"]]],
	"signal":[6,"信号上传","触发陷阱会引来附近的巡卫",[["开启","2"]]],
	"tamper":[6,"防拆装置","替身触发的陷阱仍然有效",[["开启","2"]]],
	"mask":[7,"遮蔽视线","佩戴眼罩",[["开启","3"]]],
	"harness":[7,"禁止咏唱","佩戴马具口球",[["开启","2"]]],
	"sleeve":[7,"双臂封锁","佩戴%s",[["单手套","3"],["加固单手套","5"]]],
	"heels":[7,"步履维艰","佩戴上锁的高跟鞋",[["开启","3"]]],
	"shackles":[7,"重型镣铐","%s换成金属镣铐",[["手腕","2"],["手腕和脚踝","4"]]],
	"finger":[7,"指尖封锁","佩戴手指铐",[["开启","2"]]],
	"suit":[7,"全身封闭","佩戴全身拘束衣%s",[["Ⅰ型","4"],["Ⅱ型","6"]]],
	"snug":[7,"超额收紧","初始紧度提高 %s",[["10%","1"],["20%","2"],["30%","3"]]],
	"padlocks":[7,"严格上锁","为%s可上锁的装备加锁",[["随机 2 件","2"],["随机 4 件","3"],["全部","5"]]],
	"grade":[7,"特制材料","初始拘束具等级提高 %s",[["1 级","2"],["2 级","4"]]],
	"extra":[7,"额外配发","随机追加 %s拘束具",[["1 件","1"],["2 件","2"],["3 件","3"]]],
	"repeat":[7,"标准化收押","每次收押时重新配发所选装备并应用规格",[["开启","3"]]],
	"weak_start":[7,"虚弱苏醒","初始体力为上限的 %s",[["50%","1"],["20%","2"]]],
	"empty_mana":[7,"魔力枯竭","初始魔力为 0",[["开启","2"]]],
	"no_cargo":[7,"身无长物","无法从仓库带入物品",[["开启","2"]]],
	"permanent_mark":[7,"永久淫纹","整局快感增量 ×1.5",[["开启","5"]]],
	"early":[7,"突击检查","首次查房提前至 %s后",[["60 秒","2"],["30 秒","3"]]],
}
const DRAFT_SEED := &"opening_seed"
const PENDING := &"pending_terms"
static var modifiers := {}
static var active := {}
static var opening := {}
static var counters := {}
static var danger := 0

static func description(key: String, level := 0) -> String:
	var rule: Array=RULES[key]
	var amounts := PackedStringArray()
	for i in rule[3].size():
		if level==0 or level==i+1: amounts.append(rule[3][i][0])
	return rule[2].replace("%s"," / ".join(amounts))

static func points(selection: Dictionary) -> int:
	var total := 0
	for key in selection:
		total += int(RULES[key][3][selection[key]-1][1])
	return total

const STEP := 5

const ALERT_STEPS := {20:2,40:5,70:17,90:4,100:5}

static func alert_points(alert: int) -> int:
	var score := floori(alert/10.0)*5
	for threshold in ALERT_STEPS:
		if alert>=threshold: score+=ALERT_STEPS[threshold]
	return score

static func effective(raw: int, hardcore: bool) -> int:
	return raw+40 if hardcore else raw

# Archived rows without a score predate snapshots and used the original multiplier.
static func settlement_danger(row: Dictionary, new_run := false) -> int:
	if row.get("danger") is int: return maxi(0,row.danger)
	if not valid(row.get("terms")): return 0
	var opening = row.get("alert_danger",0)
	if not opening is int: return 0
	var raw := points(row.terms)+int(opening)
	var hard: bool = row.get("hard",false)==true
	if hard and not new_run: return raw*2
	return effective(raw,hard)

# Cumulative gains in basis points before the common and uncommon reserves.
static func bonus(score: int) -> Vector2i:
	@warning_ignore("integer_division")
	var steps := maxi(0,score) / STEP
	var rare := steps*150
	for threshold in [4,8,12,16,20]:
		rare += maxi(0,steps-threshold)*50
	return Vector2i(steps*300,rare)

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not K9Terms.compatible(data): return false
	for key in data:
		if not RULES.has(key) or not data[key] is int or data[key]<1 or data[key]>RULES[key][3].size(): return false
	return true

static func install(selection := {}, progress := {}) -> void:
	opening = selection.duplicate()
	danger = points(opening)
	counters = progress.duplicate()
	_apply(selection)

static func edit_run(selection: Dictionary) -> void:
	if not preload("res://factory/build_mode.gd").allows_panel() or not valid(selection): return
	_apply(selection)

# 暂时关闭条例不清空已经触发的次数。存档只记录开局条例认可的进度。
static func saved_counters() -> Dictionary:
	var result := {}
	for key in counters:
		var used := mini(counters[key], limit(key, opening))
		if used > 0: result[key] = used
	return result

static func _apply(selection: Dictionary) -> void:
	modifiers.clear()
	for key in selection:
		var text: String = RULES[key][3][selection[key]-1][0]
		if key in ["search","rearm"]: modifiers[key]=float(text.trim_suffix("秒"))
		if text.ends_with("%"): modifiers[key]=float(text.trim_suffix("%"))/100.0
	active = selection.duplicate()

static func rank(key: String) -> int:
	return active.get(key,0)

static func factor(key: String) -> float:
	return modifiers.get(key,0.0)

static func count(key: String) -> int:
	if not preload("res://factory/build_mode.gd").allows_panel(): return counters.get(key,0)
	return mini(counters.get(key,0),limit(key,active))

static func limit(key: String, selection: Dictionary) -> int:
	if not selection.has(key): return 0
	match key:
		"retighten","chest": return 2
		"alarm": return 1
		"buildup": return 3 if selection[key]==1 else 5
	return 0

static func use(key: String) -> bool:
	if count(key)>=limit(key,active): return false
	counters[key] = count(key)+1
	return true
