extends SceneTree

var checks := 0
var failures := 0
var stage
var encounter
var slots

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func bind_stage() -> void:
	stage = current_scene
	encounter = stage.get_node("PatrolEncounter")
	stage.player.invisible_left = 60.0

func grab(match_item: Callable):
	for box in stage.containers:
		for item in box.loot:
			if match_item.call(item):
				box.loot.erase(item)
				return item
	return null

func place(item, at: Vector2):
	var ground = stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(ground)
	ground.global_position = at
	ground._support_height = stage.player.support_height_at
	ground.item = item
	ground._settle()
	stage._register_ground(ground)
	return ground

func check_ownership() -> void:
	var all_items := []
	for box in stage.containers: all_items.append_array(box.loot)
	for site in stage.crevices: all_items.append(site.item)
	for ground in stage.get_node("GroundItems").get_children(): all_items.append(ground.item)
	for unit in encounter.units: all_items.append_array(unit.cargo)
	all_items.append_array(stage.player.inventory._contents)
	all_items.append_array(stage.player.inventory.pockets)
	var objects := {}
	var codes := {}
	for item in all_items:
		if item == null: continue
		if item.is_room_key(): codes[item.key_for] = codes.get(item.key_for,0)+1
		for part in [item]+item.stack_members:
			objects[part] = objects.get(part,0)+1
	for door in stage.new_doors:
		var code = door.access_code if "access_code" in door else door.lock_kind
		check(codes.get(code) == 1,"credential count for " + str(code))
	for box in stage.containers:
		for item in stage._initial_stock[box]:
			check(objects.get(item) == 1,"original ownership " + item.display_name)

func check_keys() -> void:
	var master = stage.Loot.master_key()
	check(master.opens_lock(&"restraint") and master.opens_lock(&"room_旧工具间") and master.opens_lock(&"safe_试制间_1"),"master lock targets")
	check(not master.opens_lock(stage.exit_gate.access_code) and not master.reusable,"card gate rejects master")
	master.use_once()
	check(not master.usable() and not master.opens_lock(&"restraint"),"single use")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2706
	var count := 0
	for i in 2000:
		var key = stage.Loot.enemy_key(rng)
		if key.key_for == &"": count += 1
		elif key.key_for != &"restraint": check(false,"bonus created room credential")
	check(count >= 340 and count <= 460,"master key frequency: %d" % count)

func check_confiscation() -> void:
	var old = stage.get_node("Equipment/WallCrevice")
	var site = stage.crevices.filter(func(c): return c != old)[0]
	var ordinary = func(it): return not it.is_room_key() and it.installable
	var paper = func(it): return it.document_id != &""
	old.item = grab(ordinary)
	var other = grab(ordinary)
	site.item = other
	var pocket = grab(paper)
	if not pocket: pocket = stage.Loot.document(0)
	var second = grab(paper)
	stage.player.inventory._merge_stack(pocket,second if second else stage.Loot.document(1))
	stage.player.inventory.pockets[0] = pocket
	var saved = grab(ordinary)
	var guard = encounter.units[0]
	guard.cargo.append(saved)
	var held = grab(func(it):return String(it.key_for).begins_with("room_"))
	var slot = stage.player.Inventory.Slot.RIGHT_HAND
	stage.player.inventory._contents[slot] = held
	var dropped = place(grab(ordinary),stage.player.global_position)
	for door in stage.new_doors:
		if door.starts_locked: door.has_lock = false
	check(stage.cell_gate.open_for_enemy(stage.player),"open cell before custody")
	check(stage.exit_gate.open_for_enemy(stage.player),"open reader door before custody")
	for box in stage.containers:
		if box.kind == "safe": box.door.has_lock = false
	encounter._carrier = encounter.units[1]
	for cycle in 2:
		stage.reset_after_custody()
		if cycle == 0:
			check(stage.cell_gate.opened and stage.cell_gate in stage._pending_closures,"escort needs open cell")
			encounter._carrier = null
			stage._close_after_custody()
		check(not stage.cell_gate.opened and stage.cell_gate.has_lock and not stage.exit_gate.enemy_access and not stage.exit_gate.opened,"secure cell and reader")
		check(not old.item and site.item == other,"crevice persistence")
		check(guard.cargo.has(saved) and stage.player.inventory.pockets[0] == pocket and pocket.quantity == 2,"protected items")
		check(not dropped.item and stage.player.inventory._contents[slot] == null,"confiscation")
		check(stage.get_node("GroundItems").get_children().any(func(g):return g.item == held),"held key left for pickup")
		check(stage.containers.any(func(b):return b.loot != stage._initial_stock[b]),"restock changed")
		for door in stage.openables:
			if door.starts_locked: check(door.has_lock or door in stage._pending_closures,"relock")
		check_ownership()

