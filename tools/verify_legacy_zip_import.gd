extends SceneTree
# 0.05 存档管理器导入 0.04 g2_* ZIP 的自包含检查（不需要外部样本）。
# 运行: godot --headless --path . --script res://tools/verify_legacy_zip_import.gd

const Transfer := preload("res://factory/save_transfer.gd")
const Slots := preload("res://factory/save_slots.gd")
const Progress := Slots.Progress
const Build := Slots.Profiles.Build
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("FAIL " + label)

func sha(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

func make_zip(path: String, members: Dictionary, slot: int, overrides := {}) -> void:
	var files := {}
	for leaf in members:
		files[leaf] = {"size": members[leaf].size(), "sha256": sha(members[leaf])}
	var meta := {"format": 1, "game": "0.04", "source_slot": slot,
		"source_slot_name": Transfer.slot_name(slot), "exported_at": "2027-01-01 00:00:00",
		"godot": "4.5.0", "os": "Windows", "files": files}
	meta.merge(overrides, true)
	var packer := ZIPPacker.new()
	check(packer.open(path) == OK, "zip open " + path.get_file())
	for leaf in members:
		packer.start_file(leaf)
		packer.write_file(members[leaf])
		packer.close_file()
	packer.start_file("manifest.json")
	packer.write_file(JSON.stringify(meta).to_utf8_buffer())
	packer.close_file()
	packer.close()

func run() -> void:
	var dir := "user://legacy_zip_import_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check(DirAccess.make_dir_absolute(dir) == OK, "temp folder")
	Progress.profile_prefix = dir.path_join("g3_")
	Progress.storage_path = Progress.profile_prefix + "escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix + "talents.cfg"
	var original := Progress.new()
	check(original._commit(original.archive.duplicate(true), {}, 1200), "seed personal profile")
	var initial := FileAccess.get_sha256(Progress.storage_path)
	var zip_dir := dir.path_join("zips")
	DirAccess.make_dir_recursive_absolute(zip_dir)
	var p := Transfer.new()
	p.setup(ThemeDB.fallback_font, Progress.profile_prefix, 0)
	root.add_child(p)
	await process_frame

	var cfg := "[escape]\ncredit=4000\nplay_seconds=63.5\n".to_utf8_buffer()
	var good := zip_dir.path_join("good.zip")
	make_zip(good, {"g2_escape_progress.cfg": cfg}, 0)
	check(p._import_zip(good, 1), "accept 0.04 package")
	check(p.package_label.text.contains("0.04 → 0.05") and p.conversion.size() == 6, "conversion report")
	check(p.conversion.before == 5 and p.conversion.level == 5 and p.conversion.coins == 0, "conversion values")
	var incoming_cfg := ConfigFile.new()
	check(incoming_cfg.parse(p.incoming[p.NAMES[0]].get_string_from_utf8()) == OK
		and Progress.Session.played(incoming_cfg) == 63.5, "converted config keeps played time")
	check(FileAccess.get_sha256(Progress.storage_path) == initial and p.next_free_slot() == 2, "nothing written before placement")
	p._cancel_import()

	# 负例：版本/清单/文件名/内容与 0.04 不符或混用必須拒绝，且不得提前写盘。
	var bad_game := zip_dir.path_join("bad_game.zip")
	make_zip(bad_game, {"g2_escape_progress.cfg": cfg}, 0, {"game": "0.05"})
	check(not p._import_zip(bad_game, 1), "reject 0.05 manifest with 0.04 names")
	var bad_format := zip_dir.path_join("bad_format.zip")
	make_zip(bad_format, {"g2_escape_progress.cfg": cfg}, 0, {"format": 2})
	check(not p._import_zip(bad_format, 1), "reject format 2")
	var bad_mixed := zip_dir.path_join("bad_mixed.zip")
	make_zip(bad_mixed, {"g2_escape_progress.cfg": cfg, "g3_talents.cfg": cfg}, 0)
	check(not p._import_zip(bad_mixed, 1), "reject mixed 0.04/0.05 names")
	var bad_extra := zip_dir.path_join("bad_extra.zip")
	make_zip(bad_extra, {"g2_escape_progress.cfg": cfg, "notes.txt": "x".to_utf8_buffer()}, 0)
	check(not p._import_zip(bad_extra, 1), "reject extra entry in 0.04 package")
	var bad_wallet := zip_dir.path_join("bad_wallet.zip")
	make_zip(bad_wallet, {"g2_escape_progress.cfg": "[wallet]\ncoins=1\n".to_utf8_buffer()}, 0)
	check(not p._import_zip(bad_wallet, 1), "reject 0.05-style wallet config")
	var bad_sha := zip_dir.path_join("bad_sha.zip")
	make_zip(bad_sha, {"g2_escape_progress.cfg": cfg}, 0, {"files": {
		"g2_escape_progress.cfg": {"size": cfg.size(), "sha256": "0".repeat(64)}}})
	check(not p._import_zip(bad_sha, 1), "reject manifest sha mismatch")
	var bad_preset_slot := zip_dir.path_join("bad_preset_slot.zip")
	make_zip(bad_preset_slot, {"g2_escape_progress_preset.cfg": cfg}, 0)
	check(not p._import_zip(bad_preset_slot, 1), "reject preset names outside slot 1")
	check(FileAccess.get_sha256(Progress.storage_path) == initial and p.next_free_slot() == 2, "rejected packages leave no files")
	var preset := zip_dir.path_join("preset.zip")
	make_zip(preset, {"g2_escape_progress_preset.cfg": cfg}, 1)
	check(p._import_zip(preset, 1), "accept 0.04 preset package")
	p._cancel_import()

	# 放到独立槽位，并由官方 import_profiles 生成可读的自宅起始存档。
	check(p._import_zip(good, 2), "reopen 0.04 package")
	p._place_new()
	check(p.imported_slot == 2 and Progress.new(2).readable and Progress.new(2).level == 5, "place into independent slot")
	p._stay_result()
	var index := {}
	check(Slots.import_profiles(index).is_empty() and index.has(2), "index converted profile")
	if index.has(2):
		var record := Slots.read(index[2])
		check(record.has("data") and record.data.start and Slots.Profiles.valid(record.data), "read start")
		if record.has("data"):
			check(record.data.room != "" and record.data.profile.progress.escape.has("credit"), "start snapshot has converted profile")
			check(Slots.load_run(self, record.data, index[2], record), "load converted home")
			await process_frame
			await process_frame
			check(Progress.active_slot == 2 and Progress.new().level == 5 and Slots.Session.current.number == index[2], "continue in separate session")
	p.queue_free()
	await process_frame
	print("LEGACY ZIP IMPORT checks=", checks, " FAIL=", errors)
	quit(int(errors != 0))
