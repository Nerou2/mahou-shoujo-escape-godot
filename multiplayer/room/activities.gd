extends Node
# All decisions and scorekeeping belong to the host. Between transitions the
# clients only render a countdown from the last remaining time they received.
const SANDBOX = 0
const RACE = 1
const COOP = 2
const MODES = ["自由沙盒", "脱困赛", "合作逃脱"]
const LIMITS = [180, 300, 480, 720, 0]
const EVENTS = [0, 45, 90]
const STATION_KEYS = ["Desk", "Meal"]
const OPS = [
	"act13_view",
	"act13_request",
	"act13_switch",
	"act13_energy",
	"act13_invite",
	"act13_offer",
	"act13_reply",
	"act13_cancel",
	"act13_reason"
]
const OFFER_MS = 30000
const OLD_OFFER_MS = 20000
const REPLY_GRACE_MS = 1500
const MINUTES = ["3 分钟", "5 分钟", "8 分钟", "12 分钟", "不限时"]
const BOX = Vector2(612, 476)
var room
var plan
var opened = false
var host_panel
var shade
var tabs = []
var choose_outfit
var choose_duration
var choose_event
var description
var warning
var begin_button
var finish_button
var selection = SANDBOX
var mode = SANDBOX
var event_choice = 0
var outfit = 0
var limit_choice = 1
var round_id = 0
var start_at = 0
var ends_at = 0
var next_event = 0
var event_end = 0
var event_text = ""
var dark_until = 0
var event_id = 0
var energy_seen = -1
var end_notice = ""
var notice_end = 0
var scores = []
var activated = [0, 0]
var participants = {}
var applied = false
var occupied = []
var station_rooms = ["书房", "厨房"]
var station_names = ["书房书桌", "厨房料理台"]
var meeting_room = "过厅"
var stations = []
var station_areas = []
var throttle = {}
var next_tick = 0
var next_publish = 0
var hud
var headline
var hint
var dark
var local_cooldown = 0
var random = RandomNumberGenerator.new()
var private_race = false
var saved_events = 0
var offer_id = 0
var offer_owner = 0
var offer_members = {}
var offer_close = 0
var offer_kit = 0
var offer_limit = 1
var duel = false
var reply_block_until = 0
var reply_buttons = []
var invite_note = ""
var invite_note_end = 0
var next_offer = {}
var race_shade
var race_box
var race_time
var race_hint
var race_submit
var race_kit
var race_limit
var race_selected = []
var race_roster = []
var race_choices = {}
var race_timer = 1
var race_preset = 0


func setup(source):
	room = source
	plan = room.stage.get_node("Floor")
	process_mode = Node.PROCESS_MODE_ALWAYS
	random.randomize()
	var rooms = plan.get("station_rooms")
	var names = plan.get("station_names")
	var meeting = plan.get("meeting_room")
	if rooms is Array and rooms.size() == STATION_KEYS.size():
		station_rooms = rooms
	if names is Array and names.size() == STATION_KEYS.size():
		station_names = names
	if meeting is String and not meeting.is_empty():
		meeting_room = meeting
	for i in STATION_KEYS.size():
		var name_ = station_rooms[i] + STATION_KEYS[i]
		stations.append(name_)
		var rect = Rect2()
		for f in plan.furniture:
			if f.room + f.key == name_:
				rect = f.rect
				break
		station_areas.append(rect)
	var fx = CanvasLayer.new()
	fx.layer = 1
	add_child(fx)
	dark = ColorRect.new()
	fx.add_child(dark)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.color = Color("07102699")
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dark.hide()
	hud = Panel.new()
	room.layer.add_child(hud)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.size = Vector2(457, 57)
	hud.add_theme_stylebox_override("panel", _box("101c30db", "58718b99", 8))
	headline = _label(hud, 12, 2, 433, 27, "", 16, "ffdf9e")
	hint = _label(hud, 12, 28, 433, 25, "", 15, "ceecef")
	hud.hide()
	get_viewport().size_changed.connect(_layout)
	_layout()
	if not room.host:
		room.send(1, ["act13_request"])


func _box(bg, line, radius = 7):
	var style = StyleBoxFlat.new()
	style.bg_color = Color(bg)
	style.border_color = Color(line)
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style


func _label(parent, x, y, w, h, text, size, color):
	var l = room.widget(parent, Label.new(), x, y, w, h, text, size, color)
	l.add_theme_constant_override("outline_size", 0)
	l.clip_text = true
	return l


func _options(y, values, parent = host_panel, x = 175, width = 407):
	var menu = room.widget(parent, OptionButton.new(), x, y, width, 41, "", 17)
	for value in values:
		menu.add_item(value)
	room.paint_button(menu, false)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var bg = menu.get_theme_stylebox(state).duplicate()
		bg.content_margin_left = 14
		bg.content_margin_right = 12
		menu.add_theme_stylebox_override(state, bg)
	menu.add_theme_color_override("font_disabled_color", Color("8d9ab2"))
	var popup = menu.get_popup()
	popup.add_theme_font_override("font", room.font)
	popup.add_theme_font_size_override("font_size", 17)
	popup.add_theme_constant_override("v_separation", 10)
	popup.add_theme_stylebox_override("panel", _box("162239", "667e9e"))
	return menu


