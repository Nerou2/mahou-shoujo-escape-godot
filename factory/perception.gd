extends Node2D

const Playfield := preload("res://factory/playfield.gd")
const Spell := preload("res://player/spell.gd")
const Pickup := preload("res://factory/item_pickup.gd")
const WallVent := preload("res://factory/wall_vent.gd")
const WallCrevice := preload("res://factory/wall_crevice.gd")
const GroundPickup := preload("res://factory/ground_pickup.gd")
const Item := preload("res://items/item.gd")
const Style := preload("res://factory/interface_finish.gd")
const Openable := preload("res://factory/openable.gd")
const HingedDoor := preload("res://factory/hinged_door.gd")
const Patrol := preload("res://factory/patrol.gd")
const SearchFixture := preload("res://search_fixture.gd")
const Spring := preload("res://factory/mana_spring.gd")
const Plan := preload("res://factory/floor.gd")
const HIT_CELL_SIZE := 128.0
const AREAS := [
	[&"cell", Plan.START_CELL, "牢房", "南侧牢门通往走廊"],
	[&"storage", Plan.STORAGE, "储物室", "货架和运输箱之间留有搬运通道。"],
	[&"hall", Plan.HALL, "走廊", "这条通道连接牢房、储物室和出口大门。"],
	[&"landing", Plan.EXIT_LANDING, "出口", "钢制门槛外是基地出口。"],
]
signal survey_changed
signal fixture_discovered(subject: Node2D)
signal scanned(count: int)

var _tags := Node2D.new()
var _focus := Node2D.new()
var directions := preload("res://factory/skill_directions.gd").new()
var known := {}
var sensed := {}
const NO_CONTENTS := {"items": [], "summary": ""}
var _box_contents := {}
var _scanning_spell := false
var restored_view := false
var _world_dirty := true
var _scan_area := Rect2()
var _pickups_dirty := true
var _scan_pickups: Array[Pickup] = []
var _scan_fixtures: Array[Node2D] = []
var _last_eye_level := -1
var _last_sight_revision := -1
var _last_open := false
@onready var sight = $"../Sight"
var findings: Array[Dictionary] = []
var indices := {}
# Reinforcements can supply an unlimited number of disposable shards.
const SHARD_SWEEP := 32
var _shard_exits := 0
var _vacant_shards: Array[int] = []
# Finding IDs never shift. Keep discovery order for overlapping labels and hit tests.
var _moving_indices: Array[int] = []
var _live_hits: Array[int] = []
var _fixed_hits: Dictionary[Vector2i, Array] = {}
var _area_indices: Array[int] = []
var _tag_indices: Array[int] = []
var _pickup_area := Rect2()
var _near_tags: Array[int] = []
var _near_hits: Array[int] = []
var _cycle_order: Array[int] = []
var _focus_glow := 0.0
var _focus_tween: Tween
# A line is inspectable in the field but never enters the item discovery list.
var selected_line
var selected := -1:
	set(value):
		selected = value
		if value < 0 and _focus_tween:
			_focus_tween.kill()
			_focus.queue_redraw()
var hovered := -1
var new_count := 0
var last_canvas := Transform2D.IDENTITY
var _inspected_open := false
var _spring_units := -1
var _shelf_item: Item
@onready var factory = get_parent()
@onready var encounter = $"../PatrolEncounter"
@onready var hud = $"../Overlay/Location"
@onready var magic_hud = $"../Overlay/Location/MagicHUD"

func _ready() -> void:
	_tags.z_as_relative = false
	_tags.z_index = 8
	add_child(_tags)
	_tags.draw.connect(_draw_tags)
	_tags.add_child(_focus)
	_focus.show_behind_parent = true
	_focus.draw.connect(_draw_focus)
	get_tree().node_added.connect(_scene_changed)
	get_tree().node_removed.connect(_scene_changed.bind(false))

func _refresh_drawing() -> void:
	queue_redraw()
	_tags.queue_redraw()

func _scene_changed(node: Node, added := true) -> void:
	if node.is_in_group(&"survey_fixtures"):
		_scan_area = Rect2()
	elif node.is_in_group(&"survey_pickups"):
		if not added:
			_scan_pickups.erase(node)
			return
		_pickups_dirty = true
	else:
		return
	_world_dirty = true

func observe(subject: Variant) -> void:
	if known.has(subject): return
	known[subject] = true
	if subject is Node2D:
		fixture_discovered.emit(subject)

func on_spell_cast(spell: Spell, result: Spell.Result, _method: Spell.Method) -> void:
	if result != Spell.Result.SUCCESS or spell.effect != Spell.Effect.PERCEPTION:
		return
	var view: Rect2 = sight.view()
	_scan(view)
	_scanning_spell = true
	restored_view = factory.player.body.trait_of("blinded") > 0 and sight.restore(view)
	new_count = 0
	if factory.get("traps"):
		new_count += factory.traps.reveal(sight)
		for arm in factory.capture_arms:new_count+=arm.reveal()
		if factory.lines:new_count+=factory.lines.reveal()
	_scan(view)
	_scanning_spell = false
	directions.scan(factory)
	_refresh_drawing()
	survey_changed.emit()
	scanned.emit(new_count)

