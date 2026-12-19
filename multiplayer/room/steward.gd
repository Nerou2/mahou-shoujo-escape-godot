extends Node
# The host controls this overlay. Only the chat rule needs a separate wire message.
const POLICY = "house_gag"
const GROUP_NAMES = ["头颈", "手胸", "臀腿", "敏感部位"]
const CARD_SIZE = Vector2(690, 592)
var room
var gag_mode = false
var opened = false
var holder
var card
var mode_buttons = []
var group_buttons = []
var target_pick
var outfit_pick
var slot_pick
var item_pick
var outfit_apply
var outfit_clear
var equip
var release
var plus
var minus
var status
var summary
var target = 0
var section = 0
var slot_idx = -1
var player_ids = []
var current_rows = []
var next_refresh = 0


func setup(source):
	room = source
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func receive(id, msg) -> bool:
	if not msg is Array or msg.is_empty() or not msg[0] is String or msg[0] != POLICY:
		return false
	if room.host or id != 1 or msg.size() != 2 or not msg[1] is bool:
		return true
	if gag_mode != msg[1]:
		gag_mode = msg[1]
		room.message("口球聊天 · 免费发送呜声" if gag_mode else "口球聊天 · 正常说话，每字 1 点魔力")
	return true


func joined(id):
	if room.host and id != room.me:
		room.send(id, [POLICY, gag_mode])
	next_refresh = 0


func left(id):
	# A new occupant of the same player number must be selected explicitly.
	if opened and room.host:
		if target == id:
			target = 0
			current_rows.clear()
			_rescan()
		player_ids.clear()
		next_refresh = 0


func _set_policy(value):
	if not room.host or not opened or value == gag_mode:
		return
	gag_mode = value
	for id in room.peers:
		room.send(id, [POLICY, gag_mode])
	_paint_choices(mode_buttons, int(gag_mode))


func open_menu():
	if not room.host or not room.me or room.loading or room.typing or room.leaving.visible:
		return
	if not is_instance_valid(card):
		_build()
	room.panel.hide()
	room.wheel.hide()
	room.holding = 0
	if is_instance_valid(room.viewer) and room.viewer.opened:
		room.viewer.close_view()
	if is_instance_valid(room.atlas) and room.atlas.opened:
		room.atlas.close_view()
	room.stage.player._release_controls()
	room.stage.player.techniques.cancel_input()
	opened = true
	holder.show()
	if not room.states.has(target):
		target = room.me
	_layout()
	_paint_choices(mode_buttons, int(gag_mode))
	_paint_choices(group_buttons, section)
	_players()
	_rescan()
	set_process(true)


func close_view():
	if not opened:
		return
	opened = false
	for picker in [target_pick, outfit_pick, slot_pick, item_pick]:
		if is_instance_valid(picker):
			picker.get_popup().hide()
	holder.hide()
	set_process(false)


func _activities():
	if not room.host or not opened or not is_instance_valid(room.activities):
		return
	close_view()
	room.activities.open_menu()


func _shadow():
	if not room.host or not opened:
		return
	close_view()
	room.open_extension(room.shadow)


func _expedition():
	if not room.host or not opened or not is_instance_valid(room.expedition):
		return
	close_view()
	room.expedition.open_menu()


func _layout():
	if not is_instance_valid(card):
		return
	var sz = get_viewport().get_visible_rect().size
	var ratio = minf(1.18, minf((sz.x - 24.) / CARD_SIZE.x, (sz.y - 24.) / CARD_SIZE.y))
	card.scale = Vector2.ONE * maxf(.01, ratio)
	card.position = ((sz - card.scale * CARD_SIZE) * .5).round()
	for picker in [target_pick, outfit_pick, slot_pick, item_pick]:
		picker.get_popup().max_size = Vector2i(maxi(1, int(sz.x - 12)), maxi(1, int(sz.y - 20)))


func _label(x, y, w, h, text, sz = 17, tint = "b9cce9"):
	var label = room.widget(card, Label.new(), x, y, w, h, text, sz, tint)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _rule(y):
	var rule = ColorRect.new()
	card.add_child(rule)
	rule.position = Vector2(26, y)
	rule.size = Vector2(CARD_SIZE.x - 52, 1)
	rule.color = Color("41516c")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _style(btn, gold):
	room.paint_button(btn, gold)
	var dim = StyleBoxFlat.new()
	dim.bg_color = Color("202a40")
	dim.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("disabled", dim)
	btn.add_theme_color_override("font_disabled_color", Color("8291aa"))


