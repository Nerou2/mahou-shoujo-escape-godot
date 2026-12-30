extends SceneTree

const Patrol := preload("res://factory/patrol.gd")
const Paths := preload("res://factory/patrol_paths.gd")
const DT := 1.0 / 60
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Patrol navigation: " + label)

func wall(at: Vector2, size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	body.add_child(collider)
	body.position = at
	root.add_child(body)
	return body

func check_routes() -> void:
	var divider := wall(Vector2(100, 90), Vector2(10, 80))
	var panel := wall(Vector2(60, 175), Vector2(10, 10))
	await physics_frame
	var grid := Paths.Grid.new(root.world_2d, Rect2i(0, 0, 200, 200))
	grid.configure_hull(4.0, 1)
	var agent := Paths.new()
	var start := Vector2(10, 80)
	var goal := Vector2(190, 80)
	var listener := Paths.new()
	var second := Paths.new()
	check(listener.waypoint(start, goal, grid, DT, true, true) == Vector2.INF and grid.next_row == 0, "alarm waits for incremental grid build")
	grid.sync()
	check(listener.waypoint(start, goal, grid, DT, true, true).is_finite(), "first listener finds a route")
	check(second.waypoint(start, goal, grid, DT, true, true) == Vector2.INF, "defer simultaneous alarm search")
	check(listener.waypoint(start, goal, grid, DT, true, true).is_finite(), "existing route stays usable")
	await physics_frame
	check(second.waypoint(start, goal, grid, DT, true, true).is_finite(), "next listener resumes next tick")
	var first := agent.waypoint(start, goal, grid, DT)
	check(first != goal and first != start and grid.clear_between(start, first), "detour around divider")
	var retry := agent.retry
	for tick in 6:
		panel.position.x += 1
		panel.force_update_transform()
		grid.door_moved(Rect2(50, 165, 30, 20), 1)
		check(agent.waypoint(start, goal, grid, DT) == first and agent.retry < retry, "keep route past distant edits")
		retry = agent.retry
	# Block the smoothed first leg between its endpoints.
	panel.position = (start + first) * 0.5
	panel.force_update_transform()
	grid.door_moved(Rect2(50, 165, 30, 20), 1)
	grid.door_moved(Rect2(panel.position - Vector2(5,5), Vector2(10,10)), 1)
	var next := agent.waypoint(start, goal, grid, DT)
	check(not grid.clear_between(start, first) and grid.clear_between(start, next) and next != start, "reroute blocked shortcut")
	var later := agent.path[agent.path.size() - 7]
	var gate := wall(later, Vector2(10,10))
	await physics_frame
	grid.door_moved(Rect2(later - Vector2(5,5), Vector2(10,10)), 1)
	agent.waypoint(start, goal, grid, DT)
	check(not agent.path.is_empty() and not agent.path.has(later), "reroute before reaching a blocked cell")
	var old := agent.path[agent.path.size() - 9]
	gate.position = old
	gate.force_update_transform()
	grid.door_moved(Rect2(old - Vector2(5,5), Vector2(10,10)).merge(Rect2(later - Vector2(5,5), Vector2(10,10))), 1)
	grid.sync()
	grid.door_moved(Rect2(10,160,20,20), 1)
	grid.sync()
	agent.waypoint(start, goal, grid, DT)
	check(not agent.path.is_empty() and not agent.path.has(old), "resume after missing two grid updates")
	for body in [gate, divider, panel]:
		body.free()
	await physics_frame
	check(agent.waypoint(start, goal, grid, DT) == goal and agent.path.is_empty(), "return to direct travel")

func check_traffic() -> void:
	var level := load("res://pixel_top/factory_top.tscn")
	seed(345)
	change_scene_to_packed(level)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var enc = stage.get_node("PatrolEncounter")
	enc.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.player.invisible_left = 90.0
	for unit in enc.units:
		unit.set_physics_process(false)
		unit.global_position -= Vector2(4000,4000)
	var junction: Vector2 = stage.get_node("Floor").active_plan.junction
	var center: Vector2 = stage.MapFloor.world(junction.x - 94, junction.y)
	var left := center - Vector2(40,0)
	var right := center + Vector2(40,0)
	var a: Patrol = enc._create_unit(Patrol.Kind.BOX)
	var b: Patrol = enc._create_unit(Patrol.Kind.BOX)
	a.set_physics_process(false)
	b.set_physics_process(false)
	a.global_position = left
	b.global_position = right
	a.investigate(right)
	b.investigate(left)
	var closest := INF
	for tick in 200:
		await physics_frame
		a.advance_investigation(DT)
		b.advance_investigation(DT)
		closest = minf(closest, a.position.distance_to(b.position))
		if a._look_time > 0 and b._look_time > 0: break
	check(closest > a.hull_radius + b.hull_radius - 0.1, "head-on pass keeps both hulls separate")
	check(a._look_time > 0 and b._look_time > 0, "both reach opposite sound sources")
	var barrier := wall(center + Vector2(0,17), Vector2(94,4))
	a.global_position = left
	b.global_position = center
	a.investigate(right)
	for tick in 190:
		await physics_frame
		a.advance_investigation(DT)
		if a._look_time > 0: break
	check(a._look_time > 0 and a.position.x > center.x, "pass on open side next to wall")
	barrier.free()
	# Two adjacent guards leave a pocket. Clear the pair without reversing
	# back into the seam when the nearest guard changes.
	var c: Patrol = enc._create_unit(Patrol.Kind.BOX)
	c.set_physics_process(false)
	a.global_position = left
	b.global_position = center + Vector2.UP * 9.0
	c.global_position = center + Vector2.DOWN * 9.0
	a.investigate(right)
	var reversals := 0
	var previous := Vector2.ZERO
	for tick in 210:
		await physics_frame
		var start := a.global_position
		a.move_toward_point(right, DT)
		var step := a.global_position - start
		if step.length() > 0.05:
			if previous.dot(step.normalized()) < -0.65: reversals += 1
			previous = step.normalized()
		if a.global_position.distance_to(right) < 2.0: break
	check(reversals < 4, "no rapid reversals between neighboring guards")
	check(a.global_position.distance_to(right) < 2.0, "round a pair of guards in an open lane")
	c.global_position -= Vector2(4000,4000)
	# With the same last sighting in view, search behind a partner already looking.
	a.global_position = center - Vector2(34,0)
	b.global_position = center - Vector2(18,0)
	for unit in [a, b]:
		unit.mode = Patrol.Mode.SEARCH
		unit.last_seen = center
		unit.memory_left = Patrol.LOST_SECONDS
		unit._look_time = 0.0
	await physics_frame
	b._search_last_seen(DT)
	var waiting_at := a.global_position
	a._search_last_seen(DT)
	check(a._look_time > 0.0 and a.position == waiting_at, "sweep behind partner without crowding")
	a.last_seen = right
	a._search_last_seen(DT)
	check(a.position != waiting_at, "different destination still needs a detour")
	b.global_position = right + Vector2(10,0)
	# The synthetic circuit exercises fallback steering on layouts without room tours.
	var tours = enc.hunt_routes
	enc.hunt_routes = enc.Routes.new()
	a.assign_circuit(PackedVector2Array([left,center,center+Vector2.DOWN*12,left+Vector2.DOWN*12]),0)
	a.mode = Patrol.Mode.PATROL
	await physics_frame
	var before := a.position
	a.push_back(Vector2.UP * 12.0)
	for tick in 40:
		if a.recoil.length_squared() < 0.01: break
		a._physics_process(DT)
	var displaced := a.position
	check(before.y - displaced.y > 11.8, "apply recoil before returning")
	a._physics_process(DT)
	check(displaced.distance_to(a.position) <= a.speed * DT + 0.01, "no snap to circuit after recoil")
	for tick in 50: a._physics_process(DT)
	check(a.mode == Patrol.Mode.PATROL, "resume circuit after recoil")
	await check_recovery(enc, a, center)
	enc.hunt_routes = tours
	await check_shelf(enc,a,center)
	unload_current_scene()
	await create_timer(0.4).timeout

func check_shelf(enc, box: Patrol, center: Vector2) -> void:
	var drone: Patrol = enc._create_unit(Patrol.Kind.DRONE)
	drone.set_physics_process(false)
	drone.flight_height = Patrol.Item.Height.MEDIUM
	var shelf := wall(center,Vector2(30,12))
	# The 15-unit gap admits the player but neither patrol hull.
	var ledge := wall(center+Vector2(-10,25),Vector2(50,8))
	await physics_frame
	for unit: Patrol in [box,drone]:
		unit.mode = Patrol.Mode.CHASE
		unit.global_position = center + Vector2(30,-14)
		unit.last_seen = center + Vector2(2,13.5)
		var grid: Paths.Grid = enc.grid_for(unit)
		grid.door_moved(Rect2(center-Vector2(35,6),Vector2(50,35)),1)
		check(not grid.can_stand(unit.last_seen),"shelf: target inside hull clearance")
		var exact := Paths.new()
		var origin := unit.global_position
		check(exact.waypoint(origin,unit.last_seen,grid,DT)==origin,"shelf: exact destination cannot be routed")
		var crossed := false
		for tick in 140:
			await physics_frame
			var before := unit.global_position
			unit.move_toward_point(unit.last_seen,DT)
			if before.distance_to(unit.global_position)>unit.speed*DT+.1 or unit.global_position.distance_to(unit.global_position.clamp(center-Vector2(15,6),center+Vector2(15,6)))<unit.hull_radius-.1:
				crossed = true
			if unit.global_position.y >= center.y+12 and unit.global_position.distance_to(unit.last_seen)<=unit.attack_radius: break
		check(not crossed,"shelf: no warp or clipping")
		check(unit.global_position.y >= center.y+12 and unit.global_position.distance_to(unit.last_seen)<=unit.attack_radius,"shelf: reach open side with obstructed endpoint")
		# Repeated sideways motion on the open side must still trigger a flank.
		unit.global_position = center + Vector2(29,16)
		unit.last_seen = center + Vector2(29,-23)
		unit._travel_frame = -2
		var flank := Vector2.INF
		for tick in 60:
			unit.global_position.x = center.x + (27 if tick%2 else 40)
			var next := unit._travel_target(unit.last_seen,DT)
			if next != unit.last_seen:
				flank = next
				break
		check(flank.is_finite() and flank.distance_to(unit.last_seen)<unit.attack_radius,"shelf: lateral loop picks an attack position")
		unit.last_seen = center + Vector2(36,12)
		check(unit._travel_target(unit.last_seen,DT)==unit.last_seen and unit._detour_left==0,"shelf: moving target cancels stale flank")
		unit.global_position -= Vector2(4000,4000)
	shelf.free()
	ledge.free()

func check_recovery(enc, bot: Patrol, center: Vector2) -> void:
	# The authored return point is temporarily inside a solid obstruction.
	var left := center - Vector2(40,0)
	var right := center + Vector2(40,0)
	bot.assign_circuit(PackedVector2Array([left,right,right+Vector2.DOWN*12,left+Vector2.DOWN*12]),0)
	bot._distance = bot._route.get_closest_offset(center - bot._start)
	var blocked := bot._distance
	bot.mode = Patrol.Mode.RETURN
	var obstacle := wall(center,Vector2(12,12))
	await physics_frame
	# Losing sight must not send the unit into the obstruction until the stall timer fires.
	var origin := center - Vector2(0,24)
	bot.position = origin
	bot.mode = Patrol.Mode.CHASE
	bot.lose_actor()
	bot.memory_left = DT
	bot._update_behavior(DT)
	var home: Vector2 = bot._start + bot._route.sample_baked(bot._distance)
	check(bot.mode == Patrol.Mode.RETURN and bot.position == origin, "search ends without teleporting")
	check(home.distance_to(center) > bot.hull_radius + 6, "rejoin clear part of obstructed circuit after cloak")

	# A point can also become blocked while the unit is already returning.
	bot.position = left
	bot._distance = blocked
	var biggest := 0.0
	for tick in 360:
		await physics_frame
		var before := bot.position
		bot._update_behavior(DT)
		biggest = maxf(biggest,bot.position.distance_to(before))
		if bot.mode == Patrol.Mode.PATROL: break
	check(bot.mode == Patrol.Mode.PATROL and bot._distance != blocked, "bypass blocked return point")
	check(biggest <= bot.speed * DT + 0.1, "recovery respects movement speed")

	# An inspection cannot skip its destination to rejoin the patrol.
	bot.position = left
	bot.mode = Patrol.Mode.RETURN
	enc._visitor = bot
	var saved := bot._distance
	var sidestep := false
	# Allow time to walk to the closest reachable grid point before the stall.
	for tick in 270:
		await physics_frame
		bot.move_toward_point(center,DT)
		if bot._detour_left > 0.0 and bot.position.distance_to(bot._travel_origin) > 8.0:
			sidestep = true
			break
	check(sidestep and enc._visitor == bot and bot._distance == saved, "stalled visitor sidesteps without losing assignment")
	obstacle.free()
	for tick in 180:
		await physics_frame
		bot.move_toward_point(center,DT)
		if bot.position.distance_to(center) < 0.1: break
	check(bot.position.distance_to(center) < 0.1, "reach inspection goal after blockage clears")
	enc._visitor = null

func run() -> void:
	await check_routes()
	await check_traffic()
	print("NAVIGATION ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
