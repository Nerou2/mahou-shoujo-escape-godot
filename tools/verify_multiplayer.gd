extends SceneTree
## Run via tools/verify_multiplayer.ps1 with two isolated profiles and loopback TCP.

var room
var failed := false
var role := ""


func _initialize() -> void:
	verify.call_deferred()


func check(ok: bool, label: String) -> bool:
	if not ok:
		failed = true
		push_error("%s: %s" % [role, label])
	return ok


func wait_for(predicate: Callable, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return check(false, "timeout waiting for " + label)


func has_message(text: String) -> bool:
	for line in room.history:
		if line.ends_with(text):
			return true
	return false


func check_resources() -> void:
	var plans = JSON.parse_string(FileAccess.get_file_as_string("res://multiplayer/room/houses.json"))
	check(plans is Dictionary and plans.get("plans", []).size() == 4, "extra floor plans")
	var art = load("res://multiplayer/cards/card_art.gd").new()
	for i in 55:
		check(art.classic(i) is Texture2D, "classic card %d" % i)
	for i in 56:
		check(art.four_color(i) is Texture2D, "colour card %d" % i)
	room.device_entry.pressed.emit()
	check(room.device.opened and room.device.net.connection == null, "device menu stays offline")
	room.device.close_view()


func exercise(owner: bool, port: int) -> void:
	if not check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "title"):
		return
	if not await wait_for(func(): return is_instance_valid(room.entry), "multiplayer button"):
		return
	await create_timer(0.25).timeout
	check_resources()
	room.entry.pressed.emit()
	if owner:
		room.choose_host.pressed.emit()
		room.level_pick.select(3)
	else:
		room.choose_join.pressed.emit()
		room.addr.text = "127.0.0.1"
	room.nick_field.text = role
	room.port.text = str(port)
	if owner:
		var pairing := OS.get_environment("ROOM_LOOPBACK_PAIRING")
		if pairing.is_empty():
			room.connect_room(true, "127.0.0.1")
		else:
			room.open_network_options()
			room.relay_switch.button_pressed = true
			room.relay_addr.text = "127.0.0.1:%d" % port
			room.relay_code.text = pairing
			room.close_network_options(true)
			room.submit_btn.pressed.emit()
	else:
		room.submit_btn.pressed.emit()
	if not await wait_for(func(): return room.me and not room.loading and room.body != null, "enter"):
		return
	if owner:
		print("LOOPBACK_READY")
	var other := 2 if owner else 1
	if not await wait_for(func():
		return room.states.size() == 2 and room.net.profiles.size() == 2 and room.actors.has(other),
		"peer state and actor"):
		return
	check(room.me == (1 if owner else 2), "peer ID")
	check(room.nickname(other) == ("guest" if owner else "host"), "peer nickname")
	check(room.shadow.MEETING_VOICES.size() >= 300, "meeting voice variants")
	room.viewer.open_player(other)
	check(room.viewer.opened and room.viewer.target == other, "inspect peer")
	room.viewer.close_view()
	if owner:
		if not await wait_for(func(): return has_message("hello-host"), "guest chat"):
			return
		room.open_chat()
		room.submit_chat("hello-guest")
		room.close_chat()
		if not await wait_for(func(): return has_message("ack-host"), "reply"):
			return
		await wait_for(func(): return not room.actors.has(other), "guest departure")
	else:
		room.open_chat()
		room.submit_chat("hello-host")
		check(room.typing, "chat stays open")
		if not await wait_for(func(): return has_message("hello-guest"), "host chat"):
			return
		await create_timer(0.5).timeout
		room.submit_chat("ack-host")
		room.close_chat()
		check(not room.typing, "chat closes")
		await create_timer(0.4).timeout
	room.exit_room()
	await wait_for(func(): return room.me == 0 and is_instance_valid(room.menu), "return to title")


func verify() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["host", "guest"] or not args[1].is_valid_int():
		push_error("Expected -- host|guest PORT")
		quit(2)
		return
	role = args[0]
	room = root.get_node_or_null("OnlineRoom")
	if check(room != null, "OnlineRoom autoload"):
		await exercise(role == "host", int(args[1]))
	if not failed:
		print("PASS multiplayer ", role)
	quit(1 if failed else 0)