func _button(x, y, w, h, text, cb, gold = false):
	var btn = room.button(card, x, y, w, h, text, cb)
	btn.add_theme_font_size_override("font_size", 18)
	_style(btn, gold)
	return btn


func _pick(x, y, w):
	var btn = room.widget(card, OptionButton.new(), x, y, w, 42, "", 18)
	btn.fit_to_longest_item = false
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.get_popup().add_theme_font_override("font", room.font)
	btn.get_popup().add_theme_font_size_override("font_size", 17)
	btn.get_popup().add_theme_constant_override("v_separation", 10)
	_style(btn, false)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style = btn.get_theme_stylebox(state).duplicate()
		style.content_margin_left = 12
		style.content_margin_right = 12
		btn.add_theme_stylebox_override(state, style)
	return btn


func _build():
	holder = CanvasLayer.new()
	holder.layer = 121
	add_child(holder)
	var shade = ColorRect.new()
	holder.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("070a16a8")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	card = Panel.new()
	holder.add_child(card)
	card.size = CARD_SIZE
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color("141b2b")
	bg.border_color = Color("cfa476")
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(10)
	card.add_theme_stylebox_override("panel", bg)
	_label(26, 11, 115, 46, "房主管理", 24, "ffdfaa")
	_button(409, 16, 136, 39, "房间活动", _activities)
	_button(557, 16, 107, 39, "关闭" if room.touch_ui else "关闭  F8", close_view)
	_rule(69)
	_label(26, 78, 143, 42, "全房口球聊天", 19, "f1f4ff")
	mode_buttons.append(_button(179, 81, 236, 40, "正常说话 · 每字 1 魔力", _set_policy.bind(false)))
	mode_buttons.append(_button(426, 81, 238, 40, "替换成呜声 · 免费", _set_policy.bind(true)))
	_rule(134)
	_label(26, 148, 97, 42, "管理对象", 19, "f1f4ff")
	target_pick = _pick(130, 148, 355)
	target_pick.item_selected.connect(_target_changed)
	summary = _label(494, 148, 170, 42, "", 17, "80e2cd")
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(26, 204, 97, 42, "整套操作", 19, "f1f4ff")
	outfit_pick = _pick(130, 204, 254)
	for idx in room.OUTFIT_NAMES.size():
		outfit_pick.add_item(room.OUTFIT_NAMES[idx], idx)
	outfit_apply = _button(396, 204, 128, 42, "替换整套", _replace, true)
	outfit_clear = _button(536, 204, 128, 42, "全部解开", _clear)
	_rule(261)
	for i in GROUP_NAMES.size():
		group_buttons.append(_button(26 + 162 * i, 277, 152, 39, GROUP_NAMES[i], _group_changed.bind(i)))
	_label(26, 327, 280, 26, "部位", 16)
	_label(318, 327, 346, 26, "装备", 16)
	slot_pick = _pick(26, 356, 280)
	slot_pick.item_selected.connect(_slot_changed)
	item_pick = _pick(318, 356, 346)
	status = _label(26, 405, 638, 38, "", 18, "80e2cd")
	equip = _button(26, 451, 152, 44, "穿戴", _equip, true)
	release = _button(188, 451, 152, 44, "解开", _release)
	minus = _button(350, 451, 152, 44, "放松  −10%", _tune.bind(-1))
	plus = _button(512, 451, 152, 44, "勒紧  +10%", _tune.bind(1))
	var endpoint_label = _label(26, 543, 638, 35, room.address_label(), 16, "80e2cd")
	endpoint_label.clip_text = true
	endpoint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label(26, 505, 638, 34, "操作立即生效。替换整套会先移除原装备，放松和勒紧只改变当前耐久。", 16)
	get_viewport().size_changed.connect(_layout)


func _paint_choices(buttons, idx):
	for i in buttons.size():
		_style(buttons[i], i == idx)


func _players():
	if target_pick.get_popup().visible:
		target_pick.get_popup().hide()
	player_ids = room.states.keys()
	player_ids.sort()
	if target not in player_ids:
		target = 0
	target_pick.clear()
	if not target:
		target_pick.add_item("请选择玩家", 0)
	for id in player_ids:
		var name_ = room.nickname(id)
		var label = "P%d" % id
		if name_ != label:
			label += "  " + name_
		if id == room.me:
			label += "  （自己）"
		target_pick.add_item(label, id)
		if id == target:
			target_pick.select(target_pick.item_count - 1)


func _target_changed(index):
	target = target_pick.get_item_id(index)
	_rescan()


func _group_changed(index):
	if index == section:
		return
	section = index
	slot_idx = -1
	_paint_choices(group_buttons, section)
	_rescan()