# Keep tree order for discovery. Only the broad phase is shared across camera steps.
func _sync_scan_area(view: Rect2) -> void:
	if not _scan_area.encloses(view):
		_scan_area = view.grow(96.0)
		_scan_fixtures.clear()
		for fixture in get_tree().get_nodes_in_group(&"survey_fixtures"):
			if not factory.is_ancestor_of(fixture) or fixture.get_parent() is SearchFixture:
				continue
			var bounds: Rect2 = fixture.map_pointer_bounds() if fixture is HingedDoor else fixture.survey_bounds()
			if bounds.intersects(_scan_area):
				_scan_fixtures.append(fixture)
		_pickups_dirty = true
	if not _pickups_dirty:
		return
	_pickups_dirty = false
	_scan_pickups.clear()
	for pickup: Pickup in get_tree().get_nodes_in_group(&"survey_pickups"):
		if not factory.is_ancestor_of(pickup):
			continue
		# A throw may cross the viewport before landing. Shelves use the cabinet outline.
		if pickup is GroundPickup and pickup.settled and not _pickup_bounds(pickup).intersects(_scan_area):
			continue
		_scan_pickups.append(pickup)

func _pickup_bounds(pickup: Pickup) -> Rect2:
	if factory.locker and pickup == factory.locker.shelf:
		return _bounds(factory.locker, factory.locker.FOOTPRINT)
	return _bounds(pickup, Vector2(14,14))

func _scan(view: Rect2) -> void:
	_sync_scan_area(view)
	for pickup in _scan_pickups:
		if not pickup.item:
			continue
		# Placement and landing update known drops. A spell can still sense one.
		if pickup is GroundPickup and not _scanning_spell and indices.has(pickup.item):
			continue
		var bounds := _pickup_bounds(pickup)
		if bounds.intersects(view):
			_record(pickup.item, bounds, pickup.item.localized_name(), surface_detail(pickup), pickup)
		var container: Node = _container_for(pickup)
		if container.is_in_group(&"survey_fixtures"):
			_fixture(container, view)
	for fixture in _scan_fixtures:
		_fixture(fixture, view)
	if _scanning_spell:
		for unit:Patrol in encounter.enemies:
			_fixture(unit, view)
	var floor_node = factory.get_node("Floor")
	for i: int in sight.room.wall_indices_in(view):
		var wall: Rect2 = floor_node.walls[i]
		_fixture(wall, view)
	if factory.has_method("room_summary"):
		for patch: Dictionary in floor_node.patches:
			if not patch.area.intersects(view):
				continue
			var key := StringName(patch.name)
			# Multi-part rooms share one entry. Retest when another section enters view.
			var index: int = indices.get(key, -1)
			if not _scanning_spell and index >= 0 and findings[index].bounds == patch.area:
				continue
			_record(key, patch.area, patch.name, factory.room_summary(patch.name))
		return
	for area in AREAS:
		var tiles: Rect2i = area[1]
		var bounds := Rect2(tiles.position * Plan.CELL, tiles.size * Plan.CELL).grow(-Plan.WALL * 0.5)
		if bounds.intersects(view):
			_record(area[0], bounds, area[2], area[3])

func _container_for(pickup: Pickup) -> Node:
	return pickup if pickup.is_in_group(&"survey_fixtures") else pickup.get_parent()

func _bounds(node: Node2D, size: Vector2) -> Rect2:
	return node.global_transform * Rect2(-size * 0.5, size)

func _fixture(subject: Variant, view: Rect2) -> void:
	# A known cabinet can still reveal new contents. Spell scans also revisit hidden fixtures.
	var recorded := not _scanning_spell and indices.has(subject)
	var searchable: bool = subject is SearchFixture and subject.searchable
	if recorded and not searchable:
		return
	var bounds: Rect2 = subject if subject is Rect2 else subject.survey_bounds()
	if not bounds.intersects(view):
		return
	# The cabinet and its contents share one visibility test, but each item
	# can be discovered independently (including by a perception spell).
	var in_sight := false
	if not recorded:
		var hidden: bool = subject is Node and subject.is_in_group(&"survey_secrets")
		if _can_discover(subject, hidden, null):
			if target_anchor(subject, bounds, null, _scanning_spell) == Vector2.INF:
				return
			in_sight = true
			if _scanning_spell and subject is Patrol:
				new_count += subject.cargo.size() - subject.sensed_cargo
				subject.sensed_cargo = subject.cargo.size()
			var info: Array = factory.describe_fixture(subject, false)
			if not info.is_empty():
				_record_visible(subject, bounds, info[0], fixture_summary(info), null, null, hidden)
	if not searchable:
		return
	var concealed: bool = subject.door.has_lock or not subject.door.opened
	if subject.kind == "safe" and (concealed or _scanning_spell):
		return
	for item: Item in subject.loot:
		if not _can_discover(item, concealed, null):
			continue
		if not in_sight:
			if target_anchor(subject, bounds, null, _scanning_spell) == Vector2.INF:
				return
			in_sight = true
		_record_visible(item, bounds, item.localized_name(), "", null, subject, concealed)

static func fixture_summary(info: Array) -> String:
	# Pixel exhibits include an empty door type before the model path.
	var detail := String(TranslationServer.translate(info[1]))
	return String(TranslationServer.translate(info[3])) + " · " + detail if info.size() > 3 and info[3] != "" else detail

