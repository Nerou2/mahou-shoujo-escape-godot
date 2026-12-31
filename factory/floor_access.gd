extends RefCounted

# Temporary map for placement. Doors can open, so only permanent solids cut paths.
const STEP := 4.0
const OPEN := 255
const REACHED := 1
var blocked: Array[Rect2]
var _origin: Vector2
var _width: int
var _cells: PackedByteArray

func _init(floor_node, solids: Array[Rect2], start: Vector2, radius: float) -> void:
	blocked = solids
	var bounds: Rect2i = floor_node.view_bounds()
	_origin = bounds.position
	_width = ceili(bounds.size.x / STEP)
	var mask := Image.create(_width, ceili(bounds.size.y / STEP), false, Image.FORMAT_L8)
	for patch in floor_node.patches:
		mask.fill_rect(_region(patch.area), Color.WHITE)
	for rect in solids:
		mask.fill_rect(_region(rect.grow(ceilf(radius))), Color.BLACK)
	_cells = mask.get_data()
	_fill(_index(start))

func _region(area: Rect2) -> Rect2i:
	var first := Vector2i(((area.position - _origin) / STEP).ceil())
	var last := Vector2i(((area.end - _origin) / STEP).floor())
	return Rect2i(first, last - first + Vector2i.ONE)

func _index(point: Vector2) -> int:
	var cell := Vector2i(((point - _origin) / STEP).round())
	return cell.x + cell.y * _width

func contains(point: Vector2) -> bool:
	return _cells[_index(point)] == REACHED

# Cover the entire footprint with cells connected to the starting room.
func covers(area: Rect2) -> bool:
	var first := Vector2i(((area.position - _origin) / STEP).floor())
	var last := Vector2i(((area.end - _origin) / STEP).ceil())
	if first.x < 0 or first.y < 0 or last.x >= _width or last.y * _width >= _cells.size(): return false
	for y in range(first.y,last.y + 1):
		var row := y * _width
		for x in range(first.x,last.x + 1):
			if _cells[row + x] != REACHED: return false
	return true

# Exclusions added after the flood reserve interactions without blocking movement.
func free_points(area: Rect2, spacing: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var nearby: Array[Rect2] = []
	for rect in blocked:
		if area.intersects(rect, true): nearby.append(rect)
	var first := Vector2i((area.position / spacing).ceil())
	var last := Vector2i((area.end / spacing).floor())
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var point := Vector2(x,y) * spacing
			if contains(point) and not nearby.any(func(rect: Rect2): return rect.has_point(point)):
				points.append(point)
	return points

func _fill(start: int) -> void:
	# Flood entire runs. The empty border in view_bounds terminates each scanline.
	var stack := PackedInt32Array([start])
	while not stack.is_empty():
		var at := stack[-1]
		stack.resize(stack.size() - 1)
		if _cells[at] != OPEN: continue
		var first := at
		while _cells[first - 1] == OPEN: first -= 1
		var end := _cells.find(0, at)
		# Only rows with overlapping open runs connect, never diagonal corners.
		for i in range(first, end):
			_cells[i] = REACHED
			if _cells[i - _width] == OPEN and (i == first or _cells[i - _width - 1] != OPEN):
				stack.append(i - _width)
			if _cells[i + _width] == OPEN and (i == first or _cells[i + _width - 1] != OPEN):
				stack.append(i + _width)
