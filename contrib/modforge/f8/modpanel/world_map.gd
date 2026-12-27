extends Control

signal picked(point: Vector2)
signal feedback(text: String)
signal inspected(ids: Array, at: Vector2)
signal placed(at: Vector2)
signal boxed(area: Rect2)
signal canceled()

const Mode := preload("res://modpanel/availability.gd")
const Traps := preload("res://factory/floor_traps.gd")
const Hook := preload("res://pixel_top/thin_hook.gd")
const Item := preload("res://items/item.gd")
const PatrolMove := preload("res://modpanel/world_patrol.gd")
const VentMarks := preload("res://modpanel/vent_marks.gd")
const Atlas := preload("res://modpanel/world_atlas.gd")
const VENT_RADIUS := 12.0
const VENT_FONT := 15
const MAX_ZOOM := 10.0
const ZOOM_STEP := 1.25
const HOOK_COLORS := {
	Item.Height.HIGH: Color("#ffbe86"),
	Item.Height.MEDIUM: Color("#99dfff"),
	Item.Height.LOW: Color("#bdeb9e")
}
const TAG_SIZE := Vector2(23, 23)
const TAG_FONT := 16
const PLAYER := Color("#82f4ca")
const FOE := Color("#ff818c")
const LOOT := Color("#ffd384")
const SPRING := Color("#7dcaff")
const HAZARD := Color("#ed9cff")
const BLOCK := Color("#748aa3")
const WALL := Color("#b0c2d4")
const BACK := Color("#0c1621")

var stage
var detailed := false
var scene_editor
var _atlas := Atlas.new()
var point := Vector2.INF
var zoom := 1.0
var center := Vector2.INF
var layers := {"enemy":true, "item":true, "door":true, "box":true, "hook":true, "spring":true, "hazard":true, "vent":false}
var _scale := 1.0
var _offset := Vector2.ZERO
var _markers: Array = []
var _hook_tags: Array[Dictionary] = []
var _vent_tags: Array[Dictionary] = []
var _occupied: Array[Rect2] = []
var _targets: Array = []
var _pressed := false
var _dragging := false
var _source := Vector2.ZERO
var _cursor := Vector2.ZERO
var _start_center := Vector2.ZERO
var _unit_id := 0
var _invalid := false
var drag_text := ""

func _init() -> void:
	custom_minimum_size = Vector2(390, 348)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_force_pass_scroll_events = false
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	visibility_changed.connect(cancel_drag)

func _live() -> bool:
	return Mode.allows_tools() and is_instance_valid(stage) and stage.is_inside_tree() and stage == get_tree().current_scene and not stage.is_queued_for_deletion()

func set_layer(value: bool, key: String) -> void:
	layers[key] = value
	_targets.clear()
	_markers.clear()
	_hook_tags.clear()
	_vent_tags.clear()
	cancel_drag()

func configure_detail(data: Dictionary, filters: Dictionary, selected: String, tool: String) -> void:
	if not detailed: return
	var scene_id: int = stage.get_instance_id() if is_instance_valid(stage) else 0
	if scene_id != _atlas.scene_id:
		zoom = 1.0
		center = Vector2.INF
		clear_preview()
	elif tool != _atlas.tool or selected != _atlas.selected:
		clear_preview()
	_atlas.configure(data,filters,selected,tool,scene_id)
	queue_redraw()

func focus_detail(at: Vector2) -> void:
	if not detailed or not _live() or not at.is_finite(): return
	cancel_drag()
	center = at
	zoom = maxf(zoom,2.0)
	_transform_map()
	queue_redraw()

func clear_preview() -> void:
	_atlas.area = Rect2()
	_atlas.destination = Vector2.INF
	cancel_drag()

func _input(event: InputEvent) -> void:
	if not detailed or not is_visible_in_tree() or not _live(): return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and (_pressed or _atlas.tool != "browse"):
		get_viewport().set_input_as_handled()
		clear_preview()
		canceled.emit()

static func unit_on_map(unit) -> bool:
	return PatrolMove.visible_unit(unit)

func _transform_map() -> void:
	var bounds := Rect2(stage.get_node("Floor").view_bounds())
	var fit := (size - Vector2(20, 20)) / bounds.size
	_scale = minf(fit.x, fit.y) * zoom
	if not center.is_finite(): center = bounds.get_center()
	center = center.clamp(bounds.position, bounds.end)
	_offset = size * 0.5 - center * _scale

