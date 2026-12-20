extends Node
# Requests travel through the host. Device settings are applied only by the
# wearer who accepted this particular invitation for these particular items.
const REQUEST = "coop13_req"
const EVENT = "coop13_notice"
const MODES = ["关闭", "低档", "中档", "高档", "随机"]
const SIZE = Vector2(694, 584)
const HELP = -1
const INVITE_MS = 20000
const MARK_MS = 18000
const GIFT_MS = 60000
const CHARGE_MS = 2000
var room
var floorplan
var opened = false
var holder
var card
var target_pick
var devices
var places
var gather
var help
var primary
var cancel
var supply
var link_label
var device_label
var result
var modes = []
var target = 0
var neighbors = []
var selected_slot = -1
var prompt = ""
var prompt_until = 0
var next_ui = 0
var next_report = 0
var next_server = 0
var gift_ready = 0
var next_mark = 0
var local_set_ready = 0
var token = 0
var controller = 0
var wearer = 0
var paired = false
var expires = 0
var confirmed = 0
var request_for = 0
var consent_items = []
var remote_data = PackedByteArray()
var last_report = PackedByteArray()
var last_device_keys = []
var markers = {}
# Only used on the host.
var sessions = {}
var sequence = 0
var throttle = {}
var touch_next = 0
var touch_from = 0
var touch_until = 0
var touch_ticket = 0
var next_ticket = 0
var pending_touches = {}
var touch_banner
var touch_accept
var touch_decline
var touch_name
const TOUCH_DELAY = 5000


func may_touch(src, dst):
	if room.in_live_room() and not room.host and dst == room.me:
		return room.shadow.post.room_pair(room.shadow, src, dst)
	return (
		not room.dungeon
		and (not room.in_shadow() or room.in_match_panel())
		and src != dst
		and _hands_free(src)
		and room.near(src, dst)
		and room.allow_action(src, dst, "equip", [])
	)


func touch_direct(dst):
	if dst == room.me:
		return room.body.hands_bound or room.body.is_worn(&"wrist")
	return room.states.has(dst) and bool(room.states[dst][3])


func ask_touch(dst):
	var now = Time.get_ticks_msec()
	if now < touch_next or touch_direct(room.me) or not may_touch(room.me, dst):
		return
	touch_next = now + TOUCH_DELAY
	_submit("touch", dst)


func _offer_touch(src, ticket):
	if touch_from or not may_touch(src, room.me):
		return
	if not is_instance_valid(touch_banner):
		touch_banner = Panel.new()
		room.layer.add_child(touch_banner)
		touch_banner.add_theme_stylebox_override(
			"panel", preload("res://multiplayer/room/room_menu.gd").style("142139", "c8a472", 1, 9)
		)
		touch_banner.size = Vector2(488, 66)
		touch_name = room.widget(touch_banner, Label.new(), 14, 5, 254, 56, "", 17, "ffe0aa")
		touch_name.clip_text = true
		touch_accept = room.button(touch_banner, 269, 10, 105, 46, "同意一次", _touch_answer.bind(true))
		touch_decline = room.button(touch_banner, 382, 10, 92, 46, "拒绝", _touch_answer.bind(false))
		room.paint_button(touch_accept, true)
		room.paint_button(touch_decline, false)
	touch_from = src
	touch_ticket = ticket
	touch_until = Time.get_ticks_msec() + 10000
	touch_name.text = room.nickname(src).left(10) + " 邀请你互动\n逗弄 · 增加快感值"
	touch_banner.move_to_front()
	_touch_tick(Time.get_ticks_msec())


func _clear_touch():
	touch_from = 0
	touch_ticket = 0
	if is_instance_valid(touch_banner):
		touch_banner.hide()


func _touch_tick(now):
	if not touch_from:
		return
	if now >= touch_until or not may_touch(touch_from, room.me):
		_clear_touch()
		return
	var screen = get_viewport().get_visible_rect().size
	var k = minf(1.2, (screen.x - 30.) / 488.)
	touch_banner.scale = Vector2.ONE * k
	touch_banner.position = Vector2(roundf((screen.x - 488 * k) * .5), 158.)
	touch_banner.visible = not (
		room.typing
		or room.leaving.visible
		or room.orig.trying
		or room.extension_open()
		or room.panel.visible
		or get_tree().paused
	)


