extends RefCounted

const META := &"mod_scene_layout"
var stage
var _entries := {}
var _next := 1
var _history := []

static func for_stage(world):
	if not world.has_meta(META):
		var runtime = new()
		runtime.stage = world
		world.set_meta(META, runtime)
	return world.get_meta(META)

const Furniture := preload("res://modpanel/scene_furniture.gd")
const Actors := Furniture.Actors
const KINDS := ["wall", "hook", "crevice", "plate", "wire", "laser", "arm", "spring", "vent"]
const MOUNTS := ["hook","crevice","vent"]
const SEGMENTS := ["wall","wire","laser"]
const WALL := 13.0
const SNAP := 38.0
const MARGIN := 14.0
const Access := preload("res://factory/floor_access.gd")
const Lines := preload("res://factory/line_traps.gd")
const Arm := preload("res://factory/capture_arm.gd")
const Crevice := preload("res://factory/wall_crevice.gd")
const Spring := preload("res://factory/mana_spring.gd")
var _nodes := {}
var _access: Access
var _controls
var _saving: Dictionary
var _layout := []


func _floor():
	return stage.get_node("Floor")

func _rect(d: Dictionary) -> Rect2:
	return Rect2(d.a, d.b - d.a).abs().grow(WALL * 0.5)

func _key(d: Dictionary) -> Vector2i:
	return Vector2i((d.a / 32.0).round())

func _row(id: int) -> Dictionary:
	var d: Dictionary = _entries[id].duplicate()
	var node = _nodes.get(id)
	match d.kind:
		"spring","hook":
			d.value = node.remaining
		"crevice":
			d.occupied = node != null and node.item != null
		"vent":
			d.grate_a = not node[0].opened
			d.grate_b = not node[1].opened
		"plate":
			d.enabled = not stage.traps.spent.has(_key(d))
		"wire","laser":
			d.enabled = not node.spent
		"arm":
			d.enabled = node.phase != Arm.Phase.BROKEN
			d.radius = node.reach
	if d.kind in Furniture.ACTORS:
		Actors.capture(stage,node,d)
	if d.kind=="cart" and node.has_meta(&"scene_hook"): d.value = node.get_meta(&"scene_hook").remaining
	return d

func list_entries() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id in _entries: rows.append(_row(id))
	return rows

func _walkable(point: Vector2) -> bool:
	var floor_map = _floor()
	if not Rect2(floor_map.view_bounds()).grow(-4.0).has_point(point) or floor_map.location_at(point).is_empty(): return false
	if not _access:
		var solids: Array[Rect2] = stage.scene_solids.duplicate()
		solids.append_array(floor_map.walls)
		_access = Access.new(floor_map, solids, stage.scene_origin, stage.player.RIM_RADIUS)
	return _access.contains(point)

func _occupied(at: Vector2, skip: int, gap: float) -> bool:
	for group in [stage.crevices,stage.ducts,stage.player.hook_sources,stage.mana_springs,stage.capture_arms]:
		for obj in group:
			if skip and obj.get_meta(&"scene_id",0) == skip: continue
			if obj.global_position.distance_to(at) < gap: return true
	for d in _entries.values():
		if d.kind in ["crevice","service"] and d.id != skip and d.a.distance_to(at) < gap: return true
	return false

func _door(box: Rect2) -> bool:
	for obj in stage.get_node("Doors").get_children():
		if obj.has_method("map_pointer_bounds") and obj.map_pointer_bounds().grow(3).intersects(box,true): return true
		if box.grow(14.0).has_point(obj.global_position): return true
	return false

