extends ColorRect

signal closed
signal portable_requested
signal slot_changed(slot: int)

enum WriteMode { NEW_SLOT, OVERWRITE, RESTORE_PERSONAL }
const Saves := preload("res://factory/save_slots.gd")
const RUN_BASE := 1000
const Profile := preload("res://player/escape_progress.gd")
const MAX_SLOT := Profile.MAX_SLOT
var previous_dir: String:
	get: return saves_root().path_join("save_backups_g3/personal_previous")
const FULL_MESSAGE := "槽位 2–4 已满，可删除或覆盖旧档。"
const ROOT := "user://save_transfer/"
const ZIP_NAME := "save_transfer.zip"
const MAX_BYTES := 64 * 1024 * 1024
const NAMES := [Profile.SAVE_PREFIX + "escape_progress.cfg", Profile.SAVE_PREFIX + "talents.cfg", Profile.SAVE_PREFIX + "talents_slots.cfg", Profile.SAVE_PREFIX + "talents_terms.cfg"]
# Optional profile fields that only live inside a run's embedded profile snapshot.
const EXTRAS := ["wardrobe", "bar"]
const PRESET := [Profile.SAVE_PREFIX + "escape_progress_preset.cfg", Profile.SAVE_PREFIX + "talents_preset.cfg", Profile.SAVE_PREFIX + "talents_preset_slots.cfg", Profile.SAVE_PREFIX + "talents_preset_terms.cfg"]
# 0.04 exported the ordinary names even when the source was a preset.
const OLD_NAMES := ["g2_escape_progress.cfg", "g2_talents.cfg", "g2_talents_slots.cfg", "g2_talents_terms.cfg"]
const OLD_PRESET := ["g2_escape_progress_preset.cfg", "g2_talents_preset.cfg", "g2_talents_preset_slots.cfg", "g2_talents_preset_terms.cfg"]
var conversion := {}

enum DialogKind { NONE, DISPLAY, FILE, EMBEDDED }
var retry_number := 0
var alternate: Button
var close_button: Button
var status: Label
var home: VBoxContainer
var scroll: ScrollContainer
var compat_box: PanelContainer
var cleanup_warning := false
const NOTE := "存档管理 · 中文往返校验\n"
var face: Font
var console := RichTextLabel.new()
var actions: Array[Button] = []
var picker: FileDialog
var slot_picker: OptionButton
var base_prefix: String = "user://" + Profile.SAVE_PREFIX
var current_slot: int = 0
var pending: int = 0
var log_error: bool = false
var placement := VBoxContainer.new()
var package_label: Label
var compat_label: Label
var confirm_label: Label
var targets := OptionButton.new()
var new_button: Button
var overwrite_button: Button
var confirm_button: Button
var cancel_button: Button
var incoming: Dictionary = {}
var incoming_extras: Dictionary = {}
var pending_extras: Dictionary = {}
var import_number: int = 0
var target_slot: int = -1
var restore_button: Button
var restore_box := VBoxContainer.new()
var restore_label: Label
var restore_confirm: Button
var restore_cancel: Button
var restore_snapshot: Dictionary = {}
var result_box := VBoxContainer.new()
var result_label: Label
var switch_button: Button
var stay_button: Button
var imported_slot: int = -1
var import_report: Dictionary = {}
var must_return: bool = false
var current_replaced: bool = false
var portable_button: Button
var manage_button: Button
var delete_box := VBoxContainer.new()
var delete_label: Label
var delete_targets := OptionButton.new()
var delete_button: Button
var delete_cancel: Button
var delete_slot: int = -1
var delete_snapshot: Dictionary = {}
var delete_runs: Dictionary = {}

func setup(font: Font, prefix: String = "user://" + Profile.SAVE_PREFIX, selected: int = 0) -> void:
	face = font
	base_prefix = "user://" + Profile.SAVE_PREFIX if prefix.is_empty() else prefix
	current_slot = selected if selected >= 0 and selected <= MAX_SLOT else 0

static func slot_name(id: int) -> String:
	return Profile.slot_name(id)

static func slot_files(prefix: String, id: int) -> Array[String]:
	var result: Array[String] = []
	if id < 0 or id > MAX_SLOT: return result
	if prefix.is_empty(): prefix = "user://" + Profile.SAVE_PREFIX
	var folder: String = prefix.get_base_dir()
	if id >= 2: folder = folder.path_join(Profile.SLOT_FOLDER % id)
	for key in (PRESET if id == 1 else NAMES):
		result.append(folder.path_join(prefix.get_file() + String(key).trim_prefix(Profile.SAVE_PREFIX)))
	return result

func saves_root() -> String:
	return base_prefix.get_base_dir()

func list_slots() -> Array[int]:
	var ids: Array[int] = [0, 1]
	for id in range(2, MAX_SLOT + 1):
		if FileAccess.file_exists(slot_files(base_prefix, id)[0]): ids.append(id)
	return ids

func next_free_slot() -> int:
	var root_dir: DirAccess = DirAccess.open(saves_root())
	if not root_dir: return -1
	for id in range(2, MAX_SLOT + 1):
		var name: String = Profile.SLOT_FOLDER % id
		if root_dir.file_exists(name): continue
		if not root_dir.dir_exists(name): return id
		if OS.has_feature("windows") and root_dir.is_link(name): continue
		var folder: DirAccess = DirAccess.open(saves_root().path_join(name))
		if folder:
			folder.include_hidden = true
			if folder.get_files().is_empty() and folder.get_directories().is_empty(): return id
	return -1

func _has_files(id: int) -> bool:
	for path in slot_files(base_prefix, id):
		if FileAccess.file_exists(path): return true
	return false

static func slot_caption(prefix: String, id: int) -> String:
	var caption: String = String(TranslationServer.translate(slot_name(id)))
	if id < 0 or id > MAX_SLOT: return caption
	var path: String = slot_files(prefix, id)[0]
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path):
		# The preset profile is playable before its first save; its initial
		# level comes from the starter profile instead of an empty caption.
		if id == 1:
			return String(TranslationServer.translate("%s · Lv.%d（初始）")) % [caption, Profile.level_at(Profile.STARTER_LEVELS * Profile.PER_LEVEL)]
		return caption + String(TranslationServer.translate(" · 空"))
	if cfg.load(path) != OK:
		return caption + String(TranslationServer.translate(" · 空"))
	var credit = cfg.get_value("escape", "credit", 0) if cfg.has_section_key("escape", "credit") else null
	if not credit is int: return caption + String(TranslationServer.translate(" · 空"))
	var level := Profile.level_at(credit)
	return "%s · Lv.%d" % [caption, level]

func _run_name(number: int) -> String:
	return tr("自动存档") if number == Saves.AUTO else tr("存档 %02d") % number

func _current_run() -> int:
	if base_prefix != Profile.profile_prefix: return 0
	var session = Profile.Session.for_origin(current_slot)
	return session.number if session else 0

func _show_current() -> void:
	var label := Profile.active_name() if _current_run() else tr(slot_name(current_slot))
	_status(tr("当前档案 · ") + label)

func _populate(menu: OptionButton, for_overwrite: bool) -> void:
	menu.clear()
	_style_button(menu, "#fff0c2")
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.add_theme_font_size_override("font_size", 18)
	var popup: PopupMenu = menu.get_popup()
	popup.add_theme_font_override("font", face)
	popup.add_theme_font_size_override("font_size", 22)
	popup.add_theme_constant_override("v_separation", 14)
	popup.max_size = Vector2i(mini(600, maxi(320, int(size.x))), 560)
	popup.add_theme_stylebox_override("panel", _surface("#1c1936", "#6f6097", 8))
	popup.add_theme_stylebox_override("hover", _surface("#4b3b6b", "#ffda89", 8))
	popup.add_theme_color_override("font_color", Color("#eee7ff"))
	popup.add_theme_color_override("font_hover_color", Color("#fff0c2"))
	popup.add_theme_color_override("font_disabled_color", Color("#8b84a6"))
	var deleting: bool = menu == delete_targets
	var active_run := _current_run()
	if for_overwrite:
		menu.add_item(tr("选择删除目标…") if deleting else tr("选择要覆盖的槽位"), 100)
		menu.set_item_disabled(0, true)
	for id in list_slots():
		if for_overwrite and id == 1: continue
		if deleting and id < 2: continue
		var caption: String = slot_caption(base_prefix, id)
		if id == current_slot and not active_run: caption += tr(" · 当前")
		menu.add_item(caption, id)
		if not for_overwrite and id == current_slot: menu.select(menu.item_count - 1)
	if for_overwrite:
		menu.select(0)
	elif base_prefix == Profile.profile_prefix:
		for number in range(1,Saves.AUTO+1):
			var record := Saves.read(number)
			if not record.has("data") or not record.data.has("profile"): continue
			var level := Profile.level_at(record.data.profile.progress.escape.credit)
			var label := _run_name(number) + " · Lv.%d" % level
			if active_run == number: label += tr(" · 当前")
			menu.add_item(label,RUN_BASE+number)
			if active_run == number:
				menu.select(menu.item_count-1)

func _surface(fill: String, edge: String, inset: int = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.border_color = Color(edge)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(inset)
	return style

func _card(parent: Control, warning := false) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _surface("#462b38", "#eeae64", 14) if warning else _surface("#201f40", "#504775", 14))
	parent.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	return body

