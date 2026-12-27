extends RefCounted

const Loot := preload("res://factory_loot.gd")
const Ground := preload("res://factory/ground_pickup.gd")
const Item := preload("res://items/item.gd")
const ShockCapsule := preload("res://items/shock_capsule.gd")
const Capsule := preload("res://items/shock_capsule.tres")
const Inventory := preload("res://player/inventory.gd")

const AIRBORNE := ["_elapsed","_start","_landing","_direction","_at_side","_lift","_scatter","_throw_scale","_fall_height"]

# A stacked item can belong to the original cabinet and a carried stack at once.
# Keep one ID per instance so confiscation and restocking still agree.
var pool: Array[Item] = [null]
var ids := {}
var box_indices := {}

func _init(stage) -> void:
	for i in stage.containers.size():
		var box = stage.containers[i]
		box_indices[box] = i
		for item in stage._initial_stock[box]:
			id(item)

func id(item: Item) -> int:
	if item == null:
		return 0
	if not ids.has(item):
		ids[item] = pool.size()
		pool.append(item)
	return ids[item]

func list(items: Array) -> Array:
	return items.map(id)

func resolve(numbers: Array) -> Array:
	return numbers.map(func(i): return pool[i])

static func knife_ids(data: Dictionary) -> Array:
	# Earlier saves tracked just one blade.
	if data.has("knife"): return [data.knife]
	return data.get("knives",[])

# 沿用原版地面物品的碰撞半径、拾取距离和视线检查。只查询场景，
# 不生成掉落节点，也不改变物品高度、玩家状态或随机数序列。
static func _nearby_points(actor) -> PackedVector2Array:
	var origin: Vector2 = actor.global_position
	var space: PhysicsDirectSpaceState2D = actor.get_world_2d().direct_space_state
	var shape := CircleShape2D.new()
	shape.radius = Ground.CLEARANCE
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1
	query.exclude = [actor.get_rid()]
	var ray := PhysicsRayQueryParameters2D.create(origin, origin, actor.collision_mask | 1, query.exclude)
	var points := PackedVector2Array()
	for radius in [Ground.REACH - 1.0, 12.0, 6.0, 0.0]:
		for i in (12 if radius else 1):
			var at := origin + Vector2.from_angle(actor.marker.global_rotation + TAU * i / 12.0) * float(radius)
			query.transform = Transform2D(0.0, at)
			if not space.intersect_shape(query, 1).is_empty(): continue
			ray.to = at
			if radius and not space.intersect_ray(ray).is_empty(): continue
			points.append(at)
		if points.size() >= Inventory.MAX_EXTRA_POCKETS: break
	return points

func _save_extra(actor, data: Dictionary) -> void:
	var slots: Array = actor.inventory.pockets
	var standard := Inventory.pocket_capacity(actor.build.saved_points().z)
	while data.pockets.size() < standard: data.pockets.append(0)
	if slots.size() <= standard: return
	var tail: Array = data.pockets.slice(standard)
	data.pockets.resize(standard)
	if tail.count(0) == tail.size(): return
	var points := _nearby_points(actor)
	if points.is_empty():
		data.pocket_error = "身旁没有能放下扩展格物品的位置，请移到空旷处再存档。"
		return
	# 扩展格只借用原版地面记录，附表不复制物品。原版重存会自然舍弃附表。
	var hints := {}
	var taken: Array = data.held + data.pockets + data.thighs + [data.garter]
	for row in data.ground + data.sites: taken.append(row[0])
	for i in tail.size():
		var number: int = tail[i]
		if not number: continue
		if number in taken or hints.has(number) or standard + i >= Inventory.MAX_POCKETS:
			data.pocket_error = "扩展格的物品记录冲突，请整理背包后再存档。"
			return
		var at := points[hints.size() % points.size()]
		data.ground.append([number, at])
		hints[number] = [standard + i, at]
	data.mod_pocket_slots = hints