func change_zoom(next: float) -> void:
	if not _live(): return
	cancel_drag()
	zoom = clampf(next, 1.0, MAX_ZOOM)
	var bounds := Rect2(stage.get_node("Floor").view_bounds())
	if not detailed: center = point if bounds.has_point(point) else stage.player.global_position
	if zoom == 1.0: center = bounds.get_center()
	_transform_map()
	queue_redraw()

func step_zoom(direction: float, anchor := Vector2.INF) -> void:
	if not _live() or _pressed: return
	_transform_map()
	var next := clampf(zoom * pow(ZOOM_STEP, direction), 1.0, MAX_ZOOM)
	if is_equal_approx(next, zoom): return
	var cursor := anchor if anchor.is_finite() else size * 0.5
	var before := unproject(cursor)
	center = before - (cursor - size * 0.5) / (_scale * next / zoom)
	zoom = next
	if zoom == 1.0: center = Vector2.INF
	_transform_map()
	queue_redraw()

func project(at: Vector2) -> Vector2:
	return _offset + at * _scale

func unproject(pixel: Vector2) -> Vector2:
	return (pixel - _offset) / _scale

func _area(world: Rect2, color: Color) -> void:
	var rect := world.abs()
	draw_rect(Rect2(project(rect.position), (rect.size * _scale).max(Vector2.ONE)), color)

func _marker(at: Vector2, color: Color, text: String, radius: float, square := false) -> void:
	var pos := project(at)
	if square:
		draw_rect(Rect2(pos - Vector2.ONE * radius, Vector2.ONE * 2.0 * radius), color)
	else:
		draw_circle(pos, radius + 1.2, BACK, true, -1, true)
		draw_circle(pos, radius, color, true, -1, true)
	_markers.append([pos, text])
	_occupied.append(Rect2(pos, Vector2.ZERO).grow(radius + 2.0))

# 标牌按屏幕像素排列。缩放地图只改变定位点，字号和标牌大小保持不变。
func _tag_rect(anchor: Vector2, extent := TAG_SIZE) -> Rect2:
	var viewport := Rect2(Vector2.ZERO, size).grow(-2)
	var directions := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT,
		Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
	for distance: float in [19.0, 33.0, 48.0, 64.0]:
		for axis: Vector2 in directions:
			var rect := Rect2((anchor + axis * distance - extent * 0.5).round(), extent)
			if viewport.encloses(rect) and not _occupied.any(func(taken: Rect2): return taken.intersects(rect)):
				return rect
	# 在边角密集区域优先保证标牌互不遮挡。
	var best := Rect2()
	var closest := INF
	for x in range(2, int(size.x - extent.x), int(extent.x + 3)):
		for y in range(2, int(size.y - extent.y), int(extent.y + 3)):
			var rect := Rect2(Vector2(x, y), extent)
			var gap := rect.get_center().distance_squared_to(anchor)
			if gap >= closest or _hook_tags.any(func(tag): return tag.rect.grow(2).intersects(rect)): continue
			if _vent_tags.any(func(tag): return tag.rect.grow(2).intersects(rect)): continue
			if extent != TAG_SIZE and _targets.any(func(unit): return rect.grow(9).has_point(unit[0])): continue
			best = rect
			closest = gap
	return best

