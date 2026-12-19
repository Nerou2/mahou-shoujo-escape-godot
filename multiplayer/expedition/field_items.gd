extends RefCounted

# Extra expedition supplies use the game's Item, held slots, height checks,
# native pickups and inventory durability bars. They are not usable as tools.
const Item = preload("res://items/item.gd")
enum { ROPE, LEATHER, GAG, TOY, CLOTH }
const LABELS = ["绳子", "皮革束带", "口球", "玩具", "白布口塞"]
const USES = [3, 3, 1, 1, 1]
const ICONS = [
	preload("res://items/slender_wire.png"),
	preload("res://factory/art/gear/belt.png"),
	preload("res://factory/art/gear/ball_gag.png"),
	preload("res://items/vibration_egg.svg"),
	null
]
const MODELS = [
	preload("res://items/models/rope.glb"),
	preload("res://items/models/belt.glb"),
	preload("res://items/models/ball_gag.glb"),
	null,
	null
]


static func kind(item) -> int:
	if not item is Item:
		return -1
	var k = item.get_meta(&"field_kind", -1)
	return k if k is int and k >= 0 and k < USES.size() else -1


static func remaining(item) -> int:
	return maxi(0, item.remaining_uses) if kind(item) >= 0 else 0


static func token(item) -> int:
	return item.get_meta(&"field_uid", 0) if kind(item) >= 0 else 0


static func make(k):
	if not k is int or k < 0 or k >= USES.size():
		return null
	var item = Item.new()
	item.set_meta(&"field_kind", k)
	item.display_name = LABELS[k]
	item.icon = (
		preload("res://multiplayer/display/cloth_portrait.gd").texture_for_item() if k == CLOTH else ICONS[k]
	)
	item.inspect_model = MODELS[k]
	item.maximum_uses = USES[k]
	item.installable = false
	item.effect_fraction = 0.
	var action = "点「使用道具」" if OS.has_feature("mobile") else "按 Y"
	item.inspection_note = "拿在手中，靠近队友%s。每件可用 %d 次。" % [action, USES[k]]
	if k == CLOTH:
		item.inspection_note += "选择「白布口塞」，嘴部被占用时不可使用。"
	if k == TOY:
		item.inspection_note += "需先捆住对方的手。"
	return item


static func drawer(box) -> bool:
	return box.kind == "toolbox" and box.passcode.is_empty()


static func supplement(box, rng):
	if not drawer(box):
		return
	# Only called by the host, after official map generation and key placement.
	box.loot.append(make(rng.randi_range(ROPE, LEATHER)))
	if rng.randi_range(0, 1):
		box.loot.append(make(rng.randi_range(GAG, TOY)))
