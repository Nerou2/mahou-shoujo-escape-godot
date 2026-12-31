extends SceneTree

const Patrol := preload("res://factory/patrol.gd")
const Cloak := preload("res://player/invisible_spell.tres")
const HingedDoor := preload("res://factory/hinged_door.gd")

var failures := 0
var crossings := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("Door navigation: " + label)

func check_return(enc, unit: Patrol, door: HingedDoor, start: Vector2, partial := false) -> void:
	var label := str(door.global_position, " ", unit.kind, " ", start)
	unit.set_physics_process(false)
	unit.position = door.to_global(start)
	await physics_frame
	unit._start = door.to_global(Vector2(-3, -signf(start.y) * 35))
	unit._distance = 0.0
	unit.mode = Patrol.Mode.RETURN
	unit.set_physics_process(true)
	if partial:
		door.open_for_enemy(enc.actor)
		check(door.angle > 0 and not door.opened, "partial opening " + label)
	var last := door.angle
	var closed_early := false
	var passed := false
	for tick in 240:
		await physics_frame
		if door.angle < last and not passed:
			closed_early = true
		passed = passed or door.to_local(unit.position).y * start.y < 0
		last = door.angle
		if unit.mode == Patrol.Mode.PATROL:
			# The first room waypoint is still in the leaf's sweep.
			if start.y < 0 and door.to_local(unit.position).y < 40:
				check(door.opened, "hold open through swing " + label)
				unit._start = door.to_global(Vector2(-3, 50))
				unit.mode = Patrol.Mode.RETURN
				continue
			break
	check(not closed_early, "premature closing " + label)
	check(passed and unit.mode == Patrol.Mode.PATROL, "return to circuit " + label)
	check(door.angle == 0, "close after crossing " + label)
	crossings += 1

func check_cloak(enc, unit: Patrol, door: Node2D) -> void:
	unit.set_physics_process(false)
	var actor = enc.actor
	var original: Vector2 = actor.global_position
	var side: float = enc._inside_side(door)
	var x: float = enc._passage_x(door)
	var goal := door.to_global(Vector2(x, side * 18.0))
	actor.global_position = goal
	unit.global_position = door.to_global(Vector2(x, -side * 35.0))
	unit.rotation = unit.global_position.angle_to_point(goal)
	unit.begin_chase()
	for tick in 80:
		unit._update_behavior(1.0 / 60)
		if door.to_local(unit.global_position).y * side >= -1.5: break
	var depth := door.to_local(unit.global_position).y * side
	check(door.opened and depth >= -1.5, "approach through open door before cloak")
	actor.mana = 100
	actor.cast_spell(Cloak)
	actor._advance_cast(10.0)
	check(actor.invisible_left > 0.0, "cloak at doorway")
	actor.global_position = door.to_global(Vector2(x, -side * 40.0))
	var clearance := unit.hull_radius + HingedDoor.FloorPlan.WALL * 0.5
	var reversed := false
	var swept := false
	for tick in 100:
		unit._update_behavior(1.0 / 60)
		var next := door.to_local(unit.global_position).y * side
		if next < depth - 0.01: reversed = true
		if unit._look_time > 0 and next <= clearance: swept = true
		depth = next
	var label := str(door.get_meta(&"room"), " ", unit.kind)
	check(unit.mode == Patrol.Mode.SEARCH and unit.last_seen == goal, "search last sighting " + label)
	check(not reversed and not swept and depth > clearance, "clear doorway before scanning " + label)
	check(unit._look_time > 0 and depth <= 18.1, "stop to search inside " + label)
	for tick in 21:
		unit._update_behavior(1.0 / 60)
		if unit.mode != Patrol.Mode.SEARCH: break
	check(unit.mode == Patrol.Mode.RETURN, "resume patrol after search " + label)
	actor.advance_condition(15.0)
	actor.advance_condition(30.0)
	unit.global_position = door.to_global(Vector2(x, -side * 35.0))
	actor.global_position = original
	door.close_for_enemy(actor)

