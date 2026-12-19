extends Node
const Assistance = preload("res://multiplayer/expedition/expedition_help.gd")
const TeamMap = preload("res://multiplayer/expedition/team_map.gd")
const Doors = preload("res://multiplayer/expedition/expedition_doors.gd")
const Units = preload("res://multiplayer/expedition/expedition_units.gd")
var room
var stage
var player
var shift
var plan
var difficulty = 20
var started = true
var settled = false
var returning = false
var team_saved = {}
var saved_sent = false
var help = Assistance.new()
var doors = Doors.new()
var units = Units.new()
var toolbar
var hud_column
var hud_gap
var hud_header
var hud_log
var notice
var summary
var helper_button
var tether_button
var field_button
var field = preload("res://multiplayer/expedition/field_action.gd").new()
var pvp = preload("res://multiplayer/expedition/expedition_pvp.gd").new()
var exploration = preload("res://multiplayer/expedition/exploration.gd").new()
var watch = preload("res://multiplayer/expedition/spectate.gd").new()
var chat
var edit
var feed
var chat_until = 0
var opening_t = false
var last_send = 0
var last_world = 0
var last_alert = 20
var frame_cache = []
var changed = {}
var movement = preload("res://multiplayer/network/remote_motion.gd").new(90)
var stools = preload("res://multiplayer/expedition/shared_stools.gd").new()
var stock = preload("res://multiplayer/expedition/world_loot.gd").new()
var trap_state = preload("res://multiplayer/expedition/shared_traps.gd").new()
var talk_time = {}
var last_draw = 0
var sync_at = 0
var mobile = false


func setup(source):
	room = source
	stage = source.stage
	player = stage.player
	plan = stage.get_node("Floor")
	shift = stage.get_node("PatrolEncounter")
	room.coop_started = true
	difficulty = room.coop_difficulty
	mobile = room.touch_ui
	process_mode = Node.PROCESS_MODE_ALWAYS
	stage.coop_controller = self
	shift.squad = self
	room.layer = CanvasLayer.new()
	room.layer.layer = 108
	room.layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(room.layer)
	room.leaving = ConfirmationDialog.new()
	room.leaving.title = "提前结束探险" if room.host else "退出副本"
	room.leaving.dialog_text = "确定提前结束探险，带全队返回原房间？本次探险不结算。" if room.host else "确定退出副本并返回标题？本次探险不结算，队友可继续。"
	room.leaving.ok_button_text = "全队回房" if room.host else "退出"
	room.leaving.cancel_button_text = "取消"
	room.layer.add_child(room.leaving)
	room.leaving.confirmed.connect(_confirm_exit)
	# The report handles R itself, bypassing its buttons and reloading solo.
	stage.report.set_process_input(false)
	# Key rewards to the run and the local participant, not the shared party.
	var who = "host" if room.host else room.net.identity
	player.build.progress.run_id = ("coop14/" + str(stage.coop_seed) + "/" + who).sha256_text().left(32)
	_spread()
	room.states[room.me] = _snapshot()
	for control in stage.find_children("*", "Button", true, false):
		if control.text in ["存档", "读档", "保存游戏", "读取存档", "装备调试"]:
			control.disabled = true
			control.hide()
	_reserve_chat_key()
	_build_hud()
	watch.setup(self)
	TeamMap.new().attach(room, stage.minimap)
	TeamMap.new().attach(room, stage.overview)
	help.setup(room)
	units.setup(room)
	stools.setup(room)
	field.setup(self)
	stock.setup(room)
	doors.setup(room)
	room.tether = preload("res://multiplayer/room/tether.gd").new()
	stage.add_child(room.tether)
	room.tether.setup(room)
	add_child(pvp)
	pvp.setup(self)
	exploration.setup(self)
	trap_state.setup(room)
	room.add_directions()
	last_alert = shift.alert.value
	if not room.host:
		room.send(1, ["d14frame", room.states[room.me]])
		room.send(1, ["d14live"])
	room.message(
		(
			("%s警戒 %d  ·  %s查看队友位置  ·  找到大门钥匙卡，全队撤离")
			% ["硬核 · " if stage.hardcore else "", difficulty, "点小地图" if mobile else "按 M"]
		)
	)


# The native inventory uses T for transfer. Only remap that binding for
# the life of this expedition. Preserve controller and touch controls.
const ChatGuard = preload("res://multiplayer/room/room_input.gd")