func target_anchor(key: Variant, bounds: Rect2, pickup: Pickup = null, spell := false) -> Vector2:
	if key is WallVent:
		return key.global_position if key.in_front(factory.player.global_position) and sight.can_see(key.global_position, spell, true) else Vector2.INF
	if key is Spring and key.remaining<=0:return Vector2.INF
	if key is Patrol:
		return key.global_position if sight.can_see(key.global_position, spell, true) else Vector2.INF
	if factory.locker and pickup == factory.locker.shelf:
		if sight.can_see(pickup.global_position, spell):
			return pickup.global_position
		if spell or sensed.has(key):
			return sight.visible_anchor(factory.locker.survey_bounds(), PackedVector2Array(), spell)
		return Vector2.INF
	if pickup or key is Pickup:
		var point: Vector2 = pickup.global_position if pickup else key.global_position
		return point if sight.can_see(point, spell) else Vector2.INF
	if key is Openable and key.get_parent() == factory.get_node("Doors"):
		var handle: Vector2 = key.handle_toward(factory.player.global_position)
		if key.has_handle and sight.can_see(handle, spell):
			return handle
		return sight.visible_anchor(bounds, key.sight_leaf(), spell)
	return sight.visible_anchor(bounds, PackedVector2Array(), spell)

func _record(key: Variant, bounds: Rect2, title: String, detail: String, pickup: Pickup = null) -> void:
	var hidden: bool = pickup != null and pickup.concealed()
	if _can_discover(key, hidden, pickup) and target_anchor(key, bounds, pickup, _scanning_spell) != Vector2.INF:
		_record_visible(key, bounds, title, detail, pickup, null, hidden)

func _can_discover(key: Variant, hidden: bool, pickup: Pickup) -> bool:
	if _scanning_spell:
		return restored_view or hidden or (key is Patrol and not key.cargo.is_empty())
	if not hidden or sensed.has(key):
		return true
	if key is WallCrevice:
		return known.has(key) or (factory.player.build.skill(&"eye") >= 2 and sight.can_see(key.global_position,false,true)) or (key.in_range(factory.player, WallCrevice.DISCOVERY_RADIUS) and sight.room.sees(key.global_position))
	return key is WallVent or (pickup is WallCrevice and known.has(key))

func _record_visible(key: Variant, bounds: Rect2, title: String, detail: String, pickup: Pickup, box: SearchFixture, hidden: bool) -> void:
	if _scanning_spell and not sensed.has(key):
		if not known.has(key) or (hidden and not key is WallCrevice):
			new_count += 1
		sensed[key] = true
		if box:
			_box_contents.erase(box)
	observe(key)
	var existing: int = indices.get(key, -1)
	if existing >= 0:
		var entry := findings[existing]
		if pickup:
			entry.detail = detail
		if key is StringName or box:
			entry.bounds = bounds
		return
	var record := {"key":key, "bounds":bounds, "title":title, "detail":detail, "pickup":null,"box":null}
	var index := findings.size()
	if key is Item and key.is_shard and not _vacant_shards.is_empty():
		index = _vacant_shards.pop_back()
		findings[index] = record
	else:
		findings.append(record)
	_cycle_order.clear()
	if key is StringName:
		_area_indices.append(index)
	# Poll continuous motion here. Pushed furniture reports its own displacement.
	if key is Patrol or key is HingedDoor:
		_moving_indices.append(index)
	if key is Node:
		_pickup_area = Rect2()
		key.tree_exiting.connect(_forget_fixture.bind(key), CONNECT_ONE_SHOT)
	if key is Patrol or (key is SearchFixture and key.searchable) or (key is Node and key.is_in_group(&"survey_secrets")):
		_tag_indices.append(index)
	if key is WallVent and not key.exit_label.is_empty():
		title = key.exit_label
	indices[key] = index
	if key is Item:
		_locate_item(index, pickup, box)
		return
	if key is Openable and key.get_parent() == factory.get_node("Doors"):
		findings[index].door_bounds = key.map_pointer_bounds()
	if key is Node:
		for bucket: Array in _hit_buckets(findings[index]):
			bucket.append(index)

# Only loose items need a label and a separate hit target. Reuse the finding
# when dropped again, preserving discovery order even after a stack changes.
func _locate_item(index: int, pickup: Pickup, box: SearchFixture) -> void:
	_pickup_area = Rect2()
	var entry := findings[index]
	if pickup and not entry.pickup:
		_tag_indices.insert(_tag_indices.bsearch(index), index)
		_live_hits.insert(_live_hits.bsearch(index), index)
	elif not pickup and entry.pickup:
		_tag_indices.erase(index)
		_live_hits.erase(index)
	if pickup is GroundPickup and pickup != pickup_for(entry):
		pickup.tree_exiting.connect(_ground_exited.bind(index, pickup), CONNECT_ONE_SHOT)
	entry.pickup = weakref(pickup) if pickup else null
	entry.box = box
	if box:
		entry.detail = tr("%s内") % box.title()
		entry.bounds = box.survey_bounds()
	var item: Item = entry.key
	entry.cover = Style.stack_face(item)
	var title := item.inventory_label()
	if entry.title != title:
		entry.title = title
		entry.erase("tag_extent")

