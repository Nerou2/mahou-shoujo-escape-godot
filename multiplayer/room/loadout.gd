extends Node

# Room-only configuration. Never save or bank progress through TalentBuild.
const Native = preload("res://player/skills.gd")
const PATH = "user://house_coop_loadout_v1.cfg"
const LIMIT = Native.MAX_SLOTS
const COUNT = 6
const SIZE = Vector2(818, 646)
const TABS = ["普通", "罕见", "稀有"]
const OFF = {
	&"home": "需要原厂的旧工具间或员工休息室",
	&"eye": "大宅里没有工厂挂钩、墙缝和巡逻敌人",
	&"sense": "大宅里没有魔力漩涡、巡逻敌人和保险箱",
	&"blade": "联机房间已禁用魔力刃",
	&"focus": "需要工厂的追击战斗",
	&"wave": "房间对战使用联机攻击规则",
	&"pyramid": "大宅里没有收押流程",
	&"contortion": "联机房间已禁用滑脱"
}
const NOTES = {
	&"power": "影响原版力量与挣扎，不改变房间的固定攻击伤害。",
	&"affinity": "大宅没有魔力漩涡，仅 3 级的回魔加成生效。",
	&"lucid": "作用于原生冷却，房间的出招间隔仍由房主统一处理。",
	&"toes": "仅保留挣扎、敏感度和施法手势效果，禁用的法术不会开放。",
	&"luck": "大宅没有战利品箱，仅前两级生效。",
	&"reserve": "增加魔力储存容量，不会直接补充魔力。"
}

var room
var p
var opened = false
var presets = {}
var saved = {}
var draft = {}
var base_toes = 0
var page = 0
var slot_index = 0
var group = 0
var skill_id = &"swift"
var holder
var card
var panel
var heading
var note
var tabs = []
var prompt
var waiting = ""
var suspended = []
var last_size = Vector2.ZERO
var current_rows = []


func setup(source):
	room = source
	p = room.stage.player
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	base_toes = maxi(0, p.body.sensitivity(&"toes") - Native.TOE_BONUS[clampi(p.body.toe_rank, 0, 3)])
	var file = ConfigFile.new()
	var initial = p.build.skills
	if file.load(PATH) == OK:
		initial = file.get_value("room", "skills", initial)
		var stored = file.get_value("room", "presets", {})
		if stored is Dictionary and file.get_value("room", "slots", []) == room.slots:
			for i in COUNT:
				if stored.has(i) and _valid_rows(stored[i]):
					presets[i] = stored[i]
	if initial is Dictionary:
		for id in Native.NAMES:
			var rank = initial.get(id, 0)
			if not rank is int or rank < 1 or rank > 3 or OFF.has(id):
				continue
			var level = _allowed_rank(id, rank)
			if level > 0 and Native.cost(saved) + Native.COST[id] <= LIMIT:
				saved[id] = level
	_activate(saved)


func _allowed_rank(id, rank):
	if id == &"affinity" and rank != 3:
		return 0
	if id == &"luck" and rank > 2:
		return 2
	return rank


func _valid_rows(rows):
	return room.valid_preset(rows)


func _save():
	var file = ConfigFile.new()
	file.set_value("room", "skills", saved)
	file.set_value("room", "slots", room.slots)
	file.set_value("room", "presets", presets)
	return file.save(PATH) == OK


func _activate(active):
	# Apply only the character's in-memory passive ranks. Spell slots and practice are independent.
	var old_stamina = p.stamina
	p.build.skills.clear()
	for id in active:
		p.build.skills[id] = active[id]
	p.body.toe_rank = p.build.skill(&"toes")
	p.body._sensitivity[&"toes"] = clampi(base_toes + Native.TOE_BONUS[p.body.toe_rank], 0, 10)
	p.mana_storage_capacity = int(p.mana_limit) + 20 * p.build.skill(&"reserve")
	p.pleasure.maximum = 100. + 20. * p.build.skill(&"patience")
	p.sync_skill_room()
	p._sync_stamina_limit()
	if p.stamina > old_stamina:
		p.stamina = old_stamina
	for item in p.body._worn.values():
		if item.motor:
			item.motor.special_only = p.build.skill(&"luck") > 0
	room.sent = -1000