func check_patrol() -> void:
	var guard = encounter.units[0]
	var other = encounter.units[1]
	var corner: Vector2 = stage.get_node("Floor").active_plan.junction
	var point: Vector2 = stage.MapFloor.world(corner.x-94,corner.y)
	var route := PackedVector2Array([point-Vector2(30,0),point+Vector2(92,0),point+Vector2(92,80),point-Vector2(30,80)])
	# Place the drops along a known straight circuit, including after the legacy reload.
	var tours = encounter.hunt_routes
	encounter.hunt_routes = encounter.Routes.new()
	guard.assign_circuit(route,0)
	guard.global_position = point
	guard._distance = guard._route.get_closest_offset(guard.position - guard._start)
	guard.rotation = 0
	guard.mode = guard.Mode.PATROL
	other.global_position = point + Vector2(60,0)
	other.mode = other.Mode.RETURN
	other.rotation = 0
	var loot = grab(func(it): return not it.is_room_key())
	# Another patrol may see the test item from its side of the wall.
	for unit in encounter.units.slice(1): unit.down_left = 1.0
	var floor_node = stage.get_node("Floor")
	var wall: Rect2 = floor_node.walls[0]
	var normal := Vector2.RIGHT if wall.size.x < wall.size.y else Vector2.DOWN
	var center: Vector2 = floor_node.to_global(wall.get_center())
	guard.global_position = center - normal * 16
	guard.rotation = normal.angle()
	var ground = place(loot,center + normal * 15)
	check(not guard.has_line_to(ground.global_position),"wall crosses pickup ray")
	stage._scan_drops(0.25)
	check(ground.item == loot,"wall blocks pickup inside circle")
	ground.global_position = center + normal * 32
	stage._scan_drops(0.25)
	check(ground.item == loot,"wall blocks forward pickup beyond circle")
	guard.global_position = point
	guard.rotation = 0
	ground.global_position = point - Vector2(33,0)
	stage._scan_drops(0.25)
	check(ground.item == loot,"behind drone beyond circle")
	ground.global_position = point - Vector2(32,0)
	check(not guard._sees(ground.global_position) and guard.has_line_to(ground.global_position),"clear rear edge outside vision")
	stage._scan_drops(0.25)
	check(guard.pickup_target == ground and ground.item == loot and guard.cargo.is_empty(),"rear edge starts pickup")
	guard._update_behavior(0.1)
	stage._scan_drops(1.99)
	check(guard.global_position == point and ground.item == loot and guard.cargo.is_empty(),"patrol waits two seconds")
	stage._scan_drops(0.01)
	check(guard.cargo == [loot] and not ground.item,"rear edge of drone circle included")
	guard.cargo.erase(loot)
	other.down_left = 0.0
	ground = place(loot,point + Vector2(40,20))
	check(guard._sees(ground.global_position),"off-route item in view")
	ground.patrol_delay = 0.2
	stage._scan_drops(0.25)
	check(ground.item == loot,"landing protection in view")
	var progress = guard._distance
	stage._scan_drops(0.25)
	check(ground.item == loot and guard.cargo.is_empty(),"sight alone cannot collect a drop")
	ground.global_position = point + Vector2(26,0)
	stage._scan_drops(0.25)
	check(guard.pickup_target == ground and ground.item == loot,"visible item starts pickup in reach")
	stage._scan_drops(0.4)
	guard.down_left = 1.0
	stage._scan_drops(0.25)
	check(not guard.collecting() and ground.item == loot,"stun interrupts pickup")
	guard.down_left = 0.0
	stage._scan_drops(0.25)
	check(guard.collecting() and guard.pickup_elapsed == 0.0,"stun clears progress")
	ground.global_position = point - Vector2(40,0)
	stage._scan_drops(0.25)
	check(not guard.collecting() and ground.item == loot,"out of range interrupts pickup")
	ground.global_position = point + Vector2(26,0)
	stage._scan_drops(0.25)
	guard.global_position = center - normal * 16
	ground.global_position = center + normal * 15
	stage._scan_drops(0.25)
	check(not guard.collecting() and ground.item == loot,"wall interrupts pickup")
	guard.global_position = point
	ground.global_position = point + Vector2(26,0)
	stage._scan_drops(0.25)
	other.global_position = ground.global_position
	stage._scan_drops(0.25)
	check(guard.collecting() and not other.collecting(),"closer patrol cannot duplicate pickup")
	other.global_position = point + Vector2(60,0)
	stage._scan_drops(1.75)
	check(guard.cargo == [loot] and not ground.item,"visible item collected in reach")
	check(guard.mode == guard.Mode.PATROL and guard._distance == progress and guard.global_position == point,"pickup preserves route progress")
	var card = grab(func(it):return it.key_for == stage.exit_gate.access_code)
	guard.rotation = PI
	other.rotation = PI
	var drop = place(card,point + Vector2(86,0))
	encounter._dispatch = other
	stage._scan_drops(0.25)
	check(guard.mode == guard.Mode.PATROL and drop.item == card,"distant card does not divert patrol or dispatch")
	other.move_toward_point(point + Vector2(100,0),0.2,encounter.ESCORT_SPEED)
	stage._scan_drops(0.25)
	stage._scan_drops(2.0)
	check(encounter._dispatch == other and other.mode == other.Mode.RETURN and other.cargo.has(card) and not drop.item,"collect in transit without cancelling dispatch")
	encounter._dispatch = null
	other.cargo.erase(card)
	for mode in [other.Mode.RETURN,other.Mode.INVESTIGATE,other.Mode.CHASE,other.Mode.SEARCH,other.Mode.ESCORT]:
		other.mode = mode
		if mode == other.Mode.ESCORT: encounter._carrier = other
		if mode == other.Mode.INVESTIGATE: encounter._visitor = other
		var pose = other.global_transform
		drop = place(card,other.global_position - Vector2(18,0))
		stage._scan_drops(0.25)
		check(other.pickup_target == drop and drop.item == card,"pickup window in mode %d" % mode)
		stage._scan_drops(2.0)
		check(other.mode == mode and other.global_transform == pose and other.cargo.count(card) == 1 and not drop.item,"pickup preserves action %d" % mode)
		if mode == other.Mode.ESCORT:
			check(encounter._carrier == other,"pickup preserves escort")
			encounter._carrier = null
		if mode == other.Mode.INVESTIGATE:
			check(encounter._visitor == other,"pickup preserves inspection")
			encounter._visitor = null
		other.cargo.erase(card)
	other.mode = other.Mode.RETURN
	drop = place(card,other.global_position)
	other.down_left = 1.0
	stage._scan_drops(0.25)
	check(drop.item == card and not other.cargo.has(card),"disabled unit ignores contact")
	other.down_left = 0.0
	other.global_position = point + Vector2(120,0)
	drop.global_position = point - Vector2(40,0)
	guard._update_behavior(1.0/60)
	check(guard.global_position.x > point.x and drop.item == card,"no remote transfer")
	drop.global_position = guard.global_position
	stage._scan_drops(0.25)
	stage._scan_drops(1.99)
	check(guard.pickup_target == drop and drop.item == card,"card remains claimable just before completion")
	var hand = stage.player.Inventory.Slot.LEFT_HAND
	var height = stage.player.held_height(hand)
	check(stage.player.inventory.receive(drop.item,hand,height,height),"player takes card")
	drop.finish_remote_pickup()
	stage._scan_drops(0.1)
	check(not guard.collecting() and stage.player.inventory.item_at(hand) == card,"player keeps contested card")
	guard._update_behavior(1.0/60)
	check(not guard.cargo.has(card) and guard.mode == guard.Mode.PATROL,"player wins race")
	for i in 60:
		guard._update_behavior(1.0/60)
		stage._scan_drops(1.0/60)
	check(guard.mode == guard.Mode.PATROL and guard.global_position.x > point.x+45 and is_equal_approx(guard.global_position.y,point.y),"no detour")
	encounter.hunt_routes = tours
	for unit in encounter.units.slice(2): unit.down_left = 0.0
	guard.cargo.append(stage.Loot.master_key())
	check_confiscation()
	var ground_key = stage.get_node("GroundItems").get_children().filter(func(g): return g.item == card)[0]
	# Custody redeploys the patrol to its normal post.
	guard.assign_circuit(route,0)
	guard.global_position = point
	guard._distance = guard._route.get_closest_offset(guard.position - guard._start)
	guard.rotation = PI
	other.rotation = 0
	ground_key.global_position = point + Vector2(40,0)
	other.global_position = point + Vector2(120,0)
	stage._scan_drops(0.25)
	check(guard.mode == guard.Mode.PATROL and ground_key.item == card,"confiscated card waits on ground")
	var snapshot = stage.RunState.capture(stage)
	check(slots._can_restore(snapshot),"valid cargo save")
	var broken = snapshot.duplicate(true)
	broken.shift.units[0].cargo.append(broken.shift.units[0].cargo[0])
	check(not slots._can_restore(broken),"reject duplicate cargo")
	# Simulate a save made while the guard was heading for the confiscated card.
	snapshot.shift.units[0].mode = 5
	snapshot.shift.units[0].pickup = snapshot.items.ground.filter(func(row):return row[1] == ground_key.global_position)[0][0]
	check(slots.load_run(self,bytes_to_var(var_to_bytes(snapshot))),"start reload")
	await scene_changed
	await physics_frame
	bind_stage()
	guard = encounter.units[0]
	check(guard.cargo.size() == 3 and guard.cargo[1].opens_lock(&"restraint") and not guard.cargo[1].reusable,"restore master key and other cargo")
	check(guard.mode in [guard.Mode.RETURN,guard.Mode.PATROL],"legacy pickup cancelled on reload")
	tours = encounter.hunt_routes
	encounter.hunt_routes = encounter.Routes.new()
	for i in 260:
		guard._update_behavior(1.0/60)
		stage._scan_drops(1.0/60)
		if guard.cargo.size() == 4: break
	check(guard.mode == guard.Mode.PATROL and guard.cargo.size() == 4 and guard.cargo.back().key_for == stage.exit_gate.access_code,"collect card on patrol after reload")
	encounter.hunt_routes = tours
	check_ownership()
	var cargo = guard.cargo.duplicate()
	var before = stage.get_node("GroundItems").get_child_count()
	guard.take_hit(guard.health,false)
	var nodes = stage.get_node("GroundItems").get_children().slice(before)
	check(nodes.size() == cargo.size()+2 and guard.cargo.is_empty(),"drop cargo, key and shard")
	for item in cargo:
		check(nodes.any(func(n):return n.item == item),"return exact object")
	check(nodes[-2].item.opens_lock(&"restraint") and not nodes[-2].item.is_room_key(),"no new door keys")
	check(nodes.back().item.is_shard and nodes.back().item.quantity == 1,"separate shard drop")
	for node in nodes:
		for frame in 100:
			if node.settled: break
			node._physics_process(1.0/60)
		check(node.settled and node.patrol_delay > 0.0,"loot landing and pickup window")
	check_ownership()
	stage.reset_after_custody()
	check_ownership()