func _row(parent: Control) -> BoxContainer:
	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var adapt := func(): row.vertical = size.x < 760
	resized.connect(adapt)
	adapt.call()
	return row

func _style_button(button: Button, tint: String) -> void:
	button.custom_minimum_size.y = 52
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_override("font", face)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color(tint))
	var fill := "#352e56"
	if tint == "#83eed1": fill = "#17444a"
	if tint == "#ffa2aa": fill = "#662838"
	button.add_theme_stylebox_override("normal", _surface(fill, tint + "80"))
	button.add_theme_stylebox_override("hover", _surface("#49416b", tint))
	button.add_theme_stylebox_override("pressed", _surface("#564574", tint))
	button.add_theme_stylebox_override("disabled", _surface("#222338", "#393957"))
	var focus := _surface("#00000000", "#ffe6a5")
	focus.set_border_width_all(3)
	button.add_theme_stylebox_override("focus", focus)

func _choice(row: Control, caption: String, handler: Callable, tint: String = "#dbe4ff") -> Button:
	var button := Button.new()
	button.text = caption
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_button(button, tint)
	button.pressed.connect(handler)
	row.add_child(button)
	return button

func _make_placement(layout: VBoxContainer) -> void:
	layout.add_child(placement)
	placement.hide()
	var body := _card(placement)
	package_label = _message_label(body, "#dbe4ff")
	var warning := _card(body, true)
	compat_box = warning.get_parent()
	_message_label(warning, "#ffbc73").text = "兼容性提示"
	compat_label = _message_label(warning, "#ffebc4")
	targets.allow_reselect = true
	targets.item_selected.connect(_on_target_selected)
	body.add_child(targets)
	confirm_label = _message_label(body, "#ffdda0")
	var row := _row(body)
	new_button = _choice(row, "存入新槽位", _place_new, "#83eed1")
	overwrite_button = _choice(row, "覆盖已有存档…", _choose_overwrite, "#ffdda0")
	confirm_button = _choice(row, "确认覆盖", _confirm_overwrite, "#ffa2aa")
	cancel_button = _choice(row, "取消", _cancel_import)

func _message_label(parent: Control, tint: String, points := 20) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", Color(tint))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _make_management(layout: VBoxContainer) -> void:
	var card := _card(home)
	_message_label(card, "#ffdda0", 23).text = "管理与恢复"
	_message_label(card, "#dbe4ff").text = "个人档保留上一版。槽位 2–4 无自动备份。"
	var bar := _row(card)
	manage_button = _choice(bar, "管理槽位…", _manage_slots, "#ffdda0")
	restore_button = _choice(bar, "恢复个人档上一版本…", _request_restore, "#83eed1")
	layout.add_child(delete_box)
	delete_box.hide()
	var body := _card(delete_box, true)
	delete_label = _message_label(body, "#ffdda0")
	delete_targets.allow_reselect = true
	delete_targets.item_selected.connect(_select_delete)
	body.add_child(delete_targets)
	var row := _row(body)
	delete_button = _choice(row, "确认永久删除", _confirm_delete, "#ffa2aa")
	delete_cancel = _choice(row, "取消", _cancel_delete)

func _make_restore(layout: VBoxContainer) -> void:
	layout.add_child(restore_box)
	restore_box.hide()
	var body := _card(restore_box)
	restore_label = _message_label(body, "#ffdda0")
	var row := _row(body)
	restore_confirm = _choice(row, "确认恢复", _confirm_restore, "#ffa2aa")
	restore_cancel = _choice(row, "取消", _cancel_restore)

func _has_previous() -> bool:
	return FileAccess.file_exists(previous_dir.path_join(NAMES[0]))

func _previous_paths() -> Array[String]:
	var paths: Array[String] = []
	for key in NAMES: paths.append(previous_dir.path_join(key))
	return paths

func _request_restore() -> void:
	if pending != 0 or _has_dialog(): return
	if not _has_previous():
		_fail("个人档暂无备份", "没有可恢复的个人档备份")
		_busy(0)
		return
	restore_snapshot = _file_state(_previous_paths(), true)
	if not restore_snapshot.has(NAMES[0]) or restore_snapshot.values().has(""):
		_fail("个人档上一版本备份不可读或单文件超过 64 MiB")
		return
	restore_label.text = tr("上一版备份将覆盖个人档（%d 个文件），移除备份中没有的配置。\n当前个人档不会自动备份，请先导出。") % restore_snapshot.size()
	_status("请核对个人档备份")
	restore_box.show()
	_busy(0)
	_focus_choice(restore_cancel)

func _cancel_restore(cancelled := true) -> void:
	if not restore_box.visible: return
	if cancelled: _status("已取消")
	restore_box.hide()
	restore_snapshot = {}
	_busy(0)
	if restore_button.disabled: slot_picker.grab_focus()
	else: restore_button.grab_focus()

func _confirm_restore() -> void:
	if not restore_box.visible or pending != 0 or result_box.visible or placement.visible or delete_box.visible: return
	var paths: Array[String] = _previous_paths()
	if not _has_previous() or _file_state(paths, true) != restore_snapshot:
		_fail("上一版本备份已变化，未恢复。请重新确认。", "备份已变化，未恢复，请重新确认")
		_cancel_restore(false)
		return
	var contents: Dictionary = {}
	for i in NAMES.size():
		if not restore_snapshot.has(NAMES[i]): continue
		var bytes = _read(paths[i])
		if bytes == null or _sha(bytes) != restore_snapshot[NAMES[i]]:
			_fail(tr("备份读取或校验失败 ") + NAMES[i])
			return
		contents[NAMES[i]] = bytes
	if not _valid_contents(contents): return
	if not _replace_set(0, contents, WriteMode.RESTORE_PERSONAL): return
	pending_extras.erase(0)
	if current_slot == 0: current_replaced = true
	var message: String = tr("已恢复个人档上一版本（%d 个文件）。备份保持不变。") % contents.size()
	_status("已恢复个人档上一版本")
	_log("[restore] PASS " + message)
	_show_result(0, message)
	switch_button.text = "切换到个人档"

func _make_result(layout: VBoxContainer) -> void:
	layout.add_child(result_box)
	result_box.hide()
	var body := _card(result_box)
	result_label = _message_label(body, "#dbe4ff")
	var row := _row(body)
	switch_button = _choice(row, "切换到该槽位", _switch_result, "#83eed1")
	stay_button = _choice(row, "留在当前档", _stay_result, "#dbe4ff")

func _show_result(id: int, message: String, forced: bool = false) -> void:
	_reset_placement()
	if cleanup_warning:
		message += tr("\n临时文件清理失败，请查看详细日志。")
		_status("写入成功，但临时文件清理失败", true)
		cleanup_warning = false
	imported_slot = id
	must_return = forced
	result_label.text = message
	switch_button.text = "切回个人档" if forced else "切换到该槽位"
	stay_button.visible = not forced
	result_box.show()
	_busy(0)
	_focus_choice(switch_button)

func _switch_result() -> void:
	if not result_box.visible or imported_slot < 0: return
	var destination: int = imported_slot
	_reset_placement()
	slot_changed.emit(destination)

func _stay_result() -> void:
	if not result_box.visible or must_return: return
	_reset_placement()
	_populate(slot_picker, false)
	slot_picker.grab_focus()

func _ready() -> void:
	if not face: face = ThemeDB.fallback_font
	color = Color("#11132b")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := VBoxContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	frame.add_theme_constant_override("separation", 10)
	var header := HBoxContainer.new()
	frame.add_child(header)
	var title := _message_label(header, "#fff0c2", 25)
	title.text = "存档管理"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if portable_requested.has_connections():
		portable_button = _choice(header, "全部档案备份", portable_requested.emit, "#83eed1")
		portable_button.name = "PortableBackup"
		portable_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		portable_button.custom_minimum_size = Vector2(210, 54)
	close_button = _choice(header, "关闭", _press.bind(6), "#fff0c2")
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.custom_minimum_size = Vector2(110, 54)
	close_button.add_theme_stylebox_override("normal", _surface("#765134", "#ffda89"))
	status = _message_label(frame, "#83eed1", 18)
	_show_current()
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	frame.add_child(scroll)
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 12)
	scroll.add_child(layout)
	home = VBoxContainer.new()
	layout.add_child(home)
	home.add_theme_constant_override("separation", 12)
	var export_card := _card(home)
	_message_label(export_card, "#ffdda0", 23).text = "导出"
	slot_picker = OptionButton.new()
	export_card.add_child(slot_picker)
	_populate(slot_picker, false)
	_message_label(export_card, "#dbe4ff").text = "存档包包含养成进度、天赋和开局规则，不含局内存档。"
	var export_row := _row(export_card)
	var save := _choice(export_row, "导出 ZIP", _press.bind(2), "#ffdda0")
	alternate = _choice(export_card, "换一种文件选择方式", _retry_dialog)
	alternate.hide()
	var import_card := _card(home)
	_message_label(import_card, "#ffdda0", 23).text = "导入"
	_message_label(import_card, "#dbe4ff").text = "只导入可信的 ZIP 存档包。"
	var import_row := _row(import_card)
	var load_zip := _choice(import_row, "选择文件", _press.bind(3), "#83eed1")
	_make_management(layout)
	_make_placement(layout)
	_make_restore(layout)
	_make_result(layout)
	var details := VBoxContainer.new()
	_choice(layout, "查看详细日志", _toggle.bind(details))
	layout.add_child(details)
	details.hide()
	console.custom_minimum_size.y = 200
	console.add_theme_font_override("normal_font", face)
	console.add_theme_font_size_override("normal_font_size", 17)
	console.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	console.scroll_following = true
	console.selection_enabled = true
	details.add_child(console)
	_choice(details, "复制详细日志", _copy_log)
	var diagnostics := VBoxContainer.new()
	_choice(home, "诊断", _toggle.bind(diagnostics))
	home.add_child(diagnostics)
	diagnostics.hide()
	var check := _choice(diagnostics, "本地 ZIP 自检", _press.bind(1))
	# Historical action numbers share the same two visible controls.
	actions = [check, save, load_zip, save, load_zip, close_button]
	_busy(0)
	slot_picker.grab_focus()
	var err := DirAccess.make_dir_recursive_absolute(ROOT)
	if err != OK:
		_fail(tr("创建临时目录 ") + error_string(err), tr("无法创建临时目录，请检查存储空间"))
	_log(tr("导入成功后可选择是否切换槽位。仅导入可信存档包。"))

