extends ColorRect

signal closed
signal slot_changed(slot: int)

enum WriteMode { NEW_SLOT, OVERWRITE, RESTORE_PERSONAL }
const MAX_SLOT := 4
const PREVIOUS_DIR := "user://save_backups/personal_previous/"
const FULL_MESSAGE := "3 个操作槽位（槽位 2–4）已满：请先删除一个槽位，或选择覆盖。"
const ROOT := "user://save_transfer/"
const ZIP_NAME := "save_transfer.zip"
const MAX_BYTES := 64 * 1024 * 1024
const NAMES := ["g2_escape_progress.cfg", "g2_talents.cfg", "g2_talents_slots.cfg", "g2_talents_terms.cfg"]
const PRESET := ["g2_escape_progress_preset.cfg", "g2_talents_preset.cfg", "g2_talents_preset_slots.cfg", "g2_talents_preset_terms.cfg"]
const CAPTIONS := [
	"1 本地 ZIP 自检", "2 导出选中槽位（系统保存框）", "3 导入存档包（系统打开框）",
	"4 导出选中槽位（FileDialog 原生）", "5 导入存档包（FileDialog 原生）", "6 关闭",
]
const NOTE := "存档管理 · 中文往返校验\n"
var face: Font
var console := RichTextLabel.new()
var actions: Array[Button] = []
var picker: FileDialog
var slot_picker: OptionButton
var base_prefix: String = "user://g2_"
var current_slot: int = 0
var pending: int = 0
var log_error: bool = false
var placement := VBoxContainer.new()
var package_label := Label.new()
var confirm_label := Label.new()
var targets := OptionButton.new()
var new_button: Button
var overwrite_button: Button
var confirm_button: Button
var cancel_button: Button
var incoming: Dictionary = {}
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
var must_return: bool = false
var current_replaced: bool = false
var manage_button: Button
var delete_box := VBoxContainer.new()
var delete_label: Label
var delete_targets := OptionButton.new()
var delete_button: Button
var delete_cancel: Button
var delete_slot: int = -1
var delete_snapshot: Dictionary = {}
var delete_runs: Dictionary = {}

func setup(font: Font, prefix: String = "user://g2_", selected: int = 0) -> void:
	face = font
	base_prefix = "user://g2_" if prefix.is_empty() else prefix
	current_slot = selected if selected >= 0 and selected <= MAX_SLOT else 0

static func slot_name(id: int) -> String:
	if id == 0: return "个人档"
	if id == 1: return "预设档"
	return "槽位 %d" % id

static func slot_files(prefix: String, id: int) -> Array[String]:
	var result: Array[String] = []
	if id < 0 or id > MAX_SLOT: return result
	if prefix.is_empty(): prefix = "user://g2_"
	var folder: String = prefix.get_base_dir()
	if id >= 2: folder = folder.path_join("slot%d" % id)
	for key in (PRESET if id == 1 else NAMES):
		result.append(folder.path_join(prefix.get_file() + String(key).trim_prefix("g2_")))
	return result

func saves_root() -> String:
	return base_prefix.get_base_dir()

func list_slots() -> Array[int]:
	var ids: Array[int] = [0, 1]
	for folder in DirAccess.get_directories_at(saves_root()):
		if not folder.begins_with("slot") or folder.length() > 6: continue
		var id: int = folder.substr(4).to_int()
		if id >= 2 and id <= MAX_SLOT and folder == "slot%d" % id and FileAccess.file_exists(slot_files(base_prefix, id)[0]):
			ids.append(id)
	ids.sort()
	return ids

func next_free_slot() -> int:
	var root_dir: DirAccess = DirAccess.open(saves_root())
	if not root_dir: return -1
	for id in range(2, MAX_SLOT + 1):
		var name: String = "slot%d" % id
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
	var caption: String = slot_name(id)
	if id < 0 or id > MAX_SLOT: return caption
	var path: String = slot_files(prefix, id)[0]
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path) != OK:
		return caption + " · 空"
	var credit = cfg.get_value("escape", "credit", 0) if cfg.has_section_key("escape", "credit") else null
	if not credit is int: return caption + " · 空"
	var level: int = 1 + floori(maxi(0, credit) / 1000.0)
	return "%s · Lv.%d" % [caption, level]