func check_door_chase(enc, unit: Patrol, south: HingedDoor) -> void:
	var actor = enc.actor
	var original: Vector2 = actor.global_position
	unit.set_physics_process(false)
	actor.inventory.confiscate()
	actor.global_position = south.to_global(Vector2(-6, 49))
	unit.global_position = south.to_global(Vector2(-3, -34))
	await physics_frame
	check(south.attach_grip(actor, 1), "hold closed hinged door")
	check(enc.door_waypoint(unit, actor.global_position) == Vector2.INF and south.is_gripped(), "held closed hinged door blocks pursuit")
	south.release_grip()
	south._turn_to(deg_to_rad(1.0), null, true)
	check(south.attach_grip(actor, 1), "hold barely open hinged door")
	enc.door_waypoint(unit, actor.global_position)
	check(south.opened and not south.is_gripped(), "drone opens one-degree held door")
	south.release_grip()
	south._turn_to(deg_to_rad(60.0), null, true)
	var east: Node2D = enc._doors_by_room["暂存间"][0]
	actor.global_position = east.to_global(Vector2(-4, 33))
	unit.global_position = south.to_global(Vector2(-8, -2))
	unit.rotation = unit.global_position.angle_to_point(actor.global_position)
	unit.begin_chase()
	await physics_frame
	check(enc._room_door(actor.global_position) != south, "player nearer second entrance")
	check(enc._door_path(unit.global_position, actor.global_position)[0][0] == south, "use entrance already reached")
	for tick in 50: unit._update_behavior(1.0 / 60)
	check(south.to_local(unit.global_position).y > 12, "enter staging room through nearby door")
	unit.disengage()
	unit.global_position = original
	south.close_for_enemy(actor)
	var door = enc._doors_by_room["机体装配间"][0]
	var side: float = enc._inside_side(door)
	actor.global_position = door.to_global(Vector2(-3, -side * 39))
	unit.global_position = door.to_global(Vector2(-3, side * 1))
	unit.rotation = unit.global_position.angle_to_point(actor.global_position)
	unit._start = door.to_global(Vector2(-3, side * 34))
	unit._distance = 0.0
	door.open_for_enemy(actor)
	await physics_frame
	check(unit.sees_actor(), "visible player across open threshold")
	for tick in 20: unit._update_behavior(1.0 / 60)
	check(unit.spotted_for > 0.3, "return steering does not erase sighting")
	actor.global_position = original
	unit._update_behavior(1.0 / 60)
	check(unit.spotted_for == 0.0, "lost sight resets spotting")
	enc.change_alert(maxi(0, 20 - enc.alert.value))
	actor.global_position = door.to_global(Vector2(-3, -side * 39))
	unit.rotation = unit.global_position.angle_to_point(actor.global_position)
	for tick in 47: unit._update_behavior(1.0 / 60)
	check(unit.mode != Patrol.Mode.CHASE, "no instant detection")
	unit._update_behavior(1.0 / 60)
	enc.field.advance(0.0)
	check(enc.field.unit == unit and unit.mode != Patrol.Mode.CHASE, "inspect at doorway without provocation")
	enc.field.reset()
	unit.disengage()
	unit.global_position = original
	actor.global_position = original
	door.close_for_enemy(actor)

func check_inspection(enc, unit: Patrol) -> void:
	# The previous cloak case left a search in progress. This is a scheduled visit.
	enc.field.reset()
	var actor = enc.actor
	var door = enc.cell
	door.unlock()
	actor.inventory.confiscate()
	actor.global_position = door.to_global(Vector2(-8, 15))
	unit.set_physics_process(false)
	unit.global_position = door.to_global(Vector2(6,-36))
	unit.mode = Patrol.Mode.RETURN
	await physics_frame
	check(door.attach_grip(actor, 1), "grip cell door")
	check(enc.door_waypoint(unit, actor.global_position) == Vector2.INF, "held closed slide blocks patrol")
	enc._scheduled_patrols = true
	enc._visitor = unit
	enc._visit_phase(enc.Visit.ARRIVING)
	var held_at := unit.position
	for tick in 180:
		enc._physics_process(1.0 / 60)
	check(unit.position == held_at and enc._visitor == unit, "closed grip survives automatic recovery interval")
	check(door.is_gripped() and is_zero_approx(door.slide) and enc._visit == enc.Visit.ARRIVING, "held closed slide blocks inspection")
	door._slide_by(0.5, actor)
	check(door.slide > 0 and not door.opened, "narrow slide opening")
	var scanned := false
	var regripped := false
	var interrupted := false
	for tick in 550:
		if enc._visit == enc.Visit.SCANNING:
			if not scanned: check(door.attach_grip(actor, 1), "pull again during scan")
			scanned = true
		elif scanned and enc._visit < enc.Visit.SCANNING:
			interrupted = true
		if enc._visit == enc.Visit.LEAVING and not regripped:
			regripped = door.attach_grip(actor, 1)
		enc._physics_process(1.0 / 60)
		if not enc._visitor: break
	check(scanned and not interrupted, "inspect player at held door")
	check(regripped and not enc._visitor and not door.is_gripped() and actor.inventory.handle_slot == -1, "finish visit after player grabs door again")
	enc._scheduled_patrols = false
	enc._physics_process(1.0 / 60)
	check(is_zero_approx(door.slide), "close once doorway clears")
	door.release_grip()
	enc._visitor = null

	door._slide_by(door.TRAVEL, actor)
	enc._scheduled_patrols = true
	enc._visitor = unit
	enc._visit_phase(enc.Visit.LEAVING)
	for tick in 30:
		enc._physics_process(1.0 / 60)
	check(not enc._visitor and door.is_closed(), "inspection closes the player-opened cell after leaving")
	door.close_for_enemy(actor)

	actor.global_position = door.to_global(Vector2(2, -12))
	unit.global_position = door.to_global(Vector2(6, -36))
	await physics_frame
	door._slide_by(0.5, actor)
	check(door.attach_grip(actor, 1), "hold handle from corridor")
	enc._scheduled_patrols = true
	enc._visitor = unit
	enc._visit_phase(enc.Visit.ARRIVING)
	for tick in 90:
		enc._physics_process(1.0 / 60)
		if not enc._visitor: break
	check(not enc._visitor and unit.sees_actor() and not door.is_gripped(), "corridor blocker releases assignment")
	for tick in 47: unit._update_behavior(1.0 / 60)
	check(unit.mode != Patrol.Mode.CHASE and enc.field.pending == null, "blocked inspection does not skip spotting")
	unit._update_behavior(1.0 / 60)
	enc.field.advance(1.0 / 60)
	check(enc.field.unit == unit and unit.mode != Patrol.Mode.CHASE, "inspect restrained corridor blocker after spotting")
	enc.field.reset()
	enc._scheduled_patrols = false

