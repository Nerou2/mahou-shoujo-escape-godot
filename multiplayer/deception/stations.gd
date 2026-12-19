extends RefCounted

# Coordinates on the original house.layout floors. These are actionable floor
# positions, not new scenery. IDs 0, 1 and 2 are meeting, power and control.
const SITES = [
	[
		[370, 500, "大客厅·会议"],
		[510, 240, "储藏室·电力"],
		[760, 720, "书房·主控"],
		[250, 220, "主卧·巡检"],
		[760, 210, "次卧·盘点"],
		[380, 840, "餐厅·清洁"],
		[530, 870, "厨房·补给"]
	],
	[
		[1140, 1930, "中央大厅·会议"],
		[600, 1570, "西休息室·电力"],
		[1940, 1830, "公共图书馆·主控"],
		[980, 550, "西研修室·巡检"],
		[1290, 550, "东研修室·盘点"],
		[320, 2220, "总监室·核对"],
		[1850, 2250, "图书整理室·归档"]
	],
	[
		[1230, 770, "中央走廊·会议"],
		[460, 790, "西楼梯厅·电力"],
		[2000, 710, "东楼梯厅·主控"],
		[610, 390, "西北教室·巡检"],
		[1850, 390, "东北教室·盘点"],
		[650, 1110, "西南教室·清洁"],
		[1850, 940, "东南教室·补给"]
	],
	[
		[1250, 630, "四柱厅·会议"],
		[990, 1010, "西餐厅·电力"],
		[1520, 1000, "东书房·主控"],
		[830, 500, "西小室·巡检"],
		[1660, 490, "东小室·盘点"],
		[390, 1010, "西翼·清洁"],
		[2130, 960, "东翼·补给"]
	],
	[
		[1310, 490, "门厅·会议"],
		[860, 420, "西前厅·电力"],
		[1610, 570, "东前厅·主控"],
		[290, 410, "西书斋·核对"],
		[2270, 400, "东书斋·归档"],
		[780, 830, "西客房·巡检"],
		[1830, 820, "东客房·盘点"]
	]
]
const REACH = 46.
var STEP = 10.
const FACTOR = .85
const WOLF_FACTOR = 1.02
const VENTS = [
	[[478, 266], [740, 630], [340, 260], [740, 280], [400, 930], [530, 770]],
	[[510, 1610], [1850, 1870], [1070, 570], [1370, 580], [420, 2240], [1830, 2150]],
	[[400, 710], [2000, 810], [510, 390], [1950, 390], [650, 1210], [1850, 860]],
	[[980, 910], [1530, 1100], [730, 490], [1760, 490], [300, 1050], [2030, 960]],
	[[860, 320], [1520, 540], [370, 350], [2170, 400], [680, 810], [1730, 820]]
]
const LOOP = [0, 3, 5, 1, 2, 4]
const GRILLE = preload("res://pixel_top/vent.svg")
const OPEN = preload("res://pixel_top/vent-open.svg")
const CLATTER = preload("res://factory/audio/vent_clatter.wav")
var vents = []
var match_room


class Hatch:
	extends Node2D
	var lid
	var caption

	func build(room, at):
		position = at
		z_index = 1
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lid = Sprite2D.new()
		add_child(lid)
		lid.texture = GRILLE
		lid.scale = Vector2(26., 18.) / lid.texture.get_size()
		caption = room.widget(self, Label.new(), 0, 0, 1, 1, "管道", 23, "ffd897")
		caption.scale = Vector2.ONE * .2
		caption.position = Vector2(-5, 10)
		hide()

	func open():
		lid.texture = OPEN
		lid.scale = Vector2(26., 18.) / lid.texture.get_size()
		var sound = AudioStreamPlayer.new()
		sound.stream = CLATTER
		sound.bus = &"Effects"
		sound.volume_db = -12
		add_child(sound)
		sound.finished.connect(sound.queue_free)
		sound.play()
		var t = create_tween()
		t.tween_interval(.52)
		t.tween_callback(
			func():
				lid.texture = GRILLE
				lid.scale = Vector2(26., 18.) / lid.texture.get_size()
		)


const CLEARANCE = 8.
var points = []
var labels = []
var marks = []
var layout
var obstacles = []
var clearance = []
# The factory's visibility mesh predates the house layout. Only the actual
# partitions on this floor block sight; chairs and low tables still block use.
var sight_walls = []
var sight_cell = Rect2()
var sight_reach = 0.
var grid
var last_cell = Vector2i(-1, -1)
var last_goal = -1
var path = PackedVector2Array()


