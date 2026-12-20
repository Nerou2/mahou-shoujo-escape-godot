extends Node

# Optional touch layer. The desktop build does not instantiate this node.
const Field = preload("res://factory/playfield.gd")
const BATTLE = {"punch": KEY_J, "kick": KEY_K, "sense": KEY_1, "bolt": KEY_2}
enum { OFF, PLAY, PROGRESS, SHADOW }
var room
var player
var trial
var pad
var combat = {}
var fingers = {}
var bar_contacts = {}
var walk
var walk_area = Rect2()
var origin = Vector2.ZERO
var dragged = false
var zones = {}
var state = OFF
var screen = Vector2.ZERO
var u = 1.
var mouse_blocked = false
var last_ring = -1


func setup(source):
	room = source
	player = room.stage.player
	walk = room.stage.get("walk_stick")
	var base = room.stage.get_node("Overlay/Location")
	trial = base.get_node_or_null("StruggleTrial")
	var moves = base.get_node_or_null("TechniqueBar")
	var magic = base.get_node_or_null("MagicHUD")
	if moves:
		combat["punch"] = moves.punch
		combat["kick"] = moves.kick
	if magic:
		combat["sense"] = magic.cast
		combat["bolt"] = magic.bolt
	process_mode = Node.PROCESS_MODE_ALWAYS
	pad = Control.new()
	pad.name = "TouchPad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.draw.connect(_paint)
	room.layer.add_child(pad)
	_refresh()


func _exit_tree():
	_clear()
	if is_instance_valid(pad):
		pad.queue_free()


func _notification(what):
	if (
		what
		in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]
	):
		_clear()
		fingers.clear()
		mouse_blocked = false


func _mode():
	if is_instance_valid(room) and room.device.opened:
		return OFF
	if not is_instance_valid(player) or not room.me or room.loading or room.typing or get_tree().paused:
		return OFF
	if room.in_shadow():
		if room.in_match_panel() and room.progress.visible:
			return PROGRESS
		return SHADOW if room.shadow.can_walk() and not room.leaving.visible else OFF
	if (
		room.extension_open()
		or room.leaving.visible
		or room.down_now(room.me)
		or (room.atlas and room.atlas.opened)
	):
		return OFF
	# Native APK controls own the regular struggle board and balance checks.
	if is_instance_valid(trial) and trial.shade.is_visible_in_tree():
		return OFF
	if room.home.hooking() or room.orig.trying or room.wheel.visible or (room.viewer and room.viewer.opened):
		return OFF
	if room.progress.visible:
		return PROGRESS
	if room.panel.visible or room.orig.backdrop.visible or player.menu_paused:
		return OFF
	if player.balance.checking():
		return OFF
	if player.escape.target != null or player.chat_active:
		return OFF
	return PLAY


func _zone(id, center, radius, title, hint = ""):
	zones[id] = [center, radius * u, title, hint]


func _refresh():
	if not is_instance_valid(pad):
		return
	var next = _mode()
	var size = get_viewport().get_visible_rect().size
	if next == state and size == screen:
		return
	_clear()
	state = next
	# Chat suspends this node's input callbacks, so releases can occur while
	# hidden. Never carry those touch IDs over to subsequent menu taps.
	if room.typing or room.extension_open():
		fingers.clear()
		mouse_blocked = false
	screen = size
	pad.size = size
	pad.visible = state != OFF
	zones.clear()
	var field = Field.rect(size)
	u = clampf(minf(field.size.x / 850., size.y / 760.), .66, 1.28)
	var floor_y = size.y - maxf(118., size.y * .138) - 18. * u
	var right = field.end.x - 15. * u
	if state in [PLAY, SHADOW]:
		# The APK draws a floating joystick wherever the first finger lands.
		var y = maxf(172., size.y * .27)
		walk_area = Rect2(field.position.x, y, field.size.x * .52, floor_y - y + 16.)
	if state == PLAY:
		_zone("F", Vector2(right - 56. * u, floor_y - 63. * u), 54., "互动", "长按快捷")
		_zone("F6", Vector2(right - 169. * u, floor_y - 48. * u), 44., "自缚")
		_zone("Y", Vector2(right - 115. * u, floor_y - 162. * u), 43., "家具")
	elif state == PROGRESS:
		_zone("stop", Vector2(right - 61. * u, floor_y - 57. * u), 47., "取消")
	pad.queue_redraw()


