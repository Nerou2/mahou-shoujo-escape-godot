extends RefCounted

const Access := preload("res://modpanel/access.gd")
const Vaults := preload("res://factory/vaults.gd")
const Inventory := preload("res://player/inventory.gd")
const Ground := preload("res://factory/ground_pickup.gd")

var active := false
var protected := {}
var displaced := {}

static func enabled() -> bool:
	return Access.enabled_for("retain")

static func carried(bag: Inventory) -> Array:
	return bag._contents + bag.thighs + bag.pockets + [bag.garter]

func begin(actor) -> void:
	if not enabled(): return
	active = true
	for item in carried(actor.inventory):
		if item:
			for member in item.stack_items(): protected[member] = true

func renew_pins(seed: int) -> void:
	# 仅更新密码卡的说明。保留卡片本身及它在混合卡堆中的位置。
	for item in protected:
		if item.is_vault_card():
			Vaults.card(String(item.key_for).trim_prefix("pin_"), seed, {item.key_for:item})

func keeps_pin(stage, room: String) -> bool:
	var key := StringName("pin_" + room)
	for item in protected:
		if item.key_for == key: return true
	# 精英可能在收押结束之后才出现，原版回收的旧卡此时已不在玩家身上。
	for item in carried(stage.player.inventory):
		if item and item.has_key(key): return true
	for node in stage.pickups:
		if node.item and not node.is_queued_for_deletion() and node.item.has_key(key): return true
	return false

func protect_drop(stage, item) -> bool:
	if not enabled(): return false
	if not active and stage.player.being_escorted:
		# 读档后可从配发中途继续。触发掉落时，失效的栏位已经被清空。
		begin(stage.player)
	if not active: return false
	if not protected.has(item):
		if not stage.player.being_escorted: return false
		for member in item.stack_items(): protected[member] = true
	# 配发可能连续改变栏位。暂时按原版放到身旁，等最终装备确定后再找新位置。
	var node := Ground.new()
	stage.get_node("GroundItems").add_child(node)
	node.drop_from(stage.player, item, true)
	node.patrol_delay = 30.0
	stage._register_ground(node)
	displaced[item] = node
	return true

func _store(actor, item) -> String:
	var bag: Inventory = actor.inventory
	var thigh: bool = actor.body.thigh_storage_site() != &""
	for index in bag._contents.size():
		if index == bag.bell_hand or index == bag.handle_slot or not bag.slot_enabled(index): continue
		if Inventory.can_stack(bag.item_at(index), item):
			bag._merge_stack(bag.item_at(index), item)
			bag.changed.emit()
			return bag.slot_label(index)
	for slots in [bag.pockets, bag.thighs]:
		if is_same(slots, bag.thighs) and not thigh: continue
		for other in slots:
			if Inventory.can_stack(other, item):
				bag._merge_stack(other, item)
				bag.changed.emit()
				return "大腿收纳格" if is_same(slots, bag.thighs) else "背包"
	for index in actor.PICKUP_ORDER:
		if not bag.has_room(index): continue
		bag._contents[index] = item
		item.height = actor.held_height(index)
		if index == Inventory.Slot.FEET: bag.feet_occupancy_changed.emit()
		bag.changed.emit()
		return bag.slot_label(index)
	var pocket := bag.pockets.find(null)
	if pocket >= 0:
		bag.pockets[pocket] = item
		bag.changed.emit()
		return "背包"
	var free := bag.thighs.find(null)
	if thigh and free >= 0:
		bag.thighs[free] = item
		bag.thigh_load_changed.emit(bag.thigh_count())
		bag.changed.emit()
		return "大腿收纳格"
	return ""

func finish(stage) -> void:
	if not active: return
	var actor = stage.player
	var remaining := PackedStringArray()
	var moved := PackedStringArray()
	for item in displaced.keys():
		var node = displaced[item]
		if not is_instance_valid(node) or node.is_queued_for_deletion() or node.item != item: continue
		var label: String = item.inventory_label()
		var destination := _store(actor, item)
		if destination.is_empty():
			remaining.append(label)
		else:
			node.finish_remote_pickup()
			moved.append(label + " → " + destination)
	active = false
	displaced.clear()
	protected.clear()
	if not moved.is_empty():
		actor.action_reported.emit("物品已转存：" + "、".join(moved), &"info")
	if not remaining.is_empty():
		var message := "栏位不足，以下物品已放在身旁，可拾取：" + "、".join(remaining)
		actor.action_reported.emit(message, &"info")
		var panel = stage.get_node_or_null("/root/ModPanel")
		if panel: panel.note(message)
