@tool
extends StaticBody2D

# World scale: 40 units per metre. A tile is a 1.2 m floor panel.
const CELL := 48
const WALL := 13.0
const START_CELL := Rect2i(3, 3, 4, 3)
const STORAGE := Rect2i(8, 3, 5, 3)
const HALL := Rect2i(3, 6, 10, 2)
const EXIT_LANDING := Rect2i(13, 6, 2, 2)
const ROOMS := [
	["牢房", "C1", START_CELL, preload("res://factory/art/cell_floor.webp")],
	["储物室", "S1", STORAGE, preload("res://factory/art/storage_floor.webp")],
]
const PassageArt := preload("res://factory/art/passage_floor.webp")
const VoidArt := preload("res://factory/art/service_void.webp")
const WallArt := preload("res://factory/art/wall_cap.webp")
const Shadow := preload("res://factory/ground_shadow.gd")
const BORDER := 52
const DIRECTIONS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var cells := {}
var patches: Array[Dictionary] = []
var walls: Array[Rect2] = []
var extent := Rect2i()
var signage_font: Font

func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "PingFang SC"])
	signage_font = font
	_build_debug_layout()
	for room in ROOMS:
		var tiles: Rect2i = room[2]
		patches.append({"area": Rect2(tiles.position * CELL, tiles.size * CELL), "name": room[0]})
	patches.append({"area": Rect2(HALL.position * CELL, HALL.size * CELL), "name": "走廊"})
	patches.append({"area": Rect2(EXIT_LANDING.position * CELL, EXIT_LANDING.size * CELL), "name": "出口"})

func _build_debug_layout() -> void:
	for room in ROOMS:
		_fill(room[2])
	_fill(HALL)
	_fill(EXIT_LANDING)
	_build_walls()
	for room in ROOMS:
		var bounds: Rect2i = room[2]
		var left := Vector2(bounds.position.x, bounds.end.y) * CELL
		var right := Vector2(bounds.end) * CELL
		var middle := left.lerp(right, 0.5)
		_partition(left, right, middle)
	var gate := Vector2(EXIT_LANDING.position * CELL)
	var bottom := gate + Vector2.DOWN * EXIT_LANDING.size.y * CELL
	_partition(gate, bottom, gate.lerp(bottom, 0.5))
	queue_redraw()

func _fill(area: Rect2i) -> void:
	extent = extent.merge(area) if extent.has_area() else area
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			cells[Vector2i(x, y)] = true

func view_bounds() -> Rect2i:
	return Rect2i(extent.position * CELL, extent.size * CELL).grow(BORDER)

func location_at(pos: Vector2) -> String:
	var tile := Vector2i((pos / CELL).floor())
	for room in ROOMS:
		var bounds: Rect2i = room[2]
		if bounds.has_point(tile):
			return room[0]
	return "出口" if EXIT_LANDING.has_point(tile) else "走廊"

func room_side(door: Node2D) -> int:
	return 1 if location_at(door.to_global(Vector2(0, 12))) == door.get_meta(&"room") else -1

func _partition(start: Vector2, end: Vector2, center: Vector2) -> void:
	var jamb := start.direction_to(end) * CELL * 0.5
	_wall_between(start, center - jamb)
	_wall_between(center + jamb, end)

func _build_walls() -> void:
	# Start one rectangle at the first exposed edge of each continuous run.
	for cell: Vector2i in cells:
		for normal: Vector2i in DIRECTIONS:
			if cells.has(cell + normal):
				continue
			var along := Vector2i.RIGHT if normal.y else Vector2i.DOWN
			var previous := cell - along
			if cells.has(previous) and not cells.has(previous + normal):
				continue
			var length := 1
			while cells.has(cell + length * along) and not cells.has(cell + length * along + normal):
				length += 1
			var start := Vector2(cell) * CELL
			if normal == Vector2i.RIGHT or normal == Vector2i.DOWN:
				start += Vector2(normal) * CELL
			var end := start + Vector2(along) * length * CELL
			_wall_between(start, end)

func _wall_between(start: Vector2, end: Vector2) -> void:
	var rect := Rect2(start, end - start).grow(WALL * 0.5)
	walls.append(rect)
	if not Engine.is_editor_hint():
		var shape := RectangleShape2D.new()
		shape.size = rect.size
		var wall := CollisionShape2D.new()
		wall.position = rect.get_center()
		wall.shape = shape
		add_child(wall)

func _draw() -> void:
	if cells.is_empty():
		return
	draw_texture_rect(VoidArt, Rect2(view_bounds()).grow(8.0), false, Color("#8b91ab"))
	for room in ROOMS:
		var area := Rect2(Rect2i(room[2].position * CELL, room[2].size * CELL))
		draw_rect(area, Color("#242737"))
		draw_texture_rect(room[3], area.grow(-WALL * 0.5 + 0.7), false)
	var passage := HALL.merge(EXIT_LANDING)
	draw_texture_rect(PassageArt, Rect2(passage.position * CELL, passage.size * CELL), false)
	for room in ROOMS:
		_draw_threshold(room[2], room[1])
	var exit_mark := Vector2(EXIT_LANDING.position * CELL) + Vector2(-31, 32)
	draw_string(signage_font, exit_mark, tr("出口"), HORIZONTAL_ALIGNMENT_LEFT, -1, 5, Color("#ffe2a2b0"),
			TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, 8.0)
	for wall in walls:
		Shadow.paint(self, wall, 1.0)
	for wall in walls:
		_draw_wall(wall)

func _draw_wall(wall: Rect2) -> void:
	var vertical := wall.size.y > wall.size.x
	var span := maxf(wall.size.x, wall.size.y)
	var width := minf(wall.size.x, wall.size.y)
	var count := maxi(1, roundi(span / 72.0))
	var length := span / count
	var origin := wall.position + Vector2(width, 0) if vertical else wall.position
	draw_set_transform(origin, PI * 0.5 if vertical else 0.0)
	for i in count:
		draw_texture_rect(WallArt, Rect2(i * length, 0, length, width), false)
	draw_set_transform(Vector2.ZERO)

func _draw_threshold(room: Rect2i, number: String) -> void:
	var start := Vector2(room.position.x + room.size.x * 0.5 - 0.5, room.end.y) * CELL
	draw_rect(Rect2(start - Vector2(0, WALL * 0.5), Vector2(CELL, WALL)), Color("#64777e"))
	if room != STORAGE:
		draw_rect(Rect2(start - Vector2(0, 3), Vector2(CELL, 6)), Color("#242a36"))
		for y in [-2.0, 1.2]:
			draw_line(start + Vector2(0,y), start + Vector2(CELL,y), Color("#a1acb3"), 0.55)
	draw_string(ThemeDB.fallback_font, start + Vector2(CELL - 11, 10), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 4, Color("#ffe0a8b0"),
			TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, 8.0)
