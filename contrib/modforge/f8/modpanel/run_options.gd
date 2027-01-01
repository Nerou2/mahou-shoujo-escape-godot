extends Node

const Mode := preload("res://modpanel/availability.gd")
const Terms := preload("res://factory/terms.gd")
const Inventory := preload("res://player/inventory.gd")
const PanelStyle := preload("res://modpanel/ui_skin.gd")
const Stats := preload("res://player/talent_build.gd")
const FUTURE := {
	"weak_start":"仅在开局设置体力。", "empty_mana":"仅在开局设置魔力。",
	"early":"首次查房时间已在开局确定。", "no_cargo":"不会改变已带入的物品。",
	"traps":"不会重新生成地板陷阱。", "ambush":"不会重新布置陷阱。",
	"drones":"不会补生成开局巡卫，后续增援上限会随之变化。",
	"shackles":"原版尚未实现此项的配发动作。"
}

var host
var _enabled := false
var _stage: Node
var _idle: Label
var _page: VBoxContainer
var _inputs: Array[LineEdit] = []
var _sense := {}
var _sense_base: Label
var _values := {}
var _descriptions := {}
var _original: Label
var _summary: Label
var _categories: OptionButton
var _sections: Array[VBoxContainer] = []

func setup(panel, body: VBoxContainer) -> void:
	host = panel
	_idle = host.label(body, "进入对局后可临时调整天赋和条例。")
	_page = VBoxContainer.new()
	body.add_child(_page)
	_page.hide()
	var stats: VBoxContainer = host.section(_page, "临时天赋")
	_original = host.label(stats, "")
	var line: HBoxContainer = host.row(stats)
	for title in Stats.NAMES:
		host.label(line, title)
		var field := LineEdit.new()
		field.custom_minimum_size.x = 124
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.alignment = HORIZONTAL_ALIGNMENT_CENTER
		field.accessibility_name = title + "点数"
		field.focus_entered.connect(field.select_all)
		field.text_submitted.connect(_apply_stats.unbind(1))
		line.add_child(field)
		_inputs.append(field)
	var actions: HBoxContainer = host.row(stats)
	host.button(actions, "应用天赋", _apply_stats)
	host.button(actions, "恢复开局天赋", _reset_stats)
	PanelStyle.tint(host.label(stats, "输入非负整数。总点数不限，单项可以超过 10 点。5 点和 10 点的特性只解锁一次。"), PanelStyle.QUIET, 16)
	var senses: VBoxContainer = host.section(_page, "临时敏感度")
	_sense_base = host.label(senses, "")
	var grid := GridContainer.new()
	grid.columns = 6
	senses.add_child(grid)
	for site: StringName in Stats.SENSITIVE_SITES:
		var title: String = Stats.SENSITIVE_SITES[site]
		host.label(grid, title)
		var input := LineEdit.new()
		input.custom_minimum_size.x = 125
		input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		input.accessibility_name = title + "敏感度"
		input.focus_entered.connect(input.select_all)
		input.text_submitted.connect(_apply_senses.unbind(1))
		grid.add_child(input)
		_sense[site] = input
	var sense_actions: HBoxContainer = host.row(senses)
	host.button(sense_actions, "应用敏感度", _apply_senses)
	host.button(sense_actions, "恢复开局敏感度", _reset_senses)
	_sense_note(senses)
	var controls: VBoxContainer = host.section(_page, "临时条例")
	_summary = host.label(controls, "")
	var tools: HBoxContainer = host.row(controls)
	_categories = OptionButton.new()
	_categories.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(_categories)
	host.button(tools, "恢复开局条例", _reset_terms)
	PanelStyle.tint(host.label(controls, "选择档位后立即生效。已发生的效果不撤销，开局事件不重做。读档或新开局后，临时设置失效。"), PanelStyle.QUIET, 16)
	for group in Terms.GROUPS:
		_categories.add_item(group)
		var section := VBoxContainer.new()
		controls.add_child(section)
		_sections.append(section)
	for key: String in Terms.RULES:
		var rule: Array = Terms.RULES[key]
		var group_box: VBoxContainer = _sections[rule[0]]
		group_box.add_child(HSeparator.new())
		var row: HBoxContainer = host.row(group_box)
		var name_label: Label = host.label(row, rule[1])
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var option := OptionButton.new()
		option.custom_minimum_size.x = 208
		option.accessibility_name = rule[1]
		option.add_item("关闭")
		for i in rule[3].size():
			var amount: String = rule[3][i][0]
			option.add_item(amount if rule[3].size() == 1 else "%d 级 · %s" % [i + 1, amount])
		option.item_selected.connect(_change_term.bind(key))
		row.add_child(option)
		_values[key] = option
		_descriptions[key] = PanelStyle.tint(host.label(group_box, ""), PanelStyle.QUIET, 16)
	_categories.item_selected.connect(_show_group)
	_show_group(0)

