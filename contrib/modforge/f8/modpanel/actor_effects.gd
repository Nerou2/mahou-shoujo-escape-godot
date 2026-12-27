extends Node

const Mode := preload("res://modpanel/availability.gd")
const PREFIX := "actor_effects."

# 只在启用模块时写入生效的选项。停用模块不覆盖用户保存的选择。
static var _active := {}
var host
var _enabled := false
var _options := {}
var _priority: Label

static func on(key: StringName) -> bool:
	return _active.has(key) and Mode.allows_panel()

func setup(owner_panel, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	host = owner_panel
	var area = host.section(body, "快感对行动的影响")
	var line = host.row(area)
	_option(line, &"casting", "快感不影响法术成功率")
	_option(line, &"escape", "快感不影响挣扎与滑脱")
	_option(line, &"uninterrupted", "快感不打断当前动作")
	host.label(area, "挣扎与滑脱选项免除快感引起的力量、灵巧惩罚与随机松手。防打断选项阻止振动打断动作和快感引起的随机松手，高潮仍按下方设置处理。")
	area = host.section(body, "高潮触发")
	line = host.row(area)
	_option(line, &"never", "永不高潮")
	host.button(line, "还原本页全部设置", _reset)
	host.label(area, "开启后，快感仍可达到上限并正常消退。已发生的扣除、倒地和物品掉落不会撤销。")
	area = host.section(body, "高潮发生时")
	line = host.row(area)
	_option(line, &"hide", "隐藏高潮动画")
	_option(line, &"move", "解除高潮期间的行动限制")
	line = host.row(area)
	_option(line, &"stand", "不因高潮倒地")
	_option(line, &"keep", "不因高潮掉落物品")
	line = host.row(area)
	_option(line, &"stamina", "高潮时不扣体力")
	_option(line, &"mana", "高潮时不扣魔力")
	line = host.row(area)
	_option(line, &"after", "取消余韵")
	_priority = host.label(area, "")

func _option(line: HBoxContainer, key: StringName, title: String) -> void:
	var button := CheckButton.new()
	button.text = title
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.button_pressed = host.pref(PREFIX + String(key), false)
	button.toggled.connect(_change.bind(key))
	line.add_child(button)
	_options[key] = button

func _change(value: bool, key: StringName) -> void:
	if not _enabled: return
	host.save_pref(PREFIX + String(key), value)
	_sync()

func _reset() -> void:
	if not _enabled: return
	for key in _options:
		_options[key].set_pressed_no_signal(false)
		host.save_pref(PREFIX + String(key), false)
	_sync()
	host.note("已关闭快感与高潮页的全部选项。")

func set_enabled(value: bool) -> void:
	_enabled = value and Mode.allows_panel()
	_sync()

func _sync() -> void:
	_active.clear()
	if not _enabled: return
	for key in _options:
		if _options[key].button_pressed: _active[key] = true
	_priority.text = "已开启永不高潮。这七项的选择会保留，关闭永不高潮后生效。" if on(&"never") else "解除行动限制后，高潮仍会打断当前动作，随后可以立即行动。摔倒时的物品掉落由“法术与交互”页单独控制。"
	var game: Node = host.game()
	var player := game.get_node_or_null("Player") if game else null
	if player and player.is_node_ready():
		player.pleasure.apply_effect_options()

func tick(_delta: float, _shown: bool) -> void:
	pass

func _exit_tree() -> void:
	_active.clear()