func check_pickup_resume() -> void:
	var guard = encounter.units[0]
	var corner: Vector2 = stage.get_node("Floor").active_plan.junction
	var point: Vector2 = stage.MapFloor.world(corner.x-94,corner.y)
	guard.global_position = point
	var ground = place(stage.Loot.master_key(),point + Vector2(24,0))
	var second = place(stage.Loot.restraint_key(),point + Vector2(25,0))
	stage._scan_drops(0.25)
	stage._scan_drops(0.8)
	check(guard.pickup_target == ground and second.item != null and ground.item != null,"one pickup per guard")
	second.finish_remote_pickup()
	var snapshot = stage.RunState.capture(stage)
	check(slots._can_restore(snapshot),"save active pickup")
	var bad = snapshot.duplicate(true)
	bad.shift.units[0].collecting.elapsed = 2.0
	check(not slots._can_restore(bad),"reject expired pickup")
	bad = snapshot.duplicate(true)
	bad.shift.units[1].collecting = bad.shift.units[0].collecting
	check(not slots._can_restore(bad),"reject simultaneous claim")
	check(slots.load_run(self,bytes_to_var(var_to_bytes(snapshot))),"reload during pickup")
	await scene_changed
	await physics_frame
	bind_stage()
	guard = encounter.units[0]
	check(guard.collecting() and absf(guard.pickup_elapsed-0.8)<0.05,"resume pickup progress")
	if not guard.collecting(): return
	ground = guard.pickup_target
	var item = ground.item
	var p = stage.player
	for slot in p.body._worn.keys(): p.body._remove_binding(slot)
	p.apply_fitted_posture(p.Posture.SUPINE,ground.global_position)
	p.inventory.select(p.Inventory.Slot.LEFT_HAND)
	check(stage.try_interact(ground,&"interact"),"interact during pickup")
	stage._scan_drops(2.0)
	check(p.inventory._contents.has(item) and not guard.cargo.has(item) and not guard.collecting(),"player wins after reload")
	check_ownership()