func check_room_circuits(enc) -> void:
	var rooms := ["监控室", "档案室"]
	var inside := [false, false]
	var laps := [0, 0]
	# Run the whole roster so traffic in front of a reader can interrupt a lap.
	for tick in 1300:
		for unit in enc.units: unit._update_behavior(0.05)
		enc._physics_process(0.05)
		for i in rooms.size():
			var door = enc._doors_by_room[rooms[i]][0]
			var depth: float = -door.to_local(enc.units[i].global_position).y
			if depth > 45.0: inside[i] = true
			if inside[i] and depth < -45.0 and door.is_closed() and not door.enemy_access:
				inside[i] = false
				laps[i] += 1
		if laps.min() >= 2: break
	for i in rooms.size():
		check(laps[i] >= 2, "enter, leave and secure reader twice: " + rooms[i])

func check_circuit_yield(enc) -> void:
	enc.set_physics_process(false)
	enc._scheduled_patrols = false
	current_scene.set_physics_process(false)
	for unit in enc.units: unit.set_physics_process(false)
	var incoming: Patrol = enc.units[1]
	var leaving: Patrol = enc.units[0]
	leaving.flight_height = Patrol.Item.Height.MEDIUM
	var door: Node2D = enc._doors_by_room["档案室"][0]
	var outside := door.to_global(Vector2(-3,56))
	var entry := door.to_global(Vector2(-4.5,35))
	incoming._distance = incoming._route.get_closest_offset(entry - incoming._start)
	incoming.position = incoming._start + incoming._route.sample_baked(incoming._distance)
	incoming.mode = Patrol.Mode.PATROL
	leaving.global_position = door.to_global(Vector2(-3,-35))
	await physics_frame
	var entered := false
	var cleared := false
	for tick in 300:
		incoming._update_behavior(1.0/60)
		leaving.move_toward_point(enc.door_waypoint(leaving,outside),1.0/60)
		enc._physics_process(1.0/60)
		await physics_frame
		cleared = cleared or leaving.global_position.distance_to(outside) < 10.0
		if door.to_local(incoming.global_position).y < -35.0:
			entered = true
			break
	check(cleared and entered, "regular room circuit yields to outbound traffic")

