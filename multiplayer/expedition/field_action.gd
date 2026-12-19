extends RefCounted

# Only the two held slots can supply an action. Custody, ground transfers
# and remote pickups are accounted for by WorldLoot's per-item authority.
const Items = preload("res://multiplayer/expedition/field_items.gd")
const Equip = preload("res://multiplayer/expedition/field_equip.gd")
const UI = preload("res://multiplayer/room/room_menu.gd")
const OP = "gear24"
const WIDTH = 596.
const TOO_FAR = "请靠近队友，中间不能隔着墙或门"
const NO_ITEM = "请把抽屉里找到的道具拿在手里"
var team
var room
var bag
var seed
var opened = false
var shade
var card
var hands = []
var previous
var following
var who
var info
var slots = []
var choices = []
var selected = 0
var hand = 0
var next_tick = 0
var next_click = 0
var notice = ""
var notice_until = 0
var local_pending = {}
var pending = {}
var held = {}
var announced = [0, 0]
var last_ask = {}
var local_sequence = 0
var serial = 0
var applied = 0
var hand_dirty = true
const ClothLayer = preload("res://multiplayer/display/cloth_portrait.gd")
const Wardrobe = preload("res://multiplayer/room/wardrobe.gd")
var cloth_users = {}
var cloth_queued = false


func setup(expedition):
	team = expedition
	room = team.room
	bag = team.player.inventory
	seed = team.stage.coop_seed
	bag.changed.connect(_dirty)
	var command = team.stage.get_node_or_null("Overlay/Location/CommandPanel")
	if is_instance_valid(command):
		ClothLayer.sync_local(command, team.player.body)
	team.player.body.equipment_changed.connect(_queue_cloth)
	_queue_cloth()


func _queue_cloth():
	if cloth_queued:
		return
	cloth_queued = true
	_sync_cloth.call_deferred()


func _sync_cloth():
	cloth_queued = false
	if (
		not is_instance_valid(team)
		or not is_instance_valid(team.player)
		or not team.is_inside_tree()
		or team.returning
	):
		return
	var body = team.player.body
	var enabled = Wardrobe.cloth_item(body.binding_at(&"mouth"))
	if cloth_users.has(room.me) == enabled:
		return
	var command = team.stage.get_node_or_null("Overlay/Location/CommandPanel")
	if is_instance_valid(command):
		ClothLayer.sync_local(command, body)
	_set_cloth(room.me, enabled)
	if not room.host and room.net.updated36.has(1):
		room.send(1, [OP, seed, "cloth36", room.me, enabled])


func _set_cloth(id, enabled):
	if cloth_users.has(id) == enabled:
		return
	if enabled:
		cloth_users[id] = true
	else:
		cloth_users.erase(id)
	if room.host:
		for peer in room.peers:
			if peer != id and room.net.updated36.has(peer):
				room.send(peer, [OP, seed, "cloth36", id, enabled])
	if team.help.opened and team.help.selected == id:
		team.help._page(0)


func joined(id):
	if not room.host or not room.net.updated36.has(id):
		return
	for who_ in cloth_users:
		if who_ != id:
			room.send(id, [OP, seed, "cloth36", who_, true])


func _dirty():
	hand_dirty = true
	next_tick = 0


func _item(index):
	if index not in [1, 2] or not bag.slot_enabled(index):
		return null
	var it = bag.item_at(index)
	if Items.token(it) <= 0 or Items.remaining(it) <= 0:
		return null
	return it


func _first():
	if _item(bag.selected):
		return bag.selected
	if _item(1):
		return 1
	return 2 if _item(2) else 0


func has_supply():
	return _first() != 0


func caption():
	var item = _item(_first())
	return ("使用道具" if team.mobile else "Y 捆绑") + " · " + str(Items.remaining(item))


func _hands():
	return [Items.token(_item(1)), Items.token(_item(2))]


func _announce():
	hand_dirty = false
	var now = _hands()
	if now == announced:
		return
	announced = now
	if not room.host:
		room.send(1, [OP, seed, "held", now[0], now[1]])


func is_pending(id, token):
	return (
		(pending.has(id) and pending[id].token == token)
		or (id == room.me and local_pending.get("token", 0) == token)
	)


func _near(a, b):
	if a == b or not room.states.has(a) or not room.states.has(b):
		return false
	return not room.states[a][8] and not room.states[b][8] and room.near(a, b, 65.)