func _sense_note(body: Control) -> void:
	PanelStyle.tint(host.label(body, "各部位可独立设置非负整数，允许超过 10 点，不消耗天赋点。"), PanelStyle.QUIET, 16)

func _sync_senses() -> void:
	var base := PackedStringArray()
	for site: StringName in _sense:
		_sense[site].text = str(_stage.player.body.sensitivity(site))
		base.append("%s %d" % [Stats.SENSITIVE_SITES[site], _stage.player.build.sensitivity.get(site, 0)])
	_sense_base.text = "开局　" + "　".join(base)

func _apply_senses() -> void:
	if not _ready_to_edit(): return
	var values := {}
	for site: StringName in _sense:
		var raw: String = _sense[site].text.strip_edges()
		if not raw.is_valid_int() or raw.begins_with("-") or raw.lstrip("+0").length() > 10 or raw.to_int() > 2147483647:
			host.note("%s敏感度请输入 0 至 2147483647 的整数。" % Stats.SENSITIVE_SITES[site])
			_sense[site].grab_focus()
			return
		values[site] = raw.to_int()
	for site: StringName in values: _stage.player.body.set_sensitivity(site, values[site], true)
	_sync_senses()
	host.note("本局敏感度已更新。")

func _reset_senses() -> void:
	if not _ready_to_edit(): return
	for site: StringName in _sense: _stage.player.body.set_sensitivity(site, _stage.player.build.sensitivity.get(site, 0))
	_sync_senses()
	host.note("已恢复开局敏感度。")

func _show_group(index: int) -> void:
	for i in _sections.size(): _sections[i].visible = i == index

func _current() -> Node:
	if not Mode.allows_tools(): return null
	var stage: Node = host.game()
	if not stage or not stage.is_node_ready() or not stage.has_node("Player/BodyParts") or stage.escaped: return null
	return stage

func set_enabled(value: bool) -> void:
	if not value and _enabled and is_instance_valid(_stage) and _stage == _current():
		_set_points(_stage.player.build.saved_points())
		_reset_senses()
		_set_terms(Terms.opening)
	_enabled = value
	_stage = null
	_page.hide()
	_idle.show()

func tick(_delta: float, shown: bool) -> void:
	if not shown or not _enabled: return
	var stage := _current()
	if stage and is_instance_valid(_stage) and _stage == stage: return
	_stage = stage
	_idle.visible = stage == null
	_page.visible = stage != null
	if stage:
		_sync_points()
		_sync_senses()
		_sync_terms()

func _ready_to_edit() -> bool:
	return _enabled and is_instance_valid(_stage) and _stage == _current()

func _sync_points() -> void:
	var current: Vector3i = _stage.player.build.points
	var base: Vector3i = _stage.player.build.saved_points()
	_original.text = "开局　力量 %d　灵巧 %d　法力 %d　　　本局已用 %d 点" % [base.x, base.y, base.z, current.x + current.y + current.z]
	for i in 3: _inputs[i].text = str(current[i])

func _apply_stats() -> void:
	if not _ready_to_edit(): return
	var next := Vector3i.ZERO
	for i in 3:
		var raw := _inputs[i].text.strip_edges()
		if not raw.is_valid_int() or raw.begins_with("-") or raw.lstrip("+0").length() > 10 or raw.to_int() > 2147483647:
			host.note("%s请输入游戏能表示的非负整数（0 至 2147483647）。" % Stats.NAMES[i])
			_inputs[i].grab_focus()
			return
		next[i] = raw.to_int()
	_set_points(next)
	host.note("本局天赋已更新。临时数值不会写入存档。")

func _reset_stats() -> void:
	if not _ready_to_edit(): return
	_set_points(_stage.player.build.saved_points())
	host.note("已恢复开局天赋。")