func open_menu():
	if opened:
		close_view()
		return
	if (
		not room.me
		or room.typing
		or room.leaving.visible
		or room.progress.visible
		or room.orig.trying
		or get_tree().paused
	):
		return
	if is_instance_valid(room.atlas) and room.atlas.opened:
		room.atlas.close_view()
	if is_instance_valid(room.viewer) and room.viewer.opened:
		room.viewer.close_view()
	room.holding = 0
	room.panel.hide()
	room.wheel.hide()
	if not is_instance_valid(holder):
		_build()
	p._release_controls()
	p.techniques.cancel_input()
	p.chat_active = true
	suspended.clear()
	for obj in room.stage.find_children("*", "", true, false) + [room.stage]:
		if obj != self and obj.is_processing_input():
			obj.set_process_input(false)
			suspended.append(obj)
	draft = saved.duplicate()
	opened = true
	holder.show()
	_layout()
	_page(page)
	set_process(true)
	set_process_input(true)


func contains_point(point):
	return opened and card.get_global_rect().has_point(point)


func close_view():
	if not opened:
		return
	opened = false
	if is_instance_valid(holder):
		holder.hide()
	for obj in suspended:
		if is_instance_valid(obj):
			obj.set_process_input(true)
	suspended.clear()
	if is_instance_valid(p):
		p.chat_active = false
		p._release_controls()
	set_process(false)
	set_process_input(false)


func _input(event):
	if not opened or not event is InputEventKey:
		return
	if event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_F7]:
		if waiting != "":
			_cancel()
		else:
			close_view()
	get_viewport().set_input_as_handled()


func _exit_tree():
	if is_instance_valid(holder):
		holder.queue_free()


func _process(_dt):
	if not room.me or not room.states.has(room.me) or room.leaving.visible or get_tree().paused:
		close_view()
		return
	if get_viewport().get_visible_rect().size != last_size:
		_layout()
	if page == 0 and current_rows != room.states[room.me][4]:
		_cancel()
		_page(0)


func _style(bg, border = "34445e"):
	var s = StyleBoxFlat.new()
	s.bg_color = Color(bg)
	s.border_color = Color(border)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	return s


func _box(parent, x, y, w, h, bg, border = "34445e"):
	var q = Panel.new()
	parent.add_child(q)
	q.position = Vector2(x, y)
	q.size = Vector2(w, h)
	q.add_theme_stylebox_override("panel", _style(bg, border))
	return q


func _label(parent, x, y, w, h, words, sz = 18, col = "e7edff", wrap = false):
	var l = room.widget(parent, Label.new(), x, y, w, h, words, sz, col)
	l.add_theme_constant_override("outline_size", 0)
	l.clip_text = true
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _btn(parent, x, y, w, h, words, cb, active = false, sz = 18):
	var b = room.button(parent, x, y, w, h, words, cb)
	room.paint_button(b, active)
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_stylebox_override("disabled", _style("1a2539", "2a3b54"))
	b.add_theme_color_override("font_disabled_color", Color("7585a2"))
	return b


func _build():
	holder = ColorRect.new()
	room.layer.add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.color = Color("060d1a80")
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	card = _box(holder, 0, 0, SIZE.x, SIZE.y, "121c2e", "bf9b68")
	_label(card, 24, 10, 140, 48, "个人设置", 24, "f3d298")
	tabs = [
		_btn(card, 175, 14, 168, 42, "装备预设", _page.bind(0)), _btn(card, 352, 14, 168, 42, "被动技能", _page.bind(1))
	]
	_btn(card, 676, 14, 120, 42, "关闭" if room.touch_ui else "关闭  F7", close_view)
	panel = Control.new()
	card.add_child(panel)
	panel.position = Vector2(22, 74)
	panel.size = Vector2(774, 494)
	note = _label(card, 24, 577, 770, 55, "", 17, "8fe4cf", true)
	prompt = ColorRect.new()
	card.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompt.color = Color("080c17ca")
	var popup = _box(prompt, 158, 222, 502, 190, "19243b", "bc9e71")
	heading = _label(popup, 22, 21, 460, 67, "", 20, "f4d39d", true)
	_btn(popup, 22, 110, 218, 50, "取消", _cancel)
	_btn(popup, 257, 110, 221, 50, "确定", _confirm, true)
	prompt.hide()


