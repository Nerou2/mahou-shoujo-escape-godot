extends "res://multiplayer/room/loadout.gd"

# Each participant owns this profile. Never use TalentBuild.save() or modify
# the original progress object (the factory report still banks real finds).
const Talents = preload("res://player/talent_build.gd")
const RUNS = "user://factory_team_runs_v1.cfg"
const PROFILE = "user://factory_team_talents_v1.cfg"
const TITLES = ["天赋属性", "被动技能", "法术"]
const CARD_SIZE = Vector2(818, 702)
const ALERTS = [0, 20, 40, 70, 90, 100]
const ALERT_LABELS = ["0　无警戒", "20　低警戒", "40　中警戒", "70　高警戒", "90　高警戒", "100　最高警戒"]
var alert_select
var alert_hint
var hard_toggle
var stats = Vector3i.ZERO
var sensitivity = {}
var spells = []
var before_join = false


# The live player is initialized exactly once. Keep a separate copy of a
# guest's choices so editing the next preset cannot replace a run on rejoin.
static func prepare(player, run_key, prefer_rope = false) -> bool:
	var runs = ConfigFile.new()
	if run_key != "":
		if FileAccess.file_exists(RUNS):
			runs.load(RUNS)
		if runs.has_section(run_key):
			_read_build(player.build, runs, run_key)
			if not runs.has_section_key(run_key, "rope"):
				runs.set_value(run_key, "rope", prefer_rope)
				runs.save(RUNS)
			return runs.get_value(run_key, "rope", prefer_rope) == true
	_load_profile(player.build)
	if run_key == "":
		return prefer_rope
	var keys = runs.get_sections()
	for i in maxi(0, keys.size() - 23):
		runs.erase_section(keys[i])
	var b = player.build
	_write_build(runs, run_key, b.points, b.sensitivity, b.skills, b.loadout)
	runs.set_value(run_key, "rope", prefer_rope)
	runs.save(RUNS)
	return prefer_rope


static func _load_profile(b):
	var config = ConfigFile.new()
	if config.load(PROFILE) == OK:
		_read_build(b, config, "factory")


static func _write_build(config, section, points, sites, ranks, items):
	config.set_value(section, "points", points)
	config.set_value(section, "sensitivity", sites)
	config.set_value(section, "skills", ranks)
	config.set_value(section, "spells", items.map(func(item): return item.resource_path if item else ""))


static func _read_build(b, config, section):
	var points = config.get_value(section, "points", b.points)
	if points is Vector3i:
		b.points = points.clampi(0, 10)
	var sites = config.get_value(section, "sensitivity", {})
	if sites is Dictionary:
		for key in Talents.SENSITIVE_SITES:
			var value = sites.get(key, 0)
			if value is int:
				b.sensitivity[key] = clampi(value, 0, Talents.SENSITIVITY_CAP)
	var ranks = config.get_value(section, "skills", {})
	if ranks is Dictionary:
		b.skills.clear()
		for id in Native.NAMES:
			var rank = ranks.get(id, 0)
			if rank is int and rank in [1, 2, 3]:
				b.skills[id] = rank
	var names = config.get_value(section, "spells", [])
	if names is Array:
		b.loadout.clear()
		for item in Talents.OPTIONS:
			if item.resource_path in names:
				b.loadout.append(item)


func setup(source):
	room = source
	before_join = not room.me
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	skill_id = Native.GROUPS[0][0]


func _can_configure():
	if room.dungeon or room.coop_started or room.loading or room.waiting or room.typing:
		return false
	if before_join:
		return not room.me and room.form == "join" and is_instance_valid(room.layer)
	if not room.me or get_tree().paused or not is_instance_valid(room.expedition):
		return false
	if is_instance_valid(room.leaving) and room.leaving.visible:
		return false
	return (room.expedition.active or not room.host) and room.expedition.opened and not room.expedition.started


func _read_player():
	var b = Talents.new()
	_load_profile(b)
	stats = b.points
	sensitivity = b.sensitivity.duplicate()
	spells = b.loadout.duplicate()
	saved = b.skills.duplicate()
	draft = saved.duplicate()


func open_menu():
	if not _can_configure() or opened:
		return
	_read_player()
	if not is_instance_valid(holder):
		_build()
	opened = true
	holder.move_to_front()
	holder.show()
	_layout()
	sync_difficulty()
	_page(page)
	set_process(true)
	set_process_input(true)


func close_view():
	if not opened:
		return
	opened = false
	if is_instance_valid(alert_select):
		alert_select.get_popup().hide()
	holder.hide()
	set_process(false)
	set_process_input(false)


