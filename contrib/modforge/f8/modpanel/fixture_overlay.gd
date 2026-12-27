extends RefCounted

const FloorPlan := preload("res://search_floor.gd")
const FontFace := preload("res://factory/art/fonts/body.otf")
const INK := Color("#0c1929")
const HAZARD := Color("#ff927e")
const GATE := Color("#ffdb8d")
const FURNITURE := Color("#8adbd3")
const LETTER := {"door":"门", "access":"禁", "reader":"卡", "bed":"床", "stool":"凳", "hook":"钩", "spring":"泉", "arm":"臂", "plate":"板", "line":"绊", "infrared":"线"}
const CELL := 24.0
var spots := {}
var tips := {}
var pinned := ""
var _space := {}
var _offsets := PackedVector2Array()
var _radius := 0.0

func clear() -> void:
	spots.clear()
	tips.clear()
	_space.clear()

func hit(point: Vector2) -> String:
	var nearest := ""
	var distance := (_radius+2.0)*(_radius+2.0)
	for key: String in spots:
		var d: float = spots[key].distance_squared_to(point)
		if d <= distance:
			distance = d
			nearest = key
	return nearest

# 用屏幕坐标分区，仅检查候选点所在区域内的图标和文字。
func _reserve(area: Rect2) -> void:
	var padded := area.grow(_radius + 0.6)
	var first := Vector2i((padded.position / CELL).floor())
	var last := Vector2i((padded.end / CELL).floor())
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var key := Vector2i(x, y)
			if not _space.has(key): _space[key] = []
			_space[key].append(padded)

func _place(origin: Vector2, bounds: Rect2) -> Vector2:
	var center := origin.clamp(bounds.position, bounds.end)
	for offset in _offsets:
		var at := (center + offset).round()
		if not bounds.has_point(at): continue
		var clear_here := true
		for blocked: Rect2 in _space.get(Vector2i((at / CELL).floor()), []):
			if blocked.has_point(at):
				clear_here = false
				break
		if clear_here: return at
	return Vector2.INF

func _color(row: Dictionary) -> Color:
	if row.code in ["spent","empty"]: return Color("#adb6c6")
	match row.kind:
		"arm", "plate", "line", "infrared", "gate", "alarm": return HAZARD
		"access", "reader", "door": return GATE if row.code != "open" else Color("#a9e987")
		"bed", "stool": return Color("#b7baff")
	return FURNITURE

func _symbol(canvas: Node2D, at: Vector2, row: Dictionary, mini: bool) -> void:
	var tint := _color(row)
	var r := _radius
	if mini:
		if tint == HAZARD:
			var diamond := PackedVector2Array([at+Vector2.UP*r,at+Vector2.RIGHT*r,at+Vector2.DOWN*r,at+Vector2.LEFT*r])
			canvas.draw_colored_polygon(diamond, tint)
			canvas.draw_circle(at, 1.8, INK)
		elif row.kind in ["reader","access","door"]:
			canvas.draw_rect(Rect2(at-Vector2(3,4),Vector2(6,8)), INK)
			canvas.draw_rect(Rect2(at-Vector2(3,4),Vector2(6,8)), tint,  false, 1.5)
			if row.code == "locked": canvas.draw_line(at-Vector2(2,0), at+Vector2(2,0), tint, 2)
		else:
			canvas.draw_circle(at, r-0.5, INK)
			canvas.draw_circle(at, r-2.0, tint)
		return
	var tile := Rect2(at-Vector2.ONE*r, Vector2.ONE*r*2)
	canvas.draw_rect(tile, INK)
	canvas.draw_rect(tile, tint, false, 1)
	var mark: String = LETTER.get(row.kind, row.label.left(1))
	canvas.draw_string(FontFace, at+Vector2(-r,5), mark, HORIZONTAL_ALIGNMENT_CENTER, r*2, 14, tint)

