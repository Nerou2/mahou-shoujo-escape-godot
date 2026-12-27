extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const Ground := preload("res://factory/ground_pickup.gd")
const Hinge := preload("res://factory/hinged_door.gd")
const Track := preload("res://cabinet_track.gd")
const Reader := preload("res://factory/access_door.gd")
const Slide := preload("res://factory/door.gd")
const Keypad := preload("res://factory/vault_keypad.gd")

static func _live(stage) -> bool:
	return Mode.allows_tools() and is_instance_valid(stage) and stage.is_inside_tree() and not stage.is_queued_for_deletion() and stage.get_tree().current_scene == stage and stage.has_node("RoomSight") and not stage.escaped

static func _door(stage, row: Dictionary):
	if not _live(stage): return null
	var ref = row.get("ref")
	if not is_instance_valid(ref) or ref.is_queued_for_deletion(): return null
	if row.get("category") == "box" and ref in stage.containers:
		ref = ref.door
	elif row.get("category") != "door":
		return null
	if not is_instance_valid(ref) or ref not in stage.openables or ref.is_queued_for_deletion(): return null
	return ref if ref is Hinge or ref is Track or ref is Slide else null

static func _sealed(stage, door) -> bool:
	if stage.lines: return stage.lines.locks.has(door)
	return stage.line_memory.get("seals", {}).has(stage.openables.find(door))

static func options(stage, row: Dictionary) -> Dictionary:
	var door = _door(stage, row)
	if not door: return {}
	var box = row.ref if row.category == "box" else null
	var result := {}
	if not door.breached and not _sealed(stage, door):
		if door is Reader:
			result.door = ["关闭并待刷卡", "打开并等待通行"]
		elif not box or box.kind == "safe":
			result.door = ["关闭未锁", "打开", "关闭并上锁"]
		else:
			result.door = ["关闭", "打开"]
	if box:
		result.counted = ["未计入", "已计入"]
		result.searched = ["未搜空", "已搜空"]
		if box.kind == "safe" and not stage.debug_factory: result.safe = ["未记录", "已记录"]
	return result

static func current(stage, row: Dictionary) -> Dictionary:
	var door = _door(stage, row)
	if not door: return {}
	var result := {"door":2 if door.has_lock and not door is Reader else int(door.opened)}
	if row.category == "box":
		result.counted = int(row.ref.opened_once)
		result.searched = int(row.ref.searched)
		result.safe = int(stage.get_node("PatrolEncounter")._opened_safes.has(row.ref))
	return result

static func _blocked(stage, door, box) -> String:
	var p = stage.player
	var pending: Dictionary = p.crouch_pickup
	var pick = stage.get_tree().get_first_node_in_group(&"active_lockpick")
	if door.breached: return "门板已损坏，请先在游戏中修复。"
	if _sealed(stage, door): return "门正处于临时封锁中，请等封锁解除。"
	if door.is_gripped() or stage.hold_target == door or (box and stage.hold_target == box) or pending.get("target") == door or (pick and pick.door_index == stage.openables.find(door)) or (p.casting and p.casting_scene_unlock() and p.casting_fixture() == door):
		return "角色正在操作这扇门或箱柜，请等操作结束。"
	if box and not box.passcode.is_empty():
		for child in stage.ui.get_children():
			if child is Keypad and child.door == door: return "请先关闭密码输入界面。"
	var e = stage.get_node("PatrolEncounter")
	if door in e._passages or door in e._escort_passages: return "敌人正在通行，请稍后操作。"
	for unit in e.saved_enemies():
		if unit.iron and unit.panel == door: return "铁男正在操作这扇门。"
	if door is Reader and (door.enemy_access or door._scanning): return "门禁正在读卡或供敌人通行。"
	return ""

# 按照原生平开门的步长检查整个扫过范围，预览时不转动门板或推开角色。
static func _obstruction(stage, door, opened: bool) -> String:
	const BLOCKED := "门板路径上有障碍，请先移开角色或物品。"
	var marker = stage.player.marker
	if door is Hinge:
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = door._query.shape
		query.collision_mask = door.DOOR_SWEEP_MASK
		query.exclude = [door.get_rid(), door._leaf.get_rid()]
		var space: PhysicsDirectSpaceState2D = door.get_world_2d().direct_space_state
		var goal := Hinge.MAX_ANGLE if opened else 0.0
		var angle: float = door.angle
		while not is_equal_approx(angle, goal):
			angle = move_toward(angle, goal, Hinge.ANGLE_STEP)
			query.transform = door.global_transform * door._panel_transform(angle)
			if marker.shape.collide(marker.global_transform, query.shape, query.transform): return BLOCKED
			if not space.intersect_shape(query, 1).is_empty(): return BLOCKED
	elif door is Slide and not opened and door.slide > 0:
		var query := PhysicsShapeQueryParameters2D.new()
		var panel: Rect2 = door._solid_panel(0.0)
		var shape := RectangleShape2D.new()
		shape.size = Vector2(minf(door.slide, panel.size.x), panel.size.y)
		query.shape = shape
		query.transform = door.global_transform * Transform2D(0.0, Vector2(panel.position.x + shape.size.x / 2, panel.get_center().y))
		query.collision_mask = door.DOOR_SWEEP_MASK
		query.exclude = [door.get_rid()]
		if marker.shape.collide(marker.global_transform, shape, query.transform): return BLOCKED
		if not door.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty(): return BLOCKED
	return ""