func _process(_dt):
	if not _can_configure():
		close_view()
		return
	if get_viewport().get_visible_rect().size != last_size:
		_layout()


func sync_difficulty():
	if not is_instance_valid(alert_select) or not is_instance_valid(room.expedition):
		return
	alert_select.disabled = not room.host
	var index = ALERTS.find(room.expedition.difficulty)
	alert_select.select(index if index >= 0 else 1)
	var available = room.expedition.difficulty >= 40
	hard_toggle.disabled = not room.host or not available
	hard_toggle.set_pressed_no_signal(room.coop_hardcore)
	alert_hint.text = "罕见、稀有掉率 ×2" if available else "警戒 40 可开启"
	hard_toggle.tooltip_text = "硬核模式由房主设置，无法局内存档，罕见与稀有掉率翻倍。"


func _hard_changed(on):
	if room.host:
		room.expedition.set_hardcore(on)
	sync_difficulty()


func _alert_changed(index):
	if not before_join and opened and _can_configure() and room.host and index in range(ALERTS.size()):
		room.expedition.set_difficulty(ALERTS[index])
	sync_difficulty()


func _layout():
	last_size = get_viewport().get_visible_rect().size
	var k = minf(1.15, minf((last_size.x - 32.) / CARD_SIZE.x, (last_size.y - 32.) / CARD_SIZE.y))
	card.scale = Vector2.ONE * k
	card.position = ((last_size - CARD_SIZE * k) * .5).round()


func _build():
	holder = ColorRect.new()
	room.layer.add_child(holder)
	holder.process_mode = Node.PROCESS_MODE_ALWAYS
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.color = Color("060d1a80")
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	card = _box(holder, 0, 0, CARD_SIZE.x, CARD_SIZE.y, "121c2e", "bf9b68")
	_label(card, 24, 10, 138, 48, "副本天赋", 24, "f3d298")
	for i in TITLES.size():
		tabs.append(_btn(card, 172 + 156 * i, 14, 146, 42, TITLES[i], _page.bind(i)))
	_btn(card, 676, 14, 120, 42, "关闭", close_view)
	if before_join:
		_label(card, 25, 71, 768, 42, "进图后天赋锁定。同一局重连沿用原天赋，新配置将在下局生效。", 18, "a8bedf")
	else:
		_label(card, 25, 71, 136, 42, "初始警戒", 20, "f4d39d")
		alert_select = room.widget(card, OptionButton.new(), 139, 70, 246, 44, "", 19)
		for i in ALERTS.size():
			alert_select.add_item(ALERT_LABELS[i], ALERTS[i])
		room.paint_button(alert_select, false)
		alert_select.add_theme_color_override("font_disabled_color", Color("d6e5fa"))
		alert_select.item_selected.connect(_alert_changed)
		hard_toggle = room.widget(card, CheckButton.new(), 405, 70, 154, 44, "硬核模式", 18)
		hard_toggle.toggled.connect(_hard_changed)
		alert_hint = _label(card, 580, 71, 220, 42, "", 17, "a8bedf")
	panel = Control.new()
	card.add_child(panel)
	panel.position = Vector2(22, 130)
	panel.size = Vector2(774, 494)
	note = _label(card, 24, 633, 770, 55, "", 17, "8fe4cf", true)


func _page(i):
	page = i
	for j in tabs.size():
		room.paint_button(tabs[j], i == j)
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	match page:
		0:
			_stats()
		1:
			_skills()
		2:
			_spells()
	_btn(panel, 0, 448, 150, 44, "撤销修改", _revert)
	_btn(panel, 164, 448, 150, 44, "本页清空", _reset)
	_btn(panel, 328, 448, 152, 44, ["属性全满", "全部三级", "全部携带"][page], _fill_page)
	_btn(panel, 496, 448, 278, 44, "保存副本天赋", _commit, true)


func _revert():
	_read_player()
	_page(page)


func _reset():
	match page:
		0:
			stats = Vector3i.ZERO
			sensitivity.clear()
		1:
			draft.clear()
		2:
			spells.clear()
	_page(page)


func _fill_page():
	match page:
		0:
			stats = Vector3i(10, 10, 10)
		1:
			for id in Native.NAMES:
				draft[id] = 3
		2:
			spells.assign(Talents.OPTIONS)
	_page(page)


func _set_stat(i, delta):
	stats[i] = clampi(stats[i] + delta, 0, 10)
	_page(0)


func _set_site(id, delta):
	sensitivity[id] = clampi(sensitivity.get(id, 0) + delta, 0, Talents.SENSITIVITY_CAP)
	_page(0)


