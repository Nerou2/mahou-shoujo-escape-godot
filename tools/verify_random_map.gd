extends SceneTree

const FloorPlan := preload("res://search_floor.gd")
const Slots := preload("res://factory/save_slots.gd")
const Rooms := preload("res://factory/rooms.gd")
var failures := 0
var current := 0
var digest := HashingContext.new()
var variants := {}
var directions := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok: return
	failures += 1
	if failures <= 10: push_error("Layout %d: %s" % [current,label])

func check_geometry(plan: Dictionary) -> void:
	directions[plan.exit_direction] = true
	var halls: Array[Rect2] = []
	var doors := {}
	var all := {}
	for f in plan.floors:
		var r := Rect2(f[0],f[1],f[2],f[3])
		if f[4]=="环廊": halls.append(r)
		else: all.get_or_add(f[4],[]).append(r)
	for room in all:
		var rect: Rect2 = all[room][0]
		for patch: Rect2 in all[room]: rect = rect.merge(patch)
		variants.get_or_add(room, {})[rect.size] = true
		for patch: Rect2 in all[room]:
			for hall in halls:
				check(not patch.grow(-0.01).intersects(hall),"overlapping corridor " + room)
	# Flood through hall patches, requiring a real crossing rather than a point contact.
	var queue := [halls.pop_back()]
	while not queue.is_empty():
		var r: Rect2 = queue.pop_back()
		for i in range(halls.size()-1,-1,-1):
			var overlap := r.intersection(halls[i])
			if minf(overlap.size.x,overlap.size.y)>14: queue.append(halls.pop_at(i))
	check(halls.is_empty(),"disconnected halls")
	for d in plan.doors:
		var p := Vector2(d[0],d[1])
		var room: String = Rooms.behind(d[3])
		doors[room] = doors.get(room,0)+1
		var n := Vector2.RIGHT if d[2] else Vector2.DOWN
		if not all[room].any(func(r):return r.has_point(p+n*10)): n = -n
		check(all[room].any(func(r):return r.has_point(p+n*10)), "door inside " + room)
		check(plan.floors.any(func(f):return f[4]=="环廊" and Rect2(f[0],f[1],f[2],f[3]).has_point(p-n*10)),"door outside "+room)
		for w in plan.walls:
			var wall := Rect2(Vector2(w[0],w[1]),Vector2(w[2]-w[0],w[3]-w[1])).grow(8)
			check(not wall.intersects(Rect2(p-n*10,n*20).abs(),true),"blocked threshold "+room)
	check(doors.size()==17 and plan.branches.size()==4,"room count")
	for room in plan.branches:
		check(doors[room]==1,"branch access "+room)
	check(plan.crevices.size()==4 and plan.circuits.size()==12,"base crevice and patrol counts")
	var visited := {}
	for path in plan.circuits:
		for i in path.size():
			for room in all:
				for patch: Rect2 in all[room]:
					if patch.has_point(path[i]): visited[room] = true
			for f in plan.cover:
				check(not Rect2(f[0],f[1],f[2],f[3]).grow(7).intersects(Rect2(path[i-1],path[i]-path[i-1]).abs(),true),"patrol blocked")
	check(visited.size()==2 and visited.has_all(["监控室","档案室"]),"only priority rooms on regular circuits")
	digest.update(var_to_bytes([plan.floors,plan.walls,plan.doors,plan.cover,plan.circuits,plan.crevices]))

func check_crevices(stage) -> void:
	var floor_node = stage.get_node("Floor")
	var actor = stage.player
	var start: Vector2 = actor.global_position
	var counts := {}
	var extra: Array = stage.crevices.slice(5)
	for site in stage.crevices:
		var at: Vector2 = site.global_position + site.inward * 14.0
		var room: String = floor_node.location_at(at)
		counts[room] = counts.get(room,0) + 1
		if site not in extra: continue
		check(room == "环廊" or room in floor_node.active_plan.wall_layouts,"valid crevice location")
		check(not actor.test_move(Transform2D(0,at),Vector2.ZERO,null,0.08,true),"blocked crevice in "+room)
		for hook in actor.hook_sources:
			check(not site.survey_bounds().intersects(hook.survey_bounds()),"hook overlaps crevice in "+room)
		check(site.contains_pointer(site.global_position-site.inward*5),"wall hitbox in "+room)
		stage._relocate_player(at)
		check(stage.nearby_crevice()==site,"usable crevice in "+room)
		actor.global_position = site.global_position - site.inward*14
		check(not site.in_range(actor),"wrong side of crevice in "+room)
	stage._relocate_player(start)
	check(stage.crevices.size()==12 and counts.size()==8 and counts.get("环廊")==5,"seven distinct rooms and five corridor crevices")
	for room in ["旧工具间","零件库","机体装配间","员工休息室","清洁杂物间"]:
		check(counts.get(room)==1,"one guaranteed crevice in "+room)

