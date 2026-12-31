extends RefCounted

const Build := preload("res://player/talent_build.gd")
const Progress := Build.Progress
const Session := Progress.Session
const Rooms := preload("res://factory/rooms.gd")

static func legacy_paths(origin: int) -> Dictionary:
	var talent := Progress.profile_path(Build.storage_path,origin)
	return {"progress":Progress.profile_path(Progress.storage_path,origin),"build":talent,
		"talents":talent.get_basename()+"_slots.cfg","opening":talent.get_basename()+"_terms.cfg"}

# Read old configs once, without letting a wallet upgrade write to the originals.
static func initial(origin: int, legacy := false) -> Dictionary:
	var game := Session.new(origin)
	if not legacy:
		game.files.wardrobe = {"portrait":{"pearl":false,"home_casual":false}}
		game.files.bar = {}
	else:
		var paths := legacy_paths(origin)
		for key in paths:
			var cfg := ConfigFile.new()
			var result := cfg.load(paths[key])
			if result == OK: game.files[key] = Session.pack(cfg)
			elif result != ERR_FILE_NOT_FOUND: return {}
	var prior: Session = Session.current
	Session.current = game
	var build := Build.new(origin)
	if build.progress.readable:
		game.files.progress = Session.pack(build.progress._config())
		game.files.build = Session.pack(Build._config(Build.portable(build.snapshot())))
	Session.current = prior
	return game.files if build.progress.readable else {}

static func entry(origin := 0, legacy := false) -> Dictionary:
	var files := initial(origin,legacy)
	if files.is_empty(): return {}
	var room := ""
	for key in Rooms.with("residence"):
		if Rooms.info(key).residence == "bedroom": room = key
	var data := {"start":true,"slot":origin,"id":Crypto.new().generate_random_bytes(16).hex_encode(),
		"debug":false,"time":Time.get_datetime_string_from_system(false,true),"room":room,"profile":files}
	var archive: Dictionary = files.progress.escape.archive
	if not archive.has("draw_id"): archive.draw_id = data.id
	var generation: String = files.progress.escape.get("profile_id","")
	if not generation.is_empty(): data.profile_id = generation
	return data

static func valid(data: Dictionary) -> bool:
	var files = data.get("profile")
	if not files is Dictionary or not files.has_all(["progress","build"]): return false
	for key in files:
		if key not in ["progress","build","opening","talents","wardrobe","bar"] or not files[key] is Dictionary: return false
		for section in files[key]:
			var fields = files[key][section]
			if not section is String or not fields is Dictionary: return false
			for field in fields:
				if not field is String or field.is_empty(): return false
	if files.has("wardrobe"):
		var outfit = files.wardrobe.get("portrait")
		if not outfit is Dictionary or not outfit.get("home_casual") is bool or outfit.get("pearl") not in [false,true,"skin"]: return false
		if not outfit.get("suit_black",false) is bool: return false
		for field in ["iron_skin","home_skin","health_skin"]:
			if not outfit.get(field,&"") is StringName: return false
	if not files.progress.get("escape") is Dictionary or not files.progress.escape.has_all(["archive","credit","tapes","settlements"]): return false
	if not files.build.get("build") is Dictionary or not files.build.build.get("points") is Vector3i: return false
	var cfg := ConfigFile.new()
	Session.unpack(cfg,files.progress)
	return Progress.config_problem(cfg).is_empty() and cfg.get_value("escape","profile_id","") == data.get("profile_id","")
