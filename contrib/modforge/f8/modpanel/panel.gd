extends CanvasLayer

const Mode := preload("res://modpanel/availability.gd")
const Keys := preload("res://factory/key_bindings.gd")
const KeyboardMenu := preload("res://factory/keyboard_menu.gd")
const PanelStyle := preload("res://modpanel/ui_skin.gd")
const RunOptions := preload("res://modpanel/run_options.gd")
const Guard := preload("res://modpanel/ui_guard.gd")
const Launcher := preload("res://modpanel/ui_launcher.gd")
const CONFIG := "user://modpanel.cfg"
const PAGES := {
	"manage":"面板设置", "actor":"角色状态", "run_options":"天赋与条例", "actor_effects":"快感与高潮",
	"equipment":"拘束管理", "struggle":"挣扎与滑脱", "enemies":"敌人控制",
	"rules":"游戏规则", "access":"法术与交互", "world":"地图与物品"
}

var forge_window: Control
var _guard := Guard.new()
var _presets := preload("res://modpanel/gameplay_presets.gd").new()
var _prefs := {}
var _modules := {}
var _enabled := {}
var _tabs := {}
var _views := {}
var _bodies := {}
var _actions := {}
var _shortcuts := {}
var _key_buttons := {}
var _capture := ""
var _page := "manage"
var _overlay: ColorRect
var _launcher: Launcher
var _frame: PanelContainer
var _title: Label
var _switch: CheckButton
var _status: Label
var _notice: Label
var _cue: Label
var _save_state: Label
var _run_state: Label
var _key_hint: Label
var _cue_left := 0.0
var _pause := true
var _trial: Node
var _message_left := 0.0
var _dirty := false
var _bad_config := false

func _ready() -> void:
	if not Mode.allows_tools():
		process_mode = PROCESS_MODE_DISABLED
		hide()
		queue_free()
		return
	process_mode = PROCESS_MODE_ALWAYS
	layer = 1020
	var cfg := ConfigFile.new()
	var error := cfg.load(CONFIG)
	_bad_config = error not in [OK, ERR_FILE_NOT_FOUND]
	if error == OK:
		var data: Variant = cfg.get_value("panel", "options", {})
		if data is Dictionary: _prefs = data
		else: _bad_config = true
	_pause = pref("pause", true)
	Mode.panel_active = true
	_build()
	set_enabled(Mode.panel_active)
	_refresh_keys()
	get_node("/root/KeyboardBindings").changed.connect(_refresh_keys)
	get_viewport().size_changed.connect(_resize)
	get_tree().scene_changed.connect(_scene_changed)
	forge_window.visibility_changed.connect(_forge_changed)
	_resize()

func set_enabled(value: bool) -> void:
	if not Mode.allows_tools(): return
	# 停用时撤回各模块的运行参数，保留用户自己的选项。
	if not value:
		close_panel()
		_capture = ""
		_launcher.cancel()
		_cue.hide()
		_notice.hide()
		_flush()
	Mode.panel_active = value
	for key in _modules:
		_modules[key].set_enabled(value and _enabled[key])
	visible = value
	process_mode = PROCESS_MODE_ALWAYS if value else PROCESS_MODE_DISABLED
	if value: _scene_changed.call_deferred()

func _scene_changed() -> void:
	if not Mode.allows_panel(): return
	if not is_inside_tree(): return
	_launcher.cancel()
	# Godot 按场景树的逆序分发 _input。让面板在小游戏截获按键之前响应。
	get_parent().move_child(self, -1)
	_cue_left = 5.0 if game() and game().has_node("Player") else -1.0
	_cue.visible = not is_open() and pref("cue", true)
	if game() and not game().tree_exiting.is_connected(close_panel):
		game().tree_exiting.connect(close_panel, CONNECT_ONE_SHOT)

func game() -> Node:
	return get_tree().current_scene

func module(key: String) -> Node:
	return _modules.get(key) if Mode.allows_panel() and _enabled.get(key, false) else null