func _populate(menu: OptionButton, for_overwrite: bool) -> void:
	menu.clear()
	menu.add_theme_font_override("font", face)
	menu.add_theme_font_size_override("font_size", 22)
	menu.custom_minimum_size = Vector2(325, 50)
	var popup: PopupMenu = menu.get_popup()
	popup.add_theme_font_override("font", face)
	popup.add_theme_font_size_override("font_size", 22)
	popup.add_theme_constant_override("v_separation", 14)
	popup.max_size = Vector2i(600, 560)
	var deleting: bool = menu == delete_targets
	if for_overwrite:
		menu.add_item("选择删除目标…" if deleting else "选择要覆盖的槽位", 100)
		menu.set_item_disabled(0, true)
	for id in list_slots():
		if for_overwrite and id == 1: continue
		if deleting and id < 2: continue
		var caption: String = slot_caption(base_prefix, id)
		if id == current_slot: caption += " · 当前"
		menu.add_item(caption, id)
		if not for_overwrite and id == current_slot: menu.select(menu.item_count - 1)
	if for_overwrite: menu.select(0)

func _choice(row: HBoxContainer, caption: String, handler: Callable, tint: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(160, 60)
	button.add_theme_font_override("font", face)
	button.add_theme_font_size_override("font_size", 23)
	button.add_theme_color_override("font_color", Color(tint))
	button.pressed.connect(handler)
	row.add_child(button)
	return button

func _make_placement(layout: VBoxContainer) -> void:
	layout.add_child(placement)
	placement.hide()
	for message in [package_label, confirm_label]:
		message.add_theme_font_override("font", face)
		message.add_theme_font_size_override("font_size", 20)
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.add_theme_color_override("font_color", Color("#ffdda0"))
		placement.add_child(message)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	placement.add_child(row)
	new_button = _choice(row, "放入新槽位（推荐）", _place_new, "#83eed1")
	overwrite_button = _choice(row, "覆盖老存档…", _choose_overwrite, "#ffdda0")
	targets.allow_reselect = true
	targets.item_selected.connect(_on_target_selected)
	row.add_child(targets)
	confirm_button = _choice(row, "确认覆盖", _confirm_overwrite, "#ffa2aa")
	cancel_button = _choice(row, "取消", _cancel_import, "#dbe4ff")

func _message_label(parent: VBoxContainer, tint: String) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", 21)
	label.add_theme_color_override("font_color", Color(tint))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _make_management(layout: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 18)
	layout.add_child(bar)
	manage_button = _choice(bar, "管理槽位…", _manage_slots, "#ffdda0")
	restore_button = _choice(bar, "恢复个人档上一版本…", _request_restore, "#83eed1")
	_label(bar, "槽位 2–4 覆盖、删除均无备份，请先导出。", 20, "#ffdda0")
	layout.add_child(delete_box)
	delete_box.hide()
	delete_label = _message_label(delete_box, "#ffdda0")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	delete_box.add_child(row)
	delete_targets.allow_reselect = true
	delete_targets.item_selected.connect(_select_delete)
	row.add_child(delete_targets)
	delete_button = _choice(row, "确认永久删除", _confirm_delete, "#ffa2aa")
	delete_cancel = _choice(row, "取消", _cancel_delete, "#dbe4ff")

func _make_restore(layout: VBoxContainer) -> void:
	layout.add_child(restore_box)
	restore_box.hide()
	restore_label = _message_label(restore_box, "#ffdda0")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	restore_box.add_child(row)
	restore_confirm = _choice(row, "确认恢复", _confirm_restore, "#ffa2aa")
	restore_cancel = _choice(row, "取消", _cancel_restore, "#dbe4ff")

func _has_previous() -> bool:
	return FileAccess.file_exists(PREVIOUS_DIR.path_join(NAMES[0]))

func _previous_paths() -> Array[String]:
	var paths: Array[String] = []
	for key in NAMES: paths.append(PREVIOUS_DIR.path_join(key))
	return paths

func _request_restore() -> void:
	if pending != 0 or _has_dialog(): return
	if not _has_previous():
		_log("没有个人档上一版本备份")
		_busy(0)
		return
	restore_snapshot = _file_state(_previous_paths(), true)
	if not restore_snapshot.has(NAMES[0]) or restore_snapshot.values().has(""):
		_fail("个人档上一版本备份不可读或单文件超过 64 MiB")
		return
	restore_label.text = "将用上一版本备份覆盖当前个人档（%d 个文件）。当前个人档不会另存为备份。\n恢复前请先导出当前个人档。备份中缺少的可选文件将从个人档移除，备份本身保持不变。" % restore_snapshot.size()
	restore_box.show()
	_busy(0)
	restore_cancel.grab_focus()

func _cancel_restore() -> void:
	if not restore_box.visible: return
	restore_box.hide()
	restore_snapshot = {}
	_busy(0)
	if restore_button.disabled: actions[0].grab_focus()
	else: restore_button.grab_focus()

func _confirm_restore() -> void:
	if not restore_box.visible or pending != 0 or result_box.visible or placement.visible or delete_box.visible: return
	var paths: Array[String] = _previous_paths()
	if not _has_previous() or _file_state(paths, true) != restore_snapshot:
		_fail("上一版本备份已变化，未恢复。请重新确认。")
		_cancel_restore()
		return
	var contents: Dictionary = {}
	for i in NAMES.size():
		if not restore_snapshot.has(NAMES[i]): continue
		var bytes = _read(paths[i])
		if bytes == null or _sha(bytes) != restore_snapshot[NAMES[i]]:
			_fail("备份读取或校验失败 " + NAMES[i])
			return
		contents[NAMES[i]] = bytes
	if not _valid_contents(contents): return
	if not _replace_set(0, contents, WriteMode.RESTORE_PERSONAL): return
	if current_slot == 0: current_replaced = true
	var message: String = "已恢复个人档上一版本（%d 个文件）。备份保持不变。" % contents.size()
	_log("[restore] PASS " + message)
	_show_result(0, message)
	switch_button.text = "切换到个人档"

func _make_result(layout: VBoxContainer) -> void:
	layout.add_child(result_box)
	result_box.hide()
	result_label = _message_label(result_box, "#dbe4ff")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	result_box.add_child(row)
	switch_button = _choice(row, "切换到该槽位", _switch_result, "#83eed1")
	stay_button = _choice(row, "留在当前档", _stay_result, "#dbe4ff")

func _show_result(id: int, message: String, forced: bool = false) -> void:
	_reset_placement()
	imported_slot = id
	must_return = forced
	result_label.text = message
	switch_button.text = "切回个人档" if forced else "切换到该槽位"
	stay_button.visible = not forced
	result_box.show()
	_busy(0)
	switch_button.grab_focus()

func _switch_result() -> void:
	if not result_box.visible or imported_slot < 0: return
	var destination: int = imported_slot
	_reset_placement()
	slot_changed.emit(destination)

func _stay_result() -> void:
	if not result_box.visible or must_return: return
	_reset_placement()
	_populate(slot_picker, false)
	actions[0].grab_focus()

func _ready() -> void:
	if not face:
		face = ThemeDB.fallback_font
	color = Color("#10162a")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 26)
	layout.add_theme_constant_override("separation", 10)
	_label(layout, "存档管理    /    %s    Godot %s" % [OS.get_name(), Engine.get_version_info()["string"]], 30, "#fff0c2")
	var features := "FEATURE_NATIVE_DIALOG_FILE = %s      MIME = %s      EXTRA = %s" % [
		DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE),
		DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE_MIME),
		DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE_EXTRA)]
	_label(layout, features, 22, "#8ce2e1")
	_label(layout, "共 5 个档案 · 预设档仅可导出 · 个人档覆盖前仅保留上一版", 21, "#dbe4ff")
	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 12)
	layout.add_child(slot_row)
	_label(slot_row, "导出槽位", 22, "#ffdda0")
	slot_picker = OptionButton.new()
	slot_row.add_child(slot_picker)
	_populate(slot_picker, false)
	_label(slot_row, "每次导出一个槽位    当前游戏档案 · " + slot_name(current_slot), 21, "#dbe4ff")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	layout.add_child(grid)
	for i in CAPTIONS.size():
		var button := Button.new()
		button.text = CAPTIONS[i]
		button.custom_minimum_size.y = 66
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_override("font", face)
		button.add_theme_font_size_override("font_size", 24)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color({"normal": "#293b60" if i < 3 else "#393960", "hover": "#405780", "pressed": "#52679d", "disabled": "#202942"}[state])
			style.set_corner_radius_all(10)
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(_press.bind(i + 1))
		grid.add_child(button)
		actions.append(button)
	_make_management(layout)
	_make_placement(layout)
	_make_restore(layout)
	_make_result(layout)
	_busy(0)
	console.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console.add_theme_font_override("normal_font", face)
	console.add_theme_font_size_override("normal_font_size", 21)
	console.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	console.scroll_following = true
	console.selection_enabled = true
	layout.add_child(console)
	actions[0].grab_focus()
	var err := DirAccess.make_dir_recursive_absolute(ROOT)
	if err != OK:
		_log("FAIL 创建临时目录 " + error_string(err))
	_log("%s Godot %s  %s" % [OS.get_name(), Engine.get_version_info()["string"], features])
	_log("导入成功后先停在结果页，由你选择是否切换槽位。仅导入可信存档包。")