func _draw_tags(allow_vents := true, allow_hooks := true) -> void:
	var vents: Array[Dictionary] = []
	var viewport := Rect2(Vector2.ZERO, size)
	for entry in VentMarks.entries(stage, true) if allow_vents else []:
		var anchor := project(entry.position)
		if not viewport.has_point(anchor): continue
		vents.append(entry)
		_occupied.append(Rect2(anchor,Vector2.ZERO).grow(5.0))
	var visible_hooks: Array[Hook] = []
	for hook in stage.player.hook_sources if allow_hooks else []:
		if not is_instance_valid(hook) or not hook is Hook or hook.is_queued_for_deletion(): continue
		var pos := project(hook.global_position)
		if not Rect2(Vector2.ZERO, size).has_point(pos): continue
		visible_hooks.append(hook)
		_occupied.append(Rect2(pos, Vector2.ZERO).grow(4.0))
	for hook in visible_hooks:
		var anchor := project(hook.global_position)
		var rect := _tag_rect(anchor)
		var grade: String = Item.HEIGHT_NAMES.get(hook.mount_height, "?")
		var tint: Color = HOOK_COLORS.get(hook.mount_height, WALL) if hook.remaining > 0 else WALL
		var state := "已断裂"
		if hook.remaining > 0:
			state = "%s · 耐久 %d / %d" % [Hook.FINISH[hook.quality], ceili(hook.remaining), Hook.CAPACITY[hook.quality]]
		var room: String = stage.get_node("Floor").location_at(hook.interaction_point())
		var text := "%s位挂钩    %s    %s    X %.1f    Y %.1f" % [grade, state, room, hook.global_position.x, hook.global_position.y]
		_hook_tags.append({"anchor":anchor, "rect":rect, "grade":grade, "tint":tint, "text":text, "ref":hook})
		_occupied.append(rect.grow(2))
		draw_line(anchor, rect.get_center(), BACK, 3.0, true)
		draw_line(anchor, rect.get_center(), tint, 1.5, true)
		draw_circle(anchor, 3.6, BACK, true, -1, true)
		draw_circle(anchor, 2.4, tint, true, -1, true)
	if not vents.is_empty(): _draw_vents(vents)
	var font := get_theme_default_font()
	var baseline := (font.get_ascent(TAG_FONT) - font.get_descent(TAG_FONT)) * 0.5
	for tag in _hook_tags:
		var rect: Rect2 = tag.rect
		draw_rect(rect, BACK)
		draw_rect(rect, tag.tint, false, 1.0)
		var origin := Vector2(rect.position.x, roundf(rect.get_center().y + baseline))
		draw_string(font, origin, tag.grade, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, TAG_FONT, tag.tint)

func _draw_vents(vents: Array[Dictionary]) -> void:
	# 引线指向真实出口。编号避开挂钩、敌人和其它标记，不接管地图的鼠标操作。
	for marker in _markers:
		_occupied.append(Rect2(marker[0],Vector2.ZERO).grow(3.0))
	for entry in vents:
		var anchor := project(entry.position)
		var rect := _tag_rect(anchor, Vector2.ONE * VENT_RADIUS * 2.0)
		_vent_tags.append({"anchor":anchor, "rect":rect, "entry":entry})
		_occupied.append(rect.grow(2))
		draw_line(anchor,rect.get_center(),VentMarks.INK,3.0,true)
		draw_line(anchor,rect.get_center(),VentMarks.TINT,1.5,true)
		draw_circle(anchor,3.5,VentMarks.INK,true,-1,true)
		draw_circle(anchor,2.3,VentMarks.TINT,true,-1,true)
	var font := get_theme_default_font()
	var baseline := (font.get_ascent(VENT_FONT) - font.get_descent(VENT_FONT)) * 0.5
	for tag in _vent_tags:
		var rect: Rect2 = tag.rect
		var pos := rect.get_center()
		draw_circle(pos,VENT_RADIUS,VentMarks.TINT,true,-1,true)
		draw_circle(pos,VENT_RADIUS - 1.5,VentMarks.INK,true,-1,true)
		var origin := Vector2(rect.position.x,roundf(pos.y + baseline))
		draw_string(font,origin,str(tag.entry.id),HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,VENT_FONT,VentMarks.TINT)