func pref(key: String, fallback: Variant) -> Variant:
	var value: Variant = _prefs.get(key, fallback)
	if fallback == null or typeof(value) == typeof(fallback): return value
	if fallback is float and value is int: return float(value)
	return fallback

func save_pref(key: String, value: Variant) -> void:
	if not Mode.allows_tools(): return
	_prefs[key] = value
	_dirty = true

func _flush() -> void:
	if not _dirty: return
	_dirty = false
	var path := ProjectSettings.globalize_path(CONFIG)
	var tmp := path + ".%d.tmp" % OS.get_process_id()
	var cfg := ConfigFile.new()
	cfg.set_value("panel", "options", _prefs)
	if _bad_config:
		if DirAccess.copy_absolute(path, path + ".%d.bak" % Time.get_unix_time_from_system()) != OK:
			_save_state.text = "无法备份配置，本次更改未保存"
			return
		_bad_config = false
	if cfg.save(tmp) != OK or DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		_save_state.text = "写入失败，本次更改未保存"
		return
	_save_state.text = "设置已保存"

func _exit_tree() -> void:
	_guard.leave()
	_flush()

func _process(delta: float) -> void:
	if not _overlay: return
	for key: String in _modules:
		if _enabled[key]:
			_modules[key].tick(delta, is_open() and key == _page)
	_flush()
	if _cue_left > 0:
		_cue_left -= delta
		if _cue_left <= 0:
			_cue.hide()
			_cue_left = 0
	if is_open(): _update_state()
	if _message_left > 0:
		_message_left -= delta
		if _message_left <= 0:
			_notice.hide()
			_status.text = ""

func note(text: String) -> void:
	if not _status: return
	_status.text = text
	_status.tooltip_text = text
	_message_left = 5.0
	if not is_open():
		_notice.text = text
		_notice.show()

func is_open() -> bool:
	return is_instance_valid(_overlay) and _overlay.visible

func _forge_changed() -> void:
	if forge_window.visible: close_panel()

func open_panel(key: String = "") -> void:
	if not Mode.allows_panel() or not _overlay: return
	if not is_open():
		forge_window.hide()
		var active := game().get_node_or_null("Overlay/Location/StruggleTrial") if game() else null
		if active and active.shade.visible and active.can_process() and active.is_physics_processing():
			_trial = active
			_set_trial_pause(_pause)
		_guard.enter(get_tree(), _pause)
		_overlay.show()
		_update_state()
		_notice.hide()
		_cue.hide()
	_show_page(key if key in PAGES else _page)
	_tabs[_page].grab_focus()

func close_panel() -> void:
	if not is_open(): return
	_capture = ""
	_overlay.hide()
	_refresh_keys()
	_guard.leave()
	if is_instance_valid(_trial) and _trial.is_inside_tree():
		_trial.set_physics_process(true)
		_trial.resume_from_menu()
	_trial = null
	_cue.visible = _cue_left != 0 and pref("cue", true)
	_flush()

func register_action(id: String, title: String, action: Callable) -> void:
	if Mode.allows_tools() and id.get_slice(".", 0) in PAGES:
		_actions[id] = {"title":title, "action":action}