func _label(parent: Control, caption: String, points: int, tint: String) -> void:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", Color(tint))
	parent.add_child(label)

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
		console.add_text(Time.get_time_string_from_system() + "  FAIL 无法追加 panel.log\n")

func _scroll_end() -> void:
	var bar := console.get_v_scroll_bar()
	bar.value = bar.max_value

func _fail(reason: String) -> bool:
	_log("FAIL  " + reason)
	return false

func _sha(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not data.is_empty(): ctx.update(data)
	return ctx.finish().hex_encode()

func _manifest(kind: String) -> PackedByteArray:
	var text := "type=%s\ngame=0.04\n" % kind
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
			return _fail("打包 %s %s" % [key, error_string(err)])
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
		_fail("文件长度未知或超过上限 64 MiB：%d" % length)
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
	_log("[1] 本地 ZIP 往返自检")
	var err := DirAccess.make_dir_recursive_absolute(ROOT)
	if err != OK:
		return _fail("创建目录 " + error_string(err))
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
	_log("条目 " + str(names))
	var seen := {}
	for key in names:
		# ZIPPacker auto-creates directory entries (e.g. "payload/") for nested paths.
		if key.ends_with("/"):
			continue
		var content := reader.read_file(key)
		if seen.has(key) or entries.get(key) != content or (key == "payload/说明.txt" and content.get_string_from_utf8() != NOTE):
			reader.close()
			return _fail("条目重复或内容不符 " + key)
		seen[key] = true
	reader.close()
	if seen.size() != entries.size():
		return _fail("ZIP 条目缺失")
	_log("[1] PASS  %d 个文件（另有 %d 个目录项），二进制 %d B，中文 UTF-8 一致，ZIP %d B  sha256=%s" % [seen.size(), names.size() - seen.size(), sample.size(), data.size(), _sha(data)])
	return true

func _export_zip(path: String, number: int) -> bool:
	if _has_dialog(): return false
	_log("[%d] 导出 path=%s" % [number, path])
	# Android SAF document IDs need not contain a filename or extension.
	if not path.begins_with("content://"):
		if not path.to_lower().ends_with(".zip") or not path.is_absolute_path() or path.begins_with("res://"):
			return _fail("仅允许保存到系统文档 URI 或 .zip 绝对路径")
	var id: int = slot_picker.get_selected_id()
	if id not in list_slots(): return _fail("导出槽位不存在")
	_log("[%d] 导出 %s" % [number, slot_name(id)])
	var entries: Dictionary = {}
	var files: Dictionary = {}
	var sources: Array[String] = slot_files(base_prefix, id)
	for i in NAMES.size():
		if not FileAccess.file_exists(sources[i]): continue
		var cfg = _read(sources[i])
		if cfg == null: return false
		entries[NAMES[i]] = cfg
		files[NAMES[i]] = {"size": cfg.size(), "sha256": _sha(cfg)}
		_log("  + %s  %d B" % [NAMES[i], cfg.size()])
	if files.is_empty(): return _fail(slot_name(id) + " 为空，没有可导出的文件")
	if not entries.has(NAMES[0]): _log("警告：缺少养成进度文件，本包无法直接导入")
	var manifest: Dictionary = {
		"format": 1, "game": "0.04", "source_slot": id, "source_slot_name": slot_name(id),
		"exported_at": Time.get_datetime_string_from_system(), "godot": Engine.get_version_info()["string"],
		"os": OS.get_name(), "files": files,
	}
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
	_log("源 ZIP %d 条目 %s  %d B  sha256=%s" % [entries.size(), entries.keys(), data.size(), digest])
	if not _write(path, data):
		return false
	_log("写入已关闭，file_exists=%s  get_size=%d" % [FileAccess.file_exists(path), FileAccess.get_size(path)])
	var copy = _read(path)
	if copy == null:
		return false
	var actual := _sha(copy)
	if actual != digest or copy != data:
		return _fail("[%d] 读回不一致 %d B  sha256=%s" % [number, copy.size(), actual])
	_log("[%d] PASS  写入并读回 %d 条目  %d B  sha256=%s" % [number, entries.size(), copy.size(), actual])
	return true

func _import_zip(path: String, number: int) -> bool:
	if _has_dialog(): return false
	_reset_placement()
	_log("[%d] 读取存档包 path=%s" % [number, path])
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
		_log("ZIPReader.open 原路径 OK，%d 条目" % direct.get_files().size())
		direct.close()
	else:
		_log("ZIPReader.open 原路径失败 %s，改用 FileAccess 读取" % error_string(err))
	var digest := _sha(data)
	_log("读取 %d B  sha256=%s" % [data.size(), digest])
	var temp := ROOT + "import_copy.zip"
	if not _write(temp, data):
		return false
	if FileAccess.get_sha256(temp) != digest:
		return _fail("本地副本 SHA-256 不一致")
	var reader := ZIPReader.new()
	err = reader.open(temp)
	if err != OK:
		return _fail("ZIPReader.open 本地副本 " + error_string(err))
	var parsed: Dictionary = _validate(reader, sizes)
	reader.close()
	if parsed.is_empty(): return false
	incoming = parsed["contents"]
	import_number = number
	var detail := PackedStringArray()
	for key in incoming:
		detail.append("%s  %d B" % [key, incoming[key].size()])
	package_label.text = "包信息    %s    %s    共 %d 个文件\n%s" % [
		parsed["source"], parsed["time"], incoming.size(), "    ".join(detail)]
	_log("[%d] 校验通过，尚未写入。%s" % [number, package_label.text])
	placement.show()
	targets.hide()
	confirm_label.hide()
	confirm_button.hide()
	overwrite_button.show()
	new_button.show()
	new_button.disabled = next_free_slot() == -1
	new_button.tooltip_text = FULL_MESSAGE if new_button.disabled else ""
	_busy(0)
	if new_button.disabled:
		package_label.text += "\n" + FULL_MESSAGE
		_log(FULL_MESSAGE)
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
	return leaf in NAMES or leaf in PRESET or leaf == "manifest.json"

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
	if not (version is float or version is int) or version != 1 or meta.get("game") != "0.04": return false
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
			if role < 0 or roles.has(role):
				_fail("重复或未知的存档角色 " + leaf)
				return {}
			roles[role] = leaf
		members[leaf] = member
	if not roles.has(0):
		_fail("缺少 g2_escape_progress.cfg 或对应的预设档进度文件")
		return {}
	var contents: Dictionary = {}
	var raw: Dictionary = {}
	var meta: Dictionary = {}
	var legacy_preset: bool = false
	for leaf in members:
		var member: String = members[leaf]
		var bytes: PackedByteArray = reader.read_file(member, true)
		if bytes.size() != sizes[member]:
			_fail("解压字节数不符 " + member)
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
	if members.has("manifest.json") and not _valid_manifest(meta, raw):
		_fail("manifest.json 版本、来源、文件清单、大小或 SHA-256 不符")
		return {}
	if not _valid_contents(contents): return {}
	if not ignored.is_empty():
		var sample := PackedStringArray()
		for i in mini(ignored.size(), 5): sample.append(ignored[i].left(80))
		_log("忽略 %d 个无关文件/目录：%s%s" % [ignored.size(), ", ".join(sample), " …" if ignored.size() > 5 else ""])
	var source: String = "预设档（旧格式）" if legacy_preset else "未知来源（旧格式）"
	return {"contents": contents, "source": meta.get("source_slot_name", source),
		"time": meta.get("exported_at", "无导出时间")}

func _valid_contents(contents: Dictionary) -> bool:
	if not contents.has(NAMES[0]): return _fail("缺少养成进度文件")
	# ConfigFile may decode object/resource constructors. These profiles only store data.
	var unsafe_value := RegEx.new()
	if unsafe_value.compile("\\b(Object|Resource|SubResource|ExtResource)\\s*\\(") != OK:
		_fail("配置检查初始化失败")
		return false
	for key in contents:
		var text: String = contents[key].get_string_from_utf8()
		if text.to_utf8_buffer() != contents[key] or unsafe_value.search(text) != null:
			_fail("配置含有不支持的编码或对象 " + key)
			return false
	var cfg := ConfigFile.new()
	var progress: PackedByteArray = contents[NAMES[0]]
	if cfg.parse(progress.get_string_from_utf8()) != OK or not cfg.has_section("escape"):
		_fail("进度配置不可读或缺少 [escape] 段")
		return false
	return true

func _cancel_import() -> void:
	_log("[%d] 已取消，未写入槽位" % import_number)
	_reset_placement()
	actions[2].grab_focus()

func _reset_placement() -> void:
	imported_slot = -1
	must_return = false
	result_box.hide()
	result_label.text = ""
	incoming = {}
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
	if id == 0:
		confirm_label.text = "将覆盖个人档。覆盖前只保留一份上一版本备份（%s）。\n新备份会替换旧备份，当前为空档时会清空旧备份。槽位 2–4 无内部备份。" % PREVIOUS_DIR
	else:
		confirm_label.text = "将覆盖 %s。覆盖不保留内部备份，如需回退请先导出该槽位。" % slot_caption(base_prefix, id)
	confirm_label.text += "\n包中缺少的可选文件会从目标槽位移除。"
	confirm_label.show()
	confirm_button.show()
	cancel_button.grab_focus()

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
		_log("没有可删除的新增槽位。个人档、预设档不可删除。")
		return
	delete_label.text = "删除槽位 2–4（个人档、预设档不可删除）\n永久删除，不创建内部备份。建议先导出该槽位。"
	delete_button.hide()
	delete_box.show()
	_busy(0)
	delete_targets.grab_focus()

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
	_log("[delete] 已取消删除")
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
	delete_label.text = "将永久删除 %s 的全部槽位文件及归属它的局内存档（共 %d 个，含 .bak）。\n删除后无法恢复，不创建内部备份。建议先导出该槽位存档。个人档、预设档不受影响。" % [delete_targets.get_item_text(index), delete_runs.size()]
	if id == current_slot: delete_label.text += "    删除后须切回个人档。"
	delete_button.show()
	delete_cancel.grab_focus()

# Match each primary/backup independently. The version field at offset 4 is
# intentionally unrestricted. Only the verified Dictionary determines ownership.
func _run_owner(record: PackedByteArray) -> int:
	if record.size() < 44 or record.slice(0, 4) != "MGSV".to_ascii_buffer(): return -1
	var payload: PackedByteArray = record.slice(40)
	if _sha(payload) != record.slice(8, 40).hex_encode(): return -1
	if not payload.has_encoded_var(0, false) or payload.decode_var_size(0, false) != payload.size(): return -1
	var data = bytes_to_var(payload)
	if not data is Dictionary or not data.get("preset", false) is bool: return -1
	var id = data.get("slot", 1 if data.get("preset", false) else 0)
	if not id is int or id < 0 or id > MAX_SLOT: return -1
	return int(id)

# Keep just fingerprints for confirmation. Nothing is copied or staged.
# Even .sav and .sav.bak with the same number may belong to different slots.
func _collect_runs(id: int, report_skipped: bool) -> Dictionary:
	var matched: Dictionary = {}
	for number in range(1, 25):
		var primary: String = base_prefix + "run_%d.sav" % number
		for path in [primary, primary + ".bak"]:
			if not FileAccess.file_exists(path): continue
			var length: int = FileAccess.get_size(path)
			var record = _read(path) if length >= 44 and length <= MAX_BYTES else null
			var owner: int = -1 if record == null else _run_owner(record)
			if owner < 0:
				if report_skipped: _log("[delete] 跳过无法识别的局内存档 " + path.get_file())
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
		_fail("槽位包含额外子目录，未删除 " + folder)
		return {}
	var snapshot: Dictionary = {}
	for filename in directory.get_files():
		if OS.has_feature("windows") and directory.is_link(filename):
			_fail("槽位内存在链接，未删除 " + filename)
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

func _delete_files(files: Dictionary, removed: PackedStringArray) -> bool:
	for path in files:
		if FileAccess.get_sha256(path) != files[path]:
			return _fail("文件发生变化，停止删除 " + path)
		var err: int = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if err != OK: return _fail("删除文件失败 %s %s" % [path, error_string(err)])
		removed.append(path.get_file())
	return true

func _confirm_delete() -> void:
	if not delete_box.visible or not delete_button.visible or result_box.visible: return
	var id: int = delete_slot
	if id < 2 or id > MAX_SLOT or id != delete_targets.get_selected_id() or id not in list_slots() or delete_snapshot.is_empty():
		_fail("删除目标无效或已变化，请重新选择")
		return
	var progress: String = slot_files(base_prefix, id)[0]
	if not FileAccess.file_exists(progress) or _slot_snapshot(id) != delete_snapshot or _collect_runs(id, true) != delete_runs:
		_fail("确认期间存档发生变化，未删除。请重新选择目标并核对数量。")
		_reset_delete()
		_populate(slot_picker, false)
		return
	var removed_runs := PackedStringArray()
	var removed_files := PackedStringArray()
	var success: bool = _delete_files(delete_runs, removed_runs) and _delete_files(delete_snapshot, removed_files)
	if success:
		var err: int = DirAccess.remove_absolute(ProjectSettings.globalize_path(progress.get_base_dir()))
		if err != OK: success = _fail("删除槽位目录失败 " + error_string(err))
	_reset_delete()
	_populate(slot_picker, false)
	if not removed_runs.is_empty(): _log("[delete] 已删除局内存档 " + ", ".join(removed_runs))
	var message: String = "已删除 %s，同时删除局内存档 %d 个（无备份）" % [slot_name(id), removed_runs.size()]
	if success:
		_log("[delete] PASS " + message)
	else:
		message = "%s 删除未完成。已永久删除槽位文件 %d 个、局内存档 %d 个（无备份）。" % [slot_name(id), removed_files.size(), removed_runs.size()]
		_fail(message)
	if id == current_slot and not FileAccess.file_exists(progress):
		_show_result(0, message + "\n当前档已不存在，请切回个人档。", true)
	else:
		manage_button.grab_focus()

func _mkdir(path: String) -> bool:
	var err: int = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	if err != OK: return _fail("创建目录 %s %s" % [path, error_string(err)])
	return true

func _verify_write(path: String, bytes: PackedByteArray) -> bool:
	if not _write(path, bytes): return false
	if _read(path) != bytes: return _fail("写后校验失败 " + path)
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

func _clear_previous() -> bool:
	# This is the only directory whose files can be cleared by the backup code.
	if OS.has_feature("windows"):
		var home: DirAccess = DirAccess.open("user://")
		if not home or (home.dir_exists("save_backups") and home.is_link("save_backups")):
			return _fail("备份根目录不可用或为链接")
		var parent: DirAccess = DirAccess.open("user://save_backups") if home.dir_exists("save_backups") else null
		if parent and parent.dir_exists("personal_previous") and parent.is_link("personal_previous"):
			return _fail("备份目录为链接，未清理")
	if not DirAccess.dir_exists_absolute(PREVIOUS_DIR):
		if FileAccess.file_exists(PREVIOUS_DIR.trim_suffix("/")): return _fail("备份路径被文件占用")
		return true
	var directory: DirAccess = DirAccess.open(PREVIOUS_DIR)
	if not directory: return _fail("无法打开个人档备份目录")
	directory.include_hidden = true
	var files: PackedStringArray = directory.get_files()
	if not directory.get_directories().is_empty(): return _fail("上一版本目录含有子目录，已停止覆盖")
	for filename in files:
		if OS.has_feature("windows") and directory.is_link(filename): return _fail("上一版本目录含有链接，已停止覆盖")
	# Retire the progress file first so a partial copy cannot be offered for restore.
	if files.has(NAMES[0]):
		files.remove_at(files.find(NAMES[0]))
		files.insert(0, NAMES[0])
	for filename in files:
		var path: String = PREVIOUS_DIR.path_join(filename)
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			return _fail("无法清理上一版本文件 " + filename)
	return true

func _backup_personal(expected: Dictionary) -> bool:
	var paths: Array[String] = slot_files(base_prefix, 0)
	if not _clear_previous(): return false
	if not expected.has(NAMES[0]):
		_log("原个人档无进度文件，未保留上一版本。")
		return true
	if not _mkdir(PREVIOUS_DIR): return false
	for i in range(NAMES.size() - 1, -1, -1):
		var key: String = NAMES[i]
		if not expected.has(key): continue
		var bytes = _read(paths[i])
		if bytes == null or _sha(bytes) != expected[key]:
			return _fail("个人档已变化或读取失败，取消覆盖 " + key)
		var destination: String = PREVIOUS_DIR.path_join(key)
		if not _verify_write(destination, bytes):
			_remove(destination)
			return _fail("上一版本备份失败，未覆盖个人档")
	if _file_state(_previous_paths()) != expected:
		_remove(PREVIOUS_DIR.path_join(NAMES[0]))
		return _fail("上一版本备份不完整，未覆盖个人档")
	_log("已读回核对个人档上一版本 " + PREVIOUS_DIR)
	return true

func _move(src: String, dst: String) -> bool:
	var err: int = DirAccess.rename_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(dst))
	if err != OK: return _fail("重命名 %s → %s %s" % [src, dst, error_string(err)])
	return true