func _reserve_chat_key():
	ChatGuard.reserve(room, "transfer_item", [KEY_T])
	if not room.filter_events.has("transfer_item"):
		return
	var remap = InputEventKey.new()
	remap.physical_keycode = KEY_X
	if not InputMap.action_has_event("transfer_item", remap):
		room.dungeon_transfer = remap
		InputMap.action_add_event("transfer_item", remap)
	var bar = stage.get_node("Overlay/Location/InventoryBar")
	bar.device.changed.connect(_transfer_hint.bind(bar))
	_transfer_hint(bar)


func _transfer_hint(bar):
	if bar.device.using_touch or bar.device.using_gamepad:
		return
	bar.transfer.text = "X  换位"
	bar.cancel_transfer.text = "X  取消"


func _spread():
	var start = player.position
	var options = [start]
	var shape = CircleShape2D.new()
	shape.radius = 10.
	var query = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.exclude = [player.get_rid()]
	var space = stage.get_world_2d().direct_space_state
	for radius in [36., 72., 108., 144., 180.]:
		for n in 16:
			if options.size() >= 16:
				break
			var spot = start + Vector2.from_angle(n * TAU / 16.) * radius
			if (
				not stage.cell_bounds.grow(-13.).has_point(spot)
				or plan.location_at(spot) != plan.location_at(start)
			):
				continue
			var clear = true
			for earlier in options:
				if earlier.distance_to(spot) < 30.:
					clear = false
			if not clear:
				continue
			query.transform = Transform2D(0., spot)
			if space.intersect_shape(query, 1).is_empty():
				options.append(spot)
		if options.size() >= 16:
			break
	player.position = options[(room.me - 1) % options.size()]
	shift._return_point = player.position
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()


func _btn(where, x, y, w, label, action, gold = false):
	var button = room.button(where, x, y, w, 43, label, action)
	room.paint_button(button, gold)
	button.add_theme_font_size_override("font_size", 17)
	return button


func _build_hud():
	var console = stage.get_node("Overlay/Location").console
	hud_column = console.scene_info
	hud_header = console.map_header
	hud_log = stage.get_node("Overlay/Location").event_log
	# Keep the room name in the original top bar. Reserve one row in the
	# native container so item previews and spell cards follow our controls.
	hud_gap = Control.new()
	hud_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_column.add_child(hud_gap)
	hud_column.move_child(hud_gap, console.room_plate.get_index() + 1)
	toolbar = Control.new()
	room.layer.add_child(toolbar)
	toolbar.position = Vector2(10, 68)
	toolbar.size = Vector2(764, 46)
	toolbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn(toolbar, 0, 0, 70, "回房" if room.host else "退出", _ask_exit)
	helper_button = _btn(toolbar, 76, 0, 118, "帮助队友" if mobile else "F 帮助", _assist, true)
	_btn(toolbar, 200, 0, 95, "聊天" if mobile else "T 聊天", _chat)
	tether_button = _btn(toolbar, 301, 0, 107, "牵引", _tether)
	field_button = _btn(toolbar, 414, 0, 137, "捆绑", _field, true)
	field_button.hide()
	summary = room.widget(toolbar, Label.new(), 561, 0, 205, 42, "", 16, "a2e8d6")
	notice = room.widget(room.layer, Label.new(), 13, 115, 780, 37, "", 17, "ffe0ad")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.max_lines_visible = 2
	notice.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	feed = room.widget(room.layer, Label.new(), 13, 153, 670, 86, "", 16, "c1edff")
	feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feed.max_lines_visible = 3
	feed.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	chat = Control.new()
	room.layer.add_child(chat)
	chat.position = Vector2(12, 72)
	chat.size = Vector2(645, 48)
	edit = room.widget(chat, LineEdit.new(), 0, 0, 440, 45, "", 18)
	edit.max_length = 80
	edit.placeholder_text = "全队消息" if mobile else "全队消息  ·  Enter 发送  ·  Esc 收起"
	edit.keep_editing_on_text_submit = true
	edit.text_submitted.connect(_submit)
	_btn(chat, 448, 0, 87, "发送", func(): _submit(edit.text), true)
	_btn(chat, 542, 0, 91, "收起", _chat)
	chat.hide()
	_layout_team_hud()
	hud_column.resized.connect(_layout_team_hud)
	hud_header.resized.connect(_layout_team_hud)
	for control in hud_column.get_children():
		if control.get_index() > hud_gap.get_index():
			control.visibility_changed.connect(_layout_team_hud)


