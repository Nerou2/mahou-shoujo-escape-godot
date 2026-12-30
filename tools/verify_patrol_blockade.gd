extends "res://tools/verify_uncommon.gd"

const Move := preload("res://factory/patrol_move.gd")
const DT := 1.0/60.0
var actor
var encounter
var stool
var mouth: Vector2

func _wall(center: Vector2, size: Vector2) -> StaticBody2D:
	var wall := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	var panel := CollisionShape2D.new()
	panel.shape = shape
	wall.position = center
	wall.add_child(panel)
	current_scene.add_child(wall)
	return wall

func _arrange(unit, distance := 36.0, immediate := true) -> void:
	unit.disengage()
	unit.down_left = 0.0
	unit.special.cooldown = 0.0
	encounter.special_wait = 0.0
	actor.invisible_left = 0
	actor.global_position = mouth + Vector2.LEFT*30
	actor.force_update_transform()
	stool.relocate(mouth + Vector2.LEFT*4)
	unit.global_position = mouth + Vector2.RIGHT*distance
	unit.rotation = PI
	unit.force_update_transform()
	unit.begin_chase(false)
	if immediate: unit.special.cooldown = 0.0
	unit.sight_cooldown = 20
	unit.reported_sighting = true
	await physics_frame
	check(unit.sees_actor() and unit.blocking_stool(actor.global_position-unit.global_position)==stool,"blockade: sight above a stool blocking the hull")

func _drone_trial(drone) -> void:
	await _arrange(drone)
	var start: Vector2 = actor.global_position
	var seat_at: Vector2 = stool.global_position
	drone._physics_process(DT)
	check(drone.special.phase==Move.Phase.TOW_AIM and not actor.tow_source,"blockade: warn before pulling")
	check(Slots._can_restore(State.capture(current_scene)),"blockade: windup can be saved")
	actor.invisible_left = 1
	drone._physics_process(DT)
	check(drone.special.phase==Move.Phase.IDLE and not actor.tow_source,"blockade: invisibility cancels aim")
	await _arrange(drone)
	drone._physics_process(DT)
	stool.relocate(mouth+Vector2(12,22))
	await physics_frame
	drone._physics_process(DT)
	check(drone.special.phase==Move.Phase.RECOVER and not actor.tow_source,"blockade: removed obstruction cancels aim")
	await _arrange(drone)
	drone._physics_process(DT)
	drone._physics_process(Move.TOW_WINDUP)
	actor.global_position = mouth + Vector2(16,24)
	var escaped: Vector2 = actor.global_position
	drone._physics_process(.32)
	check(not actor.tow_source and actor.global_position==escaped,"blockade: no homing on a target that left the blocked lane")
	await _arrange(drone)
	drone._physics_process(DT)
	drone._physics_process(Move.TOW_WINDUP)
	check(drone.special.phase==Move.Phase.HOOK,"blockade: drone launches cable")
	drone._physics_process(.32)
	check(actor.tow_source==drone,"blockade: visible target in cable path")
	drone.stagger(.75)
	check(not actor.tow_source and actor.global_position==start and stool.global_position==seat_at,"blockade: stun releases intact target")
	await _arrange(drone,36.0,false)
	var dragged := false
	for i in 200:
		await physics_frame
		drone._physics_process(DT)
		if actor.tow_source and not dragged:
			dragged = true
			check(Slots._can_restore(State.capture(current_scene)),"blockade: drone tow can be saved")
		if dragged and not actor.tow_source: break
	check(dragged and not actor.tow_source and actor.global_position.x>mouth.x,"blockade: drag player out of the recess")
	check(stool.global_position.x>actor.global_position.x and not stool.overlaps_body(actor.marker),"blockade: dragged player pushes the seat without overlap")
	check(stool.global_position.x<drone.global_position.x,"blockade: drone reverses along the lane")
	check(drone.special.cooldown>0,"blockade: shared cooldown after a pull")
	await _arrange(drone)
	drone._physics_process(DT)
	drone._physics_process(Move.TOW_WINDUP)
	drone._physics_process(.32)
	check(actor.tow_source==drone,"blockade: latched before lane closes")
	var barrier := _wall(mouth+Vector2(10,0),Vector2(4,28))
	for i in 60:
		await physics_frame
		drone._physics_process(DT)
		if not actor.tow_source: break
	check(not actor.tow_source and actor.global_position.x<mouth.x and stool.global_position.x<=mouth.x+2.0,"blockade: new barrier arrests both player and stool")
	check(not stool.overlaps_body(actor.marker),"blockade: player remains clear of a pinned stool")
	barrier.free()