func _nearby():
	var result = []
	for id in room.states:
		if _near(room.me, id):
			result.append(id)
	result.sort_custom(
		func(a, b):
			return (
				room.position_of(room.me).distance_squared_to(room.position_of(a))
				< room.position_of(room.me).distance_squared_to(room.position_of(b))
			)
	)
	return result


func _name(kind, key):
	if kind < 0 or kind >= Equip.GROUPS.size():
		return ""
	for choice in Equip.GROUPS[kind]:
		if choice[0] == key:
			return choice[1]
	return ""


func _tell(text):
	notice = text
	notice_until = Time.get_ticks_msec() + 2300
	next_tick = 0
	room.message(text)


func _choose(index):
	var now = Time.get_ticks_msec()
	if not opened or local_pending or now < next_click or index < 0 or index >= choices.size():
		return
	if not _near(room.me, selected):
		_tell(TOO_FAR)
		return
	var item = _item(hand)
	if not item or item != displayed:
		_tell("手持道具已变化，请重新选择")
		return
	var kind = Items.kind(item)
	var token = Items.token(item)
	var key = String(choices[index][0])
	if _name(kind, key).is_empty():
		return
	local_sequence += 1
	next_click = now + 205
	local_pending = {
		"seq": local_sequence,
		"hand": hand,
		"item": item,
		"kind": kind,
		"token": token,
		"expiry": now + 8000,
		"dst": selected
	}
	_announce()
	if room.host:
		_request(room.me, local_sequence, selected, kind, token, key, now)
	else:
		room.send(1, [OP, seed, "use", local_sequence, selected, kind, token, key])
	next_tick = 0


func _result(src, seq, error):
	if src != room.me:
		if room.peers.has(src):
			room.send(src, [OP, seed, "result", seq, error])
		return
	if local_pending.get("seq", -1) != seq:
		return
	var tx = local_pending
	local_pending = {}
	if not error.is_empty():
		_tell(error)
		return
	if tx.kind != Equip.DEVICE:
		room.play_tension()
	var muffled = (
		tx.kind in [Equip.GAG, Equip.CLOTH] or (room.states.has(tx.dst) and "mouth" in room.states[tx.dst][4])
	)
	room.interaction_voice(tx.kind == Equip.DEVICE, muffled)
	# The equipped actor accepted this exact request. If it also caused an
	# immediate drop, the shared pickup already owns the updated use count.
	var it = tx.item
	var left = 0
	if Items.token(it) == tx.token and Items.remaining(it) > 0:
		it.uses_spent += 1
		left = Items.remaining(it)
		if left == 0:
			var index = bag._contents.find(it)
			if index >= 0:
				bag.remove_at(index)
			index = bag.pockets.find(it)
			if index >= 0:
				bag.pockets[index] = null
			index = bag.thighs.find(it)
			if index >= 0:
				bag.thighs[index] = null
				bag.thigh_load_changed.emit(bag.thigh_count())
		bag.changed.emit()
	team.last_send = 0
	_tell(Items.LABELS[tx.kind] + ("已使用，剩余 %d 次" % left if left else "已用完"))
	if not has_supply():
		close_view()


func _request(src, seq, dst, kind, token, key, now):
	if not room.host or seq <= last_ask.get(src, 0):
		return
	last_ask[src] = seq
	if pending.has(src):
		return _result(src, seq, "正在处理上一次操作")
	if not _near(src, dst):
		return _result(src, seq, TOO_FAR)
	if _name(kind, key).is_empty():
		return _result(src, seq, "部位不可用")
	var hand_ids = _hands() if src == room.me else held.get(src, [])
	if token <= 0 or token not in hand_ids or not team.stock.field_available(src, kind, token):
		return _result(src, seq, NO_ITEM)
	if (
		kind == Equip.CLOTH
		and (
			src != room.me and not room.net.updated36.has(src) or dst != room.me and not room.net.updated36.has(dst)
		)
	):
		return _result(src, seq, "白布口塞需要双方更新至 0.3.12")
	if kind == Equip.DEVICE and not Equip.hands_in(room.states[dst][4]):
		return _result(src, seq, "需要先捆住对方的手部")
	serial += 1
	var ticket = serial
	pending[src] = {
		"seq": seq, "dst": dst, "ticket": ticket, "kind": kind, "token": token, "key": key, "expiry": now + 5300
	}
	if dst == room.me:
		_finish(src, ticket, _equip(src, kind, key))
	else:
		room.send(dst, [OP, seed, "apply", ticket, src, kind, key])


