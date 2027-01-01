extends Node

const Mode := preload("res://modpanel/availability.gd")
const Bridge := preload("res://modpanel/actor_bridge.gd")
const Rates := preload("res://modpanel/actor_rates.gd")
const Movement := preload("res://modpanel/actor_movement.gd")
const Combat := preload("res://modpanel/combat_rates.gd")
const COMBAT_HINTS := {
	"physical":"拳击、踢击、拳波和枪械",
	"magic":"魔法弹、范围爆发和奇迹光束",
	"taken":"仅影响敌人直接命中主角时的扣除",
}
const NAMES := {"stamina":"体力", "mana":"魔力", "pleasure":"快感", "speed":"移动速度"}
const RESET := {"stamina":"补满", "mana":"补满", "pleasure":"清零", "speed":"恢复原速"}

var host
var _enabled := false
var _panel: VBoxContainer
var _idle: Label
var _entries := {}
var _locks := {}
var _player: Node
var _original_speed := 0.0
var _applied_speed := 0.0
var _timer := 0.0
var _shown := false
var _rate_inputs := {}
var _movement_inputs := {}
var _combat_inputs := {}

func setup(owner_panel, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	host = owner_panel
	_idle = host.label(body, "进入游戏后可查看和调整角色状态。")
	_panel = host.section(body, "本局角色")
	_panel.hide()
	var actions = host.row(_panel)
	host.button(actions, "恢复体力、魔力并清零快感", _refill)
	host.button(actions, "解除全部锁定并恢复原速", _release)
	for key: String in NAMES:
		var line = host.row(_panel)
		var title: Label = host.label(line, NAMES[key])
		title.custom_minimum_size.x = 90
		var current: Label = host.label(line, "")
		current.custom_minimum_size.x = 185
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(65, 12)
		line.add_child(bar)
		var input := SpinBox.new()
		# 快速点击时，先提交输入框的文本，再由按钮读取数值。
		input.get_line_edit().focus_exited.connect(input.apply)
		input.accessibility_name = NAMES[key]
		input.custom_minimum_size.x = 135
		input.step = Rates.STEP if key == "speed" else 0.1
		if key == "speed":
			input.min_value = 0.25
			input.max_value = 4.0
			input.suffix = "倍"
		line.add_child(input)
		host.button(line, "应用", _submit.bind(key))
		host.button(line, RESET[key], _reset.bind(key))
		var hold := CheckButton.new()
		hold.text = "锁定"
		hold.tooltip_text = "保持当前值。应用新数值后，锁定值同步更新。"
		hold.toggled.connect(_hold.bind(key))
		line.add_child(hold)
		_entries[key] = {"current":current, "bar":bar, "input":input, "hold":hold}
	host.label(_panel, "锁定体力或魔力满值时，数值会跟随上限变化。离开本局后自动解除锁定。")
	host.label(_panel, "移动倍率作用于基础速度，实际速度仍受姿势、技能和临时状态影响。")
	_build_movement(body)
	_build_combat(body)
	_build_rates(body)
	host.register_action("actor.refill", "恢复体力、魔力并清零快感", _refill)
	host.register_action("actor.release", "解除角色锁定并恢复原速", _release)
	set_enabled(true)

func set_enabled(value: bool) -> void:
	_enabled = value and Mode.allows_tools()
	_sync_movement()
	_sync_combat()
	_sync_rates()
	if not _enabled:
		_forget()
		_shown = false

func _exit_tree() -> void:
	Rates.configure({})
	Movement.configure({})
	Combat.configure({})
	if _enabled: _forget()

func _build_movement(body: VBoxContainer) -> void:
	var area: VBoxContainer = host.section(body, "移动与换姿")
	var line: HBoxContainer
	for key: String in Movement.NAMES:
		if key in ["pace", "direct"]: line = host.row(area)
		var toggle := CheckButton.new()
		toggle.text = Movement.NAMES[key]
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toggle.button_pressed = host.pref("actor.movement." + key, false)
		toggle.toggled.connect(_change_movement.bind(key))
		line.add_child(toggle)
		_movement_inputs[key] = toggle
	host.label(area, "直接换姿无需靠墙或经过中间姿势。体力不足时最多扣到零，空间不足或押送中仍无法换姿。")
	line = host.row(area)
	host.button(line, "恢复移动与换姿默认值", _reset_movement)
	host.label(line, "四项独立保存。普通移动照常消耗体力，坐姿和躺姿仍以挪动为主。")

func _sync_movement() -> void:
	var values := {}
	if _enabled:
		for key in _movement_inputs: values[key] = _movement_inputs[key].button_pressed
	var previous := Movement.gait
	Movement.configure(values)
	if previous != Movement.gait:
		var scene: Node = host.game()
		var p := scene.get_node_or_null("Player") if scene else null
		if p and p.is_node_ready() and p.has_method("refresh_mod_gait"):
			p.refresh_mod_gait()

func _change_movement(value: bool, key: String) -> void:
	if not _enabled: return
	host.save_pref("actor.movement." + key, value)
	_sync_movement()

func _reset_movement() -> void:
	if not _enabled: return
	for key in _movement_inputs: _movement_inputs[key].button_pressed = false
	host.note("已关闭移动与换姿的四项调整。")

func _build_combat(body: VBoxContainer) -> void:
	var area: VBoxContainer = host.section(body, "战斗伤害")
	for key: String in Combat.NAMES:
		var row: HBoxContainer = host.row(area)
		var label: Label = host.label(row, Combat.NAMES[key])
		label.custom_minimum_size.x = 175
		var slider := HSlider.new()
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(110, 30)
		slider.scrollable = false
		slider.tick_count = 11
		var input := SpinBox.new()
		input.custom_minimum_size.x = 128
		input.suffix = "倍"
		input.get_line_edit().focus_exited.connect(input.apply)
		var saved := Combat.bounded(host.pref("actor.combat." + key, 1.0))
		for control: Range in [slider, input]:
			row.add_child(control)
			control.accessibility_name = Combat.NAMES[key]
			control.min_value = 0.0
			control.max_value = Combat.LIMIT
			control.step = Rates.STEP
			control.value = saved
		slider.share(input)
		_combat_inputs[key] = input
		input.value_changed.connect(_change_combat.bind(key))
		host.button(row, "还原", _reset_combat_rate.bind(key))
		var hint: Label = host.label(row, COMBAT_HINTS[key])
		hint.custom_minimum_size.x = 274
	var actions: HBoxContainer = host.row(area)
	host.button(actions, "战斗伤害全部恢复为 1 倍", _reset_combat)
	host.label(actions, "0～10 倍，每次调整 0.01 倍。主动消耗、挣扎与滑脱、场景破坏不受影响。")

func _sync_combat() -> void:
	var values := {}
	if _enabled:
		for key in _combat_inputs: values[key] = _combat_inputs[key].value
	Combat.configure(values)

func _change_combat(value: float, key: String) -> void:
	if not _enabled: return
	host.save_pref("actor.combat." + key, Combat.bounded(value))
	_sync_combat()

func _reset_combat_rate(key: String) -> void:
	if _enabled: _combat_inputs[key].value = 1.0

func _reset_combat() -> void:
	if not _enabled: return
	for key in _combat_inputs: _reset_combat_rate(key)
	host.note("三项战斗伤害倍率已恢复为 1 倍。")

func _build_rates(body: VBoxContainer) -> void:
	var area = host.section(body, "消耗与快感倍率")
	var line
	for key: String in Rates.NAMES:
		if key in ["stamina", "gain"]: line = host.row(area)
		var title: Label = host.label(line, Rates.NAMES[key])
		title.custom_minimum_size.x = 100
		var input := SpinBox.new()
		input.min_value = 0.0
		input.max_value = Rates.LIMIT
		input.step = Rates.STEP
		input.suffix = "倍"
		input.accessibility_name = Rates.NAMES[key]
		input.custom_minimum_size.x = 120
		input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		input.get_line_edit().focus_exited.connect(input.apply)
		input.value = Rates.bounded(host.pref("actor.rate." + key, 1.0))
		line.add_child(input)
		_rate_inputs[key] = input
		input.value_changed.connect(_change_rate.bind(key))
		host.button(line, "还原", _reset_rate.bind(key))
	line = host.row(area)
	host.button(line, "全部恢复为 1 倍", _reset_rates)
	host.label(line, "范围 0～10 倍，自动保存。魔力消耗向上取整，装填按每发计算。")
	host.label(area, "体力和魔力倍率只影响主动消耗。受击、强制扣除和手动设值不受影响。")

func _sync_rates() -> void:
	var values := {}
	if _enabled:
		for key in _rate_inputs: values[key] = _rate_inputs[key].value
	var changed: bool = Rates.mana != values.get("mana", 1.0) or Rates.stamina != values.get("stamina", 1.0)
	Rates.configure(values)
	if changed and is_instance_valid(host):
		var scene: Node = host.game()
		var p := scene.get_node_or_null("Player") if scene else null
		if p and p.is_node_ready() and p.has_signal("costs_changed"):
			p.emit_signal("costs_changed")

func _change_rate(value: float, key: String) -> void:
	if not _enabled: return
	host.save_pref("actor.rate." + key, Rates.bounded(value))
	_sync_rates()

func _reset_rate(key: String) -> void:
	if _enabled: _rate_inputs[key].value = 1.0

func _reset_rates() -> void:
	if not _enabled: return
	for key in _rate_inputs: _reset_rate(key)
	host.note("体力、魔力和快感倍率均已恢复为 1 倍。")

func _forget() -> void:
	_locks.clear()
	if is_instance_valid(_player):
		_player.pleasure.panel_locked = false
		if _player.pleasure.value_changed.is_connected(_guard_pleasure):
			_player.pleasure.value_changed.disconnect(_guard_pleasure)
		if _applied_speed > 0 and is_equal_approx(_player.speed, _applied_speed):
			_player.speed = _original_speed
	_player = null
	_applied_speed = 0
	for entry in _entries.values():
		if is_instance_valid(entry.hold):
			entry.hold.set_pressed_no_signal(false)

func _session() -> bool:
	if not _enabled: return false
	var api = Bridge.for_panel(host)
	var p: Node = api.player() if api else null
	if not is_instance_valid(_player) or p != _player:
		if _original_speed != 0 or p != null:
			_forget()
			_original_speed = 0
			if p:
				_player = p
				_original_speed = p.speed
				_refresh(true)
	_panel.visible = p != null
	_idle.visible = p == null
	return p != null

func tick(delta: float, shown: bool) -> void:
	if not _enabled: return
	if not shown and _locks.is_empty() and _applied_speed == 0:
		_shown = false
		return
	if not _session(): return
	for key: String in _locks:
		_write(key, _locks[key])
	_timer -= delta
	if shown and (not _shown or _timer <= 0):
		_refresh(not _shown)
		_timer = 0.1
	_shown = shown

func _limit(key: String) -> float:
	match key:
		"speed": return 4.0
		"pleasure": return _player.pleasure.maximum
		_: return _player.get(key + "_limit")

func _read(key: String) -> float:
	match key:
		"speed": return _player.speed / _original_speed
		"pleasure": return _player.pleasure.value
		_: return _player.get(key)

func _refresh(reset_inputs := false) -> void:
	for key: String in _entries:
		var entry: Dictionary = _entries[key]
		var amount := _read(key)
		var limit := _limit(key)
		entry.bar.max_value = limit
		entry.bar.value = amount
		entry.current.text = "%.2f 倍 · 基础 %.1f" % [amount, _player.speed] if key == "speed" else "%.1f / %.1f" % [amount, limit]
		entry.input.max_value = limit
		if reset_inputs: entry.input.value = amount

func _write(key: String, target: float) -> void:
	var amount := clampf(target, 0.25 if key == "speed" else 0.0, _limit(key))
	if is_equal_approx(amount, _read(key)): return
	match key:
		"speed":
			_applied_speed = _original_speed * amount
			_player.speed = _applied_speed
		"pleasure":
			_player.pleasure.value = amount
			_player.pleasure.changed.emit()
		_:
			_player.set(key, amount)

func _guard_pleasure(_delta: float) -> void:
	# gain() 在 value_changed 返回后检查阈值，逐帧回填来不及阻止一次越界。
	if _locks.has("pleasure") and is_instance_valid(_player):
		_write("pleasure", _locks.pleasure)

func _apply(key: String, target: float) -> void:
	if not is_finite(target): return
	if key in ["stamina", "mana"] and target >= _limit(key): target = INF
	if _locks.has(key): _locks[key] = target
	_write(key, target)
	_entries[key].input.value = _read(key)
	_refresh()

func _submit(key: String) -> void:
	if not _session(): return
	var input: SpinBox = _entries[key].input
	if input.get_line_edit().has_focus(): input.apply()
	_apply(key, input.value)
	host.note("已调整" + NAMES[key])

func _reset(key: String) -> void:
	if not _session(): return
	_apply(key, 1.0 if key == "speed" else (0.0 if key == "pleasure" else _limit(key)))

func _hold(on: bool, key: String) -> void:
	if not _session(): return
	if on:
		_locks[key] = _read(key)
		_apply(key, _read(key))
	else:
		_locks.erase(key)
	if key == "pleasure":
		_player.pleasure.panel_locked = on
		var signal_value: Signal = _player.pleasure.value_changed
		if on and not signal_value.is_connected(_guard_pleasure):
			signal_value.connect(_guard_pleasure)
		elif not on and signal_value.is_connected(_guard_pleasure):
			signal_value.disconnect(_guard_pleasure)
	host.note(NAMES[key] + ("已锁定" if on else "已解除锁定"))

func _refill() -> void:
	if not _session(): return
	for key in ["pleasure", "stamina", "mana"]:
		_reset(key)
	host.note("体力和魔力已补满，快感已清零。")

func _release() -> void:
	if not _session(): return
	_forget()
	_session()
	host.note("已解除角色锁定并恢复原速。")