func check_crevice_save() -> void:
	var stage = load(Slots.DEBUG_MAP).instantiate()
	# A central wall hook used to leave no space in the compact break room.
	seed(25)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	check_crevices(stage)
	var slot = stage.player.inventory.Slot.MOUTH
	check(stage.crevices.size()==12 and stage.crevices.back().install_from_slot(stage.player,slot),"install before save")
	var before: Array = stage.crevices.map(func(site): return [site.position,site.inward,site.height])
	var snapshot = stage.RunState.capture(stage)
	if not Slots.load_run(self,bytes_to_var(var_to_bytes(snapshot))):
		check(false,"load crevice save")
		return
	await scene_changed
	await physics_frame
	await physics_frame
	var restored = current_scene.crevices
	check(before == restored.map(func(site): return [site.position,site.inward,site.height]),"restore crevice positions and heights")
	check(restored.back().item != null,"restore installed card")
	unload_current_scene()
	await process_frame

func check_plates(floor_node):
	var placed: Array[Rect2] = []
	for door in floor_node.active_plan.doors:
		var plate: Rect2 = floor_node.plate_bounds(door)
		var title: String = floor_node.plate_title(door)
		check(title == Rooms.behind(door[3]), "door name "+door[3])
		var length := plate.size.y if door[2] else plate.size.x
		check(length >= 6.0+4.5*title.length(), "readable plate "+title)
		check(not placed.any(func(other):return plate.intersects(other)), "overlapping plate "+title)
		placed.append(plate)
		for corner in [plate.position,plate.end,Vector2(plate.end.x,plate.position.y),Vector2(plate.position.x,plate.end.y)]:
			check(floor_node.walls.any(func(w):return w.has_point(corner)), "plate outside wall "+title)

func check_corner_spring() -> void:
	# A low cabinet and a parts tray seal the north-east corner of the assembly room.
	current = 71
	var stage = load(Slots.DEBUG_MAP).instantiate()
	var build = stage.get_node("Player").build
	build.skills.clear()
	build.skills[&"affinity"] = 2
	seed(current)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	check(stage.run_seed == 837329523 and stage.mana_springs.size() == 15, "spring roll count")
	var spring = stage.mana_springs[1]
	var floor_node = stage.get_node("Floor")
	var corner := Vector2(3487.3, 600)
	check(spring.rolled_position.is_equal_approx(corner) and spring.grade == spring.Size.MEDIUM, "seeded spring identity")
	check(spring.position.distance_to(corner) > spring.REACH and floor_node.location_at(spring.position) == "机体装配间", "move sealed spring within room")
	for point in stage.traps.sites:
		check(point.distance_to(corner) > 16, "no teleport or plate in sealed corner")
	var actor = stage.player
	actor.apply_fitted_posture(actor.Posture.STANDING, floor_node.local_world("机体装配间",870,350))
	actor.mana = 0
	for i in 24:
		actor.perform_motion((spring.position - actor.global_position).limit_length(3))
		await physics_frame
	check(actor.global_position.distance_to(spring.position) < 1, "walk from assembly aisle to spring")
	var before: float = spring.remaining
	check(stage.try_interact(spring, &"interact"), "start absorption on foot")
	await physics_frame
	await physics_frame
	check(actor.mana > 0 and spring.remaining < before, "absorb from repaired site")
	unload_current_scene()
	await process_frame

func check_branch_spawns() -> void:
	for layout_seed in [81,94]:
		current = layout_seed
		set_meta(&"opening_seed",layout_seed)
		var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
		root.add_child(stage)
		current_scene = stage
		await physics_frame
		await physics_frame
		check_crevices(stage)
		var enc = stage.get_node("PatrolEncounter")
		if layout_seed == 94:
			var post: Dictionary = enc._posts[4]
			var view := Rect2(post.points[0],Vector2.ZERO).grow(40)
			check(enc._entry_point(post.kind,4,view).x == -1,"avoid branch when the clear end is on screen")
			var approach: Vector2i = enc._entry_point(post.kind,-1,view)
			check(approach.x >= 0 and approach.y in enc._posts[approach.x].entries,"another post supplies a clear approach")
		var branches: Dictionary = stage.get_node("Floor").active_plan.branches
		for room in branches:
			var path: Array = branches[room]
			var street := FloorPlan.world(path[-1].x,path[-1].y)
			var bend := FloorPlan.world(path[-2].x,path[-2].y)
			check(not stage.player.test_move(Transform2D(0,bend),street-bend),"clear branch mouth at spawn: "+room)
		unload_current_scene()
		await process_frame

