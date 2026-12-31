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
	for scenario in ["devices","box","iron","edge","center","vanilla"]:
		await run_scene(scenario)
	await finish_suite()

func run_scene(scenario: String):
	set_meta(Terms.PENDING,{"k9_mode":0 if scenario=="vanilla" else 3})
	set_meta(Terms.DRAFT_SEED,701)
	Alert.initial = 92
	var stage = load("res://factory.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	var a = stage.player
	var b = a.body
	var p = stage.get_node("PatrolEncounter")
	if scenario == "vanilla":
		var rules = stage.alarm_gates.values()[0].rules
		assert(not A.present(b))
		for i in 2:
			var expected = not bool(b.trait_of("feet_bound")) and not bool(b.trait_of("ankles_together"))
			assert((rules.status(rules.Rule.FREE_FEET,a,p,&"")==rules.Status.PASS)==expected)
			for slot in b._worn.keys(): b.remove_binding(slot)
		print("K9 VANILLA GATE PASS")
	elif scenario == "devices":
		devices(stage,a,b,p)
	else:
		long_route(a,b,p,scenario)
	stage.queue_free()
	await process_frame

func devices(stage,a,b,p):
	p.rng.seed = 701
	var gate = stage.alarm_gates.values()[0]
	var rules = gate.rules
	for rule in [rules.Rule.WRISTS,rules.Rule.LEGS,rules.Rule.UPPER_LOWER,rules.Rule.CUSTODY]:
		assert(rules.status(rule,a,p,&"")==rules.Status.PASS)
	for rule in [rules.Rule.FREE_HANDS,rules.Rule.FREE_FEET,rules.Rule.ANKLES]:
		assert(rules.status(rule,a,p,&"")==rules.Status.FAIL)
	var arm
	for fixture in stage.capture_arms:
		if place(a,fixture,50):
			arm = fixture
			break
	assert(arm and b.remove_binding(H))
	assert(rules.status(rules.Rule.FREE_FEET,a,p,&"")==rules.Status.PASS)
	var front = b.binding_at(F)
	for i in 450:
		arm._physics_process(DT)
		if A.hind(b): break
	assert(a.capture_arm == arm and b.binding_at(F)==front and A.hind(b))
	assert(b.binding_at(H).k9_spec == Gear.C.STANDARD)
	print("K9 ARM PASS")
	var magic = stage.miracle
	var time_scale = Engine.time_scale
	a.build.rank_choices[&"miracle"] = 2
	a.starlight = 100
	magic.activate()
	assert(not a.capture_arm and b.miracle_rank == 2 and not A.active(b))
	assert(rules.status(rules.Rule.FREE_FEET,a,p,&"")==rules.Status.PASS)
	assert(b.remove_binding(F))
	assert(p.alert.add_random(b,p.rng,false)==&"" and not A.front(b))
	a.apply_fitted_posture(a.Posture.STANDING,a.global_position)
	assert(is_equal_approx(a.miracle_time,12.5))
	for i in 601: magic._physics_process(DT)
	assert(b.miracle_rank==2)
	for i in 150: magic._physics_process(DT)
	assert(is_equal_approx(Engine.time_scale,time_scale))
	assert(not b.miracle_rank and A.no_feet(b) and a.posture != a.Posture.STANDING)
	print("K9 MIRACLE PASS")
	var gun
	for t in p.turrets:
		if place(a,t,46):
			gun = t
			break
	assert(gun)
	var stock = gun.stock
	var warning := false
	var shot := false
	for i in 150:
		gun._physics_process(DT)
		warning = warning or gun.warning_left > 0
		shot = shot or not gun.rounds.is_empty()
		if A.front(b): break
	assert(warning and shot and stock-1 == gun.stock and A.front(b))
	assert(b.binding_at(F).k9_spec == Gear.C.STANDARD)
	print("K9 TURRET PASS")
	var drone
	for u in p.units:
		if u.kind == p.Patrol.Kind.DRONE:
			drone = u
			break
	assert(drone and b.remove_binding(H))
	p.alert.value = 49
	a.stamina = 10
	var ammo = drone.stock
	for i in 8:
		drone._drone_action()
		if A.hind(b): break
	assert(A.hind(b) and b.binding_at(H).k9_spec == Gear.C.LIGHT and drone.stock==ammo-1)
	assert(b.binding_at(F).k9_spec == Gear.C.STANDARD)
	print("K9 DRONE PASS")
	gate.rules.conditions[0] = rules.Rule.FREE_FEET
	var prior = p.alert.value
	a.apply_fitted_posture(a.Posture.SITTING,gate.to_global(Vector2(0,-2)))
	gate._physics_process(DT)
	a.global_position = gate.to_global(Vector2(0,2))
	gate._physics_process(DT)
	assert(gate.failed_check == gate.label(rules.Rule.FREE_FEET) and p.alert.value == prior+6)
	print("K9 GATE PASS")
	# Isolate the two paws to make the base game's random finale deterministic.
	for slot in b._worn.keys():
		if slot not in [F,H]: b.remove_binding(slot)
	if b.binding_at(F).has_lock: assert(b.unlock(F))
	if not b.binding_at(H).has_lock: b.add_lock(H)
	a.build.rank_choices[&"miracle"] = 3
	a.starlight = 100
	magic.activate()
	assert(b.miracle_rank==3)
	magic.activate()
	assert(a.finale_time>0)
	for i in 170: magic._physics_process(DT)
	assert(not b.miracle_rank and not A.front(b) and A.hind(b) and b.binding_at(H).has_lock)
	assert(A.no_feet(b) and is_equal_approx(Engine.time_scale,time_scale))
	print("K9 FINALE PASS")

func place(a,node,dist:float):
	for i in 32:
		var pos = node.global_position+Vector2.from_angle(i*PI/16)*dist
		a.apply_fitted_posture(a.Posture.SITTING,pos)
		if a.test_move(a.global_transform,Vector2.ZERO,null,0.08,true): continue
		if node.has_method("_can_target"):
			if node._can_target(pos,dist*dist): return true
		elif node.has_line_to(pos): return true
	return false

func long_route(a,b,p,scenario:String):
	var iron := scenario != "box"
	var simultaneous := scenario in ["edge","center"]
	# Use a patrol post well outside the tool room and keep the escape path intact.
	var unit = p._nearest_box(Vector2(2400,900))
	var origin = unit.global_position + Vector2(32,0)
	a.apply_fitted_posture(a.Posture.SITTING,origin)
	assert(origin.distance_to(p._return_point)>900)
	assert(not a.test_move(a.global_transform,Vector2.ZERO,null,0.08,true))
	p.rng.seed = 701
	var drone
	for u in p.units:
		if u.kind==p.Patrol.Kind.DRONE:
			drone = u
			break
	drone.global_position = origin + Vector2(0,28)
	var box = unit
	var team = [box,drone]
	if iron:
		unit = p._create_unit(p.Patrol.Kind.BOX,true)
		unit.global_position = origin+Vector2(38,0)
		team.append(unit)
	for enemy in team:
		assert(not enemy.test_move(enemy.global_transform,Vector2.ZERO,null,0.08,true))
		assert(enemy.has_line_to(origin))
		enemy.begin_chase(false)
		assert(p._chasing_actor(enemy))
	unit.rotation = unit.global_position.angle_to_point(origin)
	unit.special.cooldown = 10.0
	if iron:
		assert(p.support.fighters.has(box) and p.support.fighters.has(drone))
		a.stamina = 30
		a.mana = 0
		assert(b.remove_binding(H))
		if simultaneous:
			for i in 300:
				if not p._pending_defeat.is_empty(): break
				for member in team: member._physics_process(DT)
				p.support.advance(DT)
			assert(p._pending_defeat.size()==3)
			# With a shared defeat the base game only assigns Iron inside the inset view.
			var camera = p.get_parent().camera
			var sight = p.get_parent().get_node("Sight")
			camera.global_position = a.global_position
			camera.reset_smoothing()
			camera.force_update_scroll()
			var target = 0.5 if scenario=="center" else 0.95
			var previous = sight.view()
			camera.global_position += unit.global_position - previous.position - previous.size*Vector2(target,0.5)
			camera.reset_smoothing()
			camera.force_update_scroll()
			var view = sight.view()
			var margin = view.size*p.IRON_ESCORT_INSET
			iron = scenario=="center"
			print("carrier view ",view,unit.global_position)
			assert(Rect2(view.position+margin,view.size-2*margin).has_point(unit.global_position)==iron)
			if not iron: unit = box
		else:
			var grabbed := false
			var blocked_support := false
			for i in 5000:
				if p._carrier: break
				unit._physics_process(DT)
				if a.capture_arm == unit:
					grabbed = true
					blocked_support = p.support.hold_special(box) and p.support.hold_special(drone)
			assert(blocked_support)
			assert(grabbed and p._carrier == unit and not a.capture_arm)
			assert(A.hind(b) and b.binding_at(H).k9_spec == Gear.C.STANDARD)
	else:
		a.stamina = 1
		for i in 300:
			if a.exhausted: break
			unit._physics_process(DT)
		assert(p._pending_defeat.has(drone) and p._pending_defeat.has(box))
	var door = p.destination_door

	var prior = p.alert.value
	var towed := false
	var phases := []
	var distance := 0.0
	for tick in 6000:
		if not p._building.is_empty() and p._building[0].build_rows(100): p._building.pop_front()
		if p._carrier:
			assert(p._carrier == unit and a.being_escorted)
			if not phases.has(p._stage):
				phases.append(p._stage)
			if p.is_towing() and a.global_position.distance_to(p._return_point) < 90: towed = true
			var start = a.global_position
			var moving = p.is_towing()
			if simultaneous:
				for other in team:
					if other!=unit: other._physics_process(DT)
			p._advance_escort(DT)
			if moving and p.is_towing(): distance += start.distance_to(a.global_position)
		elif tick==0:
			p._physics_process(DT)
			# A nearby carrier may complete COLLECT within the defeat tick.
			if p._carrier and p.is_towing():
				assert(p._carrier == unit and a.being_escorted)
				phases.append(p.Transfer.COLLECT)
		elif p._dispatch: p._advance_dispatch(DT)
		else: break
	assert(phases == [p.Transfer.COLLECT,p.Transfer.RETURN_PLAYER,p.Transfer.FITTING,p.Transfer.LEAVE_CELL])
	assert(towed and not a.being_escorted and not p._carrier and door.is_closed())
	assert(a.global_position.is_equal_approx(p._return_point) and p.alert.value == mini(prior + 8,100))
	print("Tow distance ",distance)
	assert(distance>900 and p.alert.value==100 and p._pending_defeat.is_empty())
	for enemy in team: assert(not p._chasing_actor(enemy))
	if iron:
		assert(b.binding_at(F).k9_spec==Gear.C.PLUS and b.binding_at(H).k9_spec==Gear.C.PLUS)
		assert(not b.is_worn(B.SUIT_FRONT))
		print("K9 TEAM CENTER PASS" if simultaneous else "K9 GROUP IRON PASS")
	else:
		assert(not A.present(b) and b.binding_at(B.SUIT_FRONT).kind==B.Kind.LATEX_SUIT)
		print("K9 TEAM EDGE PASS" if simultaneous else "K9 GROUP BOX PASS")