func _focus_choice(control: Control) -> void:
	control.grab_focus()
	# Wrapping labels and the scrollbar can each trigger a new layout pass.
	await get_tree().process_frame
	await get_tree().process_frame
	if control.has_focus() and control.is_visible_in_tree():
		scroll.ensure_control_visible(control)

func _toggle(section: Control) -> void:
	section.visible = not section.visible
	if section.visible:
		if section.is_ancestor_of(console): _scroll_end.call_deferred()
		scroll.ensure_control_visible.call_deferred(section)

func _copy_log() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		_fail("剪贴板不可用", "无法复制，请手动选择日志文字")
		return
	DisplayServer.clipboard_set(console.get_parsed_text())
	_status("已复制详细日志，分享前请检查个人信息")

func _status(message: String, error := false) -> void:
	if not status: return
	status.text = message
	status.add_theme_color_override("font_color", Color("#ffa2aa" if error else "#83eed1"))

func _log(message: String) -> void:
	var lines := ""
	for line in message.split("\n"):
		lines += "%s  %s\n" % [Time.get_time_string_from_system(), line]
	console.add_text(lines)
	_scroll_end.call_deferred()
	var path := ROOT + "panel.log"
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file:
		file.seek_end()
		var stored := file.store_string(lines)
		file.close()
		if stored:
			return
	if not log_error:
		log_error = true
		_status("无法保存日志，仍可在面板中查看详情", true)
		console.add_text(Time.get_time_string_from_system() + tr("  FAIL 无法追加 panel.log\n"))

func _scroll_end() -> void:
	var bar := console.get_v_scroll_bar()
	bar.value = bar.max_value

func _fail(reason: String, hint: String = "") -> bool:
	if hint.is_empty():
		if reason in ["预设档不可覆盖", "操作槽位已满", "覆盖目标不存在"] or reason.contains("删除未完成"):
			hint = reason
		elif delete_box.visible: hint = "删除失败，请检查槽位内容后重新选择"
		elif restore_box.visible or reason.begins_with("个人档上一版本"): hint = "恢复失败，请检查个人档备份"
		elif placement.visible: hint = "写入失败，请检查存储空间和详细日志"
		elif pending in [2, 4]: hint = "导出失败，请检查保存位置和读写权限"
		elif pending in [3, 5]: hint = "导入失败，请检查存档包和读取权限"
		else: hint = "操作失败，请查看详细日志"
	_status(hint, true)
	_log("FAIL  " + tr(reason))
	return false

