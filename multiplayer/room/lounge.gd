extends "res://factory/floor.gd"
var art_bounds = Rect2(120, 120, 768, 864)
var furniture = []
var factor = 1.
var original_walls = []
var original_areas = []
var original_bounds
var shapes = []
var station_rooms = ["书房", "厨房"]
var station_names = ["书房书桌", "厨房料理台"]
var meeting_room = "过厅"
var entry_points = []


func spawn_at(id):
	if id > 8:
		var base = spawn_at(id - 8)
		for step in 8:
			var candidate = base + Vector2.from_angle(step * PI / 4.) * 18. * factor
			if not walls.any(func(box): return box.grow(7.).has_point(candidate)):
				return candidate
		return base
	if entry_points.size() >= id:
		var p = entry_points[id - 1]
		return Vector2(p[0], p[1]) * factor
	return Vector2(310 + ((id - 1) % 4) * 40, 464 + floor((id - 1) / 4.) * 48) * factor


var surfaces = []
var partitions = []
var trim = preload("res://pixel_top/wall.png")
var background = preload("res://factory/art/service_void.webp")


func location_at(pos: Vector2) -> String:
	for patch in patches:
		if patch.area.has_point(pos):
			return patch.name
	return "过厅" if entry_points.is_empty() else "通道"


func furnish(level = 0):
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://multiplayer/room/houses.json"))
	if level > 0:
		data = data.plans[level - 1]
		entry_points = data.spawns
		station_rooms = data.stations
		station_names = data.places
		meeting_room = data.meeting
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for c in get_children():
		c.free()
	cells.clear()
	patches.clear()
	walls.clear()
	var bounds = Rect2()
	for row in data.rooms:
		var area_ = Rect2(row[0], row[1], row[2], row[3])
		bounds = bounds.merge(area_) if bounds.has_area() else area_
		original_areas.append(area_)
		patches.append({"name": row[4], "area": area_})
		surfaces.append([area_, load("res://pixel_top/finishes/" + row[5] + ".png")])
		for x in range(floori(area_.position.x / 48.), ceili(area_.end.x / 48.)):
			for y in range(floori(area_.position.y / 48.), ceili(area_.end.y / 48.)):
				cells[Vector2i(x, y)] = true
	var first = Vector2i((bounds.position / 48.).floor())
	extent = Rect2i(first, Vector2i((bounds.end / 48.).ceil()) - first)
	for row in data.walls + data.objects:
		var rect = Rect2(row[0], row[1], row[2], row[3])
		bounds = bounds.merge(rect)
		walls.append(rect)
		var c = CollisionShape2D.new()
		c.shape = RectangleShape2D.new()
		c.shape.size = rect.size
		c.position = rect.get_center()
		add_child(c)
		shapes.append(c)
		if row.size() > 4:
			var tex_name = row[5]
			var path = (
				"res://pixel_top/"
				+ (tex_name.substr(1) if tex_name.begins_with("!") else "furniture/" + tex_name)
				+ ".png"
			)
			furniture.append(
				{
					"room": location_at(rect.get_center()),
					"key": row[4],
					"rect": rect,
					"sprite": load(path),
					"turn": int(row[6])
				}
			)
		else:
			partitions.append(rect)
	if level > 0:
		art_bounds = bounds.grow(18.)
	original_bounds = art_bounds
	original_walls = walls.duplicate()
	queue_redraw()


func _resize(box: Rect2) -> Rect2:
	return Rect2(box.position * factor, box.size * factor)


# Always transform from the reference floor, including on repeated rematches.
func set_factor(room, value):
	if factor == value:
		return
	factor = value
	art_bounds = _resize(original_bounds)
	for i in original_areas.size():
		patches[i].area = _resize(original_areas[i])
	for i in original_walls.size():
		walls[i] = _resize(original_walls[i])
		shapes[i].position = walls[i].get_center()
		shapes[i].shape.size = walls[i].size
	room.walls.assign(walls)
	var bounds = art_bounds.grow(44.)
	var camera = room.stage.camera
	camera.limit_left = floori(bounds.position.x)
	camera.limit_top = floori(bounds.position.y)
	camera.limit_right = ceili(bounds.end.x)
	camera.limit_bottom = ceili(bounds.end.y)
	room.movement.clear()
	queue_redraw()


func paint_house(target, shift, k, small):
	k *= factor
	target.draw_set_transform(shift, 0, Vector2.ONE * k)
	var bg = original_bounds if small else original_bounds.grow(540.)
	target.draw_texture_rect_region(background, bg, Rect2(Vector2.ZERO, bg.size * 3.), Color.WHITE, false, false)
	for cell in surfaces:
		target.draw_texture_rect_region(
			cell[1], cell[0], Rect2(Vector2.ZERO, cell[0].size * 2.), Color.WHITE, false, false
		)
	for rect in partitions:
		var vert = rect.size.x < rect.size.y
		var dims = Vector2(rect.size.y, rect.size.x) if vert else rect.size
		target.draw_set_transform(shift + k * rect.get_center(), PI / 2 if vert else 0., Vector2.ONE * k)
		target.draw_texture_rect_region(
			trim,
			Rect2(-dims * .5, dims),
			Rect2(Vector2.ZERO, Vector2(dims.x * 40. / dims.y, 40)),
			Color.WHITE,
			false,
			false
		)
	for item in furniture:
		var dims = item.rect.size
		if item.turn % 2:
			dims = Vector2(dims.y, dims.x)
		target.draw_set_transform(shift + k * item.rect.get_center(), item.turn * PI / 2., Vector2.ONE * k)
		target.draw_texture_rect(item.sprite, Rect2(-dims * .5, dims), false)
	target.draw_set_transform(Vector2.ZERO)


func _draw():
	if surfaces:
		paint_house(self, Vector2.ZERO, 1., false)
