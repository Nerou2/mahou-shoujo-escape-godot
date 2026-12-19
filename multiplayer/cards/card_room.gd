extends Node
const Rules = preload("res://multiplayer/cards/card_round.gd")
const UI = preload("res://multiplayer/cards/card_ui.gd")
const Guard = preload("res://multiplayer/room/room_input.gd")
const KEY = "cards41"
const GRACE = 30000
const RESULT = 45000

var room
var ui
var opened = false
var epoch = 0
var desk = {"mode": 0, "stage": "", "users": [], "scores": {}}
var view = {}
var due = 0
var now_wait = 0

# Server-owned state, never included in a room-wide snapshot.
var game
var mode = 0
var users = []
var tickets = {}
var aliases = {}
var away = {}
var frozen_at = 0
var settled = false
var timeout_at = 0


func setup(source):
	room = source
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func supported():
	return room.host or room.net.updated41.has(1)


func occupied():
	return mode != 0 if room.host else desk.mode != 0


func seated(id):
	return id in users if room.host else id in desk.users


func available():
	return (
		supported()
		and desk.stage == "waiting"
		and room.me not in desk.users
		and desk.users.size() < Rules.capacity(desk.mode)
	)


func reserve_for(token):
	for id in away:
		if tickets.get(id) == token:
			return id
	return 0


func _panel():
	if not is_instance_valid(ui):
		ui = UI.new()
		add_child(ui)
		ui.setup(self)


func _show():
	if opened:
		return
	if room.typing:
		room.close_chat()
	room.close_extensions()
	if room.viewer.opened:
		room.viewer.close_view()
	if room.atlas.opened:
		room.atlas.close_view()
	room.panel.hide()
	room.wheel.hide()
	room.holding = 0
	Guard.pause_chat(room, room.guard)
	opened = true
	_panel()
	ui.show()
	set_process(true)


func open_menu():
	if room.in_shadow() or room.dungeon or room.loading:
		return
	if not supported():
		room.message("房主需更新到 0.3.17 才能开牌桌")
		return
	_show()
	ui.show_current()
	request("peek")


func close_view():
	if not opened:
		return
	if seated(room.me) and not room.loading and not room.in_shadow():
		return
	opened = false
	now_wait = 0
	if is_instance_valid(ui):
		ui.shutdown()
	Guard.resume_chat(room)
	if not room.host or not mode:
		set_process(false)


func back():
	if opened:
		ui.back()


func guard(e):
	if not e is InputEventKey:
		return false
	if ui.picking:
		return false
	if e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		back()
	return true


func _process(_delta):
	if not is_instance_valid(room) or room.loading or not room.me or room.dungeon:
		return
	var now = Time.get_ticks_msec()
	if room.host and mode:
		_tick(now)
	if opened:
		if now_wait and now >= now_wait:
			now_wait = 0
			request("peek")
			ui.note("已重新获取牌桌状态")
		ui.tick(now)


func request(op, arg = 0):
	if not supported() or room.in_shadow() or room.dungeon:
		return
	if op in ["open", "join", "start", "leave", "act", "fold", "back"]:
		if now_wait:
			return
		now_wait = Time.get_ticks_msec() + 5000
	if room.host:
		_command(room.me, epoch, op, arg)
	elif not room.send(1, [KEY, epoch, op, arg]):
		now_wait = 0
		if opened:
			ui.note("发送失败，请检查连接")


func play(op, arg = 0):
	if not view:
		return
	request("act", [view.step, op, arg])


func receive(id, m):
	if m.size() != 4 or not m[1] is int or not m[2] is String or room.in_shadow() or room.dungeon:
		return
	if room.host:
		if room.net.updated41.has(id) and room.peers.has(id):
			_command(id, m[1], m[2], m[3])
	elif id == 1 and supported() and m[1] >= epoch:
		_client(m[1], m[2], m[3])


func _send(id, op, payload):
	if id == room.me:
		_client(epoch, op, payload)
	elif room.net.updated41.has(id):
		room.send(id, [KEY, epoch, op, payload])


