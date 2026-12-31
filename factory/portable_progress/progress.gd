extends RefCounted

# Run before the title scene creates any profile instances. File names here are
# relative to the profile prefix, never paths supplied by a document provider.
const Transfer := preload("res://factory/save_transfer.gd")
const Profile := preload("res://player/escape_progress.gd")
const Slots := preload("res://factory/save_slots.gd")
const FORMAT := "moonlight.progress"
const GAME := Profile.SAVE_GAME
const MAX_DOCUMENT := 64 * 1024 * 1024
const MAX_FILE := 16 * 1024 * 1024
const INVALID := "进度文件不完整、已损坏或与当前版本不兼容。"
const STORAGE := "写入进度失败，请检查可用空间。"
const INTERRUPTED := "上次进度操作未能恢复，请保留应用数据，腾出空间后重启。"
const EMPTY := "还没有可以备份的进度。"
const NO_SLOT := "请选择第 1 至 4 栏。"

var _home: String
var _vault: String
var _prefix := Profile.SAVE_PREFIX
var _folders := {}
var _keys: Array[String] = []
var _fault := ""

func _init(home: String = "user://") -> void:
	_home = home
	_vault = home.path_join("moon_progress_g3")
	# Only names derived from the game's slot registry may reach disk.
	for id in range(Transfer.MAX_SLOT + 1):
		for path in Transfer.slot_files("user://" + Profile.SAVE_PREFIX, id):
			var key := path.get_file().trim_prefix(Profile.SAVE_PREFIX)
			if id >= 2:
				var folder := path.get_base_dir().get_file()
				_folders[folder + "_" + key] = folder
				key = folder + "_" + key
			_keys.append(key)
	_keys.append("rpg.cfg")
	for index in range(1, Slots.AUTO + 1):
		_keys.append("run_%d.sav" % index)
		_keys.append("run_%d.sav.bak" % index)
	if DirAccess.make_dir_recursive_absolute(_vault) != OK:
		_fault = STORAGE
		return
	_prefix = Profile.select_prefix(DirAccess.get_files_at(home), home).get_file()
	_recover()

func startup_error() -> String:
	return _fault

func _directory(slot: int) -> String:
	return _home if slot == 0 else _vault.path_join(str(slot))

func _file(directory: String, key: String) -> String:
	if directory != _home:
		return directory.path_join(key)
	if _folders.has(key):
		var folder: String = _folders[key]
		return directory.path_join(folder).path_join(_prefix + key.trim_prefix(folder + "_"))
	return directory.path_join(_prefix + key)

