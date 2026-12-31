extends RefCounted

const Profiles := preload("res://factory/save_profiles.gd")
const Progress := Profiles.Progress
const Session := Profiles.Session
const Pool := Progress.Pool
const Skills := Progress.Skills
const Loot := preload("res://factory_loot.gd")

# Each row covers five original levels. Quantities count individual items.
const COINS := [20,40,60,80,100,120,160,200]
const STOCK := [[3,1,0],[5,2,1],[7,3,1],[9,4,2],[11,5,2],[13,6,3],[15,7,3],[18,8,4]]
const SHARDS := [6,4,2]

# The 0.03/0.04 run timer is not a profile clock. Ties keep the first personal file.
static func source(read_run: Callable, report: Dictionary) -> ConfigFile:
	var roots := [Progress.saves_root()]
	if OS.has_feature("windows") and OS.has_feature("public_release"):
		roots = [OS.get_executable_path().get_base_dir().path_join("Saves"),"user://"]
	var best: ConfigFile
	var longest := -1.0
	var found := false
	for folder: String in roots:
		if not DirAccess.dir_exists_absolute(folder): continue
		var files := DirAccess.get_files_at(folder)
		for prefix in ["g2_","v0.03_"]:
			for origin in range(Progress.MAX_SLOT+1):
				if origin == 1: continue
				var dir := folder if not origin else folder.path_join("slot%d"%origin)
				var path := dir.path_join(prefix+"escape_progress.cfg")
				if not FileAccess.file_exists(path): continue
				found = true
				var cfg := ConfigFile.new()
				if cfg.load(path) != OK or not Progress.config_problem(cfg,true).is_empty(): continue
				var seconds := Session.played(cfg)
				if seconds > longest:
					best = cfg
					longest = seconds
			# Transitional builds stored the personal profile inside the run itself.
			for number in range(1,Session.AUTO+1):
				var name := "%srun_%d.sav"%[prefix,number]
				if name not in files and name+".bak" not in files: continue
				var data: Dictionary = read_run.call(folder.path_join(name))
				if data.get("debug") != false or Progress.run_slot(data) in [-1,1]: continue
				var cfg := ConfigFile.new()
				Session.unpack(cfg,data.profile.progress)
				var seconds := Session.played(cfg)
				if seconds > longest:
					best = cfg
					longest = seconds
	if not best and found: report.error = "旧档读取失败，原文件已保留。"
	return best

static func _stock(stock: Dictionary, band: int) -> Dictionary:
	var rows := []
	for key: String in stock:
		var item := Loot.stocked(key)
		if item:
			rows.append({"key":key,"id":key.get_slice("/",0),"grade":item.rarity-1,
				"condition":float(item.remaining_uses)/item.maximum_uses})
	rows.sort_custom(func(a,b):
		if a.condition != b.condition: return a.condition > b.condition
		return a.key < b.key)
	var left: Array = STOCK[band].duplicate()
	var result := {}
	var seen := {}
	for row in rows:
		if left[row.grade] and not seen.has(row.id):
			result[row.key] = 1
			seen[row.id] = true
			left[row.grade] -= 1
	for row in rows:
		var count: int = result.get(row.key,0)
		var extra := mini(stock[row.key]-count,left[row.grade])
		if extra > 0:
			result[row.key] = count+extra
			left[row.grade] -= extra
	return result

static func convert(cfg: ConfigFile, report: Dictionary) -> Dictionary:
	# Isolate wallet normalization from both the original file and the active game.
	var prior: Session = Session.current
	Session.current = Session.new(0,{"progress":Session.pack(cfg)})
	var old := Progress.new(0)
	Session.current = prior
	if not old.readable: return {}
	var level := old.level
	var band := floori((level-1)/5.0)
	var target := level if level <= 5 else 5+ceili((level-5)*3.0/5)
	var archive := Pool.initial()
	for key in ["skins","santa_hat","cabinet"]:
		if old.archive.has(key): archive[key] = old.archive[key]
	archive.coins = mini(old.archive.coins,COINS[band])
	archive.common_vouchers = mini(old.archive.common_vouchers,3)
	archive.vouchers = mini(old.archive.vouchers,1)
	for i in SHARDS.size(): archive.shards[i] = mini(old.archive.shards[i],SHARDS[i])
	archive.stock = _stock(old.archive.stock,band)
	var tapes := {}
	for group in Skills.GROUPS:
		for id in group:
			var rank := old.skill_level(id)
			if rank > 0: tapes[id] = Skills.thresholds(id)[maxi(0,rank-2)]
	var data := Profiles.entry()
	if data.is_empty(): return {}
	archive.draw_id = data.id
	old.profile_id = ""
	data.profile.progress = Session.pack(old._config(archive,tapes,(target-1)*Progress.PER_LEVEL,{},{},{}))
	data.profile.progress.escape["play_seconds"] = Session.played(cfg)
	var count := 0
	for quantity in archive.stock.values(): count += quantity
	report.merge({"before":level,"level":target,"balance":old.archive.coins,"coins":archive.coins,
		"items":count,"skills":tapes.size()})
	return data