func check_manual_passages(enc, drone: Patrol, box: Patrol, hinge: HingedDoor, slide) -> void:
	var actor = enc.actor
	for door in [hinge, slide]:
		var label := "hinge" if door == hinge else "slide"
		# Stay 52 units past the leaf. A scrap stack can occupy the centre
		# of the exit lane. Neither hull may overlap the other or a fixture.
		var grid = enc.grid_for(drone)
		var goal := Vector2.INF
		for x: float in [-3.0,-8.0,2.0,-13.0,7.0]:
			var at: Vector2 = door.to_global(Vector2(x,72))
			var end: Vector2 = door.to_global(Vector2(x,52))
			if not grid.can_stand(end) or not grid.can_stand(at): continue
			goal = end
			actor.apply_fitted_posture(actor.Posture.STANDING,at)
			break
		check(goal.is_finite(), "clear exit lane " + label)
		if not goal.is_finite(): continue
		check(actor.global_position.distance_to(goal) > drone.hull_radius + actor.RIM_RADIUS + 3.0, "unobstructed passage goal " + label)
		drone.global_position = door.to_global(Vector2(-3,-35))
		box.global_position = door.to_global(Vector2(-3,-56))
		await physics_frame
		check(enc._open_passage(door,drone), "patrol opens unlocked " + label)
		enc._close_passages()
		check(enc._open_passage(door,box), "second patrol shares " + label)
		enc._close_passages()
		enc._close_passages()
		check(door.is_closed(), "last patrol closes its own " + label)

		if door == hinge:
			hinge._turn_to(hinge.OPEN_ANGLE)
		else:
			slide._slide_by(slide.OPEN_TRAVEL, actor)
		enc._close_passages()
		check(door.opened, "player opening stays open before patrol crosses " + label)
		await physics_frame
		for tick in 160:
			drone.move_toward_point(enc.door_waypoint(drone,goal),1.0/60)
			enc._close_passages()
			await physics_frame
			if drone.global_position.distance_to(goal) < 3.0: break
		enc._close_passages()
		enc._close_passages()
		check(drone.global_position.distance_to(goal) < 3.0, "drone crosses player-opened " + label)
		check(door.is_closed() and not door.has_lock, "patrol closes player-opened door without relocking " + label)
		check(door.secure_after_escort(actor) and door.has_lock, "custody secures " + label)
		door.unlock()

func check_repeated_closing(enc) -> void:
	var actor = enc.actor
	actor.set_physics_process(false)
	actor.inventory.confiscate()
	for slot in actor.body._worn.keys(): actor.body.remove_binding(slot)
	actor.posture = actor.Posture.STANDING
	var drone: Patrol = enc.units[0]
	var box: Patrol = enc.units[1]
	var hinge: HingedDoor = enc._doors_by_room["暂存间"][-1]
	var slide = enc._doors_by_room["机体装配间"][0]
	hinge.unlock()
	slide.unlock()
	await check_manual_passages(enc,drone,box,hinge,slide)
	const Dt := 1.0 / 60.0
	# Run actual physics steps so the door sweep sees the moving hulls.
	for direction in [1, -1]:
		for unit: Patrol in [drone, box]:
			actor.global_position = hinge.to_global(Vector2(-3, direction * 51))
			unit.global_position = hinge.to_global(Vector2(-3, -direction * 35))
			unit.rotation = unit.global_position.angle_to_point(actor.global_position)
			await physics_frame
			hinge.open_for_enemy(actor)
			unit.begin_chase(false)
			unit.attack_wait = 10.0
			var reached := false
			var closures := 0
			for tick in 220:
				if tick % 6 == 0 and tick < 140:
					hinge._turn_to(0.15)
					if not hinge.opened: closures += 1
				unit._update_behavior(Dt)
				enc._physics_process(Dt)
				await physics_frame
				if unit.mode != Patrol.Mode.CHASE: break
				if unit.global_position.distance_to(actor.global_position) <= unit.attack_radius and unit.sees_actor():
					reached = true
					break
			check(closures >= 2 and reached, str("repeated hinge closure ", direction, " ", unit.kind))
			unit.disengage()
			unit.global_position = unit._start
			await physics_frame
			hinge.close_for_enemy(actor)

	# The player runs deeper, closer to another door inside the room.
	var deep: Vector2 = slide.to_global(Vector2(-3,62))
	actor.global_position = slide.to_global(Vector2(-3,24))
	drone.global_position = slide.to_global(Vector2(-3,-32))
	box.global_position = slide.to_global(Vector2(-3,-54))
	await physics_frame
	slide.open_for_enemy(actor)
	check(enc._room_door(deep) != slide, "target near side door")
	check(enc._door_path(box.global_position, deep)[0][0] == slide, "include approach in choice of entrance")
	for unit: Patrol in [drone, box]:
		unit.rotation = unit.global_position.angle_to_point(actor.global_position)
		check(unit.sees_actor(), "pair can see down the open lane")
		unit.begin_chase(false)
		unit.attack_wait = 10.0
	for tick in 210:
		actor.global_position = actor.global_position.move_toward(deep, 0.5)
		if tick % 9 == 0 and tick < 70: slide._slide_by(2 - slide.slide, actor)
		drone._update_behavior(Dt)
		box._update_behavior(Dt)
		enc._physics_process(Dt)
		await physics_frame
		if box.mode != Patrol.Mode.CHASE or slide.to_local(box.global_position).y > 15: break
	for unit: Patrol in [drone, box]:
		check(unit.mode == Patrol.Mode.CHASE and slide.to_local(unit.global_position).y > 15, "pair follows through same door")
		unit.disengage()
		unit.global_position = unit._start
	await physics_frame
	slide.close_for_enemy(actor)

	# A player holding the door shut can break pursuit. Do not refresh the
	# remembered point through the panel or push the player through the grip.
	actor.global_position = hinge.to_global(Vector2(-10,22))
	box.global_position = hinge.to_global(Vector2(-3,-35))
	box.rotation = box.global_position.angle_to_point(actor.global_position)
	await physics_frame
	box.begin_chase(false)
	var origin := box.global_position
	var held: Vector2 = actor.global_position
	check(hinge.is_closed() and hinge.attach_grip(actor,1), "closed grip during chase")
	for tick in 120:
		box._update_behavior(Dt)
		enc._physics_process(Dt)
		await physics_frame
		if box.mode != Patrol.Mode.CHASE: break
	check(box.mode == Patrol.Mode.PATROL and box.hunt_route >= 0 and hinge.is_closed() and hinge.is_gripped(), "lose sight behind held door")
	check(actor.global_position == held and box.global_position.distance_to(origin) <= box.speed * Dt + 0.01, "no forced crossing")
	hinge._turn_to(0.02)
	box.global_position = origin
	box.rotation = box.global_position.angle_to_point(actor.global_position)
	box.begin_chase(false)
	var observed := box.last_seen
	box.attack_wait = 10.0
	for tick in 120:
		box._update_behavior(Dt)
		enc._physics_process(Dt)
		await physics_frame
		if box.mode != Patrol.Mode.CHASE or hinge.to_local(box.global_position).y > 3: break
	check(not hinge.is_gripped() and hinge.to_local(box.global_position).y > 0, "push past a partly held leaf")
	check(actor.global_position.distance_to(held) > 1.0 and not box.has_line_to(actor.global_position) and box.last_seen == observed, "screening leaf still blocks sight")

