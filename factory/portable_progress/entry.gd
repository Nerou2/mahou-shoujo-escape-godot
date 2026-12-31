extends ColorRect
## The title owns this view. No transfer can run during gameplay.
const Progress := preload("progress.gd")
const Files := preload("files.gd")
const Service := preload("progress_bridge.gd")
const Transport := preload("transport.gd")
const Night := preload("res://factory/night_ui.gd")
const Finish := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")
const OUT := "user://portable_progress_export.json"

var menu: Control
var entry: Button
var service := Service.new(Progress.GAME, true)
var transport := Transport.new()
var picker := Files.new()
var vault: Progress
var heading: Label
var caller: Label
var summary: Label
var information: Label
var message: Label
var back: Button
var undo: Button
var write: Button
var read: Button
var allow: Button
var dirty := false
var external := false
var transferring := false

static func mount(title: Control) -> void:
	if title.has_node("PortableProgress"):
		return
	var view := new()
	view.name = "PortableProgress"
	title.add_child(view)

func _ready() -> void:
	hide()
	color = Color("#060920cd")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title = get_parent()
	menu = title.get_node("Menu")
	entry = menu.get_node("SaveTransfer")
	var recovering := FileAccess.file_exists("user://moon_progress_g3/pending")
	vault = Progress.new()
	if recovering and vault.startup_error().is_empty():
		# Cached profile and preset objects may predate the recovered files.
		menu.hide()
		get_tree().reload_current_scene.call_deferred()
		return
	_build()
	add_child(picker)
	picker.completed.connect(_picked)
	service.show_picker.connect(_transfer)
	service.result_ready.connect(transport.reply)
	transport.requested.connect(_request)
	add_child(transport)
	if not vault.startup_error().is_empty():
		_open()
	transport.poll_request.call_deferred()

func _build() -> void:
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	Night.frame(panel)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 752
	column.add_theme_constant_override("separation",18)
	panel.add_child(column)
	heading = Finish.label("",34,Night.Gold,true)
	column.add_child(heading)
	caller = Finish.label("",19,Finish.Quiet)
	caller.clip_text = true
	caller.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(caller)
	summary = Finish.label("",23,Finish.Paper)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(summary)
	information = Finish.label("",21,Night.Violet)
	information.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	information.custom_minimum_size.y = 62
	column.add_child(information)
	message = Finish.label("",21,Finish.Mint)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size.y = 36
	column.add_child(message)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",16)
	column.add_child(actions)
	back = _button(actions,"Back","返回",_close)
	undo = _button(actions,"Undo","撤销上一步",_undo)
	read = _button(actions,"Import","导入进度",_transfer.bind("progress"))
	write = _button(actions,"Export","导出进度",_transfer.bind("export"),true)
	allow = _button(actions,"Allow","选择文件",_approve,true)

func _button(row: HBoxContainer, id: String, caption: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 68
	button.add_theme_font_size_override("font_size",22)
	Device.bind_menu_accept(button)
	Night.action(button,primary)
	button.pressed.connect(action)
	row.add_child(button)
	return button

func open_from_manager(replaced: bool) -> void:
	dirty = dirty or replaced
	_open()

func _open() -> void:
	if visible or transferring:
		return
	menu.hide()
	show()
	_refresh(vault.startup_error(),not vault.startup_error().is_empty())
	back.grab_focus()

func _refresh(text := "", failed := false) -> void:
	var blocked := not vault.startup_error().is_empty()
	var info := vault.summary()
	heading.text = "全部档案备份"
	summary.text = "%s　·　%s\n%s" % [tr(info.points), tr(info.detail), info.time] if info.exists else "暂无进度"
	information.text = "JSON 备份包含全部档案、天赋和局内存档。导入将替换全部进度，可撤销一次。"
	back.text = "退出游戏" if blocked else "返回"
	read.visible = not external and not blocked
	write.visible = read.visible
	write.disabled = not info.exists or transferring
	read.disabled = transferring
	undo.visible = read.visible and not transferring and vault.can_undo()
	allow.visible = external
	allow.disabled = transferring
	back.disabled = transferring
	caller.visible = external
	if external:
		var source := str(transport.call("requester")) if transport.has_method("requester") else ""
		caller.text = tr("请求方　") + source if not source.is_empty() else "无法确认请求方，请仅在你主动发起操作时继续。"
		var importing: bool = service.pending.method == "import_progress"
		heading.text = "其他应用请求导入进度" if importing else "其他应用请求导出进度"
		information.text = "导入将替换当前进度，可撤销一次。" if importing else "导出文件包含个人档、预设档、天赋与局内存档。"
		back.text = "拒绝"
		allow.text = "选择文件并导入" if importing else "选择位置并导出"
	message.text = text
	message.add_theme_color_override("font_color",Color("#ffb7c7") if failed else Finish.Mint)

func _close() -> void:
	if not visible or transferring:
		return
	if external:
		service.choose(service.pending.id,false)
		external = false
	if not vault.startup_error().is_empty():
		get_tree().quit()
		return
	if dirty:
		var profile = Progress.Profile
		if not profile.slot_exists(profile.active_slot):
			profile.active_slot = 0
		# Discard the old title's cached profile and presets before returning control.
		if get_tree().reload_current_scene() != OK:
			_refresh("刷新进度失败，请退出并重启游戏。",true)
		return
	hide()
	menu.show()
	if entry.visible:
		entry.grab_focus()
	else:
		get_parent().start_button.grab_focus()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()

func _undo() -> void:
	if not visible or external or transferring:
		return
	var error := vault.undo()
	if error.is_empty():
		dirty = true
	_refresh("已撤销上一步。" if error.is_empty() else error,not error.is_empty())
	back.grab_focus()

func _request(raw: String) -> void:
	var response := service.receive(raw)
	if response.status != "needs_player":
		transport.reply(response)
		return
	if visible or transferring or not menu.is_visible_in_tree() or not vault.startup_error().is_empty():
		# Keep a local picker and its result separate from an incoming request.
		service.choose(response.id,false)
		return
	external = true
	_open()

func _approve() -> void:
	if external and visible and not transferring:
		service.choose(service.pending.id,true)

func _transfer(kind: String) -> void:
	if not visible or transferring or (external and not service.allowed):
		return
	transferring = true
	_refresh("请在系统文件选择器中完成操作。")
	if kind == "progress":
		picker.request_import("progress")
	elif kind == "export":
		var error := vault.export_file(OUT)
		if error.is_empty():
			picker.request_export(OUT)
		else:
			_picked(kind,"",error)

func _picked(kind: String, path: String, error: String) -> void:
	if not transferring:
		return
	var importing := kind == "progress"
	if importing and error.is_empty():
		error = vault.import_file(path)
		if error.is_empty():
			dirty = true
	for temporary in [OUT,Files.STAGING.path_join("incoming.json")]:
		if FileAccess.file_exists(temporary):
			DirAccess.remove_absolute(temporary)
	transferring = false
	if external:
		var result := "ok" if error.is_empty() else ("cancelled" if error == "已取消" else "failed")
		external = false
		service.finish(service.pending.id,result)
	var success := "进度已导入，返回后生效。" if importing else "进度已导出。"
	_refresh(success if error.is_empty() else error,not error.is_empty() and error != "已取消")
	back.grab_focus()