func _slot_changed(index):
	slot_idx = slot_pick.get_item_id(index)
	_items()


func _ready_target():
	return opened and room.host and target > 0 and room.states.has(target)


func _row(idx):
	if not _ready_target():
		return []
	for row in room.states[target][4]:
		if row[0] == idx:
			return row
	return []


func _entries(idx):
	if idx < 0 or idx >= room.slots.size():
		return []
	return room.gear.options(room.slots[idx])


func _rescan():
	var valid = _ready_target()
	current_rows = room.states[target][4].duplicate(true) if valid else []
	slot_pick.get_popup().hide()
	slot_pick.clear()
	var selected = -1
	for slot in room.gear.GROUPS[section]:
		var idx = room.slots.find(slot)
		if idx < 0:
			continue
		var occupied = not _row(idx).is_empty()
		if not occupied and _entries(idx).is_empty():
			continue
		var text = room.slot_title(slot)
		slot_pick.add_item(("●  " if occupied else "") + text, idx)
		if idx == slot_idx:
			selected = slot_pick.item_count - 1
	slot_pick.disabled = not valid or slot_pick.item_count == 0
	if slot_pick.item_count > 0:
		slot_pick.select(maxi(0, selected))
		slot_idx = slot_pick.get_selected_id()
	else:
		slot_idx = -1
	_items()


func _items():
	item_pick.get_popup().hide()
	item_pick.clear()
	var row = _row(slot_idx)
	var opts = _entries(slot_idx)
	if not row.is_empty():
		var label = room.slot_title(room.slots[slot_idx])
		for pair in room.catalog.get(room.slots[slot_idx], []):
			if pair[0] == row.slice(1):
				label = pair[1]
				break
		item_pick.add_item(label)
	elif opts.is_empty():
		item_pick.add_item("无可用装备")
	else:
		for i in opts.size():
			item_pick.add_item(opts[i][1], i)
	_refresh()


func _refresh():
	var valid = _ready_target()
	var row = _row(slot_idx)
	var wearing = not row.is_empty()
	var pair = room.states[target][10].get(slot_idx, []) if valid else []
	var count_ = current_rows.size()
	summary.text = "已穿戴 %d 件" % count_ if valid else "玩家已离开"
	outfit_pick.disabled = not valid
	outfit_apply.disabled = not valid or outfit_pick.selected < 0
	outfit_clear.disabled = not valid or count_ == 0
	equip.disabled = not valid or wearing or _entries(slot_idx).is_empty()
	item_pick.disabled = equip.disabled
	release.disabled = not wearing
	plus.disabled = not wearing or pair.size() != 2 or pair[0] >= pair[1]
	minus.disabled = not wearing or pair.size() != 2 or pair[0] <= 1.
	if not valid:
		status.text = "请重新选择玩家。"
	elif wearing and pair.size() == 2:
		status.text = "当前耐久   %d / %d    ·    %s" % [ceili(pair[0]), ceili(pair[1]), item_pick.text]
	elif wearing:
		status.text = "已穿戴   " + item_pick.text
	else:
		status.text = "该部位未穿戴装备"


func _process(_dt):
	if not opened:
		return
	if not room.host or not room.me or not is_instance_valid(room.stage) or room.leaving.visible:
		close_view()
		return
	var now = Time.get_ticks_msec()
	if now < next_refresh:
		return
	next_refresh = now + 150
	var ids = room.states.keys()
	ids.sort()
	if ids != player_ids:
		_players()
	if _ready_target() and current_rows != room.states[target][4]:
		_rescan()
	else:
		_refresh()


func _replace():
	if _ready_target() and outfit_pick.selected >= 0:
		room.host_outfit(target, outfit_pick.get_selected_id())


func _clear():
	if _ready_target() and not current_rows.is_empty():
		room.host_outfit(target, -1)


func _equip():
	if not _ready_target() or not _row(slot_idx).is_empty():
		return
	var opts = _entries(slot_idx)
	var idx = item_pick.selected
	if idx < 0 or idx >= opts.size():
		return
	var data = opts[idx][0]
	if data[0] == 24 and room.slots[slot_idx] != &"upper_rope":
		return
	room.host_edit(target, "equip", [slot_idx] + data)


func _release():
	var row = _row(slot_idx)
	if not row.is_empty():
		room.host_edit(target, "release", row.duplicate())


func _tune(sign_):
	if not _ready_target() or _row(slot_idx).is_empty():
		return
	if (sign_ > 0 and plus.disabled) or (sign_ < 0 and minus.disabled):
		return
	room.host_edit(target, "tune", [slot_idx, sign_])
