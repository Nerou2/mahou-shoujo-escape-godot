extends RefCounted

const Patrol := preload("res://factory/patrol.gd")
const Rates := preload("res://modpanel/combat_rates.gd")

# 倍率以百分之一为单位。先做整数乘法，避免浮点误差将 50 × 0.29 的 14.5 舍入为 14。
static func _scaled(damage: int, source: String) -> int:
	var percent := roundi(Rates.rate(source) * 100.0)
	return roundi(damage * percent / 100.0)

# 只在主角打到敌人时换算一次。飞行物保留原始伤害，拦截和读档都不叠加倍率。
static func direct(target: PhysicsBody2D, damage: int, physical: bool, knock_down := false, duration := -1.0) -> int:
	if target is Patrol and damage > 0:
		damage = _scaled(damage, "physical" if physical else "magic")
		if damage == 0 and not knock_down: return 0
	# 飞踢原本就能在零伤害时击倒。木桩等场景物也沿用原规则。
	if target is Patrol and duration >= 0.0:
		target.take_hit(damage, knock_down, duration)
	else:
		target.take_hit(damage, knock_down)
	return damage

static func area_spell(target: Patrol, damage: int) -> void:
	var amount := _scaled(damage, "magic")
	if amount > 0:
		target.take_hit(amount, false, 0.0, Patrol.HitSource.AREA)
