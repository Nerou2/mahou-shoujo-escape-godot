extends "res://tools/verify_touch.gd"

const Playfield := preload("res://factory/playfield.gd")
const Turret := preload("res://factory/restraint_turret.gd")
const Alert := preload("res://factory/alert_rules.gd")

func _payloads() -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1865
	for band in [[0,19,95,5,0],[20,39,80,20,0],[40,69,35,55,10],[70,89,10,45,45],[90,99,0,25,75],[100,100,0,10,90]]:
		for edge in [band[0],band[1]]:
			rules.value = edge
			var counts := [0,0,0]
			for roll in 100: counts[rules.turret_grade(roll)-2] += 1
			check(counts==band.slice(2),"turret: grade distribution at %d" % edge)
	for family in [Alert.Binding.Family.LEATHER, Alert.Binding.Family.ROPE]:
		for level in [0,20,40,70,90,100]:
			var body := Alert.Body.new()
			body.primary_family = family
			root.add_child(body)
			rules.value = level
			for i in 32:
				var grade := rules.turret_grade(rng.randi_range(0,99))
				var slot := rules.add_random(body, rng, false, false, grade)
				if not slot: break
				var item := body.binding_at(slot)
				if Alert.Binding.supports_advanced_belt(item.kind) or item.kind == Alert.Binding.Kind.UPPER_ROPE:
					check(item.level==grade,"turret: grade %d applied to %s at %d" % [grade, slot, level])
				check(slot not in [&"palm",&"fingers",&"sole",&"toes"] and body.is_worn(slot), "turret payload: legal slot")
			check(body.is_worn(&"ankle") and body.is_worn(&"mouth"), "turret payload: ankles and head")
			check(body.is_worn(&"eyes") == (level >= 40), "turret payload: alert threshold")
			check(not rules.add_random(body, rng, false, false, 4), "turret payload: no fallback to excluded slots")
			body.free()

func _frame(gun: Turret, at: Vector2) -> void:
	var transform := root.canvas_transform
	transform.origin += at - transform * gun.global_position
	root.canvas_transform = transform

func _independent_range(stage, e, live: int, heading: Vector2) -> void:
	var gun: Turret = e.turrets[live]
	var field := Playfield.rect(root.get_visible_rect().size)
	var outside := Vector2(field.end.x + 1, field.get_center().y)
	var previous := root.canvas_transform
	_frame(gun, outside)
	stage.player.global_position = gun.global_position + heading * 144.3
	gun._physics_process(0.6)
	check(gun.has_line_to(stage.player.global_position) and not gun.sees_actor() and gun.spotted_for == 0, "turret: outside radius at 40")
	e.change_alert(1)
	gun._physics_process(0.6)
	check(not gun.visible and gun.warning_left > 0 and is_equal_approx(gun.view_distance,144.6), "turret: offscreen target enters range at 41")
	e.change_alert(-1)
	gun._physics_process(0.6)
	check(not gun.is_locked() and gun.stock == 6, "turret: shrinking radius drops lock before firing")
	e.change_alert(69 - e.alert.value)
	gun._physics_process(0.6)
	check(not gun.visible and gun.warning_left == gun.WARNING, "turret: hidden mount warns before firing")
	_frame(gun, Vector2(field.get_center().x, Playfield.HEADER - 1))
	gun._physics_process(0.6)
	check(gun.firing and gun.stock == 5 and gun.rounds.size() == 1, "turret: header cannot cancel a shot")
	_frame(gun, outside)
	gun._physics_process(0.01)
	check(gun.firing and gun.rounds.size() == 1 and gun.rounds[0].travel > 0, "turret: leaving view keeps the burst active")
	e.change_alert(-1)
	check(gun.rounds.size() == 1 and is_equal_approx(gun.rounds[0].reach,161.4) and is_equal_approx(gun.view_distance,160.8), "turret: launched shot retains its range")
	stage.player.invisible_left = 1.0
	gun._physics_process(0.6)
	stage.player.invisible_left = 0.0
	check(not gun.firing and gun.rounds.is_empty() and gun.spotted_for == 0, "turret: invisibility still cancels offscreen fire")
	gun.stock = gun.stock_limit
	e.change_alert(2)
	check(gun.stock == 8 and gun.view_distance == 162, "turret: magazine scales at 70 while range stays linear")
	gun._physics_process(0.6)
	gun._physics_process(0.6)
	check(not gun.visible and gun.firing and gun.rounds.size() == 1, "turret: offscreen fire at 70")
	stage.player.invisible_left = 1.0
	gun._physics_process(0.6)
	stage.player.invisible_left = 0.0
	gun.stock = gun.stock_limit
	root.canvas_transform = previous