func row(body: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	body.add_child(box)
	return box

func label(parent: Control, text: String) -> Label:
	var item := Label.new()
	item.text = text
	if parent is VBoxContainer: item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item

func button(parent: Control, text: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = text
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.pressed.connect(action)
	parent.add_child(item)
	return item

func section(body: Control, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PanelStyle.box(PanelStyle.FACE, PanelStyle.EDGE, 9, 16, 14))
	body.add_child(panel)
	var area := VBoxContainer.new()
	panel.add_child(area)
	if not title.is_empty(): PanelStyle.tint(label(area, title), PanelStyle.MINT, 19)
	return area

func _build() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0.02, 0.04, 0.08, 0.58)
	_overlay.theme = PanelStyle.theme()
	_overlay.hide()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", PanelStyle.box(PanelStyle.INK, PanelStyle.EDGE, 14, 24, 18))
	_overlay.add_child(_frame)
	var stack := VBoxContainer.new()
	_frame.add_child(stack)
	var top := row(stack)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(38, 32)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(icon)
	icon.draw.connect(PanelStyle.emblem.bind(icon))
	var mark := PanelStyle.tint(label(top, "MOD 控制面板"), PanelStyle.PAPER, 25)
	mark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_run_state = PanelStyle.tint(label(top, ""), PanelStyle.GOLD, 16)
	_run_state.add_theme_stylebox_override("normal", PanelStyle.box(PanelStyle.FACE, PanelStyle.EDGE, 7, 12, 6))
	var pause := CheckButton.new()
	pause.text = "打开面板时暂停游戏"
	pause.button_pressed = _pause
	pause.toggled.connect(_set_pause)
	top.add_child(pause)
	button(top, "关闭   Esc", close_panel)
	stack.add_child(HSeparator.new())
	var center := row(stack)
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 24)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 176
	center.add_child(nav)
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(main)
	var line := row(main)
	_title = PanelStyle.tint(label(line, ""), PanelStyle.GOLD, 22)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_switch = CheckButton.new()
	_switch.text = "启用本页功能"
	_switch.toggled.connect(_toggle)
	line.add_child(_switch)
	_switch.custom_minimum_size.y = 40
	_save_state = PanelStyle.tint(label(nav, "配置读取失败" if _bad_config else "设置自动保存"), PanelStyle.QUIET, 15)
	_save_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for key: String in PAGES:
		_tabs[key] = button(nav, PAGES[key], _show_page.bind(key))
		_tabs[key].custom_minimum_size.y = 44
		_tabs[key].alignment = HORIZONTAL_ALIGNMENT_LEFT
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.follow_focus = true
		scroll.hide()
		main.add_child(scroll)
		_views[key] = scroll
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(body)
		_bodies[key] = body
	nav.move_child(_save_state, -1)
	_save_state.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	stack.add_child(HSeparator.new())
	var foot := row(stack)
	_status = PanelStyle.tint(label(foot, ""), PanelStyle.MINT, 17)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.custom_minimum_size.y = 28
	_key_hint = PanelStyle.tint(label(foot, ""), PanelStyle.QUIET, 15)
	_cue = _floating(false)
	_notice = _floating(true)
	for key: String in PAGES:
		if key == "manage": continue
		var path := "res://modpanel/" + key + ".gd"
		var script: Script = RunOptions if key == "run_options" else null
		if not script and ResourceLoader.exists(path):
			script = load(path) as Script
		if not script or not script.can_instantiate():
			label(_bodies[key], "无法加载 " + key + ".gd")
			continue
		var instance: Node = script.new()
		add_child(instance)
		_modules[key] = instance
		_enabled[key] = pref("enabled." + key, true)
		instance.setup(self, _bodies[key])
	_build_settings()

func _floating(center: bool) -> Label:
	var item := Label.new()
	item.theme = _overlay.theme
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("normal", PanelStyle.box(Color("#101924dc"), PanelStyle.EDGE, 7, 14, 7))
	PanelStyle.tint(item, PanelStyle.GOLD if center else PanelStyle.MINT, 16)
	add_child(item)
	item.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP if center else Control.PRESET_TOP_RIGHT)
	item.grow_horizontal = Control.GROW_DIRECTION_BOTH if center else Control.GROW_DIRECTION_BEGIN
	item.offset_top = 14
	item.offset_bottom = 52
	item.offset_left = 0 if center else -16
	item.offset_right = item.offset_left
	item.hide()
	return item

func _resize() -> void:
	var screen := get_viewport().get_visible_rect().size
	_launcher.place(_launcher.ratio)
	var bounds := (screen - Vector2(48, 48)).min(Vector2(1290, 828))
	var logical := bounds.max(Vector2(1100, 720))
	var zoom := minf(bounds.x / logical.x, bounds.y / logical.y)
	_frame.size = logical
	_frame.scale = Vector2.ONE * zoom
	_frame.position = ((screen - logical * zoom) / 2).round()