func check_private_pockets() -> void:
	var p = stage.player
	p.magic_proficiency = 5
	var bag = p.inventory
	var papers = grab(func(it): return it.document_id != &"")
	if not papers: papers = stage.Loot.document(0)
	bag._merge_stack(papers,stage.Loot.document(0))
	var card = grab(func(it): return it.key_for == stage.exit_gate.access_code)
	bag.pockets[0] = papers
	bag.pockets[1] = card
	stage.reset_after_custody()
	encounter._record_custody()
	var inspector = encounter.units.filter(func(unit): return unit.kind == unit.Kind.BOX).front()
	encounter._visitor = inspector
	encounter.change_alert(15 - encounter.alert.value)
	var cargo = inspector.cargo.duplicate()
	# First clean inspection removes 5 alert, consecutive clean inspections remove 8.
	for expected in [10, 2]:
		encounter._inspection_result()
		check(encounter.alert.value == expected and encounter._passed_last_check, "pocket-only inspection passes")
		check(bag.pockets[0] == papers and papers.quantity == 2 and bag.pockets[1] == card,"both pockets survive repeated inspections")
		check(inspector.cargo == cargo,"inspector never takes pocket items")
	var exposed = stage.Loot.master_key()
	var hand = bag.Slot.RIGHT_HAND
	bag._contents[hand] = exposed
	var nearby = stage.Loot.master_key()
	var ground = place(nearby,p.global_position)
	encounter._inspection_result()
	check(encounter.alert.value == 4 and not encounter._passed_last_check,"exposed items trigger one penalty and reset the streak")
	check(not bag.item_at(hand) and not ground.item and inspector.cargo.has(exposed) and inspector.cargo.has(nearby),"held and nearby items still seized")
	check(bag.pockets[0] == papers and papers.quantity == 2 and bag.pockets[1] == card,"mixed inspection leaves both pockets intact")
	encounter._visitor = null
	check_ownership()