class Pin:
	extends Node2D
	var caption
	var task
	var count = 0
	var fault = false
	var ink

	func build(room, text, index):
		position = Vector2(text[0], text[1])
		z_index = 3
		task = text[2].get_slice("·", 1)
		ink = Color("f3d398") if index == 0 else Color("99eddb")
		caption = room.widget(self, Label.new(), 0, 0, 1, 1, task, 24)
		caption.scale = Vector2.ONE * .2
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_constant_override("outline_size", 0)
		style()
		hide()

	func style():
		var bg = StyleBoxFlat.new()
		bg.set_corner_radius_all(9)
		bg.content_margin_left = 10.
		bg.content_margin_right = 10.
		bg.content_margin_top = 3.
		bg.content_margin_bottom = 3.
		bg.bg_color = Color("471e27f0") if fault else Color("101d2cf0")
		caption.add_theme_stylebox_override("normal", bg)
		caption.add_theme_color_override("font_color", Color("ffd5c2") if fault else ink)
		caption.text = "抢修" + task if fault else (task + " ×2" if count > 1 else task)
		caption.reset_size()
		caption.position = Vector2(-caption.size.x * .1, 11.)
		queue_redraw()

	func _draw():
		var color = Color("ff8065") if fault else ink
		draw_circle(Vector2.ZERO, 13., Color(color, .17))
		for i in 4:
			var a = i * PI * .5
			draw_arc(Vector2.ZERO, 12., a + .16, a + PI * .5 - .16, 10, color, .65, true)
		draw_circle(Vector2.ZERO, 1.8, color)


func setup(room):
	clear()
	layout = room.stage.get_node("Floor")
	for site in SITES[room.net.rules[3]]:
		var mark = Pin.new()
		room.stage.add_child(mark)
		mark.build(room, site, points.size())
		marks.append(mark)
		points.append(mark.position)
		labels.append(site[2])
	for box in layout.walls:
		obstacles.append(_volume(box))
		clearance.append(_volume(box.grow(6.7)))


func compact(room, large = false):
	if not vents.is_empty():
		return
	match_room = room
	var scale_ = WOLF_FACTOR if large else FACTOR
	layout.set_factor(room, scale_)
	sight_cell = Rect2()
	STEP = 10. * scale_
	obstacles.clear()
	clearance.clear()
	grid = null
	last_goal = -1
	for box in layout.walls:
		obstacles.append(_volume(box))
		clearance.append(_volume(box.grow(6.7)))
	for i in marks.size():
		points[i] *= scale_
		marks[i].position = points[i]
	for coord in VENTS[room.net.rules[3]]:
		var vent = Hatch.new()
		room.stage.add_child(vent)
		vent.build(room, Vector2(coord[0], coord[1]) * scale_)
		vents.append(vent)


func vent_near(at: Vector2) -> int:
	if not at.is_finite():
		return -1
	for i in vents.size():
		var pos = vent_position(i)
		if at.distance_squared_to(pos) <= 32. * 32. and _clear(at, pos, obstacles):
			return i
	return -1


func vent_exits(index: int) -> Array:
	if index < 0 or index >= vents.size():
		return []
	var at = LOOP.find(index)
	return [LOOP[posmod(at - 1, LOOP.size())], LOOP[(at + 1) % LOOP.size()]]


func vent_name(index: int) -> String:
	return labels[index + 1].get_slice("·", 0) if index >= 0 and index < vents.size() else ""


func vent_position(index: int) -> Vector2:
	return vents[index].position if index >= 0 and index < vents.size() else Vector2.INF


func land_vent(room, index):
	if index < 0 or index >= vents.size():
		return
	var p = room.stage.player
	p._release_controls()
	p.velocity = Vector2.ZERO
	p.position = vent_position(index)
	room.stage.camera.reset_smoothing()
	room.states[room.me] = room.snapshot()
	room.last_gather = 0
	room.sent = -1000
	room.net.sync()
	vents[index].open()


func _volume(rect: Rect2) -> AABB:
	return AABB(Vector3(rect.position.x, -1, rect.position.y), Vector3(rect.size.x, 2, rect.size.y))


func clear():
	if is_instance_valid(layout) and is_instance_valid(match_room):
		layout.set_factor(match_room, 1.)
	match_room = null
	STEP = 10.
	for hatch in vents:
		if is_instance_valid(hatch):
			hatch.hide()
			hatch.queue_free()
	vents.clear()
	for pin in marks:
		if is_instance_valid(pin):
			pin.hide()
			pin.queue_free()
	marks.clear()
	points.clear()
	labels.clear()
	sight_walls.clear()
	sight_cell = Rect2()
	obstacles.clear()
	clearance.clear()
	layout = null
	grid = null
	path.clear()
	last_goal = -1


