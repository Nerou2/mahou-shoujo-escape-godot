extends "res://tools/touch_input.gd"

const Menu := preload("res://factory/save_menu.gd")
const Build := preload("res://player/talent_build.gd")
const Progress := Build.Progress
const Slots := Menu.Slots
const Report := preload("res://factory/escape_report.gd")
const Loot := preload("res://factory_loot.gd")
const Rules := preload("res://factory/terms_presets.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("Preset: " + label)

func _initialize() -> void:
	run.call_deferred()

func _check_portable() -> void:
	var home := "user://prefix_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var folder := home.path_join("Saves")
	DirAccess.make_dir_absolute(home)
	check(Progress.windows_prefix(home,folder) == home.path_join("g3_"),"new user keeps default path")
	DirAccess.make_dir_absolute(folder)
	check(Progress.windows_prefix(home,folder) == folder.path_join("g3_"),"empty portable folder on fresh install")
	var files := ["g3_talents.cfg","g3_run_1.sav","g3_run_1.sav.bak","g3_escape_progress_preset.cfg"]
	for name in files:
		var f := FileAccess.open(home.path_join(name),FileAccess.WRITE)
		f.store_string(name)
		f.close()
	var old := home.path_join("g3_")
	var moved := folder.path_join("g3_")
	check(Progress.windows_prefix(home,folder) == old,"empty Saves cannot hide existing progress")
	check(Progress.windows_prefix(home,folder,func(dir): return dir == folder) == moved,"read-only home moves to portable storage")
	for name in files:
		check(FileAccess.get_file_as_string(home.path_join(name)) == name and FileAccess.get_file_as_string(folder.path_join(name)) == name,"backup and copy: "+name)
	check(Progress.windows_prefix(home,folder) == moved,"portable revision survives restart")
	check(Progress.windows_prefix(home,folder,func(dir): return dir == home) == old,"unwritable portable with previous local save")
	for name in files:
		DirAccess.remove_absolute(folder.path_join(name))
		DirAccess.remove_absolute(home.path_join(name))
	DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(home)

func _load(number: int) -> void:
	var title = current_scene
	title.get_node("Menu/Load").pressed.emit()
	var picker = title.get_node("SaveMenu")
	picker._show_page((number-1)/Menu.PAGE_SIZE)
	picker.rows[number-1].pressed.emit()
	await scene_changed
	await physics_frame

func run() -> void:
	_check_portable()
	check(Progress.select_prefix(["g2_run_24.sav","v0.03_talents.cfg"],"user://","").is_empty(), "ignore prior save generations")
	check(Progress.select_prefix(["v0.03_run_5.sav.bak"]) == "user://g3_", "revision backup starts fresh")
	var prefix := "user://preset_test_%d_%d_" % [OS.get_process_id(),Time.get_ticks_usec()]
	Progress.profile_prefix = prefix
	Build.storage_path = prefix + "talents.cfg"
	Progress.storage_path = prefix + "progress.cfg"
	var personal := Build.new()
	personal.progress.run_id = "personal"
	check(personal.progress.bank(3000),"personal progression")
	personal.points = Vector3i(5,5,5)
	personal.adjust_sensitivity(&"sole",personal.sensitivity_budget())
	check(personal.save(),"personal talents")
	var files := [Progress.storage_path,Build.storage_path]
	var hashes := files.map(func(f): return FileAccess.get_sha256(f))
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	check(menu.page==0 and menu.history.is_empty() and menu.occupancy.text=="0 / 24","empty profile starts on the first page")
	menu._show_page(5)
	check(menu.rows[23].visible and menu.rows[23].disabled,"empty slot 24 cannot start a run")
	menu.queue_free()
	var scene: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	change_scene_to_file(scene)
	await scene_changed
	await physics_frame
	menu = Menu.new()
	menu.saving = true
	menu.stage = current_scene
	var layer := CanvasLayer.new()
	layer.layer = 100
	current_scene.add_child(layer)
	layer.add_child(menu)
	menu._show_page(5,23)
	await create_timer(.4).timeout
	check(not menu.rows[23].disabled,"slot 24 accepts manual saves")
	menu.rows[23].pressed.emit()
	check(menu.saved_slot==24 and menu.history.has(23) and menu.occupancy.text=="1 / 24","slot 24 saved and counted")
	var digest := FileAccess.get_sha256(Slots.path(24))
	var sample: Dictionary = Slots.read(24).data
	check(Slots.write(23,sample) and Slots.write(23,sample),"prepare backup pair")
	menu._set_slot(22,Slots.read(23))
	menu._enable_rows()
	await create_timer(.2).timeout
	tap(menu.delete_mode)
	await process_frame
	tap(menu.rows[22])
	await create_timer(.25).timeout
	check(menu.pending==23 and menu.back.has_focus(),"delete defaults to cancel")
	tap(menu.back)
	check(not menu.pending and Slots.read(23).has("data"),"cancel preserves slot")
	var load_picker := Menu.new()
	menu.hide()
	layer.add_child(load_picker)
	load_picker._show_page(5)
	await create_timer(.4).timeout
	tap(load_picker.delete_mode)
	await process_frame
	tap(load_picker.rows[22])
	await create_timer(.25).timeout
	check(load_picker.pending==23 and load_picker.rows[21].disabled,"title delete does not load")
	var damaged := FileAccess.open(Slots.path(23),FileAccess.WRITE)
	damaged.store_8(1)
	damaged.close()
	tap(load_picker.confirm)
	check(load_picker.records[22].get("backup",false),"stale delete protects backup")
	await create_timer(.2).timeout
	tap(load_picker.delete_mode)
	await process_frame
	tap(load_picker.rows[22])
	await create_timer(.25).timeout
	tap(load_picker.confirm)
	check(not FileAccess.file_exists(Slots.path(23)) and not FileAccess.file_exists(Slots.path(23)+".bak"),"remove primary and fallback")
	check(load_picker.occupancy.text=="1 / 24" and load_picker.history==[23] and load_picker.page==5,"refresh without jumping")
	check(FileAccess.get_sha256(Slots.path(24))==digest,"adjacent slot intact")
	load_picker.queue_free()
	menu.show()
	menu._set_slot(22,Slots.read(23))
	menu._enable_rows()
	await create_timer(.25).timeout
	tap(menu.delete_mode)
	await process_frame
	tap(menu.rows[23])
	await create_timer(.25).timeout
	tap(menu.confirm)
	check(menu.saved_slot==0 and menu.history.is_empty() and not menu.delete_mode.visible and Slots.read(24).is_empty(),"deleting last save resets pause state")
	await create_timer(.25).timeout
	tap(menu.rows[23])
	check(menu.saved_slot==24 and Slots.read(24).has("data"),"reuse deleted slot")
	digest = FileAccess.get_sha256(Slots.path(24))
	menu.queue_free()
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await create_timer(.4).timeout
	check(Slots.read(1).data.slot == 1 and Slots.read(2).data.slot == 0,"occupied 24 preserved, both profiles imported")
	await _load(1)
	check(Progress.active_slot == 1 and Progress.Session.current.number == 1,"load preset from title")
	current_scene.hub.depart()
	current_scene.hub.get_node("TermsMenu").accept()
	await scene_changed
	await physics_frame
	var actor = current_scene.player
	var progress = actor.build.progress
	check(progress.slot == 1 and progress.level==18 and actor.build.remaining()==0 and actor.build.sensitivity_remaining()==0,"18-level ready build")
	check(not current_scene.debug_factory and not current_scene.hardcore and Progress.active_slot == 1,"isolated normal run")
	actor.build.points = Vector3i(9,10,10)
	check(actor.build.save() and Build.new().points == actor.build.points,"preset talent changes persist")
	check(progress.archive.coins==80,"preset starts with its full balance")
	check(progress.defeat_iron()>0 and progress.archive.coins==87,"isolated boss reward")
	var snapshot := Menu.State.capture(current_scene)
	check(Slots.checkpoint(3,snapshot,{}) and Slots.read(3).data.slot == 1 and Slots.read(3).data.preset,"save as player-chosen slot")
	var snap := Slots.read(3)
	check(Slots.load_run(self,snap.data,3,snap),"reload preset run")
	await scene_changed
	await physics_frame
	check(current_scene.player.build.progress.slot == 1 and current_scene.player.build.progress.level==18,"preset stays isolated")
	progress = current_scene.player.build.progress
	check(progress.defeat_iron()==0 and progress.archive.coins==87,"boss already rewarded")
	var run_id: String = progress.run_id
	var bag := Progress.Inventory.new()
	bag._contents[0] = Loot.tool(4)
	var cargo := Progress.Cargo.new(bag,&"exit")
	cargo.recordings = {&"home":2}
	var old_coins: int = progress.archive.coins
	var old_tapes: int = progress.tapes.home
	var stale := Progress.new()
	var report := Report.new()
	current_scene.add_child(report)
	report.present(progress,cargo,100,12,false)
	var earned := Progress.new()
	check(report.saved and not report.preview and earned.credit==17200 and earned.settled_runs()==[run_id],"settlement persists two XP and history")
	check(not cargo.supplies.is_empty() and earned.archive.stock==cargo.supplies and report.coins==8 and earned.archive.coins==old_coins+8 and earned.tapes.home==old_tapes+2,"warehouse, coins and recordings")
	check(stale.draw_prizes(1).is_empty() and stale.archive.coins==old_coins,"stale write rejected without charge")
	earned.run_id = run_id
	report.present(earned,cargo,100,12,false)
	check(report.saved and earned.credit==17200 and earned.archive==progress.archive and earned.tapes==progress.tapes,"no repeat payout on replay")
	report._leave(true)
	await scene_changed
	var replay = current_scene.hub.get_node("TermsMenu")
	check(replay.build.progress.slot == 1 and replay.build.progress.archive.stock==cargo.supplies and replay.cargo.is_empty(),"restart uses preset profile without automatic packing")
	replay.accept()
	await scene_changed
	await physics_frame
	progress = current_scene.player.build.progress
	check(progress.slot == 1 and progress.credit==17200 and progress.run_id!=run_id,"restart carries preset progress")
	check(progress.bank(18000),"advance preset to level 19")
	var rules_path := Rules.path()
	check(Rules.new().entries.has("last") and not FileAccess.file_exists(rules_path),"independent opening rules in memory")
	check(files.map(func(f): return FileAccess.get_sha256(f)) == hashes,"profile files unchanged")
	check(FileAccess.get_sha256(Slots.path(24))==digest,"preset leaves manual save alone")
	current_scene._finish_escape()
	check(current_scene.report.saved,"preset second run saved")
	current_scene.report._leave(false)
	await scene_changed
	check(Progress.active_slot==1 and not current_scene.hub.visible,"return home on preset profile")
	check(Slots.checkpoint(4,Menu.State.capture(current_scene),{}),"save home separately")
	current_scene.leave_residence()
	await scene_changed
	await create_timer(.4).timeout
	check(current_scene.get_node("Menu/Profile").text.contains("19"),"title shows saved level")
	await _load(4)
	current_scene.hub.pool()
	var archive = current_scene.hub.get_child(-1)
	var before: int = Progress.new().archive.coins
	archive._pull(1)
	check(archive.profile.slot == 1 and Progress.new().archive.draws==1,"draw uses preset currency")
	var after := Slots.read(4)
	check(after.data.profile.progress.escape.archive.coins==before-1 and after.data.profile.progress.escape.archive.draws==1,"draw saved before reveal")
	check(Slots.read(3).digest==snap.digest and Slots.read(1).data.profile.progress.escape.archive.draws==0,"other slots unchanged")
	archive.stage.end()
	archive._back()
	archive._back()
	await process_frame
	current_scene.leave_residence()
	await scene_changed
	await _load(2)
	check(Progress.active_slot == 0 and Build.new().points==personal.points and Progress.new().archive.draws==0,"switch back to personal")
	check(Rules.path()!=rules_path and not Rules.new().entries.has("last"),"personal rules unaffected")
	current_scene.leave_residence()
	await scene_changed
	await _load(3)
	check(current_scene.player.build.progress.slot == 1 and FileAccess.get_sha256(Slots.path(24))==digest,"load preset run without changing slot 24")
	check(current_scene.player.build.progress.level==18 and current_scene.player.build.points==Vector3i(9,10,10),"factory snapshot predates later settlement")
	check(files.map(func(f): return FileAccess.get_sha256(f)) == hashes,"personal profile still unchanged")
	check(Slots.load_run(self,Slots.read(24).data),"read legacy slot 24")
	await scene_changed
	await physics_frame
	check(current_scene.player.build.progress.slot == 0 and current_scene.player.build.progress.level==4,"return to personal growth")
	unload_current_scene()
	for file in files + [Slots.path(1),Slots.path(2),Slots.path(3),Slots.path(4),Slots.path(4)+".bak",prefix+"rpg.cfg",Slots.path(24),rules_path,Progress.profile_path(Progress.storage_path,1),Progress.profile_path(Build.storage_path,1)]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	await create_timer(.4).timeout
	print("PRESET RUN ",failures," errors")
	quit(int(failures>0))
