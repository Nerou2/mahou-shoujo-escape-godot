extends SceneTree

const Progress := preload("res://factory/portable_progress/progress.gd")
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAILED ", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var home := "user://progress-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.dir_exists_absolute(home):
		quit(1)
		return
	var p := Progress.new(home)
	var path := home.path_join("g3_escape_progress.cfg")
	var other := home.path_join("display.cfg")
	var slot := home.path_join("g3_run_24.sav")
	var talents := home.path_join("g3_talents.cfg")
	var preset := home.path_join("g3_talents_preset.cfg")
	var document := home.path_join("progress.json")
	var a := "[escape]\ncredit=17800\n".to_utf8_buffer()
	var b := "[escape]\ncredit=24000\n".to_utf8_buffer()
	var skills := "[build]\npoints=Vector3i(4, 3, 5)\nexchanged=1\nextra_slots=1\nextra_spell_slots=2\nspells=Array[String]([])\n".to_utf8_buffer()
	var empty := PackedByteArray()
	check(p.startup_error() == "" and not p.summary().exists, "fresh home")
	check(p.backup(2) != "" and p.restore(2) != "" and p.undo() != "", "empty actions")
	check(p.backup(-1) != "" and p.restore(5) != "" and p.erase(0) != "", "range")
	check(p._write_bytes(other, b) and p._write_bytes(path, a) and p._write_bytes(talents, skills), "fixtures")
	check(p._write_bytes(home.path_join("g3_talents_slots.cfg"), empty), "empty preset")
	check(p._write_bytes(preset, skills), "preset")
	check(p.summary().points == "天赋 30 点 · 剩余 13 点" and p.summary().detail.ends_with("含预设档"), "summary")
	for i in range(1, 5):
		var err := p.backup(i, "测试%d" % i)
		check(err == "" and p.summary(i).name == "测试%d" % i and p.summary(i).points == p.summary().points, "backup %d %s" % [i, err])
	check(p.can_undo() and p.undo() == "" and not p.summary(4).exists, "undo write")
	check(p.erase(2) == "" and not p.summary(2).exists and p.can_undo(), "erase")
	check(p.undo() == "" and p.summary(2).name == "测试2", "undo erase")
	var out := p.export_file(document)
	check(out == "", "export " + out)
	var original := FileAccess.get_file_as_string(document)
	var doc = JSON.parse_string(original)
	if not doc is Dictionary:
		printerr("Invalid exported JSON")
		quit(1)
		return
	check(not doc.manifest.files.has("display.cfg"), "exclude unrelated files")
	p._write_bytes(path, b)
	p._drop(preset)
	check(p.backup(1) == "" and p.summary(1).name == "测试1", "preserve label")
	check(p.restore(2) == "" and p._read_bytes(path) == a and p._read_bytes(preset) == skills, "restore primary and preset")
	check(p.undo() == "" and p._read_bytes(path) == b and not FileAccess.file_exists(preset), "undo restore exact set")
	var err := p.import_file(document)
	check(err == "" and p._read_bytes(path) == a and p._read_bytes(preset) == skills, "import " + err)
	check(p.undo() == "" and p._read_bytes(path) == b and not FileAccess.file_exists(preset), "undo import")
	for invalid in [original.replace("escape_progress.cfg", "../display.cfg"), original.replace("0.05", "0.04"), original.left(-7), original + "{}", original.replace(FileAccess.get_sha256(talents), "c".repeat(64))]:
		p._write_bytes(document, invalid.to_utf8_buffer())
		check(p.import_file(document) != "" and p._read_bytes(path) == b, "malformed archive")
	check(p._read_bytes(other) == b, "unrelated unchanged")
	p._write_bytes(path, '[escape]\ncredit=10\nother=Object(Node,"name":"bad")'.to_utf8_buffer())
	check(p.backup(2) != "" and p.summary(2).name == "测试2", "no constructors")
	p._write_bytes(path, a)
	p._write_bytes(slot, a)
	check(p.backup(1) != "", "reject corrupt run")
	var scene: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	change_scene_to_file(scene)
	await scene_changed
	await physics_frame
	await create_timer(0.4).timeout
	var snapshot: Dictionary = preload("res://factory/run_state.gd").capture(current_scene)
	check(Progress.Slots._write_temp(slot, snapshot), "real run snapshot")
	var packed := p._read_bytes(slot)
	p._write_bytes(slot + ".bak", packed)
	check(p.backup(4) == "" and p.summary(4).detail.begins_with("局内存档 1 个"), "run 24 and fallback")
	check(p.restore(1) == "" and not FileAccess.file_exists(slot) and not FileAccess.file_exists(slot + ".bak"), "remove stale run")
	p._write_bytes(path, a)
	check(not p.can_undo(), "reject stale undo")
	p._write_bytes(path, b)
	check(p._write_bytes(p._marker(), PackedByteArray([1])), "simulate interruption")
	var recovered := Progress.new(home)
	check(recovered.startup_error() == "" and p._read_bytes(path) == a and p._read_bytes(slot + ".bak") == packed, "startup rollback")
	check(not recovered.can_undo(), "rollback clears undo")
	p._write_bytes(p._file(p._directory(4), "run_24.sav"), a)
	check(p.restore(4) != "" and p._read_bytes(slot) == packed, "reject damaged snapshot")
	check(p._write_bytes(p._marker(), PackedByteArray([1])) and not Progress.new(home).startup_error().is_empty(), "lost journal blocks launch")
	var legacy_home := home.path_join("legacy")
	DirAccess.make_dir_recursive_absolute(legacy_home)
	p._write_bytes(legacy_home.path_join("v0.03_talents.cfg"), skills)
	p._write_bytes(legacy_home.path_join("g2_escape_progress.cfg"), a)
	var q := Progress.new(legacy_home)
	check(not q.summary().exists, "earlier profiles must stay out of backups")
	var legacy := legacy_home.path_join("g3_")
	p._write_bytes(legacy + "talents.cfg", skills)
	p._write_bytes(legacy + "escape_progress.cfg", a)
	p._write_bytes(legacy + "escape_progress_preset.cfg", b)
	p._write_bytes(legacy + "talents_preset.cfg", skills)
	var terms := ConfigFile.new()
	terms.set_value("opening", "last", {"selected": {}, "hardcore": false, "alert": 20})
	var presets := ConfigFile.new()
	presets.set_value("talents", "slot1", {"points": Vector3i(4, 3, 5), "name": "玩家(甲)"})
	for profile in ["", "_preset"]:
		terms.save(legacy + "talents%s_terms.cfg" % profile)
		presets.save(legacy + "talents%s_slots.cfg" % profile)
	for i in range(1, 25):
		q._write_bytes(legacy + "run_%d.sav" % i, packed)
		q._write_bytes(legacy + "run_%d.sav.bak" % i, packed)
	check(q.summary().detail == "局内存档 24 个 · 含预设档", "all run slots")
	check(q.backup(2, "满档") == "" and q.export_file(document) == "", "all 56 files")
	var old := FileAccess.get_file_as_string(document).replace('"schema":2','"schema":1')
	var old_path := home.path_join("old.json")
	q._write_bytes(old_path,old.to_utf8_buffer())
	var dest := Progress.new(home.path_join("fresh"))
	check(dest.import_file(old_path) == "" and dest.undo() == "", "previous format on fresh install")
	for id in range(2,5):
		var paths := Progress.Transfer.slot_files(legacy,id)
		DirAccess.make_dir_recursive_absolute(paths[0].get_base_dir())
		q._write_bytes(paths[0],a)
		q._write_bytes(paths[1],skills)
		presets.save(paths[2])
		terms.save(paths[3])
	check(q.export_file(document) == "" and q._scan(legacy_home).files.size() == 68, "all five profiles")
	var migrated := dest.import_file(document)
	check(migrated == "" and dest.summary().points == q.summary().points, "import into another profile " + migrated)
	for key in q._keys:
		check(q._read_bytes(q._file(legacy_home, key)) == dest._read_bytes(dest._file(dest._home, key)), "byte roundtrip " + key)
	check(dest.import_file(old_path) != "" and dest.can_undo(), "legacy import protects extra profiles")
	var last := Progress.Transfer.slot_files(dest._home.path_join("g3_"),4)[0]
	check(dest._read_bytes(last) == a, "extra profile mapped to real slot")
	check(dest.undo() == "" and not FileAccess.file_exists(last) and not dest.summary().exists, "undo first import into empty profile")
	p._write_bytes(legacy + "escape_progress.cfg", "[escape]\ncredit=300\ntapes={\"id\": -1}\n".to_utf8_buffer())
	check(q.backup(1) != "", "invalid profile fields")
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	var title := current_scene
	preload("res://factory/portable_progress/entry.gd").mount(title)
	title._show_utilities(true)
	var menu := title.get_node("Menu")
	check(not menu.has_node("Transfer"), "no overlapping second menu button")
	menu.get_node("SaveTransfer").pressed.emit()
	var panel = title.get_children().filter(func(c): return c is Progress.Transfer).front()
	var view = title.get_node("PortableProgress")
	check(panel.portable_button.is_visible_in_tree() and not panel.portable_button.disabled, "backup entry in manager")
	panel.portable_button.pressed.emit()
	await process_frame
	check(view.visible and not menu.visible and not view.transferring, "local view")
	var request := '{"protocol":1,"id":"test_0001","method":"import_progress"}'
	view._request(request)
	check(not view.external and view.service.pending.is_empty(), "local operation rejects external request")
	view.back.pressed.emit()
	view._request(request.replace("0001","0002"))
	check(view.external and view.allow.visible and not view.transferring and not view.picker.busy(), "player confirmation required")
	view.back.pressed.emit()
	check(menu.visible and not view.visible and view.service.pending.is_empty(), "decline request")
	var service = view.service
	check(service.receive(request).status == "duplicate", "block replay")
	check(service.receive(request.replace("0001","0003").replace('}',',"path":"unsafe"}')).status == "invalid","reject external path")
	check(service.receive(request.replace("0001","0004").replace("import_progress","get_game_info")).data.game == Progress.GAME, "query version")
	# Actual saved profiles include the economy ledger and settlement records.
	var profile = Progress.Profile
	var build = preload("res://player/talent_build.gd")
	var real_home := home.path_join("profiles")
	var live := Progress.new(real_home)
	profile.profile_prefix = real_home.path_join("g3_")
	profile.storage_path = profile.profile_prefix + "escape_progress.cfg"
	build.storage_path = profile.profile_prefix + "talents.cfg"
	for id in [0,1,3]:
		DirAccess.make_dir_recursive_absolute(profile.profile_path(profile.storage_path,id).get_base_dir())
		var actual = build.new(id)
		actual.progress.run_id = "run_%d" % id
		check(actual.progress.bank(21000+id) and actual.save(), "save actual profile %d" % id)
	var exported := live.export_file(document)
	check(exported.is_empty(), "export actual profiles " + exported)
	var migrated_home := home.path_join("migrated")
	var new_device := Progress.new(migrated_home)
	check(new_device.import_file(document).is_empty(), "restore actual profiles")
	profile.profile_prefix = migrated_home.path_join("g3_")
	profile.storage_path = profile.profile_prefix + "escape_progress.cfg"
	build.storage_path = profile.profile_prefix + "talents.cfg"
	for id in [0,1,3]:
		var actual = build.new(id)
		check(actual.progress.readable and actual.progress.credit == 21000+id and actual.progress.bank(22000+id), "resume actual profile %d" % id)
	check(not new_device.can_undo(), "further play invalidates undo")
	print("ML_PROGRESS checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
