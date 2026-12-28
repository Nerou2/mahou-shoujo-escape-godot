extends RefCounted

# One ID per skill. Tape rarity and learned rank are independent.
const Firearm := preload("res://player/magic_firearm.gd")
const MIRACLE_SECONDS := [0.0,10.0,12.5,15.0]
const BASE_SLOTS := 3
const MAX_SLOTS := 18
const MAX_EXTRA := MAX_SLOTS - BASE_SLOTS
const THRESHOLDS := [1,5,13]
const UNCOMMON_THRESHOLDS := [1,4,9]
const RARE_THRESHOLDS := [1,3,6]
const RARE := [&"toes",&"endurance",&"lucid",&"pyramid",&"contortion",&"luck",&"speaker",&"ecstasy",&"firearms",&"ever_sight",&"charged_burst"]
const BURST_SECONDS := [0.0, 10.0, 5.0, 3.0]
const BURST_POWER := 10
const BURST_MAX_AREA := 4

static func burst_power(charge: float) -> float:
	return lerpf(1.0, BURST_POWER, charge)

const SIGHT_DRAIN := [0, 2, 1, 0]
const TOE_BONUS := [0,1,2,5]
const SLIP_PER_DEX := [0.0,0.005,0.01,0.02]
const COMMON := [&"home",&"swift",&"eye",&"sense",&"reserve",&"breath",&"blade",&"power",&"plumber",&"bolt_mastery"]
const UNCOMMON := [&"affinity",&"current",&"focus",&"stride",&"patience",&"wave",&"balance",&"projection"]
const STACKING := [&"reserve",&"eye",&"sense",&"affinity",&"wave",&"toes",&"luck",&"projection",&"speaker",&"ecstasy",&"miracle"]
const GROUPS := [COMMON,UNCOMMON,RARE + [&"miracle"]]
const CONVERSION := [0.0,0.25,0.5,1.0]
const FOCUS_RECOVERY := [1.0,0.3,0.6,0.6]
const SPRINT_COST := [1.0,0.75,0.5,0.5]
const NAMES := {
	&"home":"蹲蹲", &"swift":"身轻如燕", &"eye":"神龙之眼", &"sense":"强化感知",
	&"reserve":"早有准备", &"breath":"呼吸法", &"blade":"强化魔力刃", &"power":"力大无穷",
	&"affinity":"魔力亲和", &"current":"电流相生", &"focus":"战斗专注", &"stride":"寒泥挪燕步", &"patience":"这里要忍住",
	&"wave":"波动拳", &"balance":"平衡极佳",
	&"toes":"足趾灵活", &"endurance":"耐绑王", &"lucid":"玲珑心", &"pyramid":"金字塔符文",
	&"contortion":"缩骨术", &"luck":"小福星", &"projection":"替身术增强", &"speaker":"自带音响", &"plumber":"水管工", &"ecstasy":"性爱魔法？", &"firearms":"时代变了", &"miracle":"变身",
	&"bolt_mastery":"魔法弹精通", &"ever_sight":"常驻感知", &"charged_burst":"蓄力爆发"
}
const COST := {&"home":1,&"swift":1,&"eye":2,&"sense":2,&"reserve":1,&"breath":2,&"blade":1,&"power":1,&"plumber":1,&"bolt_mastery":1,
	&"ever_sight":3, &"charged_burst":3,
	&"affinity":2,&"current":3,&"focus":2,&"stride":1,&"patience":2,&"wave":1,&"balance":2,&"projection":2,
	&"toes":2,&"endurance":2,&"lucid":2,&"pyramid":1,&"contortion":3,&"luck":1,&"speaker":1,&"ecstasy":4,&"firearms":3,&"miracle":0}