func _touch_answer(accepted):
	var id = touch_from
	var ticket = touch_ticket
	if not id:
		return
	_clear_touch()
	if not accepted or Time.get_ticks_msec() >= touch_until or not may_touch(id, room.me):
		return
	_apply_touch(id, ticket)


func _apply_touch(id, ticket):
	var meter = room.stage.player.pleasure
	if meter.lock_left > 0. or meter.calm_left > 0.:
		room.message("当前状态无法增加快感值")
		return
	var before = meter.value
	meter.gain(meter.maximum * .1)
	if meter.value == before and meter.lock_left <= 0.:
		return
	if ticket > 0:
		_submit("touch_done", ticket, int(room.body.is_worn(&"mouth")))
	room.send_extra(Time.get_ticks_msec(), true)
	room.message(room.nickname(id) + " 和你完成了一次互动")


func setup(source):
	room = source
	floorplan = room.stage.get_node("Floor")
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_viewport().size_changed.connect(_layout)


func _racing(id = 0):
	if room.at_table(id if id else room.me):
		return true
	return is_instance_valid(room.activities) and room.activities.racing(id if id else room.me)


func _hands_free(id):
	return room.states.has(id) and not room.down_now(id) and not room.states[id][3]


func _equipped(id):
	var rows = []
	if room.states.has(id):
		for row in room.states[id][4]:
			if row[1] in [17, 20]:
				rows.append(row)
	return rows


func _check(src, dst):
	if src == dst or not room.near(src, dst):
		return "请靠近队友"
	if _racing(src) or _racing(dst):
		return "参赛中不可遥控"
	if not _hands_free(src):
		return "倒地或双手被绑时无法遥控"
	if not room.allow_action(src, dst, "equip", []):
		return "本房间暂不允许遥控"
	if _equipped(dst).is_empty():
		return "对方没有可遥控的装备"
	return ""


func _devices():
	var list = []
	for slot in room.stage.player.MOTOR_SLOTS:
		var item = room.body._worn.get(slot)
		list.append(item.motor if item else null)
	return list


func _ids():
	var ids = []
	for m in _devices():
		ids.append(m.get_instance_id() if m else 0)
	return ids


func _read():
	var data = PackedByteArray()
	for m in _devices():
		if not m:
			data.append(0)
			data.append(0)
		else:
			data.append(1 if m.switched_off else 2 + int(m.mode))
			data.append(clampi(roundi(100. * m.charge / maxf(1., m.capacity)), 0, 100))
	return data


func _valid_data(data):
	if not data is PackedByteArray or data.size() != 8:
		return false
	for i in 4:
		if data[2 * i] > 5 or data[2 * i + 1] > 100:
			return false
	return true


func _notify(text):
	prompt = str(text)
	prompt_until = Time.get_ticks_msec() + 4200
	room.message(prompt)
	next_ui = 0


func _post(id, op, a = 0, b = 0, c = 0):
	if not room.host:
		return
	var msg = [EVENT, op, a, b, c]
	if id == room.me:
		_event(msg)
	elif room.peers.has(id):
		room.send(id, msg)


func _submit(op, a = 0, b = 0, c = 0):
	var msg = [REQUEST, op, a, b, c]
	if room.host:
		_server(room.me, msg)
	else:
		room.send(1, msg)


func receive(id, msg) -> bool:
	if not msg is Array or msg.size() == 0 or not msg[0] is String:
		return false
	if msg[0] not in [REQUEST, EVENT]:
		return false
	if msg.size() != 5 or not msg[1] is String:
		return true
	if msg[0] == REQUEST and room.host and room.states.has(id):
		_server(id, msg)
	elif msg[0] == EVENT and not room.host and id == 1:
		_event(msg)
	return true


func _cooldown(id, key, ms):
	var now = Time.get_ticks_msec()
	if not throttle.has(id):
		throttle[id] = {}
	if now < throttle[id].get(key, 0):
		return false
	throttle[id][key] = now + ms
	return true