func _remove(path: String) -> void:
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
		_log("清理失败，请检查 " + path)

# All imports and restores share a single write gate. Destinations are derived
# here, never from a ZIP, a backup filename or an OptionButton index.
func _replace_set(id: int, contents: Dictionary, mode: WriteMode) -> bool:
	if id == 1: return _fail("预设档不可覆盖")
	if id < 0 or id > MAX_SLOT or not contents.has(NAMES[0]): return _fail("写入目标或进度文件无效")
	var paths: Array[String] = slot_files(base_prefix, id)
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
				success = _fail("目标已变化，停止写入 " + path)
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
				success = _fail("目标读回不一致 " + path)
				break
	if success:
		for old in previous.values(): _remove(old)
	else:
		for path in installed: _remove(path)
		for path in previous:
			if not _move(previous[path], path): _log("回滚失败，请保留原文件 " + previous[path])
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
	if not _replace_set(id, incoming, WriteMode.OVERWRITE if overwrite else WriteMode.NEW_SLOT): return
	var count: int = incoming.size()
	var message: String
	if overwrite:
		message = "已覆盖%s（%d 个文件）。" % [slot_name(id), count]
		if id == 0:
			if _has_previous(): message += "上一版本已备份到 %s（仅一份）。" % PREVIOUS_DIR
			else: message += "原个人档为空，没有可恢复的上一版本。"
		else:
			message += "未保留内部备份。"
		if id == current_slot: current_replaced = true
	else:
		message = "已放入%s（%d 个文件），旧槽位未改动。" % [slot_name(id), count]
	_log("[%d] PASS %s" % [import_number, message])
	_show_result(id, message + "\n可先截图，再选择是否切到该槽位。")

