extends SceneTree

const State := preload("res://factory/run_state.gd")
const Slots := State.Slots
const Progress := Slots.Progress
const Session := Progress.Session
const Build := Slots.Profiles.Build
const Options := preload("res://factory/display_options.gd")
const Passage := preload("res://factory/scene_passage.gd")
const Rules := preload("res://factory/terms_presets.gd")
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error("RPG saves: "+label)
		errors += 1

func first_spell() -> StringName:
	var bar = current_scene.hud.get_node("MagicHUD")
	return bar.buttons.find_key(bar.actions.get_child(0)).id

func restore(index: int) -> void:
	var record := Slots.read(index)
	if not record.has("data") or not Slots.load_run(self,record.data,index,record):
		push_error("RPG saves: load %d" % index)
		quit(1)
		return
	await scene_changed
	await physics_frame

func run() -> void:
	var folder := "user://rpg_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_absolute(folder)
	var old := folder.path_join("g2_escape_progress_preset.cfg")
	var prior := ConfigFile.new()
	prior.set_value("escape","credit",12000)
	check(prior.save(old)==OK,"seed previous profile")
	var digest := FileAccess.get_sha256(old)
	Progress.profile_prefix = Progress.select_prefix(DirAccess.get_files_at(folder),folder)
	Progress.storage_path = Progress.profile_prefix+"escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix+"talents.cfg"
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	var title = current_scene
	check(title.start_button.text=="新游戏" and title.get_node("Menu/Load").text=="读取存档","entry labels")
	check(Progress.profile_prefix.ends_with("g3_") and FileAccess.get_sha256(old)==digest,"ignore and preserve previous preset")
	DirAccess.remove_absolute(old)
	var preset := Slots.read(24)
	check(preset.has("data") and preset.data.slot==1 and Slots.read(1).is_empty(),"fresh preset in 24 only")
	title.start_button.pressed.emit()
	var picker = title.get_node("SaveMenu")
	picker._show_page(5)
	check(picker._slot_flags(picker.records[23])=="Lv.%d" % picker.records[23].data.level and not picker.rows[23].accessibility_name.contains("预设"),"starter uses standard level label")
	picker.rows[23].pressed.emit()
	check(picker.confirm.visible and picker.back.has_focus(),"occupied slot asks before overwrite")
	picker.back.pressed.emit()
	picker._show_page(0)
	picker.rows[0].pressed.emit()
	await scene_changed
	check(Session.current.number==1 and Progress.new().level==1 and Progress.new().archive.coins==0,"new game is blank")
	check(Slots.same_revision(preset,Slots.read(24)),"new game leaves preset intact")
	var first := Slots.read(1)
	var first_build := Build.new()
	var first_rules := Rules.new()
	var first_state := State.capture(current_scene)
	check(Slots.save_auto(first_state),"first automatic snapshot")
	check(Slots.write(5,first.data),"seed occupied destination")
	await restore(24)
	var home = current_scene
	var build := Build.new()
	check(build.progress.level==18 and build.progress.archive.coins==80 and build.loadout.size()>1,"read starter")
	var before := build.snapshot()
	var original_outfit := Options.fabric_style
	var bar = home.hud.get_node("MagicHUD")
	var original_spell = bar.actions.get_child(0)
	var moved_spell = bar.actions.get_child(1)
	var original_name := first_spell()
	bar._swap_slots(original_spell,moved_spell)
	var outfit := Options.Fabric.BLACK if original_outfit == Options.Fabric.PEARL else Options.Fabric.PEARL
	var unlocks := build.progress.archive.duplicate(true)
	unlocks.skins = [Options.Skins.CASUAL,Options.Skins.DEFECT]
	check(build.progress._commit(unlocks,build.progress.tapes),"unlock wardrobe fixture")
	check(Options.store_option("portrait","iron_skin",Options.Skins.DEFECT),"select robot")
	check(Options.store_option("portrait","pearl",Options.FABRIC_VALUES[outfit]) and Options.store_option("portrait","home_skin",Options.Skins.CASUAL),"select field and home outfits")
	check(not Slots.save_auto(first_state) and not Slots.checkpoint(6,first_state,{}) and Slots.read(6).is_empty(),"reject mixed actor and profile")
	build.equip(build.loadout.back(),false)
	build.set_skill(&"swift",false)
	check(build.save() and Build.new().snapshot()!=before,"edit skills and spells")
	home.hub.show()
	home.hub.build_changed.emit(build)
	home.hub.hide()
	await process_frame
	bar = home.hud.get_node("MagicHUD")
	bar._swap_slots(bar.actions.get_child(0),bar.actions.get_child(1))
	var moved_name := first_spell()
	check(Rules.new().save("last",{"weak":1},50,true),"save departure draft")
	check(Slots.same_revision(preset,Slots.read(24)),"configuration edits are manual")
	check(Slots.checkpoint(2,State.capture(home),{}),"save as 02")
	var second := Slots.read(2)
	var previous: Vector2 = home.player.position
	home.hub.pool()
	var pool = home.hub.get_child(-1)
	pool._pull(10)
	var drawn := Slots.read(2)
	check(not Slots.same_revision(drawn,second) and drawn.data.profile.progress.escape.archive.draws==10,"ten pulls persisted before reveal")
	check(drawn.data.profile.progress.escape.archive.coins==70 and drawn.data.actor.position==previous,"paid wallet and home saved together")
	check(Slots.same_revision(first,Slots.read(1)) and Slots.same_revision(preset,Slots.read(24)),"only current slot changed")
	await restore(2)
	home = current_scene
	check(Options.iron_triad and Options.home_casual and Options.fabric_style==outfit and first_spell()==moved_name,"wardrobe and spell order restored")
	check(not build.save(),"stale build cannot write after same-origin reload")
	check(Progress.new().archive==drawn.data.profile.progress.escape.archive and Build.new().snapshot()==build.snapshot(),"load exact inventory, pity and loadout")
	check(home.hub.draft.hardcore and State.Terms.active.is_empty() and not State.Alert.hardcore_requested and State.Alert.initial==0,"home ignores factory rules")
	check(State.blocked(home).is_empty() and not State.capture(home).is_empty(),"home remains saveable")
	check(Progress.new().draw_prizes(1).size()==1 and Slots.read(2).data.profile.progress.escape.archive.coins==69,"second autosave advances revision")
	var old_progress := Progress.new()
	var old_rules := Rules.new()
	var changed := State.capture(home)
	check(Slots.save_auto(changed) and Slots.read(Slots.AUTO).data.profile==changed.profile,"automatic slot switches branch")
	check(Slots._read(Slots.path(Slots.AUTO)+".bak").data.profile==changed.profile,"automatic backup follows new branch")
	check(Slots.checkpoint(5,changed,Slots.read(5)),"save as over different game")
	var broken := FileAccess.open(Slots.path(5),FileAccess.WRITE)
	broken.store_8(0)
	broken.close()
	var recovered := Slots.read(5)
	check(recovered.get("backup",false) and recovered.data.profile==changed.profile,"corrupt primary recovers only new occupant")
	check(Slots.checkpoint(5,changed,recovered),"repair fallback")
	await restore(2)
	check(Slots.write(2,first.data),"simulate concurrent overwrite")
	var stale := Progress.new()
	var wallet := stale.archive.duplicate(true)
	check(stale.draw_prizes(1).is_empty() and Progress.new().archive==wallet and stale.archive==wallet,"failed autosave rolls back draw and price")
	check(Slots.same_revision(first,Slots.read(2)),"concurrent writer preserved")
	set_meta(Passage.RETURNING_HOME,true)
	set_meta(Passage.REPLAY,{"alert":100})
	set_meta(State.Terms.DRAFT_SEED,77)
	var auto_before := Slots.read(Slots.AUTO)
	await restore(24)
	check(not has_meta(Passage.REPLAY) and not has_meta(Passage.RETURNING_HOME) and Slots.same_revision(auto_before,Slots.read(Slots.AUTO)),"loading bypasses pending return")
	check(not old_rules.save("last",{},20,false) and old_progress.draw_prizes(1).is_empty() and not Slots.save_auto(changed),"stale same-origin writers rejected")
	check(not Options.iron_triad and not Options.home_casual and Options.fabric_style==original_outfit and first_spell()==original_name,"original wardrobe and spell order isolated")
	check(Build.new().snapshot()==before and Progress.new().archive.coins==80 and Rules.new().entries.is_empty(),"load original snapshot")
	var damaged: Dictionary = preset.data.duplicate(true)
	damaged.profile.progress.escape.erase("archive")
	check(not Slots.write(3,damaged) and Slots.read(3).is_empty(),"reject incomplete wallet")
	var transfer := preload("res://factory/save_transfer.gd").new()
	transfer.setup(ThemeDB.fallback_font,Progress.profile_prefix,1)
	root.add_child(transfer)
	await process_frame
	check(transfer.slot_picker.get_selected_id()==transfer.RUN_BASE+24,"transfer selects active game")
	var zip := ProjectSettings.globalize_path(folder.path_join("profile.zip"))
	check("存档 24" in transfer.status.text and "预设" not in transfer.status.text,"manager names the current game")
	check(transfer._export_zip(zip,1) and "存档 24" in transfer.status.text and "预设" not in transfer.status.text,"export uses selected save name")
	check(transfer._import_zip(zip,2) and "预设" not in transfer.package_label.text,"read exported RPG progress")
	transfer.queue_free()
	check(not FileAccess.file_exists(Progress.storage_path) and not FileAccess.file_exists(Build.storage_path),"no global writes")
	await restore(1)
	check(not first_build.save() and not first_rules.save("last",{},0,false),"reloading same slot invalidates previous handles")
	check(Slots.checkpoint(6,State.capture(current_scene),{}),"copy blank game")
	check(Rules.new().save("last",{},20,false) and Slots.checkpoint(6,State.capture(current_scene),Slots.read(6)),"save draft in sibling")
	await restore(1)
	check(Rules.new().entries.is_empty() and Slots.same_revision(first,Slots.read(1)),"two games with origin zero keep independent drafts")
	await restore(6)
	check(current_scene.hub.draft.alert==20 and Progress.new().archive.coins==0,"sibling draft survives reload")
	check(Slots.erase(24,preset,Slots.deletion_revision(24)).is_empty(),"remove preset")
	check(Slots.import_profiles().is_empty() and Slots.read(24).is_empty(),"no repeat migration")
	unload_current_scene()
	await create_timer(.4).timeout
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("RPG SAVES ",checks," checks ",errors," errors")
	quit(int(errors>0))
