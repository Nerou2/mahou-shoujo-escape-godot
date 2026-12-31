extends "res://tools/verify_alert_start.gd"

const Draft := {"echo":1,"mask":1,"repeat":1}

func run() -> void:
	var prefix := "user://coin_opening_%d_%d_" % [OS.get_process_id(),Time.get_ticks_usec()]
	Progress.active_slot = 0
	Progress.profile_prefix = prefix
	Progress.storage_path = prefix+"progress.cfg"
	Build.storage_path = prefix+"talents.cfg"
	await _exercise_openings()
	unload_current_scene()
	await process_frame
	for path in [Progress.storage_path,Build.storage_path,Presets.path(),Slots.path(1),Slots.path(2)]:
		if FileAccess.file_exists(path):
			check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK,"coin opening: clean fixture "+path)
	print("COIN OPENING ",checks," checks ",errors," errors")
	quit(int(errors>0))

func _resume_slot(slot: int, initial: int, live: int) -> bool:
	var saved := Slots.read(slot)
	var loaded := saved.has("data") and Slots.load_run(self,saved.data)
	check(loaded,"coin opening: load slot %d"%slot)
	if not loaded: return false
	await scene_changed
	await physics_frame
	check(not has_meta(&"load_error") and current_scene.initial_alert==initial and
			current_scene.get_node("PatrolEncounter").alert.value==live,"coin opening: restore independent alerts in slot %d"%slot)
	return not has_meta(&"load_error")

func _exercise_openings() -> void:
	var scene: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	AlertRules.initial = 20
	set_meta(Terms.DRAFT_SEED,23456)
	change_scene_to_file(scene)
	await scene_changed
	await physics_frame
	var patrol = current_scene.get_node("PatrolEncounter")
	check(current_scene.initial_alert==20 and patrol.alert.value==20,"coin opening: clean profile respects selection")
	patrol.change_alert(5)
	check(Slots.write(1,State.capture(current_scene)),"coin opening: save before balance change")

	var p: Progress = current_scene.player.build.progress
	check(p.defeat_iron()>0,"coin opening: earn a legitimate balance")
	var pause_menu = current_scene.get_node("Overlay/Location/PauseMenu")
	check(pause_menu.open_menu() and paused,"coin opening: pause before changing the balance")
	p.archive.coins += 101
	pause_menu._return_to_title()
	await scene_changed
	Progress.Ledger._fixed.clear()
	var edited := Progress.new(false)
	check(edited.opening_locked() and edited.archive.coins==7+101,"coin opening: leaving while paused persists the balance edit")
	if not await _resume_slot(1,20,25): return

	# A matching selection must not make the effective opening writable.
	AlertRules.initial = 100
	set_meta(Terms.DRAFT_SEED,23456)
	change_scene_to_file(scene)
	await scene_changed
	await physics_frame
	current_scene.initial_alert = 0
	check(current_scene.initial_alert==100,"coin opening: selected maximum resists a direct write")
	var terms = await _choose_low_preset()
	if not terms: return
	click(terms.start)
	await scene_changed
	await physics_frame
	var stage = current_scene
	patrol = stage.get_node("PatrolEncounter")
	var entries := Presets.new().entries
	check(entries.has_all(["last","slot1","slot2"]) and AlertRules.initial==10 and entries.last.alert==10 and
			entries.last.selected==Draft and entries.slot1.alert==10 and entries.slot1.selected==Draft and
			entries.slot2.alert==100,"coin opening: actual rules leave menu and saved drafts alone")
	check(stage.initial_alert==100 and patrol.alert.value==100 and not stage.hardcore,"coin opening: low selection starts at maximum without hardcore")
	check(Terms.active=={"echo":1} and Terms.danger==1,"coin opening: prune incompatible terms and their dependent repeat")
	check(stage.player.body.is_worn(State.Binding.SUIT_FRONT),"coin opening: maximum starting equipment")
	check(patrol._reserve.size()==5 and patrol.turrets.size()==6 and stage.traps.plates.size()==50,"coin opening: maximum patrols, turrets and plates")
	var vaults: Array = stage.containers.filter(func(box): return not box.passcode.is_empty())
	check(vaults.size()==2 and vaults.all(func(box): return box.loot.size()==2),"coin opening: both vaults receive maximum stock")
	stage.initial_alert = 10
	patrol.alert.value = 10
	check(patrol.alert.value==100,"coin opening: direct live value write cannot lower the opening")
	patrol.change_alert(-5)
	check(stage.initial_alert==100 and patrol.alert.value==95,"coin opening: protect the snapshot and allow normal alert decay")
	check(Slots.write(2,State.capture(stage)),"coin opening: save after alert decay")
	if not await _resume_slot(2,100,95): return
	check(Terms.active=={"echo":1},"coin opening: restore the actual terms")
	current_scene._finish_escape()
	check(current_scene.report.saved,"coin opening: settlement remains available")
	current_scene.report._leave(true)
	await scene_changed
	terms = current_scene.hub.get_node("TermsMenu")
	check(terms.alert==10 and terms.selected==Draft,"coin opening: replay offers original choices")
	click(terms.start)
	await scene_changed
	await physics_frame
	var last: Dictionary = Presets.new().entries.last
	check(current_scene.initial_alert==100 and current_scene.get_node("PatrolEncounter").alert.value==100
			and last.alert==10 and last.selected==Draft,"coin opening: restart keeps selected preset and enforces maximum")

func _choose_low_preset():
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await create_timer(.5).timeout
	click(current_scene.get_node("Menu/Load"))
	current_scene.get_node("SaveMenu").rows[1].pressed.emit()
	await scene_changed
	current_scene.hub.opening_seed = 23456
	current_scene.hub.depart()
	await process_frame
	var terms = current_scene.hub.get_node("TermsMenu")
	click(terms.levels[10])
	click(terms.levels[1])
	check(terms.alert==10 and terms.hard.disabled,"coin opening: door reflects selected alert")
	for i in 11:
		click(terms.levels[i])
		check(terms.alert==i*10 and terms.levels[i].button_pressed and terms.hard.disabled==(i<4),
				"coin opening: select alert %d"%(i*10))
	click(terms.levels[1])
	for key in Draft: terms.toggle(key,Draft[key])
	click(terms.preset_button)
	await process_frame
	check(terms.preset_rows.size()==3,"coin opening: preset slots remain available")
	if terms.preset_rows.size()!=3: return null
	click(terms.preset_rows[0].save)
	click(terms.levels[10])
	click(terms.preset_rows[1].save)
	click(terms.preset_rows[0].apply)
	check(terms.alert==10 and terms.levels[1].button_pressed and terms.selected==Draft and
			terms.summary.total==Terms.points(Draft)+Terms.alert_points(10),"coin opening: low preset restores its selected rules and score")
	click(terms.preview)
	check(terms.preview_area and not terms.preview_area.model.is_worn(State.Binding.SUIT_FRONT),"coin opening: preview follows selection")
	return terms