func _sha(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not data.is_empty(): ctx.update(data)
	return ctx.finish().hex_encode()

func _manifest(kind: String) -> PackedByteArray:
	var text := "type=%s\ngame=%s\n" % [kind, Profile.SAVE_GAME]
	text += "godot=%s\nos=%s\ntime=%s\n" % [
		Engine.get_version_info()["string"], OS.get_name(), Time.get_datetime_string_from_system()]
	return text.to_utf8_buffer()

func _pack(path: String, entries: Dictionary) -> bool:
	var writer := ZIPPacker.new()
	var err := writer.open(path)
	if err != OK:
		return _fail("ZIPPacker.open %s %s" % [path, error_string(err)])
	for key in entries:
		err = writer.start_file(key)
		if err == OK:
			err = writer.write_file(entries[key])
			var end_err := writer.close_file()
			if err == OK:
				err = end_err
		if err != OK:
			writer.close()
			return _fail(tr("打包 %s %s") % [key, error_string(err)])
	err = writer.close()
	if err != OK:
		return _fail("ZIPPacker.close " + error_string(err))
	return true

# null distinguishes an I/O failure from a valid zero-length cfg.
func _read(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		_fail("FileAccess.open READ %s %s" % [path, error_string(FileAccess.get_open_error())])
		return null
	var length := file.get_length()
	if length < 0 or length > MAX_BYTES:
		file.close()
		_fail(tr("文件长度未知或超过上限 64 MiB：%d") % length)
		return null
	var data := file.get_buffer(length) if length > 0 else PackedByteArray()
	var err := file.get_error()
	file.close()
	if data.size() != length or (err != OK and err != ERR_FILE_EOF):
		_fail("READ %s %d / %d B %s" % [path, data.size(), length, error_string(err)])
		return null
	return data

func _write(path: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return _fail("FileAccess.open WRITE %s %s" % [path, error_string(FileAccess.get_open_error())])
	var ok := file.store_buffer(data)
	file.flush()
	var err := file.get_error()
	file.close()
	if not ok or err != OK:
		return _fail("store_buffer=%s / flush %s %s" % [ok, path, error_string(err)])
	return true

func roundtrip() -> bool:
	var passed := _run_check()
	_status("本地 ZIP 自检通过" if passed else "自检失败，请检查存储空间和详细日志", not passed)
	return passed

func _run_check() -> bool:
	_log(tr("[1] 本地 ZIP 往返自检"))
	var err := DirAccess.make_dir_recursive_absolute(ROOT)
	if err != OK:
		return _fail(tr("创建目录 ") + error_string(err))
	var sample := PackedByteArray()
	sample.resize(256 * 1024)
	for i in sample.size():
		sample[i] = i & 0xff
	var entries := {"manifest.txt": _manifest("roundtrip"), "payload/sample.bin": sample, "payload/说明.txt": NOTE.to_utf8_buffer()}
	var path := ROOT + "roundtrip.zip"
	if not _pack(path, entries):
		return false
	var data = _read(path)
	if data == null:
		return false
	var reader := ZIPReader.new()
	err = reader.open(path)
	if err != OK:
		return _fail("ZIPReader.open " + error_string(err))
	var names := reader.get_files()
	_log(tr("条目 ") + str(names))
	var seen := {}
	for key in names:
		# ZIPPacker auto-creates directory entries (e.g. "payload/") for nested paths.
		if key.ends_with("/"):
			continue
		var content := reader.read_file(key)
		if seen.has(key) or entries.get(key) != content or (key == "payload/说明.txt" and content.get_string_from_utf8() != NOTE):
			reader.close()
			return _fail(tr("条目重复或内容不符 ") + key)
		seen[key] = true
	reader.close()
	if seen.size() != entries.size():
		return _fail("ZIP 条目缺失")
	_log(tr("[1] PASS  %d 个文件（另有 %d 个目录项），二进制 %d B，中文 UTF-8 一致，ZIP %d B  sha256=%s") % [seen.size(), names.size() - seen.size(), sample.size(), data.size(), _sha(data)])
	return true

func _export_zip(path: String, number: int) -> bool:
	if _has_dialog(): return false
	var ok := _write_export(path, number)
	if not ok: _status("导出失败，请检查存档、保存位置和读写权限", true)
	return ok

func _write_export(path: String, number: int) -> bool:
	_log(tr("[%d] 导出 path=%s") % [number, path])
	# Android SAF document IDs need not contain a filename or extension.
	if not path.begins_with("content://"):
		if not path.to_lower().ends_with(".zip") or not path.is_absolute_path() or path.begins_with("res://"):
			return _fail("仅允许保存到系统文档 URI 或 .zip 绝对路径")
	var id: int = slot_picker.get_selected_id()
	var snapshot := {}
	if id > RUN_BASE:
		var record := Saves.read(id-RUN_BASE)
		if not record.has("data") or not record.data.has("profile"): return _fail("存档已更新，请重新选择")
		snapshot = record.data.profile
		id = Profile.run_slot(record.data)
	if not snapshot and id not in list_slots(): return _fail("导出槽位不存在")
	var label := _run_name(slot_picker.get_selected_id()-RUN_BASE) if snapshot else tr(slot_name(id))
	_log(tr("[%d] 导出 %s") % [number, label])
	var entries: Dictionary = {}
	var files: Dictionary = {}
	var sources: Array[String] = slot_files(base_prefix, id)
	for i in NAMES.size():
		var cfg: PackedByteArray
		if snapshot:
			var section: String = ["progress","build","talents","opening"][i]
			if not snapshot.get(section): continue
			var config := ConfigFile.new()
			Profile.Session.unpack(config,snapshot[section])
			cfg = config.encode_to_text().to_utf8_buffer()
		else:
			if not FileAccess.file_exists(sources[i]): continue
			var raw = _read(sources[i])
			if raw == null: return false
			cfg = raw
		entries[NAMES[i]] = cfg
		files[NAMES[i]] = {"size": cfg.size(), "sha256": _sha(cfg)}
		_log("  + %s  %d B" % [NAMES[i], cfg.size()])
	if files.is_empty(): return _fail(label + tr(" 为空，没有可导出的文件"))
	if not entries.has(NAMES[0]): return _fail("尚无养成进度，暂时无法导出")
	var extras: Dictionary = {}
	if snapshot:
		# wardrobe (current look) and bar (skill bar order) exist only in the run's
		# embedded profile snapshot; the four legacy cfg files do not carry them.
		for key in EXTRAS:
			if not snapshot.has(key) or not snapshot[key] is Dictionary: continue
			var extra_cfg := ConfigFile.new()
			Profile.Session.unpack(extra_cfg, snapshot[key])
			var extra_text := extra_cfg.encode_to_text()
			var extra_bytes := extra_text.to_utf8_buffer()
			extras[key] = {"size": extra_bytes.size(), "sha256": _sha(extra_bytes), "config": extra_text}
			_log("  + profile.%s  %d B" % [key, extra_bytes.size()])
	var manifest: Dictionary = {
		"format": 1, "game": Profile.SAVE_GAME, "source_slot": id, "source_slot_name": slot_name(id),
		"exported_at": Time.get_datetime_string_from_system(), "godot": Engine.get_version_info()["string"],
		"os": OS.get_name(), "files": files,
	}
	if not extras.is_empty(): manifest["profile_extras"] = extras
	entries["manifest.json"] = JSON.stringify(manifest).to_utf8_buffer()
	var temp := ROOT + "export_tmp.zip"
	if not _pack(temp, entries):
		return false
	var data = _read(temp)
	if data == null:
		return false
	if data.is_empty():
		return _fail("临时 ZIP 为空")
	var digest := _sha(data)
	_log(tr("源 ZIP %d 条目 %s  %d B  sha256=%s") % [entries.size(), entries.keys(), data.size(), digest])
	if not _write(path, data):
		return false
	_log(tr("写入已关闭，file_exists=%s  get_size=%d") % [FileAccess.file_exists(path), FileAccess.get_size(path)])
	var copy = _read(path)
	if copy == null:
		return false
	var actual := _sha(copy)
	if actual != digest or copy != data:
		return _fail(tr("[%d] 读回不一致 %d B  sha256=%s") % [number, copy.size(), actual])
	_status(tr("已导出") + label if entries.has(NAMES[0]) else tr("已导出，但缺少养成进度，无法直接导入"), not entries.has(NAMES[0]))
	_log(tr("[%d] PASS  写入并读回 %d 条目  %d B  sha256=%s") % [number, entries.size(), copy.size(), actual])
	return true

func _import_zip(path: String, number: int) -> bool:
	if _has_dialog(): return false
	var ok := _read_import(path, number)
	if not ok: _status("导入失败，请确认所选 ZIP 是可读取的有效存档包", true)
	return ok

func _read_import(path: String, number: int) -> bool:
	_reset_placement()
	_log(tr("[%d] 读取存档包 path=%s") % [number, path])
	var data = _read(path)
	if data == null:
		return false
	if data.is_empty():
		return _fail("读回 0 B，无法解析 ZIP")
	var sizes: Dictionary = _member_sizes(data)
	if sizes.is_empty():
		return _fail("ZIP 目录无效，请检查路径、重名、加密、256 条目和 64 MiB 限制")
	var direct := ZIPReader.new()
	var err := direct.open(path)
	if err == OK:
		_log(tr("ZIPReader.open 原路径 OK，%d 条目") % direct.get_files().size())
		direct.close()
	else:
		_log(tr("ZIPReader.open 原路径失败 %s，改用 FileAccess 读取") % error_string(err))
	var digest := _sha(data)
	_log(tr("读取 %d B  sha256=%s") % [data.size(), digest])
	var temp := ROOT + "import_copy.zip"
	if not _write(temp, data):
		return false
	if FileAccess.get_sha256(temp) != digest:
		return _fail("本地副本 SHA-256 不一致")
	var reader := ZIPReader.new()
	err = reader.open(temp)
	if err != OK:
		return _fail(tr("ZIPReader.open 本地副本 ") + error_string(err))
	var parsed: Dictionary = _validate(reader, sizes)
	reader.close()
	if parsed.is_empty(): return false
	incoming = parsed["contents"]
	incoming_extras = parsed.get("extras", {})
	import_number = number
	var detail := PackedStringArray()
	for key in incoming:
		detail.append("%s  %d B" % [key, incoming[key].size()])
	package_label.text = tr("包信息    %s    %s    共 %d 个文件\n%s") % [
		tr(parsed["source"]), tr(parsed["time"]), incoming.size(), "    ".join(detail)]
	if conversion:
		package_label.text += "
0.04 → 0.05　等级 %d → %d　魔法币 %d → %d　保留物品 %d 件、技能 %d 项" % [
			conversion.before, conversion.level, conversion.balance, conversion.coins, conversion.items, conversion.skills]
		package_label.text += "
天赋、勋章、历史和保底重置。旧局内存档不转换。"
	if not incoming_extras.is_empty():
		var extra_labels := PackedStringArray()
		if incoming_extras.has("wardrobe"): extra_labels.append("外观选择")
		if incoming_extras.has("bar"): extra_labels.append("技能栏顺序")
		package_label.text += "\n另含：" + "、".join(extra_labels) + "（写入新生成的开局读档）"
		_log("  附带 profile_extras：" + "、".join(extra_labels))
	compat_label.text = _compat_text(import_report)
	compat_box.visible = not compat_label.text.is_empty()
	compat_label.visible = compat_box.visible
	_status("选择导入位置")
	if not compat_label.text.is_empty():
		_log("[%d] " % number + compat_label.text)
	_log(tr("[%d] 校验通过，尚未写入。%s") % [number, package_label.text])
	placement.show()
	targets.hide()
	confirm_label.hide()
	confirm_button.hide()
	overwrite_button.show()
	new_button.show()
	new_button.disabled = next_free_slot() == -1
	new_button.tooltip_text = tr(FULL_MESSAGE) if new_button.disabled else ""
	_busy(0)
	scroll.scroll_vertical = 0
	if new_button.disabled:
		package_label.text += "\n" + tr(FULL_MESSAGE)
		_status("编号档已满")
		_log(tr(FULL_MESSAGE))
		overwrite_button.grab_focus()
	else:
		new_button.grab_focus()
	return true

# Preflight names and lengths before ZIPReader can allocate a complete member.
# Never use ZIP names as filesystem destinations.
func _safe_member(name: String) -> bool:
	if name.is_empty() or name.contains("\\") or name.contains(":") or name.begins_with("/"): return false
	for part in name.trim_suffix("/").split("/", true):
		if part.is_empty() or part == "." or part == ".." or part.strip_edges() != part: return false
	for i in name.length():
		var code: int = name.unicode_at(i)
		if code < 32 or code == 127: return false
	return true

func _save_member(name: String) -> bool:
	if name.ends_with("/") or name.begins_with("__MACOSX/"): return false
	var leaf: String = name.get_file()
	return leaf in NAMES or leaf in PRESET or leaf in OLD_NAMES or leaf in OLD_PRESET or leaf == "manifest.json"

func _member_sizes(data: PackedByteArray) -> Dictionary:
	var end: int = data.size() - 22
	var lower: int = maxi(0, end - 65535)
	while end >= lower:
		if data.decode_u32(end) == 0x06054b50 and end + 22 + data.decode_u16(end + 20) == data.size(): break
		end -= 1
	if end < lower or data.decode_u32(end + 4) != 0: return {}
	var count: int = data.decode_u16(end + 10)
	var start: int = data.decode_u32(end + 16)
	if count > 256 or count != data.decode_u16(end + 8) or start + data.decode_u32(end + 12) != end: return {}
	var sizes: Dictionary = {}
	var pos: int = start
	for i in count:
		if pos + 46 > end or data.decode_u32(pos) != 0x02014b50: return {}
		var name_size: int = data.decode_u16(pos + 28)
		var after: int = pos + 46 + name_size + data.decode_u16(pos + 30) + data.decode_u16(pos + 32)
		if after > end or name_size < 1 or name_size > 1024 or data.decode_u16(pos + 34) != 0: return {}
		var encoded: PackedByteArray = data.slice(pos + 46, pos + 46 + name_size)
		var member: String = encoded.get_string_from_utf8()
		if member.to_utf8_buffer() != encoded or not _safe_member(member) or sizes.has(member): return {}
		var length: int = data.decode_u32(pos + 24)
		if _save_member(member) and length > MAX_BYTES: return {}
		var local: int = data.decode_u32(pos + 42)
		if local + 30 > start or data.decode_u32(local) != 0x04034b50: return {}
		var flags: int = data.decode_u16(pos + 8)
		if (flags & 0x41) != 0 or flags != data.decode_u16(local + 6): return {}
		if data.decode_u16(local + 26) != name_size or data.decode_u16(local + 8) != data.decode_u16(pos + 10): return {}
		var offset: int = local + 30 + name_size + data.decode_u16(local + 28)
		if offset + data.decode_u32(pos + 20) > start: return {}
		if data.slice(local + 30, local + 30 + name_size) != encoded: return {}
		if (flags & 8) == 0 and data.decode_u32(local + 22) != length: return {}
		sizes[member] = length
		pos = after
	return sizes if pos == end else {}

func _valid_manifest(meta: Dictionary, raw: Dictionary) -> bool:
	var version = meta.get("format")
	if not (version is float or version is int) or version != 1 or meta.get("game") not in [Profile.SAVE_GAME, "0.04"]: return false
	var id = meta.get("source_slot")
	if not (id is int or id is float) or id < 0 or id > MAX_SLOT or int(id) != id: return false
	if meta.get("source_slot_name") != slot_name(int(id)): return false
	for field in ["exported_at", "godot", "os"]:
		if not meta.get(field) is String or meta[field].is_empty() or meta[field].length() > 128: return false
	var files = meta.get("files")
	if not files is Dictionary or files.size() != raw.size(): return false
	for name in raw:
		var row = files.get(name)
		if not row is Dictionary: return false
		var size_value = row.get("size")
		if not (size_value is float or size_value is int) or size_value != raw[name].size(): return false
		if row.get("sha256") != _sha(raw[name]): return false
	return true

func _validate(reader: ZIPReader, sizes: Dictionary) -> Dictionary:
	var names: PackedStringArray = reader.get_files()
	if names.size() != sizes.size():
		_fail("ZIP 目录与读取器条目数不一致")
		return {}
	var ignored := PackedStringArray()
	var seen: Dictionary = {}
	var members: Dictionary = {}
	var parent: String = ""
	var roles: Dictionary = {}
	for member in names:
		if not sizes.has(member) or seen.has(member):
			_fail("ZIP 目录不一致或文件重名")
			return {}
		seen[member] = true
		if not _save_member(member):
			ignored.append(member)
			continue
		var leaf: String = member.get_file()
		var folder: String = member.trim_suffix(leaf)
		if folder.count("/") > 1 or (not members.is_empty() and folder != parent):
			_fail("存档文件和 manifest.json 必须同在根目录或同一个一级子目录")
			return {}
		parent = folder
		if leaf == "manifest.json":
			if members.has(leaf):
				_fail("重复的 manifest.json")
				return {}
		else:
			var role: int = NAMES.find(leaf)
			if role < 0: role = PRESET.find(leaf)
			if role < 0: role = OLD_NAMES.find(leaf)
			if role < 0: role = OLD_PRESET.find(leaf)
			if role < 0 or roles.has(role):
				_fail(tr("重复或未知的存档角色 ") + leaf)
				return {}
			roles[role] = leaf
		members[leaf] = member
	if not roles.has(0):
		_fail("缺少 0.04 或 0.05 的养成进度文件（escape_progress.cfg）")
		return {}
	var contents: Dictionary = {}
	var raw: Dictionary = {}
	var meta: Dictionary = {}
	var legacy_preset: bool = false
	for leaf in members:
		var member: String = members[leaf]
		var bytes: PackedByteArray = reader.read_file(member, true)
		if bytes.size() != sizes[member]:
			_fail(tr("解压字节数不符 ") + member)
			return {}
		if leaf == "manifest.json":
			var json := JSON.new()
			if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
				_fail("manifest.json 解析失败")
				return {}
			meta = json.data
		else:
			raw[leaf] = bytes
	for role in roles:
		var leaf: String = roles[role]
		if leaf in PRESET: legacy_preset = true
		contents[NAMES[role]] = raw[leaf]
	if not members.has("manifest.json") or not _valid_manifest(meta, raw):
		_fail("manifest.json 版本、来源、文件清单、大小或 SHA-256 不符")
		return {}
	var old: bool = meta.game == "0.04"
	var preset: bool = roles[0] in OLD_PRESET
	var extras: Dictionary = {}
	if meta.has("profile_extras"):
		if old:
			_fail("0.04 存档包不能包含 profile_extras")
			return {}
		var parsed_extras = _valid_extras(meta["profile_extras"])
		if parsed_extras == null: return {}
		extras = parsed_extras
	for leaf in raw:
		if old:
			if (preset and (meta.source_slot != 1 or leaf not in OLD_PRESET)) or (not preset and leaf not in OLD_NAMES):
				_fail("0.04 文件名集合与来源槽位不符，不能混用预设档名和普通档名")
				return {}
		elif leaf not in NAMES and leaf not in PRESET:
			_fail("0.05 清单与存档文件版本不符")
			return {}
	if old:
		for extra in ignored:
			if not extra.ends_with("/") or extra != parent:
				_fail("0.04 包含清单外的条目 " + extra.left(80))
				return {}
	if not _valid_contents(contents, old): return {}
	if old:
		contents = _convert_previous(contents)
		if contents.is_empty(): return {}
	if not ignored.is_empty():
		var sample := PackedStringArray()
		for i in mini(ignored.size(), 5): sample.append(ignored[i].left(80))
		_log(tr("忽略 %d 个无关文件/目录：%s%s") % [ignored.size(), ", ".join(sample), " …" if ignored.size() > 5 else ""])
	var source: String = "预设档（旧格式）" if legacy_preset else "未知来源（旧格式）"
	if meta.has("source_slot"): source = "养成进度" if meta.source_slot == 1 else meta.source_slot_name
	if old: source = meta.source_slot_name
	return {"contents": contents, "extras": extras, "source": source,
		"time": meta.get("exported_at", "无导出时间")}

# Only run after checking every member, including the optional configs that will
# be reset. Keep data in memory until the ordinary placement transaction runs.
func _convert_previous(contents: Dictionary) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.parse(contents[NAMES[0]].get_string_from_utf8()) != OK or cfg.has_section("wallet") or cfg.has_section_key("escape","balance_check"):
		_fail("不是可转换的 0.04 成长档")
		return {}
	var report := {}
	var data := Saves.Previous.convert_profile(cfg, report)
	if data.is_empty():
		_fail("0.04 存档无有效成长内容，无法转换")
		return {}
	var result := {}
	for i in 2:
		var config := ConfigFile.new()
		Profile.Session.unpack(config, data.profile[["progress", "build"][i]])
		result[NAMES[i]] = config.encode_to_text().to_utf8_buffer()
	if not _valid_contents(result): return {}
	conversion = report
	return result

# Optional manifest["profile_extras"]: {"wardrobe": {size, sha256, config}, "bar": {...}}.
# wardrobe/bar only exist inside a run's embedded profile snapshot, not in the four
# legacy cfgs. Returns the packed ConfigFile sections, or null after reporting why.
func _valid_extras(value) -> Variant:
	if not (value is Dictionary):
		_fail("profile_extras 必须是对象")
		return null
	var unsafe_value := RegEx.new()
	if unsafe_value.compile("\\b(Object|Resource|SubResource|ExtResource)\\s*\\(") != OK:
		_fail("配置检查初始化失败")
		return null
	var result: Dictionary = {}
	for key in value:
		if key not in EXTRAS:
			_fail("未知的 profile_extras 字段 " + str(key))
			return null
		var row = value[key]
		if not (row is Dictionary):
			_fail("profile_extras 条目无效 " + str(key))
			return null
		var config_text = row.get("config")
		var size_value = row.get("size")
		var digest = row.get("sha256")
		if not (config_text is String) or not (size_value is int or size_value is float) or int(size_value) != size_value or not (digest is String):
			_fail("profile_extras 条目缺少 size/sha256/config " + str(key))
			return null
		var bytes: PackedByteArray = (config_text as String).to_utf8_buffer()
		if int(size_value) < 0 or int(size_value) != bytes.size() or bytes.size() > MAX_BYTES or _sha(bytes) != digest:
			_fail("profile_extras 大小或 SHA-256 不符 " + str(key))
			return null
		var text: String = bytes.get_string_from_utf8()
		if text.to_utf8_buffer() != bytes or unsafe_value.search(text) != null:
			_fail("配置含有不支持的编码或对象 " + key)
			return null
		var cfg := ConfigFile.new()
		if cfg.parse(text) != OK:
			_fail("配置无法读取 " + key)
			return null
		var sections: Dictionary = Profile.Session.pack(cfg)
		if not _valid_extra_sections(String(key), sections): return null
		result[String(key)] = sections
	return result

# Same shape rules Profiles.valid() applies, limited to one optional key.
func _valid_extra_sections(key: String, sections: Dictionary) -> bool:
	for section in sections:
		if not (section is String) or not (sections[section] is Dictionary):
			_fail("附带配置结构无效 " + key)
			return false
		for field in sections[section]:
			if not (field is String) or field.is_empty():
				_fail("附带配置字段无效 " + key)
				return false
	if key == "wardrobe":
		var outfit = sections.get("portrait")
		if not (outfit is Dictionary) or not (outfit.get("home_casual") is bool) or outfit.get("pearl") not in [false,true,"skin"]:
			_fail("外观配置字段无效")
			return false
		if not (outfit.get("suit_black", false) is bool):
			_fail("外观配置字段无效")
			return false
		for field in ["iron_skin","home_skin","health_skin"]:
			if not (outfit.get(field,&"") is StringName):
				_fail("外观配置字段无效")
				return false
	elif key == "bar":
		for section in sections:
			for field in sections[section]:
				var order = sections[section][field]
				if not (order is PackedStringArray) or order.size() > 256:
					_fail("技能栏顺序字段无效")
					return false
	return true

func _valid_contents(contents: Dictionary, converting := false) -> bool:
	if not contents.has(NAMES[0]): return _fail("缺少养成进度文件")
	# ConfigFile may decode object/resource constructors. These profiles only store data.
	var unsafe_value := RegEx.new()
	if unsafe_value.compile("\\b(Object|Resource|SubResource|ExtResource)\\s*\\(") != OK:
		_fail("配置检查初始化失败")
		return false
	for key in contents:
		var text: String = contents[key].get_string_from_utf8()
		if text.to_utf8_buffer() != contents[key] or unsafe_value.search(text) != null:
			_fail(tr("配置含有不支持的编码或对象 ") + key)
			return false
	for key in contents:
		if key != NAMES[0] and ConfigFile.new().parse(contents[key].get_string_from_utf8()) != OK:
			return _fail(tr("配置无法读取 ") + key)
	var cfg := ConfigFile.new()
	var progress: PackedByteArray = contents[NAMES[0]]
	if cfg.parse(progress.get_string_from_utf8()) != OK or not cfg.has_section("escape"):
		_fail("进度配置不可读或缺少 [escape] 段")
		return false
	var problem: String = Profile.config_problem(cfg)
	if not problem.is_empty():
		_fail(tr("此存档在当前版本中无法读取：") + tr(problem))
		return false
	if not converting: import_report = Profile.compat_report(cfg)
	return true

func _compat_text(report: Dictionary) -> String:
	var parts := PackedStringArray()
	var stock: Dictionary = report.get("stock", {})
	if not stock.is_empty():
		var total := 0
		for count in stock.values(): total += count
		parts.append(tr("仓库物品 %d 件（%s）") % [total, _sample_keys(stock)])
	var history: Dictionary = report.get("history", {})
	if not history.is_empty():
		var total := 0
		for count in history.values(): total += count
		parts.append(tr("抽取记录 %d 条（%s）") % [total, _sample_keys(history)])
	var tapes: Dictionary = report.get("tapes", {})
	if not tapes.is_empty():
		parts.append(tr("技能录像带 %d 种（%s）") % [tapes.size(), _sample_keys(tapes)])
	if parts.is_empty(): return ""
	return tr("暂时无法使用的内容将保留在存档中。\n") + tr("、").join(parts) + tr("。")

func _sample_keys(rows: Dictionary) -> String:
	var names := PackedStringArray(rows.keys())
	names.sort()
	return "、".join(names.slice(0,4)) + ("…" if names.size()>4 else "")

func _cancel_import() -> void:
	_status("已取消")
	_log(tr("[%d] 已取消，未写入槽位") % import_number)
	_reset_placement()
	actions[2].grab_focus()

func _reset_placement() -> void:
	imported_slot = -1
	must_return = false
	result_box.hide()
	result_label.text = ""
	incoming = {}
	incoming_extras = {}
	import_report = {}
	conversion = {}
	compat_label.text = ""
	target_slot = -1
	restore_box.hide()
	restore_snapshot = {}
	import_number = 0
	placement.hide()
	_busy(0)

func _place_new() -> void:
	if incoming.is_empty() or not new_button.visible: return
	var id: int = next_free_slot()
	if id == -1:
		_fail("操作槽位已满")
		return
	_commit_import(id, false)

func _choose_overwrite() -> void:
	if incoming.is_empty(): return
	_populate(targets, true)
	new_button.hide()
	overwrite_button.hide()
	targets.show()
	targets.grab_focus()
	if DisplayServer.get_name().to_lower() != "headless": targets.show_popup.call_deferred()

# OptionButton indexes are not slot IDs: item 1 is the personal profile.
func _on_target_selected(index: int) -> void:
	if index <= 0 or index >= targets.item_count: return
	_choose_target(targets.get_item_id(index))

func _reject_preset() -> void:
	target_slot = -1
	confirm_label.hide()
	confirm_button.hide()
	_fail("预设档不可覆盖")

func _choose_target(id: int) -> void:
	if id == 1:
		_reject_preset()
		return
	if incoming.is_empty() or not placement.visible or not targets.visible: return
	if id not in list_slots() or targets.get_selected_id() != id: return
	target_slot = id
	confirm_button.text = "确认覆盖"
	if id == 0:
		confirm_label.text = tr("覆盖个人档？系统将保留上一版。")
	elif _has_files(id):
		confirm_label.text = tr("覆盖 %s？原档无法恢复，请先导出。") % slot_caption(base_prefix, id)
	else:
		confirm_label.text = tr("将覆盖") + tr(slot_name(id)) + tr("。")
	confirm_label.text += tr("\n新档案不继承旧局内存档。存档包中缺少的配置会被移除。")
	_show_current()
	confirm_label.show()
	confirm_button.show()
	_focus_choice(cancel_button)

func _confirm_overwrite() -> void:
	if target_slot == 1 or targets.get_selected_id() == 1:
		_reject_preset()
		return
	if incoming.is_empty() or not placement.visible or not confirm_button.visible: return
	if target_slot not in list_slots() or targets.get_selected_id() != target_slot: return
	_commit_import(target_slot, true)

func _manage_slots() -> void:
	if pending != 0 or _has_dialog(): return
	_populate(delete_targets, true)
	if delete_targets.item_count <= 1:
		_status("没有可删除的编号档")
		_log(tr("没有可删除的新增槽位。个人档、预设档不可删除。"))
		return
	delete_label.text = "槽位 2–4 删除后无法恢复。"
	delete_button.hide()
	_status("选择要删除的档案")
	delete_box.show()
	_busy(0)
	_focus_choice(delete_targets)

func _reset_delete() -> void:
	delete_slot = -1
	delete_snapshot = {}
	delete_runs = {}
	delete_box.hide()
	delete_button.hide()
	_busy(0)

func _cancel_delete() -> void:
	if not delete_box.visible: return
	_reset_delete()
	_status("已取消")
	_log(tr("[delete] 已取消删除"))
	manage_button.grab_focus()

func _select_delete(index: int) -> void:
	if not delete_box.visible or index <= 0 or index >= delete_targets.item_count: return
	var id: int = delete_targets.get_item_id(index)
	if id < 2 or id > MAX_SLOT: return
	delete_button.hide()
	delete_slot = -1
	delete_runs = {}
	delete_snapshot = _slot_snapshot(id)
	if delete_snapshot.is_empty():
		delete_label.text = "无法核对该槽位文件，未删除。"
		_fail(delete_label.text)
		return
	delete_slot = id
	delete_runs = _collect_runs(id, false)
	delete_label.text = tr("永久删除%s及关联的 %d 个局内存档文件（含备份）？") % [delete_targets.get_item_text(index), delete_runs.size()]
	if id == current_slot: delete_label.text += tr("    删除后须切回个人档。")
	delete_button.show()
	_focus_choice(delete_cancel)

# Match each primary/backup independently. The version field at offset 4 is
# intentionally unrestricted. Only the verified Dictionary determines ownership.
func _run_owner(record: PackedByteArray, generation: String) -> int:
	if record.size() < 44 or record.slice(0, 4) != "MGSV".to_ascii_buffer(): return -1
	var payload: PackedByteArray = record.slice(40)
	if _sha(payload) != record.slice(8, 40).hex_encode(): return -1
	if not payload.has_encoded_var(0, false) or payload.decode_var_size(0, false) != payload.size(): return -1
	var data = bytes_to_var(payload)
	if not data is Dictionary or data.has("profile") or not data.get("preset", false) is bool: return -1
	return Profile.run_slot(data) if data.get("profile_id","") == generation else -1

# Keep just fingerprints for confirmation. Nothing is copied or staged.
# Even .sav and .sav.bak with the same number may belong to different slots.
func _collect_runs(id: int, report_skipped: bool) -> Dictionary:
	var matched: Dictionary = {}
	var cfg := ConfigFile.new()
	if cfg.load(slot_files(base_prefix,id)[0]) != OK: return matched
	var generation = cfg.get_value("escape","profile_id","")
	if not generation is String: return matched
	for number in range(1, Saves.AUTO+1):
		var primary: String = base_prefix + "run_%d.sav" % number
		for path in [primary, primary + ".bak"]:
			if not FileAccess.file_exists(path): continue
			var length: int = FileAccess.get_size(path)
			var record = _read(path) if length >= 44 and length <= MAX_BYTES else null
			var owner: int = -1 if record == null else _run_owner(record,generation)
			if owner < 0:
				if report_skipped: _log(tr("[delete] 跳过无法识别的局内存档 ") + path.get_file())
			elif owner == id:
				matched[path] = _sha(record)
	return matched

func _slot_snapshot(id: int) -> Dictionary:
	if id < 2 or id > MAX_SLOT or id not in list_slots(): return {}
	var progress: String = slot_files(base_prefix, id)[0]
	var folder: String = progress.get_base_dir()
	var root_dir: DirAccess = DirAccess.open(saves_root())
	if not root_dir or (OS.has_feature("windows") and root_dir.is_link(folder.get_file())):
		_fail("槽位目录无法访问或为链接，未删除")
		return {}
	var directory: DirAccess = DirAccess.open(folder)
	if not directory: return {}
	directory.include_hidden = true
	if not directory.get_directories().is_empty():
		_fail(tr("槽位包含额外子目录，未删除 ") + folder)
		return {}
	var snapshot: Dictionary = {}
	var owned := slot_files(base_prefix,id)
	for filename in directory.get_files():
		if folder.path_join(filename) not in owned:
			_fail("槽位目录中还有其他文件，未删除")
			return {}
		if OS.has_feature("windows") and directory.is_link(filename):
			_fail(tr("槽位内存在链接，未删除 ") + filename)
			return {}
		var path: String = folder.path_join(filename)
		var digest: String = FileAccess.get_sha256(path)
		if digest.is_empty(): return {}
		if path != progress: snapshot[path] = digest
	# Keep the progress file, which makes the slot discoverable, until last.
	var progress_hash: String = FileAccess.get_sha256(progress)
	if progress_hash.is_empty(): return {}
	snapshot[progress] = progress_hash
	return snapshot

# Move every file first. A locked file must not leave half the profile deleted.
func _retire_files(files: Dictionary) -> bool:
	var tag := ".delete-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var staged: Array[String] = []
	for path: String in files:
		if FileAccess.get_sha256(path) != files[path] or not _move(path,path+tag):
			for original in staged: _move(original+tag,original)
			return _fail("删除失败，请重新检查档案")
		staged.append(path)
	for path in staged: _remove(path+tag)
	return true

func _confirm_delete() -> void:
	if not delete_box.visible or not delete_button.visible or result_box.visible: return
	var id: int = delete_slot
	if id < 2 or id > MAX_SLOT or id != delete_targets.get_selected_id() or id not in list_slots() or delete_snapshot.is_empty():
		_fail("删除目标无效或已变化，请重新选择")
		return
	var progress: String = slot_files(base_prefix, id)[0]
	if not FileAccess.file_exists(progress) or _slot_snapshot(id) != delete_snapshot or _collect_runs(id, true) != delete_runs:
		_fail("确认期间存档发生变化，未删除。请重新选择目标并核对数量。", "存档已变化，未删除，请重新选择")
		_reset_delete()
		_populate(slot_picker, false)
		return
	cleanup_warning = false
	if not _retire_files(delete_runs.merged(delete_snapshot)):
		_reset_delete()
		return
	var message := tr("已删除%s及 %d 个局内存档文件") % [tr(slot_name(id)),delete_runs.size()]
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(progress.get_base_dir())) != OK or cleanup_warning:
		message += tr("。部分临时文件未清理")
	_reset_delete()
	_populate(slot_picker,false)
	_status(message)
	_log(message)
	if id == current_slot and not FileAccess.file_exists(progress):
		_show_result(0, message + tr("\n当前档已不存在，请切回个人档。"), true)
	else:
		manage_button.grab_focus()

func _mkdir(path: String) -> bool:
	var err: int = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	if err != OK: return _fail(tr("创建目录 %s %s") % [path, error_string(err)])
	return true

func _verify_write(path: String, bytes: PackedByteArray) -> bool:
	if not _write(path, bytes): return false
	if _read(path) != bytes: return _fail(tr("写后校验失败 ") + path)
	return true

# Keys are canonical roles, even if the active game's prefix is a legacy one.
func _file_state(paths: Array[String], bounded: bool = false) -> Dictionary:
	var state: Dictionary = {}
	for i in paths.size():
		if FileAccess.file_exists(paths[i]):
			if bounded:
				var length: int = FileAccess.get_size(paths[i])
				if length < 0 or length > MAX_BYTES:
					state[NAMES[i]] = ""
					continue
			state[NAMES[i]] = FileAccess.get_sha256(paths[i])
		elif DirAccess.dir_exists_absolute(paths[i]):
			state[NAMES[i]] = ""
	return state

func _discard_backup(folder: String) -> void:
	for key in NAMES: _remove(folder.path_join(key))
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) != OK: cleanup_warning = true