func run() -> void:
	slots = load("res://factory/save_slots.gd")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	check_ownership()
	check_keys()
	await check_patrol()
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	check_private_pockets()
	var survey = stage.perception
	var drops := []
	for i in survey.SHARD_SWEEP + 8:
		drops.append(place(stage.Catalog.shard(2), stage.player.global_position))
	await process_frame
	await process_frame
	var keep = drops[0].item
	var gone = drops[1].item
	var carried = drops[2].item
	var stacked = drops[3].item
	encounter.units[0].cargo.append(carried)
	var bag = stage.player.inventory
	bag.thighs[0] = drops[4].item
	bag._merge_stack(bag.thighs[0],stacked)
	check(survey.indices.has(gone), "shards visible before collection")
	var before: int = survey.findings.size()
	for i in range(1,drops.size()): drops[i].queue_free()
	for i in 3: await process_frame
	check(survey.indices.has(keep) and not survey.indices.has(gone) and not survey.known.has(gone), "discard stale shard observations only")
	check(survey.indices.has(carried) and survey.indices.has(stacked), "retain cargo and inventory stack observations")
	var fresh = stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(fresh)
	fresh.global_position = stage.player.global_position
	fresh.stock(stage.Catalog.shard(2),stage.player.support_height_at)
	stage._register_ground(fresh)
	check(fresh.item.is_shard,"ground templates preserve shard identity")
	for i in 2: await process_frame
	check(survey.indices.has(fresh.item) and survey.findings.size()==before, "reuse shard observation slots")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	bind_stage()
	await check_pickup_resume()
	unload_current_scene()
	if ResourceLoader.exists(slots.DEBUG_MAP):
		change_scene_to_file(slots.DEBUG_MAP)
		await scene_changed
		await physics_frame
		bind_stage()
		check_ownership()
		unload_current_scene()
	await create_timer(1.0).timeout
	print("PATROL_LOOT ",checks," checks ",failures," failures")
	quit(int(failures > 0))