func _drop(s, reason):
	var a = s[0]
	var b = s[1]
	sessions.erase(a)
	sessions.erase(b)
	_post(a, "end", s[2], reason)
	_post(b, "end", s[2], reason)


func _server(id, msg):
	var op = msg[1]
	var a = msg[2]
	var b = msg[3]
	var c = msg[4]
	if not a is int or not c is int:
		return
	var now = Time.get_ticks_msec()
	if op == "touch":
		if may_touch(id, a) and _cooldown(id, "touch", TOUCH_DELAY):
			var direct = touch_direct(a)
			# Keep one short-lived receipt per action. Do not play anything just
			# because an invitation was sent, dismissed or ignored.
			for key in pending_touches.keys():
				if now >= pending_touches[key][2]:
					pending_touches.erase(key)
			next_ticket += 1
			pending_touches[next_ticket] = [id, a, now + 14500]
			_post(a, "touch", id, int(direct), next_ticket)
			if not direct:
				_post(id, "note", "已邀请 " + room.nickname(a) + "，对方同意后生效。")
		return
	if op == "touch_done":
		var receipt = pending_touches.get(a, [])
		if not receipt or receipt[1] != id or not b is int or b not in [0, 1]:
			return
		pending_touches.erase(a)
		if now < receipt[2]:
			_post(receipt[0], "touch_sound", b)
		return
	if op == "mark":
		if _racing(id) or a < HELP or a >= floorplan.patches.size() or not _cooldown(id, "mark", 4000):
			return
		var pos = room.position_of(id) if a == HELP else floorplan.patches[a].area.get_center()
		for dst in room.states:
			if not _racing(dst):
				_post(dst, "mark", id, pos, a)
		return
	if op == "gift":
		if id == a or not room.near(id, a) or _racing(id) or _racing(a) or not _hands_free(id):
			return
		if room.states[a][6] >= room.states[a][7] - .01:
			_post(id, "note", "队友的体力已满")
			return
		if not _cooldown(id, "gift", GIFT_MS):
			return
		_post(a, "receive", id)
		_post(id, "given", a)
		return
	if op == "ask":
		if not _cooldown(id, "ask", 3000):
			return
		var problem = _check(id, a)
		if not problem and (sessions.has(id) or sessions.has(a)):
			problem = "已有遥控或邀请，请稍后再试"
		if problem:
			_post(id, "note", problem)
			return
		sequence += 1
		var pair = [id, a, sequence, false, now + INVITE_MS, _equipped(a).duplicate(true)]
		sessions[id] = pair
		sessions[a] = pair
		_post(id, "invite", sequence, id, a)
		_post(a, "invite", sequence, id, a)
		return
	var s = sessions.get(id, [])
	if s.is_empty() or s[2] != a:
		return
	if op == "end":
		_drop(s, "遥控授权已结束" if s[3] else "邀请已取消")
		return
	if _check(s[0], s[1]) != "" or _equipped(s[1]) != s[5] or (not s[3] and now >= s[4]):
		_drop(s, "已断开遥控")
		return
	if op == "accept" and not s[3] and id == s[1]:
		s[3] = true
		_post(s[0], "active", a)
		_post(s[1], "active", a)
	elif (
		s[3]
		and op == "set"
		and id == s[0]
		and b is int
		and b >= 0
		and b < 4
		and c >= 0
		and c < 5
		and _cooldown(id, "set", 450)
	):
		_post(s[1], "set", a, b, c)
	elif s[3] and op == "data" and id == s[1] and _valid_data(b) and _cooldown(id, "data", 250):
		_post(s[0], "data", a, b)


func _reset():
	token = 0
	controller = 0
	wearer = 0
	paired = false
	confirmed = 0
	request_for = 0
	consent_items = []
	remote_data = PackedByteArray()
	last_report = PackedByteArray()
	last_device_keys = []
	next_ui = 0


func left(id):
	if id == touch_from:
		_clear_touch()
	if room.host:
		for key in pending_touches.keys():
			if id == pending_touches[key][0] or id == pending_touches[key][1]:
				pending_touches.erase(key)
		if sessions.has(id):
			_drop(sessions[id], "队友已离开，遥控已结束")
		throttle.erase(id)
	if id in [controller, wearer]:
		_reset()
	if markers.has(id):
		_clear_pin(id)
	if target == id:
		target = 0
	next_ui = 0