func _backup_personal(expected: Dictionary) -> bool:
	if expected.is_empty(): return true
	var root := DirAccess.open(saves_root())
	if not root or (root.dir_exists("save_backups_g3") and root.is_link("save_backups_g3")):
		return _fail("备份目录不可用")
	if not _mkdir(previous_dir.get_base_dir()): return false
	var parent := DirAccess.open(previous_dir.get_base_dir())
	if not parent or parent.is_link("personal_previous"): return _fail("备份目录不可用")
	var has_old := parent.dir_exists("personal_previous")
	if has_old:
		var old := DirAccess.open(previous_dir)
		if not old: return _fail("无法读取上一版备份")
		old.include_hidden = true
		if not old.get_directories().is_empty(): return _fail("备份目录中有其他文件夹")
		for name in old.get_files():
			if name not in NAMES or old.is_link(name): return _fail("备份目录中有其他文件")
	# Publish a complete, verified set before retiring the previous backup.
	var staged := previous_dir + ".tmp-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	if not _mkdir(staged): return false
	var paths := slot_files(base_prefix,0)
	if not expected.has(NAMES[0]):
		# A fresh profile may already have a talent build before its first settlement.
		var cfg := ConfigFile.new()
		Profile.Session.unpack(cfg,Saves.Profiles.initial(0).progress)
		if not _verify_write(staged.path_join(NAMES[0]),cfg.encode_to_text().to_utf8_buffer()):
			_discard_backup(staged)
			return false
	for i in NAMES.size():
		if not expected.has(NAMES[i]): continue
		var bytes = _read(paths[i])
		if bytes == null or _sha(bytes) != expected[NAMES[i]] or not _verify_write(staged.path_join(NAMES[i]),bytes):
			_discard_backup(staged)
			return _fail("个人档备份失败，未覆盖")
	var retired := staged + ".old"
	if has_old and not _move(previous_dir,retired):
		_discard_backup(staged)
		return false
	if not _move(staged,previous_dir):
		if has_old: _move(retired,previous_dir)
		_discard_backup(staged)
		return false
	if has_old: _discard_backup(retired)
	return true