static func _panel_error(stage, row: Dictionary, mode: String, value: Variant) -> String:
	var door = _door(stage, row)
	if not door: return "原来的门或箱柜已经不在当前地图。"
	var box = row.ref if row.category == "box" else null
	var error := _blocked(stage, door, box)
	if error: return error
	var choices := options(stage, row)
	if not choices.has(mode): return "所选对象不支持这项操作。"
	if mode == "door":
		if not value is int or value < 0 or value >= choices.door.size(): return "门锁状态无效。"
		return _obstruction(stage, door, value == 1)
	if not value is bool: return "箱柜状态无效。"
	if mode == "searched" and value and not box.loot.is_empty(): return "箱柜还有物品，请先取空。"
	if mode in ["safe","counted"] and not value and door.opened: return "请先关上柜门，再重置开启记录。"
	return ""

static func _place_error(stage, row: Dictionary, at: Vector2) -> String:
	var node = row.get("ref")
	if not is_instance_valid(node) or not node is Ground or node.is_queued_for_deletion() or node not in stage.pickups or node.get_parent() != stage.get_node("GroundItems") or not node.item or node.item != row.get("item"):
		return "只能移动当前地图上仍在原处的地面物品。"
	if not node.settled: return "物品尚未落地，请稍后操作。"
	if row.get("pos", node.global_position) != node.global_position: return "物品位置已变，请重新选取。"
	if stage.hold_target == node or stage.player.crouch_pickup.get("item") == node.item or stage.player.escape._tool == node.item:
		return "角色正在拾取或使用这件物品。"
	for unit in stage.get_node("PatrolEncounter").saved_enemies():
		if unit.pickup_target == node: return "敌人正在拾取这件物品。"
	var floor_node = stage.get_node("Floor")
	if not at.is_finite() or not Rect2(floor_node.view_bounds()).has_point(at) or floor_node.location_at(at) in ["", "出口", "东侧出口"]:
		return "请在厂内选择落点。"
	for wall in floor_node.walls:
		if wall.grow(Ground.CLEARANCE).has_point(at): return "落点靠近墙壁，请选择空地。"
	var query := PhysicsShapeQueryParameters2D.new()
	var shape := CircleShape2D.new()
	shape.radius = Ground.CLEARANCE
	query.shape = shape
	query.collision_mask = 1
	query.exclude = [stage.player.get_rid()]
	query.transform = Transform2D(0.0, at)
	if not node.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		return "落点有门板、家具或其他障碍，请选择空地。"
	return ""

static func _pixels(memory, area: Rect2) -> Rect2i:
	if not area.is_finite(): return Rect2i()
	var clipped: Rect2 = area.abs().intersection(memory.bounds)
	if not clipped.has_area(): return Rect2i()
	var t: Transform2D = memory._world_to_pixel
	var lo := Vector2i((t * clipped.position - Vector2.ONE * 0.5).ceil())
	var hi := Vector2i((t * clipped.end - Vector2.ONE * 0.5).ceil())
	return Rect2i(lo, hi - lo).intersection(Rect2i(Vector2i.ZERO, memory.image.get_size()))

static func preview(stage, row: Dictionary, mode: String, value: Variant) -> Dictionary:
	var result := {"error":"", "summary":""}
	if not _live(stage):
		result.error = "地图已切换，请重新选择。"
	elif mode == "move":
		result.error = _place_error(stage, row, value) if value is Vector2 else "请先选择落点。"
		if not result.error: result.summary = "将%s移到%s（%.1f，%.1f）。" % [row.get("name","地面物品"), stage.get_node("Floor").location_at(value), value.x, value.y]
	elif mode in ["reveal","erase"]:
		var memory = stage.get_node("RoomSight").memory
		var rect := _pixels(memory, value) if value is Rect2 else Rect2i()
		if not rect.has_area(): result.error = "请在地图内框选更大的范围。"
		else: result.summary = "将%s选区的探索记录（%d × %d 像素），其他区域保持不变。" % ["点亮" if mode == "reveal" else "清除", rect.size.x, rect.size.y]
	else:
		result.error = _panel_error(stage, row, mode, value)
		if not result.error:
			var title: String = {"door":"门状态","counted":"开启统计","safe":"保险柜首开记录","searched":"搜查记录"}[mode]
			result.summary = "将%s的%s设为「%s」。" % [row.get("name","所选对象"), title, options(stage,row)[mode][int(value)]]
			if row.category == "box" and mode == "door" and value == 1:
				result.summary += "同时记录该柜已开启。"
				if row.ref.kind == "safe" and not stage.debug_factory: result.summary += "保险柜首开警戒也将标为已记录。"
			if mode == "door" and _door(stage,row) in stage._pending_closures: result.summary += "取消这扇门待执行的自动关闭。"
	return result