func _equip(src, kind, key):
	if team.stage.coop_at_exit or not _near(src, room.me):
		return TOO_FAR
	var why = Equip.problem(team.player.body, kind, key)
	if why:
		return why
	if not Equip.apply(team.player, kind, key):
		return "当前部位不能使用该道具"
	room.states[room.me] = team._snapshot()
	team.last_send = 0
	var item_name = Items.LABELS[kind]
	var detail = _name(kind, key)
	room.message(room.nickname(src) + " 使用了" + item_name + (" · " + detail if detail != item_name else ""))
	return ""


func _finish(src, ticket, error):
	if not pending.has(src) or pending[src].ticket != ticket:
		return
	var tx = pending[src]
	if error.is_empty():
		var spent = team.stock.field_spend(src, tx.kind, tx.token)
		if not spent and src != room.me:
			error = "手持道具已变化"
	if (
		error.is_empty()
		and tx.kind in [Equip.ROPE, Equip.LEATHER]
		and tx.key in ["wrist", "palm", "fingers", "mid_forearm", "below_elbow", "armbinder", "upper_rope"]
	):
		if is_instance_valid(room.tether):
			room.tether.expect_bind(src, tx.dst)
	pending.erase(src)
	_result(src, tx.seq, error)


func receive(id, msg):
	if msg[0] != OP:
		return false
	if msg.size() < 4 or msg[1] != seed or not msg[2] is String or not msg[3] is int:
		return true
	var n = msg[3]
	if msg[2] == "cloth36":
		if msg.size() != 5 or not msg[4] is bool or n < 1 or n > 16 or n == room.me:
			return true
		if not room.net.updated36.has(id):
			return true
		if (room.host and n == id) or (not room.host and id == 1):
			_set_cloth(n, msg[4])
		return true
	if room.host:
		if msg[2] == "held" and msg.size() == 5 and msg[4] is int:
			held[id] = [n, msg[4]]
		elif (
			msg[2] == "use"
			and msg.size() == 8
			and msg[4] is int
			and msg[5] is int
			and msg[6] is int
			and msg[7] is String
			and msg[7].length() < 32
		):
			_request(id, n, msg[4], msg[5], msg[6], msg[7], Time.get_ticks_msec())
		elif msg[2] == "ack" and msg.size() == 6 and msg[4] is int and msg[5] is String:
			var src = msg[4]
			if pending.has(src) and pending[src].dst == id:
				_finish(src, n, msg[5].left(44))
	elif id == 1:
		if (
			msg[2] == "apply"
			and msg.size() == 7
			and n > applied
			and msg[4] is int
			and msg[5] is int
			and msg[6] is String
			and not _name(msg[5], msg[6]).is_empty()
		):
			applied = n
			var reason = _equip(msg[4], msg[5], msg[6])
			room.send(1, [OP, seed, "ack", n, msg[4], reason])
		elif msg[2] == "result" and msg.size() == 5 and msg[4] is String:
			_result(room.me, n, msg[4].left(44))
	return true


func left(id):
	cloth_users.erase(id)
	held.erase(id)
	last_ask.erase(id)
	pending.erase(id)
	for src in pending.keys():
		if pending[src].dst == id:
			_finish(src, pending[src].ticket, "队友离开了副本")


func tick(now):
	if hand_dirty:
		_announce()
	if now < next_tick:
		return
	next_tick = now + 135
	if room.host and pending:
		for src in pending.keys():
			if now >= pending[src].expiry:
				_finish(src, pending[src].ticket, "队友没有回应")
	if local_pending and now >= local_pending.expiry:
		local_pending = {}
		_tell("操作超时，请重新选择")
	if not opened:
		return
	if team.stage.coop_at_exit or not has_supply() or team.stage.get_tree().paused:
		close_view()
		return
	_refresh()


var displayed


func _button(x, y, w, h, caption, cb):
	var b = room.button(card, x, y, w, h, caption, cb)
	b.add_theme_font_size_override("font_size", 17)
	room.paint_button(b, false)
	return b