# 只取回附表所指的那一条静止地面记录。位置变更或附表失效时，以原版位置为准。
func _restore_extra(actor, data: Dictionary, saved: Array) -> Dictionary:
	var hints = data.get("mod_pocket_slots")
	var restored := {}
	if not Inventory.BuildMode.allows_panel() or not hints is Dictionary: return restored
	var standard := Inventory.pocket_capacity(actor.build.points.z)
	if data.pockets.size() != standard: return restored
	for row in data.ground:
		if row.size() != 2 or not hints.has(row[0]) or restored.has(row[0]): continue
		var hint = hints[row[0]]
		if not hint is Array or hint.size() != 2 or not hint[0] is int or not hint[1] is Vector2: continue
		var slot: int = hint[0]
		if slot < standard or slot >= Inventory.MAX_POCKETS or hint[1] != row[1]: continue
		if slot < saved.size() and saved[slot] != null: continue
		# 仅为本局的已占用格增容，不修改以后开局使用的全局配置。
		if saved.size() <= slot: saved.resize(slot + 1)
		saved[slot] = pool[row[0]]
		restored[row[0]] = true
	return restored

func capture(stage) -> Dictionary:
	var inv = stage.player.inventory
	var data := {"held":list(inv._contents), "pockets":list(inv.pockets), "thighs":list(inv.thighs), "garter":id(inv.garter), "selected":inv.selected,
		"ground":[], "delays":{}, "sites":[], "records":[]}
	for node in stage.get_node("GroundItems").get_children():
		if node.item and not node.is_queued_for_deletion():
			var drop := [id(node.item),node.global_position]
			if not node.settled:
				var flight := {}
				for field in AIRBORNE:
					flight[field] = node.get(field)
				drop.append(flight)
			data.ground.append(drop)
			if node.patrol_delay > 0:
				data.delays[drop[0]] = node.patrol_delay
	for site in stage.crevices:
		if site.has_meta(&"scene_id"):
			# 原版无法指向新增墙缝。共用档保存同一工具的地面位置，MOD 再按物品编号装回。
			if site.item: data.ground.append([id(site.item), site.global_position + site.inward * 14.0])
			continue
		data.sites.append([id(site.item),site.height])
	if Inventory.BuildMode.allows_panel(): _save_extra(stage.player, data)
	if stage.player.has_magic_knife():
		data.knives = list(stage.player.magic_knives.filter(func(item): return item.usable()))
		data.knife_limit = stage.player.magic_knife.maximum_uses
	var i := 1
	while i < pool.size():
		var item := pool[i]
		data.records.append([item.uses_spent,item.quantity,item.height,list(item.stack_members),item.key_for,
			item.tier,item.display_name,item is ShockCapsule,item.document_id,item.recording_id])
		if item.is_shard:
			data.records.back().append({"shard":item.rarity})
		elif item.is_needle:
			data.records.back().append({"needle":true} if item.reusable else {"prepared_needle":true})
		elif item.supply_id in Loot.Supplies.TOOLS:
			data.records.back().append({"tool":item.supply_id})
			if item.last_pick_use: data.records.back()[10].last_pick = true
		elif item.relic:
			data.records.back().append({"relic":item.relic})
		elif item.is_garter:
			data.records.back().append({"garter":true})
		elif item is Loot.Remote:
			data.records.back().append({"remote":item.ready_at,"rarity":item.rarity})
		i += 1
	return data

func _extra(record: Array, vault_seed: int) -> Item:
	if record.size() > 10 and record[10].has("relic"): return Loot.relic(record[10].relic)
	if record.size() > 10 and record[10].has("shard"): return Loot.shard(record[10].shard)
	if record.size() > 10 and record[10].get("needle",false): return Loot.Needle.duplicate()
	if record.size() > 10 and record[10].get("prepared_needle",false): return Loot.prepared_needle()
	if record.size() > 10 and record[10].has("tool"):
		return Loot.supply(record[10].tool)
	if record.size() > 10 and record[10].get("garter",false):
		var ring := Loot.garter()
		ring.tier = clampi(record[5],2,4)
		return ring
	if record.size() > 10 and record[10].has("remote"):
		return Loot.Remote.new(record[10].rarity == Item.Rarity.RARE)
	if record.size() >= 10:
		if record[9]: return Loot.recording(record[9],record[5])
		if record[8]:
			for i in Loot.FILES.size():
				if Loot.FILES[i][0]==record[8]: return Loot.document(i)
	if record[7]:
		return Capsule.duplicate()
	var code: StringName = record[4]
	if String(code).begins_with("pin_"):
		return Loot.Vaults.card(String(code).trim_prefix("pin_"),vault_seed)
	var item: Item
	if code == &"":
		item = Loot.master_key()
	elif code == Loot.BindingKey.key_for:
		item = Loot.restraint_key()
	elif String(code).begins_with("access_"):
		item = Loot.access_card("",code)
	else:
		item = Loot.key_for("",code)
	item.tier = record[5]
	item.display_name = record[6]
	return item

