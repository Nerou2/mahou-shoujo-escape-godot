extends RefCounted
# Only handle an outstanding native bolt. Never complete another spell or
# synthesize an extra attack. Native release_bolt owns mana, windup and fire.
var missing_since = 0


func active(p):
	return is_instance_valid(p) and p.casting == p.BOLT


func cancel(p):
	missing_since = 0
	if not active(p):
		return false
	var magic = p.get_node_or_null("../Overlay/Location/MagicHUD")
	if magic:
		magic.held_bolt_key = KEY_NONE
		if is_instance_valid(magic.bolt):
			magic.bolt._clear_press()
	p.cancel_cast()
	return true


func key(p, e):
	if not active(p):
		return false
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		return cancel(p)
	if not (
		e is InputEventKey or e is InputEventMouseButton or e is InputEventAction or e is InputEventJoypadButton
	):
		return false
	if e.is_pressed():
		return false
	var source = p._bolt_source
	var release = false
	match source:
		&"cast_bolt":
			release = e.is_action_released(&"cast_bolt")
		&"bolt_digit":
			var magic = p.get_node_or_null("../Overlay/Location/MagicHUD")
			if magic and e is InputEventKey:
				var code = e.physical_keycode if e.physical_keycode else e.keycode
				release = code != KEY_NONE and code == magic.held_bolt_key
				if release:
					magic.held_bolt_key = KEY_NONE
		&"bolt_button":
			release = e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT
		&"bolt_pointer":
			release = e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT
	if release:
		if e is InputEventMouseButton and e.canceled:
			cancel(p)
		else:
			p.release_bolt(source)
		missing_since = 0
	return false


func poll(room, now):
	var p = room.stage.player
	if not active(p):
		missing_since = 0
		return
	if room.typing or p.chat_active or p.room_down or get_paused(room) or (not room.dungeon and room.busy_ui()):
		cancel(p)
		return
	var held = true
	match p._bolt_source:
		&"cast_bolt":
			held = Input.is_action_pressed(&"cast_bolt")
		&"bolt_pointer":
			held = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		&"bolt_button":
			held = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		&"bolt_digit":
			var magic = p.get_node_or_null("../Overlay/Location/MagicHUD")
			var code = magic.held_bolt_key if magic else KEY_NONE
			held = code != KEY_NONE and (Input.is_physical_key_pressed(code) or Input.is_key_pressed(code))
		&"net_touch":
			held = is_instance_valid(room.get("mobile")) and room.mobile.fingers.values().has("bolt")
	if held:
		missing_since = 0
	elif not missing_since:
		missing_since = now
	elif now - missing_since >= 160:
		var magic = p.get_node_or_null("../Overlay/Location/MagicHUD")
		if magic:
			if p._bolt_source == &"bolt_digit":
				magic.held_bolt_key = KEY_NONE
			if p._bolt_source == &"bolt_button" and is_instance_valid(magic.bolt):
				magic.bolt._clear_press()
		p.release_bolt(p._bolt_source)
		missing_since = 0


func get_paused(room):
	if room.get_tree().paused or room.stage.player.menu_paused or room.leaving.visible:
		return true
	if room.dungeon:
		var exp = room.expedition
		return exp.help.opened or exp.field.opened or room.tether.opened or room.stage.coop_at_exit
	return false