func _move(src: String, dst: String) -> bool:
	var err: int = DirAccess.rename_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(dst))
	if err != OK: return _fail(tr("重命名 %s → %s %s") % [src, dst, error_string(err)])
	return true

func _remove(path: String) -> void:
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
		cleanup_warning = true
		_fail(tr("清理失败，请检查 ") + path, tr("临时文件清理失败，请查看详细日志"))

# All imports and restores share a single write gate. Destinations are derived
# here, never from a ZIP, a backup filename or an OptionButton index.
func _replace_set(id: int, contents: Dictionary, mode: WriteMode) -> bool:
	cleanup_warning = false
	if id == 1: return _fail("预设档不可覆盖")
	if id < 0 or id > MAX_SLOT or not contents.has(NAMES[0]): return _fail("写入目标或进度文件无效")
	var paths: Array[String] = slot_files(base_prefix, id)
	if mode != WriteMode.RESTORE_PERSONAL:
		var cfg := ConfigFile.new()
		if cfg.parse(contents[NAMES[0]].get_string_from_utf8()) != OK: return _fail("养成进度无法读取")
		cfg.set_value("escape","profile_id",Crypto.new().generate_random_bytes(16).hex_encode())
		contents = contents.duplicate()
		contents[NAMES[0]] = cfg.encode_to_text().to_utf8_buffer()
	var expected: Dictionary = _file_state(paths, mode == WriteMode.OVERWRITE and id == 0)
	if expected.values().has(""): return _fail("目标文件不可读或超过备份大小限制，未写入")
	match mode:
		WriteMode.NEW_SLOT:
			var vacant: int = next_free_slot()
			if vacant == -1: return _fail("操作槽位已满")
			if id < 2 or id != vacant or not expected.is_empty(): return _fail("槽位已经被占用，请重试")
			if not _mkdir(paths[0].get_base_dir()): return false
		WriteMode.OVERWRITE:
			if id not in list_slots(): return _fail("覆盖目标不存在")
			if id == 0 and not _backup_personal(expected): return false
		WriteMode.RESTORE_PERSONAL:
			if id != 0 or not restore_box.visible: return _fail("只能恢复个人档")
		_:
			return _fail("未知存档操作")
	# .old files exist only for rollback of the running transaction. They are
	# removed after verification and are never used as persistent backups.
	var tag: String = ".transfer-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var stages: Dictionary = {}
	var previous: Dictionary = {}
	var installed: Array[String] = []
	var success: bool = true
	for i in paths.size():
		var path: String = paths[i]
		if not contents.has(NAMES[i]): continue
		var temp: String = path + tag + ".tmp"
		stages[path] = temp
		if not _verify_write(temp, contents[NAMES[i]]):
			success = false
			break
	if success:
		# Publish progress last. Optional roles absent from the incoming set
		# are moved aside and discarded only when the whole set is verified.
		for i in range(paths.size() - 1, -1, -1):
			var path: String = paths[i]
			var exists: bool = FileAccess.file_exists(path)
			if exists != expected.has(NAMES[i]) or (exists and FileAccess.get_sha256(path) != expected[NAMES[i]]):
				success = _fail(tr("目标已变化，停止写入 ") + path)
				break
			if exists:
				if not _move(path, path + tag + ".old"):
					success = false
					break
				previous[path] = path + tag + ".old"
			if not stages.has(path): continue
			if not _move(stages[path], path):
				success = false
				break
			installed.append(path)
			if _read(path) != contents[NAMES[i]]:
				success = _fail(tr("目标读回不一致 ") + path)
				break
	if success:
		for old in previous.values(): _remove(old)
	else:
		for path in installed: _remove(path)
		for path in previous:
			if not _move(previous[path], path): _log(tr("回滚失败，请保留原文件 ") + previous[path])
		_fail("未完成整套写入，请检查日志")
	for temp in stages.values(): _remove(temp)
	return success