func _has_dialog() -> bool:
	return placement.visible or result_box.visible or delete_box.visible or restore_box.visible

func _busy(number: int) -> void:
	pending = number
	var locked: bool = number != 0 or _has_dialog()
	slot_picker.disabled = locked
	manage_button.disabled = locked
	var available: bool = _has_previous()
	restore_button.disabled = locked or not available
	restore_button.tooltip_text = "" if available else "没有个人档上一版本备份"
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
	if pending != 0 or _has_dialog():
		return
	if number == 1:
		roundtrip()
		return
	var saving: bool = number == 2 or number == 4
	if saving and not _has_files(slot_picker.get_selected_id()):
		_fail("所选槽位为空，请先在游戏中保存养成进度")
		return
	_busy(number)
	var caption := "导出存档包" if saving else "选择要导入的存档包"
	var filters := PackedStringArray(["*.zip"])
	if number <= 3:
		_log("[%d] 调用 DisplayServer.file_dialog_show  %s  %s" % [number, caption, filters])
		await get_tree().process_frame
		if pending != number or is_queued_for_deletion():
			return
		var mode := DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if saving else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
		var err := DisplayServer.file_dialog_show(caption, "", ZIP_NAME if saving else "", false, mode, filters, _on_display)
		_log("[%d] file_dialog_show 返回 %d %s" % [number, err, error_string(err)])
		if err != OK and pending == number:
			_fail("系统选择器未打开")
			_busy(0)
		return
	_log("[%d] FileDialog.use_native_dialog=true  %s  %s" % [number, caption, filters])
	picker = FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog = true
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = filters
	if saving:
		picker.current_file = ZIP_NAME
	picker.title = caption
	picker.file_selected.connect(_on_file.bind(number, picker))
	picker.files_selected.connect(_on_files.bind(number, picker))
	picker.canceled.connect(_on_cancel.bind(number, picker))
	add_child(picker)
	picker.popup_centered()