static func commit(stage, row: Dictionary, mode: String, value: Variant) -> String:
	var check := preview(stage,row,mode,value)
	if check.error: return check.error
	match mode:
		"reveal", "erase": _explore(stage,value,mode == "reveal")
		"move": _move(stage,row.ref,value)
		_: _panel(stage,row,mode,value)
	return ""

static func _move(stage, node: Ground, at: Vector2) -> void:
	node.global_position = at
	node.item.height = node._support_height.call(at)
	node.queue_redraw()
	stage._item_area = Rect2()
	stage.pickup_choices.erase(node)
	if stage._chosen_pickup == node: stage._chosen_pickup = null
	stage._sync_nearby_items()
	var q = stage.perception
	q._pickups_dirty = true
	if q.indices.has(node.item):
		var entry: Dictionary = q.findings[q.indices[node.item]]
		entry.bounds = q._pickup_bounds(node)
	q.item_placed(node)

static func _panel(stage, row: Dictionary, mode: String, value: Variant) -> void:
	var door = _door(stage, row)
	var box = row.ref if row.category == "box" else null
	var safes: Dictionary = stage.get_node("PatrolEncounter")._opened_safes
	if mode == "door":
		var opened: bool = value == 1
		# 与读档时一样，只同步门板、锁和记录，不触发开箱噪声、警戒和随机机关。
		door.has_lock = value == 2
		door.set_block_signals(true)
		door.opened = opened
		door.set_block_signals(false)
		if door is Hinge:
			door.set_leaf_state(Hinge.MAX_ANGLE if opened else 0.0, false)
		elif door is Track:
			door.progress = door.travel() if opened else 0.0
			door.panel_moved.emit()
		else:
			if door is Reader:
				door._clear_scan()
				door._needs_new_contact = null
				door.phase = Reader.Phase.WAITING if opened else Reader.Phase.SECURED
				door._entry_side = (1 if door.to_local(stage.player.global_position).y >= 0 else -1) if opened else 0
				door.front.display(float(opened), opened)
				door.back.display(float(opened), opened)
			door.slide = Slide.TRAVEL if opened else 0.0
			door._update_panel()
		stage._pending_closures.erase(door)
		door.queue_redraw()
		if opened and box:
			box.opened_once = true
			if box.kind == "safe" and not stage.debug_factory: safes[box] = true
	elif mode == "searched": box.searched = value
	elif mode == "counted": box.opened_once = value
	elif value: safes[box] = true
	else: safes.erase(box)
	if box:
		stage.total = stage.containers.filter(func(obj): return obj.opened_once).size()
		stage._refresh_counter()
		box.queue_redraw()
	stage.perception.contents_changed(box)

static func _explore(stage, area: Rect2, reveal: bool) -> void:
	var room = stage.get_node("RoomSight")
	var memory = room.memory
	var rect := _pixels(memory, area)
	# 每行按左闭右开的区间保存。擦除时拆开跨越选区的区间，保留两侧。
	for y in range(rect.position.y, rect.end.y):
		if reveal:
			memory._add(y, rect.position.x, rect.end.x)
		else:
			var row: PackedInt32Array = memory._rows[y]
			var kept := PackedInt32Array()
			for i in range(0, row.size(), 2):
				if row[i] < rect.position.x:
					kept.append(row[i])
					kept.append(mini(row[i+1], rect.position.x))
				if row[i+1] > rect.end.x:
					kept.append(maxi(row[i], rect.end.x))
					kept.append(row[i+1])
			memory._rows[y] = kept
	if not reveal:
		memory.image.fill_rect(rect, Color.BLACK)
		memory._dirty = true
		room._known_walls.clear()
	var start: Vector2i = memory.image.get_size()
	var end := Vector2i.ZERO
	for y in memory._rows.size():
		var row: PackedInt32Array = memory._rows[y]
		if not row.is_empty():
			start = start.min(Vector2i(row[0], y))
			end = end.max(Vector2i(row[-1], y + 1))
	var t: Transform2D = memory._world_to_pixel.affine_inverse()
	memory.explored_bounds = Rect2(t * Vector2(start), t.basis_xform(Vector2(end - start))) if end.y else Rect2()
	memory.upload()
	room.refresh_known_walls()
	for view in [stage.minimap, stage.overview]:
		view._frame()
		view._geometry.queue_redraw()
		view._marks.queue_redraw()
		view.queue_redraw()