func _client(key, op, arg):
	if op == "error" and arg is String:
		now_wait = 0
		if opened:
			ui.note(arg)
		else:
			room.message(arg)
	elif op == "desk" and arg is Dictionary and arg.has_all(["mode", "stage", "users", "scores"]):
		var old = desk
		epoch = key
		desk = arg
		if desk.stage != "play" and desk.stage != "result":
			view = {}
		if desk.stage == "waiting" and room.me in desk.users:
			now_wait = 0
			_show()
			ui.waiting()
		elif room.me not in desk.users:
			if opened:
				ui.changed()
			if available() and old.stage != "waiting":
				room.message(Rules.NAMES[desk.mode] + " 已开桌 · 点上方「加入牌桌」入座")
		if is_instance_valid(room.quick_menu):
			room.quick_menu.last_status.clear()
	elif (
		op == "hand"
		and arg is Dictionary
		and arg.has_all(["mode", "phase", "step", "left", "hand", "seats"])
		and room.me in arg.seats
	):
		epoch = key
		now_wait = 0
		due = Time.get_ticks_msec() + arg.left
		view = arg
		_show()
		ui.show_hand()
	elif (
		op == "returned"
		and arg is Array
		and arg.size() == 3
		and arg[0] is int
		and arg[1] is int
		and arg[2] is String
	):
		now_wait = 0
		view = {}
		desk.users.erase(room.me)
		close_view()
		var text = arg[2]
		if arg[0] < 0:
			# The host only sends this after the result screen is dismissed.
			room.apply_admin("replace", 5)
			room.states[room.me] = room.snapshot()
			room.sent = -1000
			if not room.host:
				# Losing successive rounds may leave identical equipment. Force one full frame to acknowledge it.
				room.net.last_frame.erase(room.me)
				room.net.sync()
			text += " · 已换上蓝色绳缚"
			if room.host:
				room.net.card_due.erase("host")
		if text:
			room.message(text)
			room.append_history("系统  " + text)


func _error(id, why):
	_send(id, "error", why)


func _ticket(id):
	return "host" if id == room.me else room.net.secrets.get(id, "")


func _scores():
	var s = {}
	for id in room.net.profiles:
		s[id] = room.net.wolf_scores.get(_ticket(id), 0)
	return s


func _desk():
	return {
		"mode": mode,
		"stage": "result" if settled else ("play" if game else ("waiting" if mode else "")),
		"users": users.duplicate(),
		"scores": _scores()
	}


func _publish(one = 0):
	var d = _desk()
	if one:
		_send(one, "desk", d)
		return
	_send(room.me, "desk", d)
	for id in room.peers:
		if not away.has(id):
			_send(id, "desk", d)


func _private(id, now):
	if id not in users or away.has(id) or not game:
		return
	var v = game.view_for(id, now)
	v.names = aliases.duplicate()
	v.offline = away.keys()
	if away:
		v.left = maxi(0, away.values().min() - now)
	elif settled:
		v.left = maxi(0, timeout_at - now)
		v.scores = {}
		for j in game.seats:
			v.scores[j] = room.net.wolf_scores.get(tickets[j], 0)
	_send(id, "hand", v)


func _update(now):
	if not game:
		return
	var finished = game.phase == "result" and not settled
	if finished:
		settled = true
		timeout_at = now + RESULT
		# One award per identity. Use exactly the same keys as the wolf scoreboard.
		for id in game.seats:
			var key = tickets[id]
			var value = game.deltas[id]
			room.net.wolf_scores[key] = room.net.wolf_scores.get(key, 0) + value
			if value < 0:
				room.net.card_due[key] = value
		for id in away:
			users.erase(id)
		away.clear()
		frozen_at = 0
		_publish()
	for id in users:
		_private(id, now)
	if finished and not users:
		_clear()


func _check(id):
	if room.in_shadow() or room.dungeon or room.loading:
		return "请先回到大厅"
	if (
		room.expedition.active
		or room.activities.mode
		or room.activities.offer_owner
		or room.activities.event_choice
	):
		return "请先结束组队或大厅活动"
	if not room.states.has(id) or room.down_now(id) or room.states[id][9] >= 0:
		return "请先恢复行动并结束挣扎"
	if room.tether.other(id):
		return "请先结束牵引"
	if room.channels.has(id) or room.channels.values().any(func(event): return event[0] == id):
		return "请先完成当前互动"
	return ""


func _sit(id):
	users.append(id)
	tickets[id] = _ticket(id)
	aliases[id] = room.nickname(id)
	_publish()


