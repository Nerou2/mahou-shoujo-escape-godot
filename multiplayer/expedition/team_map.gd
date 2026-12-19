extends Node2D

# One passive drawing layer for the native map views and the lounge atlas.
# Positions come from the same snapshots that move the other actors.
const INK = Color("101928")
const OFFSET_DIRS = [
	Vector2.UP,
	Vector2.DOWN,
	Vector2.RIGHT,
	Vector2.LEFT,
	Vector2(1, -1),
	Vector2(-1, -1),
	Vector2(1, 1),
	Vector2(-1, 1)
]
var room
var view
var atlas
var mini = false
var tracked = []
var last_frame = Transform2D.IDENTITY
var last_size = Vector2.ZERO
var next_poll = 0
var plate = StyleBoxFlat.new()
var used = []
var avoid = []
var area = Rect2()
var corner = Rect2()


func attach(source, panel, house = null):
	room = source
	view = panel
	atlas = house
	mini = not atlas and view.compact
	process_mode = Node.PROCESS_MODE_ALWAYS
	plate.bg_color = Color("101928ed")
	plate.set_corner_radius_all(5)
	var target = panel if atlas else view._marks
	target.add_child(self)
	visibility_changed.connect(_wake)
	_wake()


func _wake():
	next_poll = 0
	if is_visible_in_tree():
		queue_redraw()


func _projection():
	if atlas:
		return Transform2D(0., Vector2.ONE * atlas.ratio, 0., -atlas.origin * atlas.ratio)
	return view._geometry.transform


func _project(world, frame):
	if atlas:
		return frame * world
	return frame * view._to_plan(Rect2(world, Vector2.ZERO)).position


func _process(_delta):
	if not is_visible_in_tree() or room.loading or not room.me or not is_instance_valid(room.stage):
		return
	var frame = _projection()
	var moved = frame != last_frame or view.size != last_size
	if moved:
		last_frame = frame
		last_size = view.size
		queue_redraw()
	var now = Time.get_ticks_msec()
	if now < next_poll:
		return
	next_poll = now + 80
	var current = []
	var ids = room.states.keys()
	ids.sort()
	for id in ids:
		if id == room.me or not room.net.profiles.has(id):
			continue
		if room.in_shadow() and (not atlas or not room.shadow.visible_on_map(id)):
			continue
		var world = room.position_of(id)
		var evacuated = not atlas and room.states[id][8]
		var shown = room.shadow.disguise.display(id) if room.in_shadow() else id
		current.append([id, world, room.nickname(shown), room.player_color(shown), evacuated])
	if current != tracked:
		tracked = current
		queue_redraw()


func _free(box, boxes):
	for other in boxes:
		if box.intersects(other):
			return false
	return true


func _pin_spot(point, space, rad):
	var anchor = point.clamp(space.position, space.end)
	var pad = Vector2.ONE * rad
	var keep_names = atlas and room.in_shadow()
	var fallback = null
	for step in range(5):
		if step > 1 and fallback != null:
			return fallback
		for axis in OFFSET_DIRS if step else [Vector2.ZERO]:
			var at = anchor + axis * (rad * 2. + 1.) * step
			if not space.has_point(at):
				continue
			var box = Rect2(at - pad, pad * 2.)
			if not _free(box, used):
				continue
			if not keep_names or _free(box, avoid):
				return at
			if fallback == null:
				fallback = at
	return anchor if fallback == null else fallback


