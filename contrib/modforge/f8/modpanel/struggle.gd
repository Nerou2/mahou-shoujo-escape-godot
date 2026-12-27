extends Node

const Mode := preload("res://modpanel/availability.gd")
const DEFAULTS := {
	"pull_damage":1.0, "pull_width":100.0, "pull_hold":100.0,
	"pull_zone_distance":1.0, "pull_rest_distance":1.0,
	"slip_damage":1.0, "slip_width":100.0, "slip_hold":100.0,
}
const BOARD_GROUP := &"modpanel_escape_boards"
const DISPLAY_GROUP := &"modpanel_escape_displays"
static var _current := {}

var _host
var _enabled := false
var _controls := {}
var _summary := {}

static func display_enabled() -> bool:
	return not _current.is_empty() and Mode.allows_panel()

static func amount_text(value: float) -> String:
	if is_zero_approx(value) and absf(value) < 0.0000005: return "0"
	return String.num(value, 6 if absf(value) < 0.001 else 3)

# 两种小游戏都保留原始目标和计时数据，读档或停用本页时无需反推修改前的值。
static func damage(slip: bool) -> float:
	if _current.is_empty() or not Mode.allows_panel(): return 1.0
	return _current["slip_damage" if slip else "pull_damage"]

static func extra_width(slip: bool) -> float:
	if _current.is_empty() or not Mode.allows_panel(): return 0.0
	return (_current["slip_width" if slip else "pull_width"] - 100.0) / 100.0

static func hold_scale(slip: bool) -> float:
	if _current.is_empty() or not Mode.allows_panel(): return 1.0
	return _current["slip_hold" if slip else "pull_hold"] / 100.0

static func distance_scale(key: String) -> float:
	if not display_enabled(): return 1.0
	return clampf(_current.get(key, 1.0), 0.0, 2.0)

# 只在面板配置中保留本槽最近两次存档的实际追赶位移，兼顾原版备份。
static func remember_chase(panel, stage, slot: int, record: Dictionary, previous: Dictionary) -> void:
	if not panel or not Mode.allows_panel() or not record.has("digest"): return
	var key := "struggle.chase.%d" % slot
	var old: Dictionary = panel.pref(key, {})
	var keep := {}
	if previous.has("digest"):
		var prior: String = previous.digest.hex_encode()
		if old.has(prior): keep[prior] = old[prior]
	var offsets := {}
	var trial = stage.get_node_or_null("Overlay/Location/StruggleTrial")
	if trial and trial.live and trial.round_state and record.data.has("trial") and not record.data.trial.slip:
		if trial.round_state.chase_offset != Vector2.ZERO: offsets.main = trial.round_state.chase_offset
	for arm in (stage.capture_arms if "capture_arms" in stage else []):
		if arm.controls and arm.controls.game and arm.controls.game.chase_offset != Vector2.ZERO:
			offsets[arm.position] = arm.controls.game.chase_offset
	var digest: String = record.digest.hex_encode()
	keep.erase(digest)
	if not offsets.is_empty(): keep[digest] = offsets
	if not old.is_empty() or not keep.is_empty():
		panel.save_pref(key,keep)
		panel._flush()

static func for_load(panel, slot: int, record: Dictionary) -> Dictionary:
	if not panel or not Mode.allows_panel() or not record.has("digest"): return record.data
	var saved: Dictionary = panel.pref("struggle.chase.%d" % slot, {})
	var offsets = saved.get(record.digest.hex_encode())
	if not offsets is Dictionary: return record.data
	var copy: Dictionary = record.data.duplicate()
	# 仅向场景移交此轮位移。磁盘存档始终使用原始坐标。
	copy._panel_chase = offsets
	return copy

static func restore_chase(stage, offsets: Dictionary) -> void:
	if not Mode.allows_panel(): return
	var trial = stage.get_node_or_null("Overlay/Location/StruggleTrial")
	if trial and trial.live and trial.round_state:
		_restore_offset(trial.round_state,offsets.get("main"))
	for arm in (stage.capture_arms if "capture_arms" in stage else []):
		if arm.controls and arm.controls.game: _restore_offset(arm.controls.game,offsets.get(arm.position))

static func _restore_offset(game, offset: Variant) -> void:
	if offset is Vector2 and offset.is_finite() and offset.abs().x <= game.RAIL_LENGTH and offset.abs().y <= game.RAIL_LENGTH:
		game.chase_offset = offset

static func widen(zone: Vector2, extra: float, edge: float) -> Vector2:
	if extra <= 0.0: return zone
	# 只限制新增宽度，保留特殊属性或挂钩已经提供的范围。
	return Vector2(minf(zone.x, maxf(0.0, zone.x - extra)), maxf(zone.y, minf(edge, zone.y + extra)))