func update(tasks, sabotage = -1, meeting = true):
	for hatch in vents:
		var d = match_room.shadow.data
		hatch.visible = d.phase == "play"
		hatch.caption.visible = (d.enemy or d.get("job_name", "") == "工程师") and not d.out
	for index in marks.size():
		var pin = marks[index]
		var critical = index > 0 and index == sabotage
		pin.visible = meeting if index == 0 else critical or index in tasks
		var remaining = (
			match_room.shadow.data.get("jobs", tasks).count(index)
			if is_instance_valid(match_room)
			else tasks.count(index)
		)
		if pin.fault != critical or pin.count != remaining:
			pin.fault = critical
			pin.count = remaining
			pin.style()


func _clear(a: Vector2, b: Vector2, walls: Array) -> bool:
	var start = Vector3(a.x, 0., a.y)
	var end = Vector3(b.x, 0., b.y)
	for box in walls:
		if box.intersects_segment(start, end) != null:
			return false
	return true


func sees(a: Vector2, b: Vector2, reach: float) -> bool:
	if a.distance_squared_to(b) > reach * reach:
		return false
	return _clear(a, b, nearby_sight_walls(a, reach))


func nearby_sight_walls(a: Vector2, reach: float) -> Array:
	# Cache the nearby walls even on the large academy map. Include the
	# longest line of sight for every point in the small reuse area.
	if not sight_cell.has_point(a) or reach > sight_reach:
		sight_cell = Rect2(a, Vector2.ZERO).grow(32.)
		sight_reach = reach
		var bounds = sight_cell.grow(sight_reach)
		sight_walls.clear()
		for raw in layout.partitions:
			var wall = layout._resize(raw)
			if bounds.intersects(wall, true):
				sight_walls.append(_volume(wall))
	return sight_walls


func near(index: int, at: Vector2) -> bool:
	if index < 0 or index >= points.size() or not at.is_finite():
		return false
	var dest = points[index]
	return at.distance_squared_to(dest) <= REACH * REACH and _clear(at, dest, obstacles)


func _cells(rect: Rect2) -> Rect2i:
	var first = Vector2i((rect.position / STEP).ceil())
	return Rect2i(first, Vector2i((rect.end / STEP).floor()) + Vector2i.ONE - first)


# A single local grid per floor, independent of the simulation and network.
# The actor has a 6.6-unit collision radius, in both standing and crawl modes.
func _make_grid():
	grid = AStarGrid2D.new()
	grid.region = _cells(layout.art_bounds.grow(16.))
	grid.cell_size = Vector2.ONE * STEP
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	grid.fill_solid_region(grid.region, true)
	for patch in layout.patches:
		grid.fill_solid_region(_cells(patch.area), false)
	for box in layout.walls:
		grid.fill_solid_region(_cells(box.grow(CLEARANCE)), true)


func _start(at: Vector2) -> Vector2i:
	var cell = Vector2i((at / STEP).round())
	if grid.is_in_boundsv(cell) and not grid.is_point_solid(cell) and _clear(at, Vector2(cell) * STEP, clearance):
		return cell
	# At the edge of an obstacle a valid player position may round onto a
	# blocked cell. Prefer an adjacent cell on the player's side of the wall.
	var best = cell
	var shortest = INF
	var fallback = cell
	var nearest = INF
	for x in range(cell.x - 2, cell.x + 3):
		for y in range(cell.y - 2, cell.y + 3):
			var candidate = Vector2i(x, y)
			if not grid.is_in_boundsv(candidate) or grid.is_point_solid(candidate):
				continue
			var point = Vector2(candidate) * STEP
			var distance = point.distance_squared_to(at)
			if distance >= shortest:
				continue
			if _clear(at, point, clearance):
				shortest = distance
				best = candidate
			elif distance < nearest and _clear(at, point, obstacles):
				fallback = candidate
				nearest = distance
	return best if shortest < INF else fallback


func waypoint(at: Vector2, index: int) -> Vector2:
	if index < 0 or index >= points.size() or not at.is_finite():
		return at
	var dest: Vector2 = points[index]
	if near(index, at) or _clear(at, dest, clearance):
		return dest
	if grid == null:
		_make_grid()
	var start = _start(at)
	if not grid.is_in_boundsv(start) or grid.is_point_solid(start):
		return dest
	if start != last_cell or index != last_goal:
		last_goal = index
		last_cell = start
		path = grid.get_point_path(start, Vector2i((dest / STEP).round()))
	if path.is_empty():
		return dest
	# Smooth clustered grid turns, but never cut across a wall or furniture.
	var step = 0
	var low = 1
	var high = path.size() - 1
	while low <= high:
		var mid = (low + high) >> 1
		if _clear(at, path[mid], clearance):
			step = mid
			low = mid + 1
		else:
			high = mid - 1
	return path[step]