func _event(msg):
	var op = msg[1]
	var a = msg[2]
	var b = msg[3]
	var c = msg[4]
	if op == "note" and a is String:
		_notify(a.left(80))
		return
	if not a is int:
		return
	if op == "touch_sound" and a in [0, 1]:
		room.interaction_voice(true, a == 1)
		return
	if op == "touch":
		if not c is int or not may_touch(a, room.me):
			return
		# A release during transit must never turn into an unprompted interaction.
		if b == 1 and touch_direct(room.me):
			_clear_touch()
			_apply_touch(a, c)
		else:
			_offer_touch(a, c)
		return
	if (
		op == "mark"
		and b is Vector2
		and b.is_finite()
		and c is int
		and c >= HELP
		and c < floorplan.patches.size()
		and a in range(1, 17)
		and not _racing()
		and not _racing(a)
	):
		_mark(a, b, c)
		return
	if op == "receive" and a in range(1, 17) and not _racing() and not _racing(a):
		var p = room.stage.player
		var before = p.stamina
		p.stamina = minf(p.stamina_limit, before + 10.)
		room.sent = -1000
		_notify(room.nickname(a) + " 送来补给  ·  体力 +%d" % ceili(p.stamina - before))
		return
	if op == "given" and a in range(1, 17):
		gift_ready = Time.get_ticks_msec() + GIFT_MS
		_notify("已给 " + room.nickname(a) + " 送去补给")
		return
	if op == "invite":
		if not b is int or not c is int or b == c or room.me not in [b, c] or a <= 0 or token:
			return
		if (room.me == b and request_for != c) or _racing(b) or _racing(c):
			return
		if room.me == c and room.device.play.remote_blocked:
			_submit("end", a)
			_notify("你已暂停游戏遥控，已拒绝此次邀请")
			return
		controller = b
		wearer = c
		token = a
		expires = Time.get_ticks_msec() + INVITE_MS
		target = b if room.me == c else c
		neighbors = []
		_notify(room.nickname(b) + " 请求遥控你的游戏玩具，请在协作菜单中确认" if room.me == c else "请求已发出，等待对方同意")
		return
	if not token or a != token:
		return
	if op == "end":
		_reset()
		_notify(b.left(80) if b is String else "遥控已结束")
		return
	if op == "active":
		if wearer == room.me and (confirmed != token or consent_items != _ids()):
			_end()
			return
		paired = true
		next_report = 0
		last_report = PackedByteArray()
		_notify("游戏遥控已连接，双方可随时撤回")
		return
	if not paired:
		return
	if op == "data" and controller == room.me and _valid_data(b):
		remote_data = b
		next_ui = 0
	if op == "set" and wearer == room.me and confirmed == token and b is int and c is int:
		if _ids() != consent_items or _check(controller, wearer) != "":
			_end()
			return
		_switch(b, c)


func _switch(i, mode):
	if i < 0 or i >= 4 or mode < 0 or mode > 4:
		return
	var m = _devices()[i]
	if not m:
		return
	if not room.device.play.change(m, room.stage.player.MOTOR_SLOTS[i], mode):
		_notify("你已暂停游戏遥控" if room.device.play.remote_blocked else "游戏玩具电量不足")
		return
	next_report = Time.get_ticks_msec() + 300
	next_ui = 0


func _request():
	if token:
		if wearer != room.me or paired or Time.get_ticks_msec() >= expires:
			return
		if _check(controller, wearer) != "":
			_end()
			return
		confirmed = token
		consent_items = _ids()
		_submit("accept", token)
	elif target and _check(room.me, target) == "":
		request_for = target
		_submit("ask", target)


func _end():
	if not token:
		return
	var old = token
	var active = paired
	_reset()
	_submit("end", old)
	_notify("已撤回授权，遥控已结束" if active else "已取消邀请")


func _choose(mode):
	if not paired or controller != room.me or selected_slot < 0 or _check(controller, wearer) != "":
		return
	var now = Time.get_ticks_msec()
	if now < local_set_ready:
		return
	local_set_ready = now + 520
	_submit("set", token, selected_slot, mode)


