extends "res://items/item.gd"

const COOLDOWN := 60.0
var ready_at := 0.0

func _init(rare := false) -> void:
	display_name = "遥控器"
	inspect_model = preload("res://items/models/gear/remote_rare.glb") if rare else preload("res://items/models/gear/remote.glb")
	icon = preload("res://items/remote.svg")
	inspection_note = "同时控制震动装备和电击项圈。全部关闭后，再次使用可恢复原档位。"
	rarity = Rarity.RARE if rare else Rarity.COMMON
	reusable = true
	installable = false

func cooldown_left(now: float) -> int:
	return maxi(0, ceili(ready_at - now - 0.000001))

func description() -> String:
	return tr("%s　%s　高度 %s　冷却 %d 秒") % [localized_name(), tr(rarity_label()), height_label(), COOLDOWN]