# Legacy layouts rolled extra cards and enemy keys. Keep the original ID
# table intact for survey references, removing only duplicate placements.
func merge_legacy_keys(data: Dictionary) -> void:
	var seen := {}
	var keep := func(number: int) -> bool:
		if not number: return true
		var code: StringName = data.items.records[number-1][4]
		if not Item.is_room_code(code): return true
		if seen.has(code): return false
		seen[code] = true
		return true
	for slots in [data.items.held,data.items.pockets]:
		for i in slots.size():
			if not keep.call(slots[i]): slots[i] = 0
	for unit in data.shift.units:
		if unit.has("cargo"): unit.cargo = unit.cargo.filter(keep)
	for site in data.items.sites:
		if not keep.call(site[0]): site[0] = 0
	data.items.ground = data.items.ground.filter(func(row): return keep.call(row[0]))
	for box in data.world.boxes:
		box.loot = box.loot.filter(keep)
	# Old patrol inspections could delete the only key for a room.
	for fixture in box_indices:
		var box: Dictionary = data.world.boxes[box_indices[fixture]]
		for item in fixture.loot:
			if item.is_room_key() and keep.call(ids[item]):
				box.loot.append(ids[item])
		box.searched = box.loot.is_empty()

func restore(stage, data: Dictionary) -> void:
	var knives := knife_ids(data)
	while pool.size() <= data.records.size():
		if pool.size() in knives:
			var knife: Item = stage.player.make_magic_knife(stage.player.blade_limit())
			stage.player.magic_knives.append(knife)
			id(knife)
		else:
			id(_extra(data.records[pool.size()-1],stage.vault_seed))
	for i in data.records.size():
		var item := pool[i+1]
		var row: Array = data.records[i]
		if item is Loot.Remote and row.size() > 10:
			item.ready_at = row[10].remote
		Loot.restore_wear(item,row[0],stage.player.build.points.y,row.size()>10 and row[10].get("last_pick",false))
		if i+1 in knives:
			# Preserve the remaining uses of old three-use blades up to the new limit.
			var left: int = data.get("knife_limit", 3) - item.uses_spent
			item.uses_spent = item.maximum_uses - clampi(left, 1, item.maximum_uses)
		item.quantity = row[1]
		item.height = row[2]
		item.stack_members.assign(resolve(row[3]))
	var inv = stage.player.inventory
	var saved_pockets := resolve(data.pockets)
	saved_pockets.resize(inv.pockets.size())
	var restored := _restore_extra(stage.player, data, saved_pockets)
	for row: Array in data.ground:
		if restored.has(row[0]): continue
		var node := Ground.new()
		stage.get_node("GroundItems").add_child(node)
		node.global_position = row[1]
		node.item = pool[row[0]]
		node.patrol_delay = data.get("delays",{}).get(row[0],0.0)
		node._support_height = stage.needle_height_at if node.item.is_needle else stage.player.support_height_at
		if row.size() == 2:
			node._settle()
		else:
			node._owner_rid = stage.player.get_rid()
			for field in AIRBORNE:
				node.set(field,row[2][field])
		stage._register_ground(node)
	for i in data.sites.size():
		var site = stage.crevices[i]
		site.item = pool[data.sites[i][0]]
		site.height = data.sites[i][1]
		site.queue_redraw()
	inv._contents.assign(resolve(data.held))
	inv.pockets.assign(saved_pockets)
	inv.thighs.assign(resolve(data.get("thighs",[0,0])))
	inv.garter = pool[data.get("garter",0)]
	inv.selected = data.selected
	inv.feet_occupancy_changed.emit()
	inv.changed.emit()