func _build():
	if not room.host:
		return
	shade = ColorRect.new()
	room.layer.add_child(shade)
	shade.color = Color("060b1873")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	host_panel = Panel.new()
	shade.add_child(host_panel)
	host_panel.size = BOX
	host_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	host_panel.add_theme_stylebox_override("panel", _box("141e30fc", "caab7e", 12))
	_label(host_panel, 28, 15, 156, 39, "房间活动", 24, "ffdfa8")
	_label(host_panel, 165, 18, 301, 34, "仅房主可设定", 16, "8da5c4")
	var close = room.button(host_panel, 502, 17, 80, 35, "关闭", close_view)
	room.paint_button(close, false)
	for i in MODES.size():
		tabs.append(room.button(host_panel, 28 + 188 * i, 69, 178, 43, MODES[i], _select.bind(i)))
	description = _label(host_panel, 30, 120, 552, 61, "", 16, "d4e5ff")
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(host_panel, 30, 191, 134, 41, "开局预设", 17, "f3d4a1")
	_label(host_panel, 30, 247, 134, 41, "活动时限", 17, "f3d4a1")
	_label(host_panel, 30, 303, 134, 41, "随机事件", 17, "f3d4a1")
	var names = []
	for i in mini(room.OUTFIT_NAMES.size(), room.outfits.size()):
		var title = str(room.OUTFIT_NAMES[i])
		if not title.contains("绳") and not title.contains("皮带"):
			title += ("皮带" if i < 3 else "绳缚")
		names.append(title)
	choose_outfit = _options(191, names)
	choose_duration = _options(247, MINUTES)
	choose_event = _options(303, ["关闭", "每 45 秒随机一次", "每 90 秒随机一次"])
	_label(host_panel, 30, 347, 555, 32, "事件包括短暂停电、位置互换和体力补给。", 15, "95b5ca")
	warning = _label(host_panel, 30, 390, 339, 63, "", 16, "a2e8d6")
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	begin_button = room.button(host_panel, 383, 397, 199, 48, "应用设置", _start_selected)
	finish_button = room.button(host_panel, 383, 397, 199, 48, "结束本轮", stop)
	room.paint_button(begin_button, true)
	room.paint_button(finish_button, false)
	_layout()


func _layout():
	var sz = get_viewport().get_visible_rect().size
	if is_instance_valid(hud):
		hud.scale = Vector2.ONE * minf(1., (sz.x - 20.) / hud.size.x)
		hud.position = Vector2(13, 178)
	if is_instance_valid(host_panel):
		host_panel.scale = (
			Vector2.ONE * minf(1.38 if room.touch_ui else 1., minf((sz.x - 24.) / BOX.x, (sz.y - 24.) / BOX.y))
		)
		host_panel.position = ((sz - BOX * host_panel.scale) * .5).round()
	if is_instance_valid(race_box):
		race_box.scale = (
			Vector2.ONE * minf(1.38 if room.touch_ui else 1., minf((sz.x - 24.) / BOX.x, (sz.y - 24.) / BOX.y))
		)
		race_box.position = ((sz - BOX * race_box.scale) * .5).round()


func open_menu():
	if not room.host or room.me != 1 or room.loading or room.typing or room.leaving.visible:
		return
	close_view()
	if not is_instance_valid(host_panel):
		_build()
	room.panel.hide()
	room.wheel.hide()
	room.holding = 0
	for other in [room.viewer, room.atlas]:
		if is_instance_valid(other) and other.opened:
			other.close_view()
	shade.move_to_front()
	shade.show()
	opened = true
	choose_duration.select(limit_choice)
	choose_event.select(event_choice)
	choose_outfit.select(outfit)
	_select(mode)
	_layout()


func close_view():
	opened = false
	if is_instance_valid(shade):
		shade.hide()
	if is_instance_valid(race_shade):
		race_shade.hide()
	for menu in [race_kit, race_limit, choose_outfit, choose_duration, choose_event]:
		if is_instance_valid(menu):
			menu.get_popup().hide()


func _showing_race() -> bool:
	return opened and is_instance_valid(race_shade) and race_shade.visible


func open_race():
	if is_instance_valid(room.expedition) and room.expedition.active:
		room.open_extension(room.expedition)
		return
	if not room.me or room.loading or room.typing or room.leaving.visible:
		return
	close_view()
	room.panel.hide()
	room.wheel.hide()
	room.holding = 0
	for other in [room.viewer, room.atlas]:
		if is_instance_valid(other) and other.opened:
			other.close_view()
	if not is_instance_valid(race_shade):
		race_shade = ColorRect.new()
		room.layer.add_child(race_shade)
		race_shade.color = Color("060b1880")
		race_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		race_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	race_selected.clear()
	race_shade.move_to_front()
	race_shade.show()
	opened = true
	_render_race()


func player_renamed(id, display):
	if room.host and participants.has(id) and participants[id][0] == room.net.secrets.get(id, ""):
		participants[id][1] = display
	if _showing_race():
		if offer_owner or mode:
			_render_race()
		elif race_choices.has(id):
			race_choices[id].tooltip_text = display
			_update_choices()


func _race_names():
	var ids = room.states.keys()
	ids.sort()
	return ids


func _race_button(x, y, w, h, text, cb, gold = false):
	var button = room.button(race_box, x, y, w, h, text, cb)
	button.add_theme_font_size_override("font_size", 17)
	button.clip_text = true
	room.paint_button(button, gold)
	return button


func _render_race():
	if not _showing_race():
		return
	if is_instance_valid(race_box):
		race_box.hide()
		race_box.queue_free()
	race_kit = null
	race_limit = null
	race_hint = null
	race_time = null
	reply_buttons.clear()
	race_box = Panel.new()
	race_shade.add_child(race_box)
	race_box.size = BOX
	race_box.mouse_filter = Control.MOUSE_FILTER_STOP
	race_box.add_theme_stylebox_override("panel", _box("141e30fc", "caab7e", 12))
	_layout()
	race_roster = _race_names()
	race_choices.clear()
	_label(race_box, 28, 15, 345, 42, "比赛邀请" if offer_owner else ("合作逃脱" if mode == COOP else "脱困赛"), 25, "ffe0ad")
	race_time = _label(race_box, 355, 17, 132, 39, "", 19, "a1ecdb")
	race_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_race_button(504, 18, 80, 36, "关闭", close_view)
	if mode:
		_render_live()
	elif offer_owner:
		_render_offer()
	else:
		_render_choices()
	_race_clock(Time.get_ticks_msec())