func _set_trial_pause(value: bool) -> void:
	# 练习会在场景树暂停时继续运行，所以要单独暂停。继续运行时清掉面板打开前按住的键。
	if not is_instance_valid(_trial): return
	if not value: _trial._clear_inputs()
	_trial.set_physics_process(not value)

func _set_pause(value: bool) -> void:
	_pause = value
	_set_trial_pause(value)
	_guard.set_pause(value)
	save_pref("pause", value)
	_update_state()
	note(_run_state.text)

func _update_state() -> void:
	var text := "游戏已暂停" if get_tree().paused else "游戏运行中"
	if is_instance_valid(_trial) and not _trial.live:
		text = "练习已暂停" if _pause else "练习运行中"
	if text == _run_state.text: return
	_run_state.text = text
	_run_state.add_theme_color_override("font_color", PanelStyle.GOLD if text.ends_with("已暂停") else PanelStyle.MINT)

func _show_page(key: String) -> void:
	_capture = ""
	_refresh_keys()
	_page = key
	_switch.visible = key in _modules
	var active: bool = _enabled.get(key, true)
	_switch.set_pressed_no_signal(active)
	_title.text = PAGES[key] if active else PAGES[key] + "   ·   已停用"
	for id: String in PAGES:
		PanelStyle.nav(_tabs[id], id == key)
		_views[id].visible = id == key and active
		_tabs[id].text = PAGES[id] + ("" if _enabled.get(id, true) else "   ·   已停用")

func _toggle(value: bool) -> void:
	var previous: bool = _enabled[_page]
	_enabled[_page] = value
	var accepted: Variant = _modules[_page].set_enabled(value)
	if accepted is bool and not accepted:
		_enabled[_page] = previous
		_switch.set_pressed_no_signal(previous)
		return
	save_pref("enabled." + _page, value)
	_show_page(_page)
	note(PAGES[_page] + ("已启用" if value else "已停用"))

func _build_settings() -> void:
	var body: VBoxContainer = _bodies.manage
	_presets.setup(self, body)
	var general := section(body, "面板入口")
	_launcher = Launcher.new()
	_launcher.theme = _overlay.theme
	add_child(_launcher)
	_launcher.place(pref("launcher.position", Launcher.HOME))
	_launcher.visible = pref("launcher.show", true)
	_launcher.moved.connect(func(ratio: Vector2): save_pref("launcher.position", ratio))
	_launcher.pressed.connect(_toggle_panel)
	var launch_line := row(general)
	var show_button := CheckButton.new()
	show_button.text = "显示 MOD 悬浮按钮"
	show_button.button_pressed = _launcher.visible
	show_button.toggled.connect(func(value: bool):
		_launcher.cancel()
		_launcher.visible = value
		save_pref("launcher.show", value)
	)
	launch_line.add_child(show_button)
	button(launch_line, "重置位置", _launcher.reset)
	PanelStyle.tint(label(launch_line, "点击按钮可开关面板，按住左键可拖动。"), PanelStyle.QUIET, 16)
	var cue := CheckButton.new()
	cue.text = "在标题画面右上角显示快捷键，进入对局后再显示 5 秒"
	cue.button_pressed = pref("cue", true)
	cue.toggled.connect(func(value: bool): save_pref("cue", value))
	general.add_child(cue)
	var groups := row(body)
	var keys := section(groups, "面板快捷键")
	keys.add_theme_constant_override("separation", 5)
	keys.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actions := section(groups, "操作快捷键")
	actions.add_theme_constant_override("separation", 5)
	actions.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_key_row(keys, "panel", "打开或关闭面板")
	for key: String in _modules:
		_key_row(keys, "page." + key, "打开" + PAGES[key])
	for id: String in _actions:
		_key_row(actions, id, _actions[id].title)
	PanelStyle.tint(label(body, "点击按键名称或“未设置”后按下新键。停用某页时，该页的操作快捷键也会停用。"), PanelStyle.QUIET, 16)

