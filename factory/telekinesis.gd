extends RefCounted

const Actor := preload("res://player/player.gd")
const Pickup := preload("res://factory/item_pickup.gd")
const Ground := preload("res://factory/ground_pickup.gd")
const WallCrevice := preload("res://factory/wall_crevice.gd")
const Fixture := preload("res://search_fixture.gd")
const UNITS_PER_MANA := 24.0
const SLOTS := Actor.Inventory.Slot
var survey
var actor: Actor
var origin: Variant

func _init(perception) -> void:
	survey = perception
	actor = survey.factory.player

func free_control() -> bool:
	return Actor.Access.enabled_for("carried")

func can_see(point: Vector2) -> bool:
	return survey.sight.can_see(point,false,true)

# A source is an exact inventory slot, pickup or open container. Never resolve by name.
func _source_error(source: Variant, item: Actor.Item) -> String:
	if not item: return "物品已移走"
	var free := free_control()
	if not free and actor.body.blindfold_level > 0: return "眼部受限"
	if actor.control_left() > 0.0: return "魔力控物冷却中"
	if source is int:
		if source < 0 or source == actor.inventory.handle_slot: return "该栏不可用"
		if Actor.Inventory.is_thigh(source):
			if not free: return "需要用手取出"
			if not actor.body.thigh_storage_site(): return "收纳格不可用"
		if actor.inventory.drag_item(source) != item: return "物品已移走"
		if free: return ""
		if source < SLOTS.size() and not actor.inventory.slot_enabled(source): return "该栏不可用"
		if source >= SLOTS.size() and not actor.can_access_pocket(): return "背包不可用"
		return ""
	if not is_instance_valid(source) or not source is Node2D or source.is_queued_for_deletion() or not source.is_visible_in_tree():
		return "物品已移走"
	if not survey.factory.is_ancestor_of(source): return "物品已移走"
	if source is Fixture:
		if not source.loot.has(item): return "物品已移走"
		if not source.door or source.door.has_lock or not source.door.opened: return "先打开箱柜"
	elif not source is Pickup or source.item != item or (source is Ground and not source.settled):
		return "物品已移走"
	if not can_see(source.interaction_point()): return "目标不在视野内"
	return ""

func _cost(source: Variant) -> int:
	if free_control(): return 0
	if source is int:
		return Actor.Rates.mana_cost(1) + (Actor.pocket_cost() if source >= SLOTS.size() else 0)
	return Actor.Rates.mana_cost(maxi(1, ceili(actor.global_position.distance_to(source.interaction_point()) / UNITS_PER_MANA)))

func _tool_error(item: Actor.Item, point: StringName, source: Variant) -> String:
	if source is int and source == SLOTS.FEET and not actor.inventory.can_use_slot(source): return "足部受限"
	if actor.body.suit_hand(point):
		var suit := actor.body.binding_at(Actor.Body.Binding.SUIT_FRONT)
		if item.can_use_on(suit,point): return ""
		return "需要切割道具" if suit.leaking else "用针或锋利的铁片刺破手部"
	if item.is_needle or (actor.body.sealed_suit and point == Actor.Body.Binding.SUIT_FRONT):
		return "请选择手部" if actor.body.sealed_suit else "仅可刺破Ⅱ型拘束衣"
	var binding := actor.body.binding_at(point)
	if not binding: return "该部位没有装备"
	if free_control():
		return "" if item.can_use_on(binding, point) else "工具不适用"
	if actor.body.covered_by_suit(point): return "先脱下拘束衣"
	if actor.body.covered_by_armbinder(point): return "被" + actor.body.arm_cover_name() + "覆盖"
	if actor.body.covered_by_tape(point): return "先去掉外层胶带"
	if not item.can_use_on(binding, point): return "工具不适用"
	return ""

func _transfer_error(source: Variant, item: Actor.Item, destination: int) -> String:
	var bag := actor.inventory
	if destination < 0 or bag.handle_slot == destination or bag.bell_hand == destination: return "该栏不可用"
	var thigh := Actor.Inventory.is_thigh(destination)
	if thigh and not actor.body.thigh_storage_site(): return "收纳格不可用"
	if not thigh and destination >= SLOTS.size()+bag.pockets.size(): return "该栏不可用"
	if not source is int:
		return "" if bag.can_receive_controlled(destination,item) else "无法放入"
	if source == destination: return "已在此栏"
	if thigh or Actor.Inventory.is_thigh(source): return actor.thigh_move_block(source,destination)
	if maxi(source,destination)>=SLOTS.size():
		return "" if actor.can_move_pocket(source,destination) else "无法放入"
	return "" if bag.slot_enabled(destination) else "该栏不可用"

