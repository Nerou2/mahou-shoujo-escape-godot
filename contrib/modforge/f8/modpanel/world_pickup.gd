extends RefCounted

const Access := preload("res://modpanel/access.gd")
const Ground := preload("res://factory/ground_pickup.gd")
const Shelf := preload("res://factory/shelf_pickup.gd")
const Fixture := preload("res://search_fixture.gd")

static func enabled() -> bool:
	return Access.enabled_for("pickup")

static func visible_box(stage, box) -> bool:
	if not is_instance_valid(box) or box.is_queued_for_deletion() or not box.is_visible_in_tree(): return false
	if not box.door or not box.door.opened or box.door.has_lock or box.loot.is_empty(): return false
	return stage.perception.target_anchor(box, box.survey_bounds()) != Vector2.INF

static func _visible_item(stage, pickup) -> bool:
	if not is_instance_valid(pickup) or pickup.is_queued_for_deletion(): return false
	if pickup is Ground:
		if not pickup.settled: return false
	elif pickup is Shelf:
		if not pickup.get_parent().opened: return false
	else: return false
	return pickup.item and not pickup.concealed() and stage.get_node("Sight").can_see(pickup.interaction_point(), false, true)

static func slot_for(actor, item) -> int:
	var bag = actor.inventory
	var stack: int = bag.stack_slot(item)
	if stack >= 0 and stack < actor.PICKUP_ORDER.size() and stack != bag.bell_hand and bag.can_receive(stack, item):
		return stack
	for slot: int in [bag.selected] + actor.PICKUP_ORDER:
		if slot != bag.bell_hand and bag.can_receive(slot, item): return slot
	return -1

static func take(stage, source, item) -> bool:
	if not enabled() or not item or not is_instance_valid(source): return false
	if source is Fixture:
		if not visible_box(stage, source) or item not in source.loot: return false
	elif not _visible_item(stage, source) or source.item != item: return false
	var actor = stage.player
	var slot := slot_for(actor, item)
	# 让原版按持有位置处理高度、堆叠和背包消耗，成功后再从原处移走同一件物品。
	var height: int = actor.held_height(slot) if slot >= 0 else 0
	if slot < 0 or not actor.inventory.receive(item, slot, height, height):
		stage._blocked("没有可用栏位，物品留在原处")
		actor.action_resolved.emit(false)
		return false
	stage._stop_absorption()
	actor.clear_bolt_press()
	if source is Fixture:
		stage.finish_box_pickup(source, item)
	else:
		source.finish_remote_pickup()
		stage.perception.observe(item)
		actor.report_action("已拾取%s" % item.inventory_label(), &"take", item)
		actor.action_resolved.emit(true)
	actor.voluntary_action.emit()
	return true

static func click(stage, screen: Vector2) -> bool:
	var actor = stage.player
	if not enabled() or stage.get_tree().paused or actor.locked or actor.restraint_controls or actor.escape.target: return false
	if stage.bed.transferring or actor.transfer_destination >= 0 or actor.posture_target >= 0 or stage.hold_target: return false
	if stage.get_node("Overlay/Location/InventoryBar").manipulate.button_pressed or stage.get_node("PatrolEncounter").is_towing(): return false
	var point: Vector2 = stage.get_canvas_transform().affine_inverse() * screen
	var tag: int = stage.perception.tag_at(screen)
	var pickup = stage.perception.pickup_for(stage.perception.findings[tag]) if tag >= 0 else stage.nearest_pickup(point, false, true)
	if _visible_item(stage, pickup):
		take(stage, pickup, pickup.item)
		return true
	stage._mod_open_box = null
	if tag >= 0: return false
	for box in stage.containers:
		if not box.survey_bounds().grow(2).has_point(point) or not visible_box(stage, box): continue
		# 柜门把手仍按原版操作，点柜身才显示物品清单。
		if box.door.points_at_handle(point) and stage.interaction_slot(box.door) >= 0: return false
		stage._mod_open_box = box
		return true
	return false
