extends RefCounted

const Loot := preload("res://factory_loot.gd")
const Ground := preload("res://factory/ground_pickup.gd")
const Catalog := preload("res://items/catalog.gd")
const Remote := preload("res://items/remote.gd")
const Vaults := preload("res://factory/vaults.gd")
const Item := preload("res://items/item.gd")
const ShockCapsule := preload("res://items/shock_capsule.gd")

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

func capture(stage) -> Dictionary:
	var inv = stage.player.inventory
	var data := {"held":list(inv._contents), "pockets":list(inv.pockets), "thighs":list(inv.thighs), "garter":id(inv.garter), "selected":inv.selected,
		"ground":[], "delays":{}, "sites":[], "records":[],
		"initial":stage.containers.map(func(box): return list(stage._initial_stock[box]))}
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
		data.sites.append([id(site.item),site.height])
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
		elif item.supply_id in Catalog.ids("tool"):
			data.records.back().append({"tool":item.supply_id})
			if item.last_pick_use: data.records.back()[10].last_pick = true
		elif item.relic:
			data.records.back().append({"relic":item.relic})
			if item.relic == Item.Relic.STONE: data.records.back()[10].stored_mana = item.stored_mana
		elif item.supply_id in Catalog.FIELD_ITEMS:
			data.records.back().append({"field":item.supply_id})
			if item.opened: data.records.back()[10].opened = true
		elif item.is_garter:
			data.records.back().append({"garter":true})
		elif item is Remote:
			data.records.back().append({"remote":item.ready_at,"rarity":item.rarity})
		elif item.handover_room:
			data.records.back().append({"handover":item.handover_room})
		i += 1
	return data

func _extra(record: Array, vault_seed: int) -> Item:
	if record.size() > 10 and record[10].has("field"): return Catalog.make(record[10].field)
	if record.size() > 10 and record[10].has("relic"): return Catalog.relic(record[10].relic)
	if record.size() > 10 and record[10].has("shard"): return Catalog.shard(record[10].shard)
	if record.size() > 10 and record[10].get("needle",false): return Catalog.make(&"needle")
	if record.size() > 10 and record[10].get("prepared_needle",false): return Catalog.prepared_needle()
	if record.size() > 10 and record[10].has("tool"):
		return Catalog.supply(record[10].tool)
	if record.size() > 10 and record[10].get("garter",false):
		var ring := Catalog.make(&"garter")
		ring.tier = clampi(record[5],2,4)
		return ring
	if record.size() > 10 and record[10].has("remote"):
		return Remote.new(record[10].rarity == Item.Rarity.RARE)
	if record.size() >= 10:
		if record[9]: return Catalog.recording(record[9],record[5])
		if record[8] and StringName(record[8]) in Catalog.ids("paper"): return Catalog.make(record[8])
	if record[7]:
		return Catalog.make(&"capsule")
	var code: StringName = record[4]
	if String(code).begins_with("pin_"):
		return Vaults.card(String(code).trim_prefix("pin_"),vault_seed)
	var item: Item
	if code == &"":
		item = Catalog.make(&"master_key")
	elif code == Catalog.BindingKey.key_for:
		item = Catalog.make(&"binding_key")
	elif String(code).begins_with("access_"):
		item = Catalog.access_card("",code)
	else:
		item = Catalog.key_for("",code)
	item.tier = record[5]
	item.display_name = record[6]
	return item

func restore(stage, data: Dictionary) -> void:
	var knives := knife_ids(data)
	for number in range(pool.size(), data.records.size()+1):
		if number in knives:
			var knife: Item = stage.player.make_magic_knife(stage.player.blade_limit())
			stage.player.magic_knives.append(knife)
			id(knife)
		else:
			id(_extra(data.records[number-1],stage.vault_seed))
	for i in data.records.size():
		var item := pool[i+1]
		var row: Array = data.records[i]
		if row.size() > 10:
			if item.document_id == &"shift": item.handover_room = row[10].get("handover", "")
			if item.relic == Item.Relic.STONE: item.stored_mana = row[10].get("stored_mana", 0.0)
			if item.supply_id == &"energy_pouch": item.opened = row[10].get("opened", false)
		if item is Remote and row.size() > 10:
			item.ready_at = row[10].remote
		Loot.restore_wear(item,row[0],stage.player.build.points.y,row.size()>10 and row[10].get("last_pick",false))
		if i+1 in knives:
			# Preserve the remaining uses of old three-use blades up to the new limit.
			var left: int = data.get("knife_limit", 3) - item.uses_spent
			item.uses_spent = item.maximum_uses - clampi(left, 1, item.maximum_uses)
		item.quantity = row[1]
		item.height = row[2]
		item.stack_members.assign(resolve(row[3]))
	if data.has("initial"):
		for i in data.initial.size(): stage._initial_stock[stage.containers[i]] = resolve(data.initial[i])
	for row: Array in data.ground:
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
	var inv = stage.player.inventory
	inv._contents.assign(resolve(data.held))
	var saved_pockets := resolve(data.pockets)
	saved_pockets.resize(inv.pockets.size())
	inv.pockets.assign(saved_pockets)
	inv.thighs.assign(resolve(data.get("thighs",[0,0])))
	inv.garter = pool[data.get("garter",0)]
	inv.selected = data.selected
	inv.feet_occupancy_changed.emit()
	inv.changed.emit()