func _command(id, key, op, arg):
	var now = Time.get_ticks_msec()
	if op == "peek":
		_publish(id)
		if game and id in users:
			_private(id, now)
		return
	if key != epoch:
		_error(id, "牌桌已经更新，请重新选择")
		_publish(id)
		return
	if op == "open":
		if mode or not arg is int or arg not in [1, 2, 3]:
			return _error(id, "本房间已有牌桌")
		if room.net.rules[0] < Rules.minimum(arg):
			return _error(id, "房间人数上限过低")
		var why = _check(id)
		if why:
			return _error(id, why)
		epoch += 1
		mode = arg
		set_process(true)
		_sit(id)
		return
	if op == "join":
		if not mode or game or id in users or users.size() >= Rules.capacity(mode):
			return _error(id, "牌桌已满或已经开局")
		var why = _check(id)
		if why:
			return _error(id, why)
		_sit(id)
		return
	if not mode or id not in users or tickets[id] != _ticket(id):
		return _error(id, "未在牌桌中")
	if op == "leave" and not game:
		_return(id)
		return
	if op == "start" and not game:
		if users[0] != id or users.size() < Rules.minimum(mode):
			return _error(id, "请等玩家到齐，由开桌者开始")
		for j in users:
			var why = _check(j)
			if why:
				return _error(id, aliases[j] + " · " + why)
		game = Rules.new()
		if not game.deal(mode, users, now):
			game = null
			return _error(id, "人数不符合开局条件")
		_publish()
		_update(now)
		return
	if op == "back" and settled:
		_return(id)
		return
	if not game or settled:
		return _error(id, "牌桌阶段已变化")
	if away:
		return _error(id, "等待断线玩家重连")
	if op == "fold":
		game.forfeit(id, now)
	elif op == "act" and arg is Array and arg.size() == 3 and arg[1] is String:
		var failure = game.move(id, arg[0], arg[1], arg[2], now)
		if failure:
			return _error(id, failure)
	else:
		return _error(id, "无效操作")
	_update(now)


func _return(id):
	var delta = game.deltas.get(id, 0) if game else 0
	var total = room.net.wolf_scores.get(tickets[id], 0)
	users.erase(id)
	var note = "已离开牌桌"
	if settled:
		note = "已回大厅 · 本局 %+d 分 · 本房 %d 分" % [delta, total] if delta else "已回大厅 · 和局 · 本房 %d 分" % total
	if not game:
		tickets.erase(id)
		aliases.erase(id)
	_send(id, "returned", [delta, total, note])
	if users.is_empty():
		_clear()
	else:
		_publish()


func _clear():
	mode = 0
	game = null
	users.clear()
	away.clear()
	tickets.clear()
	aliases.clear()
	settled = false
	frozen_at = 0
	timeout_at = 0
	epoch += 1
	_publish()
	if not opened:
		set_process(false)


func left(id):
	if not room.host or not mode:
		return
	if id not in users:
		_publish()
		return
	if not game or settled:
		users.erase(id)
		if not game:
			aliases.erase(id)
			tickets.erase(id)
		if not users:
			_clear()
		else:
			_publish()
		return
	var now = Time.get_ticks_msec()
	if not away:
		frozen_at = now
	away[id] = now + GRACE
	_update(now)


func joined(id):
	if not room.host:
		return
	var token = _ticket(id)
	if away.has(id) and tickets[id] == token:
		away.erase(id)
		aliases[id] = room.nickname(id)
		var now = Time.get_ticks_msec()
		if not away:
			game.deadline += now - frozen_at
			frozen_at = 0
		_publish()
		_update(now)
		return
	if room.net.card_due.has(token):
		if room.net.updated41.has(id):
			_send(id, "returned", [room.net.card_due[token], room.net.wolf_scores.get(token, 0), "上局结算"])
		else:
			room.send(id, ["room_admin", "replace", 5])
			room.net.card_due.erase(token)
	if mode:
		_publish()


func received_pose(id, s):
	if not room.net.card_due or (id in users and settled):
		return
	var token = _ticket(id)
	if not room.net.card_due.has(token):
		return
	for item in s[4]:
		if item[1] == 24 and item[4] == 4:
			room.net.card_due.erase(token)
			return


func _tick(now):
	if not game:
		return
	if settled:
		if now >= timeout_at:
			for id in users.duplicate():
				_return(id)
	elif away:
		for id in away:
			if now >= away[id]:
				game.forfeit(id, now)
				_update(now)
				return
	elif game.timeout(now):
		_update(now)
