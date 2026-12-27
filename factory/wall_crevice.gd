extends "res://factory/item_pickup.gd"

const Plan := preload("res://factory/floor.gd")
const INWARD := Vector2.LEFT
const DISCOVERY_RADIUS := 40.0
const HEIGHTS := [Item.Height.LOW, Item.Height.MEDIUM, Item.Height.HIGH]
const footprint := Vector2(13, 27)
signal dislodged(dropped: Item)
signal contents_changed
var height: Item.Height
var wall_aligned_bounds := false
var _glint := 0.0
var inward: Vector2:
	get: return INWARD.rotated(global_rotation).round()

func approach_bounds() -> Rect2:
	var reach := Actor.Footprint.CONTACT_REACH
	return Rect2(global_position + inward * reach, Vector2.ZERO).grow(reach)

func _enter_tree() -> void:
	super()
	add_to_group(&"survey_fixtures")
	add_to_group(&"survey_secrets")

func survey_bounds() -> Rect2:
	if wall_aligned_bounds:
		return global_transform * Rect2(-2, -11, Plan.WALL + 2, 22)
	return global_transform * Rect2(-footprint * 0.5, footprint)

func _ready() -> void:
	set_process(false)
	var room := Rect2(Plan.START_CELL.position * Plan.CELL, Plan.START_CELL.size * Plan.CELL)
	var inner := room.grow(-Plan.WALL * 0.5)
	if position == Vector2.ZERO: position = Vector2(inner.end.x - 0.1, randf_range(inner.position.y + 21.0, inner.end.y - 21.0))
	height = HEIGHTS[randi_range(0, HEIGHTS.size() - 1)]

func _process(delta: float) -> void:
	_glint = maxf(0.0, _glint - delta)
	if _glint == 0.0: set_process(false)
	queue_redraw()

func _draw() -> void:
	if not item or item.exposed_blade_length <= 0.0:
		return
	var end := INWARD * item.exposed_blade_length
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.2, -0.48), end + Vector2(0, -0.22),
		end + Vector2(0, 0.29), Vector2(0.2, 0.43),
	]), Color("#74858a"))
	draw_line(end + Vector2(0, 0.18), Vector2(0.18, 0.25), Color("#c2cdcf"), 0.28, true)
	if _glint > 0.0:
		var t := 1.0 - _glint / 0.36
		var p := end * smoothstep(0.0, 0.75, t)
		var extent := Vector2(0.9, -2.9) * sin(t * PI)
		draw_line(Vector2.ZERO, p, Color(0.75, 0.91, 1.0, 1.0 - t), 0.8, true)
		draw_line(p - extent, p + extent, Color.WHITE, 0.6, true)

func in_range(actor: Actor, radius: float = Actor.Footprint.CONTACT_REACH) -> bool:
	var offset := actor.global_position - global_position
	return offset.dot(inward) >= 0.0 and offset.length_squared() <= radius * radius

func contains_pointer(point: Vector2) -> bool:
	if wall_aligned_bounds:
		return survey_bounds().has_point(point)
	return Rect2(Vector2(-3, -footprint.y * 0.5), footprint).has_point(to_local(point))

func pickup_slot(actor: Actor) -> int:
	if not in_range(actor):
		return -1
	if item:
		var slot := _receiving_slot(actor)
		return slot if slot >= 0 else _choose_slot(actor, true)
	return _choose_slot(actor, false)

func nudge_slot(actor: Actor) -> int:
	return _choose_slot(actor, true) if item and in_range(actor) else -1

func _choose_slot(actor: Actor, nudge: bool) -> int:
	var inventory := actor.inventory
	for slot: Actor.Inventory.Slot in [inventory.selected] + Actor.PICKUP_ORDER:
		if not actor.reaches_height(slot, height, global_position):
			continue
		if nudge:
			if slot != Actor.Inventory.Slot.MOUTH or inventory.mouth_enabled:
				return slot
		elif inventory.can_install(slot):
			return slot
	return -1

func transfer_item(actor: Actor, slot: int) -> Item:
	return item if item or slot < 0 else actor.inventory.item_at(slot)

func relocates(actor: Actor, slot: int) -> bool:
	return item != null and slot >= 0 and not actor.inventory.has_room(slot)

func take(actor: Actor, nudge := false) -> bool:
	if item or nudge:
		return super.take(actor, nudge)
	var slot := pickup_slot(actor)
	if slot < 0:
		return false
	return install_from_slot(actor, slot)

func install_from_slot(actor: Actor, slot: int) -> bool:
	if item or slot < 0 or slot == actor.inventory.handle_slot: return false
	var storage := slot >= Actor.Inventory.Slot.size()
	if storage and not Actor.Access.enabled_for("carried"): return false
	if not storage and not actor.inventory.can_install(slot): return false
	var tool := actor.inventory.drag_item(slot)
	if not tool or not tool.installable:return false
	tool = actor.inventory.remove_storage(slot) if storage else actor.inventory.remove_at(slot)
	return install_tool(tool)

func install_tool(tool: Item) -> bool:
	if item or not tool or not tool.installable: return false
	item = tool
	item.height = height
	_after_take()
	return true

func _nudge_to_ground(_actor: Actor, taken: Item) -> void:
	dislodged.emit(taken)

func _after_take() -> void:
	_glint = 0.36 if item and item.exposed_blade_length > 0.0 else 0.0
	set_process(_glint > 0.0)
	queue_redraw()
	contents_changed.emit()

func tool_at(actor: Actor, part: StringName) -> Item:
	if not item or not item.installable or not item.usable() or not in_range(actor):
		return null
	if item.is_needle or actor.body.suit_hand(part): return item if actor.suit_hand_contact(part, global_position, height) else null
	return item if actor.environment_contact(part, global_position, height) else null

func tool_used() -> void:
	if item.remaining_uses == 0:
		item = null
	_after_take()

func interaction_label(actor: Actor, slot: int = pickup_slot(actor), include_name := true) -> String:
	if slot < 0:
		return ""
	var part := actor.inventory.slot_label(slot)
	if not item:
		return "%s放入%s" % [part, actor.inventory.item_at(slot).display_name]
	return nudge_label(actor, slot) if relocates(actor, slot) else "%s取回%s" % [part, item.display_name if include_name else ""]

func nudge_label(actor: Actor, slot: int) -> String:
	return "%s拨落" % actor.inventory.slot_label(slot)

static func install_hint(inventory: Actor.Inventory) -> String:
	var names := PackedStringArray()
	for slot: int in Actor.PICKUP_ORDER:
		var held := inventory.item_at(slot)
		if inventory.can_install(slot) and not names.has(held.display_name):
			names.append(held.display_name)
	if names.is_empty():
		return "可安装　刀剪、锯条、润滑油、钥匙、钥匙卡"
	return "可安装　" + "、".join(names)

func description(show_contents := true) -> String:
	if not show_contents:
		return ""
	var stored := "%s　耐久 %s" % [item.display_name, item.wear_label()] if item else "空"
	return "缝内　" + stored