func paint(view, entries: Array) -> void:
	if entries.is_empty():
		pinned = ""
		return
	var mini: bool = view.compact
	var canvas: Node2D = view._marks
	var t: Transform2D = view._geometry.transform
	var area := Rect2(Vector2.ZERO, view.size)
	if not mini: area = area.grow_individual(0, -view.BarHeight, 0, -view.BarHeight)
	_radius = 5.0 if mini else 9.0
	var bounds := area.grow(-_radius - 3.0)
	if not bounds.has_area(): return
	if _offsets.is_empty():
		_offsets.append(Vector2.ZERO)
		for ring in range(1, 17 if mini else 11):
			var steps := ring * (10 if mini else 7) + 2
			for i in steps:
				_offsets.append(Vector2.UP.rotated(i * TAU / steps) * (_radius + 1) * ring)
	for occupied: Rect2 in view._occupied: _reserve(occupied)
	var visible := []
	# 先放危险机关，密集区域中的普通家具再寻找不重叠的位置。
	var nearby := []
	var furniture := []
	for row: Dictionary in entries:
		var origin: Vector2 = t * ((row.position - FloorPlan.OFFSET) / FloorPlan.PLAN_SCALE)
		if not area.has_point(origin): continue
		if _color(row) == HAZARD: nearby.append(row)
		else: furniture.append(row)
	nearby.append_array(furniture)
	for row: Dictionary in nearby:
		var origin: Vector2 = t * ((row.position - FloorPlan.OFFSET) / FloorPlan.PLAN_SCALE)
		var at := _place(origin, bounds)
		if not at.is_finite():
			# 极密集时合并说明，避免用远离实际地点的标记误导玩家。
			var neighbor := ""
			var best := INF
			for key: String in spots:
				var d: float = origin.distance_squared_to(spots[key])
				if d < best:
					neighbor = key
					best = d
			if neighbor:
				tips[neighbor] += "\n" + row.tip
				continue
			at = origin.clamp(bounds.position, bounds.end)
		spots[row.id] = at
		tips[row.id] = row.tip
		visible.append(row)
		_reserve(Rect2(at, Vector2.ZERO).grow(_radius))
		var tint := _color(row)
		if row.kind in ["line", "infrared"] and row.path.size() >= 2:
			var a: Vector2 = t * ((row.path[0] - FloorPlan.OFFSET) / FloorPlan.PLAN_SCALE)
			var b: Vector2 = t * ((row.path[1] - FloorPlan.OFFSET) / FloorPlan.PLAN_SCALE)
			canvas.draw_dashed_line(a, b, Color(tint, 0.85), 1.5, 4)
		if origin.distance_to(at) > _radius + 2:
			canvas.draw_line(origin, at, Color(tint, 0.56), 1.0, true)
			canvas.draw_circle(origin, 1.5, tint)
	for row: Dictionary in visible: _symbol(canvas, spots[row.id], row, mini)
	if not tips.has(pinned): pinned = ""
	_space.clear()

func draw_note(canvas: Node2D, area: Rect2) -> void:
	if not tips.has(pinned): return
	var at: Vector2 = spots[pinned]
	var text: String = tips[pinned]
	var lines := PackedStringArray()
	var limit := clampi(floori((area.size.x - 24.0) / 17.0), 1, 28)
	for paragraph in text.split("\n"):
		for start_index in range(0, paragraph.length(), limit):
			lines.append(paragraph.substr(start_index, limit))
	var span := 0.0
	for line in lines: span = maxf(span, FontFace.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	var size := Vector2(minf(span + 24, area.size.x), lines.size()*24+12)
	var start := at - Vector2(size.x * 0.5, size.y + 16)
	if start.y < area.position.y: start.y = at.y + 16
	start = start.clamp(area.position, area.end-size).round()
	canvas.draw_rect(Rect2(start,size), INK)
	canvas.draw_rect(Rect2(start,size), FURNITURE, false, 1)
	for i in lines.size():
		canvas.draw_string(FontFace, start+Vector2(12,24+i*24), lines[i], HORIZONTAL_ALIGNMENT_LEFT, size.x-20, 17, Color.WHITE)