func _layout_team_hud():
	if not is_instance_valid(toolbar) or not is_instance_valid(hud_column):
		return
	var panel_width = preload("res://factory/playfield.gd").rect(get_viewport().get_visible_rect().size).size.x
	var width = maxf(100., panel_width - 24.)
	var top = maxf(68., hud_header.get_global_rect().end.y + 7.)
	toolbar.position = Vector2(12, top)
	chat.position = toolbar.position
	toolbar.scale = Vector2.ONE * minf(1., width / 766.)
	chat.scale = Vector2.ONE * minf(1., width / 645.)
	var bottom = top + maxf(toolbar.size.y * toolbar.scale.y, chat.size.y * chat.scale.y) + 6.
	var gap = hud_column.get_theme_constant("separation")
	var row = hud_column.get_child(0)
	hud_gap.custom_minimum_size.y = maxf(0., bottom - row.get_global_rect().end.y - 2 * gap)
	# Chat and temporary tips share a text column beside the item preview.
	var left = 12.
	for i in range(hud_gap.get_index() + 1, hud_column.get_child_count()):
		var control = hud_column.get_child(i)
		if control.visible:
			left = maxf(left, hud_column.get_global_rect().end.x + 12.)
	var available = maxf(100., panel_width - left - 12.)
	notice.position = Vector2(left, bottom)
	notice.size = Vector2(minf(780., available), 0)
	feed.position = Vector2(left, bottom + (notice.size.y + 5. if notice.visible and notice.text else 0.))
	feed.size = Vector2(minf(670., available), 86)
	feed.lines_skipped = maxi(0, feed.get_line_count() - 3)
	var log_y = bottom
	if feed.visible and feed.text:
		log_y = feed.position.y + minf(feed.size.y, feed.get_line_count() * 27.) + 5.
	elif notice.visible and notice.text:
		log_y = notice.get_global_rect().end.y + 5.
	var inset = ceili(log_y - hud_header.get_global_rect().end.y - 6.)
	if hud_log.play_inset != inset:
		hud_log.play_inset = inset


func _tether():
	if room.typing or stage.coop_at_exit or get_tree().paused or help.opened or field.opened:
		return
	if room.tether.following(room.me):
		return
	elif room.tether.opened:
		room.tether.close_view()
	else:
		room.tether.open_menu()


func _field():
	if room.typing or stage.coop_at_exit or get_tree().paused or help.opened or room.tether.opened:
		return
	if field.opened:
		field.close_view()
	else:
		field.open_menu()


func _assist():
	if room.typing or stage.coop_at_exit or get_tree().paused:
		return
	if field.opened or room.tether.opened:
		return
	if help.opened:
		help.close_view()
	else:
		help.open_menu()


func _ask_exit():
	if settled or returning or room.loading:
		return
	if not room.leaving.visible:
		room.leaving.popup_centered(Vector2i(505, 158))


func _confirm_exit():
	if settled or returning or room.loading:
		return
	if room.host:
		_return_party()
	else:
		room.exit_room()


func back():
	if room.typing:
		_chat()
	elif field.opened:
		field.close_view()
	elif room.tether.opened:
		room.tether.close_view()
	elif help.opened:
		help.close_view()
	elif not get_tree().paused and not settled:
		_ask_exit()


func _input(e):
	if room.device.opened:
		return
	if room.loading or settled or returning or room.leaving.visible:
		return
	ChatGuard.filter_repeat(room, e)
	if not room.typing and room.bolt_guard.key(player, e):
		get_viewport().set_input_as_handled()
		return
	if not e is InputEventKey:
		return
	var t_key = e.keycode == KEY_T or e.physical_keycode == KEY_T
	if t_key and opening_t:
		if not e.pressed or not e.echo:
			opening_t = false
		if not e.pressed or e.echo:
			get_viewport().set_input_as_handled()
			return
	if not e.pressed or e.echo:
		return
	if room.typing:
		if e.keycode != KEY_ESCAPE:
			return
		if edit.has_ime_text():
			edit.cancel_ime()
		else:
			_chat()
	elif e.keycode == KEY_ESCAPE and (help.opened or field.opened or room.tether.opened):
		back()
	elif field.opened or room.tether.opened:
		if e.keycode == KEY_Y and field.opened:
			field.close_view()
	elif not get_tree().paused and e.keycode == KEY_Y and field.has_supply():
		_field()
	elif get_tree().paused:
		return
	elif t_key:
		_chat()
		opening_t = room.typing
	elif stage.coop_at_exit and e.keycode in [KEY_LEFT, KEY_RIGHT, KEY_TAB]:
		watch.cycle(-1 if e.keycode == KEY_LEFT else 1)
	elif e.keycode == KEY_F and (help.opened or room.closest()):
		_assist()
	else:
		return
	get_viewport().set_input_as_handled()