func _key_row(body: Control, id: String, text: String) -> void:
	var line := row(body)
	label(line, text).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_key_buttons[id] = button(line, "", _listen.bind(id))
	_key_buttons[id].custom_minimum_size.x = 115
	button(line, "默认" if id == "panel" else "清除", _set_key.bind(id, KEY_F8 if id == "panel" else 0))

func _available(code: int) -> bool:
	return Keys.allowed(code) and code not in Keys.bindings.values() and code not in Keys.MapCommands and code not in [
		KEY_F5, KEY_F9, KEY_F10, KEY_TAB, KEY_SHIFT, KEY_SPACE, KEY_DELETE, KEY_INSERT,
		KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_W, KEY_A, KEY_S, KEY_D
	]

func _refresh_keys() -> void:
	_shortcuts.clear()
	for id: String in _key_buttons:
		var code: int = pref("key." + id, KEY_F8 if id == "panel" else 0)
		if not _available(code) or code in _shortcuts:
			code = 0
			if id == "panel":
				for candidate in [KEY_F8, KEY_F7, KEY_F6, KEY_F11, KEY_F12, KEY_QUOTELEFT] + range(KEY_A, KEY_Z + 1):
					if _available(candidate):
						code = candidate
						break
		if code: _shortcuts[code] = id
		_key_buttons[id].text = Keys.key_name(code) if code else "未设置"
	_cue.text = "MOD 面板    " + _key_buttons.panel.text
	_launcher.reflect(is_open(), _key_buttons.panel.text)
	_key_hint.text = _key_buttons.panel.text + "  打开或关闭面板       Esc  关闭"

func _listen(id: String) -> void:
	_refresh_keys()
	_capture = id
	_key_buttons[id].text = "请按键"
	note("按下一个未占用的键，按 Esc 取消。")

func _set_key(id: String, code: int) -> void:
	_capture = ""
	_refresh_keys()
	if code and (not _available(code) or _shortcuts.get(code, id) != id):
		note("这个键已被占用或不可用，请换一个键。")
		return
	save_pref("key." + id, code)
	_refresh_keys()
	note("已设置快捷键" if code else "已清除快捷键")

func _toggle_panel() -> void:
	if is_open(): close_panel()
	else: open_panel()

func _input(event: InputEvent) -> void:
	if not Mode.allows_panel(): return
	if not _overlay: return
	if _launcher and _launcher.consume(event):
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo: return
	var code := Keys.code_of(event)
	if _capture:
		get_viewport().set_input_as_handled()
		if code == KEY_ESCAPE:
			_capture = ""
			_refresh_keys()
			note("已取消改键")
		elif not event.get_modifiers_mask(): _set_key(_capture, code)
		return
	if is_open() and code == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_panel()
		return
	if event.get_modifiers_mask() or code not in _shortcuts: return
	var focus := get_viewport().gui_get_focus_owner()
	if (focus is LineEdit or focus is TextEdit) and (code < KEY_F1 or code > KEY_F24): return
	# 用户给游戏改键时，优先让原版的按键设置页接收这次输入。
	if not is_open() and game():
		for menu in game().find_children("*", "VBoxContainer", true, false):
			if menu is KeyboardMenu and menu.cancel.is_visible_in_tree(): return
	var id: String = _shortcuts[code]
	get_viewport().set_input_as_handled()
	if id == "panel":
		_toggle_panel()
	elif id.begins_with("page."):
		open_panel(id.trim_prefix("page."))
	elif module(id.get_slice(".", 0)):
		_actions[id].action.call()
	else:
		note("请先启用" + PAGES[id.get_slice(".", 0)])

func _shortcut_input(_event: InputEvent) -> void:
	if is_open(): get_viewport().set_input_as_handled()

func _unhandled_input(_event: InputEvent) -> void:
	if is_open(): get_viewport().set_input_as_handled()