func check_sighting_at_door(enc) -> void:
	var actor = enc.actor
	var origin: Vector2 = actor.global_position
	var drone: Patrol = enc._create_unit(Patrol.Kind.DRONE)
	drone.set_physics_process(false)
	for door in enc._doors_by_room["试制间"]:
		var side: float = enc._inside_side(door)
		actor.global_position = door.to_global(Vector2(-3,side*45))
		drone.global_position = door.to_global(Vector2(-3,-side*35))
		drone._start = door.to_global(Vector2(-3,side*60))
		drone._distance = 0.0
		drone.mode = Patrol.Mode.RETURN
		drone.rotation = drone.global_position.angle_to_point(actor.global_position)
		drone.spotted_for = 0.0
		await physics_frame
		var openings := 0
		for tick in 100:
			var was_open: bool = door.opened
			drone._update_behavior(1.0/60)
			enc.field.advance(1.0/60)
			if enc.field.unit == drone: enc.field.resist(true)
			if door.opened and not was_open: openings += 1
			enc._close_passages()
		check(openings==1 and drone.mode==Patrol.Mode.CHASE,"one opening while confirming workshop sighting")
		check(door.to_local(drone.global_position).y*side>0,"pursuer crosses after confirming sighting")
		enc.field.reset()
		drone.disengage()
		drone.global_position = door.to_global(Vector2(-3,side*75))
		enc._close_passages()
		check(door.is_closed(),"close when the sighting and crossing end")
	actor.global_position = origin
	drone.free()

func check_exit_reversals() -> void:
	# These sight lines depend on room growth and furniture placement.
	unload_current_scene()
	var scene = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	seed(7)
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	var enc = scene.get_node("PatrolEncounter")
	scene.set_physics_process(false)
	enc.set_physics_process(false)
	enc._scheduled_patrols = false
	for unit in enc.units: unit.set_physics_process(false)
	var actor = enc.actor
	actor.set_physics_process(false)
	const Dt := 1.0 / 60.0
	# The pursuer starts closer to the unused exit. The player crosses the
	# other threshold seven times, then keeps moving down the hall.
	for room in ["退件库", "暂存间"]:
		var door: Node2D = enc._doors_by_room[room][0]
		var unit: Patrol = enc.units[1] if room == "退件库" else enc.units[0]
		var start := Vector2(37,66) if room == "退件库" else Vector2(49,86)
		door.open_for_enemy(actor)
		actor.global_position = door.to_global(Vector2(-3,1))
		unit.global_position = door.to_global(start)
		unit.rotation = unit.global_position.angle_to_point(actor.global_position)
		await physics_frame
		check(enc._room_door(unit.global_position) != door and unit.sees_actor(), "sight across farther exit " + room)
		unit.begin_chase(false)
		unit.attack_wait = 10.0
		var inside := true
		var turns := 0
		var wrong_exit := false
		var passed := false
		for tick in 220:
			var y := -43 if tick >= 48 else (-4 if tick % 16 < 8 else 4)
			var goal := door.to_global(Vector2(-3,y))
			actor.move_and_collide((goal - actor.global_position).limit_length(1.05))
			var now_inside := door.to_local(actor.global_position).y > 0.0
			if now_inside != inside:
				turns += 1
				inside = now_inside
			unit._update_behavior(Dt)
			enc._physics_process(Dt)
			await physics_frame
			if unit.mode != Patrol.Mode.CHASE: break
			var route: Array = enc._door_path(unit.global_position, unit.last_seen)
			if not route.is_empty() and route[0][0] != door: wrong_exit = true
			if door.to_local(unit.global_position).y < -11 and unit.has_line_to(actor.global_position):
				passed = true
				break
		check(turns == 7 and not wrong_exit and passed, "follow repeated reversals through one exit " + room)
		unit.disengage()
		unit.global_position = unit._start
		await physics_frame
		door.close_for_enemy(actor)
	await check_chase_queue(enc)
	await check_mixed_traffic(enc)
	await check_sighting_at_door(enc)

