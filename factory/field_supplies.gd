extends Node2D

# The stage owns the interaction clock and cancellation. Bind the item and its
# contact once, so a nearby replacement cannot inherit a partially finished use.
const Actor := preload("res://player/player.gd")
const Inventory := Actor.Inventory
const Mouth := Inventory.Slot.MOUTH
const Ground := preload("res://factory/ground_pickup.gd")
const Vent := preload("res://factory/wall_vent.gd")
const POUCH := &"energy_pouch"
const DRIVER := &"screwdriver"
const Catalog := preload("res://items/catalog.gd")
enum Action { OPEN, DRINK, UNSCREW, CLEANSE }
var action := Action.OPEN
var item: Actor.Item
var slot := -1
var ground: Ground
var vent: Vent
@onready var stage = get_parent()
@onready var actor: Actor = stage.player

func seconds() -> float:
	return [1.0, 2.0, 3.0, 1.0][action]

func label() -> String:
	return ["撕开", "饮用", "拆卸", "使用"][action]

func notice(done: bool) -> String:
	match action:
		Action.CLEANSE: return ("已使用" if done else "正在使用") + item.display_name
		Action.OPEN: return "撕开了能量饮料袋" if done else "正在撕开能量饮料袋"
		Action.DRINK: return "喝下了能量饮料" if done else "正在喝能量饮料"
	return "拆下了通风口格栅" if done else "正在拆卸通风口格栅"

func _can_turn(candidate: Vent) -> bool:
	if not is_instance_valid(candidate) or candidate.opened: return false
	var origin := actor.global_position
	if not candidate.in_front(origin) or not candidate.aligned(origin): return false
	var contact := origin.clamp(candidate.lip_bounds().position, candidate.lip_bounds().end)
	return actor.reaches_height(slot, Actor.Item.Height.LOW, contact) and stage.get_node("RoomSight").clear_between(origin, contact)

func _reason() -> String:
	var bag := actor.inventory
	if not item or not bag.can_use_slot(slot) or bag.handle_slot == slot: return "该栏不可用"
	if ground == null and bag.item_at(slot) != item: return "道具已移走"
	if action == Action.DRINK:
		if not item.opened: return "先撕开饮料袋"
		if not bag.mouth_enabled: return "口部受限"
		if ground != null:
			if not bag.has_room(Mouth): return "先空出口部"
			if not is_instance_valid(ground) or ground.item != item or not ground.can_press(actor, Mouth): return "嘴够不到饮料袋"
		elif slot != Mouth:
			if not bag.has_room(Mouth): return "先空出口部"
			if not Inventory.is_hand(slot) or not (actor.transfer_targets(slot) & (1 << Mouth)): return "手够不到嘴"
		return ""
	if not Inventory.is_hand(slot): return "先拿到手里"
	if action == Action.CLEANSE: return "" if actor.hypnosis.value > 0 else "催眠值已为零"
	if actor.body.palm_finger_count or Actor.Body.K9.no_hands(actor.body): return "手掌或手指受限"
	if action == Action.OPEN:
		if item.opened: return "饮料袋已开封"
		var other := Inventory.Slot.RIGHT_HAND if slot == Inventory.Slot.LEFT_HAND else Inventory.Slot.LEFT_HAND
		var reachable := actor.transfer_targets(slot)
		if bag.has_room(other) and reachable & (1 << other): return ""
		if bag.has_room(Mouth) and reachable & (1 << Mouth): return ""
		if bag.has_room(other) or bag.has_room(Mouth): return "另一只手或嘴够不到袋口"
		return "需要另一只手或嘴帮忙撕开"
	return "" if _can_turn(vent) else "手要够到低处的格栅"

func valid_slot() -> int:
	if actor.busy_for_action() or actor.restraint_controls or actor.transfer_destination >= 0: return -1
	return slot if _reason().is_empty() else -1

func _bind(source: int, supply: Actor.Item, drop: Ground = null) -> void:
	slot = source
	item = supply
	ground = drop
	vent = null
	action = Action.CLEANSE if supply.supply_id in Catalog.CLEANSERS else Action.UNSCREW if supply.supply_id == DRIVER else (Action.DRINK if supply.opened else Action.OPEN)

func offer() -> Actor.Item:
	var bag := actor.inventory
	var selected := bag.item_at(bag.selected)
	if selected and (selected.supply_id in [POUCH, DRIVER] or selected.supply_id in Catalog.CLEANSERS):
		_bind(bag.selected, selected)
		if action == Action.UNSCREW and Inventory.is_hand(slot):
			for candidate in stage._nearby().ducts:
				if _can_turn(candidate):
					vent = candidate
					break
		return selected
	stage._sync_nearby_items()
	var nearest: Ground
	for drop in stage._near_pickups:
		if not drop is Ground or not drop.item or drop.item.supply_id != POUCH or not drop.item.opened: continue
		_bind(Mouth, drop.item, drop)
		if not _reason().is_empty(): continue
		if drop == stage._chosen_pickup: return item
		if not nearest or actor.global_position.distance_squared_to(drop.global_position) < actor.global_position.distance_squared_to(nearest.global_position):
			nearest = drop
	if nearest:
		_bind(Mouth, nearest.item, nearest)
		return item
	item = null
	return null

func begin() -> void:
	var reason := _reason()
	if not reason.is_empty():
		stage._blocked(reason)
		return
	stage.try_interact(self, &"")

func finish(source: int) -> bool:
	if source < 0 or valid_slot() != source: return false
	match action:
		Action.OPEN:
			item.opened = true
			actor.inventory.changed.emit()
		Action.DRINK:
			if ground: ground.finish_remote_pickup()
			else: actor.inventory.remove_at(slot)
			actor.energy_left = actor.ENERGY_SECONDS
		Action.CLEANSE:
			actor.hypnosis.value -= 30 * item.rarity
			actor.inventory.remove_at(slot)
		Action.UNSCREW:
			vent.remove_grille()
			actor.emit_noise(Actor.NoiseCue.CONTAINER_SMALL, vent.global_position)
			stage.perception.survey_changed.emit()
	actor.report_action(notice(true), &"open" if action != Action.DRINK else &"info", item)
	actor.action_resolved.emit(true)
	return true

func save_contact(book) -> Dictionary:
	return {"item":book.ids[item], "ground":ground != null, "vent":stage.ducts.find(vent) if vent else -1}

func restore_contact(saved: Dictionary, book, source: int) -> bool:
	if not saved.get("item") is int or not saved.get("ground") is bool or not saved.get("vent") is int: return false
	var id: int = saved.get("item", 0)
	if id < 1 or id >= book.pool.size() or source < 0 or source >= Inventory.Slot.size(): return false
	var supply: Actor.Item = book.pool[id]
	if not supply or (supply.supply_id not in [POUCH, DRIVER] and supply.supply_id not in Catalog.CLEANSERS): return false
	if saved.get("ground", false):
		if source != Mouth or not supply.opened or supply.supply_id != POUCH: return false
		for drop in stage.pickups:
			if drop is Ground and drop.item == supply:
				_bind(source, supply, drop)
				return true
		return false
	if actor.inventory.item_at(source) != supply: return false
	_bind(source, supply)
	if action == Action.UNSCREW:
		var index: int = saved.get("vent", -1)
		if index < 0 or index >= stage.ducts.size(): return false
		vent = stage.ducts[index]
	return true
