extends RefCounted

const Actor := preload("res://player/player.gd")
const Pickup := preload("res://factory/item_pickup.gd")
const Ground := preload("res://factory/ground_pickup.gd")
const WallCrevice := preload("res://factory/wall_crevice.gd")
const Fixture := preload("res://search_fixture.gd")
const UNITS_PER_MANA := 24.0
const SLOTS := Actor.Inventory.Slot
var stage
var survey
var actor: Actor
var origin: Variant

func _init(scene, perception = null) -> void:
	stage = scene
	survey = perception
	actor = scene.player

func _can_see(point: Vector2) -> bool:
	if survey: return survey.sight.can_see(point, false, true)
	return stage.can_control_at(point)

func _busy() -> bool:
	if survey: return stage.hold_target != null or stage.aimed_spell != null or stage.channel != null
	return stage.getting_up or stage.hub.visible

# A source is an exact inventory slot, pickup or open container. Never resolve by name.
func _source_error(source: Variant, item: Actor.Item) -> String:
	if actor.body.blindfold_level > 0: return "眼部受限"
	if actor.control_left() > 0.0: return "魔力控物冷却中"
	if source is int:
		if Actor.Inventory.is_thigh(source): return "需要用手取出"
		if actor.inventory.drag_item(source) != item: return "物品已移走"
		if source < SLOTS.size() and (not actor.inventory.slot_enabled(source) or source == actor.inventory.handle_slot):
			return "该栏不可用"
		if source >= SLOTS.size() and not actor.can_access_pocket(): return "背包不可用"
		return ""
	if not is_instance_valid(source) or source.is_queued_for_deletion() or not source.is_visible_in_tree():
		return "物品已移走"
	if source is Fixture:
		if not source.loot.has(item): return "物品已移走"
		if source.door.has_lock or not source.door.opened: return "先打开箱柜"
	elif not source is Pickup or source.item != item or (source is Ground and not source.settled):
		return "物品已移走"
	if not _can_see(source.interaction_point()): return "目标不在视野内"
	return ""

func _cost(source: Variant, destination := Vector2.INF) -> int:
	if source is int:
		return 1 + (Actor.POCKET_COST if source >= SLOTS.size() else 0)
	var end := actor.global_position if destination == Vector2.INF else destination
	return maxi(1, ceili(end.distance_to(source.interaction_point()) / UNITS_PER_MANA))

func _tool_error(item: Actor.Item, point: StringName, source: Variant) -> String:
	if source is int and source == SLOTS.FEET and not actor.inventory.can_use_slot(source): return "足部受限"
	if actor.body.miracle_rank and not actor.body.effective_binding_at(point): return "该部位没有装备"
	if actor.body.suit_hand(point):
		var suit := actor.body.binding_at(Actor.Body.Binding.SUIT_FRONT)
		if item.can_use_on(suit,point): return ""
		return "需要切割道具" if suit.leaking else "针或锋利的铁片可刺破拘束衣手部"
	if item.is_needle or (actor.body.sealed_suit and point == Actor.Body.Binding.SUIT_FRONT):
		return "请选择手部" if actor.body.sealed_suit else "仅可刺破Ⅱ型拘束衣"
	var binding := actor.body.binding_at(point)
	if not binding: return "该部位没有装备"
	if actor.hypnosis.blocked(binding, point): return "暗示生效中"
	if actor.body.covered_by_suit(point): return "先脱下拘束衣"
	if actor.body.covered_by_armbinder(point): return tr("被%s覆盖") % tr(actor.body.arm_cover_name())
	if actor.body.covered_by_tape(point): return "先去掉外层胶带"
	if not item.can_use_on(binding, point): return "工具不适用"
	return ""