func _caption(at, words, tint, fs):
	var width = ceilf(room.font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) + 12.
	var dims = Vector2(minf(width, area.size.x), fs + 8.)
	var half = dims * .5
	var fallback = Rect2()
	var best = Rect2()
	for depth in range(5):
		for axis in OFFSET_DIRS:
			var shift = half + Vector2.ONE * 12.
			if axis.y:
				shift.y += depth * (dims.y + 3.)
			else:
				shift.x += depth * (dims.x + 3.)
			var start = (at + axis * shift - half).round().clamp(area.position, area.end - dims)
			var box = Rect2(start, dims)
			if not _free(box.grow(2.), used):
				continue
			if not fallback.has_area():
				fallback = box
			if not _free(box.grow(2.), avoid):
				continue
			best = box
			break
		if best.has_area():
			break
	if not best.has_area():
		best = fallback
	if not best.has_area():
		return
	used.append(best)
	var tip = at.clamp(best.position, best.end)
	if tip.distance_to(at) > 15.:
		draw_line(at, tip, INK, 3., true)
		draw_line(at, tip, tint, 1.25, true)
	draw_style_box(plate, best)
	draw_string(
		room.font,
		best.position + Vector2(0, dims.y * .5 + fs * .35),
		words,
		HORIZONTAL_ALIGNMENT_CENTER,
		dims.x,
		fs,
		tint
	)


func _mark(at, tint, bearing, evacuated):
	var r = 4. if mini else 6.
	if not bearing.is_zero_approx():
		var side = bearing.orthogonal() * r
		var arrow = PackedVector2Array(
			[at + bearing * (r + 2.), at - bearing * r + side, at - bearing * r * .42, at - bearing * r - side]
		)
		draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), INK, 3.4, true)
		draw_colored_polygon(arrow, tint)
	else:
		draw_circle(at, r + 2., INK, true, -1., true)
		draw_circle(at, r, tint, true, -1., true)
		if evacuated:
			draw_circle(at, r - 2., INK, true, -1., true)


func _draw():
	if room.loading or not room.me or tracked.is_empty() or not is_instance_valid(room.stage):
		return
	if room.in_shadow() and (not atlas or not room.shadow.global_view()):
		return
	var frame = _projection()
	var outer = Rect2(Vector2.ZERO, view.size)
	if not atlas and not mini:
		outer = outer.grow_individual(0, -view.BarHeight, 0, -view.BarHeight)
	area = outer.grow(-3.)
	if area.size.x < 42 or area.size.y < 42:
		return
	var radius = 6. if mini else 9.
	var limits = area.grow(-radius)
	var own = _project(room.stage.player.position, frame)
	used.clear()
	avoid.clear()
	used.append(Rect2(own, Vector2.ZERO).grow(10. if atlas else (11. if mini else 28.)))
	if mini:
		corner = Rect2(view.size - Vector2(29, 27), Vector2(29, 27))
		used.append(corner)
	elif atlas:
		for pair in atlas.names:
			if pair[0].visible:
				avoid.append(pair[0].get_rect())
	else:
		for box in view._occupied:
			if box.size.x >= 18. and box.size.y >= 12.:
				avoid.append(box)
	var pins = []
	for item in tracked:
		if not room.states.has(item[0]):
			continue
		if room.in_shadow() and not room.shadow.visible_on_map(item[0]):
			continue
		var point = _project(item[1], frame)
		var heading = Vector2.ZERO
		var words = item[2]
		if item[4]:
			words += " · 已撤离"
		if not atlas and (not limits.has_point(point) or (mini and corner.has_point(point))):
			heading = outer.get_center().direction_to(point)
			point = view._bearing_point(outer, heading)
			if not mini and not item[4]:
				var place = room.stage.get_node("Floor").location_at(item[1])
				if place != "":
					words += " · " + str(place)
		var at = _pin_spot(point, limits, radius)
		used.append(Rect2(at, Vector2.ZERO).grow(radius))
		if heading.is_zero_approx() and at.distance_to(point) > 3.:
			draw_line(point, at, Color(INK, .8), 2.6, true)
			draw_line(point, at, item[3], 1., true)
			draw_circle(point, 2., item[3])
		pins.append([at, item[3], heading, item[4], words])
	if not mini:
		for pin in pins:
			_caption(pin[0], pin[4], pin[1], 15 if atlas else 17)
	for pin in pins:
		_mark(pin[0], pin[1], pin[2], pin[3])