func check_mixed_traffic(enc) -> void:
	const Dt := 1.0 / 60.0
	var actor = enc.actor
	var boss = enc._create_unit(Patrol.Kind.BOX, true)
	var drone: Patrol = enc.units[0]
	var box: Patrol = enc.units[1]
	var team := [boss, drone, box]
	boss.set_physics_process(false)
	var closet = enc._doors_by_room["包装杂物间"][0]
	actor.global_position = closet.to_global(Vector2(-3,35))
	box.global_position = closet.to_global(Vector2(-3,-31))
	drone.global_position = closet.to_global(Vector2(-22,-26))
	for unit: Patrol in [box,drone]:
		unit.begin_chase(false)
		unit.attack_wait = 10
		unit._box_remote = true
		unit.rotation = unit.global_position.angle_to_point(actor.global_position)
	await physics_frame
	check(not box.test_move(box.global_transform,Vector2.ZERO) and not drone.test_move(drone.global_transform,Vector2.ZERO), "clear flank setup")
	for tick in 100:
		box._update_behavior(Dt)
		drone._update_behavior(Dt)
		enc._close_passages()
		await physics_frame
	check(closet.to_local(box.global_position).y > 12, "centre unit clears before closer flanker")

	var door = enc._doors_by_room["档案室"][0]
	actor.global_position = door.to_global(Vector2(-3,63))
	boss.global_position = door.to_global(Vector2(-3,-47))
	drone.global_position = door.to_global(Vector2(-3,-24))
	box.global_position = box._start
	door.close_for_enemy(actor)
	await physics_frame
	check(not enc._open_passage(door,boss) and boss.act == boss.Act.BREACH, "iron starts reader breach")
	check(enc._open_passage(door,drone), "drone opens reader during breach")
	boss._update_behavior(Dt)
	check(not door.breached and boss.act == boss.Act.FREE and not boss.panel, "iron uses friendly opening")
	boss.begin_chase(false)
	boss.rotation = boss.global_position.angle_to_point(actor.global_position)
	boss.distant = 1.5
	await physics_frame
	check(boss.sees_actor(), "iron sees player beyond ally")
	boss._update_behavior(Dt)
	check(boss.act == boss.Act.FREE, "no charge into ally")
	drone.global_position = drone._start
	await physics_frame
	boss._update_behavior(Dt)
	check(boss.act == boss.Act.WINDUP, "charge on clear lane")
	boss.release()

	# Both escorts can pursue alongside Iron only from alert 70.
	enc.change_alert(70-enc.alert.value)
	# Raising the alert spawns fresh patrols. Keep the manually stepped trio isolated.
	for reserve in enc._reserve: reserve.set_physics_process(false)
	for side in [1,-1]:
		actor.global_position = door.to_global(Vector2(-3,side*63))
		var starts := [Vector2(-3,-30),Vector2(-13,-49),Vector2(7,-49)]
		for i in team.size():
			var unit: Patrol = team[i]
			unit.global_position = door.to_global(starts[i] * Vector2(1,side))
			unit.paths.invalidate()
			unit.rotation = unit.global_position.angle_to_point(actor.global_position)
			unit.begin_chase(false)
			unit.attack_wait = 10
			unit._box_remote = true
		door.open_for_enemy(actor)
		await physics_frame
		for tick in 330:
			for unit: Patrol in team: unit._update_behavior(Dt)
			enc._close_passages()
			await physics_frame
		for unit: Patrol in team:
			check(unit.mode == Patrol.Mode.CHASE and door.to_local(unit.global_position).y*side>13, "follow iron through reader "+str(side," ",unit.title))
			unit.disengage()
			unit.global_position = unit._start
		await physics_frame
		enc._close_passages()
		check(door.is_closed(), "reader closes after last pursuer")