func offer(source: Variant, item: Actor.Item, destination: Variant) -> Dictionary:
	var bag := actor.inventory
	var reason := _source_error(source, item)
	if not reason.is_empty(): return {"reason":reason}
	if actor.recovery_stage() < Actor.Recovery.ACTIVE: return {"reason":actor.recovery_block(Actor.Recovery.ACTIVE)}
	if actor.busy_for_spell() or actor.restraint_controls or actor.transfer_destination >= 0 or _busy():
		return {"reason":"动作进行中"}
	if destination is Vector2 and (not survey or not source is Ground or not destination.is_finite()): return {}
	var cost := _cost(source, destination if destination is Vector2 else Vector2.INF)
	var label := "取用"
	var extra := 0
	if destination is Vector2:
		if source.global_position.distance_to(destination) <= Ground.SKIN: return {}
		if not survey.sight.can_see(destination, false, true): return {"reason":"落点不在视野内"}
		if stage.get_node("Floor").location_at(destination).is_empty(): return {"reason":"这里放不下"}
		reason = source.relocation_block(destination, actor)
		label = "移动"
	elif destination is StringName:
		reason = _tool_error(item, destination, source)
		match item.use_method:
			Actor.Body.Binding.Method.CUT: label = "刺破" if actor.body.needs_puncture(destination) else "切割"
			Actor.Body.Binding.Method.OIL: label = "润滑"
			_: label = "开锁"
	elif destination is WallCrevice:
		if not source is int or source >= SLOTS.size() or not item.installable: reason = "从道具栏拖出工具"
		elif not bag.can_install(source): reason = "脚趾受限"
		elif destination.item: reason = "墙缝已有工具" if survey else "固定架已有工具"
		elif not _can_see(destination.global_position): reason = "目标不在视野内"
		cost = _cost(destination)
		label = "安装"
	elif destination is int:
		if Actor.Inventory.is_thigh(destination): return {"reason":"需要用手放入"}
		if source is int:
			if source == destination: return {"reason":"已在此栏"}
			if maxi(source, destination) >= SLOTS.size():
				if not actor.can_move_pocket(source, destination):
					reason = "魔力不足" if actor.mana < Actor.POCKET_COST else "无法换位"
				cost = 0
				extra = Actor.POCKET_COST
			elif not bag.can_swap_held(source, destination):
				reason = "该栏不可用"
			if maxi(source, destination) >= SLOTS.size() and reason.is_empty(): label = bag.pocket_action(source,destination)
			else: label = "换位"
		elif destination >= SLOTS.size() or not bag.can_receive(destination, item, cost):
			reason = "该栏不可用"
		elif bag.stack_slot(item, cost) >= SLOTS.size():
			extra = Actor.POCKET_COST
	else:
		return {}
	if reason.is_empty() and actor.mana < cost + extra: reason = "魔力不足"
	return {"reason":reason, "cost":cost, "total":cost + extra, "label":tr("%s · %d 魔力") % [tr(label), cost + extra]}

func use(source: Variant, item: Actor.Item, destination: Variant) -> bool:
	var action := offer(source, item, destination)
	if action.is_empty() or not action.reason.is_empty(): return false
	if destination is StringName:
		origin = source
		var sheet = stage.get_node("Overlay/Location/BodyInspector")
		sheet._select(destination)
		if not actor.escape.start_remote(destination, item): return false
		sheet.begin_field_read()
		sheet._refresh_selected()
		if survey: survey.close_detail()
		return true
	if destination is Vector2:
		var from: Vector2 = source.global_position
		source.relocate(destination)
		stage.spell_fx.transfer(from, destination)
	elif destination is WallCrevice:
		if not destination.install_from_slot(actor, source): return false
		stage.spell_fx.transfer(actor.global_position, destination.interaction_point())
	elif source is int:
		if maxi(source, destination) >= SLOTS.size():
			return actor.move_pocket(source, destination)
		actor.inventory.swap_held(source, destination, actor.held_height(source), actor.held_height(destination))
	else:
		var height := actor.held_height(destination)
		if not actor.inventory.receive(item, destination, height, height, action.cost): return false
		stage.spell_fx.transfer(source.interaction_point(), actor.global_position)
		_remove(source, item)
	if not source is Fixture:
		var action_name := "换位" if source is int else "取回"
		if destination is WallCrevice: action_name = "安装"
		elif destination is Vector2: action_name = "移动"
		var brief := tr(action_name) + " " + item.inventory_label()
		actor.report_action(tr("控物 · %s · 消耗 %d 魔力") % [brief, action.total], &"info", item, brief)
	actor.start_control_cooldown()
	actor.spend_mana(action.cost)
	actor.voluntary_action.emit()
	if survey: survey.close_detail()
	return true

func _remove(source: Variant, item: Actor.Item, consumed := false) -> void:
	if source is Fixture:
		stage.finish_box_pickup(source, item, consumed)
	else:
		source.finish_remote_pickup()

# Recheck the same object throughout the timed action, including the lockpick callback.
func available(item: Actor.Item, point: StringName) -> bool:
	return _source_error(origin, item).is_empty() and _tool_error(item, point, origin).is_empty() and actor.mana >= _cost(origin)

func spend(item: Actor.Item) -> void:
	actor.start_control_cooldown()
	actor.spend_mana(_cost(origin))
	if origin is int:
		actor.inventory.use_held(origin)
	else:
		stage.spell_fx.transfer(origin.interaction_point(), actor.global_position)
		item.use_once()
		if item.remaining_uses <= 0: _remove(origin, item, true)

func restore_origin(scene, item: Actor.Item) -> void:
	origin = null
	for slot in SLOTS.size() + actor.inventory.pockets.size():
		if actor.inventory.drag_item(slot) == item:
			origin = slot
			return
	for pickup in scene.pickups:
		if pickup.item == item:
			origin = pickup
			return
	for box in scene.containers:
		if box.loot.has(item):
			origin = box
			return