# The optional third parameter records the filter index on Godot 4.7.
func _on_display(status = null, paths = null, filter_index = null) -> void:
	var number: int = pending
	_log("[%d] status=%s typeof=%d  paths=%s typeof=%d  filter_index=%s typeof=%d" % [
		number, status, typeof(status), paths, typeof(paths), filter_index, typeof(filter_index)])
	if number != 2 and number != 3:
		return
	if typeof(status) != TYPE_BOOL:
		_fail("status 类型错误")
	elif not status:
		_log("[%d] 用户取消或失败" % number)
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
	_log("[%d] FileDialog.canceled 用户取消或失败" % number)
	_finish_picker(number, source, null)

func _finish_picker(number: int, source: FileDialog, paths: Variant) -> void:
	# Both signals may arrive in the same frame. Log both, process only once.
	if pending != number or source != picker:
		return
	picker = null
	source.queue_free()
	if paths != null:
		_handle_paths(number, paths)
	_busy(0)

func _handle_paths(number: int, paths: Variant) -> void:
	if typeof(paths) != TYPE_PACKED_STRING_ARRAY:
		_fail("paths 类型错误 " + type_string(typeof(paths)))
	elif paths.is_empty() or paths[0].is_empty():
		_fail("选择器返回空路径")
	elif number == 2 or number == 4:
		_export_zip(paths[0], number)
	else:
		_import_zip(paths[0], number)
