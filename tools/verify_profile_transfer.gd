extends SceneTree

const Profile := preload("res://player/escape_progress.gd")
const PanelScript := preload("res://factory/save_transfer.gd")
const Slots := preload("res://factory/save_slots.gd")
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PROFILE TRANSFER: " + label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var folder := "user://verify-transfer-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	Profile.profile_prefix = folder.path_join("g2_")
	Profile.storage_path = Profile.profile_prefix + "escape_progress.cfg"
	Profile.active_slot = 0
	var personal := Profile.new()
	check(personal._commit(personal.archive.duplicate(true),{},1200),"seed personal")
	var legacy := {"preset":false}
	check(Profile.owns_run(legacy) and Profile.owns_run({"preset":true}),"legacy personal and preset")
	check(not Profile.owns_run({"slot":2}),"no orphan numbered slot")
	var panel := PanelScript.new()
	panel.setup(ThemeDB.fallback_font,Profile.profile_prefix,0)
	root.add_child(panel)
	await process_frame
	panel.slot_picker.select(panel.slot_picker.get_item_index(1))
	panel._press(2)
	check(panel.pending == 0 and "预设档" in panel.status.text and "保存" in panel.status.text, "empty preset identifies the missing progress before export")
	panel.slot_picker.select(panel.slot_picker.get_item_index(0))
	var zip := ProjectSettings.globalize_path(folder.path_join("export.zip"))
	check(panel._export_zip(zip,1),"export")
	check(panel._import_zip(zip,2),"import")
	if panel.incoming.is_empty():
		print(panel.console.get_parsed_text())
		quit(1)
		return
	panel._place_new()
	var numbered := Profile.new(2)
	var run_data := {"slot":2,"profile_id":numbered.profile_id}
	check(numbered.credit == 1200 and numbered.readable and numbered.profile_id.length()==32,"new slot")
	check(Profile.owns_run(run_data) and not Profile.owns_run({"slot":2}),"new owner")
	check(numbered._commit(numbered.archive.duplicate(true),{},1300) and Profile.owns_run(run_data),"owner persists")
	check(Profile.new(0).credit == 1200 and Profile.new(2).credit == 1300,"independent rewards")
	panel._stay_result()
	for id in [2,0]:
		check(panel._import_zip(zip,3),"reopen package")
		panel._choose_overwrite()
		check(panel.targets.get_item_index(1) == -1,"preset protected")
		panel.targets.select(panel.targets.get_item_index(id))
		panel._on_target_selected(panel.targets.selected)
		panel._confirm_overwrite()
		check(panel.result_box.visible and Profile.new(id).credit == 1200,"replace profile")
		panel._stay_result()
	check(not Profile.owns_run(run_data) and not Profile.owns_run(legacy),"old runs cannot settle into replacement")
	check(not personal._commit(personal.archive.duplicate(true),{},2200),"reject stale window with same revision")
	check(panel._has_previous(),"backup")
	panel._request_restore()
	panel._confirm_restore()
	check(Profile.owns_run(legacy) and Profile.new(0).credit==1200,"restore generation")
	panel._stay_result()
	var current := Profile.new(2)
	var current_data := {"slot":2,"profile_id":current.profile_id}
	var primary := Slots.path(1)
	# Partial fixture still has the real record header and checksum.
	Slots._write_temp(primary,current_data)
	Slots._write_temp(primary+".bak",run_data)
	check(panel._collect_runs(2,false).keys()==[primary],"only matching generation")
	panel._manage_slots()
	panel.delete_targets.select(panel.delete_targets.get_item_index(2))
	panel._select_delete(panel.delete_targets.selected)
	panel._confirm_delete()
	check(not Profile.slot_exists(2) and not FileAccess.file_exists(primary) and FileAccess.file_exists(primary+".bak"),"delete only matching generation")
	check(Profile.owns_run(legacy) and not Profile.owns_run(current_data),"personal survives deletion")
	var keep := Profile.storage_path
	check(not panel._retire_files({keep:FileAccess.get_sha256(keep),primary+".bak":"changed"}) and FileAccess.file_exists(keep),"delete rollback")
	panel.queue_free()
	await process_frame
	for path in [primary+".bak",zip,keep,folder.path_join("save_backups/personal_previous/g2_escape_progress.cfg")]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for path in ["save_backups/personal_previous","save_backups",""]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(path)))
	print("PROFILE TRANSFER %d checks %d errors" % [checks,failures])
	quit(int(failures != 0))