func check_chase_queue(enc) -> void:
	const Dt := 1.0 / 60.0
	const Starts := [Vector2(-13,-32), Vector2(7,-32), Vector2(-13,-53), Vector2(7,-53)]
	var actor = enc.actor
	actor.inventory.confiscate()
	for slot in actor.body._worn.keys(): actor.body.remove_binding(slot)
	actor.posture = actor.Posture.STANDING
	var drone: Patrol = enc.units[0]
	var box: Patrol = enc.units[1]
	var second_drone: Patrol = enc._create_unit(Patrol.Kind.DRONE)
	var second_box: Patrol = enc._create_unit(Patrol.Kind.BOX)
	for unit: Patrol in enc.units:
		unit.set_physics_process(false)
		unit.flight_height = Patrol.Item.Height.MEDIUM
	# Exit through a swinging leaf, then enter a straight and an offset slide.
	for room in ["暂存间", "机体装配间", "旧工具间"]:
		var door = enc._doors_by_room[room][0]
		var side: float = -1.0 if door is HingedDoor else enc._inside_side(door)
		var team := [drone, box, second_drone, second_box]
		if room == "机体装配间": team = [drone, second_drone, box, second_box]
		if room == "旧工具间": team = [box, second_box, drone, second_drone]
		door.unlock()
		door.open_for_enemy(actor)
		actor.global_position = door.to_global(Vector2(-3,-5*side))
		for index in team.size():
			var unit: Patrol = team[index]
			unit.global_position = door.to_global(Starts[index] * Vector2(1,side))
			unit.paths.invalidate()
			unit.rotation = unit.global_position.angle_to_point(actor.global_position)
		await physics_frame
		for unit: Patrol in team:
			check(unit.sees_actor() and not unit.test_move(unit.global_transform,Vector2.ZERO), "clear queue start " + room)
			unit.begin_chase(false)
			unit.attack_wait = 10.0
			unit._box_remote = true
		var crossed := false
		var turns := 0
		var closures := 0
		var lost := false
		var contact := false
		var closest := INF
		for tick in 380:
			if tick < 60: door.open_for_enemy(actor)
			var y := (5 if tick % 20 < 10 else -5) if tick < 40 else (42 if tick < 180 else (64 if tick < 280 else 95))
			var goal: Vector2 = door.to_global(Vector2(-3,y*side))
			actor.move_and_collide((goal - actor.global_position).limit_length(1.0))
			if (door.to_local(actor.global_position).y * side > 0) != crossed:
				turns += 1
				crossed = not crossed
			if tick >= 62 and tick < 134 and tick % 7 == 0:
				if door is HingedDoor: door._turn_to(0.12)
				else: door._slide_by(1 - door.slide, actor)
				if not door.opened: closures += 1
			for unit: Patrol in enc.units:
				if unit in team:
					unit._update_behavior(Dt)
					if unit.mode != Patrol.Mode.CHASE: lost = true
			enc._physics_process(Dt)
			await physics_frame
			contact = false
			for unit: Patrol in team:
				for other: Patrol in team:
					if unit == other: continue
					closest = minf(closest, unit.global_position.distance_to(other.global_position) - unit.hull_radius - other.hull_radius)
				if unit.global_position.distance_to(actor.global_position) <= unit.attack_radius and unit.has_line_to(actor.global_position):
					contact = true
		check(turns >= 5 and door.to_local(actor.global_position).y * side > 90, "player crosses repeatedly " + room)
		if door is HingedDoor: check(closures >= 2, "leaf closes between pursuers " + room)
		check(not lost and contact and closest > -1.0, "pursuit and hull separation " + room)
		for unit: Patrol in team:
			check(door.to_local(unit.global_position).y * side > 13, "whole queue clears " + room)
			unit.disengage()
			unit.global_position = unit._start
		await physics_frame
		door.close_for_enemy(actor)

func check_player_crossing(enc, unit: Patrol) -> void:
	var actor = enc.actor
	var original: Vector2 = actor.global_position
	var home := unit.global_position
	unit.set_physics_process(false)
	unit.mode = Patrol.Mode.RETURN
	for door: HingedDoor in enc._doors_by_room["试制间"]:
		for side in [1,-1]:
			actor.global_position = door.to_global(Vector2(-3,-side*52))
			unit.global_position = door.to_global(Vector2(-3,-side*50))
			await physics_frame
			check(door.has_lock and enc._open_passage(door,unit),"drone opens locked workshop door")
			# Leave the swing and the player's full travel clear, even at low flight.
			unit.global_position = door.to_global(Vector2(-3,side*76))
			var direction := Vector2(0,side).rotated(door.rotation)
			actor.apply_fitted_posture(actor.Posture.STANDING,door.to_global(Vector2(-3,-side*6)))
			actor.marker.global_rotation = Vector2.UP.angle_to(direction)
			await physics_frame
			for tick in 60:
				enc._close_passages()
				actor.perform_motion(direction)
				await physics_frame
			check(door.to_local(actor.global_position).y*side>40,"player follows drone through workshop door "+str(side))
			check(door.is_closed() and door.has_lock,"workshop door closes locked after player clears swing")
			actor.global_position = door.to_global(Vector2(-3,-side*15))
			actor.perform_motion(direction*30)
			check(door.to_local(actor.global_position).y*side<8,"closed workshop door still blocks player")
			actor.global_position = original
			await physics_frame
			enc._close_passages()
	unit.global_position = home