const BOLT_BONUS := [0,1,2,2]
const PROJECTION_SECONDS := 30.0
# Rank three pays this many times the mana to cut without a knife.
const DIRECT_BLADE_COST := 2
static var _blade: Resource = preload("res://player/blade_spell.tres")
const RANKS := {
	&"reserve":["开局时，身旁随机掉落一件普通消耗品。","额外掉落一件随机罕见消耗品。","再掉落一根锐利的针，耐久 1/1，可刺破Ⅱ型拘束衣。"],
	&"miracle":["星辉满时变身，回满体力和魔力。\n行动不受拘束，力量、灵巧、法力各 +3。","免疫新增拘束，瞬发法术，\n魔力消耗减半。","可施放星光终幕，贯穿造成 200 伤害，\n解除 3 件未上锁的拘束具，结束变身。"],
	&"ecstasy":["快感不足一半时，越低越难施法。","高潮时损失的魔力减半。","高潮后获得「大贤者」，上限 1 层。\n下次施法不限部位，必定成功。"],
	&"plumber":["本局多生成 1 条通风管道。","本局多生成 2 条通风管道。","本局多生成 2 条通风管道。发现通风口时，显示出口房间。"],
	&"speaker":["战败后播放《关羽之歌》至收押完毕。","近身打附带随机肘击音效。","战斗中，体力 ≤25% 时播放《雨爱》。"],
	&"projection":["替身持续时间增加 %d 秒。" % PROJECTION_SECONDS,"可在自身 1.5 米内放置替身。","点选替身，可控制它在自身 3 米内移动。触发陷阱后替身消失。"],
	&"toes":["脚趾自由时，可用脚上的工具解开能碰到的手部拘束。脚趾敏感度 +1。","脚趾自由且能碰到手部时，挣扎的基础力量和灵巧翻倍。脚趾敏感度再 +1。","脚趾自由时可代替手施法。脚趾敏感度再 +3。"],
	&"luck":["震动装备只使用特殊频率。","成功率高于 75% 的法术必定成功。","箱柜中稀有物品的出现几率 +5%。"],
	&"wave":["可切换远程波动拳，冷却 1.5 秒。与炮弹相撞时一同消失。","近战命中时击退敌人。","强化每拳消耗 10 魔力，伤害 +50%，击退更远。挡下首发后伤害减半，挡下第 2 发后消失。"],
	&"affinity":["吸收魔力漩涡的速度翻倍。","地图上多出 5 个魔力漩涡。","所有魔力恢复量 +20%。"],
	&"eye":["背后的挂钩也会显示。","视野内的墙缝自动显现。","显示视野内敌人的随身物品。"],
	&"sense":["感知术指向视野外最近的未知魔力漩涡。","感知术追踪视野外最近的敌人 10 秒。","感知术指向视野外最近的未知保险柜。"],
	&"breath":["堵嘴时，呼吸法失效。","堵嘴但呼吸顺畅时，体力恢复 +12.5%。","堵嘴但呼吸顺畅时，加成不减。「呼吸不畅」时，呼吸法失效。"],
	&"blade":["魔力小刀可切割 %d 次。","魔力小刀可切割 %d 次。","魔力刃消耗翻倍，可直接切割 %d 次，不占道具栏。"]
}

static func blade_uses(rank: int) -> int:
	return _blade.uses + mini(2, rank)

static func group(id: StringName) -> int:
	return 2 if id in GROUPS[2] else (1 if id in UNCOMMON else 0)

static func thresholds(id: StringName) -> Array:
	return [THRESHOLDS,UNCOMMON_THRESHOLDS,RARE_THRESHOLDS][group(id)]

static func level(count: int, id := &"") -> int:
	var result := 0
	for threshold in thresholds(id):
		if count >= threshold: result += 1
	return result

static func progress(count: int, id := &"") -> String:
	var rank := level(count,id)
	var goals := thresholds(id)
	if rank == 3: return "已满级"
	var previous: int = goals[rank-1] if rank else 0
	return "%d / %d" % [count-previous,goals[rank]-previous]

# The skill page shows these conditions once above all three ranks.
const CONTEXT := {
	&"charged_burst":"锁定「魔力爆发」，占 1 个法术栏。按住蓄力，可提前松开瞄准，点击目标位置引爆。",
	&"ever_sight":"施放感知术可持续探查视野，再按一次关闭。",
	&"miracle":"每局首次击败铁男获得 1 盘「变身」录像带。首次解锁时立即变身。",
	&"firearms":"满 4 个法术位时，魔法枪械替代近身打。\n至少留空 4 格，空位越多，弹量越大。",
	&"focus":"战斗中，体力恢复不会被打断。",
	&"home":"仅在旧工具间和员工休息室生效。",
	&"lucid":"适用于法术、控物、飞踢和远程波动拳。",
	&"contortion":"戴上拘束具时生效。"
}

