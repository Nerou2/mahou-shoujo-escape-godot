extends Node2D

const Field = preload("res://factory/playfield.gd")
const Patrol = preload("res://factory/patrol.gd")
const INK = Color("0d1729e3")
const TEXT = Color("f1f6ff")
var room
var stage
var hud
var trial
var mobile = false
var plate = StyleBoxFlat.new()
var marks = []
var occupied = []
var size_px = Vector2(86, 24)
var font_px = 15


func setup(source):
	room = source
	stage = source.stage
	hud = stage.get_node_or_null("Overlay/Location")
	trial = stage.get_node_or_null("Overlay/Location/StruggleTrial")
	mobile = OS.has_feature("mobile")
	if mobile:
		size_px = Vector2(98, 29)
		font_px = 17
	plate.bg_color = INK
	plate.set_corner_radius_all(7)
	z_index = -1
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 15
	hide()


func _shown(control):
	return is_instance_valid(control) and control.is_visible_in_tree()


func _playing():
	if is_instance_valid(room) and room.in_shadow():
		return false
	if not is_instance_valid(room) or not room.me or room.loading or room.typing or get_tree().paused:
		return false
	if not is_instance_valid(stage) or stage != room.stage or not stage.is_inside_tree() or room.states.size() < 2:
		return false
	if not is_instance_valid(stage.player) or stage.player.menu_paused or stage.player.restraint_controls:
		return false
	if not is_instance_valid(room.orig) or room.orig.trying or _shown(room.orig.backdrop):
		return false
	if is_instance_valid(room.leaving) and room.leaving.visible:
		return false
	if is_instance_valid(trial) and _shown(trial.shade):
		return false
	if is_instance_valid(hud) and (hud.event_log.expanded or _shown(hud.detail_window) or _shown(hud.pickup_list)):
		return false
	if room.dungeon:
		var run = room.expedition
		if not is_instance_valid(run) or run.settled or run.returning or run.help.opened:
			return false
		return not stage.coop_at_exit and not _shown(stage.overview) and not _shown(stage.contents_panel)
	if (
		not is_instance_valid(room.panel)
		or not is_instance_valid(room.wheel)
		or not is_instance_valid(room.progress)
	):
		return false
	return is_instance_valid(room.leaving) and not room.busy_ui()


func _reserve(control):
	if not _shown(control) or not control is Control:
		return
	if control is Label and control.text.is_empty():
		return
	occupied.append((control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)).grow(4.))


func _reserve_hud():
	if is_instance_valid(hud):
		for control in [hud.event_log.toggle, hud.event_log.list, hud.door_prompt, hud.nudge_prompt]:
			_reserve(control)
	if room.dungeon:
		for control in [stage.minimap, stage.mission, room.expedition.feed, room.expedition.notice]:
			_reserve(control)
	else:
		for control in [room.notice, room.actionbar, room.chatlog]:
			_reserve(control)
		if is_instance_valid(room.activities):
			_reserve(room.activities.hud)
		if mobile:
			var pad = room.get("mobile")
			if is_instance_valid(pad) and _shown(pad.pad):
				for zone in pad.zones.values():
					var r = Vector2.ONE * (zone[1] + 5.)
					occupied.append(Rect2(zone[0] - r, r * 2.))
	var stick = stage.get("walk_stick")
	if is_instance_valid(stick):
		for contact in stick.contacts.values():
			if contact.moved:
				occupied.append(Rect2(contact.origin - Vector2(92, 92), Vector2(184, 184)))


func _free(center):
	var box = Rect2((center - size_px * .5).round(), size_px)
	for other in occupied:
		if box.intersects(other):
			return false
	occupied.append(box.grow(4.))
	return true