func _attach(at: Vector2, d: Dictionary) -> Dictionary:
	var choice := {}
	var best := SNAP
	var floor_map = _floor()
	for wall: Rect2 in floor_map.walls:
		if not wall.grow(SNAP).has_point(at): continue
		var normal := Vector2.DOWN if wall.size.x >= wall.size.y else Vector2.RIGHT
		var tangent := normal.orthogonal()
		var half := absf(tangent.dot(wall.size)) * 0.5 - (8.0 if d.kind == "hook" else 12.0)
		if half < 0: continue
		var center := wall.get_center()
		var along := tangent.dot(at - center)
		if absf(along) > half + 12: continue
		for side: Vector2 in [normal,-normal]:
			var pos := center + tangent * clampf(along,-half,half) + side * (absf(side.dot(wall.size))*0.5 + 0.1)
			var distance := pos.distance_to(at)
			if distance >= best or (at-pos).dot(side) < -wall.size.dot(normal)*0.5-0.2: continue
			var approach := pos + side*MARGIN
			var box := Rect2(pos,approach-pos).abs().grow(9)
			if _door(box) or not _walkable(approach) or not _walkable(pos+side*10): continue
			if _occupied(pos,d.id,19.0): continue
			var anchor := 0
			for other in _entries.values():
				if other.kind == "wall" and _rect(other).is_equal_approx(wall):
					anchor = other.id
					break
			best = distance
			choice = {"pos":pos, "normal":side, "anchor":anchor}
	return choice

func _children(id: int) -> Array:
	var result := []
	for item in _entries.values():
		if item.anchor == id or item.anchor_b == id: result.append(item.id)
	return result

func _block(row: Dictionary, message: String) -> Dictionary:
	row.ok = false
	row.message = message
	return row

func _segment_error(d: Dictionary) -> String:
	var a: Vector2 = d.a
	var b: Vector2 = d.b
	var delta := b-a
	if absf(delta.x) >= absf(delta.y): b.y = a.y
	else: b.x = a.x
	d.b = b
	if a.distance_to(b) < 16.0: return "请拉长至至少 16 个世界单位。"
	var box := Rect2(a,b-a).abs().grow(d.width*0.5)
	if _door(box): return "此处与门或门扇的活动范围重叠。"
	var old: Dictionary = _entries.get(d.id,{})
	if d.kind == "wall" and not old.is_empty():
		var attached := _children(d.id)
		if not attached.is_empty() and _rect(old) != box: return "请先将依附的设施移开，再移动或调整这面墙。"
		for child in attached:
			if not d.persistent and _entries[child].persistent: return "请先将依附的持久设施改为临时。"
		if _rect(old) == box: return ""
	var floor_map = _floor()
	for wall: Rect2 in floor_map.walls:
		if not old.is_empty() and old.kind == "wall" and wall.is_equal_approx(_rect(old)): continue
		if box.intersects(wall): return "位置与现有墙壁重叠。"
	for area: Rect2 in stage.scene_solids:
		if area.intersects(box,true): return "位置与设备或家具重叠。"
	var count := ceili(a.distance_to(b) / 6.0)
	for i in count+1:
		var at := a.lerp(b, float(i)/count)
		if floor_map.location_at(at).is_empty(): return "请在可通行的地图内放置。"
		if (old.is_empty() or old.kind != "wall") and not _walkable(at): return "这里无法通行。"
		if _occupied(at,d.id,20.0 if d.kind=="wall" else 8.0): return "请避开附近的设施。"
	if stage.lines:
		for device in stage.lines.devices:
			if _nodes.get(d.id) == device: continue
			if device.strip.grow(1).intersects(box,true): return "位置与已有绊线或红外线重叠。"
	for key in stage.traps.plates:
		if box.grow(9.0).has_point(Vector2(key)*32): return "位置与压板重叠。"
	if d.kind != "wall": return ""
	if box.grow(13).has_point(stage.scene_origin) or box.grow(13).has_point(stage.player.position): return "请避开角色和初始位置。"
	for unit in stage.get_node("PatrolEncounter").units:
		if is_instance_valid(unit) and box.grow(14).has_point(unit.global_position): return "请避开巡逻人员。"
	for node in stage.get_node("GroundItems").get_children():
		if node.item and box.grow(7).has_point(node.global_position): return "请先移走地面物品。"
	# 至少为一个端点保留能绕行的空地，避免新墙封死狭窄通道。
	var open := false
	for end: Vector2 in [a,b]:
		var space := Rect2(end, Vector2.ZERO).grow(23.0)
		var clear := true
		for area: Rect2 in floor_map.walls:
			if not old.is_empty() and area.is_equal_approx(_rect(old)): continue
			if area.intersects(space):
				clear = false
				break
		for area: Rect2 in stage.scene_solids:
			if area.intersects(space):
				clear = false
				break
		if clear: open = true
	if not open: return "请在墙的至少一端留出绕行空间。"
	return ""