func check_distant_patrol(map_seed: int) -> void:
	# Parallel halls line up with a reader, a sliding door and a hinge on these maps.
	set_meta(&"opening_seed", map_seed)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	var enc = current_scene.get_node("PatrolEncounter")
	var doors := current_scene.get_node("Doors").get_children()
	var closed := true
	for tick in 9:
		await physics_frame
		for leaf in doors:
			if not leaf.is_closed() or leaf in enc._passages:
				closed = false
				break
		if not closed: break
	check(closed, "no remote opening on the first tour, seed %d" % map_seed)
	if map_seed != 214: return
	var drone: Patrol = current_scene.get_node("Patrols/HallDrone")
	var door = enc._doors_by_room[enc.Rooms.ARCHIVE][0]
	var side: float = -enc._inside_side(door)
	var approach: Vector2 = enc._door_approach(door, drone, side)
	var target: Vector2 = door.to_global(Vector2(approach.x, -side * enc.Routes.READER_DEPTH))
	var far: Vector2 = door.to_local(drone.global_position)
	check(far.y * side < -200 and absf(far.x - approach.x) < 12, "archive aligned across the room")
	check(not door.enemy_access, "distant drone cannot claim the archive reader")
	check(enc.door_waypoint(drone, target).is_equal_approx(door.to_global(approach)), "approach the entrance from the far hall")
	drone.global_position = door.to_global(approach + Vector2(0, side * 4.25))
	enc.door_waypoint(drone, target)
	check(door.is_closed() and door not in enc._passages, "outside approach tolerance")
	drone.global_position = door.to_global(approach + Vector2(0, side * 4.0))
	enc.door_waypoint(drone, target)
	check(door.opened and door.enemy_access and door in enc._passages, "open at approach tolerance")

func run() -> void:
	for map_seed in [214, 298, 303]: await check_distant_patrol(map_seed)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var enc = current_scene.get_node("PatrolEncounter")
	enc._scheduled_patrols = false
	var actor = enc.actor
	actor.build.points = Vector3i(4, 4, 4)
	actor.build.loadout.clear()
	actor.build.equip(Cloak, true)
	for slot in actor.body._worn.keys():
		actor.body.remove_binding(slot)
	for other in enc.enemies:
		other.set_physics_process(false)
		# Frozen patrols must not occupy a doorway during a solo crossing.
		other.global_position = Vector2(-400,-400)
	var south: HingedDoor
	var tours = enc.hunt_routes
	for kind in [Patrol.Kind.DRONE, Patrol.Kind.BOX]:
		var unit: Patrol = enc._create_unit(kind)
		# The return tests use a fixed waypoint on the far side of each leaf.
		enc.hunt_routes = enc.Routes.new()
		for room in enc._doors_by_room:
			for door in enc._doors_by_room[room]:
				if not door is HingedDoor:
					continue
				await check_return(enc, unit, door, Vector2(9.3, 36))
				await check_return(enc, unit, door, Vector2(-3, -35))
				if room == "暂存间" and absf(door.rotation) > 2:
					south = door
					await check_return(enc, unit, door, Vector2(5, 37), true)
		enc.hunt_routes = tours
		check_cloak(enc, unit, enc._doors_by_room["档案室"][0])
		if south: check_cloak(enc, unit, south)
		if kind == Patrol.Kind.DRONE and south:
			await check_door_chase(enc, unit, south)
			await check_player_crossing(enc,unit)
		elif kind == Patrol.Kind.BOX:
			await check_inspection(enc, unit)
		unit.free()
	check(south != null, "staging room south door")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	enc = current_scene.get_node("PatrolEncounter")
	# These two cases exercise the fixed reader-room circuits on layouts without tours.
	tours = enc.hunt_routes
	enc.hunt_routes = enc.Routes.new()
	check_room_circuits(enc)
	await check_circuit_yield(enc)
	enc.hunt_routes = tours
	await check_repeated_closing(enc)
	await check_exit_reversals()
	print("RESULT patrol crossings=", crossings, " failures=", failures)
	unload_current_scene()
	await create_timer(0.4).timeout
	quit(int(failures > 0))