func run() -> void:
	digest.start(HashingContext.HASH_SHA256)
	for i in 240:
		current = i
		check_geometry(FloorPlan.RandomLayout.new().generate(FloorPlan.plan,i))
	for room in variants:
		if room!="出口": check(variants[room].size()>5,"size variety "+room)
	check(directions.size()==4,"exit directions")
	print("GEOMETRY 240 seeds ",digest.finish().hex_encode()," failures ",failures)
	var multi_room := false
	var partners := {}
	var escaped := {}
	digest.start(HashingContext.HASH_SHA256)
	for i in 10:
		current = i
		var stage = load(Slots.DEBUG_MAP).instantiate()
		seed(i)
		root.add_child(stage)
		current_scene = stage
		await physics_frame
		var floor_node = stage.get_node("Floor")
		var plan: Dictionary = floor_node.active_plan
		check_plates(floor_node)
		check_crevices(stage)
		var encounter = stage.get_node("PatrolEncounter")
		var sites: PackedVector2Array = encounter._mount_sites
		var start: Vector2 = encounter._doors_by_room["旧工具间"][0].global_position
		check(sites.size() == encounter.Turret.SITE_COUNT, "enough random turret reserves")
		for n in sites.size():
			var point := sites[n]
			check(floor_node.location_at(point) == "环廊", "turret outside corridor")
			check(point.distance_to(start) > encounter.Turret.MAX_RANGE and point.distance_to(stage.player.position) > encounter.Turret.MAX_RANGE, "turret in starting area")
			for j in n: check(point.distance_to(sites[j]) >= 150, "turrets too close")
			var local: Vector2 = (point - FloorPlan.OFFSET) / FloorPlan.PLAN_SCALE
			for box in plan.cover:
				check(not Rect2(box[0],box[1],box[2],box[3]).grow(11).has_point(local), "turret overlapping cover")
			for wall in plan.walls:
				var edge := Geometry2D.get_closest_point_to_segment(local, Vector2(wall[0],wall[1]), Vector2(wall[2],wall[3]))
				check(edge.distance_to(local) >= 12.9, "turret overlapping wall")
		check(floor_node.location_at(stage.player.position)=="旧工具间","start")
		check(stage.ducts.size()==8 and plan.ducts.size()==4,"pair count")
		var seen := {}
		stage.player.apply_fitted_posture(stage.player.Posture.SUPINE,stage.player.position)
		for vent in stage.ducts:
			var room: String = floor_node.location_at(vent.position+vent.normal*5)
			check(room in plan.wall_layouts and room not in ["监控室","档案室"],"vent room "+room)
			multi_room = multi_room or seen.has(room)
			check(room != floor_node.location_at(vent.other.position+vent.other.normal*5), "duct connects different rooms")
			seen[room] = true
			check(vent.other.other==vent and vent.landing(stage.player)!=Vector2.INF,"vent landing "+room)
		check(seen.has("旧工具间"),"tool vent")
		var exit = stage._tool_duct[1]
		partners[floor_node.location_at(exit.position+exit.normal*5)] = true
		digest.update(var_to_bytes([stage.run_seed,plan.ducts]))
		if i<2 and OS.get_cmdline_user_args().size() and DisplayServer.get_name()!="headless":
			stage.open_map()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("layout%d.png"%i))
			stage.overview.dismissed.emit()
		var gate = stage.exit_gate
		var actor = stage.player
		check(floor_node.location_at(gate.to_global(Vector2(0,20)))=="环廊","exit approach")
		actor.apply_fitted_posture(actor.Posture.STANDING,gate.front.to_global(Vector2(0,12)))
		actor.marker.global_rotation = gate.front.global_rotation
		for tick in 200: gate.advance(1.0/60,actor)
		check(gate.opened and not stage.escaped,"card scan")
		actor.global_position = gate.to_global(Vector2(0,18))
		check(not actor.blink_allowed.call(gate.to_global(Vector2(0,-36))),"no blink through scanned exit "+str(plan.exit_direction))
		actor.perform_motion(plan.exit_direction*17.5)
		actor.perform_motion(plan.exit_direction.orthogonal()*2.0)
		stage._physics_process(0.016)
		check(not stage.escaped,"walk along the near side of the gate "+str(plan.exit_direction))
		var pose: int = i % actor.Posture.size()
		var sideways := i >= 4
		actor.apply_fitted_posture(pose,gate.global_position)
		actor.marker.global_rotation = gate.global_rotation + (PI/2 if sideways else 0.0)
		stage._physics_process(0.016)
		check(not stage.escaped,"on the threshold "+str(plan.exit_direction))
		actor.perform_motion(plan.exit_direction*0.5)
		stage._physics_process(0.016)
		check(not stage.escaped,"centre alone cannot trigger escape")
		var proportions: Vector2 = actor.BODY_PROPORTIONS[pose]
		var depth: float = gate._threshold.size.y*0.5 + actor.RIM_RADIUS*(proportions.x if sideways else proportions.y)
		actor.perform_motion(plan.exit_direction*(depth-0.75))
		stage._physics_process(0.016)
		check(not stage.escaped,"trailing edge still in doorway for pose "+str(pose))
		actor.perform_motion(plan.exit_direction*0.5)
		stage._physics_process(0.016)
		check(stage.escaped and stage.report.visible,"whole body through gate "+str(plan.exit_direction))
		escaped[plan.exit_direction] = true
		paused = false
		unload_current_scene()
		await process_frame
	check(multi_room,"multiple ducts in one room")
	check(partners.size()>2,"random tool destinations")
	check(escaped.size()==4,"four interactive exit directions")
	print("ESCAPED ",escaped.keys())
	print("LIVE 10 maps ",digest.finish().hex_encode()," partners ",partners.keys()," failures ",failures)
	await check_crevice_save()
	await check_branch_spawns()
	await check_corner_spring()
	print("CORNER failures ",failures)
	await create_timer(0.3).timeout
	quit(int(failures>0))
