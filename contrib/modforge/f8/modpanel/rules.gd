extends Node

const Mode := preload("res://modpanel/availability.gd")
const Bridge := preload("res://modpanel/actor_bridge.gd")
const Encounter := preload("res://factory/patrol_encounter.gd")
const Terms := Encounter.Terms
const ORDERS := ["mask", "harness", "sleeve", "heels", "shackles", "finger", "suit", "snug", "padlocks", "grade", "extra"]

var host
var _enabled := false
var _stage: Encounter
var _idle: Label
var _body: VBoxContainer
var _status: Label
var _alert: SpinBox
var _lock: CheckButton
var _timer: Label
var _interval: SpinBox
var _scheduled := false
var _custody: OptionButton
var _delta: SpinBox
var _custom: CheckButton
var _choices := {}
var _family := OptionButton.new()
var _base_family := 0
const Binding := preload("res://player/restraint.gd")

func _spin(line: Control, title: String, minimum: int, maximum: int, suffix := "") -> SpinBox:
	var field := SpinBox.new()
	field.accessibility_name = title
	field.custom_minimum_size.x = 125
	field.min_value = minimum
	field.max_value = maximum
	field.suffix = suffix
	line.add_child(field)
	return field

func setup(panel, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	host = panel
	_idle = host.label(body, "进入工厂后可调整本局规则。")
	_body = VBoxContainer.new()
	body.add_child(_body)
	_body.hide()
	var materials: VBoxContainer = host.section(_body, "本局主要拘束材质")
	for title in ["原设置", "皮革", "绳子"]: _family.add_item(title)
	_family.item_selected.connect(_set_family)
	materials.add_child(_family)
	host.label(materials, "只影响后续新增拘束和再次收押，身上的装备保持原样。原设置为进入本局或读档时的材质。")
	var section = host.section(_body, "警戒")
	var line = host.row(section)
	_status = host.label(line, "")
	_status.custom_minimum_size.x = 190
	_alert = _spin(line, "警戒值", 0, 100)
	host.button(line, "应用警戒值", _set_alert)
	_lock = CheckButton.new()
	_lock.text = "锁定当前警戒"
	_lock.toggled.connect(_set_lock)
	line.add_child(_lock)
	host.register_action("rules.lock", "锁定或解锁当前警戒", _toggle_lock)
	section = host.section(_body, "旧工具间巡逻")
	_timer = host.label(section, "")
	line = host.row(section)
	host.label(line, "固定间隔")
	_interval = _spin(line, "巡逻间隔", 1, 3600, "秒")
	host.button(line, "重新计时", _set_interval)
	host.button(line, "立即巡查", _visit)
	host.button(line, "恢复原版间隔", _reset_interval)
	section = host.section(_body, "战败与收押")
	line = host.row(section)
	_custody = OptionButton.new()
	for title in ["原版收押", "免收押", "自定义警戒变化"]:
		_custody.add_item(title)
	line.add_child(_custody)
	_custody.item_selected.connect(_set_custody)
	_delta = _spin(line, "每次收押后的警戒变化", -100, 100, "点")
	_delta.value_changed.connect(_set_delta)
	host.label(line, "原版每次收押增加 10 点。警戒锁定时保持不变。")
	line = host.row(section)
	_custom = CheckButton.new()
	_custom.text = "自定义再次收押时的配发规格"
	line.add_child(_custom)
	_custom.toggled.connect(_set_custom)
	host.label(line, "仅影响本局再次收押，不改变开局条例和结算分值。")
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	section.add_child(grid)
	for key: String in ORDERS:
		var spec: Array = Terms.RULES[key]
		var label: Label = host.label(grid, spec[1])
		label.tooltip_text = Terms.description(key)
		var option := OptionButton.new()
		if key == "shackles":
			option.add_item("原版未实现")
			label.tooltip_text = "原版列出了重型镣铐，但再次收押时没有执行此规则。"
		else:
			option.add_item("不追加")
			for choice: Array in spec[3]: option.add_item(choice[0])
		option.accessibility_name = spec[1]
		option.tooltip_text = label.tooltip_text
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.item_selected.connect(_change_order.bind(key))
		grid.add_child(option)
		_choices[key] = option
	_reset_controls()
	set_enabled(true)

func _reset_controls() -> void:
	_family.select(0)
	_lock.set_pressed_no_signal(false)
	_custody.select(0)
	_delta.set_value_no_signal(10)
	_delta.editable = false
	_custom.set_pressed_no_signal(false)
	for key: String in _choices:
		_choices[key].disabled = true
		_choices[key].select(Terms.rank(key) if Terms.rank("repeat") and key != "shackles" else 0)

func set_enabled(value: bool) -> void:
	_enabled = value and Mode.allows_tools()
	if not _enabled: _detach()

func _exit_tree() -> void:
	_detach()

func _detach() -> void:
	if is_instance_valid(_stage):
		if is_instance_valid(_stage.actor) and is_instance_valid(_stage.actor.body):
			_stage.actor.body.primary_family = _base_family
		for key in ["lock_alert", "uniform", "no_custody", "custody_delta"]:
			_stage.mod_options.erase(key)
		if _stage.mod_options.erase("interval"):
			_stage._scheduled_patrols = _scheduled
			if _stage.is_inside_tree() and not _stage.is_queued_for_deletion():
				_stage._schedule_inspection()
	_stage = null

func _find() -> Encounter:
	if not _enabled: return null
	var api = Bridge.for_panel(host)
	var game: Node = api.stage() if api else null
	if not game or game.is_queued_for_deletion(): return null
	var e := game.get_node_or_null("PatrolEncounter") as Encounter
	return e if e and e._factory_shift and not e.is_queued_for_deletion() else null

func _active() -> bool:
	if is_instance_valid(_stage) and _stage == _find(): return true
	host.note("请进入工厂后再操作。")
	return false

func tick(_seconds: float, shown: bool) -> void:
	var current := _find()
	if not is_instance_valid(_stage) or current != _stage:
		_detach()
		_stage = current
		if _stage:
			_base_family = _stage.actor.body.primary_family
			_reset_controls()
			_alert.value = _stage.alert.value
			_interval.value = _stage.Alert.INSPECTION_SECONDS[_stage.alert.tier]
			_scheduled = _stage._scheduled_patrols
	if not shown: return
	_idle.visible = _stage == null
	_body.visible = _stage != null
	if not _stage: return
	_status.text = "%s　%d / 100" % [_stage.Alert.NAMES[_stage.alert.tier], _stage.alert.value]
	var schedule := "固定间隔 %d 秒" % _stage.mod_options.interval if _stage.mod_options.has("interval") else "原版间隔"
	var state := "距下次巡查 %d 秒" % ceili(_stage._inspection_left)
	if _stage.mod_option("freeze"): state = "暂停巡逻中，敌人仍可原地攻击"
	elif _stage.mod_option("ignore"): state = "巡卫忽视主角，暂停查房"
	elif _stage._carrier or _stage._dispatch or _stage._summon_left > 0: state = "正在处理收押"
	elif not _stage._scheduled_patrols: state = "本场景默认不安排巡查"
	elif _stage.security.active(_stage.Security.Command.INSPECTION): state = "巡查受干扰，剩余 %d 秒" % ceili(_stage.security.remaining)
	elif _stage._visitor: state = _stage.assignment_label(_stage._visitor)
	elif _stage._inspection_left <= 0: state = "等待可用的拘束盒"
	_timer.text = "%s　·　%s　·　%s" % [schedule, "追捕中" if _stage._hunt_active else "例行巡查", state]

func _set_family(index: int) -> void:
	if not _active() or index < 0 or index > 2: return
	_family.select(index)
	_stage.actor.body.primary_family = [_base_family, Binding.Family.LEATHER, Binding.Family.ROPE][index]
	host.note("后续主要拘束材质为%s。" % ("皮革" if _stage.actor.body.primary_family == Binding.Family.LEATHER else "绳子"))

func _set_alert() -> void:
	if not _active(): return
	if _alert.get_line_edit().has_focus(): _alert.apply()
	_stage.mod_options.erase("lock_alert")
	_stage.change_alert(int(_alert.value) - _stage.alert.value, true)
	if _lock.button_pressed: _stage.mod_options.lock_alert = true
	host.note("警戒已调整为 %d。" % _stage.alert.value)

func _toggle_lock() -> void:
	if _active(): _lock.button_pressed = not _lock.button_pressed

func _set_lock(value: bool) -> void:
	if not _active(): return
	if value: _stage.mod_options.lock_alert = true
	else: _stage.mod_options.erase("lock_alert")
	host.note("警戒已锁定在 %d。" % _stage.alert.value if value else "已解除警戒锁定。")

func _set_interval() -> void:
	if not _active(): return
	if _interval.get_line_edit().has_focus(): _interval.apply()
	_stage.mod_options.interval = _interval.value
	_stage._scheduled_patrols = true
	_stage._inspection_left = _interval.value
	host.note("巡查间隔已设为 %d 秒。正在进行的巡查会继续。" % int(_interval.value))

func _visit() -> void:
	if not _active(): return
	if _stage._visitor:
		host.note("已有巡查任务正在进行。")
		return
	if not _stage._scheduled_patrols:
		host.note("当前场景没有例行巡查，请先设置间隔并重新计时。")
		return
	_stage._inspection_left = 0.0
	host.note("已将巡查倒计时清零，待可用的拘束盒出发。")

func _reset_interval() -> void:
	if not _active(): return
	_stage.mod_options.erase("interval")
	_stage._scheduled_patrols = _scheduled
	_stage._schedule_inspection()
	_interval.value = _stage._inspection_left
	host.note("已恢复原版巡查安排。")

func _set_custody(index: int) -> void:
	if not _active(): return
	_stage.mod_options.erase("no_custody")
	_stage.mod_options.erase("custody_delta")
	_delta.editable = index == 2
	if index == 1:
		_stage.mod_options.no_custody = true
		_stage._pending_defeat.clear()
		_stage._former_combatants.clear()
		_stage._summon_left = 0.0
		_stage._dispatch_origin = null
		if _stage._dispatch: _stage.interrupt_custody(_stage._dispatch)
		if _stage._carrier: _stage.interrupt_custody(_stage._carrier)
		_stage._on_voluntary_action()
	elif index == 2:
		_set_delta(_delta.value)
	host.note("已启用%s。" % _custody.get_item_text(index))

func _set_delta(value: float) -> void:
	if _active() and _custody.selected == 2: _stage.mod_options.custody_delta = int(value)

func _set_custom(value: bool) -> void:
	if not _active(): return
	for key: String in _choices: _choices[key].disabled = not value or key == "shackles"
	if value: _write_uniform()
	else: _stage.mod_options.erase("uniform")
	host.note("已启用本局自定义配发规格。" if value else "已恢复开局选择的配发规格。")

func _change_order(_level: int, _key: String) -> void:
	if _active() and _custom.button_pressed: _write_uniform()

func _write_uniform() -> void:
	var order := {}
	for key: String in _choices:
		var level: int = _choices[key].selected
		if level > 0: order[key] = level
	if not order.is_empty(): order.repeat = 1
	_stage.mod_options.uniform = order