func _mark(id, pos, idx):
	if markers.has(id):
		_clear_pin(id)
	var help = idx == HELP
	var title = "求助" if help else "集合"
	var here = floorplan.location_at(pos)
	markers[id] = [pos, Time.get_ticks_msec() + MARK_MS, title, null]
	_notify(room.nickname(id) + " · " + title + " · " + here + "  （M 查看）")


func _clear_pin(id):
	if is_instance_valid(markers[id][3]):
		markers[id][3].queue_free()
	markers.erase(id)


func _pins(now):
	var atlas = room.atlas
	for id in markers.keys():
		var data = markers[id]
		if now >= data[1] or not room.states.has(id) or _racing() or _racing(id):
			_clear_pin(id)
			continue
		if not is_instance_valid(atlas) or not atlas.opened or not is_instance_valid(atlas.pic):
			continue
		var pin = data[3]
		if not is_instance_valid(pin):
			pin = room.widget(
				atlas.pic, Label.new(), 0, 0, 137, 27, "", 16, "ffc189" if data[2] == "求助" else "88ebcd"
			)
			pin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pin.text = "▼ P%d  %s" % [id, data[2]]
			pin.z_index = 4
			data[3] = pin
		var p = (data[0] - atlas.origin) * atlas.ratio - pin.size * .5
		p.y -= 25.
		pin.position = p.clamp(Vector2.ZERO, (atlas.pic.size - pin.size).max(Vector2.ZERO))


func _signal_here(index):
	var now = Time.get_ticks_msec()
	if _racing():
		return
	if now < next_mark:
		_notify("请在 %d 秒后再发送信号" % ceili((next_mark - now) / 1000.))
		return
	next_mark = now + 4000
	_submit("mark", index)


func _gift():
	if target and not _racing() and not _racing(target) and room.near(room.me, target) and _hands_free(room.me):
		_submit("gift", target)


func _show_map():
	if not is_instance_valid(room.atlas):
		return
	close_view()
	if not room.atlas.opened:
		room.atlas.toggle()
	_pins(Time.get_ticks_msec())


func _layout():
	if not is_instance_valid(card):
		return
	var screen = get_viewport().get_visible_rect().size
	card.scale = Vector2.ONE * clampf(minf((screen.x - 24) / SIZE.x, (screen.y - 24) / SIZE.y), .01, 1.18)
	card.position = ((screen - SIZE * card.scale) * .5).round()
	for pick in [devices, target_pick, places]:
		pick.get_popup().max_size = Vector2i(screen - Vector2(12, 20))


func _label(x, y, w, h, text, sz = 17, color = "bbcdea"):
	var label = room.widget(card, Label.new(), x, y, w, h, text, sz, color)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _button(x, y, w, h, text, cb, gold = false):
	var btn = room.button(card, x, y, w, h, text, cb)
	btn.add_theme_font_size_override("font_size", 18)
	_style(btn, gold)
	return btn


func _style(btn, gold):
	room.paint_button(btn, gold)
	var dim = StyleBoxFlat.new()
	dim.bg_color = Color("232e44")
	dim.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("disabled", dim)
	btn.add_theme_color_override("font_disabled_color", Color("8793ab"))


func _picker(x, y, w):
	var b = room.widget(card, OptionButton.new(), x, y, w, 42, "", 17)
	b.fit_to_longest_item = false
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.get_popup().add_theme_font_override("font", room.font)
	b.get_popup().add_theme_font_size_override("font_size", 17)
	b.get_popup().add_theme_constant_override("v_separation", 10)
	_style(b, false)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var shape = b.get_theme_stylebox(state).duplicate()
		shape.content_margin_left = 12
		shape.content_margin_right = 12
		b.add_theme_stylebox_override(state, shape)
	return b