func preview(spec: Dictionary, restoring := false) -> Dictionary:
	var kind: String = spec.get("kind","")
	var a: Vector2 = spec.get("a",Vector2.INF)
	var b: Vector2 = spec.get("b",a)
	var maximum := 150.0 if kind == "spring" else 130.0
	var d := {"id":int(spec.get("id",0)), "kind":kind, "a":a, "b":b, "height":clampi(spec.get("height",1),0,2),
		"normal":Vector2.ZERO, "normal_b":Vector2.ZERO, "angle":float(spec.get("angle",0.0)),
		"value":clampf(spec.get("value",maximum),0.0,maximum), "enabled":bool(spec.get("enabled",true)),
		"grate_a":bool(spec.get("grate_a",true)), "grate_b":bool(spec.get("grate_b",true)),
		"width":WALL if kind == "wall" else 1.0, "persistent":bool(spec.get("persistent",false)),
		"radius":0.0,"anchor":0,"anchor_b":0,"occupied":false,"ok":true,"message":""}
	if (kind not in KINDS and not Furniture.TITLES.has(kind)) or (d.id and (not _entries.has(d.id) or _entries[d.id].kind != kind)): return _block(d,"请选择有效的自建设施。")
	var bounds := Rect2(_floor().view_bounds())
	if not bounds.has_point(a) or ((kind in SEGMENTS or kind=="vent") and not bounds.has_point(b)): return _block(d,"位置超出地图。")
	if Furniture.TITLES.has(kind):
		if kind=="turret": d.hp = clampf(float(spec.get("hp",23)),0,23)
		var reason := Furniture.validate(self,d,restoring)
		if not reason.is_empty(): return _block(d,reason)
		return d
	if kind in SEGMENTS:
		var error := _segment_error(d)
		if not error.is_empty(): return _block(d,error)
	elif kind in MOUNTS:
		var mount := _attach(a,d)
		if mount.is_empty(): return _block(d,"请靠近可到达的墙面，避开门、墙角与其他设施。")
		d.a = mount.pos
		d.normal = mount.normal
		d.angle = mount.normal.angle()
		d.anchor = mount.anchor
		if kind == "vent":
			var exit := _attach(b,d)
			if exit.is_empty(): return _block(d,"请将另一端放在可到达的墙面。")
			d.b = exit.pos
			d.normal_b = exit.normal
			d.anchor_b = exit.anchor
			if d.a.distance_to(d.b)<32.0: return _block(d,"请将两个管口分开。")
		for parent in [d.anchor,d.anchor_b]:
			if parent and d.persistent and not _entries[parent].persistent: return _block(d,"持久设施需要依附原有墙壁或持久墙壁。")
	else:
		if kind == "plate":
			d.a = Vector2(_key(d))*32.0
			d.radius = 9.0*(1.0+stage.traps.Terms.factor("plate_range"))
			if stage.traps.plates.has(_key(d)) and (not d.id or _key(_entries[d.id])!=_key(d)): return _block(d,"这个格点已有压板。")
			if stage.lines and stage.lines.overlaps(d.a): return _block(d,"请避开已有线段。")
		elif kind == "arm":
			var alert: float = stage.get_node("PatrolEncounter").alert.value
			d.radius = 120.0 if alert>=90 else (100.0 if alert>=40 else 80.0)
		else: d.radius = 24.0
		if kind != "plate":
			if stage.traps.plates.has(_key(d)) and Vector2(_key(d)).distance_to(d.a/32.0)<0.5: return _block(d,"请避开已有压板。")
			if stage.lines and stage.lines.overlaps(d.a): return _block(d,"请避开既有绊线与红外线。")
		if not _walkable(d.a) or _door(Rect2(d.a,Vector2.ZERO).grow(10)): return _block(d,"请放在可通行的地面上并避开门口。")
		if _occupied(d.a,d.id,18.0): return _block(d,"请避开已有设施。")
	return d

