extends RefCounted
# Use the existing, interpolated avatar for the view. The real character,
# inventory and all outgoing position snapshots stay at the exit.
const Field = preload("res://factory/playfield.gd")
var team
var room
var stage
var current = 0
var enabled = false
var grades = {}
var last_grade = -1
var old_smoothing = false
var old_offset = Vector2.ZERO
var controls
var toggle
var prev
var next
var title
var blocker
var suspended = []


class ObserverMap:
	extends "res://factory/explored_map.gd"

	# Reuse the live shared texture and scanlines, but never mark new pixels
	# from the observer's own screen size or interpolated camera position.
	func _init(source):
		bounds = source.bounds
		explored_bounds = source.explored_bounds
		image = source.image
		texture = source.texture
		_rows = source._rows
		_world_to_pixel = source._world_to_pixel

	func remember(_poly: PackedVector2Array) -> void:
		pass


func setup(source):
	team = source
	room = source.room
	stage = source.stage
	blocker = Control.new()
	room.layer.add_child(blocker)
	room.layer.move_child(blocker, 0)
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.hide()
	controls = Control.new()
	team.toolbar.add_child(controls)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.hide()
	toggle = team._btn(controls, 76, 0, 118, "观战", _toggle, true)
	prev = team._btn(controls, 301, 0, 86, "上一位", cycle.bind(-1))
	next = team._btn(controls, 393, 0, 86, "下一位", cycle.bind(1))
	title = room.widget(controls, Label.new(), 490, 0, 275, 43, "", 17, "9ee8dc")
	title.clip_text = true


# Blindfold grades are not part of the regular position packet. Only send
# them when they change, plus the current values for a newly joined peer.
func sync_grade():
	var level = team.player.body.blindfold_level
	if last_grade == level:
		return
	last_grade = level
	grades[room.me] = level
	if room.host:
		team._all(["d28lens", room.me, level])
	else:
		room.send(1, ["d28lens", room.me, level])


func receive(id, msg):
	if msg.size() != 3 or not msg[1] is int or not msg[2] is int or msg[2] not in range(6):
		return
	var who = msg[1]
	if who not in range(1, 17) or (room.host and id != who):
		return
	if grades.get(who, -1) == msg[2]:
		return
	grades[who] = msg[2]
	if room.host:
		team._all(msg)


func joined(id):
	for who in grades:
		room.send(id, ["d28lens", who, grades[who]])


func _valid(id):
	return (
		id != room.me and room.states.has(id) and not room.states[id][8] and is_instance_valid(room.actors.get(id))
	)


func _choices():
	var ids = []
	for id in room.states:
		if _valid(id):
			ids.append(id)
	ids.sort()
	return ids


func begin():
	old_offset = stage.camera.offset
	old_smoothing = stage.camera.position_smoothing_enabled
	var focus = stage.get_viewport().gui_get_focus_owner()
	if focus:
		focus.release_focus()
	stage.get_node("RoomSight").memory = ObserverMap.new(team.exploration.memory)
	blocker.show()
	controls.show()
	team.helper_button.hide()
	team.tether_button.hide()
	team.field_button.hide()
	team.summary.hide()
	# Disable native inventory and action shortcuts, leaving team chat and
	# spectator buttons on the separate multiplayer layer fully interactive.
	for node in [stage] + stage.find_children("*", "", true, false):
		if node == team or team.is_ancestor_of(node):
			continue
		if (
			node.is_processing_input()
			or node.is_processing_unhandled_input()
			or node.is_processing_unhandled_key_input()
		):
			suspended.append(
				[
					node,
					node.is_processing_input(),
					node.is_processing_unhandled_input(),
					node.is_processing_unhandled_key_input()
				]
			)
			node.set_process_input(false)
			node.set_process_unhandled_input(false)
			node.set_process_unhandled_key_input(false)
	enabled = true
	cycle(1)


func _toggle():
	if enabled:
		enabled = false
		_select(0)
	else:
		enabled = true
		cycle(1)


func cycle(step):
	if not stage.coop_at_exit or team.settled or room.typing or room.leaving.visible:
		return
	var ids = _choices()
	if not ids:
		_select(0)
		return
	enabled = true
	var i = ids.find(current)
	_select(ids[posmod(i + step, ids.size())] if i >= 0 else ids[0])


func _select(id):
	current = id
	room.viewer.follow(id)
	var eye = room.actors[id] if id else team.player
	stage.get_node("RoomSight").actor = eye
	stage.get_node("Sight").actor = eye
	var camera = stage.camera
	camera.position_smoothing_enabled = false if id else old_smoothing
	camera.offset = Vector2.ZERO if id else old_offset
	_follow(eye)
	camera.reset_smoothing()
	camera.force_update_scroll()
	refresh()


func _follow(eye):
	var camera = stage.camera
	var bias = Field.camera_bias(stage.get_viewport_rect().size, camera.zoom)
	camera.global_position = eye.global_position + bias
	if current:
		eye.body.blindfold_level = grades.get(current, 1 if "eyes" in room.states[current][4] else 0)
	camera.force_update_scroll()


func update():
	if not stage.coop_at_exit or not enabled:
		return
	if _valid(current):
		_follow(room.actors[current])
		room.viewer.follow(current)
	else:
		var ids = _choices()
		if ids or current:
			_select(ids.front() if ids else 0)


func refresh():
	var ids = _choices()
	stage.get_node("RoomSight").memory.explored_bounds = team.exploration.memory.explored_bounds
	toggle.text = "回到出口" if current else "观战队友"
	toggle.disabled = ids.is_empty()
	prev.disabled = ids.size() < 2
	next.disabled = ids.size() < 2
	if _valid(current):
		var s = room.states[current]
		title.text = "观战  %s  ·  体力 %d%%" % [room.nickname(current).left(7), roundi(s[6] * 100. / s[7])]
	else:
		title.text = "已撤离  ·  等待队友 %d 人" % ids.size()


func finish():
	if not controls.visible:
		return
	enabled = false
	_select(0)
	stage.get_node("RoomSight").memory = team.exploration.memory
	controls.hide()
	blocker.hide()
	for row in suspended:
		if is_instance_valid(row[0]):
			row[0].set_process_input(row[1])
			row[0].set_process_unhandled_input(row[2])
			row[0].set_process_unhandled_key_input(row[3])
	suspended.clear()