func _shoot(stage, e, live: int, heading: Vector2) -> void:
	var gun: Turret = e.turrets[0]
	var p = stage.player
	var door = e._doors_by_room["监控室"][0]
	var side: float = e._inside_side(door)
	var near_door: Vector2 = door.to_global(Vector2(-4, -12 * side))
	var inside: Vector2 = door.to_global(Vector2(-4, 19 * side))
	var start := gun.global_position
	for key in p.body._worn.keys(): p.body._remove_binding(key)
	p.global_position = inside
	p.spend_stamina(p.stamina_limit*2.)
	check(p.exhausted and not e._recovering,"turret: voluntary exhaustion outside combat")
	_frame(gun, Playfield.rect(root.get_visible_rect().size).get_center())
	gun._physics_process(1.0)
	check(gun.spotted_for == 0 and not gun.has_line_to(inside), "turret: closed door blocks acquisition")
	door.slide = door.TRAVEL
	door._update_panel()
	gun._physics_process(0.9)
	check(gun.warning_left > 0 and gun.stock == 4, "turret: warning before firing even at zero stamina")
	p.stamina = p.stamina_limit
	p.invisible_left = 1.0
	gun._physics_process(0.6)
	check(gun.warning_left == 0 and gun.stock == 4, "turret: invisibility interrupts lock")
	p.invisible_left = 0.0
	gun._physics_process(0.9)
	gun._physics_process(0.6)
	door.slide = 0.0
	door._update_panel()
	gun._physics_process(0.5)
	check(p.body._worn.is_empty() and gun.rounds.is_empty() and not gun.firing and gun.stock == 3, "turret: closing door intercepts fired round")
	p.global_position = near_door
	e._place_decoy()
	p.global_position = near_door + Vector2.RIGHT * (23 if door.to_local(start).x <= -4 else -23)
	gun._physics_process(1.0)
	check(gun.sees_actor() and gun.pursuing_decoy and gun.last_seen.is_equal_approx(near_door), "turret: nearer decoy priority")
	gun._physics_process(0.6)
	check(gun.stock == 2 and gun.firing, "turret: decoy costs one round")
	gun._physics_process(0.15)
	check(gun.rounds.is_empty() and p.body._worn.is_empty(), "turret: projection intercepts shot")
	p.global_position = door.to_global(Vector2(19, -12 * side))
	e.decoy.global_position = p.global_position + start.direction_to(p.global_position) * 1.5
	gun._physics_process(0.45)
	check(gun._sees(e.decoy.global_position), "turret: farther decoy still in sight")
	check(not gun.pursuing_decoy and gun.last_seen.is_equal_approx(p.global_position), "turret: nearer player wins")
	e._dismiss_decoy()
	check(not gun.firing and gun.stock == 2 and gun.warning_left > 0, "turret: new target requires fresh lock")
	gun._physics_process(0.6)
	check(gun.firing and gun.stock == 1 and gun.rounds.size() == 1, "turret: first shot starts burst")
	var launch: Vector2 = gun.rounds[0].dir
	p.global_position = near_door
	gun._physics_process(1.0/60.0)
	check(is_equal_approx(gun.rounds[0].travel, 320.0 / 60.0), "turret: projectile speed")
	check(gun.rounds[0].dir == launch and gun._direction() != launch, "turret: fired round independent of barrel")
	var turn := absf(launch.angle_to(gun._direction()))
	check(turn > 0.0 and turn < absf(launch.angle_to(start.direction_to(near_door))), "turret: smooth turn without snapping")
	for i in 25: gun._physics_process(1.0/60.0)
	check(gun.stock == 1 and gun.firing and gun.warning_left == 0, "turret: stays locked between rounds")
	gun._physics_process(1.0/60.0)
	check(gun.stock == 0 and gun.rounds.size() == 1 and gun.rounds[0].dir.dot(start.direction_to(near_door)) > 0.99, "turret: follow-up after 27 frames on new heading")
	p.global_position = door.to_global(Vector2(19, -12 * side))
	gun._physics_process(0.5)
	check(not gun.firing and gun.reload_left > 7 and p.body._worn.is_empty(), "turret: fixed direction miss empties magazine")
	gun._physics_process(7.4)
	check(gun.stock == 0 and gun.spotted_for == 0, "turret: cannot fire during reload")
	gun._physics_process(0.11)
	check(gun.stock == 4 and gun.spotted_for > 0, "turret: refill then reacquire")
	gun._physics_process(0.9)
	gun._physics_process(0.6)
	gun._physics_process(0.3)
	check(gun.stock == 3 and not p.body._worn.is_empty(), "turret: direct hit adds equipment at full stamina")
	gun.push_back(Vector2(20,30))
	gun._physics_process(1.5)
	stage._resolve_capsule(start)
	check(gun.warning_left == 0 and gun.down_left > 0 and gun.position == start, "turret: stun cancels warning, no push")
	stage._burst(start)
	check(gun.health == Turret.HEALTH - 12, "turret: area damage")
	var bolt := State.Bolt.new()
	stage.add_child(bolt)
	bolt.damage = 6
	bolt.direction = p.global_position.direction_to(start)
	bolt.launch(p, stage.get_node("Sight"), start)
	check(bolt._hit_patrol, "turret: player bolt hits recessed mount")
	check(gun.health == 5 and gun.collision_layer != 0, "turret: survives 18 cumulative damage")
	gun.take_hit(5,false)
	check(gun.health == 0 and gun.collision_layer == 0 and e.alert.value == 4, "turret: permanent shutdown")
	for row in [[20,5,132],[40,6,144],[70,8,162],[90,9,174],[100,10,180]]:
		if row[0] == 70: _independent_range(stage, e, live, heading)
		e.change_alert(row[0]-e.alert.value)
		check(gun.health == 0 and e.turrets[live].stock == row[1] and e.turrets[live].view_distance == row[2], "turret: scale live stations only")

