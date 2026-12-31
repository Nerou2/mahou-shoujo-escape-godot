extends "res://tools/verify_field_inspection.gd"

const Terms := preload("res://factory/terms.gd")
const Spell := preload("res://player/spell.gd")
const Orders := preload("res://factory/patrol_orders.gd")
const CHOICES := {"zone_check":2,"gate_watch":1,"early_iron":1,"junction":2,"spell_trace":1}

func run() -> void:
	set_meta(Terms.DRAFT_SEED,81)
	set_meta(Terms.PENDING,CHOICES)
	Alert.initial = 0
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	check(Terms.active == CHOICES,"five patrol terms selected")
	# Round-trip an active dispatch before changing the test positions.
	e.dispatch_junction(p.global_position)
	var save = bytes_to_var(var_to_bytes(stage.RunState.capture(stage)))
	check(not save.shift.field.orders.runs.is_empty() and Slots._can_restore(save),"active junction save")
	if not Slots.load_run(self,save):
		check(false,"load patrol orders")
		quit(1)
		return
	await scene_changed
	bind_stage()
	check(e.orders.runs.size()==1 and Terms.active==CHOICES,"load assigned patrol and selection")
	e.orders.runs.clear()
	var floor_map = stage.get_node("Floor")
	var edge: Vector2 = floor_map.world(floor_map.active_plan.junction.x,floor_map.active_plan.support_split.y)
	var here := edge + Vector2.UP * 12
	var other := edge + Vector2.DOWN * 12
	check(e.support_zone(here) != e.support_zone(other),"real patrol zone boundary")
	for rank in [0,1,2]:
		var choices := CHOICES.duplicate()
		if rank: choices.zone_check = rank
		else: choices.erase("zone_check")
		Terms.install(choices)
		p.global_position = here
		f._start(drone)
		f._end(Field.Finish.COMPLETED)
		f.advance(40.0)
		p.global_position = other
		f.observe()
		f.advance(0.0)
		var expected: float = [20.0,10.0,5.0][rank]
		check(f.record_left == expected,"crossing rank %d" % rank)
		p.global_position = here
		f.advance(0.0)
		check(f.record_left == expected,"one reduction per clearance")
		f.invalidate()
	for guard in e.units:
		guard.mode = Patrol.Mode.RETURN
		guard.global_position = other + Vector2.DOWN*120
	drone.global_position = here + Vector2.UP*100
	drone.down_left = 1.0
	check(not e.dispatch_one(here),"cannot use stunned guard or call across district")
	drone.down_left = 0
	check(e.dispatch_one(here) and drone.mode == Patrol.Mode.INVESTIGATE and drone.sound_origin == here,"local investigation")
	check(not e.dispatch_one(here),"busy patrol excluded")
	drone.disengage()
	for layer in 3:
		for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.apply_fitted_posture(p.Posture.STANDING,here)
	stage._relocate_player(here)
	p.force_update_transform()
	p.mana = 100
	p.pleasure.value = 0
	p.build.loadout.assign([p.Talents.BLINK])
	p.cast_spell(p.Talents.PERCEPTION)
	p.cancel_cast()
	check(e.orders.trace_left == 0,"cancelled chant does not count")
	p.cast_spell(p.Talents.PERCEPTION)
	p._advance_cast(10)
	check(e.orders.trace_left == Orders.TRACE_WINDOW and e.orders.previous == here,"successful chant recorded")
	e.orders.advance(1.0)
	p.cast_spell(p.Talents.BLINK,&"",null,&"",here+Vector2.UP*10)
	check(p.global_position.is_equal_approx(here+Vector2.UP*10) and e.orders.cooldown == 20,"second spell triggers investigation")
	check(drone.mode == Patrol.Mode.INVESTIGATE and drone.sound_origin == here,"blink traces start, not destination")
	drone.disengage()
	e.orders.advance(19.0)
	p.cast_spell(p.BOLT)
	p._advance_cast(10)
	check(e.orders.trace_left == 0,"cooldown blocks new spell pair")
	e.orders.advance(1.0)
	e.destroyed = 2
	e._check_iron()
	check(not e.iron_unit,"two kills below first tier")
	e.destroyed = 3
	e._check_iron()
	check(e.iron_unit != null and not e.orders.gate_requested,"wake before card")
	if not e.iron_unit:
		quit(1)
		return
	e.iron_unit.set_physics_process(false)
	for container in stage.containers:
		for item in container.loot:
			if item.key_for != stage.exit_gate.access_code: continue
			container.loot.erase(item)
			p.inventory.receive(item,p.Inventory.Slot.LEFT_HAND,item.height)
			break
	check(stage.mission.cargo.held_card,"gate card acquired")
	for guard in e.units:
		if not guard.iron: guard.mode = Patrol.Mode.INVESTIGATE
	e._check_iron()
	e.orders.advance(0.1)
	check(e.orders.gate_requested and not e.orders.watcher,"queue gate visit even after iron woke")
	box.mode = Patrol.Mode.RETURN
	e.orders.advance(0.1)
	check(e.orders.watcher == box,"assign the first available patrol")
	var entrance: Vector2 = e.orders.target(box,Vector2.INF)
	check(entrance.distance_to(stage.exit_gate.global_position) == 56 and floor_map.location_at(entrance)==e.Rooms.HALL,"visit the approach, outside the reader")
	box.global_position = entrance - floor_map.active_plan.exit_direction * 48
	box.force_update_transform()
	box._hunt(1.0/60.0)
	check(box.global_position.distance_to(entrance)<48,"approach gate on foot")
	box.global_position = entrance
	box._hunt(Patrol.LOOK_SECONDS + 0.01)
	check(not e.orders.visit_gate and e.orders.target(box,here) == here,"resume ordinary tour after sweep")
	box.global_position = e.hunt_routes.hunts[box.hunt_route][box.hunt_stop]
	box._hunt(Patrol.LOOK_SECONDS + 0.01)
	check(e.orders.visit_gate and e.orders.target(box,here) == entrance,"gate remains in rotation")
	drone.mode = Patrol.Mode.RETURN
	stage.traps.after_trigger(here,false,stage.traps.Kind.ALARM)
	stage.traps.after_trigger(here,false,-1,true)
	check(e.orders.runs.is_empty(),"already audible traps do not radio twice")
	stage.traps.after_trigger(here,false,stage.traps.Kind.BIND)
	check(e.orders.runs.has(drone),"one patrol sent to junction")
	if not e.orders.runs.has(drone):
		quit(1)
		return
	var stop: Vector2 = e.orders.target(drone,here)
	check(floor_map.location_at(stop)==e.Rooms.HALL,"junction is in corridor")
	e.orders.advance(5)
	check(e.orders.runs[drone].left == 40,"travel time does not consume watch")
	drone.global_position = stop
	drone._hunt(Patrol.LOOK_SECONDS + 0.01)
	e.orders.advance(2)
	check(e.orders.target(drone,here) != stop and e.orders.runs[drone].left == 38,"alternate ends of junction after arrival")
	var state: Dictionary = e.field.snapshot(e.units)
	var rows := []
	for guard in e.units: rows.append({"iron":true} if guard.iron else {})
	var packet := {"field":state,"units":rows}
	check(Field.valid(packet),"valid patrol orders")
	var reloaded := Orders.new(e)
	reloaded.restore(bytes_to_var(var_to_bytes(state.orders)), e.units)
	check(reloaded.watcher == box and reloaded.runs[drone].left == 38 and reloaded.target(drone,here) == e.orders.target(drone,here),"orders round trip")
	state.orders.runs[e.units.find(drone)].left = 41.0
	check(not Field.valid(packet),"malformed patrol duration rejected")
	e.orders.advance(38)
	check(e.orders.runs.is_empty() and e.orders.watcher == box,"end temporary duty only")
	Terms.install({"junction":1})
	e.dispatch_junction(here)
	check(e.orders.runs.has(drone) and e.orders.runs[drone].left == 20,"first tier junction rotation")
	set_meta(Terms.DRAFT_SEED,83)
	set_meta(Terms.PENDING,{"early_iron":2})
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	check(not e.iron_unit,"second tier does not wake on spawn")
	drone.take_hit(drone.health,false)
	e._check_iron()
	check(e.destroyed == 1 and e.iron_unit != null,"second tier wakes on first mobile kill")
	print("PATROL ORDERS %d checks %d failures" % [checks,failures])
	quit(int(failures>0))
