extends SceneTree

const Slots := preload("res://factory/save_slots.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Field := preload("res://factory/field_inspection.gd")
const Patrol := preload("res://factory/patrol.gd")
const ORIGIN := Vector2(1938,893)

var stage
var e
var p
var f: Field
var box: Patrol
var drone: Patrol
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Field inspection: " + label)

func bind_stage() -> void:
	stage = current_scene
	e = stage.get_node("PatrolEncounter")
	f = e.field
	p = stage.player
	p.set_physics_process(false)
	e.set_physics_process(false)
	for unit in e.enemies: unit.set_physics_process(false)
	drone = e.units[0]
	box = e.units[1]

func position_guard(unit: Patrol, offset: Vector2) -> void:
	unit.disengage()
	unit.global_position = ORIGIN + offset
	unit.rotation = (-offset).angle()
	unit.force_update_transform()

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	seed(31416)
	set_meta(&"opening_seed",82)
	Alert.initial = 70
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	for layer in 3:
		for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.apply_fitted_posture(p.Posture.STANDING,ORIGIN)
	stage._relocate_player(ORIGIN)
	p.force_update_transform()
	check(not f.sheltered() and p.body.trait_of("arm_bound") == 0 and p.body.trait_of("leg_bound") == 0,"outside the cell and mobile")
	p.body.equip_binding(&"armbinder", Field.Binding.Kind.ARMBINDER)
	var prior := Field.restrictions(p.body)
	stage.miracle.transform_now(true)
	check((prior & Field.SLEEVE) != 0 and Field.restrictions(p.body) == 0, "inspection ignores suspended restraints")
	stage.miracle.finish()
	check(Field.restrictions(p.body) == prior, "inspection recognizes restored restrictions")
	p.body.remove_binding(&"armbinder")
	for stage_index in 6:
		e.alert.value = [0,20,40,70,90,100][stage_index]
		check(Field.BUDGET[e.alert.security_stage] == [2,3,5,7,9,12][stage_index],"budget tier %d" % stage_index)
		for guard in [box,drone]:
			var old_elite: bool = guard.elite
			var cooldown: float = guard.sight_cooldown
			for elite in [false,true]:
				guard.elite = elite
				guard.sight_cooldown = 1.0
				for searching in [false,true]:
					if searching: f.alarm(ORIGIN)
					position_guard(guard,Vector2(30,0))
					guard._update_behavior(.8)
					f.advance(.01)
					check(f.unit==guard and not f.fighting and f.remaining==Field.BUDGET[stage_index],"inspection first %s/%s/search %s" % [guard.title,e.alert.value,searching])
					f.reset()
			guard.elite = old_elite
			guard.sight_cooldown = cooldown
	for cost in 13:
		check(Field.interval(cost)==[60,60,60,90,90,90,120,120,120,150,150,150,150][cost],"interval %d" % cost)
	e.alert.value = 70
	p.body.primary_family = Field.Binding.Family.LEATHER
	for slot in [&"wrist",&"below_elbow",&"below_knee",&"ankle",&"above_knee"]:
		p.body.equip_binding(slot,-1,false,true,false,false,1.2)
	p.body.equip_egg(&"vagina_inner",2)
	p.body.equip_binding(&"neck",Field.Binding.Kind.SHOCK_COLLAR,false,true)
	var collar = p.shock_collar()
	collar.charge = 12.0
	collar.switched_off = true
	collar.activity = 2.5
	p.body.equip_binding(&"vagina_outer",Field.Binding.Kind.CROTCH_BELT,false,true,false,false,0.75)
	p.body.equip_binding(&"nipples",Field.Binding.Kind.BELT,false,true,false,false,1.35)
	e._remember_loadout()
	var wrist = p.body.binding_at(&"wrist")
	var ankle = p.body.binding_at(&"ankle")
	var belt = p.body.binding_at(&"vagina_outer")
	var chest = p.body.binding_at(&"nipples")
	belt.durability -= 3
	chest.receive_escape_damage(4,Field.Binding.Method.SLIP,true)
	wrist.receive_escape_damage(3,Field.Binding.Method.STRUGGLE,true)
	ankle.receive_escape_damage(4,Field.Binding.Method.SLIP,true)
	var reports: Array[String] = []
	p.action_reported.connect(func(message, _cue): reports.append(message))
	var motor = p._active_motors.values()[0]
	motor.switch_mode(motor.Mode.LOW)
	motor.charge = 18.0
	motor.respond_to_remote(true)
	var before: float = motor.charge
	var wire = stage.Loot.tool(2)
	p.inventory.receive(wire,p.Inventory.Slot.LEFT_HAND,wire.height)
	var pocket = stage.Loot.master_key()
	p.inventory.pockets[0] = pocket
	e.rng.seed = 317
	position_guard(box,Vector2(-69,1))
	position_guard(drone,Vector2(45,0))
	check(box.sees_actor() and drone.sees_actor(),"clear sight")
	box._update_behavior(0.79)
	check(not f.pending and box.mode != Patrol.Mode.CHASE,"recognition time")
	drone._update_behavior(0.8)
	box._update_behavior(0.01)
	f.advance(0.01)
	check(f.unit == box and not f.fighting and not e._hunt_active,"one inspector, box takes precedence")
	check(motor.charge == before and wire not in box.cargo,"cannot act at a distance")
	check(collar.charge == 12.0 and collar.switched_off,"collar off until inspection contact")
	check(belt.durability < belt.worn_fit.x and chest.slip_durability < chest.worn_fit.y,"no remote tightening")
	check(stage.counter._visit == "靠近检查","approach HUD")
	for tick in 300:
		f.advance(1.0/60)
		if f.charged: break
	check(f.charged and motor.charge == motor.capacity and not motor.switched_off,"contact reactivates and charges")
	check(collar.charge == collar.capacity and not collar.switched_off and collar.activity==2.5,"restart collar at full charge without clearing progress")
	check(f.remaining == 7 and f.spent == 0 and stage.counter._visit == "就地处置","base inspection is free")
	check(belt.durability == belt.worn_fit.x and chest.slip_durability == chest.worn_fit.y,"box restores multiple tension pieces on contact")
	check(wrist.durability < wrist.worn_fit.x and ankle.slip_durability < ankle.worn_fit.y,"base inspection leaves ordinary restraints alone")
	check(reports.any(func(message):return "收紧 2 件" in message and "已充满电" in message),"joint report for charging and tightening")
	e._on_stamina_depleted()
	check(not e.awaiting_pickup() and not e._carrier,"no defeat for fatigue during inspection")
	f.advance(Field.INTERVAL)
	check(f.spent == 1 and wire in box.cargo and p.inventory.pockets[0] == pocket,"one nearby confiscation")
	var snap: Dictionary = stage.RunState.capture(stage)
	check(not snap.shift.field.has("_previous_threat"),"obsolete threat is no longer saved")
	snap.shift.field._previous_threat = 4
	check(Slots._can_restore(snap),"legacy threat is ignored")
	var bad: Dictionary = snap.duplicate(true)
	bad.shift.field.remaining += 1
	check(not Slots._can_restore(bad),"forged budget rejected")
	bad = snap.duplicate(true)
	bad.shift.visitor = bad.shift.field.inspector
	check(not Slots._can_restore(bad),"duplicate assignment rejected")
	bad = snap.duplicate(true)
	bad.shift.erase("field")
	bad.shift.timers.erase("_missing_reported")
	check(Slots._can_restore(bad),"legacy save without field info")
	if not Slots.load_run(self,bytes_to_var(var_to_bytes(snap))):
		check(false,"active inspection loads")
		quit(1)
		return
	await scene_changed
	bind_stage()
	check(f.unit==box and f.charged and f.spent==1 and f.remaining==6 and f.done.has("take"),"reload active action and points")
	check(p.shock_collar() and p.shock_collar().activity==2.5 and not p.shock_collar().switched_off,"inspection save keeps the restarted collar")
	check(not e._nearest_box(ORIGIN,true)==box,"visitor cannot steal inspector")
	f.advance(Field.INTERVAL)
	check(f.spent == 2 and f.remaining == 5 and f.done.has("tighten:ankle"),"travel prioritizes one paid leg restraint after reload")
	check(p.body.binding_at(&"ankle").slip_durability == ankle.worn_fit.y and p.body.binding_at(&"wrist").durability < wrist.worn_fit.x,"paid maintenance restores only the chosen restraint")
	for tick in 14:
		if not f.unit: break
		f.advance(Field.INTERVAL)
	check(not f.unit and f.latched and f.record_left==Field.interval(f.spent),"automatic release")
	check(p.body.binding_at(&"wrist").durability == wrist.worn_fit.x,"later paid maintenance restores the wrist")
	check(not f.fighting and not e._hunt_active and e._last_count==p.body.restraint_total(),"release preserves field changes")
	check(f.consider(drone) and not f.pending,"shared record")
	f.advance(f.record_left)
	check(f.record_left == 0.0 and f.latched,"continuous sight still blocks")
	f.advance(4.99)
	check(f.latched,"not clear before five seconds")
	f.advance(.01)
	check(not f.latched,"fresh encounter after five seconds out of sight")
	position_guard(drone,Vector2(25,0))
	var stock := drone.stock
	belt = p.body.binding_at(&"vagina_outer")
	belt.durability -= 2
	ankle = p.body.binding_at(&"ankle")
	ankle.receive_escape_damage(2,Field.Binding.Method.SLIP,true)
	drone._update_behavior(.8)
	f.advance(.7)
	check(f.unit==drone and f.charged,"drone starts on fresh contact")
	check(belt.durability == belt.worn_fit.x and f.spent == 0 and drone.stock == stock,"drone tightens tension gear without spending points or stock")
	check(ankle.slip_durability < ankle.worn_fit.y,"drone also leaves ordinary restraint wear for later")
	var before_alert: int = e.alert.value
	e._place_decoy(ORIGIN-Vector2(16,0))
	check(drone._sees(e.decoy.global_position) and not drone.sees_preferred_decoy(),"nearer visible actor wins")
	f.advance(.1)
	check(f.unit==drone and f.charged and not e._hunt_active,"distant copy cannot interrupt inspection")
	e.decoy.global_position = ORIGIN+Vector2(10,0)
	f.advance(.1)
	check(not f.unit and not f.record_left and not f.latched and not f.fighting,"nearer copy interrupts without immunity or combat")
	check(e._hunt_active and e.search_origin==ORIGIN and f.search_left==Field.SEARCH_SECONDS and e.alert.value==before_alert,"interruption starts search without raising numeric alert")
	e._dismiss_decoy()
	f.advance(Field.SEARCH_SECONDS)
	position_guard(drone,Vector2(25,0))
	drone._update_behavior(.8)
	f.advance(.7)
	check(f.unit==drone,"inspection resumes after search")
	p.invisible_left = 15
	e._visibility_changed(true)
	check(not f.unit and not f.record_left and drone.mode==Patrol.Mode.INVESTIGATE and drone.sound_origin==ORIGIN,"cloak interrupts without a free pass")
	e._place_decoy(ORIGIN-Vector2(15,0))
	check(e._hunt_active and not f.fighting and drone.sees_preferred_decoy(),"cloak triggers search and hides closer actor")
	e._dismiss_decoy()
	f.advance(Field.SEARCH_SECONDS)
	p.invisible_left = 0
	e._visibility_changed(false)
	position_guard(drone,Vector2(25,0))
	e._place_decoy()
	drone._update_behavior(.8)
	check(drone.pursuing_decoy and not e._chasing_actor(drone) and not f.unit,"copy first")
	e._dismiss_decoy()
	drone._update_behavior(.1)
	check(not e._chasing_actor(drone) and not f.pending,"copy loss requires fresh recognition")
	drone.rotation = drone.global_position.angle_to_point(p.global_position)
	drone._update_behavior(.8)
	f.advance(.1)
	check(f.unit==drone,"reacquire as inspection")
	var initial: Vector2 = f.last_seen
	p.global_position = e._return_point
	p.escape.manual_effort.emit()
	check(f.unit==drone and f.last_seen==initial and not e._chasing_actor(drone),"unseen action cannot reveal the player's position")
	p.global_position = ORIGIN
	p.escape.manual_effort.emit()
	check(not f.unit and e._chasing_actor(drone) and e._hunt_active and drone.retaliate_left==60.0,"resistance becomes combat")
	drone.disengage()
	f.advance(.02)
	check(not f.fighting and e._hunt_active and not f.consider(drone),"retaliation memory after disengagement")
	f.reset()
	check(not f.unit and not f.record_left and not e._hunt_active and not drone.retaliate_left,"custody reset")
	f.alarm(ORIGIN)
	check(stage.counter._visit=="警戒中","alarm is visible immediately")
	f.advance(Field.SEARCH_SECONDS)
	check(stage.counter._visit!="警戒中","timed expiry refreshes the HUD")
	f.recorded = Field.restrictions(p.body)
	f.record_left = 70.0
	f.latched = true
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	f.advance(.02)
	check(not f.record_left and not f.latched,"restored mobility voids the record")
	position_guard(box,Vector2(-28,0))
	e._place_decoy(ORIGIN-Vector2(10,0))
	box._update_behavior(.8)
	check(box.pursuing_decoy and not e._chasing_actor(box),"chase nearer copy")
	e.decoy.global_position = ORIGIN+Vector2(12,0)
	box._update_behavior(.4)
	check(not box.pursuing_decoy and not e._chasing_actor(box),"switch from copy requires normal recognition")
	box._update_behavior(.4)
	check(not e._chasing_actor(box) and f.pending==box,"switching from a decoy starts inspection even at high alert")
	e._dismiss_decoy()
	box.disengage()
	f.reset()
	p.global_position = e._return_point
	check(f.sheltered() and f.consider(box) and not f.pending,"no ordinary field check in custody room")
	check(e._room_door(e.investigation_point(drone,p.global_position)) != e.cell,"noise triggers an outside investigation")
	var into_room := Vector2.DOWN * float(e._inside_side(e.cell))
	var door_center := Vector2(e._passage_x(e.cell),0)
	p.global_position = e.cell.to_global(door_center + into_room*42)
	box.global_position = e.cell.to_global(door_center + into_room*27)
	box.rotation = box.global_position.angle_to_point(p.global_position)
	e._place_decoy(e.cell.to_global(door_center + into_room*35))
	e._visitor = box
	e._visit_phase(e.Visit.ARRIVING)
	e._advance_inspection(.01)
	check(e._scan_decoy and e._visit==e.Visit.APPROACH,"room inspection starts with closer copy")
	e._advance_inspection(.81)
	check(e._visit==e.Visit.SCANNING,"room inspection scans copy")
	e.decoy.global_position = e.cell.to_global(door_center + into_room*50)
	e._advance_inspection(.01)
	check(not e._scan_decoy and e._visit==e.Visit.APPROACH and e._visit_time==0,"room inspection restarts scan on nearer actor")
	e._dismiss_decoy()
	unload_current_scene()
	await create_timer(0.4).timeout
	print("FIELD INSPECTION ",checks," checks ",failures," failures")
	quit(int(failures>0))