func _check_redraw(stage, gun: Turret, heading: Vector2) -> void:
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	_frame(gun, Playfield.rect(root.get_visible_rect().size).get_center())
	stage.player.global_position = gun.global_position + heading * 32
	stage.player.invisible_left = 1.0
	gun._physics_process(0.01)
	await process_frame
	var draws := [0]
	gun.draw.connect(func(): draws[0] += 1)
	gun._physics_process(0.01)
	await process_frame
	check(gun.visible and draws[0] == 0, "turret: idle mount reuses drawing")
	stage.player.invisible_left = 0.0
	gun._physics_process(0.01)
	await process_frame
	check(gun.spotted_for > 0 and draws[0] == 1, "turret: tracking redraws immediately")
	stage.player.invisible_left = 1.0
	gun._physics_process(0.01)
	await process_frame
	check(gun.spotted_for == 0 and draws[0] == 2, "turret: lost target clears tracking arc")

func run() -> void:
	_payloads()
	seed(197)
	Alert.initial = 0
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	# The physics server registers the new mount colliders on the first step.
	await physics_frame
	await physics_frame
	var stage = current_scene
	var e = stage.get_node("PatrolEncounter")
	var positions := PackedVector2Array()
	for gun in e.turrets:
		positions.append(gun.global_position)
		check(gun.has_line_to(gun.position) and e._floor_plan.location_at(gun.position) == "环廊", "turret: clear random placement")
	check(e.mount_indices.size() == 4 and positions.size() == 4, "turret: new layout")
	var fresh := State.capture(stage)
	var spare: Vector2 = e._mount_sites[4]
	stage.player.global_position = spare
	e.deploy_iron_turret(e._mount_sites[9])
	var first: Turret = e.iron_mounts.front()
	check(first.health==12 and first.max_health==12 and e.turrets[0].health==23, "only Iron mounts have half health rounded up")
	check(first.stock == 4 and first.view_distance == 120 and first in e.enemies, "counter uses current alert")
	for level in [1,19,20,39,40,20,40,69,70,89,90,99,100]:
		e.change_alert(level - e.alert.value)
		var reach: float = 120.0 + 0.6 * level
		check(is_equal_approx(first.attack_radius, reach) and is_equal_approx(e.turrets[0].attack_radius, reach), "turret: fixed and deployed range at %d" % level)
		check(is_equal_approx(first._sector[0].length(), reach), "turret: sector follows current range at %d" % level)
		var expected := mini(6, 4 + Alert.tier_for(level))
		if level == 20 and positions.size() == 6: expected = 6
		check(e.turrets.size() == expected+1 and e.turrets.back() == first, "turret: reinforcement threshold %d" % level)
		while positions.size() < expected:
			var point: Vector2 = e.turrets[positions.size()].global_position
			check(point.distance_to(spare) > Turret.MAX_RANGE, "turret: no deployment on player")
			positions.append(point)
	check(first.stock == 10 and first.view_distance == 180, "counter follows alert increases")
	for index in [8,7,6]: e.deploy_iron_turret(e._mount_sites[index])
	check(first.is_queued_for_deletion() and first not in e.enemies and first.collision_layer == 0, "replace oldest live turret")
	check(e.iron_mounts.size() == 3 and e.turrets.size() == 9, "three counters independent of six fixed mounts")
	var survivor: Turret = e.iron_mounts[0]
	e.iron_mounts[1].take_hit(11, false)
	check(e.iron_mounts[1].health==1, "counter survives eleven damage")
	e.iron_mounts[1].take_hit(1, false)
	check(e.iron_mounts[1].health==0, "counter falls at twelve damage")
	e.deploy_iron_turret(e._mount_sites[9])
	check(e.iron_mounts[0] == survivor and e.iron_mounts[1].global_position == e._mount_sites[6], "a wreck frees a place before oldest live mount")
	survivor.take_hit(4,false)
	for mount in e.iron_mounts: positions.append(mount.global_position)
	var reinforced := State.capture(stage)
	reinforced.shift.turrets[-1].health = Turret.HEALTH
	check(State.Slots._can_restore(reinforced), "deployed turrets save")
	var broken_sites := reinforced.duplicate(true)
	broken_sites.shift.iron_sites[1] = Vector2.INF
	check(not State.Slots._can_restore(broken_sites), "reject nonfinite deployment")
	broken_sites = reinforced.duplicate(true)
	broken_sites.shift.iron_sites.append(spare)
	broken_sites.shift.turrets.append(reinforced.shift.turrets.back())
	check(not State.Slots._can_restore(broken_sites), "reject fourth deployment")
	var invalid := reinforced.duplicate(true)
	invalid.shift.mount_indices[5] = invalid.shift.mount_indices[0]
	check(not State.Slots._can_restore(invalid), "turret: duplicate mount rejected")
	invalid.shift.mount_indices[5] = Turret.SITE_COUNT
	check(not State.Slots._can_restore(invalid), "turret: unknown mount rejected")
	if not State.Slots.load_run(self, reinforced):
		check(false,"turret: randomized save rejected")
		quit(1)
		return
	await scene_changed
	await physics_frame
	e = current_scene.get_node("PatrolEncounter")
	check(e.mount_indices.size() == 6 and PackedVector2Array(e.turrets.map(func(gun): return gun.global_position)) == positions, "turret: same mounts in same order on reload")
	check(e.iron_mounts.size()==3 and e.iron_mounts[0].health==8 and e.iron_mounts[0].max_health==12, "counter damage restored")
	check(e.iron_mounts.back().health==12 and e.turrets[0].max_health==23, "deployment clamped without touching fixed guns")
	e.deploy_iron_turret(spare)
	check(e.iron_mounts.size()==3 and e.iron_mounts[0].global_position==positions[7] and e.iron_mounts.back().global_position==spare, "counter age order survives reload")
	if not State.Slots.load_run(self, fresh):
		check(false,"turret: initial save rejected")
		quit(1)
		return
	await scene_changed
	await physics_frame
	await physics_frame
	stage = current_scene
	e = stage.get_node("PatrolEncounter")
	check(e.turrets.size() == 4 and e.enemies.size() == e.units.size()+4, "turret: mounts join the enemies")
	for gun in e.turrets:
		check(gun not in e.units and e._floor_plan.location_at(gun.position) == "环廊" and gun.has_line_to(gun.position), "turret: clear corridor, separate from dispatch")
		check(stage.describe_fixture(gun)[2] == Turret.Art, "turret: inspection art")
	# Pick a mount on a long aisle, with room for a second target on the other side.
	var live := 0
	var heading := Vector2.ZERO
	var away := Vector2.ZERO
	for index in [1,2,3]:
		for step in 72:
			var ray := Vector2.from_angle(deg_to_rad(step*5))
			if live or not e.turrets[index].has_line_to(e.turrets[index].position + ray * 155): continue
			for turn in [120,-120]:
				if live or not e.turrets[index].has_line_to(e.turrets[index].position + ray.rotated(deg_to_rad(turn)) * 32): continue
				live = index
				heading = ray
				away = ray.rotated(deg_to_rad(turn))
	check(live > 0, "turret: clear long-range fixture")
	var other := 3 if live == 2 else 2
	# The door drill needs a gun facing the monitoring room door.
	var entrance = e._doors_by_room["监控室"][0]
	e.turrets[0].global_position = entrance.to_global(Vector2(19, -42 * e._inside_side(entrance)))
	await physics_frame
	await physics_frame
	_shoot(stage,e,live,heading)
	var mount: Turret = e.turrets[live]
	stage.player.global_position = mount.position + heading * 32
	mount.stock = 2
	mount._physics_process(0.65)
	mount._physics_process(0.6)
	var burst := State.capture(stage)
	check(State.Slots._can_restore(burst) and burst.shift.turrets[live].firing, "turret: save active burst")
	stage.player.global_position = mount.position + away * 32
	mount._physics_process(0.45)
	check(mount.rounds.size() == 2 and is_equal_approx(mount.rounds[0].travel, 144.0) and mount.rounds[1].travel == 0.0 and mount.reload_left == 6, "turret: overlapping shots and reload")
	check(mount.rounds.size() == 2 and mount.rounds[0].dir.dot(mount.rounds[1].dir) < 0.0, "turret: independent projectile headings")
	var target: Turret = e.turrets[other]
	var bolt := State.Bolt.new()
	stage.add_child(bolt)
	bolt.target = target
	bolt.direction = stage.player.global_position.direction_to(target.global_position)
	bolt.launch(stage.player, stage.get_node("Sight"), stage.player.global_position + bolt.direction)
	var snap := State.capture(stage)
	check(State.Slots._can_restore(snap), "turret: valid mid-flight save")
	var broken := snap.duplicate(true)
	broken.shift.turrets[live].stock = 1
	check(not State.Slots._can_restore(broken), "turret: reject loaded and reloading")
	broken = snap.duplicate(true)
	broken.shift.turrets[live].rounds[0].dir = Vector2.ZERO
	check(not State.Slots._can_restore(broken), "turret: reject invalid direction")
	var grades := []
	for shot in snap.shift.turrets[live].rounds:
		check(shot.grade in [3,4],"turret: high alert shot grade at launch")
		grades.append(shot.grade)
	broken = snap.duplicate(true)
	broken.shift.turrets[live].rounds[0].grade = 5
	check(not State.Slots._can_restore(broken), "turret: invalid grade")
	broken.shift.turrets[live].rounds[0].erase("grade")
	check(State.Slots._can_restore(broken), "turret: pre-grade round")
	var old := burst.duplicate(true)
	for row in old.shift.turrets:
		row.travel = -1.0 if row.rounds.is_empty() else row.rounds[0].travel
		row.reach = 0.0 if row.rounds.is_empty() else row.rounds[0].reach
		row.erase("firing")
		row.erase("rounds")
	check(State.Slots._can_restore(old), "turret: single-round legacy snapshot")
	if State.Slots.load_run(self, bytes_to_var(var_to_bytes(snap))):
		await scene_changed
		await physics_frame
		e = current_scene.get_node("PatrolEncounter")
		mount = e.turrets[live]
		check(mount.rounds.map(func(shot):return shot.grade)==grades,"turret: preserve shot grades across load")
		var bolts := current_scene.get_children().filter(func(node):return node is State.Bolt)
		check(bolts.size() == 1 and bolts[0].target == e.turrets[other], "turret: restored homing target")
		check(e.turrets[0].health == 0 and mount.stock == 0 and mount.reload_left > 5.8 and mount.rounds.size() == 2, "turret: restore destruction, flight and reload")
	else: check(false, "turret: load failed")
	if State.Slots.load_run(self, burst):
		await scene_changed
		await physics_frame
		mount = current_scene.get_node("PatrolEncounter").turrets[live]
		check(mount.firing and mount.warning_left == 0.0 and mount.stock == 1, "turret: loaded burst keeps lock")
		for i in 27: mount._physics_process(1.0/60.0)
		check(mount.stock == 0 and mount.reload_left > 0.0, "turret: loaded burst continues immediately")
	else: check(false, "turret: burst load failed")
	if State.Slots.load_run(self, old):
		await scene_changed
		await physics_frame
		mount = current_scene.get_node("PatrolEncounter").turrets[live]
		check(mount.rounds.size() == 1 and mount.rounds[0].dir.is_equal_approx(heading), "turret: migrate single projectile")
	else: check(false, "turret: old projectile load failed")
	if State.Slots.load_run(self, fresh):
		await scene_changed
		await physics_frame
		await _check_redraw(current_scene, current_scene.get_node("PatrolEncounter").turrets[live], heading)
	else: check(false, "turret: initial save rejected again")
	# Let the mixer release the current voice after the last restored scene exits.
	unload_current_scene()
	await create_timer(0.2).timeout
	print("TURRET %d checks %d errors" % [checks, errors])
	quit(int(errors > 0))