func setup(host, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	_host = host
	for prefix: String in ["pull", "slip"]:
		_migrate(prefix)
		var title := "挣扎" if prefix == "pull" else "滑脱"
		var area: VBoxContainer = host.section(body, title)
		_add_field(area, prefix + "_damage", title, "伤害倍率", 0.0, 10.0, 0.01, "倍")
		_add_field(area, prefix + "_width", title, "判定区宽度", 100.0, 200.0, 1.0, "%")
		if prefix == "pull":
			_add_field(area, "pull_zone_distance", title, "绿区内缘距离", 0.0, 2.0, 0.01, "倍")
			_add_field(area, "pull_rest_distance", title, "滑块初始距离", 0.0, 2.0, 0.01, "倍")
			host.label(area, "两项分别以轨道中心为起点，1 倍为原版。绿区整体移动，滑块松手后回到新的起点，离中心至少 0.65。普通段与末段均生效。")
		_add_field(area, prefix + "_hold", title, "所需保持时间", 0.0, 100.0, 0.25, "%")
		_summary[prefix] = host.label(area, "")
		_refresh(prefix)
	var line: HBoxContainer = host.row(body)
	host.button(line, "恢复本页原版设置", _reset)
	host.label(line, "改动立即生效，实战和练习共用这组设置。")
	host.label(body, "伤害倍率影响装备耐久和松动后的脱离速度。设为 0 倍时不扣耐久。滑脱失败的回紧量和机械臂受到的伤害不变。")

func _migrate(prefix: String) -> void:
	# 旧版用同一个值调整宽度和保持时间。两项分别迁移，已经单独设置过的值优先。
	var base := "struggle." + prefix
	var old: float = _host.pref(base + "_ease", -1.0)
	if not is_finite(old) or old < 0.0: return
	old = clampf(roundf(old), 0.0, 100.0)
	if _host.pref(base + "_width", null) == null:
		_host.save_pref(base + "_width", 100.0 + old)
	if _host.pref(base + "_hold", null) == null:
		_host.save_pref(base + "_hold", 100.0 - 0.75 * old)

func _add_field(area: VBoxContainer, key: String, group: String, title: String, minimum: float, limit: float, step: float, suffix: String) -> void:
	var line: HBoxContainer = _host.row(area)
	var caption: Label = _host.label(line, title)
	caption.custom_minimum_size.x = 128
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(150, 30)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.scrollable = false
	slider.tick_count = 11
	var field := SpinBox.new()
	field.custom_minimum_size.x = 134
	field.suffix = suffix
	var saved: float = _host.pref("struggle." + key, DEFAULTS[key])
	for control: Range in [slider, field]:
		line.add_child(control)
		control.accessibility_name = group + title
		control.max_value = limit
		control.min_value = minimum
		control.step = step
		control.value = saved if is_finite(saved) else DEFAULTS[key]
	slider.share(field)
	_controls[key] = field
	field.value_changed.connect(_changed.bind(key))
	_host.button(line, "重置", _reset_one.bind(key))

func _refresh(prefix: String) -> void:
	var hold: float = _controls[prefix + "_hold"].value
	var timing := "保持时间设为 0% 时，进入判定区即可成功。" if hold > 0.0 else "当前进入判定区即可成功。"
	_summary[prefix].text = "100% 为原版数值。判定区最多扩至轨道边缘。" + timing

func _changed(value: float, key: String) -> void:
	if not _enabled or not Mode.allows_panel(): return
	_current[key] = value
	_host.save_pref("struggle." + key, value)
	_refresh(key.get_slice("_", 0))
	_redraw()

func _reset_one(key: String) -> void:
	if not _enabled: return
	_controls[key].value = DEFAULTS[key]
	# 即使滑块已在默认位置，也明确保存新字段。
	_host.save_pref("struggle." + key, DEFAULTS[key])

func _reset() -> void:
	if not _enabled: return
	for key: String in DEFAULTS: _reset_one(key)
	_host.note("挣扎和滑脱已恢复原版设置。")

func _redraw() -> void:
	if is_inside_tree():
		get_tree().call_group(BOARD_GROUP, "queue_redraw")
		get_tree().call_group(DISPLAY_GROUP, "_refresh_escape_display")

func set_enabled(value: bool) -> void:
	_enabled = value and Mode.allows_panel()
	_current.clear()
	if _enabled:
		for key: String in _controls: _current[key] = _controls[key].value
	_redraw()

func _exit_tree() -> void:
	_current.clear()

func tick(_delta: float, _shown: bool) -> void:
	pass