func _process(_dt):
	_refresh()
	if not is_instance_valid(pad) or not pad.visible:
		return
	var ring = -1
	if state == PLAY and room.holding and fingers.values().has("F"):
		ring = clampi(int((Time.get_ticks_msec() - room.holding) / 10.), 0, 35)
	if ring != last_ring:
		last_ring = ring
		pad.queue_redraw()


func _key(code, pressed = true):
	var event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	return event


func _which(point):
	for name in zones:
		var z = zones[name]
		if z[0].distance_squared_to(point) <= pow(z[1] + 5. * u, 2):
			return name
	# The emulated mouse only sees one finger. Route other fingers to the same
	# original action-bar bindings so the player can fight while steering.
	if state in [PLAY, SHADOW] and is_instance_valid(walk) and walk_area.has_point(point):
		return "stick"
	if state == PLAY:
		for name in combat:
			var b = combat[name]
			if (
				is_instance_valid(b)
				and b.is_visible_in_tree()
				and Rect2(Vector2.ZERO, b.size).has_point(
					b.get_global_transform_with_canvas().affine_inverse() * point
				)
			):
				return name
	return ""


func _under_finger(button, point):
	if not is_instance_valid(button) or button.disabled or not button.is_visible_in_tree():
		return false
	var local = button.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, button.size).has_point(local)


# Android emulates a mouse click only for the first finger. When the
# joystick owns it, a second finger may still use the round's action bar.
func _bar_button(point):
	if state == PLAY:
		if is_instance_valid(room.quick_menu):
			for button in [room.quick_menu.entry, room.quick_menu.shortcut] + room.quick_menu.primary.values():
				if _under_finger(button, point):
					return button
		return null
	if not room.in_shadow() or not is_instance_valid(room.shadow.ui):
		return null
	var bar = room.shadow.ui.bar
	if is_instance_valid(bar) and bar.is_visible_in_tree():
		for b in bar.find_children("*", "Button", true, false):
			if _under_finger(b, point):
				return b
	return null


func _press(i, point):
	if fingers.has(i):
		_release(i, false)
	if state in [PLAY, SHADOW] and i >= 0 and fingers.values().has("stick"):
		var button = _bar_button(point)
		if button:
			if bar_contacts.is_empty():
				fingers[i] = "bar"
				bar_contacts[i] = button
			else:
				fingers[i] = ""
			return true
	var name = _which(point)
	if name.is_empty():
		return false
	if name in fingers.values():
		fingers[i] = ""
		return true
	fingers[i] = name
	if name == "stick":
		origin = point
		dragged = false
		walk.begin(i, point)
	elif name == "F":
		room.guard_input(_key(KEY_F))
	elif name in BATTLE:
		if combat[name].disabled:
			fingers[i] = ""
		elif name == "bolt":
			player.cast_spell(player.BOLT, &"", null, &"net_touch")
		else:
			Input.parse_input_event(_key(BATTLE[name]))
	pad.queue_redraw()
	return true


func _release(i, commit):
	var name = fingers.get(i, "")
	fingers.erase(i)
	if not name:
		return
	if name == "stick":
		if is_instance_valid(walk):
			walk.end(i, true)
		if (
			commit
			and not dragged
			and (state == PLAY or (state == SHADOW and room.in_shadow() and not room.shadow.data.has("arena")))
		):
			var click = InputEventMouseButton.new()
			click.pressed = true
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = origin
			room.guard_input(click)
	elif name == "bar":
		var button = bar_contacts.get(i)
		bar_contacts.erase(i)
		if (
			commit
			and state in [PLAY, SHADOW]
			and is_instance_valid(button)
			and button.is_visible_in_tree()
			and not button.disabled
		):
			button.pressed.emit()
	elif name == "F":
		if commit:
			room.guard_input(_key(KEY_F, false))
		elif is_instance_valid(room):
			room.holding = 0
	elif name == "bolt":
		if is_instance_valid(player) and player._bolt_source == &"net_touch":
			if commit:
				player.release_bolt(&"net_touch")
			elif is_instance_valid(room):
				room.bolt_guard.cancel(player)
	elif name in BATTLE:
		Input.parse_input_event(_key(BATTLE[name], false))
	elif commit:
		if name == "F6":
			room.show_actions(true)
		elif name == "Y" and is_instance_valid(room.home):
			if room.home._nearest() < 0:
				room.message("靠近家具后点按使用")
			else:
				room.home._input(_key(KEY_Y))
		elif name == "stop" and state == PROGRESS:
			room.guard_input(_key(KEY_ESCAPE))
	if is_instance_valid(pad):
		pad.queue_redraw()