func _update_walls(box: Rect2) -> void:
	_access = null
	var extra: Array[Rect2] = []
	var segments := []
	for d in _entries.values():
		if d.kind == "wall":
			extra.append(_rect(d))
			segments.append([d.a,d.b])
	_floor().set_meta(&"scene_walls",segments)
	_floor().queue_redraw()
	var furniture := []
	for row in _entries.values():
		if not Furniture.TITLES.has(row.kind) or row.kind in ["service","turret"]: continue
		var layers: int = 2 if row.kind=="bed" else Furniture.Furnishing.height_range(row.kind)
		furniture.append([Furniture.bounds(row),layers,row.kind=="bed"])
	stage.get_node("RoomSight").update_scene_walls(extra,furniture)
	var encounter = stage.get_node("PatrolEncounter")
	for grid in encounter._grids.values():
		if grid.query.collision_mask & _floor().collision_layer: grid.scene_walls = extra
	encounter._panel_moved(box,7|_floor().collision_layer)
	_refresh_paths(box)
	for panel in [stage.overview, stage.minimap]:
		if panel._geometry: panel._geometry.queue_redraw()

func _refresh_paths(box: Rect2) -> void:
	# 物理空间更新完成后再标记一次，确保同一帧内先删后建的范围也会重新取样。
	var tree: SceneTree = stage.get_tree()
	await tree.physics_frame
	await tree.physics_frame
	if is_instance_valid(stage) and stage.is_inside_tree():
		stage.get_node("PatrolEncounter")._panel_moved(box,7|_floor().collision_layer)

func _seat_shifted(previous: Rect2, node, id: int) -> void:
	if not _entries.has(id): return
	var d: Dictionary = _entries[id]
	stage.scene_solids.erase(Furniture.bounds(d))
	d.a = node.position
	stage.scene_solids.append(Furniture.bounds(d))
	_update_walls(previous.merge(Furniture.bounds(d)))

func _busy(id: int) -> bool:
	return _entries[id].kind in Furniture.ACTORS and Actors.busy(stage,_nodes[id])

func _spawn(d: Dictionary, tool = null) -> void:
	var id: int = d.id
	var node
	_entries[id] = d
	_next = maxi(_next,id+1)
	match d.kind:
		"wall":
			var area := _rect(d)
			_floor()._wall_between(area.position+Vector2.ONE*WALL*0.5,area.end-Vector2.ONE*WALL*0.5)
			node = _floor().get_child(-1)
			_floor().walls[-1] = area
			for cell in stage._cells_in(area.grow(stage.INFO_RANGE)):
				cell.walls.append(area)
			_update_walls(area)
		"hook":
			node = stage._mount_hook(d.a,d.normal,1<<d.height)
			node.quality = 1
			node.remaining = d.value
			for cell in stage._cells_in(node.survey_bounds().grow(stage.INFO_RANGE)):
				cell.scenery.append(node)
		"crevice":
			if d.enabled:
				node = Crevice.new()
				node.position = d.a
				node.rotation = Crevice.INWARD.angle_to(d.normal)
				node.wall_aligned_bounds = true
				stage.get_node("Equipment").add_child(node)
				node.height = 1<<d.height
				stage._register_crevice(node)
				if tool:
					node.item = tool
					tool.height = node.height
					node._after_take()
				stage._item_area = Rect2()
		"vent":
			node = stage._mount_duct(d.a+d.normal,d.b+d.normal_b)
			for i in 2:
				var vent = node[i]
				vent.set_meta(&"scene_id",id)
				vent.hits = 0 if (d.grate_a if not i else d.grate_b) else vent.REQUIRED_KICKS
				for cell in stage._cells_in(Rect2(vent.position,Vector2.ZERO).grow(stage.INFO_RANGE)):
					cell.ducts.append(vent)
		"arm":
			if not _controls:
				if stage.capture_arms:
					_controls = stage.capture_arms.front().controls
				else:
					_controls = Arm.Controls.new()
					stage.get_node("Overlay/Location").add_child(_controls)
			Arm._mount(stage,_floor().location_at(d.a),d.a,-Vector2.from_angle(d.angle)*14.0)
			node = stage.capture_arms.back()
			node.controls = _controls
			if not d.enabled:
				node.hp = 0.0
				node.phase = Arm.Phase.BROKEN
		"spring":
			node = Spring.new()
			node.grade = Spring.Size.LARGE
			node.position = d.a
			node.rolled_position = d.a
			stage.get_node("ManaSprings").add_child(node)
			stage.mana_springs.append(node)
			stage._item_area = Rect2()
			node.remaining = d.value
			node.visible = d.value > 0.0
			node.set_process(node.visible)
		"plate":
			var key := _key(d)
			stage.traps.custom[key] = d.enabled
			stage.traps.plates[key] = stage.traps.UNROLLED
			if not d.enabled: stage.traps.spent[key] = true
			stage.traps.queue_redraw()
		"wire","laser":
			if not stage.lines:
				stage.lines = Lines.new()
				stage.add_child(stage.lines)
				stage.lines.bind_world(stage)
				stage.traps.line_exclusion = stage.lines.overlaps
			node = Lines.Device.new()
			node.kind = 0 if d.kind=="wire" else 2
			node.custom_height = 1<<d.height if d.kind=="wire" else 2
			node.strip = Rect2(d.a,d.b-d.a).abs()
			node.room = _floor().location_at(node.strip.get_center())
			node.spent = not d.enabled
			stage.lines.devices.append(node)
			stage.lines.queue_redraw()
	if Furniture.TITLES.has(d.kind):
		node = Furniture.spawn(self,d)
		_update_walls(Furniture.bounds(d))
	if node is Node: node.set_meta(&"scene_id",id)
	_nodes[id] = node
	stage.perception._scan_area = Rect2()
	stage.perception._world_dirty = true