# Project the bearing onto the inset playfield, then pack neighbours along
# that edge. The arrow keeps its true bearing even if its label must move.
func _place(area, origin, direction):
	var border = area.get_center() + area.size * .5 * direction.sign()
	var tx = (border.x - origin.x) / direction.x if absf(direction.x) > .0001 else INF
	var ty = (border.y - origin.y) / direction.y if absf(direction.y) > .0001 else INF
	var hit = (origin + direction * minf(tx, ty)).clamp(area.position, area.end)
	var vertical = tx < ty
	var along = Vector2.DOWN if vertical else Vector2.RIGHT
	var step = along * (size_px + Vector2(5, 5))
	var inward = -direction.sign() * (Vector2.ONE - along) * (size_px + Vector2(6, 6))
	var count = ceili(area.size.dot(along) / step.length()) + 1
	for lane in 2:
		var point = hit + lane * inward
		for i in range(2 * count):
			var shift = ceili(i * .5) * (1 if i % 2 else -1)
			var at = point + step * shift
			if at != at.clamp(area.position, area.end):
				continue
			if _free(at):
				return at
	return Vector2.INF


func _process(_dt):
	if not _playing():
		hide()
		return
	var screen = get_viewport().get_visible_rect().size
	var field = Field.rect(screen)
	# Leave the native portrait, action tray and multiplayer toolbar unobstructed.
	var low = minf(field.end.y, screen.y - 112.)
	if is_instance_valid(hud) and _shown(hud.console.dock):
		low = minf(low, hud.console.dock.get_global_transform_with_canvas().origin.y)
	var top = 124. if mobile else 116.
	if room.dungeon:
		if _shown(room.expedition.feed):
			top = 245.
		elif _shown(room.expedition.notice) and not room.expedition.notice.text.is_empty():
			top = 158.
	else:
		if _shown(room.actionbar) and not room.actionbar.text.is_empty():
			top = 185.
		elif _shown(room.notice) and not room.notice.text.is_empty():
			top = 160.
	var area = Rect2(field.position.x + 7., top, field.size.x - 14., low - top - 8.)
	area = Rect2(area.position + size_px * .5, area.size - size_px)
	if area.size.x < 6. or area.size.y < 6.:
		hide()
		return
	var to_screen = stage.get_global_transform_with_canvas()
	var player = stage.player.position
	var here = to_screen * player
	var origin = here.clamp(area.position + Vector2.ONE, area.end - Vector2.ONE)
	var next = []
	var ids = room.states.keys()
	ids.sort()
	occupied.clear()
	for id in ids:
		if id == room.me or not room.net.profiles.has(id):
			continue
		var state = room.states[id]
		if room.dungeon and state[8]:
			continue
		var actor = room.actors.get(id)
		var world = actor.position if is_instance_valid(actor) else room.position_of(id)
		var there = to_screen * world
		if field.has_point(there):
			continue
		if occupied.is_empty():
			occupied.append(Rect2(here - Vector2(44, 58), Vector2(88, 98)))
			_reserve_hud()
		var direction = (there - here).normalized()
		if direction == Vector2.ZERO:
			continue
		var center = _place(area, origin, direction)
		if center == Vector2.INF:
			continue
		var metres = maxi(1, roundi(player.distance_to(world) / Patrol.UNITS_PER_METRE))
		next.append([center.round(), snappedf(direction.angle(), .01), id, metres, room.player_color(id)])
	visible = not next.is_empty()
	if marks != next:
		marks = next
		queue_redraw()


func _draw():
	for mark in marks:
		var pos = mark[0] - size_px * .5
		var tint = mark[4]
		draw_style_box(plate, Rect2(pos, size_px))
		var pivot = pos + Vector2(13, size_px.y * .5)
		var arrow = PackedVector2Array([Vector2(8, 0), Vector2(-6, -6), Vector2(-3, 0), Vector2(-6, 6)])
		draw_colored_polygon(Transform2D(mark[1], pivot) * arrow, tint)
		var baseline = pos + Vector2(25, roundf((size_px.y + font_px * .7) * .5))
		draw_string(room.font, baseline, "P%d" % mark[2], HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, tint)
		draw_string(
			room.font,
			baseline + Vector2(font_px * 1.45, 0),
			"%dm" % mark[3],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_px - 1,
			TEXT
		)