static func description(id: StringName, rank: int) -> String:
	return String(TranslationServer.translate(CONTEXT.get(id,""))) + String(TranslationServer.translate(rank_effect(id,rank)))

static func rank_effect(id: StringName, rank: int) -> String:
	match id:
		&"charged_burst":
			if rank == 3:
				return "%d 秒蓄满后自动瞄准，失去行动能力时保留满蓄。耗魔减半，最高 %d 倍伤害、%d 倍面积。" % [BURST_SECONDS[rank], BURST_POWER, BURST_MAX_AREA]
			var text := "%d 秒蓄满，伤害最高 %d 倍。" % [BURST_SECONDS[rank], BURST_POWER]
			text += "持续耗魔，最多消耗 %d 倍魔力。" % BURST_POWER if rank == 1 else "耗魔减半。"
			return text
		&"ever_sight":
			if rank == 3: return "开启和维持感知术均不消耗魔力。"
			return String(TranslationServer.translate("开启消耗照常，随后每秒消耗 %d 点魔力。魔力耗尽时自动关闭。")) % SIGHT_DRAIN[rank]
		&"miracle": return String(TranslationServer.translate("持续 %s 秒。")) % String.num(MIRACLE_SECONDS[rank],1) + String(TranslationServer.translate(RANKS[id][rank-1]))
		&"firearms": return Firearm.effect(rank)
		&"stride":
			var saving := String(TranslationServer.translate("加速跑、跳的额外体力消耗 −%d%%。")) % roundi(100 * (1 - SPRINT_COST[rank]))
			return saving + (String(TranslationServer.translate("加速时不会摔倒，高潮除外。")) if rank == 3 else "")
		&"focus":
			var rate := String(TranslationServer.translate("体力恢复速度为平时的 %d%%。")) % roundi(FOCUS_RECOVERY[rank]*100)
			return rate + (String(TranslationServer.translate("每场战斗自动闪避 1 次。")) if rank == 3 else "")
		&"endurance": return String(TranslationServer.translate("每件拘束具增加 %d 点体力上限。")) % (2*rank)
		&"lucid": return String(TranslationServer.translate("冷却时间 −%d%%。")) % (10*rank)
		&"pyramid": return "收押时保留所有可用道具栏里的物品。" if rank==3 else String(TranslationServer.translate("收押时随机保留 %d 栏物品，仅限可用的道具栏。")) % rank
		&"contortion": return String(TranslationServer.translate("每点灵巧增加 %s%% 初始滑脱进度。")) % str(SLIP_PER_DEX[rank]*100)
		&"balance": return String(TranslationServer.translate("摔倒值积累速度 −%d%%。")) % (20*rank)
		&"current": return String(TranslationServer.translate("震动装备所耗电量的 %d%% 转为魔力。")) % roundi(100*CONVERSION[rank])
		&"patience": return String(TranslationServer.translate("快感上限 +%d。")) % (20*rank)
		&"home": return String(TranslationServer.translate("力量和灵巧各 +%d，体力上限 +%d。")) % [rank,10*rank]
		&"swift": return String(TranslationServer.translate("移动速度 +%d%%。")) % (5*rank)
		&"power": return String(TranslationServer.translate("基础力量 +%d。")) % rank
		&"bolt_mastery": return String(TranslationServer.translate("魔法弹基础伤害 +%d。")) % BOLT_BONUS[rank] + (String(TranslationServer.translate("可向任意方向瞄准。")) if rank == 3 else "")
		# The caller translates the finished sentence.
		&"blade": return RANKS[id][rank-1] % blade_uses(rank)
	return RANKS[id][rank-1]

static func cost(loadout: Dictionary) -> int:
	var used := 0
	for id in loadout: used += COST[id]
	return used

static func valid(loadout: Variant, extra: Variant, legacy := false) -> bool:
	var limit := 30 if legacy else MAX_EXTRA
	if not extra is int or extra < 0 or extra > limit or not loadout is Dictionary: return false
	for id in loadout:
		if not NAMES.has(id) or not loadout[id] is int or loadout[id] not in [1,2,3]: return false
	return cost(loadout) <= BASE_SLOTS + extra