func _box_trial(box) -> void:
	await _arrange(box)
	var start: Vector2 = actor.global_position
	var seat_at: Vector2 = stool.global_position
	box._physics_process(DT)
	check(stool.global_position==seat_at and box.global_position.x<mouth.x+36,"blockade: box closes the gap before moving the stool")
	for i in 120:
		await physics_frame
		box._physics_process(DT)
		if stool.global_position!=seat_at: break
	check(stool.global_position.x>=mouth.x+stool.radius and absf(stool.global_position.y-mouth.y)>stool.radius+box.hull_radius,"blockade: box takes seat out then places it beside the open lane")
	check(actor.global_position==start and not actor.tow_source,"blockade: box moves seat only")
	box.special.cooldown=8
	for i in 160:
		await physics_frame
		box._physics_process(DT)
		if box.special.phase==Move.Phase.MELEE: break
	check(box.special.phase==Move.Phase.MELEE and box.global_position.x<mouth.x,"blockade: box resumes pursuit through cleared lane")
	await _arrange(box,11.0)
	for i in 60:
		await physics_frame
		box._physics_process(DT)
		if stool.global_position!=seat_at: break
	check(box.global_position.x>mouth.x+11.0 and absf(stool.global_position.y-mouth.y)>stool.radius+box.hull_radius,"blockade: a box touching the stool backs up to clear the opening")

func run() -> void:
	var prefix := "user://patrol_blockade_%d_" % OS.get_process_id()
	Progress.storage_path = prefix+"progress.cfg"
	Build.storage_path = prefix+"talents.cfg"
	seed(131)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	actor = current_scene.player
	encounter = current_scene.get_node("PatrolEncounter")
	stool = current_scene.stools[0]
	mouth = actor.global_position
	for slot in actor.body._worn.keys(): actor.body._remove_binding(slot)
	for enemy in encounter.enemies: enemy.set_physics_process(false)
	var drone = encounter._spawn(encounter.Patrol.Kind.DRONE)
	var box = encounter._spawn(encounter.Patrol.Kind.BOX)
	for unit in [box,drone]: unit.set_physics_process(false)
	# A low movable seat spans the only opening of this solid U-shaped recess.
	_wall(mouth+Vector2(-20,-14),Vector2(40,6))
	_wall(mouth+Vector2(-20,14),Vector2(40,6))
	_wall(mouth+Vector2(-43,0),Vector2(6,34))
	await physics_frame
	encounter.alert.value = 0
	await _drone_trial(drone)
	drone.global_position = mouth + Vector2(88,0)
	drone.force_update_transform()
	encounter.alert.value = 70
	await _box_trial(box)
	await _arrange(box)
	var seat_at: Vector2 = stool.global_position
	_wall(mouth+Vector2(10,0),Vector2(4,28))
	await physics_frame
	check(not box.blocking_stool(actor.global_position-box.global_position),"blockade: wall takes precedence over a stool behind it")
	box._physics_process(DT)
	check(stool.global_position==seat_at,"blockade: no reaching through a wall")
	await unload_fixture()
	print("PATROL BLOCKADE ",checks," checks ",errors," errors")
	quit(int(errors>0))