func _layout():
	last_size = get_viewport().get_visible_rect().size
	var k = minf(1.15, minf((last_size.x - 32.) / SIZE.x, (last_size.y - 32.) / SIZE.y))
	card.scale = Vector2.ONE * k
	card.position = ((last_size - SIZE * k) * .5).round()


func _page(i):
	_cancel()
	page = i
	for j in 2:
		room.paint_button(tabs[j], i == j)
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	if page == 0:
		_presets()
	else:
		_skills()


func _ask(op):
	waiting = op
	if op == "erase":
		heading.text = "清空预设 %d？当前穿戴不会改变。" % (slot_index + 1)
	elif op == "write":
		heading.text = "用当前装备覆盖预设 %d？" % (slot_index + 1)
	else:
		heading.text = "将预设 %d 应用到自己身上？" % (slot_index + 1)
	prompt.show()


func _cancel():
	waiting = ""
	prompt.hide()


func _confirm():
	var op = waiting
	_cancel()
	if op == "apply":
		if not presets.has(slot_index) or not _valid_rows(presets[slot_index]):
			return
		if room.down_now(room.me) or room.body.has_bindings() or not room.states[room.me][4].is_empty():
			note.text = "请先解除所有装备并恢复行动，再应用预设。"
			return
		var selected = presets[slot_index].duplicate(true)
		close_view()
		room.submit_action(room.me, "preset", selected)
	else:
		_write(op == "erase")


func _select_slot(i):
	slot_index = i
	_page(0)


func _write(erase):
	var old = presets.duplicate(true)
	if erase:
		presets.erase(slot_index)
	else:
		var rows = room.states[room.me][4]
		if not _valid_rows(rows):
			note.text = "请先穿戴要保存的装备。"
			return
		presets[slot_index] = rows.duplicate(true)
	if not _save():
		presets = old
		note.text = "写入本地配置失败，原预设已保留。"
		return
	_page(0)
	note.text = ("已清空预设 %d" if erase else "当前装备已保存到预设 %d") % (slot_index + 1)


func _store():
	if presets.has(slot_index):
		_ask("write")
	else:
		_write(false)


func _entries(rows):
	var result = []
	var shared = false
	for row in rows:
		var slot = room.slots[row[0]]
		if slot == &"upper_rope":
			continue
		if row[1] in [4, 28]:
			if shared:
				continue
			shared = true
		var title = room.slot_title(slot)
		var description = NativeBinding.TYPES[row[1]].name
		for option in room.catalog.get(slot, []):
			if option[0] == row.slice(1):
				description = option[1]
				break
		result.append([title, description])
	return result


const NativeBinding = preload("res://player/restraint.gd")


func _presets():
	current_rows = room.states[room.me][4].duplicate(true)
	_label(panel, 0, 0, 274, 41, "本机预设   /   %d 个位置" % COUNT, 18, "afc0df")
	for i in COUNT:
		var status = "空" if not presets.has(i) else "%d 件" % _entries(presets[i]).size()
		_btn(
			panel,
			0,
			50 + i * 65,
			235,
			53,
			"预设 %d      ·      %s" % [i + 1, status],
			_select_slot.bind(i),
			i == slot_index
		)
	var rows = presets.get(slot_index, [])
	var entries = _entries(rows)
	var side = _box(panel, 252, 0, 522, 425, "172338")
	_label(side, 18, 8, 475, 39, "预设 %d    ·    %d 件装备" % [slot_index + 1, entries.size()], 20, "f4d39d")
	if rows.is_empty():
		_label(side, 25, 72, 465, 122, "这个位置还没有保存装备。\n穿戴好装备后，点击下方「保存当前」即可记录。", 18, "c1cde5", true)
	else:
		var area = ScrollContainer.new()
		side.add_child(area)
		area.position = Vector2(14, 58)
		area.size = Vector2(494, 352)
		area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var list = VBoxContainer.new()
		area.add_child(list)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for entry in entries:
			var row = Control.new()
			row.custom_minimum_size = Vector2(0, 34)
			list.add_child(row)
			_label(row, 4, 0, 176, 34, entry[0], 16, "acc1dc")
			_label(row, 181, 0, 289, 34, entry[1], 17)
	_btn(panel, 0, 446, 235, 46, "保存当前", _store).disabled = current_rows.is_empty()
	_btn(panel, 252, 446, 191, 46, "清空预设", _ask.bind("erase")).disabled = rows.is_empty()
	_btn(panel, 458, 446, 316, 46, "应用到自己", _ask.bind("apply"), true).disabled = (
		rows.is_empty() or not current_rows.is_empty()
	)
	note.text = "预设保存在本机。仅在没有穿戴装备且能行动时可应用，已有装备不会被替换。"