func _ground_exited(index: int, ground: GroundPickup) -> void:
	# The same item can be dropped again before the old node exits.
	var source: WeakRef = findings[index].pickup
	if source and source.get_ref() == ground:
		_locate_item(index, null, null)
		_refresh_drawing()
		if findings[index].key.is_shard:
			_shard_exits += 1
			if _shard_exits == SHARD_SWEEP:
				_prune_shards.call_deferred()

# Wait for the pickup/transfer and the entire batch of tree exits to finish.
# Reuse only dead slots, so selected items and other finding IDs stay stable.
func _prune_shards() -> void:
	_shard_exits = 0
	var stale := {}
	for item in indices:
		if item is Item and item.is_shard:
			stale[item] = indices[item]
	var inv = factory.player.inventory
	var held: Array = inv._contents.duplicate()
	held.append_array(inv.pockets)
	held.append_array(inv.thighs)
	for pickup in factory.pickups:
		held.append(pickup.item)
	for unit in encounter.enemies:
		held.append_array(unit.cargo)
	for box in factory.containers:
		held.append_array(box.loot)
	for pin in factory.annotations.pins:
		if pin.item: stale.erase(pin.item)
	for item in held:
		if item and item.is_shard:
			stale.erase(item)
			for member in item.stack_members: stale.erase(member)
	for item in stale:
		var i: int = stale[item]
		if i == selected or i == hovered or findings[i].pickup: continue
		known.erase(item)
		sensed.erase(item)
		indices.erase(item)
		findings[i] = {"key":null, "pickup":null, "box":null}
		_vacant_shards.append(i)
	_cycle_order.clear()

func _in_survey_area(entry: Dictionary, pickup: Pickup) -> bool:
	# Loose items can move after discovery. Landing invalidates the candidate lists.
	if pickup:
		return not pickup is GroundPickup or not pickup.settled or _pickup_area.has_point(pickup.global_position)
	# A room may span multiple patches. Moving targets can enter a stationary view.
	var key: Variant = entry.key
	if key is Patrol or key is HingedDoor or key is StringName:
		return true
	return _pickup_area.intersects(entry.get("door_bounds", entry.bounds), true)

func _near_indices(all_indices: Array[int]) -> Array[int]:
	var nearby: Array[int] = []
	for i in all_indices:
		var entry := findings[i]
		if _in_survey_area(entry, pickup_for(entry)):
			nearby.append(i)
	return nearby

# Relocation, landing, removal and leaving this area invalidate all three lists.
func _sync_nearby(view: Rect2) -> void:
	if _pickup_area.encloses(view):
		return
	_pickup_area = view.grow(48.0)
	_cycle_order.clear()
	_near_tags = _near_indices(_tag_indices)
	_near_hits = _near_indices(_live_hits)

static func _hit_cell(point: Vector2) -> Vector2i:
	return Vector2i((point / HIT_CELL_SIZE).floor())

func _hit_buckets(entry: Dictionary) -> Array:
	var key: Variant = entry.key
	# Patrols can move between input events. Map doors have a fixed
	# envelope covering both handles and the entire swing of the panel.
	if key is Patrol or (key is HingedDoor and not entry.has("door_bounds")):
		return [_live_hits]
	var bounds: Rect2 = entry.get("door_bounds", entry.bounds)
	var first := _hit_cell(bounds.position)
	var last := _hit_cell(bounds.end)
	var buckets := []
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			buckets.append(_fixed_hits.get_or_add(Vector2i(x, y), []))
	return buckets

func fixture_moved(node: Node2D, bounds: Rect2) -> void:
	var i: int = indices.get(node, -1)
	if i < 0:
		if bounds.intersects(_scan_area) and node not in _scan_fixtures:
			_scan_fixtures.append(node)
			_world_dirty = true
		return
	var entry := findings[i]
	var old: Rect2 = entry.bounds
	entry.bounds = bounds
	if _hit_cell(old.position) != _hit_cell(bounds.position) or _hit_cell(old.end) != _hit_cell(bounds.end):
		for bucket: Array in _hit_buckets({"key":node,"bounds":old}):
			bucket.erase(i)
		for bucket: Array in _hit_buckets(entry):
			bucket.insert(bucket.bsearch(i), i)
	if hovered == i: queue_redraw()

func _forget_fixture(node: Node) -> void:
	_pickup_area = Rect2()
	var i: int = indices[node]
	_moving_indices.erase(i)
	for bucket: Array in _hit_buckets(findings[i]):
		bucket.erase(i)
	_tag_indices.erase(i)
	findings[i].key = null
	indices.erase(node)
	known.erase(node)
	sensed.erase(node)
	_box_contents.erase(node)
	if selected == i:
		selected = -1
		survey_changed.emit()
	if hovered == i:
		hovered = -1
	_refresh_drawing()

func surface_detail(pickup: Pickup) -> String:
	if pickup is WallCrevice:
		return "墙面裂隙内"
	if pickup is GroundPickup:
		if not pickup.settled:
			return "落下中"
		return "床面" if pickup.item.height == Item.Height.MEDIUM else "地面"
	if factory.locker and pickup == factory.locker.shelf:
		return "储物柜内"
	return ""