func _json(text: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(text) == OK else null

func _load_meta(directory: String) -> Dictionary:
	var path := directory.path_join("manifest.json")
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > 16384:
		return {}
	var value = _json(file.get_as_text())
	return value if _valid_meta(value) else {}

func _valid_meta(value: Variant) -> bool:
	if not value is Dictionary or value.get("format") != FORMAT or value.get("game") != GAME or value.get("schema") not in [1.0, 2.0]:
		return false
	if not value.get("label") is String or value.label.length() > 24 or not value.get("updated") is float:
		return false
	if value.updated < 0 or value.updated > 32503680000.0 or not value.get("files") is Dictionary:
		return false
	for key in value.files:
		if value.schema == 1.0 and _folders.has(key): return false
		if key not in _keys or not value.files[key] is String or value.files[key].length() != 64:
			return false
	return true

func _scan(directory: String) -> Dictionary:
	var files := {}
	var updated := 0
	for key in _keys:
		var path := _file(directory, key)
		if not FileAccess.file_exists(path):
			continue
		var digest := FileAccess.get_sha256(path)
		if digest.is_empty():
			return {}
		files[key] = digest
		updated = maxi(updated, FileAccess.get_modified_time(path))
	var meta := {"format": FORMAT, "schema": 2, "game": GAME, "label": "", "updated": updated, "files": files}
	if directory == _home:
		return meta
	var saved := _load_meta(directory)
	if saved.is_empty():
		return meta if files.is_empty() and not FileAccess.file_exists(directory.path_join("manifest.json")) else {}
	return saved if saved.files == files else {}

func _write_bytes(path: String, data: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f:
		return false
	var ok := f.store_buffer(data)
	f.flush()
	ok = ok and f.get_error() == OK and f.get_length() == data.size()
	f.close()
	return ok

func _rename(src: String, dst: String) -> bool:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(dst)) == OK

func _drop(path: String) -> bool:
	return not FileAccess.file_exists(path) or DirAccess.remove_absolute(path) == OK

func _save_meta(directory: String, meta: Dictionary) -> bool:
	var target := directory.path_join("manifest.json")
	return _write_bytes(target + ".new", JSON.stringify(meta).to_utf8_buffer()) and _rename(target + ".new", target)

# Copy/verify each file under a temporary name first. Never truncate a live
# profile on write failure. Keep unrelated user:// files out of this operation.
func _install(source: String, dest: String, meta: Dictionary) -> bool:
	if DirAccess.make_dir_recursive_absolute(dest) != OK:
		return false
	for key in _keys:
		if not meta.files.has(key) and not _drop(_file(dest, key)):
			return false
	for key in meta.files:
		var target := _file(dest, key)
		var source_path := _file(source, key)
		if FileAccess.file_exists(target) and FileAccess.get_sha256(target) == meta.files[key]:
			continue
		if dest == _home and _folders.has(key) and DirAccess.make_dir_recursive_absolute(target.get_base_dir()) != OK:
			return false
		var part := target + ".moonpart"
		if DirAccess.copy_absolute(source_path, part) != OK or FileAccess.get_sha256(part) != meta.files[key] or not _rename(part, target):
			_drop(part)
			return false
	if dest != _home and not _save_meta(dest, meta):
		return false
	var written := _scan(dest)
	return not written.is_empty() and written.files == meta.files

# The durable before-image is also the one-step undo. A remaining marker means
# the whole operation must be rolled back, even if only one rename was pending.
func _marker() -> String:
	return _vault.path_join("pending")

func _undo_image() -> Dictionary:
	var data := _load_meta(_vault.path_join("before"))
	if data.is_empty() or not data.get("target") is float or data.target not in [0.0, 1.0, 2.0, 3.0, 4.0]:
		return {}
	if data.get("prefix") != Profile.SAVE_PREFIX or not data.get("after") is Dictionary:
		return {}
	return data

func _recover() -> void:
	if not FileAccess.file_exists(_marker()):
		return
	_fault = INTERRUPTED
	var before := _undo_image()
	if before.is_empty():
		return
	var source := _vault.path_join("before")
	if _scan(source).is_empty():
		return
	_prefix = before.prefix
	if _install(source, _directory(int(before.target)), before) and _drop(_marker()):
		_fault = ""
		_drop(source.path_join("manifest.json"))

func can_undo() -> bool:
	if not _fault.is_empty():
		return false
	var before := _undo_image()
	if before.is_empty() or before.prefix != _prefix or _scan(_vault.path_join("before")).is_empty():
		return false
	var now := _scan(_directory(int(before.target)))
	return not now.is_empty() and now.files == before.after and now.label == before.get("next_label", "")

func undo() -> String:
	if not can_undo():
		return "没有可撤销的操作，或进度已发生变化。"
	if not _write_bytes(_marker(), PackedByteArray([1])):
		return STORAGE
	_recover()
	return _fault

func _replace(slot: int, source: String, meta: Dictionary) -> String:
	if not _fault.is_empty():
		return _fault
	var dest := _directory(slot)
	var before := _scan(dest)
	if before.is_empty():
		return "原有进度读取失败，已停止操作。"
	if slot == 0 and meta.schema == 1:
		for key in before.files:
			if _folders.has(key):
				return "旧版备份不包含额外档案。为保留现有档案，已取消导入。"
	before["target"] = slot
	before["prefix"] = _prefix
	before["after"] = meta.files
	before["next_label"] = meta.label if slot > 0 else ""
	if not _install(dest, _vault.path_join("before"), before):
		return STORAGE
	if not _write_bytes(_marker(), PackedByteArray([1])):
		return STORAGE
	if _install(source, dest, meta) and _drop(_marker()):
		return ""
	_recover()
	return STORAGE if _fault.is_empty() else _fault

func _read_bytes(path: String) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > MAX_FILE:
		return PackedByteArray()
	return f.get_buffer(f.get_length())

# ConfigFile supports object and resource constructors. Block these tokens
# before parsing, including forms with whitespace/comments before a bracket.
func _config(bytes: PackedByteArray) -> ConfigFile:
	if bytes.size() > 8 * 1024 * 1024 or bytes.has(0):
		return null
	var raw := bytes.get_string_from_utf8()
	if raw.to_utf8_buffer() != bytes:
		return null
	for reserved in ["Object", "Resource", "Callable", "Signal", "RID", "InputEvent"]:
		if raw.contains(reserved):
			return null
	var cfg := ConfigFile.new()
	return cfg if cfg.parse(raw) == OK else null

func _valid_progress(cfg: ConfigFile) -> bool:
	var amount = cfg.get_value("escape", "credit", -1)
	if not amount is int or amount < 0 or amount > Profile.LIMIT:
		return false
	for key in ["awards", "tapes", "tape_awards", "archive", "settlements"]:
		if not cfg.get_value("escape", key, {}) is Dictionary:
			return false
	var rows: Array = cfg.get_value("escape", "tape_awards", {}).values()
	rows.append(cfg.get_value("escape", "tapes", {}))
	for row in rows:
		if not row is Dictionary:
			return false
		for count in row.values():
			if not count is int or count < 0:
				return false
	if cfg.has_section_key("escape", "archive"):
		var pool = Profile.Pool
		var archive: Dictionary = cfg.get_value("escape", "archive")
		if not archive.has("common_vouchers"):
			archive.common_vouchers = 0
		if not archive.has("santa_hat"):
			archive.santa_hat = pool.Hat.UNCLAIMED
		return pool.valid(archive)
	return true

func _valid_file(key: String, data: PackedByteArray, path: String) -> bool:
	if key == "rpg.cfg":
		var index := _config(data)
		return index != null and index.has_section("sources")
	if key.ends_with(".cfg"):
		# Deleting the last saved preset writes an empty ConfigFile.
		var leaf := key.trim_prefix(str(_folders[key]) + "_") if _folders.has(key) else key
		var group := "escape" if leaf.begins_with("escape_") else "build"
		if key.ends_with("_slots.cfg"):
			group = "talents"
		elif key.ends_with("_terms.cfg"):
			group = "opening"
		if data.is_empty() and group in ["talents", "opening"]:
			return true
		var cfg := _config(data)
		if not cfg or not cfg.has_section(group):
			return false
		if group == "escape":
			return _valid_progress(cfg)
		if group == "build":
			return cfg.get_value(group, "points", null) is Vector3i
		return true
	return Slots._read(path).has("data")

func _check(source: String, meta: Dictionary) -> String:
	if meta.is_empty():
		return INVALID
	if meta.files.is_empty():
		return EMPTY
	for key in meta.files:
		var path := _file(source, key)
		var data := _read_bytes(path)
		if data.is_empty() and meta.files[key] != "".sha256_text():
			return INVALID
		if not _valid_file(key, data, path):
			return tr("进度文件异常或版本不兼容（%s）。") % key
	return ""

func backup(slot: int, label: String = "") -> String:
	if slot < 1 or slot > 4:
		return NO_SLOT
	var meta := _scan(_home)
	var err := _check(_home, meta)
	if not err.is_empty():
		return err
	meta.label = label.strip_edges().left(24)
	if meta.label.is_empty():
		meta.label = _load_meta(_directory(slot)).get("label", "")
	meta.updated = int(Time.get_unix_time_from_system())
	return _replace(slot, _home, meta)

func restore(slot: int) -> String:
	if slot < 1 or slot > 4:
		return NO_SLOT
	var source := _directory(slot)
	var meta := _scan(source)
	var err := _check(source, meta)
	return _replace(0, source, meta) if err.is_empty() else err

func erase(slot: int) -> String:
	if slot < 1 or slot > 4:
		return NO_SLOT
	var meta := _scan(_directory(slot))
	if meta.is_empty() or meta.files.is_empty():
		return "没有可删除的备份。"
	meta.files = {}
	meta.label = ""
	meta.updated = 0
	return _replace(slot, "", meta)

func _points(directory: String, files: Dictionary) -> String:
	var preset := not files.has("escape_progress.cfg") and not files.has("talents.cfg")
	var suffix := "_preset.cfg" if preset else ".cfg"
	var progress := "escape_progress" + suffix
	var build := "talents" + suffix
	if not files.has(progress) and not files.has(build):
		return "天赋点未知"
	var credit := Profile.STARTER_LEVELS * Profile.PER_LEVEL if preset else 0
	if files.has(progress):
		var cfg := _config(_read_bytes(_file(directory, progress)))
		if not cfg:
			return "天赋点未知"
		var amount = cfg.get_value("escape", "credit", -1)
		if not amount is int or amount < 0 or amount > Profile.LIMIT:
			return "天赋点未知"
		credit = amount
	var total := Profile.INITIAL + floori(float(credit) / Profile.PER_LEVEL)
	var title := tr("预设天赋" if preset else "天赋")
	if not files.has(build):
		return tr("%s %d 点") % [title, total]
	var talents := _config(_read_bytes(_file(directory, build)))
	if not talents:
		return "天赋点未知"
	var xyz = talents.get_value("build", "points", null)
	var bonus = talents.get_value("build", "exchanged", 0)
	var extra = talents.get_value("build", "extra_slots", 0)
	var spells = talents.get_value("build", "extra_spell_slots", 0)
	if not xyz is Vector3i or not bonus is int or not extra is int or not spells is int:
		return "天赋点未知"
	if xyz != xyz.clampi(0, 10) or bonus < 0 or bonus > 5 or extra < 0 or extra > 51 or spells < 0 or spells > 3:
		return "天赋点未知"
	total = mini(total + bonus, Profile.MAXIMUM)
	var remaining: int = total - xyz.x - xyz.y - xyz.z - mini(extra, 15) - 2 * spells
	return tr("%s %d 点 · 剩余 %d 点") % [title, total, remaining] if remaining >= 0 else "天赋点未知"

func summary(slot: int = 0) -> Dictionary:
	var title := "当前进度" if slot == 0 else tr("备份 %d") % slot
	var result := {"exists": false, "name": title, "points": "", "time": "", "detail": "空栏位" if slot else "暂无进度"}
	if slot < 0 or slot > 4:
		result.detail = NO_SLOT
		return result
	var directory := _directory(slot)
	var files := {}
	var updated := 0
	if slot == 0:
		for key in _keys:
			var path := _file(directory, key)
			if FileAccess.file_exists(path):
				files[key] = true
				updated = maxi(updated, FileAccess.get_modified_time(path))
	else:
		var meta := _load_meta(directory)
		if meta.is_empty():
			if FileAccess.file_exists(directory.path_join("manifest.json")):
				result.detail = "备份异常"
			return result
		files = meta.files
		updated = int(meta.updated)
		if not meta.label.is_empty():
			result.name = meta.label
	if files.is_empty():
		return result
	var count := 0
	for index in range(1, Slots.AUTO + 1):
		if files.has("run_%d.sav" % index) or files.has("run_%d.sav.bak" % index):
			count += 1
	result.exists = true
	result.points = _points(directory, files)
	result.detail = tr("局内存档 %d 个") % count
	if files.has("talents_preset.cfg") or files.has("escape_progress_preset.cfg"):
		result.detail += tr(" · 含预设档")
	var extra := 0
	for id in range(2, Transfer.MAX_SLOT + 1):
		if files.has((Profile.SLOT_FOLDER % id) + "_escape_progress.cfg"): extra += 1
	if extra: result.detail += tr(" · 额外档案 %d 个") % extra
	var local_epoch := updated + int(Time.get_time_zone_from_system().bias) * 60
	result.time = Time.get_datetime_string_from_unix_time(local_epoch, true).left(16)
	return result

# Standard JSON, with one member per line to bound memory on phones. Preserve
# this framing in the SAF copy. The original manifest never supplies paths.
func export_file(path: String) -> String:
	if not _fault.is_empty():
		return _fault
	var meta := _scan(_home)
	var err := _check(_home, meta)
	if not err.is_empty():
		return err
	var tmp := path + ".moonpart"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if not f:
		return STORAGE
	if not f.store_line('{"manifest":' + JSON.stringify(meta) + ',"data":['):
		f.close()
		_drop(tmp)
		return STORAGE
	var index := 0
	for key in meta.files:
		index += 1
		var data := _read_bytes(_file(_home, key))
		if data.is_empty() and meta.files[key] != "".sha256_text():
			err = INVALID
			break
		var encoded := Marshalls.raw_to_base64(data) if not data.is_empty() else ""
		var line := JSON.stringify([key, encoded]) + ("," if index < meta.files.size() else "")
		if f.get_position() + line.length() + 4 > MAX_DOCUMENT:
			err = "进度包超过 64 MiB，暂时无法导出。"
			break
		if not f.store_line(line):
			err = STORAGE
			break
	if not f.store_line("]}"):
		err = STORAGE
	f.flush()
	if f.get_error() != OK:
		err = STORAGE
	f.close()
	if err.is_empty() and _rename(tmp, path):
		return ""
	_drop(tmp)
	return err if not err.is_empty() else STORAGE

func _unpack(path: String, dest: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > MAX_DOCUMENT or f.get_length() < 32:
		return INVALID
	var header := f.get_buffer(mini(16384, f.get_length()))
	if not header.has(10):
		return INVALID
	f.seek(0)
	var first := f.get_line()
	if first.length() > 16384 or not first.begins_with('{"manifest":') or not first.ends_with(',"data":['):
		return INVALID
	var meta = _json(first.trim_prefix('{"manifest":').trim_suffix(',"data":['))
	if not _valid_meta(meta) or meta.files.is_empty():
		return INVALID
	if DirAccess.make_dir_recursive_absolute(dest) != OK:
		return STORAGE
	var seen := {}
	for index in meta.files.size():
		var line := f.get_line()
		if line.length() > 22370000 or line.ends_with(",") != (index + 1 < meta.files.size()):
			return INVALID
		var entry = _json(line.trim_suffix(","))
		if not entry is Array or entry.size() != 2 or not entry[0] is String or not entry[1] is String:
			return INVALID
		var key: String = entry[0]
		if not meta.files.has(key) or seen.has(key):
			return INVALID
		seen[key] = true
		if entry[1].length() % 4 != 0:
			return INVALID
		var raw := PackedByteArray() if entry[1].is_empty() else Marshalls.base64_to_raw(entry[1])
		if raw.size() > MAX_FILE or (not entry[1].is_empty() and (raw.is_empty() or Marshalls.raw_to_base64(raw) != entry[1])):
			return INVALID
		var target := _file(dest, key)
		if not _write_bytes(target, raw):
			return STORAGE
		if FileAccess.get_sha256(target) != meta.files[key]:
			return INVALID
	if f.get_line() != "]}" or f.get_position() < f.get_length():
		return INVALID
	for key in _keys:
		if not seen.has(key) and not _drop(_file(dest, key)):
			return STORAGE
	return "" if _save_meta(dest, meta) else STORAGE

func import_file(path: String) -> String:
	if not _fault.is_empty():
		return _fault
	var stage := _vault.path_join("incoming")
	var err := _unpack(path, stage)
	if err.is_empty():
		var meta := _scan(stage)
		err = _check(stage, meta)
		if err.is_empty():
			err = _replace(0, stage, meta)
	for key in _keys:
		_drop(_file(stage, key))
	_drop(stage.path_join("manifest.json"))
	return err
