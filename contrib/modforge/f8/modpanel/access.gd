extends Node

const Mode := preload("res://modpanel/availability.gd")
const OPTIONS := {
	"carried":["放宽随身物品交互", "随身物品可跨部位使用、转移、存取和丢弃。蒙眼也能打开控物，随身物品及视野内的外部物品免魔力、无冷却。仍需有可用物品、有效目标和空位，箱柜须先打开。"],
	"hook":["挂钩不消耗耐久", "挂钩在借力和摔倒时不再磨损。断钩可在详细地图的详情中修复。"],
	"traps":["不触发陷阱", "主角和替身不会触发地板压板、绊线、红外线或箱盖机关。敌人和任务机关照常运作。"],
	"spell":["放宽施法条件", "基础法术和已装备法术无需咏唱，无视手口拘束、成功率和冷却。魔力不足也能施放，按当前倍率扣到零。仍需有效目标或落点。"],
	"scene":["放宽场景交互条件", "开门、开柜和操作机关时忽略拘束。仍需靠近目标，并满足钥匙、道具和任务要求。"],
	"pickup":["远程拾取物品", "点击视野内的地面或架上物品，或点击已打开的箱柜后从清单选取。拾取时忽略距离、姿势、高度和拘束，放不下的物品留在原处。"],
	"retain":["收押和检查保留物品", "收押和检查时保留随身物品，检查时不因物品增加警戒。远程拾取会自动开启本项。"],
	"keep_fall":["不因摔倒掉落物品", "失衡、绊倒、起身失败或被敌人击倒时，口部、双手和足部物品留在原位。摔倒同时引发高潮时也生效。"],
	"inspect":["拘束盒检查不改拘束", "检查时不改拘束，不因拘束松脱、缺失或解锁增加警戒。其他警报照常触发。"],
	"no_charge":["拘束盒检查不补电", "此项可独立设置。开启后，检查时不补电，也不重启已关闭的玩具。战败和收押仍按原规则补电。"],
}
static var _active := {}
static var _rate := 1.0
var _host
var _enabled := false
var _toggles := {}
var _retain_hint: Label
var _manual_retain := false
var _drain: SpinBox

static func enabled_for(key: String) -> bool:
	if key == "retain" and _active.get("pickup", false): return Mode.allows_panel()
	return _active.get(key, false) and Mode.allows_panel()

static func drain_rate() -> float:
	return _rate if Mode.allows_panel() else 1.0

func setup(host, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	_host = host
	var group: VBoxContainer
	for key: String in OPTIONS:
		if key in ["carried", "spell", "pickup", "inspect"]: group = host.section(body, "")
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 2)
		group.add_child(card)
		var toggle := CheckButton.new()
		toggle.text = OPTIONS[key][0]
		toggle.button_pressed = host.pref("access." + key, false)
		toggle.toggled.connect(_changed.bind(key))
		card.add_child(toggle)
		var hint: Label = host.label(card, OPTIONS[key][1])
		if key == "retain":
			_retain_hint = hint
			_manual_retain = toggle.button_pressed
		_toggles[key] = toggle
	_add_drain(group)
	host.button(host.row(body), "恢复本页原版设置", _reset)

func _add_drain(area: VBoxContainer) -> void:
	var line: HBoxContainer = _host.row(area)
	_host.label(line, "玩具耗电倍率")
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(150, 30)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.scrollable = false
	slider.tick_count = 11
	_drain = SpinBox.new()
	_drain.custom_minimum_size.x = 138
	_drain.suffix = "倍"
	var saved: float = _host.pref("access.drain_rate", 1.0)
	for control: Range in [slider, _drain]:
		line.add_child(control)
		control.accessibility_name = "玩具耗电倍率"
		control.min_value = 0.0
		control.max_value = 100.0
		control.step = 0.01
		control.value = saved if is_finite(saved) else 1.0
	slider.share(_drain)
	_drain.value_changed.connect(_drain_changed)
	_host.button(line, "重置", _reset_drain)
	_host.label(area, "0～100 倍。0 倍不耗电也不补电。频率和电量上限不变。「电流相生」按实际耗电量恢复魔力。")

func _drain_changed(value: float) -> void:
	if not _enabled or not Mode.allows_panel(): return
	_rate = value
	_host.save_pref("access.drain_rate", value)

func _reset_drain() -> void:
	if _enabled: _drain.value = 1.0

func _sync_retain() -> void:
	# 自动开启只改变显示和实际效果，配置文件里始终保存手动选择。
	var linked: bool = _toggles.pickup.button_pressed
	_toggles.retain.disabled = linked
	_toggles.retain.set_pressed_no_signal(linked or _manual_retain)
	_retain_hint.text = OPTIONS.retain[1]
	if linked:
		_retain_hint.text = "远程拾取已自动开启物品保留，检查时不因物品增加警戒。关闭远程拾取后，物品保留将恢复为%s。" % ("开启" if _manual_retain else "关闭")

func _changed(value: bool, key: String) -> void:
	if not _enabled or not Mode.allows_panel(): return
	if key == "retain":
		if _toggles.pickup.button_pressed:
			_sync_retain()
			return
		_manual_retain = value
	_active[key] = value
	_host.save_pref("access." + key, value)
	if key == "pickup": _sync_retain()
	if key == "spell": _refresh()
	if key == "carried": _refresh_slots()
	if key == "scene" and not value: _release_grip()
	_host.note(OPTIONS[key][0] + ("已启用" if value else "已关闭"))

func _refresh_slots() -> void:
	var stage: Node = _host.game()
	var actor := stage.get_node_or_null("Player") if stage else null
	if actor and actor.is_node_ready() and actor.has_method("refresh_carried_limits"):
		actor.refresh_carried_limits()

func _release_grip() -> void:
	var stage: Node = _host.game()
	if is_instance_valid(stage) and stage.has_method("mod_release_grip"): stage.mod_release_grip()

func _refresh() -> void:
	var stage: Node = _host.game()
	if not stage: return
	var hud := stage.get_node_or_null("Overlay/Location/MagicHUD")
	if hud and hud.is_node_ready() and hud.has_method("refresh_access"): hud.refresh_access()
	var actor := stage.get_node_or_null("Player")
	if actor and actor.has_signal("costs_changed"):
		actor.emit_signal("costs_changed")

func _reset() -> void:
	if not _enabled: return
	_toggles.pickup.button_pressed = false
	for toggle: CheckButton in _toggles.values(): toggle.button_pressed = false
	_reset_drain()
	_host.note("本页所有选项已恢复原版设置。")

func set_enabled(value: bool) -> void:
	var carried := enabled_for("carried")
	var refresh := enabled_for("spell")
	var held := enabled_for("scene")
	_enabled = value and Mode.allows_panel()
	_active.clear()
	_rate = _drain.value if _enabled else 1.0
	if _enabled:
		for key: String in _toggles: _active[key] = _toggles[key].button_pressed
		_active.retain = _manual_retain
		_sync_retain()
	if refresh != enabled_for("spell"): _refresh()
	if carried != enabled_for("carried"): _refresh_slots()
	if held and not enabled_for("scene"): _release_grip()

func _exit_tree() -> void:
	_active.clear()
	_rate = 1.0

func tick(_delta: float, _shown: bool) -> void:
	pass