func _vent_at(pos: Vector2) -> Dictionary:
	if _vent_tags.is_empty(): return {}
	var closest := 25.0
	var entry: Dictionary = {}
	for tag in _vent_tags:
		if pos.distance_squared_to(tag.rect.get_center()) <= VENT_RADIUS * VENT_RADIUS:
			return tag.entry
		var gap := pos.distance_squared_to(tag.anchor)
		if gap < closest:
			closest = gap
			entry = tag.entry
	return entry

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	_markers.clear()
	_targets.clear()
	_hook_tags.clear()
	_vent_tags.clear()
	_occupied.clear()
	if not _live():
		draw_string(get_theme_default_font(), Vector2(0, size.y * 0.5), "开始或读取一局游戏后显示地图", HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, WALL)
		return
	var floor_node := stage.get_node("Floor") as Node
	var bounds := Rect2(floor_node.view_bounds())
	_transform_map()
	if detailed:
		if stage.get_instance_id() == _atlas.scene_id: _atlas.draw(self)
		if scene_editor: scene_editor.paint()
		return
	for patch in floor_node.patches:
		_area(patch.area, Color("#243549") if patch.name == "环廊" else Color("#334a61"))
	for wall in floor_node.walls: _area(wall, WALL)
	for obj in stage.scenery:
		if not is_instance_valid(obj): continue
		if not layers.box and obj in stage.containers: continue
		if not layers.door and obj in stage.new_doors: continue
		if obj is CollisionObject2D and obj.collision_layer:
			_area(obj.survey_bounds(), BLOCK)
	_area(stage.bed.global_transform * stage.bed.bounds, BLOCK)
	for box in stage.containers if layers.box else []:
		var rect: Rect2 = box.survey_bounds()
		_area(rect, BLOCK)
		if not box.loot.is_empty():
			_markers.append([project(rect.get_center()), "%s · %d 件物品" % [box.title(), box.loot.size()]])
	for door in stage.new_doors:
		if not layers.door: break
		if not is_instance_valid(door): continue
		if not door.opened: _area(door.survey_bounds(), Color("#d6a67f") if door.has_lock else WALL)
		_markers.append([project(door.global_position), stage.new_doors[door] + (" · 已锁" if door.has_lock else "")])
	if layers.hazard:
		for cell in stage.traps.plates:
			if not stage.traps.spent.has(cell):
				_marker(Vector2(cell) * Traps.GRID, HAZARD, "地板陷阱", 2.3, true)
		if stage.lines:
			for device in stage.lines.devices:
				if not device.spent:
					draw_line(project(device.strip.position), project(device.strip.end), HAZARD, 1.5, true)
		for arm in stage.capture_arms:
			if is_instance_valid(arm) and arm.hp > 0:
				_marker(arm.global_position, HAZARD, "机械臂", 3.3)
	for spring in stage.mana_springs if layers.spring else []:
		if is_instance_valid(spring): _marker(spring.global_position, SPRING, "魔力泉", 3.0)
	for drop in stage.get_node("GroundItems").get_children() if layers.item else []:
		if drop.item and not drop.is_queued_for_deletion():
			_marker(drop.global_position, LOOT, drop.item.inventory_label(), 3.0, true)
	for unit in stage.get_node("PatrolEncounter").enemies if layers.enemy else []:
		if not unit_on_map(unit): continue
		var fixed: bool = unit.kind == PatrolMove.Patrol.Kind.TURRET
		var title := "%s · 生命 %d" % [unit.title, unit.health]
		if fixed: title += " · 固定炮台"
		_marker(unit.global_position, FOE if unit.health > 0 else BLOCK, title, 4.3, fixed)
		_targets.append([project(unit.global_position), unit.get_instance_id()])
	var p = stage.player
	_marker(p.global_position, PLAYER, "角色", 5.0)
	var player_pos := project(p.global_position)
	draw_line(player_pos, player_pos + Vector2.UP.rotated(p.marker.global_rotation) * 11.0, PLAYER, 2.5, true)
	if point.is_finite() and bounds.has_point(point):
		var pos := project(point)
		draw_circle(pos, 8.0, Color.WHITE, false, 1.3, true)
		for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			draw_line(pos - axis * 12, pos + axis * 12, Color.WHITE, 1.0)
		_occupied.append(Rect2(pos, Vector2.ZERO).grow(12.0))
	_draw_tags(layers.vent, layers.hook)
	if _dragging and _unit_id:
		var ink := FOE if _invalid else PLAYER
		draw_dashed_line(_source, _cursor, ink, 1.6, 5.0)
		draw_circle(_source, 8, FOE, false, 1.5, true)
		draw_circle(_cursor, 10, BACK, true, -1, true)
		draw_circle(_cursor, 9, ink, false, 2.0, true)
		draw_string(get_theme_default_font(), _cursor + Vector2(-10, 5), "×" if _invalid else "+", HORIZONTAL_ALIGNMENT_CENTER, 20, 17, ink)