func _commit_import(id: int, overwrite: bool) -> void:
	if id == 1:
		_reject_preset()
		return
	if not placement.visible or not incoming.has(NAMES[0]): return
	if overwrite and (id != target_slot or not confirm_button.visible): return
	if not overwrite and next_free_slot() == -1:
		_fail("操作槽位已满")
		return
	if conversion and not Saves.first_empty():
		_fail("0.05 读档位已满，请先腾出一个手动存档位", "读档位已满，未写入")
		return
	if not _replace_set(id, incoming, WriteMode.OVERWRITE if overwrite else WriteMode.NEW_SLOT): return
	if incoming_extras.is_empty():
		pending_extras.erase(id)
	else:
		pending_extras[id] = incoming_extras.duplicate(true)
	var count: int = incoming.size()
	var message: String
	if overwrite:
		message = tr("已覆盖%s（%d 个文件）。") % [tr(slot_name(id)), count]
		if id == 0:
			if _has_previous(): message += tr("已自动备份上一版本（仅一份）。")
			else: message += tr("原个人档为空，没有可恢复的上一版本。")
		else:
			message += tr("未保留内部备份。")
		if id == current_slot: current_replaced = true
	else:
		message = tr("已存入%s（%d 个文件）。") % [tr(slot_name(id)), count]
	if conversion:
		message = "0.04 已转换为 0.05。" + message + "关闭管理器后可在「读档」中继续。"
	_log("[%d] PASS %s" % [import_number, message])
	_status((tr("已覆盖") if overwrite else tr("已放入")) + tr(slot_name(id)))
	_show_result(id, message + tr("\n是否切换到这个档案？"))