func _line(y):
	var c = ColorRect.new()
	card.add_child(c)
	c.position = Vector2(26, y)
	c.size = Vector2(SIZE.x - 52, 1)
	c.color = Color("465573")
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build():
	holder = CanvasLayer.new()
	add_child(holder)
	holder.layer = 121
	var shade = ColorRect.new()
	holder.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("070a16a8")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	card = Panel.new()
	holder.add_child(card)
	card.size = SIZE
	var style = StyleBoxFlat.new()
	style.bg_color = Color("141b2b")
	style.border_color = Color("cfa476")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	card.add_theme_stylebox_override("panel", style)
	_label(26, 11, 220, 46, "队友协作", 26, "ffdfaa")
	_button(418, 16, 130, 39, "查看地图", _show_map)
	_button(560, 16, 108, 39, "关闭" if room.touch_ui else "关闭  F9", close_view)
	_line(69)
	_label(26, 80, 102, 30, "地图信号", 19, "f2f4ff")
	_label(143, 80, 520, 30, "标记保留 18 秒，限时赛选手不可见", 16)
	places = _picker(26, 118, 288)
	for i in floorplan.patches.size():
		places.add_item(floorplan.patches[i].name, i)
	gather = _button(325, 118, 155, 42, "标记集合点", func(): _signal_here(places.selected))
	help = _button(491, 118, 177, 42, "在此求助", _signal_here.bind(HELP), true)
	_line(175)
	_label(26, 190, 155, 32, "附近队友", 19, "f2f4ff")
	_label(143, 190, 519, 32, "每分钟可送一次，队友恢复 10 点体力", 16)
	target_pick = _picker(26, 228, 396)
	target_pick.item_selected.connect(
		func(i):
			target = target_pick.get_item_id(i)
			next_ui = 0
	)
	supply = _button(435, 228, 233, 42, "赠送补给", _gift)
	_line(286)
	_label(26, 296, 128, 34, "游戏遥控", 19, "f2f4ff")
	_label(143, 296, 520, 34, "双方同意后生效，离太远自动断开", 16)
	link_label = _label(26, 335, 340, 42, "", 17, "80e2cd")
	primary = _button(370, 335, 144, 42, "请求遥控", _request, true)
	cancel = _button(524, 335, 144, 42, "取消请求", _end)
	devices = _picker(26, 392, 310)
	devices.item_selected.connect(
		func(i):
			selected_slot = devices.get_item_id(i)
			next_ui = 0
	)
	device_label = _label(349, 392, 319, 42, "", 17, "ffdfaa")
	for i in MODES.size():
		modes.append(_button(26 + i * 131, 448, 118, 43, MODES[i], _choose.bind(i)))
	_line(508)
	result = _label(26, 519, 642, 46, "", 17, "cae0fc")
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func open_menu():
	if opened or not room.me or room.loading:
		return
	if not is_instance_valid(card):
		_build()
	room.stage.player._release_controls()
	room.stage.player.techniques.cancel_input()
	opened = true
	holder.show()
	_layout()
	neighbors = []
	_targets(true)
	last_device_keys = []
	_refresh(Time.get_ticks_msec())


func close_view():
	if not opened:
		return
	opened = false
	for picker in [target_pick, places, devices]:
		if is_instance_valid(picker):
			picker.get_popup().hide()
	holder.hide()


func _targets(force = false):
	var list = []
	for id in room.states:
		if id != room.me and not _racing(id) and room.near(room.me, id):
			list.append(id)
	list.sort()
	if not force and list == neighbors:
		return
	neighbors = list
	if target not in list:
		target = list[0] if list else 0
	target_pick.get_popup().hide()
	target_pick.clear()
	for id in list:
		var label = room.nickname(id)
		if label != "P%d" % id:
			label = "P%d  " % id + label
		target_pick.add_item(label, id)
		if id == target:
			target_pick.select(target_pick.item_count - 1)
	if not list:
		target_pick.add_item("附近暂无队友", 0)


