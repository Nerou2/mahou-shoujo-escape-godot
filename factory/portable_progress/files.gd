extends Node
## Godot 4.7 Android's native picker returns SAF content URIs. FileAccess can
## open those URIs directly. Never resolve them into guessed /storage paths.

signal completed(kind: String, path: String, error: String)

const MAX_BYTES := 64 * 1024 * 1024
const CHUNK := 256 * 1024
const STAGING := "user://portable_progress/picker"

var _kind := ""
var _source := ""
var _destination := ""
var _job: Thread
var _dialog: FileDialog

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func busy() -> bool:
	return not _kind.is_empty()

func request_import(kind: String) -> void:
	if kind != "progress":
		completed.emit(kind, "", "无法识别文件类型")
		return
	_choose(kind, "")

func request_export(source_path: String) -> void:
	if not source_path.begins_with("user://") or not FileAccess.file_exists(source_path):
		completed.emit("export", "", "没有可导出的进度文件")
		return
	_choose("export", source_path)

func _choose(kind: String, source: String) -> void:
	if busy():
		completed.emit(kind, "", "上一次文件操作尚未完成")
		return
	_kind = kind
	_source = source
	var saving := kind == "export"
	var title := tr("导出进度" if saving else "导入进度")
	var filename := ""
	if saving:
		filename = tr("游戏进度-") + Time.get_datetime_string_from_system(false, true).replace(":", "-") + ".json"
	if OS.has_feature("android"):
		var filters := PackedStringArray([tr("*.json;进度;application/json")]) if saving else PackedStringArray()
		var mode := DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if saving else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
		if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE) or DisplayServer.file_dialog_show(title, "", filename, false, mode, filters, _picked) != OK:
			_finish("无法打开系统文件选择器")
		return
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	_dialog.title = title
	_dialog.filters = PackedStringArray([tr("*.json;进度")])
	_dialog.current_file = filename
	_dialog.file_selected.connect(func(path: String): _picked(true, PackedStringArray([path]), 0))
	_dialog.canceled.connect(func(): _picked(false, PackedStringArray(), 0))
	add_child(_dialog)
	_dialog.popup_centered_clamped(Vector2i(880, 560), 0.94)

func _picked(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if not busy() or _job != null:
		return
	if _dialog != null:
		_dialog.queue_free()
		_dialog = null
	if not ok or paths.size() != 1 or paths[0].is_empty():
		_finish("已取消")
		return
	if OS.has_feature("android") and not paths[0].begins_with("content://"):
		_finish("请选择系统文件选择器中的本地文件")
		return
	if _kind == "export":
		_destination = paths[0]
	else:
		if DirAccess.make_dir_recursive_absolute(STAGING) != OK:
			_finish("无法创建导入目录")
			return
		_source = paths[0]
		_destination = STAGING.path_join("incoming.json")
	if ProjectSettings.globalize_path(_source) == ProjectSettings.globalize_path(_destination):
		_finish("请选择其他位置")
		return
	_job = Thread.new()
	if _job.start(_copy_file.bind(_source, _destination)) != OK:
		_job = null
		_finish("无法开始传输文件")
		return
	set_process(true)

func _process(_delta: float) -> void:
	if _job == null or _job.is_alive():
		return
	var result: Variant = _job.wait_to_finish()
	_job = null
	set_process(false)
	_finish(result if result is String else "传输中断，请重试")

func _finish(error: String) -> void:
	var kind := _kind
	var path := _source if kind == "export" else _destination
	if not error.is_empty():
		if kind != "export" and _destination.begins_with(STAGING + "/") and FileAccess.file_exists(_destination) and ProjectSettings.globalize_path(_source) != ProjectSettings.globalize_path(_destination):
			DirAccess.remove_absolute(_destination)
		path = ""
	_source = ""
	_destination = ""
	_kind = ""
	completed.emit(kind, path, error)

func _exit_tree() -> void:
	if _job != null and _job.is_started():
		_job.wait_to_finish()

static func _copy_file(source: String, destination: String) -> String:
	var input := FileAccess.open(source, FileAccess.READ)
	if input == null:
		return "无法读取文件，请先保存到手机再试"
	var length := input.get_length()
	if length <= 0:
		return "文件为空或无法读取，请重新选择"
	if length > MAX_BYTES:
		return "请选择不超过 64 MiB 的文件"
	var output := FileAccess.open(destination, FileAccess.WRITE)
	if output == null:
		return "无法写入，请检查可用空间或更换位置"
	var remaining := length
	while remaining > 0:
		var chunk := input.get_buffer(mini(remaining, CHUNK))
		if chunk.is_empty():
			return "读取中断，请重新选择文件"
		if not output.store_buffer(chunk):
			return "写入失败，请检查可用空间"
		remaining -= chunk.size()
	output.flush()
	if output.get_error() != OK or output.get_position() != length or input.get_length() != length:
		return "文件传输不完整，请重试"
	input.close()
	output.close()
	return ""