func offer(source: Variant, item: Actor.Item, destination: Variant) -> Dictionary:
	var stage = survey.factory
	var bag := actor.inventory
	var reason := _source_error(source, item)
	if not reason.is_empty(): return {"reason":reason}
	if actor.recovery_stage() < Actor.Recovery.ACTIVE: return {"reason":actor.recovery_block(Actor.Recovery.ACTIVE)}
	if actor.busy_for_spell() or actor.restraint_controls or actor.transfer_destination >= 0 or stage.hold_target or stage.aimed_spell or stage.channel:
		return {"reason":"动作进行中"}
	var cost := _cost(source)
	var label := "取用"
	var extra := 0
	if destination is StringName:
		reason = _tool_error(item, destination, source)
		match item.use_method:
			Actor.Body.Binding.Method.CUT: label = "刺破" if actor.body.needs_puncture(destination) else "切割"
			Actor.Body.Binding.Method.OIL: label = "润滑"
			_: label = "开锁"
	elif destination is WallCrevice:
		if not item.installable: reason = "此物品不能安装"
		elif not free_control() and (not source is int or source >= SLOTS.size()): reason = "从道具栏拖出工具"
		elif destination not in stage.crevices or destination.is_queued_for_deletion() or not destination.is_visible_in_tree(): reason = "墙缝不可用"
		elif not free_control() and not bag.can_install(source): reason = "脚趾受限"
		elif destination.item: reason = "墙缝已有工具"
		elif not can_see(destination.global_position): reason = "目标不在视野内"
		cost = _cost(destination)
		label = "安装"
	elif destination is int and free_control():
		reason = _transfer_error(source,item,destination)
		if reason.is_empty():
			if Actor.Inventory.is_thigh(destination): label = "存入腿部收纳格"
			elif destination >= SLOTS.size(): label = "存入背包"
			else: label = "取到" + bag.slot_label(destination)
	elif destination is int:
		if Actor.Inventory.is_thigh(destination): return {"reason":"需要用手放入"}
		if source is int:
			if source == destination: return {"reason":"已在此栏"}
			if maxi(source, destination) >= SLOTS.size():
				if not actor.can_move_pocket(source, destination):
					reason = "魔力不足" if actor.mana < Actor.pocket_cost() else "无法换位"
				cost = 0
				extra = Actor.pocket_cost()
			elif not bag.can_swap_held(source, destination):
				reason = "该栏不可用"
			if destination >= SLOTS.size(): label = "存入背包"
			elif source >= SLOTS.size(): label = "取到" + bag.slot_label(destination)
			else: label = "换位"
		elif destination >= SLOTS.size() or not bag.can_receive(destination, item, cost):
			reason = "该栏不可用"
		elif bag.stack_slot(item, cost) >= SLOTS.size():
			extra = Actor.pocket_cost()
	else:
		return {}
	if reason.is_empty() and actor.mana < cost + extra: reason = "魔力不足"
	return {"reason":reason, "cost":cost, "total":cost + extra, "label":"%s · %d 魔力" % [label, cost + extra]}

func use(source: Variant, item: Actor.Item, destination: Variant) -> bool:
	var action := offer(source, item, destination)
	if action.is_empty() or not action.reason.is_empty(): return false
	var stage = survey.factory
	if destination is StringName:
		origin = source
		var sheet = stage.get_node("Overlay/Location/BodyInspector")
		sheet._select(destination)
		if not actor.escape.start_remote(destination, item): return false
		sheet.begin_field_read()
		sheet._refresh_selected()
		survey.close_detail()
		return true
	if destination is WallCrevice:
		if source is int:
			if not destination.install_from_slot(actor, source): return false
		else:
			if not destination.install_tool(item): return false
			stage.spell_fx.transfer(source.interaction_point(), actor.global_position)
			_remove(source,item)
		stage.spell_fx.transfer(actor.global_position, destination.interaction_point())
	elif source is int:
		if Actor.Inventory.is_thigh(source) or Actor.Inventory.is_thigh(destination):
			return actor.move_thigh(source,destination)
		if maxi(source, destination) >= SLOTS.size():
			return actor.move_pocket(source, destination)
		actor.inventory.swap_held(source, destination, actor.held_height(source), actor.held_height(destination))
	else:
		var height := actor.held_height(destination) if destination < SLOTS.size() else 0
		if free_control():
			if not actor.inventory.receive_controlled(destination,item,height): return false
		elif not actor.inventory.receive(item, destination, height, height, action.cost): return false
		stage.spell_fx.transfer(source.interaction_point(), actor.global_position)
		_remove(source, item)
	if not source is Fixture:
		var action_name := "安装" if destination is WallCrevice else ("换位" if source is int else "取回")
		var brief := action_name + " " + item.inventory_label()
		actor.report_action("控物 · %s · 消耗 %d 魔力" % [brief, action.total], &"info", item, brief)
	actor.start_control_cooldown()
	actor.mana -= action.cost
	actor.voluntary_action.emit()
	survey.close_detail()
	return true

func _remove(source: Variant, item: Actor.Item, consumed := false) -> void:
	if source is Fixture:
		survey.factory.finish_box_pickup(source, item, consumed)
	else:
		source.finish_remote_pickup()

# Recheck the same object throughout the timed action, including the lockpick callback.
func available(item: Actor.Item, point: StringName) -> bool:
	return _source_error(origin, item).is_empty() and _tool_error(item, point, origin).is_empty() and actor.mana >= _cost(origin)

func spend(item: Actor.Item) -> void:
	actor.start_control_cooldown()
	actor.mana -= _cost(origin)
	if origin is int:
		actor.inventory.use_held(origin)
	else:
		survey.factory.spell_fx.transfer(origin.interaction_point(), actor.global_position)
		item.use_once()
		if item.remaining_uses <= 0: _remove(origin, item, true)

func restore_origin(stage, item: Actor.Item) -> void:
	origin = null
	for index in actor.inventory.thighs.size():
		if actor.inventory.thighs[index] == item:
			origin = Actor.Inventory.THIGH_START + index
			return
	for slot in SLOTS.size() + actor.inventory.pockets.size():
		if actor.inventory.drag_item(slot) == item:
			origin = slot
			return
	for pickup in stage.pickups:
		if pickup.item == item:
			origin = pickup
			return
	for box in stage.containers:
		if box.loot.has(item):
			origin = box
			return