func contents_changed(box: SearchFixture = null) -> void:
	if box:
		_box_contents.erase(box)
	_world_dirty = true
	survey_changed.emit()

func restocked(box: SearchFixture) -> void:
	# Keep explored terrain, but discard remote item tags from the previous search.
	_box_contents.erase(box)
	for item in box.loot:
		sensed.erase(item)
		var index: int = indices.get(item, -1)
		if index < 0:
			continue
		_locate_item(index, null, box)
		if selected == index: selected = -1
		if hovered == index: hovered = -1

func item_placed(pickup: Pickup) -> void:
	_world_dirty = true
	if pickup is WallCrevice and pickup.item:
		observe(pickup.item)
	var index: int = indices.get(pickup.item, -1)
	if index >= 0:
		_locate_item(index, pickup, null)
		findings[index].detail = surface_detail(pickup)
	elif not pickup is WallCrevice:
		return
	_refresh_drawing()
	survey_changed.emit()

func pickup_for(entry: Dictionary) -> Pickup:
	var node: Pickup = entry.pickup.get_ref() if entry.pickup else null
	return node if node and node.item == entry.key else null

func anchor_for(entry: Dictionary, view := Rect2()) -> Vector2:
	if entry.key == null:
		return Vector2.INF
	var box: SearchFixture = entry.box
	if box:
		if not box.loot.has(entry.key):
			return Vector2.INF
		if (box.door.has_lock or not box.door.opened) and (box.kind == "safe" or not sensed.has(entry.key)):
			return Vector2.INF
	if box or not entry.key is Item:
		return target_anchor(entry.key, entry.bounds)
	var node := pickup_for(entry)
	if not node:
		return Vector2.INF
	if node.concealed() and not sensed.has(entry.key) and not (node is WallCrevice and known.has(entry.key)):
		return Vector2.INF
	if node is GroundPickup and view.has_area():
		return node.global_position if sight.can_see_in_view(node.global_position, view) else Vector2.INF
	return target_anchor(entry.key, entry.bounds, node)

# Tags, the HUD and the model viewer share one snapshot per box. Only newly
# sensed items, successful pickups and restocking change its contents.
func sensed_contents(box: SearchFixture) -> Dictionary:
	if box.kind == "safe" or box.searched or sensed.is_empty():
		return NO_CONTENTS
	if _box_contents.has(box):
		return _box_contents[box]
	_box_contents[box] = _summarize(box.loot.filter(func(item): return sensed.has(item)), true)
	return _box_contents[box]

func sensed_cargo(unit: Patrol) -> Dictionary:
	if unit.sensed_cargo == 0: return NO_CONTENTS
	return _summarize(unit.cargo.slice(0,unit.sensed_cargo))

func _count_item(stacks: Dictionary, item: Item, count: int, source: Item = null) -> void:
	var key := [item.key_for, item.document_id, item.recording_id, item.icon, item.tier, item.rarity, item.use_method, item.effect_fraction, item.maximum_uses]
	if not stacks.has(key):
		stacks[key] = {"name":item.localized_name(), "icon":item.icon, "count":0, "rarity":item.rarity}
	stacks[key].count += count
	if source:
		if not stacks[key].has("sources"): stacks[key].sources = []
		stacks[key].sources.append(source)

func _summarize(loot: Array, by_grade := false) -> Dictionary:
	var stacks := {}
	for item: Item in loot:
		if (item.recording_id or item.use_method == Item.Binding.Method.KEY) and item.mixed_stack():
			for member in item.stack_items(): _count_item(stacks, member, 1, item if by_grade else null)
		else:
			_count_item(stacks, item, item.quantity, item if by_grade else null)
	var items := stacks.values()
	if by_grade: SearchFixture.order_by_grade(items)
	var labels := PackedStringArray()
	for stack: Dictionary in items:
		stack.label = "%s ×%d" % [tr(stack.name), stack.count] if stack.count > 1 else tr(stack.name)
		labels.append(stack.label)
	var summary := "" if labels.is_empty() else tr("\n感知到：") + tr("、").join(labels)
	return {"items":items, "summary":summary}

func _has_tag(entry: Dictionary) -> bool:
	if entry.key is Item and not hud.listed_pickups.is_empty() and pickup_for(entry) in hud.listed_pickups:
		return false
	if entry.key is Patrol:
		return entry.key.sensed_cargo > 0
	if entry.key is WallVent:
		return not entry.key.exit_label.is_empty() or sensed.has(entry.key)
	if entry.key is SearchFixture:
		return entry.key.searchable and not sensed_contents(entry.key).items.is_empty()
	return (entry.key is Item and entry.pickup != null) or (entry.key is Node and entry.key.is_in_group(&"survey_secrets"))

# Sample the HUD once per draw, hover or click pass, only when a tag is visible.
class TagLayout:
	var field: Rect2
	var obstacles: Array[Rect2] = []
	var panels: Array[Rect2] = []
	var inputs: Array[Rect2] = []
	var placements: Array[Rect2] = []
	var cursor := 0

	# Each ground label depends only on the field, HUD and earlier ground labels.
	func begin(rect: Rect2) -> void:
		if field != rect or panels != obstacles:
			field = rect
			panels.assign(obstacles)
			inputs.clear()
			placements.clear()
		cursor = 0

	func reuse(request: Rect2) -> Rect2:
		if cursor < inputs.size() and inputs[cursor] == request:
			var rect := placements[cursor]
			obstacles.append(rect.grow(2))
			cursor += 1
			return rect
		inputs.resize(cursor)
		placements.resize(cursor)
		inputs.append(request)
		return Rect2()

	func avoid(control: Control) -> void:
		if control.visible:
			obstacles.append(control.get_global_rect().grow(3))

