extends "res://tools/verify_miracle.gd"

func check_breach_reach() -> void:
	# This seed puts a parallel corridor across the archive's far wall.
	set_meta(&"opening_seed",214)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var e = current_scene.get_node("PatrolEncounter")
	var door = e._doors_by_room[e.Rooms.ARCHIVE][0]
	e.destroyed = 5
	e._check_iron()
	var b = e.iron_unit
	b.global_position = current_scene.get_node("Patrols/HallDrone").global_position
	b.begin_chase(false)
	b.last_seen = door.to_global(Vector2(-3,-55))
	var waypoint: Vector2 = e.door_waypoint(b,b.last_seen)
	check(waypoint.is_equal_approx(door.to_global(Vector2(-3,e.DOOR_STANDOFF))) and b.act==b.Act.FREE and door.is_closed(),"iron approaches from the parallel hall without opening or breaching")
	b.global_position = door.to_global(Vector2(-3,-16))
	b.force_update_transform()
	e._open_passage(door,b)
	check(b.act==b.Act.BREACH,"iron can start a breach at the threshold")
	b._update_behavior(2.0)
	# Knock the chassis sideways while keeping it inside the old 85-unit reach.
	var shove: Vector2 = door.to_global(Vector2(3,0)) - door.global_position
	for i in 18: b.push_back(shove)
	var side: Vector2 = door.to_local(b.global_position)
	check(side.x>48 and side.length()<85 and e.grid_for(b).can_stand(b.global_position),"knockback reaches the sheltered side of the jamb")
	b._update_behavior(2.1)
	check(b.act==b.Act.FREE and b.panel==null and not door.breached and door.is_closed(),"a wall interrupts an ongoing breach before impact")
	b.breach(door)
	check(b.act==b.Act.FREE and b.panel==null,"iron cannot restart a breach through a side wall")
	b.aim = b.global_position.direction_to(door.global_position)
	b.act = b.Act.CHARGE
	b.left = 0.4
	b._advance_charge(0.32)
	check(b.down_left>0 and not door.breached and door.is_closed(),"a charge aimed at the same door hits the wall first")
	check(b.down_left==2.0 and b.down_duration==2.0 and b.is_stunned(),"iron: wall impact stuns for two seconds")
	check(b.dazzle_rank==0 and b.dazzle_left==0,"iron: wall stun grants no dazzle resistance")
	b._physics_process(1.875)
	check(b.is_stunned(),"iron: wall stun persists just before recovery")
	b._physics_process(0.125)
	check(b.down_left==0 and not b.is_stunned(),"iron: wall stun ends at two seconds")

func run() -> void:
	Progress.storage_path = "user://iron-doors-%d.cfg" % OS.get_process_id()
	seed(42)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var s = current_scene
	var e = s.get_node("PatrolEncounter")
	var p = e.actor
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	e.destroyed = 5
	e._check_iron()
	var b = e.iron_unit
	var door = e._doors_by_room["暂存间"][0]
	var corner: Vector2 = door.to_global(Vector2(30,18))
	var exit: Vector2 = door.to_global(Vector2(-3,18))
	p.apply_fitted_posture(p.Posture.STANDING,corner)
	p.force_update_transform()
	b.global_position = door.to_global(Vector2(-3,-31))
	b.force_update_transform()
	b.begin_chase(false)
	b.last_seen = corner
	var blast: Vector2 = door.to_global(Vector2(-3,14))
	s._burst(blast)
	check(b.health==b.MAX_HP,"closed swinging door blocks burst")
	check(not p.test_move(p.global_transform,exit-corner),"corner reachable before breach")
	check(door.has_lock and not e._open_passage(door,b) and b.act==b.Act.BREACH,"iron breaches locked swinging door")
	b._update_behavior(4.1)
	check(door.breached and door.opened and not door.has_handle,"no handle left after breach")
	check(s.describe_fixture(door).back().height==0,"no handle height for destroyed doors")
	check(not p.test_move(p.global_transform,exit-corner),"no leaf trapping player against wall")
	check(s.get_node("RoomSight").clear_between(corner,exit),"no invisible cover after breach")
	check(b.health==b.MAX_HP and not p.miracle_time,"breach alone does not defeat iron or grant a transformation")
	s._burst(blast)
	check(b.health==b.MAX_HP-12,"same burst hits through breached doorway")
	b.attack_wait = 10.0
	for frame in 180:
		b._update_behavior(1.0/60)
		if door.to_local(b.global_position).y > 10: break
	check(door.to_local(b.global_position).y > 10,"iron crosses the broken doorway")
	await reload_stage()
	s = current_scene
	p = s.player
	e = s.get_node("PatrolEncounter")
	b = e.iron_unit
	door = e._doors_by_room["暂存间"][0]
	check(door.breached and not door.has_handle and not door._leaf.collision_layer,"broken swing restored without collision")
	b.take_hit(b.health-1,false)
	b.grab()
	var ui = b.controls
	ui.button.pressed.emit()
	var grip: float = b.hp
	var stamina: float = p.stamina
	if ui.game:
		var key := &"move_west" if ui.game.active_side==0 else &"move_east"
		Input.action_press(key)
		for frame in 480:
			ui.advance(1.0/60)
			if b.hp<grip or not ui.game: break
		Input.action_release(key)
	check(ui.game and is_equal_approx(ui.game.hold_factor,p.attribute_time_factor(p.current_strength)),"iron grip keeps the full target hold time")
	check(b.hp<grip and p.stamina<stamina and b.health==1,"struggle spends stamina and damages only the grip")
	b.grip_damage(b.hp)
	check(not p.capture_arm and b.fault>0 and b.down_left>0 and b.health==1,"escape leaves iron alive and vulnerable")
	check(not p.miracle_time and not b.bonus_claimed,"escape cannot grant defeat rewards")
	b.take_hit(b.health,false)
	check(p.miracle_time>0 and b.health==0,"first defeat grants transformation")
	check(not p.test_move(p.global_transform,exit-p.global_position),"can leave corner after transformation")
	check(s._blink_to(exit) and e.iron_unit==b and b.health==0,"blink preserves defeated iron")
	p.apply_fitted_posture(p.Posture.STANDING,door.to_global(Vector2(0,6)))
	p.force_update_transform()
	s.reset_after_custody()
	check(door.breached and door in s._pending_closures,"repair waits for player to clear threshold")
	p.apply_fitted_posture(p.Posture.STANDING,corner)
	p.force_update_transform()
	s._close_after_custody()
	check(not door.breached and door.has_handle and door.has_lock and door.is_closed(),"custody repairs and locks the door")
	check(door._leaf.collision_layer==door.collision_layer and not s.get_node("RoomSight").clear_between(exit,door.to_global(Vector2(-3,-18))),"repair restores collision and sight")
	await check_breach_reach()
	print("IRON DOORS ",checks," checks ",failures," failures")
	unload_current_scene()
	await process_frame
	quit(int(failures>0))
