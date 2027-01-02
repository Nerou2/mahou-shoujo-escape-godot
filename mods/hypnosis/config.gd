extends RefCounted

const FLOOR_SHARE := 0.30
const FLOOR_GAIN := 30
const DRONE_PERCENT := 15
const DRONE_GAIN := 10
const ELITE_GAIN := 20
const LIMIT := 100
const RESIST_PER_POINT := 8
const FACE_LEVELS := [20, 60, 100]
# Empty sources accept every source. Weight is relative within the eligible pool.
const SOURCES := [&"visor", &"floor", &"drone", &"elite"]
const PERIOD := 10.0
const EFFECT_CAP := 60
const DEFAULT_GAIN := 10
const PLEASURE_GAIN := 10.0
const LATE_START := 60
# Move half a percentage point per additional level from effects into gain.
const LATE_TRANSFER_BP := 50
const TRAP_RADIUS := 64.0
const TRAP_WALK_SECONDS := 3.0
const COOLDOWNS := {&"greet":10.0, &"bow":30.0, &"trap_walk":30.0}
const RETIRED := {&"approach":100}
const EFFECTS := {
	&"seal": {
		"name":"认知扭曲-眼罩", "level":20, "sources":[], "weight":1, "requires_visor":true,
		"description":"诶？有戴着什么东西吗？", "mechanic":"无法主动脱下催眠眼罩。",
	},
	&"toys": {
		"name":"常识改变-玩具", "level":100, "sources":[], "weight":1,
		"description":"只是普通的装饰品而已", "mechanic":"无法主动脱下敏感部位的装备。",
	},
	&"etiquette": {
		"name":"常识改变-礼仪", "level":60, "sources":[], "weight":1,
		"description":"淑女不能随意奔跑", "mechanic":"无法跑步。",
	},
	&"mana": {
		"name":"暗示-魔力放出", "level":20, "sources":[], "weight":1,
		"description":"魔力是这样用的，对吧？", "mechanic":"快感增加所耗魔力的 50%。",
	},
	&"mana_strong": {
		"name":"暗示-魔力放出（强）", "level":60, "sources":[], "weight":1, "replaces":&"mana",
		"description":"魔力应该这样用", "mechanic":"替换普通版，快感增加所耗魔力的 100%。",
	},
	&"greet": {
		"name":"常识改变-打招呼", "level":20, "sources":[], "weight":1,
		"description":"要打招呼才行", "mechanic":"被发现时停步 1 秒，发出中等噪音。冷却 10 秒。",
	},
	&"bow": {
		"name":"常识改变-敬礼", "level":100, "sources":[], "weight":1,
		"description":"打招呼就是要土下座", "mechanic":"被发现时优先躺下，发出大噪音。冷却 30 秒。",
	},
	&"trap_walk": {
		"name":"暗示-走过去", "level":60, "sources":[], "weight":1,
		"description":"那里得过去看看", "mechanic":"自动走向附近的陷阱，触发后立即停止，最多持续 3 秒。冷却 30 秒。",
	},
	&"hesitate": {
		"name":"暗示·迟疑", "level":60, "sources":[], "weight":1, "chance":25,
		"description":"我要做什么来着", "mechanic":"每次挣扎或滑脱有 25% 概率中断。",
	},
}

static func requires_visor(id: StringName) -> bool:
	return EFFECTS[id].get("requires_visor", false)

static func accepts(rule: Dictionary, source: StringName) -> bool:
	return rule.weight > 0 and (source == &"debug" or rule.sources.is_empty() or source in rule.sources)

static func description(id: StringName) -> String:
	return EFFECTS[id].description + "\n" + EFFECTS[id].mechanic
