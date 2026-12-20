extends RefCounted

# The material is chosen by the held supply, independently of the player's
# preferred patrol family. Never clear or unlock an item already on the body.
const R = preload("res://player/restraint.gd")
const Upper = preload("res://player/upper_rope_set.gd")
const Assistance = preload("res://multiplayer/expedition/expedition_help.gd")
const ROPE = 0
const LEATHER = 1
const GAG = 2
const DEVICE = 3
const CLOTH = preload("res://multiplayer/expedition/field_items.gd").CLOTH
const Wardrobe = preload("res://multiplayer/room/wardrobe.gd")
const COMMON = [
	[&"wrist", "手腕"],
	[&"palm", "手掌"],
	[&"fingers", "手指"],
	[&"mid_upper_arm", "大臂上侧"],
	[&"above_elbow", "手肘上方"],
	[&"below_elbow", "手肘下方"],
	[&"mid_forearm", "小臂中间"],
	[&"thigh_root", "大腿根"],
	[&"mid_thigh", "大腿中部"],
	[&"above_knee", "膝盖上方"],
	[&"below_knee", "膝盖下方"],
	[&"mid_calf", "小腿中间"],
	[&"ankle", "脚踝"],
	[&"sole", "脚掌"],
	[&"toes", "脚趾"],
	[&"nipples_outer", "胸部外层"],
	[&"vagina_outer", "股间"]
]
const GROUPS = [
	COMMON + [[&"upper_rope", "上身绳缚"]],
	COMMON + [[&"eyes", "眼罩"], [&"neck", "项圈"], [&"armbinder", "单手套"]],
	[[&"mouth", "口球"]],
	[[&"nipples", "震动环"], [&"vagina_inner", "跳蛋 · 前"], [&"anus_inner", "跳蛋 · 后"]],
	[[&"mouth", Wardrobe.CLOTH_NAME]]
]
const BUSY = "该部位已有装备"
const COVERED = "该部位被外层装备覆盖"


static func options(kind: int) -> Array:
	return GROUPS[kind].duplicate(true) if kind >= 0 and kind < GROUPS.size() else []


static func hands_in(parts: Array) -> bool:
	for slot in Assistance.HANDS:
		if slot in parts:
			return true
	return false


static func hands_bound(body) -> bool:
	return is_instance_valid(body) and (body.hands_bound or body.hand_capacity < 2 or hands_in(body._worn.keys()))


static func _allowed(kind, slot) -> bool:
	if not kind is int or kind < 0 or kind >= GROUPS.size():
		return false
	if not (slot is String or slot is StringName):
		return false
	for option in GROUPS[kind]:
		if option[0] == slot:
			return true
	return false


static func _slot(body, slot) -> StringName:
	return body.chest_belt_slot() if slot == &"nipples_outer" else StringName(slot)


static func problem(body, kind, slot) -> String:
	if not is_instance_valid(body) or not _allowed(kind, slot):
		return "无效道具或部位"
	var point = _slot(body, slot)
	if body.covered_for_tools(point):
		return COVERED
	if kind == DEVICE:
		if not hands_bound(body):
			return "对方手部尚未受限"
		if point == &"nipples":
			# The native ring occupies the inner layer. A belt, if present, is
			# moved intact to the outer layer by BodyParts._install_binding.
			if body.nipple_rings or (body.is_worn(point) and body.is_worn(&"nipples_outer")):
				return BUSY
		else:
			if body.is_worn(&"vagina_outer"):
				return COVERED
			if body.egg_slots().size() >= R.EGG_SLOTS.size():
				return "没有空余位置"
		return ""
	if point == &"upper_rope":
		if body.upper_rope or body.is_worn(&"armbinder"):
			return BUSY
		for key in Upper.slots_for(Upper.Back.STRAIGHT):
			if body.is_worn(key):
				return BUSY
		if body.is_worn(&"wrist") and body.binding_at(&"wrist").kind != R.Kind.HANDCUFFS:
			return BUSY
		return ""
	if body.is_worn(point):
		return BUSY
	if point == &"wrist" and body.is_worn(Upper.WRIST_SLOT):
		return BUSY
	if point in [&"sole", &"toes"] and body.is_worn(&"footwear"):
		return COVERED
	if point == &"vagina_outer":
		for key in R.TYPES[R.Kind.CROTCH_BELT].gear.covered:
			if body.is_worn(key):
				return BUSY
	if point == &"armbinder":
		if not body.can_wear_armbinder():
			return "上身绳缚与单手套不兼容"
		for side in Upper.SHOULDERS:
			if body.is_worn(side) and not body.binding_at(side).upper_rope:
				return BUSY
	if slot == &"nipples_outer" and kind == ROPE and not body.can_equip_chest_rope():
		return "胸绳需要完整的上身绳缚支点"
	return ""


static func apply(actor, kind, slot) -> bool:
	if not is_instance_valid(actor):
		return false
	var body = actor.body
	if problem(body, kind, slot) != "":
		return false
	var point = _slot(body, slot)
	if kind == DEVICE and point in R.EGG_SITES:
		return body.equip_egg(point) != &""
	var previous = body.primary_family
	if kind == ROPE:
		body.primary_family = R.Family.ROPE
	elif kind == LEATHER:
		body.primary_family = R.Family.LEATHER
	var done = false
	if point == &"upper_rope":
		done = body.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.STRAIGHT, 2, .8, false)
	else:
		var requested = R.Kind.VIBRATION_RING if kind == DEVICE else R.kind_for(point, body.primary_family)
		if kind == CLOTH:
			requested = Wardrobe.CLOTH[0]
		body.equip_binding(point, requested, false, false, false, false, .8)
		var item = body.binding_at(point)
		done = item != null and item.kind == requested
		if done and kind == CLOTH:
			item.set_meta(&"white_cloth35", true)
	body.primary_family = previous
	return done