func _display_data():
	var data = remote_data if controller == room.me else _read()
	var keys = []
	if _valid_data(data):
		for i in 4:
			if data[i * 2]:
				keys.append(i)
	if last_device_keys != keys or not devices.item_count or devices.get_meta("wearer", -1) != wearer:
		last_device_keys = keys
		devices.set_meta("wearer", wearer)
		devices.get_popup().hide()
		devices.clear()
		if selected_slot not in keys:
			selected_slot = keys[0] if keys else -1
		for idx in keys:
			devices.add_item(
				("对方" if controller == room.me else "自己") + " · " + ["震动乳环", "跳蛋 1", "跳蛋 2", "跳蛋 3"][idx], idx
			)
			if selected_slot == idx:
				devices.select(devices.item_count - 1)
		if not keys:
			devices.add_item("等待同步" if controller == room.me else "身上暂无设备", 0)
	devices.disabled = keys.is_empty()
	var mode = -1
	var energy = 0
	if selected_slot in keys:
		mode = int(data[selected_slot * 2]) - 1
		energy = data[selected_slot * 2 + 1]
		device_label.text = "模式  %s     ·     电量 %d%%" % [MODES[mode], energy]
	else:
		device_label.text = "获得授权后显示对方设备" if not paired else "正在同步电量"
	for i in modes.size():
		var btn = modes[i]
		var active = (
			paired and controller == room.me and selected_slot in keys and not _racing() and not _racing(wearer)
		)
		btn.disabled = not active or mode == i or (energy == 0 and i != 0)
		if btn.get_meta("current", false) != (mode == i):
			btn.set_meta("current", mode == i)
			btn.text = ("✓ " if mode == i else "") + MODES[i]


func _refresh(now):
	_targets()
	var limited = _racing()
	places.disabled = limited
	gather.disabled = limited or now < next_mark
	help.disabled = gather.disabled
	target_pick.disabled = limited or token != 0 or not neighbors
	supply.disabled = limited or not target or _racing(target) or not _hands_free(room.me) or now < gift_ready
	supply.text = "补给冷却  %d 秒" % ceili((gift_ready - now) / 1000.) if now < gift_ready else "赠送补给"
	var own = wearer == room.me
	var problem = _check(room.me, target) if target else "请靠近一名队友"
	primary.text = "同意授权" if token and own else "请求遥控"
	primary.disabled = limited or paired or (token != 0 and not own) or (not token and problem != "")
	cancel.text = "撤回授权" if paired else ("拒绝" if own else "取消请求")
	cancel.disabled = not token
	if limited:
		link_label.text = "参赛中不可遥控"
	elif paired:
		link_label.text = ("已授权给 " + room.nickname(controller)) if own else ("正在遥控 " + room.nickname(wearer))
	elif token:
		link_label.text = ("请求控制你的设备" if own else "等待对方同意") + " · %d 秒" % maxi(0, ceili((expires - now) / 1000.))
	else:
		link_label.text = problem if problem else "可请求遥控"
	_display_data()
	if now < prompt_until:
		result.text = prompt
	elif limited:
		result.text = "你正在参加限时赛，结束后可使用协作功能。"
	elif paired:
		result.text = "只控制游戏玩具。关闭面板后授权仍有效，双方随时可撤回。"
	elif token:
		result.text = "同意后，对方只能调节游戏玩具，不能控制实体设备。" if own else "等待队友确认，20 秒后自动取消。"
	else:
		result.text = "选好队友后点“请求遥控”，对方在协作菜单里确认。"


func _process(_dt):
	if not room.me or room.loading or not is_instance_valid(room.stage):
		return
	var now = Time.get_ticks_msec()
	if now >= next_server:
		next_server = now + 250
		_touch_tick(now)
		if room.host:
			for id in sessions.keys():
				var s = sessions.get(id, [])
				if s.is_empty() or id != s[0]:
					continue
				if not s[3] and now >= s[4]:
					_drop(s, "遥控请求已过期")
				elif _check(s[0], s[1]) != "" or _equipped(s[1]) != s[5]:
					_drop(s, "已断开遥控")
		if token and wearer == room.me and paired:
			if room.device.play.remote_blocked or _ids() != consent_items or _racing() or _racing(controller):
				_end()
			elif now >= next_report:
				next_report = now + CHARGE_MS
				var data = _read()
				if data != last_report:
					last_report = data
					_submit("data", token, data)
		if not markers.is_empty():
			_pins(now)
	if opened and now >= next_ui:
		if room.typing or room.leaving.visible or room.orig.trying or get_tree().paused:
			close_view()
			return
		next_ui = now + 140
		_refresh(now)