func _set_points(next: Vector3i) -> void:
	var actor = _stage.player
	var old_magic: int = actor.build.points.z
	var full_refill: bool = is_equal_approx(actor.mana_refill_limit, actor.mana_limit)
	actor.build.set_run_points(next)
	if old_magic != next.z:
		# 法力降低时保留仍有物品的背包格，避免移除物品或腾空已装备的法术。
		var count := Inventory.active_capacity(next.z)
		for i in range(count, actor.inventory.pockets.size()):
			if actor.inventory.pockets[i]: count = i + 1
		actor.inventory.resize_pockets(count)
		actor.mana_storage_capacity = Stats.mana_capacity(next.z)
		actor.mana_stored = minf(actor.mana_stored, actor.mana_storage_capacity)
		actor.mana = minf(actor.mana, actor.mana_limit)
		actor.set_mana_refill_limit(actor.mana_limit if full_refill else actor.mana_refill_limit)
		actor.techniques.rounds = mini(actor.techniques.rounds, actor.build.magazine_capacity())
		if actor.build.skills.has(&"firearms") and not actor.techniques.gun_rank:
			actor.techniques.reloading = false
			actor.techniques.burst_index = 0
			actor.techniques.reset_left = 0.0
		actor.mana_changed.emit(0.0)
		actor.mana_storage_changed.emit()
	actor._sync_stamina_limit()
	actor.gait_changed.emit()
	_sync_points()

func _sync_terms() -> void:
	var changed := 0
	for key: String in _values:
		var rank := Terms.rank(key)
		var original: int = Terms.opening.get(key, 0)
		if rank != original: changed += 1
		var option: OptionButton = _values[key]
		if key == Terms.K9Terms.KEY:
			option.disabled = true
			option.tooltip_text = "K9 档位随开局保存，请在标题菜单的社区模组和特别收押条例中选择。"
		option.select(rank)
		var label: Label = _descriptions[key]
		var hint: String = FUTURE.get(key, "")
		if key == Terms.K9Terms.KEY: hint = option.tooltip_text
		if hint.is_empty() and Terms.RULES[key][0] == 7 and key != "repeat" and key != "permanent_mark":
			hint = "再次收押时需启用标准化收押，配发以实际规则为准。"
		label.text = "开局%s　%s　%s" % ["关闭" if original == 0 else "%d 级" % original, Terms.description(key, rank), hint]
		label.add_theme_color_override("font_color", PanelStyle.MINT if original != rank else PanelStyle.QUIET)
	var score := Terms.effective(Terms.danger + Terms.alert_points(_stage.initial_alert), _stage.hardcore)
	_summary.text = "本局开启 %d 条，改动 %d 条。结算沿用开局条例，危险值为 %d。" % [Terms.active.size(), changed, score]
	for i in _sections.size():
		var active := 0
		for key in Terms.active:
			if Terms.RULES[key][0] == i: active += 1
		_categories.set_item_text(i, "%s　已开启 %d 条" % [Terms.GROUPS[i], active])

func _change_term(index: int, key: String) -> void:
	if not _ready_to_edit(): return
	var selection := Terms.active.duplicate()
	if index: selection[key] = index
	else: selection.erase(key)
	var conflict := Terms.K9Terms.reason(key,selection) if index else ""
	if key == Terms.K9Terms.KEY or not conflict.is_empty():
		_sync_terms()
		host.note(conflict if not conflict.is_empty() else "K9 档位仅在开局选择。")
		return
	_set_terms(selection)
	host.note("%s已%s。" % [Terms.RULES[key][1], "切换至 %d 级" % index if index else "关闭"])

func _reset_terms() -> void:
	if not _ready_to_edit(): return
	_set_terms(Terms.opening)
	host.note("已恢复开局条例。")

func _set_terms(selection: Dictionary) -> void:
	if selection.get(Terms.K9Terms.KEY,0) != Terms.opening.get(Terms.K9Terms.KEY,0): return
	var sight := Terms.rank("sight")
	var sensitive := Terms.rank("sensitive")
	Terms.edit_run(selection)
	var actor = _stage.player
	if sensitive != Terms.rank("sensitive"):
		actor.pleasure.maximum = (actor.pleasure.MAXIMUM + 20 * actor.build.skill(&"patience")) * (1.0 - Terms.factor("sensitive"))
		actor.pleasure.value = minf(actor.pleasure.value, actor.pleasure.maximum)
		actor.pleasure.value_changed.emit(0.0)
		actor.pleasure.changed.emit()
	if sight != Terms.rank("sight"):
		for unit in get_tree().get_nodes_in_group(&"melee_targets"):
			if _stage.is_ancestor_of(unit) and unit.has_method("refresh_term_sight"):
				unit.refresh_term_sight()
	actor._sync_stamina_limit()
	actor.gait_changed.emit()
	_sync_terms()