func _chat():
	if not room.typing and (help.opened or field.opened or room.tether.opened or get_tree().paused):
		return
	room.typing = not room.typing
	chat.visible = room.typing
	toolbar.visible = not room.typing
	notice.visible = not room.typing
	_layout_team_hud()
	if room.typing:
		ChatGuard.pause_chat(room, self)
		edit.grab_focus()
		edit.edit()
	else:
		ChatGuard.resume_chat(room)
		edit.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()


func _submit(raw):
	var line = room.clean_chat(raw)
	if not room.typing or not line:
		return
	if player.body.is_worn(&"mouth"):
		if player.mana >= line.length():
			player.mana -= line.length()
		else:
			line = "呜".repeat(line.length())
	if room.host:
		_speak(1, line)
	else:
		room.send(1, ["d14chat", line])
	edit.clear()
	edit.grab_focus()
	edit.edit()


func _speak(id, text):
	var now = Time.get_ticks_msec()
	if now < talk_time.get(id, 0):
		return
	talk_time[id] = now + 300
	var line = room.nickname(id) + "   " + room.clean_chat(text)
	_all(["d14said", line])
	_show_text(line)


func _show_text(line):
	room.history.append(line)
	if room.history.size() > 3:
		room.history.pop_front()
	feed.text = "\n".join(room.history)
	_layout_team_hud()
	chat_until = Time.get_ticks_msec() + 6500


func _snapshot():
	return [
		snappedf(player.position.x, .1),
		snappedf(player.position.y, .1),
		snappedf(player.marker.rotation, .02),
		0 if stage.coop_at_exit else Assistance.mode(player),
		Assistance.parts(player.body),
		int(player.posture),
		snappedf(player.stamina, .1),
		float(player.stamina_limit),
		stage.coop_at_exit,
		player.invisible_left > 0,
		doors.free_digits(player.body)
	]


