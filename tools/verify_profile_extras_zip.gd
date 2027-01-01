extends SceneTree

# 存档管理导出/导入 profile_extras（wardrobe + bar）的自包含检查。
# 运行: godot --headless --path . --script res://tools/verify_profile_extras_zip.gd
# 只放在内存/隔离目录里的合成存档，不需要外部样本。
const Transfer := preload("res://factory/save_transfer.gd")
const Slots := preload("res://factory/save_slots.gd")
const Progress := Slots.Progress
const Build := Slots.Profiles.Build
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("FAIL " + label)

func _manifest(path: String) -> Dictionary:
	var reader := ZIPReader.new()
	if reader.open(path) != OK: return {}
	var parsed = JSON.parse_string(reader.read_file("manifest.json").get_string_from_utf8())
	reader.close()
	return parsed if parsed is Dictionary else {}

func _extra(key: String, text: String, sha: Callable) -> Dictionary:
	var bytes := text.to_utf8_buffer()
	return {"size": bytes.size(), "sha256": sha.call(bytes), "config": text}

func run() -> void:
	var dir := "user://extras_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check(DirAccess.make_dir_absolute(dir) == OK, "temporary folder")
	Progress.profile_prefix = dir.path_join("g3_")
	Progress.storage_path = Progress.profile_prefix + "escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix + "talents.cfg"
	Progress.active_slot = 0
	var seed := Progress.new(0)
	check(seed._commit(seed.archive.duplicate(true), {}, 1200), "seed personal profile")
	var data: Dictionary = Slots.Profiles.entry(0, true)
	check(not data.is_empty() and data.get("start", false) and not data.profile.is_empty(), "build a start run")
	var portrait := {"pearl": "skin", "home_casual": false, "home_skin": &"", "health_skin": &"", "iron_skin": &"", "suit_black": true}
	var bar_key := "a,b"
	var bar_order := PackedStringArray(["b","a"])
	data.profile["wardrobe"] = {"portrait": portrait.duplicate(true)}
	data.profile["bar"] = {"slots": {bar_key: bar_order}}
	check(Slots.Profiles.valid(data), "synthetic source profile valid with extras")
	check(Slots.write(12, data, {}), "write synthetic run 12")
	var source := Slots.read(12)
	check(source.has("data") and Slots.Profiles.valid(source.data), "source run readable")
	check(source.data.profile.wardrobe.portrait.pearl == "skin" and source.data.profile.wardrobe.portrait.home_skin is StringName and source.data.profile.bar.slots[bar_key] == bar_order, "source keeps extras")

	var p := Transfer.new()
	p.setup(ThemeDB.fallback_font, Progress.profile_prefix, 0)
	root.add_child(p)
	await process_frame
	var item: int = p.slot_picker.get_item_index(p.RUN_BASE + 12)
	check(item >= 0, "run 12 offered in export picker")
	if item >= 0: p.slot_picker.select(item)
	var zip_path := dir.path_join("extras.zip")
	check(p._export_zip(zip_path, 1), "export run with profile extras")
	var meta := _manifest(zip_path)
	var extras: Dictionary = meta.get("profile_extras", {})
	check(extras.has("wardrobe") and extras.has("bar") and extras.size() == 2, "manifest carries wardrobe and bar extras")
	var files: Dictionary = meta.get("files", {})
	var reader := ZIPReader.new()
	var members_ok: bool = reader.open(zip_path) == OK and files.size() + 1 == reader.get_files().size()
	if members_ok:
		for member in reader.get_files():
			if member != "manifest.json" and member not in p.NAMES: members_ok = false
			if not files.has(member) and member != "manifest.json": members_ok = false
	reader.close()
	check(members_ok and files.size() <= p.NAMES.size() and not files.has("wardrobe") and not files.has("bar"), "extras live in manifest only; zip keeps the ordinary cfg members")
	for key in ["wardrobe", "bar"]:
		var row: Dictionary = extras.get(key, {})
		var text := String(row.get("config", ""))
		var bytes := text.to_utf8_buffer()
		check(int(row.get("size", -1)) == bytes.size() and row.get("sha256", "") == p._sha(bytes), "extras " + key + " size/sha match config text")
	var wardrobe_text := String(extras.get("wardrobe", {}).get("config", ""))
	check(wardrobe_text.contains("home_skin=&\"\"") and wardrobe_text.contains("pearl=\"skin\""), "wardrobe config keeps StringName/bool/string types")

	# malformed extras are refused (before any placement dialog opens)
	var bad: Dictionary = extras.duplicate(true)
	bad["wardrobe"]["sha256"] = "0".repeat(64)
	check(p._valid_extras(bad) == null, "bad sha256 rejected")
	bad = extras.duplicate(true)
	bad["wardrobe"]["size"] = int(bad["wardrobe"]["size"]) + 1
	check(p._valid_extras(bad) == null, "bad size rejected")
	bad = extras.duplicate(true)
	bad["inventory"] = {"escape": {}}
	check(p._valid_extras(bad) == null, "unknown extra key rejected")
	bad = extras.duplicate(true)
	var evil_text := "Object()\n"
	bad["wardrobe"] = _extra("wardrobe", evil_text, p._sha)
	check(p._valid_extras(bad) == null, "object constructor in extra config rejected")
	bad = extras.duplicate(true)
	var no_pearl := ConfigFile.new()
	no_pearl.set_value("portrait", "home_casual", false)
	no_pearl.set_value("portrait", "suit_black", false)
	bad["wardrobe"] = _extra("wardrobe", no_pearl.encode_to_text(), p._sha)
	check(p._valid_extras(bad) == null, "wardrobe without pearl rejected")
	bad = extras.duplicate(true)
	var str_bar := ConfigFile.new()
	str_bar.set_value("slots", bar_key, "b,a")
	bad["bar"] = _extra("bar", str_bar.encode_to_text(), p._sha)
	check(p._valid_extras(bad) == null, "bar order must be PackedStringArray")
	bad = extras.duplicate(true)
	var bad_skin := ConfigFile.new()
	bad_skin.set_value("portrait", "pearl", false)
	bad_skin.set_value("portrait", "home_casual", false)
	bad_skin.set_value("portrait", "home_skin", "not-a-name")
	bad["wardrobe"] = _extra("wardrobe", bad_skin.encode_to_text(), p._sha)
	check(p._valid_extras(bad) == null, "skin fields must be StringName")

	# import into a new profile slot, then seed and inject like the title screen
	check(p._import_zip(zip_path, 2), "extras zip imports")
	check(p.incoming_extras.has("wardrobe") and p.incoming_extras.has("bar"), "import parsed extras")
	check(p.package_label.text.contains("外观选择") and p.package_label.text.contains("技能栏顺序"), "package label lists extras")
	p._place_new()
	check(p.imported_slot == 2, "imported into new slot 2")
	var pending: Dictionary = p.take_pending_extras()
	check(pending.has(2) and pending[2].has("wardrobe") and pending[2].has("bar"), "pending extras recorded for slot 2")
	check(p.take_pending_extras().is_empty(), "pending extras are taken once")
	var imported := {}
	check(Slots.import_profiles(imported).is_empty() and imported.has(2), "profile 2 seeded into a start run")
	if imported.has(2):
		check(Transfer.apply_profile_extras(int(imported[2]), 2, pending[2]) == "", "extras applied to seeded run")
		var target := Slots.read(int(imported[2]))
		check(target.has("data") and Slots.Profiles.valid(target.data) and target.data.get("start", false), "seeded run still valid")
		var got: Dictionary = target.data.profile.get("wardrobe", {}).get("portrait", {})
		check(got.get("pearl") == "skin" and got.get("suit_black") == true and got.get("home_casual") == false and got.get("home_skin") is StringName and got.get("home_skin") == &"", "injected wardrobe matches source")
		check(target.data.profile.get("bar", {}).get("slots", {}).get(bar_key) == bar_order, "injected bar order matches source")
	check(Transfer.apply_profile_extras(int(imported.get(2, 1)), 3, pending[2]) != "", "extras refused for a different profile")
	check(Transfer.apply_profile_extras(13, 0, pending[2]) != "", "extras refused for a missing run")
	p._stay_result()

	# A package without extras (plain profile export) imports the 4 cfgs only;
	# its new start run gets default wardrobe/bar, and any pending extras for the
	# overwritten profile are dropped.
	var plain := dir.path_join("plain.zip")
	var plain_item: int = p.slot_picker.get_item_index(2)
	check(plain_item >= 0, "profile slot 2 offered for plain export")
	if plain_item >= 0: p.slot_picker.select(plain_item)
	check(p._export_zip(plain, 2), "export profile slot without extras")
	check(not _manifest(plain).has("profile_extras"), "plain export has no profile_extras")
	check(p._import_zip(plain, 4), "plain zip imports without extras")
	check(p.incoming_extras.is_empty() and not p.package_label.text.contains("另含："), "plain import has no extras")
	p._choose_overwrite()
	var overwrite_item: int = p.targets.get_item_index(2)
	check(overwrite_item >= 0, "slot 2 selectable for overwrite")
	if overwrite_item >= 0:
		p.targets.select(overwrite_item)
		p._on_target_selected(p.targets.selected)
		p._confirm_overwrite()
		check(p.imported_slot == 2, "plain package overwrote slot 2")
		check(not p.take_pending_extras().has(2), "overwrite without extras clears pending extras for that profile")
	var imported_plain := {}
	check(Slots.import_profiles(imported_plain).is_empty() and imported_plain.has(2), "overwritten profile seeded again")
	if imported_plain.has(2):
		var plain_record := Slots.read(int(imported_plain[2]))
		check(plain_record.has("data") and Slots.Profiles.valid(plain_record.data), "plain start run valid")
		check(not plain_record.data.profile.has("wardrobe") and not plain_record.data.profile.has("bar"), "plain start run keeps default wardrobe/bar")
	p.queue_free()
	await process_frame
	print("PROFILE EXTRAS ZIP checks=", checks, " FAIL=", errors)
	quit(int(errors != 0))