func _render_choices():
	_label(race_box, 28, 64, 554, 33, "选 1 人单挑，选多人组赛。你会自动参赛。", 17, "c9def5")
	var i = 0
	for id in race_selected.duplicate():
		if not race_roster.has(id):
			race_selected.erase(id)
	for id in race_roster:
		if id == room.me:
			continue
		var cols = 4 if race_roster.size() > 8 else 2
		var step = 568. / cols
		race_choices[id] = _race_button(
			28 + (i % cols) * step, 108 + floori(i / float(cols)) * 45, step - 10, 38, "", _toggle_racer.bind(id)
		)
		race_choices[id].tooltip_text = room.nickname(id)
		i += 1
	if i == 0:
		var empty = _label(race_box, 28, 145, 556, 59, "等一位朋友加入房间，就可以发起单挑。", 17, "9db5d1")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(race_box, 28, 294, 74, 40, "套装", 17, "ffdfa8")
	race_kit = _options(294, room.OUTFIT_NAMES, race_box, 93, 189)
	race_kit.select(race_preset)
	race_kit.item_selected.connect(func(v): race_preset = v)
	_label(race_box, 336, 294, 68, 40, "时限", 17, "ffdfa8")
	race_limit = _options(294, MINUTES, race_box, 401, 183)
	race_limit.select(race_timer)
	race_limit.item_selected.connect(func(v): race_timer = v)
	race_hint = _label(race_box, 28, 346, 556, 35, "开赛将替换参赛者的装备。先解开全部装备的人获胜。", 16, "d4e5ff")
	race_submit = _race_button(28, 397, 556, 50, "", _send_race, true)
	_update_choices()


func _toggle_racer(id):
	if race_selected.has(id):
		race_selected.erase(id)
	else:
		race_selected.append(id)
	_update_choices()


func _update_choices():
	for id in race_choices:
		var selected = race_selected.has(id)
		var btn = race_choices[id]
		btn.text = ("已选   " if selected else "") + room.nickname(id)
		room.paint_button(btn, selected)
	race_submit.disabled = race_selected.is_empty()
	race_submit.text = (
		"请选择对手"
		if race_submit.disabled
		else ("发起单挑" if race_selected.size() == 1 else "邀请 %d 人组赛" % race_selected.size())
	)
	room.paint_button(race_submit, not race_submit.disabled)


func _send_race():
	if not _showing_race() or offer_owner or mode or race_selected.is_empty():
		return
	_submit_race(["act13_offer", race_selected.duplicate(), race_kit.selected, race_limit.selected])


func _render_offer():
	var self_offer = room.me == offer_owner
	var my_status = offer_members.get(room.me, -1)
	var title = "等待对手回复"
	if not self_offer:
		var action = " 邀请你单挑" if duel else " 邀请你参加脱困赛"
		title = room.nickname(offer_owner) + (action if my_status == 0 else " 发起的脱困赛")
	_label(race_box, 28, 68, 556, 36, title, 21, "d6e9ff")
	_label(
		race_box,
		28,
		111,
		556,
		38,
		(
			"%s     ·     %s     ·     开赛将替换你的装备" % [room.OUTFIT_NAMES[offer_kit], MINUTES[offer_limit]]
			if my_status >= 0
			else "你未参赛，可以继续自由活动。"
		),
		18,
		"ffdfa8"
	)
	var i = 0
	for id in offer_members:
		var st = offer_members[id]
		var status = "发起人" if id == offer_owner else ("已接受" if st == 1 else ("待回复" if st == 0 else "已拒绝"))
		var cols = 4 if offer_members.size() > 8 else 2
		var step = 570. / cols
		_label(
			race_box,
			28 + (i % cols) * step,
			163 + floori(i / float(cols)) * 39,
			step - 6,
			37,
			status + " " + room.nickname(id).left(10),
			14 if cols == 4 else 17,
			["8498b3", "e6d6ac", "a1ecdb"][st + 1]
		)
		i += 1
	var note = "对方接受后自动开赛。" if self_offer else "点「接受比赛」即可开始单挑。"
	if not duel:
		note = "所有人回复或倒计时结束后，至少 2 人参加即可开赛。"
	elif my_status < 0:
		note = "单挑进行时，其他玩家可继续自由活动。"
	race_hint = _label(race_box, 28, 340, 558, 42, note, 16, "c9def5")
	if self_offer:
		reply_buttons.append(_race_button(28, 397, 264, 50, "取消邀请", _submit_race.bind(["act13_cancel", offer_id])))
		_race_button(306, 397, 278, 50, "返回房间等待", close_view, true)
	elif my_status == 0:
		reply_buttons.append(_race_button(28, 397, 264, 50, "拒绝", _answer.bind(false, offer_id)))
		reply_buttons.append(_race_button(306, 397, 278, 50, "接受比赛", _answer.bind(true, offer_id), true))
	elif my_status == 1:
		reply_buttons.append(_race_button(28, 397, 264, 50, "退出本次比赛", _answer.bind(false, offer_id)))
		_race_button(306, 397, 278, 50, "已接受，返回房间", close_view, true)
	else:
		_race_button(28, 397, 556, 50, "返回房间", close_view)
	if room.host and not self_offer:
		race_hint.size.x = 392
		if not duel:
			race_hint.text = "回复结束后，至少 2 人参加即可开赛。"
		_race_button(430, 339, 154, 41, "房主取消邀请", _submit_race.bind(["act13_cancel", offer_id]))


func _answer(yes, ticket):
	var now = Time.get_ticks_msec()
	if not offer_owner or ticket != offer_id or now < reply_block_until:
		return
	reply_block_until = now + 550
	_race_clock(now)
	_submit_race(["act13_reply", ticket, yes])
	if not yes:
		close_view()