func _discard(node: Node) -> void:
	if stage._nearby_target == node: stage._nearby_target = null
	if stage.hold_target == node: stage._cancel_hold()
	if stage.player.crouch_pickup.get("target") == node: stage.player.crouch_pickup.clear()
	stage.perception.known.erase(node)
	stage.perception.sensed.erase(node)
	node.get_parent().remove_child(node)
	node.queue_free()

func _erase(id: int, carry := false):
	var d: Dictionary = _entries[id]
	var node = _nodes[id]
	var tool
	_entries.erase(id)
	_nodes.erase(id)
	if Furniture.TITLES.has(d.kind):
		Furniture.erase(self,node,d)
		_update_walls(Furniture.bounds(d))
	match d.kind:
		"wall":
			var area := _rect(d)
			for cell in stage._cells_in(area.grow(stage.INFO_RANGE)): cell.walls.erase(area)
			_floor().walls.erase(area)
			_discard(node)
			_update_walls(area)
		"hook":
			node.release()
			stage.scenery.erase(node)
			stage.player.hook_sources.erase(node)
			for cell in stage._cells_in(node.survey_bounds().grow(stage.INFO_RANGE)): cell.scenery.erase(node)
			_discard(node)
		"crevice":
			if node:
				if node.item:
					tool = node.item
					node.item = null
					if not carry:
						stage._drop_from_crevice(tool,node)
						tool = null
				stage.crevices.erase(node)
				stage.pickups.erase(node)
				stage._near_pickups.erase(node)
				stage._item_area = Rect2()
				_discard(node)
		"vent":
			for vent in node:
				stage.ducts.erase(vent)
				if stage._duct_arrival == vent: stage._duct_arrival = null
				if stage._blocked_duct == vent: stage._blocked_duct = null
				for cell in stage._cells_in(Rect2(vent.position,Vector2.ZERO).grow(stage.INFO_RANGE)): cell.ducts.erase(vent)
				_discard(vent)
		"arm":
			node.release()
			stage.capture_arms.erase(node)
			_discard(node)
		"spring":
			if stage.channel == node: stage.channel = null
			stage.mana_springs.erase(node)
			stage._near_springs.erase(node)
			stage._item_area = Rect2()
			_discard(node)
		"plate":
			for group in [stage.traps.custom,stage.traps.plates,stage.traps.spent,stage.traps.revealed,stage.traps.rearm]:
				group.erase(_key(d))
			stage.traps.queue_redraw()
		"wire","laser":
			if stage.lines.focus == node: stage.perception.close_detail()
			stage.lines.devices.erase(node)
			stage.lines.queue_redraw()
	stage.perception._scan_area = Rect2()
	stage.perception._world_dirty = true
	return tool