# Each pass owns its scratch space. A click can occur while hover signals run.
var _hover_layout := TagLayout.new()
var _draw_layout := TagLayout.new()
var _click_layout := TagLayout.new()

func _tag_layout(layout := TagLayout.new()) -> TagLayout:
	layout.obstacles.clear()
	layout.avoid(hud.door_prompt)
	layout.avoid(hud.nudge_prompt)
	layout.avoid(hud.pickup_list)
	layout.avoid(hud.info_panel)
	layout.avoid(magic_hud.panel)
	layout.begin(Playfield.rect(get_viewport_rect().size))
	return layout

func _tag_anchor(entry: Dictionary) -> Vector2:
	return anchor_for(entry) if _has_tag(entry) else Vector2.INF

func _tag(entry: Dictionary, screen: Vector2, layout := _tag_layout()) -> Rect2:
	# A changed stack label invalidates its width and preferred offsets together.
	if not entry.has("tag_extent"):
		var width: float = hud.ui_font.get_string_size(entry.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		entry.tag_extent = Vector2(ceilf(width) + (36 if entry.key is Item else 18), 25)
		var left: float = -17 - entry.tag_extent.x
		if entry.key is WallCrevice:
			entry.tag_offsets = [Vector2(17,16), Vector2(left,16), Vector2(17,44), Vector2(left,44)]
		else:
			entry.tag_offsets = [Vector2(17,-36), Vector2(17,-13), Vector2(left,-13), Vector2(17,12),
				Vector2(left,16), Vector2(17,41), Vector2(left,-42), Vector2(left,45)]
	var extent: Vector2 = entry.tag_extent
	var ground := entry.key is Item and pickup_for(entry) is GroundPickup
	if ground:
		var cached := layout.reuse(Rect2(screen, extent))
		if cached.has_area(): return cached
	var limit := layout.field.end - extent - Vector2(4,4)
	var item_tag := Rect2()
	if entry.key is WallCrevice and entry.key.item and indices.has(entry.key.item):
		item_tag = _tag(findings[indices[entry.key.item]], screen, layout).grow(2)
	var tag := Rect2(Vector2.ZERO, extent)
	for offset: Vector2 in entry.tag_offsets:
		tag.position = (screen + offset).clamp(layout.field.position + Vector2(4,4), limit)
		if item_tag.has_area() and item_tag.intersects(tag):
			continue
		var clear := true
		for obstacle in layout.obstacles:
			if obstacle.intersects(tag):
				clear = false
				break
		if clear:
			break
	# Draw and hit testing walk the same discovery order. Reserve each ground label once.
	if ground:
		layout.placements.append(tag)
		layout.cursor += 1
		layout.obstacles.append(tag.grow(2))
	return tag

func tag_at(screen: Vector2) -> int:
	_sync_nearby(sight.view())
	var canvas: Transform2D
	var layout: TagLayout
	for i in _near_tags:
		var entry := findings[i]
		var pos := _tag_anchor(entry)
		if pos == Vector2.INF:
			continue
		if not layout:
			canvas = get_canvas_transform()
			layout = _tag_layout(_click_layout)
		if _tag(entry, canvas * pos, layout).has_point(screen):
			return i
	return -1

func _live_hit_at(world: Vector2) -> int:
	_sync_nearby(sight.view())
	for i in _near_hits:
		var entry := findings[i]
		var key: Variant = entry.key
		if key is Patrol:
			if key.survey_bounds().has_point(world) and anchor_for(entry) != Vector2.INF:
				return i
		elif key is Item:
			var pickup: Pickup = entry.pickup.get_ref()
			if not pickup or (factory.locker and pickup == factory.locker.shelf):
				continue
			if world.distance_squared_to(pickup.global_position) <= 36.0 and anchor_for(entry) != Vector2.INF:
				return i
		elif key.contains_pointer(world):
			return i
	return -1

func scene_at(world: Vector2) -> int:
	if not sight.can_see(world):
		return -1
	var direct := _live_hit_at(world)
	var fixture := -1
	# Only earlier direct hits outrank a live hit. Ordinary fixtures are fallbacks.
	for i: int in _fixed_hits.get(_hit_cell(world), []):
		if direct >= 0 and i >= direct:
			break
		var entry := findings[i]
		var key: Variant = entry.key
		if key is WallVent or key is WallCrevice:
			if entry.bounds.has_point(world) and anchor_for(entry) != Vector2.INF:
				return i
		elif entry.has("door_bounds"):
			if not entry.door_bounds.has_point(world):
				continue
			if (key.points_at_handle(world) and sight.can_see(key.handle_toward(world))) or Geometry2D.is_point_in_polygon(world, key.sight_leaf()):
				return i
		elif entry.bounds.has_point(world):
			if key is Spring and key.remaining <= 0: continue
			if fixture < 0 or (key is SearchFixture and key.searchable and findings[fixture].key is Spring):
				fixture = i
	if direct >= 0:
		return direct
	return fixture if fixture >= 0 else _surface_at(world)

func _surface_at(world: Vector2) -> int:
	var floor_plan = factory.get_node("Floor")
	# Overlapping walls follow discovery order, which can differ from map order.
	var first := findings.size()
	for i: int in sight.room.wall_indices_in():
		var wall: Rect2 = floor_plan.walls[i]
		if wall.has_point(world):
			first = mini(first, indices.get(wall, first))
	if first < findings.size():
		return first
	if factory.has_method("room_summary"):
		var room := StringName(floor_plan.location_at(world))
		if room != &"":
			return indices.get(room, -1)
	for j in range(_area_indices.size() - 1, -1, -1):
		var index := _area_indices[j]
		if findings[index].bounds.has_point(world):
			return index
	return -1

func enemy_at(index: int) -> Patrol:
	if index < 0:
		return null
	var subject: Variant = findings[index].key
	if subject is Patrol and subject.health > 0 and not subject.is_queued_for_deletion():
		return subject
	return null

func show_detail(index: int) -> bool:
	if index < 0 or anchor_for(findings[index]) == Vector2.INF:
		return false
	if selected != index:
		if _focus_tween: _focus_tween.kill()
		_focus_tween = create_tween()
		_focus_tween.tween_method(func(light: float):
			_focus_glow = light
			_focus.queue_redraw(),1.0,0.0,.34)
	selected_line = null
	selected = index
	var pickup := pickup_for(findings[index])
	if pickup:
		factory.select_pickup(pickup)
	_refresh_drawing()
	survey_changed.emit()
	return true

func _process(_delta: float) -> void:
	var view: Rect2 = sight.view()
	var level: int = factory.player.body.trait_of("blinded")
	sight.sync_exploration(view)
	if _world_dirty or level != _last_eye_level or sight.room.revision != _last_sight_revision or (factory.locker != null and factory.locker.opened) != _last_open:
		_world_dirty = false
		_last_eye_level = level
		_last_sight_revision = sight.room.revision
		_last_open = factory.locker != null and factory.locker.opened
		var previous := findings.size()
		_scan(view)
		if previous != findings.size():
			survey_changed.emit()
		_refresh_drawing()
	# A patrol may enter a stationary camera after the static room has already been scanned.
	if directions.update(factory): _tags.queue_redraw()
	var see_cargo: bool = factory.player.build.skill(&"eye") >= 3
	for unit: Patrol in encounter.enemies:
		if not unit.visible: continue
		if see_cargo and unit.sensed_cargo != unit.cargo.size() and sight.can_see(unit.global_position,false,true):
			unit.sensed_cargo = unit.cargo.size()
			_tags.queue_redraw()
			survey_changed.emit()
		if not indices.has(unit):
			_fixture(unit, view)
			if indices.has(unit):
				survey_changed.emit()
	if findings.is_empty():
		return
	var viewport := get_viewport()
	var pointer := viewport.get_mouse_position()
	var over_ui := viewport.gui_get_hovered_control() != null
	var canvas := get_canvas_transform()
	var tags_changed := canvas != last_canvas
	last_canvas = canvas
	for i in _moving_indices:
		var entry := findings[i]
		var bounds: Rect2 = entry.key.survey_bounds()
		if bounds != entry.bounds:
			entry.bounds = bounds
			if i == hovered:
				queue_redraw()
	var layout: TagLayout
	_sync_nearby(view)
	for i in _near_tags:
		var entry := findings[i]
		if _has_tag(entry):
			var at := anchor_for(entry, view)
			if at == Vector2.INF and entry.pickup and not pickup_for(entry):
				_locate_item(i, null, null)
				tags_changed = true
				continue
			var label_rect := Rect2()
			if at != Vector2.INF:
				if not layout:
					layout = _tag_layout(_hover_layout)
				label_rect = _tag(entry, canvas * at, layout)
				over_ui = over_ui or label_rect.has_point(pointer)
			if entry.get("last_point") != at or entry.get("last_tag") != label_rect:
				entry.last_point = at
				entry.last_tag = label_rect
				tags_changed = true
	var next := -1 if over_ui else scene_at(get_global_mouse_position())
	if hovered != next:
		hovered = next
		queue_redraw()
	if selected >= 0:
		var subject: Variant = findings[selected].key
		if anchor_for(findings[selected]) == Vector2.INF:
			if _has_tag(findings[selected]): tags_changed = true
			selected = -1
			survey_changed.emit()
		elif subject is Spring and ceili(subject.remaining) != _spring_units:
			_spring_units = ceili(subject.remaining)
			survey_changed.emit()
		elif subject is Openable and (subject.opened != _inspected_open or (subject == factory.locker and _shelf_item != factory.locker.shelf.item)):
			_inspected_open = subject.opened
			_shelf_item = factory.locker.shelf.item if factory.locker else null
			survey_changed.emit()
	if tags_changed:
		_tags.queue_redraw()

# Only cache candidates. Visibility, locks and concealment are checked on each press.
func _build_cycle_order() -> void:
	var contents := {}
	var roots: Array[int] = []
	for i in findings.size():
		var entry := findings[i]
		var key: Variant = entry.key
		if key is Item:
			var pickup := pickup_for(entry)
			if i != selected and (not (pickup or entry.box) or not _in_survey_area(entry, pickup)):
				continue
			var container: Node = _container_for(pickup) if pickup else entry.box
			if indices.has(container):
				contents.get_or_add(indices[container], []).append(i)
				continue
		elif key == null:
			continue
		roots.append(i)
	for i in roots:
		if contents.has(i):
			_cycle_order.append_array(contents[i])
		var entry := findings[i]
		# Keep the selected cursor across camera jumps, including items inside a box.
		if i == selected or entry.key is Item or _in_survey_area(entry, null):
			_cycle_order.append(i)

func cycle(step := 1) -> void:
	_sync_nearby(sight.view())
	if _cycle_order.is_empty():
		_build_cycle_order()
	var start := _cycle_order.find(selected)
	if start < 0 and step < 0: start = 0
	for offset in _cycle_order.size():
		var index := _cycle_order[posmod(start + step * (1 + offset), _cycle_order.size())]
		if show_detail(index):
			return
	close_detail()

func show_line(device) -> void:
	selected = -1
	selected_line = device
	_tags.queue_redraw()
	survey_changed.emit()

func close_detail() -> void:
	show_line(null)

func _draw() -> void:
	if hovered >= 0 and not findings[hovered].key is Item and not findings[hovered].key is StringName:
		var rect: Rect2 = findings[hovered].bounds
		var subject: Variant = findings[hovered].key
		if subject is WallVent:
			rect = subject.lip_bounds()
		if subject is Openable and subject.get_parent() == factory.get_node("Doors"):
			var leaf: PackedVector2Array = subject.sight_leaf()
			draw_set_transform_matrix(global_transform.affine_inverse())
			draw_colored_polygon(leaf, Color("#93b4ed30"))
			leaf.append(leaf[0])
			draw_polyline(leaf, Color("#a8c7f2cc"), .4, true)
			return
		draw_rect(rect, Color("#93b4ed30"), true)
		draw_rect(rect, Color("#a8c7f2cc"), false, .4)

func _draw_focus() -> void:
	if selected < 0 or _focus_glow <= 0: return
	var anchor := anchor_for(findings[selected])
	if anchor == Vector2.INF: return
	var at := get_canvas_transform() * anchor
	var radius := 13.0 + 18.0 * _focus_glow * _focus_glow
	_focus.draw_set_transform_matrix(_focus.get_global_transform_with_canvas().affine_inverse())
	for corner in 4:
		var angle := PI * .25 + corner * PI * .5
		_focus.draw_arc(at,radius,angle-.42,angle+.42,9,Color("#111b2c",_focus_glow),5,true)
		_focus.draw_arc(at,radius,angle-.42,angle+.42,9,Color(Style.Mint,_focus_glow),2.5,true)

func _draw_tags() -> void:
	_sync_nearby(sight.view())
	var canvas := get_canvas_transform()
	_tags.draw_set_transform_matrix(_tags.get_global_transform_with_canvas().affine_inverse())
	if not directions.targets.is_empty(): directions.draw(factory,canvas,_tags)
	var layout: TagLayout
	for i in _near_tags:
		var entry := findings[i]
		var pos := _tag_anchor(entry)
		if pos == Vector2.INF:
			continue
		if not layout:
			layout = _tag_layout(_draw_layout)
		var screen := canvas * pos
		var tag := _tag(entry, screen, layout)
		var tint := Color("#b7cdf6")
		var fill := Color("#262839ed")
		if entry.key is Item:
			tint = Style.QualityInk[entry.cover.rarity]
			fill = Style.QualityBase[entry.cover.rarity]
		_tags.draw_line(screen,screen.clamp(tag.position,tag.end),tint,1.5,true)
		_tags.draw_circle(screen,3.0,tint,true,-1,true)
		var a := tag.position
		var b := tag.end
		_tags.draw_colored_polygon(PackedVector2Array([a+Vector2(0,5),a+Vector2(5,0),Vector2(b.x,a.y),b-Vector2(0,5),b-Vector2(5,0),Vector2(a.x,b.y)]),fill)
		_tags.draw_line(Vector2(a.x,b.y),b-Vector2(5,0),tint,1,true)
		if i == selected:
			_tags.draw_line(a+Vector2(6,1),Vector2(b.x,a.y+1),Style.Mint,2,true)
			_tags.draw_circle(screen,5,Style.Mint,false,1.5,true)
		var inset := 8
		if entry.key is Item:
			_tags.draw_texture_rect(entry.cover.icon,Rect2(a+Vector2(4,2),Vector2(22,21)),false)
			inset = 28
		_tags.draw_string(hud.ui_font,a+Vector2(inset,18),entry.title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,tint)
		if entry.key is Patrol and factory.player.build.skill(&"eye") >= 3:
			var x := a.x
			for stack in sensed_cargo(entry.key).items:
				var rect := Rect2(x,b.y+2,24,24)
				_tags.draw_rect(rect,Style.QualityBase[stack.rarity])
				_tags.draw_rect(rect.grow(-0.5),Style.QualityEdge[stack.rarity],false,1)
				_tags.draw_texture_rect(stack.icon,rect.grow(-2),false)
				x+=25