func _render_live():
	var playing = participants.has(room.me)
	_label(
		race_box,
		28,
		71,
		556,
		41,
		("你已参赛" if playing else "你正在旁观") + "     ·     " + room.OUTFIT_NAMES[outfit],
		20,
		"ffdfa8"
	)
	var i = 0
	for id in _live_ids() if room.host else participants.keys():
		var rank_ = _rank(id)
		var status = "进行中" if applied else "准备中"
		if rank_:
			status = "第%d名  %s" % [rank_, _result_time(scores[rank_ - 1][2])]
		var cols = 4 if participants.size() > 8 else 2
		var step = 570. / cols
		_label(
			race_box,
			28 + (i % cols) * step,
			134 + floori(i / float(cols)) * 48,
			step - 6,
			41,
			room.nickname(id).left(4 if cols == 4 else 7) + " " + status,
			14 if cols == 4 else 16,
			"a1ecdb" if rank_ else "c9def5"
		)
		i += 1
	_label(
		race_box,
		28,
		336,
		556,
		42,
		(
			"先解开全部装备的人获胜，参赛者之间不能互相干扰。"
			if mode == RACE
			else "开启%s与%s机关，全员脱困后到%s集合。" % [station_rooms[0], station_rooms[1], meeting_room]
		),
		16,
		"d4e5ff"
	)
	if room.host:
		_race_button(28, 397, 556, 50, "房主结束本轮", stop)
	else:
		_race_button(28, 397, 556, 50, "返回房间", close_view, true)


func _race_clock(now):
	if not _showing_race() or not is_instance_valid(race_time):
		return
	if offer_owner:
		race_time.text = "剩余 " + _clock(offer_close - now) if now < offer_close else "等待确认"
		for b in reply_buttons:
			b.disabled = now >= offer_close or now < reply_block_until
	elif mode:
		race_time.text = _time_left(now, "剩余 ") if applied else "即将开始"


func _select(which):
	if not room.host or not opened or not is_instance_valid(shade) or not shade.visible:
		return
	selection = which
	var live = mode != SANDBOX
	for i in tabs.size():
		room.paint_button(tabs[i], i == selection)
		tabs[i].disabled = live and selection != i
	description.text = [
		"按房间原有规则自由活动。可单独开启随机事件，关闭后不改变任何人的位置或装备。",
		"统一预设，倒数结束后计时。最先清空全部装备者获胜，每人只记一次成绩。比赛期间禁止互相干扰。",
		(
			(
				"至少两人。先互相帮忙脱困，再由不同玩家分别到%s和%s点「家具」。全员解开后到%s集合。"
				if room.touch_ui
				else "至少两人。先互相帮忙脱困，再由不同玩家分别到%s和%s按 Y。全员解开后到%s集合。"
			)
			% [station_names[0], station_names[1], meeting_room]
		)
	][which]
	choose_outfit.disabled = live or selection == SANDBOX
	choose_duration.disabled = live or selection == SANDBOX
	choose_event.disabled = live
	begin_button.visible = not live
	finish_button.visible = live
	begin_button.text = "应用设置" if selection == SANDBOX else "开始活动"
	warning.text = (
		"本轮进行中。结束后回到自由沙盒，保留当前装备。"
		if live
		else ("自由沙盒不会重置装备。" if selection == SANDBOX else "开始时替换在场玩家的装备。中途加入者旁观本轮。")
	)
	if selection == COOP and room.states.size() < 2 and not live:
		warning.text = "合作逃脱需要至少 2 名玩家。"


func _start_selected():
	if not opened or not room.host or mode != SANDBOX:
		return
	if start(selection, choose_outfit.selected, choose_duration.selected, choose_event.selected):
		close_view()


func _error(text):
	if opened and is_instance_valid(shade) and shade.visible:
		warning.text = text
	else:
		room.message(text)
	return false


func start(which, kit, timer, event, roster = []) -> bool:
	if room.card_table() and (which != SANDBOX or event):
		return _error("请先结束当前牌桌")
	if which != SANDBOX and is_instance_valid(room.expedition) and room.expedition.active:
		return _error("请先在「搜打撤」里取消组队。")
	if not room.host or room.me != 1 or mode != SANDBOX:
		return false
	if offer_owner:
		return _error("当前有待回复的邀请，可在右上角菜单的「脱困比赛」中取消。" if room.touch_ui else "当前有待回复的邀请，按 F5 可取消邀请。")
	if roster and (which != RACE or roster.size() < 2):
		return false
	if which not in [SANDBOX, RACE, COOP] or not event is int or event < 0 or event >= EVENTS.size():
		return false
	if not timer is int or timer < 0 or timer >= LIMITS.size():
		return false
	if which != SANDBOX:
		if not kit is int or kit < 0 or kit >= room.outfits.size() or room.outfits[kit].is_empty():
			return _error("该预设不可用，请换一套。")
		if which == COOP and room.states.size() < 2:
			return _error("合作逃脱需要至少 2 名玩家。")
		if which == COOP and (station_areas[0].size == Vector2.ZERO or station_areas[1].size == Vector2.ZERO):
			return _error("地图中缺少活动所需家具。")
		if not roster and room.states.size() != room.peers.size() + 1:
			return _error("有玩家还在进入房间，请稍后再试。")
		var ids = roster if roster else room.states.keys()
		for id in ids:
			if not room.states.has(id) or room.down_now(id) or room.states[id][9] >= 0:
				return _error("请等参赛者起身并退出挣扎后再开始。")
		for id in room.channels:
			if id in ids or room.channels[id][0] in ids:
				return _error("请等当前互动完成后再开始。")
		outfit = kit
		limit_choice = timer
	round_id += 1
	private_race = not roster.is_empty()
	saved_events = event_choice if private_race else 0
	mode = which
	event_choice = event
	var now = Time.get_ticks_msec()
	start_at = now + (3000 if mode != SANDBOX else 0)
	var seconds = LIMITS[limit_choice] if mode != SANDBOX else 0
	ends_at = start_at + seconds * 1000 if seconds > 0 else 0
	next_event = start_at + EVENTS[event] * 1000 if event else 0
	end_notice = ""
	notice_end = 0
	event_text = ""
	dark_until = 0
	event_end = 0
	scores.clear()
	participants.clear()
	occupied.clear()
	activated = [0, 0]
	applied = false
	if mode != SANDBOX:
		for id in roster if private_race else room.states.keys():
			participants[id] = [room.net.secrets.get(id, ""), room.nickname(id), false]
	else:
		room.room_note("自由沙盒 · " + ("随机事件每 %d 秒触发" % EVENTS[event] if event else "随机事件已关闭"))
	_publish()
	return true