func _remember(id: int, before: Array) -> void:
	_history.append({"id":id,"before":before})
	if _history.size()>64: _history.pop_front()

func put(spec: Dictionary) -> Dictionary:
	var d := preview(spec)
	if not d.ok: return d
	var before := []
	var tool
	if d.id:
		if _busy(d.id): return _block(d,"请先离开正在使用的设施。")
		before.append(_row(d.id))
		tool = _erase(d.id,d.enabled)
	else:
		d.id = _next
	_remember(d.id,before)
	_spawn(d,tool)
	var result := _row(d.id)
	result.message = "已放置持久设施，保存对局后可恢复。" if d.persistent else "已放置临时设施，读档后移除。"
	return result

func remove(id: int, cascade: bool = false) -> Dictionary:
	if not _entries.has(id): return _block({},"请选择自建设施。")
	if _busy(id): return _block({},"请先离开正在使用的设施。")
	if _entries[id].kind=="cart" and _entries[id].enabled and not cascade:
		return _block({"needs_confirm":true},"删除推车会一并移除低位挂钩。是否继续？")
	var children := _children(id)
	if not children.is_empty() and not cascade:
		return _block({"needs_confirm":true},"删除这面墙也会移除 %d 个附着设施，确认后一起删除。" % children.size())
	var before := [_row(id)]
	for child in children:
		before.append(_row(child))
		_erase(child)
	_erase(id)
	_remember(id,before)
	return {"ok":true,"message":"已删除所选设施。","id":0}

func undo() -> Dictionary:
	if _history.is_empty(): return _block({},"没有可撤销的编辑。")
	var action: Dictionary = _history.back()
	var id: int = action.id
	var before: Array = action.before
	var exists := _entries.has(id)
	if exists and _busy(id): return _block({},"请先离开正在使用的设施。")
	if before.is_empty():
		if not exists or not _children(id).is_empty(): return _block({},"请先处理依附的设施。")
		_erase(id)
		_history.pop_back()
		return {"ok":true,"id":0,"message":"已撤销放置。"}
	var spec: Dictionary = before.front().duplicate()
	if not exists: spec.id = 0
	var row := preview(spec)
	if not row.ok: return row
	row.id = id
	var tool = _erase(id,row.enabled) if exists else null
	_spawn(row,tool)
	var added := [id]
	for i in range(1,before.size()):
		var child: Dictionary = before[i].duplicate()
		child.id = 0
		var entry := preview(child)
		if not entry.ok:
			added.reverse()
			for index in added: _erase(index)
			return entry
		entry.id = before[i].id
		_spawn(entry)
		added.append(entry.id)
	_history.pop_back()
	return {"ok":true,"message":"已撤销上一次编辑。","id":id}

func prepare_save(data: Dictionary, book) -> void:
	_saving = data
	_layout = []
	for key in stage.traps.custom:
		for field in ["traps","spent","revealed","rearm"]: data.world[field].erase(key)
	var target = stage.perception.directions.targets.get(0)
	if is_instance_valid(target) and target.has_meta(&"scene_id"): data.directions.erase(0)
	for d in list_entries():
		if not d.persistent: continue
		var node = _nodes[d.id]
		if d.kind == "crevice" and d.occupied: d.tool = book.ids.get(node.item,0)
		if d.kind == "vent":
			d.hits_a = node[0].hits
			d.hits_b = node[1].hits
		if d.kind in ["wire","laser"]:
			d.clock = node.clock
			d.cooldown = node.cooldown
			d.scanned = node.scanned
		if d.kind == "arm":
			d.hp = node.hp
			d.scanned = node.scanned
		if d.kind == "plate":
			d.rearm = stage.traps.rearm.get(_key(d),-1.0)
			d.scanned = stage.traps.revealed.has(_key(d))
		_layout.append(d)