func _clear():
	# Keep ownership of a cancelled finger until it leaves the glass. Its
	# release must never select a wheel option or a newly opened dialog.
	for i in fingers.keys():
		_release(i, false)
		if i >= 0:
			fingers[i] = ""


func _drag(i, point):
	if not fingers.has(i):
		return false
	var id = fingers[i]
	if id == "stick":
		if point.distance_squared_to(origin) > 196.:
			dragged = true
		if is_instance_valid(walk):
			walk.drag(i, point)
	elif id == "bolt" and is_instance_valid(combat.get("bolt")):
		if not combat.bolt.get_global_rect().grow(22. * u).has_point(point):
			_release(i, false)
			fingers[i] = ""
	elif (
		(id == "bar" and not _under_finger(bar_contacts.get(i), point))
		or (id in zones and zones[id][0].distance_to(point) > zones[id][1] + 24. * u)
	):
		_release(i, false)
		fingers[i] = ""
	return true


func _input(e):
	if not is_instance_valid(pad):
		return
	var used = false
	if e is InputEventScreenTouch:
		_refresh()
		if e.pressed:
			used = _press(e.index, e.position)
		elif fingers.has(e.index):
			var in_button = fingers[e.index] != "bar" or _under_finger(bar_contacts.get(e.index), e.position)
			_release(e.index, not e.canceled and in_button)
			used = true
	elif e is InputEventScreenDrag:
		used = _drag(e.index, e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_refresh()
		if e.device == InputEvent.DEVICE_ID_EMULATION:
			if e.pressed:
				mouse_blocked = not _which(e.position).is_empty() or fingers.has(0)
			used = mouse_blocked
			if not e.pressed:
				mouse_blocked = false
		elif e.pressed:
			used = _press(-1, e.position)
		elif fingers.has(-1):
			_release(-1, not e.canceled)
			used = true
	elif e is InputEventMouseMotion:
		used = mouse_blocked if e.device == InputEvent.DEVICE_ID_EMULATION else _drag(-1, e.position)
	if used:
		get_viewport().set_input_as_handled()


func _label(caption, center, px, tint):
	var font = room.font
	var sz = roundi(px * u)
	var w = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var at = (center + Vector2(-.5 * w, .5 * (font.get_ascent(sz) - font.get_descent(sz)))).round()
	pad.draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, Color("091225b8"))
	pad.draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, tint)


func _paint():
	for id in zones:
		var z = zones[id]
		var center = z[0]
		var r = z[1]
		var held = id in fingers.values()
		var color = Color("f8d093") if id in ["F", "stop"] else Color("a2d8ea")
		if held:
			color = Color("fff0c5")
		pad.draw_circle(center + Vector2(0, 3 * u), r + 1, Color("0b102e46"), true, -1, true)
		pad.draw_circle(center, r, Color("36516ddf") if held else Color("121e33ae"), true, -1, true)
		pad.draw_arc(center, r, 0, TAU, 60, color if held else Color(color, .7), (3.4 if held else 1.7) * u, true)
		pad.draw_arc(center, r - 5. * u, 0, TAU, 56, Color(color, .24), 1. * u, true)
		if id == "F" and last_ring > 0:
			pad.draw_arc(
				center, r - 2. * u, -PI * .5, -PI * .5 + TAU * last_ring / 35., 48, Color("ffdb85"), 4. * u, true
			)
		var has_hint = not z[3].is_empty()
		_label(z[2], center - Vector2(0, 10. * u if has_hint else 0), 23, color)
		if has_hint:
			_label(z[3], center + Vector2(0, 17. * u), 16, Color("eee8d8"))