func stop():
	if not room.host or room.me != 1:
		return
	_finish("房主已结束活动" if mode else "随机事件已关闭")
	close_view()


func racing(id = 0) -> bool:
	return mode == RACE and (id == 0 or (_active(id) if room.host else participants.has(id)))


func allow_pair(src, dst) -> bool:
	return mode == SANDBOX or src == dst or (mode == RACE and not racing(src) and not racing(dst))


func invited() -> bool:
	return offer_owner != 0 and offer_members.get(room.me, -1) == 0 and Time.get_ticks_msec() < offer_close


func _submit_race(msg):
	if room.host:
		_race_command(room.me, msg, Time.get_ticks_msec())
	else:
		room.send(1, msg)


func _race_error(id, reason):
	if id == room.me:
		if _showing_race() and is_instance_valid(race_hint):
			race_hint.text = reason
		else:
			room.message(reason)
	else:
		room.send(id, ["act13_reason", reason])


func _valid_kit(kit, timer):
	return (
		kit is int
		and kit >= 0
		and kit < room.outfits.size()
		and not room.outfits[kit].is_empty()
		and timer is int
		and timer >= 0
		and timer < LIMITS.size()
	)


func _race_command(id, msg, now):
	if not room.host or room.me != 1 or not room.states.has(id) or mode != SANDBOX:
		return
	if msg[0] == "act13_offer":
		if room.card_table():
			_race_error(id, "请先结束当前牌桌")
			return
		if is_instance_valid(room.expedition) and room.expedition.active:
			_race_error(id, "正在准备搜打撤，请稍后再发起比赛。")
			return
		if now < throttle.get(100 + id, 0):
			return
		throttle[100 + id] = now + 700
		if (
			msg.size() != 4
			or not msg[1] is Array
			or msg[1].size() < 1
			or msg[1].size() > 15
			or not _valid_kit(msg[2], msg[3])
		):
			return
		if offer_owner:
			_race_error(id, "已有玩家在组赛，请稍候。")
			return
		var wait = next_offer.get(id, 0) - now
		if wait > 0:
			_race_error(id, "请等 %d 秒后再发起邀请。" % ceili(wait / 1000.))
			return
		if room.down_now(id) or room.states[id][9] >= 0:
			_race_error(id, "先起身并结束挣扎，再发起比赛。")
			return
		var members = {id: 1}
		for target in msg[1]:
			if not target is int or members.has(target) or not room.states.has(target):
				_race_error(id, "名单已变化，请重新选择对手。")
				return
			members[target] = 0
		next_offer[id] = now + 15000
		offer_id += 1
		offer_owner = id
		offer_members = members
		duel = members.size() == 2
		# 0.3.2 rejects invites with more than 20 seconds remaining. The existing
		# capability handshake also covers the longer timer, independent of roles.
		var modern = is_instance_valid(room.get("shadow")) and room.shadow.roles_available()
		offer_close = now + (OFFER_MS if modern else OLD_OFFER_MS)
		offer_kit = msg[2]
		offer_limit = msg[3]
		_publish_offer(true)
		return
	if not offer_owner or msg.size() < 2 or not msg[1] is int or msg[1] != offer_id:
		return
	if _offer_expired(now):
		_settle_offer(true)
		return
	if msg[0] == "act13_cancel" and msg.size() == 2 and id in [offer_owner, 1]:
		_close_offer("比赛邀请已取消")
	elif msg[0] == "act13_reply" and msg.size() == 3 and msg[2] is bool and id != offer_owner:
		var answer = offer_members.get(id, -1)
		if answer < 0 or (answer == 1 and msg[2]):
			return
		if now >= offer_close and answer != 0:
			return
		if msg[2] and (room.down_now(id) or room.states[id][9] >= 0):
			_race_error(id, "先起身并结束挣扎，再接受比赛。")
			return
		if duel and not msg[2]:
			_close_offer(room.nickname(id) + " 拒绝了单挑邀请")
			return
		offer_members[id] = 1 if msg[2] else -1
		_settle_offer()


# A guest starts its countdown on receipt. Allow the last reply to travel
# back, but only from invited peers that haven't yet replied, on this ticket.
func _offer_expired(now):
	# The UI refreshes every 100 ms. Keep a final visible click valid.
	if now < offer_close + 100:
		return false
	if now < offer_close + REPLY_GRACE_MS:
		for id in offer_members:
			if id != room.me and offer_members[id] == 0:
				return false
	return true


func _settle_offer(expired = false, departed = false):
	if not room.host or not offer_owner:
		return
	if not expired and 0 in offer_members.values():
		_publish_offer()
		return
	var accepted = []
	for id in offer_members:
		if offer_members[id] == 1 and room.states.has(id):
			accepted.append(id)
	if accepted.size() < 2:
		if departed:
			_close_offer("对手已离开房间，单挑取消" if duel else "受邀玩家已离开，组赛取消")
		elif expired:
			_close_offer("单挑邀请已超时，未收到回复" if duel else "组赛邀请已超时，无人接受")
		else:
			_close_offer("其他玩家已拒绝或退出，组赛取消")
		return
	_close_offer("")
	if not start(RACE, offer_kit, offer_limit, 0, accepted):
		for id in accepted:
			_race_error(id, "有参赛者正在互动或挣扎，本次比赛未开始。")


func _close_offer(reason):
	if not room.host or not offer_owner:
		return
	for id in room.peers:
		room.send(id, ["act13_invite", offer_id, 0, {}, 0, 0, 0, reason])
	_reset_offer(reason)