func _valid(s):
	if (
		not s is Array
		or s.size() != 11
		or not s[10] is bool
		or not s[3] is int
		or s[3] not in [0, 1, 2]
		or not s[4] is Array
		or s[4].size() > 48
		or not s[8] is bool
		or not s[9] is bool
	):
		return false
	for i in [0, 1, 2, 5, 6, 7]:
		if typeof(s[i]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(s[i]) or abs(s[i]) > 40000:
			return false
	if not s[5] is int or s[5] not in [0, 1, 2, 3] or s[7] <= 0 or s[6] < 0:
		return false
	for slot in s[4]:
		if not slot is String or slot not in Assistance.NAMES:
			return false
	return true


const Wire = preload("res://multiplayer/network/motion.gd")
var sent_team = {}
var retry_team = {}


func _all(packet):
	if not room.peers:
		return
	var buf = var_to_bytes(packet)
	for peer in room.peers.values():
		room.net.write(peer, buf)


func _broadcast_team():
	var motion = PackedByteArray([Wire.TEAM])
	var full = {}
	for id in changed:
		var state = changed[id]
		if Wire.same_gear(state, sent_team.get(id)):
			Wire.append_team(motion, id, state)
		else:
			full[id] = state
		sent_team[id] = state
	var full_buf = var_to_bytes(["d14team", full]) if full else PackedByteArray()
	var old_buf = PackedByteArray()
	var compressed = (
		preload("res://multiplayer/network/wire.gd").pack(full_buf)
		if full and not room.net.efficient.is_empty()
		else full_buf
	)
	for id in room.peers:
		var peer = room.peers[id]
		if retry_team.has(id):
			if room.send(id, ["d14team", room.states]):
				retry_team.erase(id)
			continue
		if not room.net.modern.has(id):
			if old_buf.is_empty():
				old_buf = var_to_bytes(["d14team", changed])
			if not room.net.write(peer, old_buf):
				retry_team[id] = true
			continue
		if full and (full.size() != 1 or not full.has(id)):
			if not room.net.write(peer, compressed if room.net.efficient.has(id) else full_buf):
				retry_team[id] = true
				continue
		if motion.size() > 1 and (motion.size() > Wire.TEAM_SIZE + 1 or motion[1] != id):
			if not room.net.write(peer, motion):
				retry_team[id] = true
	changed = {}


func say_all(line):
	room.message(line)
	if room.host:
		_all(["note", line])


func joined(id):
	team_saved.erase(id)


func left(id):
	retry_team.erase(id)
	sent_team.erase(id)
	watch.grades.erase(id)
	field.left(id)
	exploration.left(id)
	pvp.left(id)
	help.left(id)
	units.left(id)
	stock.left(id)
	movement.erase(id)
	team_saved.erase(id)
	room.states.erase(id)
	changed.erase(id)
	talk_time.erase(id)


func _world(id):
	room.send(id, ["d14world", shift.alert.value, ceili(shift._inspection_left)])


func _sync_world(now):
	if room.host:
		if last_alert != shift.alert.value or now >= last_world:
			for id in room.peers:
				_world(id)
			last_world = now + 1800
			last_alert = shift.alert.value
	elif last_alert != shift.alert.value:
		room.send(1, ["d14alert", shift.alert.value - last_alert])
		last_alert = shift.alert.value


func receive(id, msg):
	if returning:
		return
	var op = msg[0]
	if room.host and not room.peers.has(id):
		return
	if not room.host and id != 1:
		return
	if not room.host:
		if op == "closing":
			room.saved = "房主已关闭副本。"
			return
		if op == "note" and msg.size() == 2 and msg[1] is String:
			room.message(msg[1].left(80))
			return
		if op == "d15return" and msg.size() == 2 and msg[1] is int and msg[1] == stage.coop_seed:
			_go_home()
			return
	if settled:
		if room.host and op == "d15saved" and msg.size() == 2 and msg[1] is int and msg[1] == stage.coop_seed:
			team_saved[id] = true
		return
	if op == "d28lens":
		watch.receive(id, msg)
		return
	if room.tether.receive(id, msg):
		return
	if field.receive(id, msg):
		return
	if pvp.receive(id, msg):
		return
	if exploration.receive(id, msg):
		return
	if op == "stool20":
		stools.receive(id, msg)
		return
	if op == "loot18":
		stock.receive(id, msg)
		return
	if op == "traps18":
		trap_state.receive(id, msg)
		return
	if op == "lock27":
		help.rescue.receive(id, msg)
		return
	if op == "d14help":
		help.receive(id, msg)
		return
	if op == "d18access":
		doors.restore_access(id, msg)
		return
	if op == "vault21":
		doors.code_packet(id, msg)
		return
	if op == "d14door":
		doors.receive(id, msg)
		return
	if op == "d14units":
		units.receive(id, msg)
		return
	if room.host:
		if op == "d14live":
			watch.joined(id)
			help.rescue.joined(id)
			doors.joined(id)
			stools.joined(id)
			stock.joined(id)
			field.joined(id)
			exploration.joined(id)
			trap_state.joined(id)
			_world(id)
			if not room.send(id, ["d14team", room.states]):
				retry_team[id] = true
			units.joined(id)
		elif op == "d14frame" and msg.size() == 2 and _valid(msg[1]):
			if msg[1][8] and not _at_gate(Vector2(msg[1][0], msg[1][1])):
				return
			room.states[id] = msg[1]
			changed[id] = msg[1]
		elif op == "d14alert" and msg.size() == 2 and msg[1] is int and abs(msg[1]) <= 100:
			shift.change_alert(msg[1])
		elif op == "d14chat" and msg.size() == 2 and msg[1] is String:
			_speak(id, msg[1])
		return
	if op == "d14team" and msg.size() == 2 and msg[1] is Dictionary:
		for j in msg[1]:
			if j is int and j != room.me and j in range(1, 17) and _valid(msg[1][j]):
				room.states[j] = msg[1][j]
	elif op == "d14world" and msg.size() == 3 and msg[1] is int and msg[1] in range(101) and msg[2] is int:
		shift.change_alert(msg[1] - shift.alert.value)
		last_alert = shift.alert.value
		shift._inspection_left = maxf(0., msg[2])
	elif op == "d14check" and msg.size() == 3 and msg[1] is int and msg[2] is int:
		shift.personal_check(msg[1], msg[2])
		_sync_world(Time.get_ticks_msec())
	elif op == "d14said" and msg.size() == 2 and msg[1] is String:
		_show_text(msg[1].left(100))
	elif op == "d14done" and stage.coop_at_exit:
		_settle()


func _at_gate(pos):
	return (
		stage.exit_gate.to_local(pos).y < -21.8 * plan.PLAN_SCALE + .3
		and plan.location_at(pos) == stage.exit_gate.get_meta("room")
	)


func reached_exit():
	field.close_view()
	room.tether.close_view()
	if room.typing:
		_chat()
	help.close_view()
	watch.begin()
	room.message("已撤离 · 点击上一位或下一位切换观战" if mobile else "已撤离 · 按 ← → 切换观战队友")
	last_send = 0


func _settle():
	if settled or returning:
		return
	settled = true
	if room.typing:
		_chat()
	watch.finish()
	room.leaving.hide()
	field.close_view()
	room.tether.reset_links()
	help.close_view()
	room.layer.hide()
	stage.team_report()
	var report = stage.report
	# Keep the game's report, animation, map and native bank retry. Disconnect
	# both single-player destinations, including the controller accept shortcut.
	for button in [report.restart, report.home]:
		for link in button.pressed.get_connections():
			button.pressed.disconnect(link.callable)
	report.restart.shortcut = null
	report.restart.disabled = true
	report.restart.hide()
	report.home.position.x = 582
	report.home.size.x = 354
	report.home.disabled = true
	if room.host:
		report.home.pressed.connect(_return_party)
	_report_tick()
	if report.retry.visible:
		report.retry.grab_focus()
	elif report.home.disabled:
		report.map.grab_focus()


func _saved_count():
	var count = int(stage.report.saved)
	for id in room.peers:
		if team_saved.has(id):
			count += 1
	return count


func _report_tick():
	var report = stage.report
	var button = report.home
	if not room.host:
		if report.saved and not saved_sent:
			room.send(1, ["d15saved", stage.coop_seed])
			saved_sent = true
		button.text = "已保存，等待房主回房" if report.saved else "请先重试保存"
		return
	var count = _saved_count()
	var total = room.peers.size() + 1
	var ready = count == total
	button.disabled = not ready
	button.text = "全队返回原房间" if ready else "等待全队保存  %d/%d" % [count, total]


func _return_party():
	if not room.host or returning or room.loading:
		return
	if settled and _saved_count() != room.peers.size() + 1:
		return
	_all(["d15return", stage.coop_seed])
	_go_home()


func _go_home():
	if returning:
		return
	returning = true
	room.leaving.hide()
	field.close_view()
	room.tether.reset_links()
	help.close_view()
	if room.typing:
		_chat()
	watch.finish()
	get_tree().paused = false
	room.return_home()


func _team_state(now):
	if now < last_send:
		return
	watch.sync_grade()
	last_send = now + 90 if now - last_send >= 90 else last_send + 90
	var local = _snapshot()
	room.states[room.me] = local
	if frame_cache != local or (now >= sync_at and not room.host and not room.net.efficient.has(1)):
		var short = (
			not room.host
			and room.net.modern.has(1)
			and (now < sync_at or room.net.efficient.has(1))
			and Wire.same_gear(local, frame_cache)
		)
		frame_cache = local
		sync_at = now + 2600
		if room.host:
			changed[1] = local
		elif short:
			var motion = PackedByteArray([Wire.TEAM])
			Wire.append_team(motion, room.me, local)
			if not room.net.write(room.peers[1], motion):
				frame_cache = []
		else:
			room.send(1, ["d14frame", local])
	if not room.host:
		return
	if changed or retry_team:
		_broadcast_team()
	if not stage.coop_at_exit:
		return
	for id in room.peers:
		if not room.states.has(id) or not room.states[id][8]:
			return
	_all(["d14done"])
	_settle()


func _avatars(now):
	for id in room.actors.keys():
		if not room.states.has(id):
			watch.grades.erase(id)
			movement.erase(id)
			room.actors[id].queue_free()
			room.actors.erase(id)
			room.tags.erase(id)
			room.tag_geometry.erase(id)
			room.tag_levels.erase(id)
			room.tagrects.erase(id)
			room.identity_marks.erase(id)
	for id in room.states:
		var s = room.states[id]
		var actor = player
		if id != room.me:
			if not room.actors.has(id):
				var other = load("res://player/player.tscn").instantiate()
				other.get_node("Marker").set_script(room.FieldPixels)
				other.process_mode = Node.PROCESS_MODE_DISABLED
				other.collision_layer = 0
				other.collision_mask = 0
				other.get_node("Camera").enabled = false
				stage.add_child(other)
				other.position = room.position_of(id)
				room.actors[id] = other
			actor = room.actors[id]
			movement.present(id, actor, room.position_of(id), s[2], now)
			if actor.posture != s[5]:
				actor.posture = s[5]
				actor.marker.queue_redraw()
			if actor.marker.pixel_mode:
				actor.marker._physics_process(0.)
		room.color_mark(id, actor)
		if not room.tags.has(id):
			var label = room.widget(actor, Label.new(), 0, 0, 1, 1, "", 22)
			label.scale = Vector2.ONE * .185
			label.z_index = 80
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.add_theme_constant_override("outline_size", 6)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_constant_override("line_spacing", -3)
			room.tags[id] = label
			room.tag_geometry.erase(id)
		var tag = room.tags[id]
		if now < last_draw and tag.text != "":
			continue
		var line = room.nickname(id) + ("  已撤离" if s[8] else "  %d%%" % int(100. * s[6] / s[7]))
		var detail = ""
		if not s[8] and not s[4].is_empty():
			detail = "%d 件" % s[4].size()
			if field.cloth_users.has(id) and "mouth" in s[4]:
				detail += " · 白布"
		if room.tether.following(id):
			detail += (" · " if detail else "") + "牵引中"
		if detail:
			line += "\n" + detail
		if line != tag.text:
			tag.text = line
			tag.reset_size()
			tag.modulate = room.player_color(id)
	if now < last_draw:
		return
	var order = room.states.keys()
	order.sort()
	room.avoid.clear()
	var rearrange = order != room.tag_order
	for id in order:
		var tag = room.tags[id]
		if room.measure_tag(id, tag, tag.get_parent().position):
			rearrange = true
	room.place_measured_tags(order, rearrange)


func tick(_dt, now):
	if returning:
		return
	if settled:
		_report_tick()
		return
	_team_state(now)
	if settled:
		return
	_sync_world(now)
	stools.tick(now)
	doors.tick(now)
	units.tick(now)
	help.tick(now)
	field.tick(now)
	pvp.tick(now)
	exploration.tick(now)
	stock.tick(now)
	trap_state.tick(now)
	_avatars(now)
	watch.update()
	room.tether.tick(now)
	if now < last_draw:
		return
	last_draw = now + 100
	var show = (
		not get_tree().paused
		and not room.orig.trying
		and not help.opened
		and not field.opened
		and not room.tether.opened
		and not room.leaving.visible
	)
	toolbar.visible = show and not room.typing
	notice.visible = show and not room.typing
	notice.text = room.info if now < room.until else ""
	feed.visible = show and (room.typing or now < chat_until)
	var ready = 0
	for id in room.states:
		if room.states[id][8]:
			ready += 1
	var remain = help._cooldown(now)
	helper_button.disabled = stage.coop_at_exit
	helper_button.text = "帮助 %.1fs" % (ceilf(remain / 100.) * .1) if remain > 0 else ("帮助队友" if mobile else "F 帮助")
	var team = "撤离 %d/%d" % [ready, room.net.profiles.size()]
	if not room.host and room.net.ping >= 0:
		team += "  %dms" % room.net.ping
	summary.text = team
	if stage.coop_at_exit:
		watch.refresh()
	var linked = room.tether.other(room.me) != 0
	tether_button.text = room.tether.button_title("牵引")
	tether_button.disabled = (
		stage.coop_at_exit or room.tether.following(room.me) or (player.being_escorted and not linked)
	)
	field_button.visible = not stage.coop_at_exit and field.has_supply()
	if field_button.visible:
		field_button.text = field.caption()
	summary.position.x = 561 if field_button.visible else 418
	_layout_team_hud()
