extends Node

const Build = preload("res://multiplayer/expedition/dungeon_loadout.gd")
const SIZE = Vector2(624, 506)
const FOOTER_H = 208
var room
var started = false
var active = false
var opened = false
var difficulty = 20
var ready_ids = []
var compatible = {}
var epoch = 0
var pending = false
var talents
var shade
var card
var summary
var tip
var action
var rows = []
var footer
var personal_choice
var visible_rows = 0
var last_size = Vector2.ZERO
var redraw_at = 0


func setup(source):
	room = source
	difficulty = room.coop_difficulty
	if not room.host:
		room.send(1, ["party15", "version", 26])
	talents = Build.new()
	add_child(talents)
	talents.setup(room)
	set_process(false)


func _status():
	return ["party15", "state", epoch, active, difficulty, ready_ids, room.coop_hardcore]


func _publish():
	if not room.host:
		return
	var packet = _status()
	for id in room.peers:
		room.send(id, packet)
	_refresh()


func joined(id):
	if active and room.host:
		room.send(id, _status())
		_refresh()


func left(id):
	compatible.erase(id)
	if not active:
		return
	ready_ids.erase(id)
	if room.host:
		_publish.call_deferred()


func _count():
	var count = 0
	for id in room.net.profiles:
		if id in ready_ids:
			count += 1
	return count


func badge():
	return "探险 %d/%d" % [_count(), room.net.profiles.size()]


func _can_depart():
	if not active or not room.host or room.loading:
		return false
	for id in room.net.profiles:
		if id not in ready_ids or not room.states.has(id):
			return false
	return room.net.profiles.size() == room.peers.size() + 1


func open_menu():
	if room.loading or room.dungeon or room.typing or room.leaving.visible or get_tree().paused:
		return
	if not active and room.host:
		if room.card_table():
			room.message("请先结束当前牌桌")
			return
		if room.activities.mode != 0 or room.activities.offer_owner:
			room.message("请先结束当前活动或比赛邀请，再发起探险。")
			return
		epoch += 1
		active = true
		ready_ids = [room.me]
		_publish()
	if not is_instance_valid(shade):
		_build()
	room.stage.player._release_controls()
	room.stage.player.techniques.cancel_input()
	room.stage.player.chat_active = true
	opened = true
	shade.move_to_front()
	shade.show()
	set_process(true)
	_layout()
	_refresh()


func close_view():
	if not opened:
		return
	if talents.opened:
		talents.close_view()
	opened = false
	shade.hide()
	set_process(false)
	if is_instance_valid(room.stage) and not room.typing:
		room.stage.player.chat_active = false
		room.stage.player._release_controls()


func set_difficulty(value):
	if not room.host or not active or value not in Build.ALERTS or value == difficulty:
		return
	difficulty = value
	room.coop_difficulty = value
	if value < 40:
		room.coop_hardcore = false
	_reset_ready()


func set_hardcore(enabled):
	if not room.host or not active or difficulty < 40 or enabled == room.coop_hardcore:
		return
	room.coop_hardcore = enabled
	_reset_ready()


func _reset_ready():
	epoch += 1
	ready_ids = [room.me]
	_publish()
	talents.sync_difficulty()


func _cancel():
	if not room.host or not active:
		return
	active = false
	epoch += 1
	ready_ids.clear()
	close_view()
	_publish()
	room.message("已取消组队，房间继续开放。")


func _configure():
	if pending:
		return
	if not room.host and room.me in ready_ids:
		_respond(false)
	talents.open_menu()


func _respond(value):
	if not active or room.host:
		return
	pending = true
	room.send(1, ["party15", "ready", epoch, value])
	_refresh()


func _action():
	if not active or pending or talents.opened or room.loading:
		return
	if not room.host:
		_respond(room.me not in ready_ids)
		return
	if not _can_depart():
		return
	var seed_value = randi()
	for id in room.peers:
		room.send(id, ["party15", "go", epoch, difficulty, seed_value])
	room.start_run(seed_value, difficulty)


func receive(id, msg):
	if msg.size() < 3 or not msg[2] is int:
		return
	if room.host:
		if msg[1] == "version" and msg[2] == 26 and id in room.peers:
			compatible[id] = true
			_refresh()
			return
		if not compatible.has(id):
			return
		if id not in room.peers or msg[1] != "ready" or msg.size() != 4 or not msg[3] is bool:
			return
		if not active or msg[2] != epoch or msg[3] == (id in ready_ids):
			room.send(id, _status())
			return
		if msg[3]:
			ready_ids.append(id)
		else:
			ready_ids.erase(id)
		_publish()
		return
	if id != 1 or msg[2] < epoch:
		return
	if msg[1] == "state" and msg.size() == 6:
		if msg[3] == true:
			room.message("房主副本版本较旧，组队请统一更新到 0.3.6。")
		return
	if (
		msg[1] == "go"
		and msg.size() == 5
		and msg[2] == epoch
		and active
		and msg[3] in Build.ALERTS
		and msg[4] is int
	):
		room.start_run(msg[4], msg[3])
	elif (
		msg[1] == "state"
		and msg.size() == 7
		and msg[6] is bool
		and msg[3] is bool
		and msg[4] in Build.ALERTS
		and msg[5] is Array
		and msg[5].size() <= 16
	):
		var was_active = active
		var old_level = difficulty
		var old_mode = room.coop_hardcore
		epoch = msg[2]
		active = msg[3]
		difficulty = msg[4]
		room.coop_difficulty = difficulty
		room.coop_hardcore = msg[6] and difficulty >= 40
		ready_ids = msg[5]
		pending = false
		if not active:
			close_view()
			if was_active:
				room.message("房主已取消组队。")
			return
		if not was_active:
			room.message("房主发起组队，点上方「搜打撤」准备。")
		elif old_level != difficulty or old_mode != room.coop_hardcore:
			room.message("副本难度已调整，请重新准备。")
		talents.sync_difficulty()
		_refresh()