func _reset_offer(reason):
	var local = offer_members.get(room.me, -1) >= 0
	if _showing_race():
		close_view()
	offer_owner = 0
	offer_close = 0
	offer_members = {}
	duel = false
	reply_block_until = 0
	reply_buttons.clear()
	if local and not reason.is_empty():
		invite_note = reason
		invite_note_end = Time.get_ticks_msec() + 4000
		room.message(reason)


func _send_offer(id):
	var remaining = maxi(0, offer_close - Time.get_ticks_msec())
	if remaining > OLD_OFFER_MS and not offer_members.has(id) and not room.shadow.roles_available():
		remaining = OLD_OFFER_MS
	room.send(id, ["act13_invite", offer_id, offer_owner, offer_members, offer_kit, offer_limit, remaining, ""])


func _publish_offer(fresh = false):
	for id in room.peers:
		_send_offer(id)
	_update_offer(fresh)


func _update_offer(fresh):
	if fresh:
		invite_note_end = 0
		if offer_owner == room.me:
			reply_block_until = Time.get_ticks_msec() + 550
		if invited():
			room.message(room.nickname(offer_owner) + (" 邀请你单挑" if duel else " 邀请你参加脱困赛") + "，点「比赛邀请」查看")
	if _showing_race():
		_render_race()


func _read_offer(m, now):
	if (
		m.size() != 8
		or not m[1] is int
		or m[1] < offer_id
		or not m[2] is int
		or not m[3] is Dictionary
		or m[3].size() > 16
		or not m[7] is String
		or m[7].length() > 60
	):
		return
	if not m[2]:
		offer_id = m[1]
		_reset_offer(m[7])
		return
	if mode or not _valid_kit(m[4], m[5]) or not m[6] is int or m[6] < 0 or m[6] > OFFER_MS:
		return
	if m[3].get(m[2]) != 1 or m[3].size() < 2:
		return
	for id in m[3]:
		if not id is int or id < 1 or id > 16 or not m[3][id] is int or m[3][id] not in [-1, 0, 1]:
			return
	var fresh = offer_id < m[1]
	if not fresh and not offer_owner:
		return
	offer_id = m[1]
	offer_owner = m[2]
	offer_members = m[3]
	if fresh:
		duel = offer_members.size() == 2
	offer_kit = m[4]
	offer_limit = m[5]
	offer_close = now + m[6]
	_update_offer(fresh)


func _finish(label):
	if not room.host:
		return
	var now = Time.get_ticks_msec()
	var was_coop = mode == COOP
	end_notice = label
	if was_coop and applied:
		end_notice += "  ·  用时 " + _clock(maxi(0, now - start_at))
	notice_end = now + 14000
	mode = SANDBOX
	event_choice = saved_events if private_race else 0
	private_race = false
	saved_events = 0
	dark_until = 0
	next_event = now + EVENTS[event_choice] * 1000 if event_choice else 0
	event_end = 0
	applied = false
	start_at = 0
	ends_at = 0
	participants.clear()
	occupied.clear()
	activated = [0, 0]
	room.room_note(end_notice)
	_publish()
	if opened:
		_select(SANDBOX)


func _active(id):
	return participants.has(id) and room.states.has(id) and room.net.secrets.get(id, "") == participants[id][0]


func _live_ids():
	var ids = []
	for id in participants:
		if _active(id):
			ids.append(id)
	return ids


func _host_tick(now):
	if offer_owner and _offer_expired(now):
		_settle_offer(true)
	if mode != SANDBOX:
		var ids = _live_ids()
		if private_race and ids.size() < 2:
			_finish("对手已离开房间，脱困赛结束")
			return
		if mode == COOP and ids.size() < 2:
			_finish("人数不足，合作逃脱已结束")
			return
		if not applied and now >= start_at:
			applied = true
			for id in ids:
				room.host_outfit(id, outfit)
			_publish()
			return
		if applied:
			var changed = false
			var at_exit = []
			var everybody = true
			for id in ids:
				var state = room.states[id]
				if not state[4].is_empty():
					participants[id][2] = true
				var free = participants[id][2] and state[4].is_empty() and not room.down_now(id)
				if mode == RACE:
					if not _rank(id):
						if free:
							scores.append([id, participants[id][1], maxi(0, now - start_at)])
							changed = true
						else:
							everybody = false
				elif free and plan.location_at(room.position_of(id)) == meeting_room:
					at_exit.append(id)
			if mode == RACE and everybody:
				_finish("脱困赛结束")
				return
			if mode == COOP and at_exit != occupied:
				occupied = at_exit
				changed = true
			if mode == COOP and not activated.has(0) and occupied.size() == ids.size():
				_finish("合作成功 · 全员已撤离")
				return
			if ends_at > 0 and now >= ends_at:
				_finish("时间到 · 脱困赛结束" if mode == RACE else "时间到 · 未完成撤离")
				return
			if changed:
				_publish()
	if next_event and now >= next_event:
		next_event = now + EVENTS[event_choice] * 1000
		_event(now)
	if (mode or event_choice) and now >= next_publish:
		_publish()


func _rank(id):
	for i in scores.size():
		if scores[i][0] == id:
			return i + 1
	return 0


func _event(now):
	var movable = []
	for id in room.states:
		if mode and not _active(id):
			continue
		if room.down_now(id) or room.states[id][9] >= 0 or room.channels.has(id):
			continue
		movable.append(id)
	var kind = random.randi_range(0, 2)
	if kind == 1 and movable.size() < 2:
		kind = 2
	event_id += 1
	event_end = now + 5000
	match kind:
		0:
			event_text = "停电 · 5 秒后恢复照明"
			dark_until = event_end
		1:
			var a = movable.pop_at(random.randi_range(0, movable.size() - 1))
			var b = movable[random.randi_range(0, movable.size() - 1)]
			var before = room.position_of(a)
			var after = room.position_of(b)
			room.host_pose(a, after)
			room.host_pose(b, before)
			event_text = room.nickname(a) + " 与 " + room.nickname(b) + " 交换位置"
		2:
			event_text = "体力补给 · 恢复 15% 体力"
			for id in room.states:
				if mode and not _active(id):
					continue
				if id == room.me:
					_energy(event_id)
				else:
					room.send(id, ["act13_energy", round_id, event_id])
	_publish()