func describe(pos: Vector2) -> String:
	if not _live(): return ""
	var vent := _vent_at(pos)
	if not vent.is_empty():
		var tip := VentMarks.tip(vent)
		if not tip.is_empty():
			return "%s    出口 X %.1f    Y %.1f" % [tip, vent.position.x, vent.position.y]
	var nearest := 16.0
	var hook_detail := ""
	for tag in _hook_tags:
		if tag.rect.has_point(pos): return tag.text
		var gap := pos.distance_squared_to(tag.anchor)
		if gap <= nearest:
			nearest = gap
			hook_detail = tag.text
	if hook_detail: return hook_detail
	if detailed: return _atlas.describe(self,pos)
	var at := unproject(pos)
	var room: String = stage.get_node("Floor").location_at(at)
	var detail := ""
	var distance := 100.0
	for entry in _markers:
		var gap := pos.distance_squared_to(entry[0])
		if gap <= distance:
			distance = gap
			detail = "    " + entry[1]
	var place := room if room else "地图外"
	return "%s    %.1f, %.1f%s" % [place, at.x, at.y, detail]

func cancel_drag() -> void:
	_pressed = false
	_dragging = false
	_unit_id = 0
	drag_text = ""
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	queue_redraw()

func _target_at(pos: Vector2) -> int:
	var nearest := 81.0
	var id := 0
	for target in _targets:
		var gap := pos.distance_squared_to(target[0])
		if gap < nearest:
			nearest = gap
			id = target[1]
	return id

func _move_drag(pos: Vector2) -> void:
	_cursor = pos
	if not _dragging and pos.distance_squared_to(_source) < 16.0: return
	_dragging = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	if detailed and _atlas.tool in ["reveal", "erase"]:
		var selection := _atlas.rectangle(self,_source,pos)
		drag_text = "选区    %.1f, %.1f — %.1f, %.1f" % [selection.position.x,selection.position.y,selection.end.x,selection.end.y] if selection.has_area() else "请在地图范围内框选。"
	elif _unit_id:
		var at := unproject(pos)
		var reason := "请在地图范围内松开鼠标。"
		if Rect2(Vector2.ZERO, size).has_point(pos):
			reason = PatrolMove.reject(stage, instance_from_id(_unit_id), at)
		_invalid = not reason.is_empty()
		drag_text = reason if _invalid else "松开鼠标移至 %s    %.1f, %.1f" % [stage.get_node("Floor").location_at(at), at.x, at.y]
	else:
		center = _start_center - (pos - _source) / _scale
		_transform_map()
		drag_text = "正在平移地图"
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not _live(): return
	if scene_editor and scene_editor.pointer(event):
		accept_event()
		return
	if event is InputEventMouseMotion:
		if _pressed:
			_move_drag(event.position)
			accept_event()
		elif detailed:
			_cursor = event.position
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _atlas.tool == "browse" and not _atlas.hits(self,_cursor).is_empty() else Control.CURSOR_CROSS
			if _atlas.tool == "move": queue_redraw()
		else:
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _target_at(event.position) else Control.CURSOR_CROSS
		return
	if not event is InputEventMouseButton: return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			var amount: float = event.factor if event.factor > 0 else 1.0
			step_zoom(amount if event.button_index == MOUSE_BUTTON_WHEEL_UP else -amount, event.position)
		accept_event()
		return
	if detailed and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			clear_preview()
			canceled.emit()
		accept_event()
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and _pressed:
		cancel_drag()
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT: return
	accept_event()
	if event.pressed:
		_transform_map()
		_source = event.position
		_start_center = center
		_unit_id = 0 if detailed else _target_at(_source)
		_pressed = true
		_dragging = false
	elif _pressed:
		if not event.canceled:
			_move_drag(event.position)
			if detailed:
				if _dragging and _atlas.tool in ["reveal","erase"]:
					var rect := _atlas.rectangle(self,_source,event.position)
					if rect.has_area():
						_atlas.area = rect
						boxed.emit(rect)
				elif not _dragging and Rect2(Vector2.ZERO,size).has_point(event.position):
					var at := unproject(event.position)
					if _atlas.tool == "move":
						_atlas.destination = at
						placed.emit(at)
					elif _atlas.tool == "browse":
						inspected.emit(_atlas.hits(self,event.position),at)
			elif _dragging and _unit_id:
				var result := drag_text if _invalid else PatrolMove.relocate(stage, instance_from_id(_unit_id), unproject(event.position))
				feedback.emit(result)
			elif not _dragging and Rect2(Vector2.ZERO, size).has_point(event.position):
				picked.emit(unproject(event.position))
		cancel_drag()
