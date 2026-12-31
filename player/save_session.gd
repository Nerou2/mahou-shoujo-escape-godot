extends RefCounted

# The active game owns its configs. Only a checkpoint crosses the disk boundary.
const MANUAL_COUNT := 24
const AUTO := MANUAL_COUNT + 1
static var current
var files: Dictionary
var origin: int
var number := 0
var revision := {}
var auto_revision := {}
var wallet_fixed := false
var play_seconds := 0.0
var save_draw := Callable()

func _init(source: int, data := {}, legacy_id := "") -> void:
	origin = source
	files = data.duplicate(true)
	play_seconds = duration(files)
	# Old saves have no lineage. Use the original snapshot ID before any Save As.
	if not legacy_id.is_empty():
		var archive: Dictionary = files.progress.escape.archive
		if not archive.has("draw_id"): archive.draw_id = legacy_id.sha256_text().left(32)

static func duration(profile: Dictionary) -> float:
	return _seconds(profile.get("progress",{}).get("escape",{}).get("play_seconds",0.0))

static func played(cfg: ConfigFile) -> float:
	return _seconds(cfg.get_value("escape","play_seconds",0.0))

static func _seconds(value: Variant) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) and value >= 0 else 0.0

static func for_origin(id: int):
	return current if current and current.origin == id else null

func matches(data: Dictionary) -> bool:
	return data.get("slot",1 if data.get("preset",false) else 0) == origin and data.get("profile") == files

func bind_slot(index: int, record: Dictionary) -> void:
	number = index
	revision = {"digest":record.digest,"backup":record.get("backup")}

static func pack(cfg: ConfigFile) -> Dictionary:
	var sections := {}
	for section in cfg.get_sections():
		var fields := {}
		for key in cfg.get_section_keys(section):
			fields[key] = cfg.get_value(section,key)
		sections[section] = fields
	return sections.duplicate(true)

static func unpack(cfg: ConfigFile, sections: Dictionary) -> void:
	var copy := sections.duplicate(true)
	for section in copy:
		for key in copy[section]:
			cfg.set_value(section,key,copy[section][key])

func read(cfg: ConfigFile, key: String) -> Error:
	if not files.has(key): return ERR_FILE_NOT_FOUND
	unpack(cfg,files[key])
	return OK

func store(key: String, cfg: ConfigFile, immediate := false) -> bool:
	if current != self: return false
	var previous := files
	files = files.duplicate()
	files[key] = pack(cfg)
	if immediate and (not save_draw.is_valid() or not save_draw.call()):
		files = previous
		return false
	return true