func _energy(serial):
	if serial <= energy_seen:
		return
	energy_seen = serial
	if room.down_now(room.me):
		return
	var p = room.stage.player
	p.stamina = minf(p.stamina_limit, p.stamina + .15 * p.stamina_limit)
	room.sent = -1000


# The home controller chooses the closest furniture first. A matching station
# temporarily replaces the regular interaction until it is activated.
func station_hint(item) -> String:
	if mode != COOP or not applied or not participants.has(room.me):
		return ""
	var idx = stations.find(item.key)
	if idx < 0 or activated[idx] != 0:
		return ""
	if activated.has(room.me):
		return "请让另一名队友启动此处机关"
	if room.states.has(room.me) and room.states[room.me][3]:
		return "先解开双手，再启动机关"
	return "启动机关 · " + station_names[idx]


func use_station(item) -> bool:
	if station_hint(item).is_empty():
		return false
	var now = Time.get_ticks_msec()
	if now < local_cooldown:
		return true
	local_cooldown = now + 350
	var index = stations.find(item.key)
	if room.host:
		_switch(room.me, index)
	else:
		room.states[room.me] = room.snapshot()
		room.net.sync()
		room.send(1, ["act13_switch", round_id, index])
	return true


func _switch(id, index):
	if not room.host or not _active(id) or mode != COOP or not applied:
		return
	if not index is int or index < 0 or index >= stations.size() or activated[index]:
		return
	if room.down_now(id) or room.states[id][3] or room.states[id][9] >= 0 or room.channels.has(id):
		room.action_note(id, "请先解开双手并结束当前动作")
		return
	if activated.has(id):
		room.action_note(id, "请让另一名队友启动此处机关")
		return
	var pos = room.position_of(id)
	var area = station_areas[index]
	if plan.location_at(pos) != station_rooms[index] or pos.distance_to(pos.clamp(area.position, area.end)) > 33.:
		room.action_note(id, "请靠近" + station_names[index] + ("再点「家具」" if room.touch_ui else "再按 Y"))
		return
	activated[index] = id
	room.room_note(room.nickname(id) + " 启动了" + station_names[index] + "机关")
	_publish()


func joined(id):
	if room.host and offer_owner:
		_send_offer(id)
	if room.host and (mode or event_choice or notice_end > Time.get_ticks_msec()):
		_send_view(id, Time.get_ticks_msec())


func left(id):
	if not room.host:
		return
	throttle.erase(id)
	throttle.erase(-id)
	throttle.erase(100 + id)
	if offer_owner == id:
		_close_offer("发起人已离开，邀请取消")
	elif offer_members.has(id):
		offer_members.erase(id)
		_settle_offer(false, true)
	if mode == RACE:
		next_publish = 0
	if mode == COOP:
		for i in activated.size():
			if activated[i] == id:
				activated[i] = 0
		next_publish = 0


func _publish():
	if not room.host:
		return
	var now = Time.get_ticks_msec()
	next_publish = now + 8000
	for id in room.peers:
		_send_view(id, now)
	if _showing_race():
		_render_race()
	elif opened and mode and is_instance_valid(begin_button) and begin_button.visible:
		choose_duration.select(limit_choice)
		choose_outfit.select(outfit)
		choose_event.select(event_choice)
		_select(mode)
	_draw_hud(now)


func _send_view(id, now):
	# Never send room identities, host controls or local absolute timestamps.
	var ids = []
	for j in participants:
		if (j == room.me or room.peers.has(j)) and room.net.secrets.get(j, "") == participants[j][0]:
			ids.append(j)
	# Zero represents an active round without a deadline, including on reconnect.
	var remaining = maxi(1, ends_at - now) if ends_at > 0 else 0
	room.send(
		id,
		[
			"act13_view",
			round_id,
			mode,
			applied,
			clampi(start_at - now, 0, 3000),
			remaining,
			ids,
			activated,
			scores,
			occupied.size(),
			end_notice,
			maxi(0, notice_end - now),
			event_choice,
			event_text,
			maxi(0, event_end - now),
			maxi(0, dark_until - now),
			outfit
		]
	)


func receive(id, msg) -> bool:
	if not msg is Array or msg.is_empty() or not msg[0] is String or msg[0] not in OPS:
		return false
	var now = Time.get_ticks_msec()
	if room.host:
		if not room.peers.has(id) or id == room.me:
			return true
		if msg[0] in ["act13_offer", "act13_reply", "act13_cancel"]:
			_race_command(id, msg, now)
		elif msg[0] == "act13_request" and msg.size() == 1:
			if now >= throttle.get(id, 0):
				throttle[id] = now + 900
				joined(id)
		elif (
			msg[0] == "act13_switch" and msg.size() == 3 and msg[1] is int and msg[1] == round_id and msg[2] is int
		):
			var key = -id
			if now >= throttle.get(key, 0):
				throttle[key] = now + 300
				_switch(id, msg[2])
		return true
	if id != 1:
		return true
	if msg[0] == "act13_invite":
		_read_offer(msg, now)
		return true
	if msg[0] == "act13_reason" and msg.size() == 2 and msg[1] is String and msg[1].length() < 64:
		_race_error(room.me, msg[1])
		return true
	if msg[0] == "act13_energy" and msg.size() == 3 and msg[1] is int and msg[1] == round_id and msg[2] is int:
		_energy(msg[2])
	if msg[0] != "act13_view" or not _valid_view(msg):
		return true
	round_id = msg[1]
	mode = msg[2]
	applied = msg[3]
	start_at = now + msg[4]
	ends_at = now + msg[5] if msg[5] > 0 else 0
	participants.clear()
	for j in msg[6]:
		participants[j] = true
	activated = msg[7]
	scores = msg[8]
	occupied.resize(msg[9])
	end_notice = msg[10]
	notice_end = now + msg[11]
	event_choice = msg[12]
	event_text = msg[13]
	event_end = now + msg[14]
	dark_until = now + msg[15]
	outfit = msg[16]
	if _showing_race():
		_render_race()
	_draw_hud(now)
	return true