func _build():
	shade = ColorRect.new()
	room.layer.add_child(shade)
	shade.color = Color("080e1cb8")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	card = Panel.new()
	shade.add_child(card)
	card.size = SIZE
	var style = StyleBoxFlat.new()
	style.bg_color = Color("141e30")
	style.border_color = Color("aa916a")
	style.set_corner_radius_all(11)
	style.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", style)
	room.widget(card, Label.new(), 26, 14, 451, 43, "搜打撤  ·  地下工厂", 25, "ffdfa8")
	_button(496, 15, 102, 42, "收起", close_view)
	summary = room.widget(card, Label.new(), 26, 61, 570, 35, "", 19, "a2e8d6")
	for i in 16:
		var x = 26 + i % 2 * 291
		var y = 106 + int(i / 2) * 48
		var row = ColorRect.new()
		card.add_child(row)
		row.position = Vector2(x, y)
		row.size = Vector2(281, 43)
		row.color = Color("202e46")
		var who = room.widget(row, Label.new(), 10, 0, 186, 43, "", 17)
		who.clip_text = true
		var state = room.widget(row, Label.new(), 197, 0, 74, 43, "", 17)
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rows.append([row, who, state])
	footer = Control.new()
	card.add_child(footer)
	footer.size = Vector2(624, FOOTER_H)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	personal_choice = room.add_personal_choice(footer, 26, 10, 572)
	tip = room.widget(footer, Label.new(), 26, 62, 571, 57, "", 17, "bacbe2")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(26, 134, 180, 50, "天赋与难度" if room.host else "我的天赋", _configure)
	if room.host:
		_button(217, 134, 150, 50, "取消组队", _cancel)
	action = _button(378 if room.host else 218, 134, 220 if room.host else 380, 50, "准备", _action)


func _button(x, y, w, h, label, cb):
	var btn = room.button(footer if footer else card, x, y, w, h, label, cb)
	room.paint_button(btn, false)
	return btn


func _layout():
	last_size = get_viewport().get_visible_rect().size
	var k = minf(1.25, minf((last_size.x - 24.) / card.size.x, (last_size.y - 24.) / card.size.y))
	card.scale = Vector2.ONE * k
	card.position = ((last_size - card.size * k) * .5).round()


func _process(_dt):
	if not opened:
		return
	if room.loading or room.dungeon or room.leaving.visible or get_tree().paused:
		close_view()
		return
	if get_viewport().get_visible_rect().size != last_size:
		_layout()
	var now = Time.get_ticks_msec()
	if now >= redraw_at:
		redraw_at = now + 250
		_refresh()


func _refresh():
	if not opened:
		return
	var ids = room.net.profiles.keys()
	ids.sort()
	var needed = clampi(ceili(ids.size() / 2.), 1, 8)
	if visible_rows != needed:
		visible_rows = needed
		footer.position.y = 106 + visible_rows * 48
		card.size.y = footer.position.y + FOOTER_H
		_layout()
	personal_choice.set_locked(pending or (not room.host and room.me in ready_ids))
	summary.text = (
		"%s初始警戒 %d      已准备 %d / %d" % ["硬核  ·  " if room.coop_hardcore else "", difficulty, _count(), ids.size()]
	)
	var old_peer = false
	for i in rows.size():
		var row = rows[i]
		row[0].visible = i < ids.size()
		if i >= ids.size():
			continue
		var id = ids[i]
		row[1].text = room.nickname(id) + ("（我）" if id == room.me else "")
		row[1].add_theme_color_override("font_color", room.player_color(id))
		row[2].text = "房主" if id == 1 else ("已准备" if id in ready_ids else "未准备")
		row[2].add_theme_color_override(
			"font_color", Color("ffdfa8" if id == 1 else ("9be9c3" if id in ready_ids else "abb9d1"))
		)
		if room.host and id != 1 and not compatible.has(id):
			old_peer = true
			row[2].text = "待更新"
	if room.host:
		action.disabled = not _can_depart()
		action.text = "等待准备" if action.disabled else "全员出发"
		tip.text = "出发后天赋锁定。收起面板可继续等人，好友也能中途加入。" if ids.size() == 1 else "出发后天赋锁定。调整难度后，队友需重新准备。"
		if old_peer:
			tip.text = "副本新增炮台与换码机制，标记「待更新」的队友请更新到 0.3.6。"
	elif not active:
		action.disabled = true
		action.text = "等待房主发起组队"
		tip.text = "可以先选好天赋和开局装备，房主发起组队后再点准备。"
	else:
		action.disabled = pending
		action.text = "同步中…" if pending else ("取消准备" if room.me in ready_ids else "准备")
		tip.text = "已经准备好了，可以收起面板继续玩。重新配天赋后需再次准备。" if room.me in ready_ids else "选好拘束方式和天赋后点准备，出发后本局不能更改。"
	var gold = not action.disabled and (room.host or room.me not in ready_ids)
	if action.get_meta("gold", false) != gold:
		action.set_meta("gold", gold)
		room.paint_button(action, gold)
