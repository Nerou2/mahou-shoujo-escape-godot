extends "res://tools/k9/k9_suite.gd"

const Gear = preload("res://mods/k9/equipment.gd")
const Terms = Gear.Terms
const B = Gear.B
const Alert = preload("res://factory/alert_rules.gd")
const F = &"armbinder"
const H = &"thigh_root"

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

const A = preload("res://mods/k9/actions.gd")
const DT = 1.0/60

func run():
	for sample in [[10,false,3],[92,false,3],[92,true,1],[92,true,2],[92,true,3]]:
		await check_route(sample[0],sample[1],sample[2])
	print("K9 ESCORT PASS 5")
	await finish_suite()

func check_route(level:int,boss:bool,mode:int):
	set_meta(Terms.PENDING,{"k9_mode":mode})
	set_meta(Terms.DRAFT_SEED,701)
	Alert.initial = level
	var stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	var a = stage.player
	var b = a.body
	var p = stage.get_node("PatrolEncounter")
	p.rng.seed = 701
	print("escort ",[mode,level,boss])
	if level == 10:
		var hind = b.binding_at(H)
		var durability = hind.durability
		var gag = b.binding_at(&"mouth").dildo_gag
		assert(b._remove_binding(F) and b._remove_binding(&"mouth"))
		p._inspection_result()
		assert(p.alert.value == 12 and b.binding_at(F).k9_spec == Gear.C.LIGHT)
		assert(hind == b.binding_at(H) and hind.has_lock)
		assert(is_equal_approx(hind.durability,durability + hind.initial_for(B.Method.STRUGGLE)*0.2))
		assert(b.binding_at(&"mouth").kind == B.Kind.HARNESS_GAG and b.binding_at(&"mouth").dildo_gag == gag)
		assert(b._remove_binding(F) and b._remove_binding(H))
		p._inspection_result()
		assert(p.alert.value < 12 and not A.front(b) and not A.hind(b) and A.present(b))
		print("K9 INSPECTION PASS")
	var door = p.destination_door
	# Start in a clear aisle outside the tool room. Drive the real escort states.
	var origin = door.to_global(Vector2(p._passage_x(door),-36))
	a.apply_fitted_posture(a.Posture.SITTING,origin)
	var unit = (p.iron_unit if p.iron_unit else p._create_unit(p.Patrol.Kind.BOX,true)) if boss else p._nearest_box(origin)
	unit.global_position = origin + Vector2(32,0)
	unit.begin_chase(false)
	assert(not unit.test_move(unit.global_transform,Vector2.ZERO,null,0.08,true))
	assert(not a.test_move(a.global_transform,Vector2.ZERO,null,0.08,true))
	assert(unit.has_line_to(origin) and unit.mode == p.Patrol.Mode.CHASE)
	if boss: unit._hit_player(a.stamina,false)
	else:
		unit.rotation = unit.global_position.angle_to_point(origin)
		unit.special.cooldown = 10.0
		a.stamina = 1
		for i in 300:
			if a.exhausted: break
			unit._physics_process(DT)
		assert(p._pending_defeat.has(unit))
	assert(a.exhausted)
	var prior = p.alert.value
	var towed := false
	var phases := []
	for tick in 1800:
		if not p._building.is_empty() and p._building[0].build_rows(100): p._building.pop_front()
		if p._carrier:
			assert(p._carrier == unit and a.being_escorted)
			if not phases.has(p._stage):
				phases.append(p._stage)
			if p.is_towing() and a.global_position.distance_to(p._return_point) < 90: towed = true
			p._advance_escort(DT)
		elif tick==0: p._physics_process(DT)
		elif p._dispatch: p._advance_dispatch(DT)
		else: break
	assert(phases == [p.Transfer.COLLECT,p.Transfer.RETURN_PLAYER,p.Transfer.FITTING,p.Transfer.LEAVE_CELL])
	assert(towed and not a.being_escorted and not p._carrier and door.is_closed())
	assert(a.global_position.is_equal_approx(p._return_point) and p.alert.value == mini(prior + 8,100))
	if level == 10:
		assert(not A.front(b) and not A.hind(b))
	elif boss and mode == 3:
		assert(not b.is_worn(B.SUIT_FRONT))
		for slot in [F,H]:
			assert(b.binding_at(slot).k9_spec == Gear.C.PLUS and p._last_loadout[slot].k9_spec == Gear.C.PLUS)
		walk_to_hooks(stage,a,b)
	else:
		assert(not A.present(b))
		assert(b.binding_at(B.SUIT_FRONT).kind == (B.Kind.LATEX_SUIT_II if boss else B.Kind.LATEX_SUIT))
	stage.queue_free()
	await process_frame

# Each approach starts in the cart aisle, outside the interaction radius.
func walk_to_hooks(stage,a,b):
	for i in 900:
		if not a.locked and a.recovery_stage() >= a.Recovery.CRAWL: break
		a._physics_process(DT)
	assert(not a.locked and a.recovery_stage() >= a.Recovery.CRAWL)
	var count := 0
	for slot in [F,H]:
		b.binding_at(slot).receive_escape_damage(3000,B.Method.STRUGGLE,false)
		if b.binding_at(slot).has_lock: assert(b.unlock(slot))
		for hook in a.hook_sources:
			if hook.mount_height != hook.Height.LOW: continue
			var start = hook.global_position + hook.inward * 37.0
			a.apply_fitted_posture(a.Posture.SITTING,start)
			a.marker.global_rotation = Vector2.UP.angle_to(-hook.inward if slot == F else hook.inward)
			assert(not a.test_move(a.global_transform,Vector2.ZERO,null,0.08,true))
			assert(not hook.available(a,slot))
			var speed = a.movement_speed(false,a.base_move_speed()*a.POSTURE_MOVEMENT[a.posture].move)
			for i in 1800:
				if hook.available(a,slot) and stage._nearest_interaction(Vector2.INF,false)==hook: break
				if a.perform_motion(-hook.inward*speed*DT): break
			assert(start.distance_to(a.global_position) >= 13.9 and hook.first_available(a)==slot)
			assert(stage._nearest_interaction(Vector2.INF,false)==hook)
			count += 1
	assert(count == 12)
	print("K9 APPROACH PASS 12")
