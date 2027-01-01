extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const NAMES := {"stamina":"体力消耗", "mana":"魔力消耗", "gain":"快感增长", "decay":"快感消退"}
const LIMIT := 10.0
const STEP := 0.01

static var stamina := 1.0
static var mana := 1.0
static var gain := 1.0
static var decay := 1.0

static func bounded(value: float) -> float:
	return roundf(clampf(value, 0.0, LIMIT) * 100.0) / 100.0 if is_finite(value) else 1.0

static func configure(values: Dictionary) -> void:
	if not Mode.allows_panel(): values = {}
	stamina = bounded(values.get("stamina", 1.0))
	mana = bounded(values.get("mana", 1.0))
	gain = bounded(values.get("gain", 1.0))
	decay = bounded(values.get("decay", 1.0))

# 原版法术和装填按整数计费。先将倍率换算为整数百分比，最后再向上取整。
static func mana_cost(base: float) -> int:
	return ceili(maxf(0.0, base) * roundi(mana * 100.0) / 100.0)
