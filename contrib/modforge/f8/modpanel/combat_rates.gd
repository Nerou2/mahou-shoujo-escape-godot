extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const Rates := preload("res://modpanel/actor_rates.gd")
const NAMES := {
	"physical":"体术与武器对敌伤害",
	"magic":"法术对敌伤害",
	"taken":"敌人命中扣除的体力",
}
const LIMIT := Rates.LIMIT
static var _rates := {}

static func bounded(value: float) -> float:
	return Rates.bounded(value)

static func configure(values: Dictionary) -> void:
	_rates.clear()
	if not Mode.allows_panel(): return
	for key in NAMES:
		if values.has(key): _rates[key] = bounded(values[key])

static func rate(key: String) -> float:
	if _rates.is_empty() or not Mode.allows_panel(): return 1.0
	return _rates.get(key, 1.0)
