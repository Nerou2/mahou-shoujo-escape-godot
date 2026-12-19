extends Node

const TeamMap = preload("res://multiplayer/expedition/team_map.gd")
const Field = preload("res://factory/playfield.gd")
var room
var floor_plan
var opened = false
var entry
var card
var pic
var title
var location
var close_button
var dot
var names = []
var screen = Vector2.ZERO
var council_cover
var council_timer
var objective
var shown = ""
var ratio = 1.
var origin = Vector2.ZERO


func setup(source):
	room = source
	floor_plan = room.stage.get_node("Floor")
	process_mode = Node.PROCESS_MODE_ALWAYS
	entry = room.button(room.layer, 729, 68, 105, 36, "大宅地图", toggle)
	room.paint_button(entry, false)
	entry.add_theme_font_size_override("font_size", 17)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _style(bg, line, radius):
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(bg)
	sb.border_color = Color(line)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	return sb


func _build():
	card = Panel.new()
	room.layer.add_child(card)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", _style("121d30fa", "c49d69", 9))
	title = room.widget(card, Label.new(), 15, 4, 116, 38, room.LEVELS[room.net.rules[3]], 20, "f4d39d")
	location = room.widget(card, Label.new(), 127, 4, 178, 38, "", 16, "88ead4")
	location.clip_text = true
	close_button = room.button(card, 0, 7, 58, 32, "关闭", close_view)
	room.paint_button(close_button, false)
	close_button.add_theme_font_size_override("font_size", 16)
	pic = Control.new()
	pic.draw.connect(draw_house)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(pic)
	var labels = {}
	for patch in floor_plan.patches:
		if not labels.has(patch.name) or labels[patch.name].area.get_area() < patch.area.get_area():
			labels[patch.name] = patch
	for patch in labels.values():
		var label = room.widget(pic, Label.new(), 0, 0, 1, 1, str(patch.name), 16, "fff8e9")
		label.add_theme_constant_override("outline_size", 0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_stylebox_override("normal", _style("101b2add", "8691a5ab", 5))
		names.append([label, patch])
	dot = Panel.new()
	pic.add_child(dot)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb = _style("57edd2", "0c293a", 12)
	sb.set_border_width_all(2)
	sb.shadow_color = Color("faffffd9")
	sb.shadow_size = 2
	dot.add_theme_stylebox_override("panel", sb)
	dot.size = Vector2(13, 13)
	TeamMap.new().attach(room, pic, self)


func _layout():
	if not is_instance_valid(entry):
		return
	screen = get_viewport().get_visible_rect().size
	var field: Rect2 = Field.rect(screen)
	if not is_instance_valid(room.quick_menu):
		entry.position = Vector2(729, 68)
	if not is_instance_valid(card):
		return
	var council = is_instance_valid(council_cover) and council_cover.visible
	if council:
		council_timer.position = Vector2(0., 12.)
		council_timer.size = Vector2(screen.x, 46.)
		field = Rect2(0., 0., screen.x, screen.y)
	var box = field.grow(-8)
	var top = maxf(box.position.y, 113 if field.end.x >= 838 else 150)
	box = Rect2(box.position.x, top, box.size.x, maxf(100., minf(screen.y - 118., box.end.y) - top))
	if council:
		box = Rect2(18., 65., screen.x - 36., screen.y - 88.)
	var bounds: Rect2 = floor_plan.art_bounds
	var sz = bounds.size
	var k = clampf(minf(box.size.y / 540., box.size.x / 470.), .5, 1.)
	var max_size = box.size / k - Vector2(24, 58)
	ratio = minf(1., minf(max_size.x / sz.x, max_size.y / sz.y))
	origin = bounds.position
	card.scale = Vector2.ONE * k
	pic.size = sz * ratio
	pic.queue_redraw()
	pic.position = Vector2(12, 46)
	card.size = pic.size + Vector2(24, 58)
	card.position = (box.get_center() - card.size * k * .5).round()
	close_button.text = "返回会议" if council else "关闭"
	close_button.size.x = 107. if council else 58.
	close_button.position.x = card.size.x - close_button.size.x - 12.
	location.size.x = maxf(45., card.size.x - close_button.size.x - 146.)
	for pair in names:
		var l = pair[0]
		var area: Rect2 = pair[1].area
		var fs = clampi(int(ratio * 26.), 13, 19)
		l.add_theme_font_size_override("font_size", fs)
		l.size = Vector2(l.text.length() * fs + 16, fs + 10)
		l.position = ((area.get_center() - origin) * ratio - l.size * .5).round()
	shown = ""


func _meeting_view():
	return room.in_shadow() and room.shadow.data.get("phase", "") in ["talk", "vote"]


func _present_council():
	var layer = room.shadow.ui.menu_layer
	if not is_instance_valid(council_cover):
		council_cover = ColorRect.new()
		layer.add_child(council_cover)
		council_cover.color = Color("091222ee")
		council_cover.mouse_filter = Control.MOUSE_FILTER_STOP
		council_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		council_timer = room.widget(council_cover, Label.new(), 0, 0, 1, 1, "", 22, "f2d59a")
		council_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		objective = room.widget(pic, Label.new(), 0, 0, 64, 26, "任务", 16, "141a28")
		objective.add_theme_stylebox_override("normal", _style("ffda8d", "ffeca6", 7))
		objective.add_theme_constant_override("outline_size", 0)
		objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	council_cover.move_to_front()
	council_cover.show()
	card.reparent(council_cover, false)


func toggle():
	if opened:
		close_view()
		return
	if not is_instance_valid(floor_plan) or floor_plan.surfaces.is_empty():
		room.message("地图尚未加载")
		return
	if room.typing or room.leaving.visible or room.orig.trying or get_tree().paused:
		return
	if is_instance_valid(room.viewer) and room.viewer.opened:
		room.viewer.close_view()
	room.holding = 0
	room.panel.hide()
	room.wheel.hide()
	if not is_instance_valid(card):
		_build()
	title.text = "全局地图" if room.in_shadow() and room.shadow.global_view() else room.LEVELS[room.net.rules[3]]
	if _meeting_view():
		_present_council()
	card.show()
	opened = true
	_layout()
	_refresh()


func contains_point(point):
	return opened and is_instance_valid(card) and card.get_global_rect().has_point(point)


func close_view():
	opened = false
	if is_instance_valid(card):
		card.hide()
	if is_instance_valid(council_cover) and council_cover.visible:
		council_cover.hide()
		if is_instance_valid(objective):
			objective.hide()
		if is_instance_valid(card) and is_instance_valid(room.layer):
			card.reparent(room.layer, false)


func _process(_delta):
	if not is_instance_valid(entry) or not room.me or not is_instance_valid(room.stage):
		return
	if room.in_shadow():
		entry.hide()
		if not opened:
			return
		if not room.shadow.map_allowed() or room.leaving.visible:
			close_view()
		else:
			_refresh()
		return
	entry.visible = room.hud_allowed and not room.typing and not room.progress.visible and not room.leaving.visible
	if not opened:
		return
	if not entry.visible or get_tree().paused or room.orig.trying or room.panel.visible or room.wheel.visible:
		close_view()
		return
	_refresh()


func _refresh():
	if _meeting_view() and is_instance_valid(council_timer):
		var game = room.shadow
		var jobs = game.data.jobs
		council_timer.text = (
			("会议讨论" if game.data.phase == "talk" else "投票") + "   ·   %d 秒" % game.remaining("left")
		)
		objective.visible = not jobs.is_empty() and jobs[0] >= 0 and jobs[0] < game.map.points.size()
		if objective.visible:
			var where = (game.map.points[jobs[0]] - origin) * ratio
			objective.position = (
				(where - Vector2(objective.size.x * .5, 43.)).clamp(Vector2.ZERO, pic.size - objective.size).round()
			)
	var pos = room.stage.player.position
	var here = floor_plan.location_at(pos)
	var center = (pos - origin) * ratio
	dot.position = (center - dot.size * .5).round()
	if shown != here:
		shown = here
		location.text = "当前位置  " + str(here)
		var occupied = []
		var targets = floor_plan.station_rooms + [floor_plan.meeting_room]
		for priority in [2, 1, 0]:
			for pair in names:
				var candidate = pair[0]
				if (2 if candidate.text == here else (1 if candidate.text in targets else 0)) != priority:
					continue
				var pos_ = ((pair[1].area.get_center() - origin) * ratio - candidate.size * .5).round()
				var box_ = Rect2(pos_, candidate.size).grow(2.)
				candidate.visible = priority == 2 or not occupied.any(func(other): return box_.intersects(other))
				if candidate.visible:
					occupied.append(box_)
		for pair in names:
			var l = pair[0]
			var selected = l.text == here
			l.add_theme_color_override("font_color", Color("152431" if selected else "fff8e9"))
			l.add_theme_stylebox_override(
				"normal", _style("f6d598", "fff3c5", 5) if selected else _style("101b2add", "8691a5ab", 5)
			)
	for pair in names:
		var l = pair[0]
		var area: Rect2 = pair[1].area
		var mid = (area.get_center() - origin) * ratio
		var p = (mid - l.size * .5).round()
		if Rect2(p, l.size).grow(10).has_point(center):
			p.y += (-1 if center.y >= mid.y else 1) * (l.size.y * .5 + 11)
		l.position = p


func draw_house():
	if is_instance_valid(floor_plan):
		floor_plan.paint_house(pic, -origin * ratio, ratio, true)
