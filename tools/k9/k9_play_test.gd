extends "res://tools/k9/k9_suite.gd"
const Gear = preload("res://mods/k9/equipment.gd")
const Terms = Gear.Terms
const B = Gear.B
const A = preload("res://mods/k9/actions.gd")
const Alert = preload("res://factory/alert_rules.gd")
const Slots = preload("res://factory/save_slots.gd")
const State = preload("res://factory/run_state.gd")
const F = &"armbinder"
const H = &"thigh_root"
var stage
var a
var b
var p

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

func frames(count:int):
	for i in count: await process_frame

func start(map_seed:int,level:int):
	set_meta(Terms.PENDING,{"k9_mode":3})
	set_meta(Terms.DRAFT_SEED,map_seed)
	Alert.initial = level
	stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await frames(4)
	a = stage.player
	b = a.body
	p = stage.get_node("PatrolEncounter")
	p.rng.seed = map_seed

func walk():
	var origin = a.global_position
	for i in 2400:
		if not a.exhausted and not a.locked: break
		await process_frame

	if a.k9_prone: a.set_posture(a.Posture.SUPINE)
	Input.action_press("move_east")
	for i in 900:
		await process_frame
		if a.k9_prone and not a.locked: a.set_posture(a.Posture.SUPINE)
		if a.global_position.distance_to(origin)>1.5 and p.can_engage(): break
	Input.action_release("move_east")
	await frames(2)
	assert(a.global_position.distance_to(origin)>1.5 and p.can_engage())

# Place the encounter outside the return door; all nodes run on normal engine frames.
func capture(iron:bool):
	var door = p.destination_door
	var origin = door.to_global(Vector2(p._passage_x(door),-36))
	a.apply_fitted_posture(a.Posture.SITTING,origin)
	if iron: p._awaken()

	var unit = p.iron_unit if iron else p._nearest_box(origin)
	assert(unit)
	unit.global_position = origin + Vector2(32,0)
	unit.rotation = unit.global_position.angle_to_point(origin)
	unit.special.cooldown = 10.0
	a.stamina = 1
	unit.begin_chase(false)
	if iron: unit._hit_player(a.stamina,false)
	var n = stage.custody_count
	var ui = a.get_node("K9Ending")
	var stored := false
	for i in 2500:
		await process_frame
		if ui.visible: ui.resume.pressed.emit()
		if not stored and p._carrier and p._stage == p.Transfer.FITTING:
			stored = true
			assert(p._carrier==unit and p._carrier.iron==iron)
			assert(State.blocked(stage).is_empty() and Slots.write(21 if iron else 22,State.capture(stage)))
		if stage.custody_count>n and not a.being_escorted: break
		if i%500==499: print("waiting ",i,a.global_position,p._stage,paused,p._carrier)
	await frames(3)
	if ui.visible: ui.resume.pressed.emit()
	print("end ",a.global_position," ",stage.custody_count," ",p.alert.value," ",p._stage," ",a.being_escorted,p._recovering," ",stage.run_seconds)
	assert(stored and stage.custody_count==n+1 and not a.being_escorted and not p._carrier)
	assert(p.alert.value==100 if iron else p.alert.value>=90 and p.alert.value<100)
	assert(not b.is_worn(B.SUIT_FRONT))
	for slot in [F,H]:
		assert(b.binding_at(slot).k9_spec==(Gear.C.PLUS if iron else Gear.C.STANDARD))


# Stage an unlocked, loosened paw at an accessible cart. Use the live input loop.
func attempt(slot):
	var item = b.binding_at(slot)
	assert(item.k9_spec==Gear.C.PLUS)
	if item.has_lock: assert(b.unlock(slot))
	if not B.K9Plus.ready(item): item.receive_escape_damage(4000,B.Method.STRUGGLE,false)
	for i in 1200:
		if not a.exhausted and not a.locked and not a.step.active: break
		await process_frame
	var hook
	for h in a.hook_sources:
		if h.mount_height != h.Height.LOW or h.remaining<=0: continue
		a.apply_fitted_posture(a.Posture.CROUCHING,h.global_position+h.inward*17.0)
		a.marker.global_rotation=Vector2.UP.angle_to(-h.inward if slot==F else h.inward)
		if a.test_move(a.global_transform,Vector2.ZERO,null,0.08,true): continue
		if h.first_available(a)==slot and stage._nearest_interaction(Vector2.INF,false)==h:
			hook=h
			break

	assert(hook and stage._finish_interaction(hook,0,&""))
	var hud = stage.get_node("Overlay/Location")
	var game = hud.hook_trial
	assert(game and game.reference_slot==slot)
	var actions = ["move_west","move_east","move_north","move_south"]
	for i in 450:
		for key in actions: Input.action_release(key)
		if not hud.hook_trial: break
		if game._released_mask:
			await process_frame
			continue
		var delta = game.pin-game.points[slot].aim
		if absf(delta.x)>3: Input.action_press(actions[1 if delta.x>0 else 0])
		if absf(delta.y)>3: Input.action_press(actions[3 if delta.y>0 else 2])
		await process_frame
	for key in actions: Input.action_release(key)

	assert(not hud.hook_trial and not a.restraint_controls)

func drive(slot):
	for attempt_id in 8:
		await attempt(slot)
		if not b.is_worn(slot): return
		await frames(8)
	assert(false,"hook attempts exhausted")

func load_checkpoint(slot:int):
	var saved = Slots.read(slot)
	assert(saved.has("data") and not saved.get("backup",false))
	set_meta(Slots.PENDING,saved.data)
	stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await frames(3)
	a = stage.player
	b = a.body
	p = stage.get_node("PatrolEncounter")
	assert(stage.run_seed==1234 and stage.custody_count==(1 if slot==22 else 2))
	if slot!=20:
		assert(a.being_escorted and p._carrier.iron==(slot==21))
		for i in 1800:
			if not a.being_escorted: break
			await process_frame
		await frames(3)
		var ui = a.get_node("K9Ending")
		if ui.visible: ui.resume.pressed.emit()
		assert(not a.being_escorted and not p._carrier)
		for point in [F,H]:
			assert(b.binding_at(point).k9_spec==(Gear.C.PLUS if slot==21 else Gear.C.STANDARD))
		await walk()
	else:
		assert(not A.front(b) and not A.hind(b) and A.present(b))
	stage.queue_free()
	await frames(8)

func run():
	if "--play_reload" in OS.get_cmdline_user_args():
		for slot in [22,21,20]: await load_checkpoint(slot)
		print("K9 PLAY RELOAD PASS")
		await finish_suite()
		return
	for map_seed in [701,700,1234]:
		await start(map_seed,84)
		print("map ",map_seed)
		await walk()
		await capture(false)
		await walk()
		await capture(true)
		await walk()
		await drive(F)
		await drive(H)
		assert(not A.front(b) and not A.hind(b) and A.present(b))
		assert(Slots.write(20,State.capture(stage)))
		stage.queue_free()
		await frames(8)
	print("K9 PLAY PASS 3")
	await finish_suite()