func commit_save(file: String, data: Dictionary) -> bool:
	if not is_same(data,_saving): return true
	if _layout.is_empty():
		return not FileAccess.file_exists(file) or DirAccess.remove_absolute(file)==OK
	if DirAccess.make_dir_recursive_absolute(file.get_base_dir()) != OK: return false
	var temp := file + ".%d.tmp" % OS.get_process_id()
	var out := FileAccess.open(temp,FileAccess.WRITE)
	if not out: return false
	var bytes := var_to_bytes({"schema":1,"source":file.get_file(),"rows":_layout})
	out.store_buffer(bytes)
	out.flush()
	out.close()
	if FileAccess.get_file_as_bytes(temp) != bytes or DirAccess.rename_absolute(temp,file) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true

func _valid(d: Variant) -> bool:
	if not d is Dictionary or not d.get("id") is int or d.id<1 or d.id>2147483647 or _entries.has(d.id): return false
	if not d.get("kind") is String or (d.kind not in KINDS and not Furniture.TITLES.has(d.kind)): return false
	for key in ["a","b"]:
		if not d.get(key) is Vector2 or not d[key].is_finite(): return false
	for key in ["persistent","enabled","grate_a","grate_b","scanned"]:
		if not d.get(key,false) is bool: return false
	for key in ["height","tool","hits_a","hits_b"]:
		if not d.get(key,0) is int: return false
	for key in ["angle","value","clock","cooldown","hp","rearm"]:
		if not d.get(key,0.0) is float or not is_finite(d.get(key,0.0)): return false
	return d.get("persistent",false)

func _reinstall(site, item) -> void:
	if not site or not item or not item.installable: return
	for ground in stage.get_node("GroundItems").get_children():
		if ground.item != item or not ground.settled: continue
		if ground.global_position.distance_to(site.position+site.inward*MARGIN)>0.5: continue
		ground.item = null
		_discard(ground)
		site.item = item
		item.height = site.height
		site._after_take()
		return

func restore_layout(file: String, book) -> void:
	if not preload("res://modpanel/availability.gd").allows_panel(): return
	if file.get_base_dir() != "user://mod_scene_layouts": return
	var input := FileAccess.open(file,FileAccess.READ)
	if not input or input.get_length()>8388608: return
	var packet = bytes_to_var(input.get_buffer(input.get_length()))
	input.close()
	if not packet is Dictionary or packet.get("schema")!=1 or packet.get("source")!=file.get_file() or not packet.get("rows") is Array: return
	var skipped := 0
	# 先还原墙体，再按墙面检查落点。旧档缺少布局或位置已被占用时仍能进入原版对局。
	for walls in [true,false]:
		for spec in packet.rows:
			if not spec is Dictionary or (spec.get("kind")=="wall") != walls: continue
			if not _valid(spec):
				skipped += 1
				continue
			var copy: Dictionary = spec.duplicate()
			copy.id = 0
			var d := preview(copy,true)
			if not d.ok or d.a.distance_to(spec.a)>0.5 or (d.kind=="vent" and d.b.distance_to(spec.b)>0.5):
				skipped += 1
				continue
			d.id = spec.id
			_spawn(d)
			var node = _nodes[d.id]
			if d.kind in Furniture.ACTORS: Actors.restore(stage,node,spec)
			match d.kind:
				"crevice":
					var n: int = spec.get("tool",0)
					if n>0 and n<book.pool.size(): _reinstall(node,book.pool[n])
				"vent":
					node[0].hits = clampi(spec.get("hits_a",node[0].hits),0,3)
					node[1].hits = clampi(spec.get("hits_b",node[1].hits),0,3)
				"wire","laser":
					node.clock = clampf(spec.get("clock",0.0),0.0,Lines.PERIOD)
					node.cooldown = clampf(spec.get("cooldown",0.0),0.0,120.0)
					node.scanned = spec.get("scanned",false)
				"arm":
					node.hp = clampf(spec.get("hp",node.hp),0.0,Arm.HP[node.tier])
					node.scanned = spec.get("scanned",false)
				"plate":
					if spec.get("rearm",-1.0)>=0 and not d.enabled: stage.traps.rearm[_key(d)] = clampf(spec.rearm,0,120)
					if spec.get("scanned",false): stage.traps.revealed[_key(d)] = true
	if skipped:
		stage.get_node("Overlay/Location").event_log.record("场景编辑跳过了 %d 个无法安全恢复的设施。" % skipped,&"blocked")