# wardrobe/bar parsed from imported packages, keyed by profile slot (0..4).
# The title screen takes this once, right before it seeds the profiles into runs.
func take_pending_extras() -> Dictionary:
	var result: Dictionary = pending_extras
	pending_extras = {}
	return result

# Write imported wardrobe/bar into the freshly seeded start run of that profile.
# Returns an empty string on success, or a user-facing problem. The revision
# check keeps a concurrently changed run from being overwritten.
static func apply_profile_extras(number: int, origin: int, extras: Dictionary) -> String:
	if extras.is_empty(): return ""
	if number < 1 or number > Saves.COUNT or origin < 0 or origin > MAX_SLOT: return "附带配置无法写入新开局读档"
	var record: Dictionary = Saves.read(number)
	if not record.has("data") or not record.data.has("profile"): return "新开局读档不存在，无法写入附带配置"
	var data: Dictionary = record.data.duplicate(true)
	if int(Profile.run_slot(data)) != origin or not data.get("start", false): return "新开局读档与导入档案不符，未写入附带配置"
	for key in EXTRAS:
		if extras.has(key): data.profile[key] = (extras[key] as Dictionary).duplicate(true)
	if not Saves.Profiles.valid(data): return "附带配置与开局读档不兼容，未写入"
	if not Saves.write(number, data, record): return "附带配置写入开局读档失败"
	return ""

func _has_dialog() -> bool:
	return placement.visible or result_box.visible or delete_box.visible or restore_box.visible

func _busy(number: int) -> void:
	pending = number
	var locked: bool = number != 0 or _has_dialog()
	home.visible = not _has_dialog()
	slot_picker.disabled = locked
	manage_button.disabled = locked
	if portable_button: portable_button.disabled = locked
	var available: bool = _has_previous()
	restore_button.disabled = locked or not available
	restore_button.tooltip_text = "" if available else "个人档暂无备份"
	targets.disabled = not placement.visible
	delete_targets.disabled = not delete_box.visible
	for i in range(5):
		actions[i].disabled = locked

func _press(number: int) -> void:
	if number == 6:
		if result_box.visible:
			if must_return:
				_switch_result()
				return
			_stay_result()
		if is_instance_valid(picker):
			picker.hide()
		pending = 0
		closed.emit()
		queue_free()
		return
	if pending != 0 or _has_dialog() or number not in [1, 2, 3, 4, 5]:
		return
	if number == 1:
		roundtrip()
		return
	var saving: bool = number == 2 or number == 4
	if saving and slot_picker.get_selected_id() < RUN_BASE and not _has_files(slot_picker.get_selected_id()):
		var message := "预设档暂无养成进度，请先保存。" if slot_picker.get_selected_id() == 1 else "所选槽位为空，请先保存养成进度。"
		_fail(message, message)
		return
	alternate.hide()
	_busy(number)
	_status("请选择保存位置" if saving else "请选择存档包")
	_open_dialog(number, _first_dialog(DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)))

static func _first_dialog(native_supported: bool) -> DialogKind:
	return DialogKind.DISPLAY if native_supported else DialogKind.FILE

static func _next_dialog(kind: DialogKind, failed: bool, retried: bool) -> DialogKind:
	if not failed or retried or kind == DialogKind.EMBEDDED: return DialogKind.NONE
	return DialogKind.FILE if kind == DialogKind.DISPLAY else DialogKind.DISPLAY

func _retry_dialog() -> void:
	if pending != 0 or _has_dialog() or not alternate.visible: return
	alternate.hide()
	_status("请选择保存位置" if retry_number in [2, 4] else "请选择存档包")
	_busy(retry_number)
	_open_dialog(retry_number, DialogKind.EMBEDDED, true)

func _dialog_failed(number: int, kind: DialogKind, retried: bool) -> void:
	if pending != number or is_queued_for_deletion(): return
	var next := _next_dialog(kind, true, retried)
	if next != DialogKind.NONE:
		_open_dialog(number, next, true)
		return
	retry_number = number
	_busy(0)
	_fail("文件选择器未打开", "文件选择器未打开，请换一种方式。")
	alternate.show()
	_focus_choice(alternate)

func _open_dialog(number: int, kind: DialogKind, retried := false) -> void:
	var saving := number in [2, 4]
	var caption := tr("导出存档包") if saving else tr("选择要导入的存档包")
	var filters := PackedStringArray(["*.zip"])
	await get_tree().process_frame
	if pending != number or is_queued_for_deletion(): return
	if kind == DialogKind.DISPLAY:
		if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
			_log(tr("系统文件选择器不可用"))
			_dialog_failed(number, kind, retried)
			return
		var mode := DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if saving else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
		var err := DisplayServer.file_dialog_show(caption, "", ZIP_NAME if saving else "", false, mode, filters, _on_display)
		_log(tr("[%d] file_dialog_show 返回 %d %s") % [number, err, error_string(err)])
		if err != OK: _dialog_failed(number, kind, retried)
		return
	var native := kind == DialogKind.FILE
	_log("[%d] FileDialog.use_native_dialog=%s" % [number, native])
	if DisplayServer.get_name().to_lower() == "headless":
		_dialog_failed(number, kind, retried)
		return
	picker = FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog = native
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = filters
	if saving: picker.current_file = ZIP_NAME
	picker.title = caption
	picker.file_selected.connect(_on_file.bind(number, picker))
	picker.files_selected.connect(_on_files.bind(number, picker))
	picker.canceled.connect(_on_cancel.bind(number, picker))
	add_child(picker)
	picker.popup_centered_clamped(Vector2i(840, 560), 0.92)
	# Native dialogs can be open while the Godot Window stays hidden.
	if picker and not picker.visible and not (native and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)):
		_log(tr("FileDialog 未显示"))
		picker.queue_free()
		picker = null
		_dialog_failed(number, kind, retried)

# The optional third parameter records the filter index on Godot 4.7.
func _on_display(accepted = null, paths = null, filter_index = null) -> void:
	var number: int = pending
	_log("[%d] status=%s typeof=%d  paths=%s typeof=%d  filter_index=%s typeof=%d" % [
		number, accepted, typeof(accepted), paths, typeof(paths), filter_index, typeof(filter_index)])
	if number not in [2, 3, 4, 5] or picker != null:
		return
	if typeof(accepted) != TYPE_BOOL:
		_fail("status 类型错误")
	elif not accepted:
		_status("已取消")
		_log(tr("[%d] 用户取消") % number)
	else:
		_handle_paths(number, paths)
	_busy(0)

func _on_file(path: String, number: int, source: FileDialog) -> void:
	_log("[%d] FileDialog.file_selected  path=%s" % [number, path])
	_finish_picker(number, source, PackedStringArray([path]))

func _on_files(paths: PackedStringArray, number: int, source: FileDialog) -> void:
	_log("[%d] FileDialog.files_selected  paths=%s" % [number, paths])
	_finish_picker(number, source, paths)

func _on_cancel(number: int, source: FileDialog) -> void:
	_log(tr("[%d] FileDialog.canceled 用户取消") % number)
	_finish_picker(number, source, null)

func _finish_picker(number: int, source: FileDialog, paths: Variant) -> void:
	# Both signals may arrive in the same frame. Log both, process only once.
	if pending != number or source != picker:
		return
	picker = null
	source.queue_free()
	if paths != null:
		_handle_paths(number, paths)
	else:
		_status("已取消")
	_busy(0)

func _handle_paths(number: int, paths: Variant) -> void:
	if typeof(paths) != TYPE_PACKED_STRING_ARRAY:
		_fail(tr("paths 类型错误 ") + type_string(typeof(paths)))
	elif paths.is_empty() or paths[0].is_empty():
		_fail("选择器返回空路径")
	elif number == 2 or number == 4:
		_export_zip(paths[0], number)
	else:
		_import_zip(paths[0], number)
