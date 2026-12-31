extends "res://tools/verify_rpg_saves.gd"

func launch(hard: bool) -> void:
	Rules.new().start(self,{},40,hard,false)
	set_meta(&"opening_seed",15)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await physics_frame
	check(current_scene.hardcore==hard,"requested difficulty")

func title_from_pause(menu) -> void:
	check(menu.open_menu(),"open pause to return")
	var button = menu.commands.get_node("ReturnToTitle")
	check(button.is_visible_in_tree(),"return to title action")
	button.pressed.emit()
	if current_scene:
		check(false,"return failed: "+menu.heading.text)
		quit(1)
		return
	await scene_changed
	check(not paused and current_scene.scene_file_path==ProjectSettings.get_setting("application/run/main_scene"),"return to title")

func run() -> void:
	var folder := "user://auto_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_absolute(folder)
	Progress.profile_prefix = folder.path_join("g3_")
	Progress.storage_path = Progress.profile_prefix+"escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix+"talents.cfg"
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var preset := Slots.read(24)
	await restore(24)
	check(Slots.read(Slots.AUTO).is_empty(),"starting at home is not returning")
	await launch(false)
	var stage = current_scene
	var menu = stage.get_node("Overlay/Location/PauseMenu")
	var active_time: float = Session.current.play_seconds
	stage.run_seconds = 599.9
	check(menu.open_menu(),"pause just before ten minutes")
	for i in 12: await physics_frame
	check(Slots.read(Slots.AUTO).is_empty() and stage.run_seconds<600,"paused time ignored")
	check(Session.current.play_seconds==active_time,"profile clock paused with game")
	menu._resume()
	for i in 10: await physics_frame
	var timed := Slots.read(Slots.AUTO)
	if not timed.has("data"):
		check(false,"missing timed save")
		quit(1)
		return
	check(Session.duration(timed.data.profile)>active_time and Session.duration(timed.data.profile)<10,"factory play clock independent of run timer")
	check(timed.data.run_seconds>=600 and timed.data.run_seconds<600.05 and not timed.data.hardcore,"timed save at ten minutes")
	check(Session.current.number==24 and Slots.same_revision(preset,Slots.read(24)),"periodic save isolated from manual binding")
	check(not Slots.write(Slots.AUTO,timed.data) and not Slots.checkpoint(Slots.AUTO,State.capture(stage),timed),"manual writes refused on auto")
	check(menu.open_menu(),"ordinary load access")
	menu._open_saves(false)
	var picker = menu.get_node("SaveMenu")
	check(not picker.auto_row.disabled and picker.rows.size()==24,"ordinary autosave selectable alongside 24 manual saves")
	picker.auto_row.pressed.emit()
	picker.confirm.pressed.emit()
	await scene_changed
	await physics_frame
	stage = current_scene
	check(not stage.hardcore and stage._next_autosave==1200 and Slots.same_revision(timed,Slots.read(Slots.AUTO)),"reload retains next deadline")
	stage.run_seconds = 1199.99
	for i in 4: await physics_frame
	var second := Slots.read(Slots.AUTO)
	check(Session.duration(second.data.profile)>Session.duration(timed.data.profile),"loaded clock continues")
	check(second.data.run_seconds>=1200 and not Slots.same_revision(timed,second),"second ten-minute save")
	await title_from_pause(stage.get_node("Overlay/Location/PauseMenu"))
	var ordinary := Slots.read(Slots.AUTO)
	check(ordinary.data.run_seconds>second.data.run_seconds,"ordinary return saves immediately")
	await restore(24)
	check(Slots.same_revision(ordinary,Slots.read(Slots.AUTO)),"loading manual home leaves automatic snapshot")
	await launch(true)
	stage = current_scene
	stage.run_seconds = 610
	stage.get_node("PatrolEncounter").change_alert(-5)
	for i in 5: await physics_frame
	check(Slots.same_revision(ordinary,Slots.read(Slots.AUTO)),"no periodic hardcore checkpoint")
	check(State.capture(stage).is_empty() and not State.blocked(stage).is_empty(),"hardcore cannot be manually captured")
	await title_from_pause(stage.get_node("Overlay/Location/PauseMenu"))
	var hard := Slots.read(Slots.AUTO)
	check(hard.data.hardcore and hard.data.initial_alert==40 and hard.data.shift.alert==35,"hardcore snapshot preserves both alerts")
	check(not Slots.write(2,hard.data),"no manual copy of hardcore snapshot")
	var invalid: Dictionary = hard.data.duplicate(true)
	invalid.hardcore = 1
	check(not Slots._can_restore(invalid),"reject malformed mode")
	invalid.hardcore = true
	invalid.initial_alert = 30
	check(not Slots._can_restore(invalid),"reject locked hardcore start")
	check(Progress.active_name()=="自动存档","auto label")
	await restore(24)
	stage = current_scene
	check(not Slots.load_run(self,hard.data,Slots.AUTO,hard),"home cannot load hardcore autosave")
	await launch(false)
	stage = current_scene
	menu = stage.get_node("Overlay/Location/PauseMenu")
	menu.open_menu()
	menu._open_saves(false)
	picker = menu.get_node("SaveMenu")
	check(picker.auto_row.disabled and picker.auto_record.data.hardcore,"hardcore auto disabled in game")
	picker.auto_row.pressed.emit()
	check(not picker.pending and not Slots.load_run(self,hard.data,Slots.AUTO,hard),"reject bypass from running factory")
	# Explicit scene change models starting at the title without selecting the save-and-return action.
	paused = false
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	check(Slots.same_revision(hard,Slots.read(Slots.AUTO)),"unrelated scene switches do not save")
	current_scene._open_saves()
	picker = current_scene.get_node("SaveMenu")
	check(not picker.auto_row.disabled and picker.auto_row.has_focus(),"title focuses the newest hardcore save")
	check(picker._slot_flags(picker.auto_record)=="硬核 · Lv.%d" % picker.auto_record.data.level and not picker.auto_row.tooltip_text.contains("预设"),"hardcore auto shows mode and level only")
	picker.auto_row.pressed.emit()
	await scene_changed
	await physics_frame
	stage = current_scene
	check(stage.hardcore and stage.player.build.progress.run_id==hard.data.id and stage.run_seconds>=610 and stage.get_node("PatrolEncounter").alert.value==35,"hardcore restored from main menu")
	menu = stage.get_node("Overlay/Location/PauseMenu")
	check(menu.open_menu() and menu.save_button.disabled,"manual save remains locked")
	menu._ask_abandon()
	menu.confirm_abandon.pressed.emit()
	await scene_changed
	await physics_frame
	var home = current_scene
	var rescued := Slots.read(Slots.AUTO)
	check(rescued.data.has("residence") and home.player.bed.on_surface and rescued.data.actor.position==home.player.position,"rescue autosaves home")
	await restore(Slots.AUTO)
	home = current_scene
	check(home.player.bed.on_surface and Slots.same_revision(rescued,Slots.read(Slots.AUTO)),"restored home does not auto-write")
	await restore(24)
	await launch(false)
	stage = current_scene
	stage._finish_escape()
	check(stage.report.saved,"reward credited before returning")
	var credit: int = stage.player.build.progress.credit
	stage.report._leave(false)
	await scene_changed
	await physics_frame
	var settled := Slots.read(Slots.AUTO)
	check(settled.data.has("residence") and settled.data.profile.progress.escape.credit==credit and not Slots.same_revision(rescued,settled),"return home stores settlement")
	await restore(Slots.AUTO)
	home = current_scene
	check(Progress.new().draw_prizes(1).size()==1 and not Slots.same_revision(settled,Slots.read(Slots.AUTO)),"draw saves to loaded autosave")
	var before := Slots.read(Slots.AUTO)
	var revision: Dictionary = Session.current.revision
	Session.current.revision = {}
	menu = home.hud.get_node("PauseMenu")
	menu.open_menu()
	menu.commands.get_node("ReturnToTitle").pressed.emit()
	check(current_scene==home and paused and Slots.same_revision(before,Slots.read(Slots.AUTO)),"failed autosave keeps scene and previous checkpoint")
	Session.current.revision = revision
	menu.commands.get_node("ReturnToTitle").pressed.emit()
	await scene_changed
	check(Slots.read(Slots.AUTO).data.has("residence") and not paused,"home return updates auto")
	await restore(24)
	await launch(true)
	stage = current_scene
	stage._finish_escape(true)
	await scene_changed
	await physics_frame
	var circle := Slots.read(Slots.AUTO)
	check(circle.data.has("residence") and not circle.data.get("hardcore",false) and circle.data.actor.position==current_scene.Art.RUG,"hardcore circle return saves the residence")
	check(circle.data.profile.progress.escape.credit==current_scene.player.build.progress.credit,"circle settlement in automatic save")
	check(Slots.same_revision(preset,Slots.read(24)) and Slots.read(1).is_empty(),"manual slots never overwritten")
	unload_current_scene()
	for i in 14: await process_frame
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("AUTO SAVES ",checks," checks ",errors," errors")
	quit(int(errors>0))