func _group(i):
	group = i
	skill_id = Native.GROUPS[i][0]
	_page(1)


func _select_skill(id):
	skill_id = id
	_page(1)


func _choose(rank):
	if OFF.has(skill_id) or _allowed_rank(skill_id, rank) != rank:
		return
	var proposal = draft.duplicate()
	if rank:
		proposal[skill_id] = rank
	else:
		proposal.erase(skill_id)
	if Native.cost(proposal) > LIMIT:
		note.text = "技能位不足，请先卸下其他技能。"
		return
	draft = proposal
	_page(1)


func _reset():
	draft.clear()
	_page(1)


func _commit():
	if not Native.valid(draft, Native.MAX_EXTRA):
		note.text = "技能配置无效，请检查已选技能。"
		return
	if room.down_now(room.me):
		note.text = "倒地期间无法切换技能，请恢复后再试。"
		return
	if p.pleasure.value >= 100. + 20. * draft.get(&"patience", 0):
		note.text = "当前数值已超过调整后的上限，请稍后再试。"
		return
	var old = saved
	saved = draft.duplicate()
	if not _save():
		saved = old
		note.text = "保存失败，已保留原技能配置。"
		return
	_activate(saved)
	_page(1)
	note.text = "被动技能已生效，下次联机自动使用。原有熟练度已保留。"


func _skills():
	var cost = Native.cost(draft)
	for i in 3:
		_btn(panel, i * 105, 0, 97, 39, TABS[i], _group.bind(i), i == group, 17)
	var ids = Native.GROUPS[group]
	for i in ids.size():
		var id = ids[i]
		var tag = "单机" if OFF.has(id) else ("%d 级" % draft[id] if draft.has(id) else "%d 位" % Native.COST[id])
		var pick = _btn(
			panel,
			0,
			49 + i * 49,
			307,
			42,
			Native.NAMES[id] + "     ·     " + tag,
			_select_skill.bind(id),
			skill_id == id,
			17
		)
		if OFF.has(id) and id != skill_id:
			pick.add_theme_color_override("font_color", Color("96a7c1"))
	var info = _box(panel, 323, 0, 451, 437, "172338")
	_label(info, 16, 12, 418, 40, Native.NAMES[skill_id] + "    ·    占 %d 位" % Native.COST[skill_id], 21, "f4d39d")
	var selected = draft.get(skill_id, 0)
	for i in 3:
		var rank = i + 1
		var choose = _btn(info, 15, 63 + i * 92, 84, 64, "%d 级" % rank, _choose.bind(rank), selected == rank, 17)
		choose.disabled = OFF.has(skill_id) or _allowed_rank(skill_id, rank) != rank
		var words = Native.rank_effect(skill_id, rank)
		_label(info, 112, 52 + i * 92, 322, 86, words, 16, "a7b6d1" if choose.disabled else "e5edff", true)
	_btn(info, 15, 357, 110, 49, "卸下", _choose.bind(0)).disabled = not selected
	_label(info, 140, 335, 294, 94, OFF.get(skill_id, NOTES.get(skill_id, "选择等级后点击「保存并启用」。")), 15, "a8bedf", true)
	_label(panel, 0, 448, 305, 44, "技能位   %d / %d    ·    已选 %d 项" % [cost, LIMIT, draft.size()], 18, "9fe4d6")
	_btn(panel, 323, 448, 133, 44, "清空选择", _reset)
	_btn(panel, 468, 448, 306, 44, "保存并启用", _commit, true)
	note.text = "仅在联机房间生效。标为「单机」的技能仅供查看。关闭前请先保存更改。"
