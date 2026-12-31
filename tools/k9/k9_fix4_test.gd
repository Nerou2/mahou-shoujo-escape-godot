extends "res://tools/k9/k9_suite.gd"

const Progress = preload("res://player/escape_progress.gd")
const Gear = preload("res://mods/k9/equipment.gd")
const B = Gear.B
const Terms = Gear.Terms
const Alert = preload("res://factory/alert_rules.gd")
const State = preload("res://factory/run_state.gd")
const Slots = preload("res://factory/save_slots.gd")
const F = &"armbinder"
const H = &"thigh_root"

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

func storage():
	assert(OS.get_user_data_dir().contains("test-k9-gear"))
	assert(Progress.profile_prefix.begins_with("user://"))
	var base := OS.get_user_data_dir().path_join("probe")
	var home := base.path_join("local")
	var portable := base.path_join("Saves-K9-fix4")
	for folder in [home,portable,base.path_join("Saves")]:
		assert(DirAccess.make_dir_recursive_absolute(folder)==OK)
	var file = FileAccess.open(base.path_join("Saves/g3_run_1.sav"),FileAccess.WRITE)
	file.store_string("vanilla")
	file.close()
	assert(Progress.windows_prefix(home,portable)==portable.path_join("g3_"))
	file = FileAccess.open(home.path_join("g3_run_1.sav"),FileAccess.WRITE)
	file.store_string("local")
	file.close()
	assert(Progress.windows_prefix(home,portable)==home.path_join("g3_"))
	assert(Progress.windows_prefix(home,portable,func(folder): return folder==portable)==portable.path_join("g3_"))
	assert(FileAccess.get_file_as_string(portable.path_join("g3_run_1.sav"))=="local")
	assert(Progress.windows_prefix(home,portable)==portable.path_join("g3_"))
	assert(FileAccess.get_file_as_string(base.path_join("Saves/g3_run_1.sav"))=="vanilla")
	print("K9 STORAGE PASS")

func run():
	var reload := "--fix4_reload" in OS.get_cmdline_user_args()
	if reload:
		var saved = Slots.read(21)
		assert(saved.has("data"))
		set_meta(Slots.PENDING,saved.data)
	else:
		storage()
		set_meta(Terms.PENDING,{"k9_mode":3})
		set_meta(Terms.DRAFT_SEED,701)
	Alert.initial=90
	var stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	var p = stage.get_node("PatrolEncounter")
	var a = stage.player
	var b = a.body
	if reload:
		assert(p.iron_mounts.size()==1 and p.iron_mounts[0].health>0)
		assert(b.binding_at(F).has_lock and b.binding_at(H).k9_spec==Gear.C.STANDARD)
		assert(p.iron_unit and p.iron_unit.health>0)
		p.clear_iron_turrets()
		assert(p.iron_mounts.is_empty())
		print("K9 DEPLOY RELOAD PASS")
	else:
		assert(Terms.effective(13,true)==53 and Terms.effective(13,false)==13)
		var row := {"hard":true,"terms":{"k9_mode":3},"alert_danger":13}
		assert(Terms.settlement_danger(row)==26 and Terms.settlement_danger(row,true)==53)
		var profile = Progress.new()
		profile._record_clear(row)
		assert(profile.cleared_term_level("k9_mode")==3)
		print("K9 CLEAR MARK PASS")
		var old = b.inspection_snapshot()
		assert(not b.missing_inspection_site(old,b.inspection_locks()))
		assert(b.remove_binding(H))
		assert(b.missing_inspection_site(old,b.inspection_locks()))
		p._awaken()
		var boss = p.iron_unit
		assert(boss)
		boss.on_ranged_hit(Vector2.RIGHT)
		assert(boss.act==boss.Act.DEPLOY and boss.shield_left>0)
		for i in 121: boss._update_behavior(1.0/60)
		assert(p.iron_mounts.size()==1)
		var gun = p.iron_mounts[0]
		var start = gun.global_position
		a.apply_fitted_posture(a.Posture.SITTING,start+Vector2.RIGHT*36)
		gun.last_seen = a.global_position
		gun._fire()
		assert(gun.rounds.size()==1)
		for i in 20:
			if gun._advance_round(gun.rounds[0],1.0/60): break
		gun.rounds.clear()
		assert(b.binding_at(H) and b.binding_at(H).k9_spec==Gear.C.STANDARD)
		assert(b.add_lock(F))
		var prior = b.binding_at(F)
		p.alert.fit_uniform_piece(b,p.alert.ROLL_SLEEVE,p.rng)
		assert(b.binding_at(F)==prior and prior.has_lock)
		p._remember_loadout()
		var data = State.capture(stage)
		assert(data.build.skill_revision==2 and data.shift.iron_sites.size()==1 and data.k9.version==1)
		assert(Slots.write(21,data))
		print("K9 DEPLOY PASS")
	stage.queue_free()
	for i in 8: await process_frame
	await finish_suite()