func _build():
	shade = ColorRect.new()
	room.layer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("070c186b")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(_outside)
	card = Panel.new()
	shade.add_child(card)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", UI.style("141e30", "7e90b1", 1, 12))
	room.widget(card, Label.new(), 23, 10, 380, 46, "对队友使用道具", 23, "ffdfa9")
	_button(WIDTH - 69, 13, 46, 42, "×", close_view)
	previous = _button(23, 68, 65, 42, "上一位", _person.bind(-1))
	following = _button(WIDTH - 88, 68, 65, 42, "下一位", _person.bind(1))
	who = room.widget(card, Label.new(), 92, 66, WIDTH - 184, 45, "", 19, "eff5ff")
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 2:
		hands.append(_button(23 + i * 279, 125, 271, 49, "", _hand.bind(i + 1)))
	info = room.widget(card, Label.new(), 23, 184, WIDTH - 46, 38, "", 16, "a6d9d5")
	for i in 20:
		slots.append(_button(23 + (i % 4) * 139, 231 + (i / 4) * 53, 132, 45, "", _choose.bind(i)))


func _outside(e):
	if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		shade.accept_event()
		close_view()


func open_menu():
	if opened or team.stage.coop_at_exit:
		return
	hand = _first()
	if not hand:
		room.message(NO_ITEM)
		return
	var people = _nearby()
	if people.is_empty():
		room.message(TOO_FAR)
		return
	if not is_instance_valid(shade):
		_build()
	selected = people[0]
	notice_until = 0
	opened = true
	team.player._release_controls()
	team.player.techniques.cancel_input()
	team.player.chat_active = true
	shade.move_to_front()
	shade.show()
	_refresh()


func close_view():
	if not opened:
		return
	opened = false
	shade.hide()
	displayed = null
	if is_instance_valid(team.player) and not room.typing:
		team.player.chat_active = false
		team.player._release_controls()


func _person(step):
	if local_pending:
		return
	var people = _nearby()
	if not people:
		return
	selected = people[posmod(people.find(selected) + step, people.size())]
	notice_until = 0
	_refresh()


func _hand(value):
	if local_pending or not _item(value):
		return
	hand = value
	notice_until = 0
	_refresh()


func _refresh():
	var people = _nearby()
	if selected not in people:
		close_view()
		room.message(TOO_FAR)
		return
	if not _item(hand):
		hand = _first()
	var it = _item(hand)
	if not it:
		close_view()
		return
	var now = Time.get_ticks_msec()
	var kind = Items.kind(it)
	var parts = room.states[selected][4]
	var blocked = kind == Equip.DEVICE and not Equip.hands_in(parts)
	var waiting = not local_pending.is_empty()
	who.text = (
		room.nickname(selected)
		+ ("  ·  %d / %d" % [people.find(selected) + 1, people.size()] if people.size() > 1 else "")
	)
	previous.visible = people.size() > 1
	following.visible = people.size() > 1
	previous.disabled = waiting
	following.disabled = waiting
	if displayed != it:
		displayed = it
		choices = Equip.options(kind)
		for i in 2:
			room.paint_button(hands[i], i + 1 == hand)
	for i in 2:
		var obj = _item(i + 1)
		hands[i].text = (
			("左手" if not i else "右手")
			+ "  ·  "
			+ (Items.LABELS[Items.kind(obj)] + "  ×%d" % Items.remaining(obj) if obj else "无可用道具")
		)
		hands[i].disabled = not obj or waiting
	info.text = "选择部位，每次成功消耗 1 次"
	if kind == Equip.CLOTH:
		info.text = "嘴部已有装备，请先解开" if "mouth" in parts else "选择白布口塞，成功后消耗 1 件"
	if blocked:
		info.text = "需要先捆住对方的手部才能使用玩具"
	if now < notice_until:
		info.text = notice
	if waiting:
		info.text = "正在确认…"
	for i in slots.size():
		var btn = slots[i]
		btn.visible = i < choices.size()
		if not btn.visible:
			continue
		var point = String(choices[i][0])
		var used = point in parts and point not in ["nipples", "nipples_outer", "vagina_inner", "anus_inner"]
		btn.disabled = used or blocked or waiting
		btn.text = choices[i][1] + (" · 已用" if used else "")
		var text_size = 15 if btn.text.length() > 7 else 17
		if btn.get_theme_font_size("font_size") != text_size:
			btn.add_theme_font_size_override("font_size", text_size)
		btn.modulate = Color("8895aa") if btn.disabled else Color.WHITE
	var screen = team.stage.get_viewport_rect().size
	card.size = Vector2(WIDTH, 245 + 53 * ceili(choices.size() / 4.))
	var scale = minf(1.24 if team.mobile else 1.03, minf((screen.x - 32.) / WIDTH, (screen.y - 32.) / card.size.y))
	card.scale = Vector2.ONE * scale
	card.position = ((screen - card.size * scale) * .5).round()
