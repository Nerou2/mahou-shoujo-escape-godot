extends Node2D

const Actor := preload("res://player/player.gd")
const Item := preload("res://items/item.gd")
var item: Item

func concealed() -> bool:
	return is_in_group(&"survey_secrets") or not is_visible_in_tree()

func _enter_tree() -> void:
	add_to_group(&"survey_pickups")

func interaction_point() -> Vector2:
	return global_position

func pickup_slot(actor: Actor) -> int:
	if not item or not _within_reach(actor):
		return -1
	return _receiving_slot(actor)

func _receiving_slot(actor: Actor) -> int:
	return actor.pickup_slot(item, interaction_point(), on_support_surface(), hand_contact())

func hand_contact() -> Vector2:
	return interaction_point()

func on_support_surface() -> bool:
	return false

func can_nudge_with_mouth(actor: Actor) -> bool:
	var slot := Actor.Inventory.Slot.MOUTH
	return item != null and actor.inventory.slot_enabled(slot) and _within_reach(actor) and actor.reaches_item(slot, item, interaction_point(), on_support_surface())

func nudge_slot(actor: Actor) -> int:
	return Actor.Inventory.Slot.MOUTH if actor.inventory.selected == Actor.Inventory.Slot.MOUTH and can_nudge_with_mouth(actor) else -1

func transfer_item(_actor: Actor, _slot: int) -> Item:
	return item

func relocates(actor: Actor, slot: int) -> bool:
	return slot >= 0 and not actor.can_take_item(slot,item) and actor.inventory.moves_to_side(slot)

func _within_reach(_actor: Actor) -> bool:
	return false

func reachable(actor: Actor) -> bool:
	return pickup_slot(actor) >= 0

func interaction_label(actor: Actor, slot: int = pickup_slot(actor), include_name := true) -> String:
	if slot < 0:
		return ""
	if relocates(actor, slot):
		return tr("将%s移到身侧") % item.inventory_label() if include_name else "移到身侧"
	if actor.can_crouch_pickup(slot, item.height):
		return tr("蹲下拿取%s") % item.inventory_label() if include_name else tr("蹲下拿取")
	var part: String = actor.inventory.slot_label(slot)
	var limb := tr(part.trim_suffix("部") if slot != actor.Inventory.Slot.FEET else "脚")
	return tr("用%s拿取%s") % [limb,item.inventory_label()] if include_name else tr("用%s拿取") % limb

func take(actor: Actor, nudge := false) -> bool:
	var slot := nudge_slot(actor) if nudge else pickup_slot(actor)
	if slot < 0 or not item:
		return false
	var move_to_ground := nudge or relocates(actor, slot)
	var taken := item
	item = null
	if move_to_ground:
		_nudge_to_ground(actor, taken)
	elif not actor.receive_pickup(taken, slot):
		item = taken
		return false
	_after_take()
	return true

func finish_remote_pickup() -> void:
	item = null
	_after_take()

func _nudge_to_ground(actor: Actor, taken: Item) -> void:
	actor.item_to_ground.emit(taken, true, Vector2.ZERO)

func _after_take() -> void:
	hide()