func _valid_view(m) -> bool:
	if m.size() != 17 or not m[3] is bool or not m[10] is String or not m[13] is String:
		return false
	for i in [1, 2, 4, 5, 9, 11, 12, 14, 15, 16]:
		if not m[i] is int or m[i] < 0 or m[i] > 1000000:
			return false
	if (
		m[1] < round_id
		or m[2] >= MODES.size()
		or m[9] > 16
		or m[12] >= EVENTS.size()
		or m[16] >= room.OUTFIT_NAMES.size()
	):
		return false
	if m[10].length() > 72 or m[13].length() > 72:
		return false
	for i in [6, 7, 8]:
		if not m[i] is Array or m[i].size() > 16:
			return false
	if m[7].size() != 2:
		return false
	for i in m[6] + m[7]:
		if not i is int or i < 0 or i > 16:
			return false
	for row in m[8]:
		if (
			not row is Array
			or row.size() != 3
			or not row[0] is int
			or not row[1] is String
			or row[1].length() > 20
			or not row[2] is int
			or row[2] < 0
		):
			return false
	return true


func _time_left(now, prefix = ""):
	return prefix + _clock(ends_at - now) if ends_at > 0 else "不限时"


func _result_time(ms):
	return _clock(ms) if ms >= 3600000 else "%.1f秒" % (ms / 1000.)


func _clock(ms):
	var seconds = ceili(maxi(0, ms) / 1000.)
	if seconds >= 3600:
		return "%d:%02d:%02d" % [seconds / 3600, (seconds / 60) % 60, seconds % 60]
	return "%02d:%02d" % [seconds / 60, seconds % 60]


func _ranking(now):
	if scores.is_empty():
		return "本轮无人完成" if mode == SANDBOX else "解开全部装备，按完成用时排名"
	var first = (int(now / 3500) % ceili(scores.size() / 2.)) * 2
	var line = []
	for i in range(first, mini(first + 2, scores.size())):
		var r = scores[i]
		line.append("%d. %s  %s" % [i + 1, r[1].left(6), _result_time(r[2])])
	return "      ".join(line)


func _draw_hud(now):
	if not is_instance_valid(hud):
		return
	var hide_ui = opened or room.busy_ui() or room.orig.backdrop.visible
	dark.visible = now < dark_until and not hide_ui
	var waiting = offer_owner and offer_members.get(room.me, -1) >= 0
	hud.visible = (
		not hide_ui
		and (
			waiting
			or (mode != SANDBOX and participants.has(room.me))
			or now < event_end
			or now < notice_end
			or now < invite_note_end
		)
	)
	if not hud.visible:
		return
	var top = ""
	var sub = ""
	if waiting:
		var kind = "单挑" if duel else "组赛"
		top = (
			(kind + "邀请  ·  " + room.nickname(offer_owner) if invited() else kind + "  ·  等待回复")
			+ "    "
			+ (_clock(offer_close - now) if now < offer_close else "等待确认")
		)
		sub = "点「比赛邀请」后选择接受或拒绝" if invited() else "可在「脱困比赛」查看进度"
	elif mode == SANDBOX and now < invite_note_end:
		top = invite_note
		sub = "可在「脱困比赛」重新邀请"
	elif mode == SANDBOX:
		if now < notice_end:
			top = end_notice
			sub = _ranking(now) if not scores.is_empty() or top.contains("脱困赛") else "已回到自由沙盒"
		else:
			top = "随机事件"
			sub = event_text
	elif not applied:
		top = "%s   ·   %d 秒后开始" % [MODES[mode], ceili(maxi(0, start_at - now) / 1000.)]
		sub = "本轮预设  " + str(room.OUTFIT_NAMES[outfit]) + "  ·  计时开始时统一穿戴"
	elif mode == RACE:
		var place = _rank(room.me)
		top = (
			"脱困赛   "
			+ _time_left(now)
			+ "   ·   "
			+ ("第 %d 名   %s" % [place, _result_time(scores[place - 1][2])] if place else "已完成 %d 人" % scores.size())
		)
		sub = _ranking(now)
	else:
		top = (
			"合作逃脱   "
			+ _time_left(now)
			+ "   ·   机关 %d/2   ·   集合 %d/%d" % [2 - activated.count(0), occupied.size(), participants.size()]
		)
		if activated.has(0):
			if activated.count(0) == 2:
				sub = ("解开双手，分头到%s和%s点「家具」" if room.touch_ui else "解开双手，分头到%s和%s按 Y") % station_names
			else:
				sub = (
					("请另一名队友前往" if activated.has(room.me) else "到")
					+ station_names[activated.find(0)]
					+ ("点「家具」" if room.touch_ui else "按 Y")
				)
		else:
			sub = "互助解开全部装备，全员到%s集合" % meeting_room
	if now < event_end and not waiting and now >= invite_note_end:
		sub = event_text
	if mode and not participants.has(room.me):
		sub = "本轮旁观中，下一轮可参加"
	if headline.text != top:
		headline.text = top
	if hint.text != sub:
		hint.text = sub


func _process(_delta):
	if not is_instance_valid(room) or room.loading or not room.me or not is_instance_valid(room.stage):
		return
	var now = Time.get_ticks_msec()
	if now < next_tick:
		return
	next_tick = now + 100
	if opened and (room.leaving.visible or room.typing or get_tree().paused or room.orig.trying):
		close_view()
	if room.host and (offer_owner or mode or event_choice):
		_host_tick(now)
	if _showing_race():
		if race_roster != _race_names():
			_render_race()
		_race_clock(now)
	if (
		mode
		or offer_owner
		or hud.visible
		or dark.visible
		or now < event_end
		or now < notice_end
		or now < invite_note_end
	):
		_draw_hud(now)
