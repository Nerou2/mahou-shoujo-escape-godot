extends "res://tools/k9/k9_suite.gd"
const Gear = preload("res://mods/k9/equipment.gd")
const B = Gear.B
const Terms = Gear.Terms
const State = preload("res://factory/run_state.gd")
const Slots = preload("res://factory/save_slots.gd")
const Alert = preload("res://factory/alert_rules.gd")
const End = preload("res://mods/k9/ending.gd")
const F = &"armbinder"
const H = &"thigh_root"
const G = &"mouth"

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

func settle():
	for i in 3: await process_frame

func matrix():
	var body = preload("res://player/body_parts.gd").new()
	Terms.install({"k9_mode":3})
	var count := 0
	for pair in [[10,70],[99,10],[100,100]]:
		assert(Gear.add_paw(body,Gear.C.FRONT,pair[0],pair[0]==100))
		assert(Gear.add_paw(body,Gear.C.HIND,pair[1],pair[1]==100))
		for kind in [B.Kind.BALL_GAG,B.Kind.HARNESS_GAG]:
			for special in [false,true]:
				body.equip_binding(G,kind,special)
				assert(body.is_worn(G))
				for bits in 8:
					body.binding_at(F).has_lock = bool(bits & 1)
					body.binding_at(H).has_lock = bool(bits & 2)
					body.binding_at(G).has_lock = bool(bits & 4)
					assert(End.matches(body)==(special and bits==7))
					count += 1
				assert(body.remove_binding(G))
		assert(body.remove_binding(H) and body.remove_binding(F))
	body.free()
	Terms.install()
	assert(count==96)
	print("K9 END MATRIX PASS 96")

func run():
	var pending := "--ending_pending" in OS.get_cmdline_user_args()
	var reload := "--ending_reload" in OS.get_cmdline_user_args()
	if reload or pending:
		var saved = Slots.read(22 if pending else 21)
		assert(saved.has("data"))
		set_meta(Slots.PENDING,saved.data)
	else:
		matrix()
		set_meta(Terms.PENDING,{"k9_mode":3})
		set_meta(Terms.DRAFT_SEED,701)
	Alert.initial = 10
	var stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await settle()
	var a = stage.player
	var b = a.body
	var ui = a.get_node("K9Ending")
	if pending:
		assert(paused and ui.visible and not a.get_meta(End.ACK,false))
		ui.resume.pressed.emit()
		await settle()
		assert(not paused and a.get_meta(End.ACK))
		print("K9 END PENDING PASS")
		stage.queue_free()
		await process_frame
		await finish_suite()
		return
	assert(not ui.visible and not paused)
	if reload:
		assert(End.matches(b) and a.get_meta(End.ACK))
		var digest := FileAccess.get_sha256(Slots.path(21))
		b.equipment_changed.emit()
		await settle()
		assert(not paused and not ui.visible)
		print("K9 END RELOAD PASS")
		assert(b.unlock(H) and not a.get_meta(End.ACK))
		assert(b.add_lock(H))
		await settle()
		assert(paused and ui.visible)
		ui.finish.grab_focus()
		var accept := InputEventAction.new()
		accept.action = &"ui_accept"
		accept.pressed = true
		root.push_input(accept)
		accept = accept.duplicate()
		accept.pressed = false
		root.push_input(accept)
		await scene_changed
		assert(not paused and current_scene.scene_file_path == End.TITLE)
		assert(Slots.read(21).has("data") and digest==FileAccess.get_sha256(Slots.path(21)))
		print("K9 END TITLE PASS")
		await finish_suite()
		return
	# Seed 701 starts with the special harness. Inspection restores it and locks the set.
	var patrol = stage.get_node("PatrolEncounter")
	assert(b.binding_at(G).dildo_gag and not End.matches(b))
	assert(b.remove_binding(G))
	patrol._inspection_result()
	assert(End.matches(b))
	await settle()
	assert(paused and ui.visible)
	ui.resume.pressed.emit()
	assert(b.unlock(F) and b.unlock(G) and b.unlock(H))
	print("K9 END PATROL PASS")
	a.being_escorted = true
	for slot in [F,H,G]:
		assert(not End.matches(b))
		assert(b.add_lock(slot))
	assert(End.matches(b))
	await settle()
	assert(not ui.visible and not paused)
	a.being_escorted = false
	paused = true
	await settle()
	assert(not ui.visible and paused)
	paused = false
	await settle()
	assert(paused and ui.visible and ui.resume.has_focus())
	assert(root.get_visible_rect().encloses(ui.finish.get_global_rect()))
	assert(not ui.resume.get_global_rect().intersects(ui.finish.get_global_rect()))
	stage.get_node("PatrolEncounter")._remember_loadout()
	assert(Slots.write(22,State.capture(stage)))
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	root.push_input(cancel)
	await settle()
	assert(not paused and not ui.visible and a.get_meta(End.ACK))
	assert(b.unlock(G) and b.add_lock(G))
	await settle()
	assert(paused and ui.visible)
	assert(b.unlock(F))
	assert(not paused and not ui.visible and not a.get_meta(End.ACK))
	assert(b.add_lock(F))
	await settle()
	assert(paused and ui.visible)
	ui.resume.pressed.emit()
	await settle()
	assert(not paused and not ui.visible and a.get_meta(End.ACK))
	for point in b.egg_slots():
		if b.binding_at(point).kind==B.Kind.K9_TAIL: assert(b.remove_binding(point))
	b.equipment_changed.emit()
	await settle()
	assert(End.matches(b) and not ui.visible and a.get_meta(End.ACK))
	print("K9 END CONTINUE PASS")
	stage.get_node("PatrolEncounter")._remember_loadout()
	assert(Slots.write(21,State.capture(stage)))
	print("K9 END SAVE PASS")
	stage.queue_free()
	await process_frame
	await finish_suite()