func _stats():
	for i in 3:
		var tile = _box(panel, 0, i * 144, 476, 135, "172338")
		_label(tile, 18, 9, 160, 43, Talents.NAMES[i], 21, "f4d39d")
		_btn(tile, 265, 10, 50, 41, "−", _set_stat.bind(i, -1)).disabled = stats[i] == 0
		_label(tile, 315, 8, 91, 44, str(stats[i]), 23, "9fe4d6").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_btn(tile, 406, 10, 50, 41, "＋", _set_stat.bind(i, 1)).disabled = stats[i] == 10
		_label(tile, 18, 54, 443, 36, ["增强近战与挣扎，提升体力上限和恢复。", "加快姿势切换，更早滑脱，更不易摔倒。", "提升魔力上限、回魔与咏唱速度。"][i], 17)
		_label(
			tile,
			18,
			91,
			443,
			32,
			"5 点　%s　　 10 点　%s" % [Talents.TRAITS[2 * i], Talents.TRAITS[2 * i + 1]],
			16,
			"9cb9e1"
		)
	var detail = _box(panel, 488, 0, 286, 423, "172338")
	_label(detail, 18, 12, 250, 44, "敏感度", 20, "f4d39d")
	var idx = 0
	for key in Talents.SENSITIVE_SITES:
		var y = 66 + idx * 58
		var value = sensitivity.get(key, 0)
		_label(detail, 18, y, 90, 42, Talents.SENSITIVE_SITES[key], 17)
		_btn(detail, 111, y, 45, 42, "−", _set_site.bind(key, -1)).disabled = value == 0
		_label(detail, 155, y, 66, 42, str(value), 19, "9fe4d6").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_btn(detail, 220, y, 45, 42, "＋", _set_site.bind(key, 1)).disabled = value == Talents.SENSITIVITY_CAP
		idx += 1
	_label(detail, 18, 358, 250, 55, "各部位独立选择，无需用敏感度兑换天赋点。", 16, "a8bedf", true)
	note.text = "三项属性可自由分配，各自上限 10 点。仅影响组队副本，单机天赋和探险收益不变。"


func _choose(rank):
	if rank:
		draft[skill_id] = rank
	else:
		draft.erase(skill_id)
	_page(1)


func _skills():
	for i in 3:
		_btn(panel, i * 105, 0, 97, 39, TABS[i], _group.bind(i), i == group, 17)
	var ids = Native.GROUPS[group]
	for i in ids.size():
		var id = ids[i]
		var tag = "%d 级" % draft[id] if draft.has(id) else "未选"
		_btn(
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
	var info = _box(panel, 323, 0, 451, 437, "172338")
	_label(info, 16, 12, 418, 40, Native.NAMES[skill_id], 21, "f4d39d")
	var selected = draft.get(skill_id, 0)
	for i in 3:
		var rank = i + 1
		_btn(info, 15, 63 + i * 92, 84, 64, "%d 级" % rank, _choose.bind(rank), selected == rank, 17)
		_label(info, 112, 52 + i * 92, 322, 86, Native.rank_effect(skill_id, rank), 16, "e5edff", true)
	_btn(info, 15, 357, 110, 49, "卸下", _choose.bind(0)).disabled = not selected
	_label(info, 141, 341, 292, 82, "已选 %d / %d　·　不限技能位" % [draft.size(), Native.NAMES.size()], 17, "a8bedf", true)
	note.text = "全部技能都可选 1 至 3 级，不需要先收集录像。点击「全部三级」可一次开启所有技能。"


func _toggle_spell(item):
	if item in spells:
		spells.erase(item)
	else:
		spells.append(item)
	_page(2)


func _spells():
	var preview = Talents.new()
	preview.skills.assign(draft)
	for i in Talents.OPTIONS.size():
		var item = Talents.OPTIONS[i]
		var tile = _box(panel, (i % 2) * 392, (i / 2) * 110, 382, 102, "172338")
		_label(tile, 14, 3, 252, 40, item.resource_name, 19, "f4d39d")
		_btn(tile, 264, 5, 104, 38, "已携带" if item in spells else "携带", _toggle_spell.bind(item), item in spells, 16)
		_label(tile, 14, 46, 355, 51, preview.spell_hint(item), 16, "d6e5fa", true)
	note.text = "法术位不限，可同时携带全部 8 种可选法术。施法仍需魔力并遵循原版冷却时间。"


func _commit():
	if not opened or not _can_configure():
		return
	var config = ConfigFile.new()
	_write_build(config, "factory", stats, sensitivity, draft, spells)
	if config.save(PROFILE) != OK:
		note.text = "未能保存副本天赋，请重试。"
		return
	saved = draft.duplicate()
	note.text = "已保存。首次进入副本时生效，本局内无法更改。"
