extends SceneTree

const Stage := preload("res://factory.gd")
const State := Stage.RunState
const Patrol := preload("res://factory/patrol.gd")
const Actor := Stage.Actor
const Height := preload("res://items/item.gd").Height
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Table cover: " + label)

func position_unit(unit: Patrol, at: Vector2, goal: Vector2) -> void:
	unit.global_position = at
	unit.rotation = at.angle_to_point(goal)
	unit.force_update_transform()

func beam_hits(unit: Patrol, at: Vector2) -> bool:
	for piece in unit.field_of_view():
		if Geometry2D.is_point_in_polygon(at,piece): return true
	return false

func try_desk(stage, desk: StaticBody2D, drone: Patrol, box: Patrol) -> void:
	var p: Actor = stage.player
	var bounds: Rect2 = desk.survey_bounds()
	# The tool room stool sits in front of the left half of the workbench.
	var center := bounds.get_center() + (Vector2.RIGHT * 13.0 if desk is Stage.SceneFurnishing else Vector2.ZERO)
	var face := Vector2.UP if desk is Stage.SceneFurnishing else Vector2.DOWN
	var start := center + face * (bounds.size.y / 2 + 12.0)
	var side := center + face * (bounds.size.y / 2 + 28.0)
	var alpha := desk.modulate.a
	p.marker.global_rotation = 0
	for pose in [Actor.Posture.STANDING, Actor.Posture.CROUCHING, Actor.Posture.SITTING]:
		p.apply_fitted_posture(pose,start)
		p.perform_motion(center-start)
		check(not bounds.has_point(p.global_position) and not p.under_table(),"solid for posture %s" % pose)
	p.apply_fitted_posture(Actor.Posture.SUPINE,start)
	drone.flight_height = Height.HIGH
	position_unit(drone,side,start)
	check(drone.sees_actor(),"visible at approach")
	drone.begin_chase(false)
	check(drone.mode == Patrol.Mode.CHASE,"start chase")
	var observed := drone.last_seen
	drone.special.begin_melee(drone,0.01)
	p.perform_motion(center-start)
	p.marker.sync_table_visual()
	check(p.global_position.distance_to(center) < 0.1 and p.under_table(),"crawl through desk edge and panel")
	check(desk.modulate.a < alpha,"desk fades")
	check(p.marker.turn_center(p.posture,PI/2,false).is_finite(),"turn under desk")
	for pose in [Actor.Posture.STANDING,Actor.Posture.CROUCHING,Actor.Posture.SITTING]:
		check(p.marker.fit_center(pose,center,0,true) == Vector2.INF,"blocked rise %s" % pose)
	p.set_posture(Actor.Posture.SITTING)
	check(p.posture_target == -1 and p.posture == Actor.Posture.SUPINE,"no rise action")
	drone._physics_process(1.0/60.0)
	check(drone.mode == Patrol.Mode.SEARCH and drone.last_seen == observed,"retain only last sighting")
	check(drone.special.phase == drone.special.Phase.IDLE,"cancel attack")
	for h in [Height.MEDIUM,Height.HIGH]:
		drone.flight_height = h
		position_unit(drone,side,center)
		check(not drone.sees_actor() and not beam_hits(drone,center),"hidden from flight %s" % h)
		drone.begin_chase(false)
		check(drone.mode != Patrol.Mode.CHASE,"cannot reacquire under desk")
	drone.disengage()
	position_unit(drone,side+Vector2.RIGHT*60.0,center)
	position_unit(box,side,center)
	box.mode = Patrol.Mode.RETURN
	for tick in 120:
		if box.attack_radius >= box.global_position.distance_to(center): break
		box.move_toward_point(center,1./60.)
	check(box.sees_actor() and beam_hits(box,center),"ground unit sees under table")
	check(box.attack_radius >= box.global_position.distance_to(center),"reachable from table edge %s, %s" % [bounds,box.global_position])
	p.invisible_left = 1.0
	check(not box.sees_actor(),"invisibility still hides from ground units")
	p.invisible_left = 0.0
	position_unit(box,side+Vector2.RIGHT*60.0,center)
	position_unit(drone,side,center)
	p.perform_motion(start-center)
	p.marker.sync_table_visual()
	check(not p.under_table() and is_equal_approx(alpha,desk.modulate.a),"restore desk on exit")
	check(drone.sees_actor(),"visible after exit")
	check(p.marker.fit_center(Actor.Posture.SITTING,p.global_position,0,true).is_finite(),"can sit after exit")
	p.apply_fitted_posture(Actor.Posture.SITTING,start)
	check(not p.get_collision_exceptions().has(desk),"remove only prone exception")

func test_chase_edges(p: Actor, desk: StaticBody2D, drone: Patrol, box: Patrol) -> void:
	var bounds: Rect2 = desk.survey_bounds()
	var middle := bounds.get_center()
	var far := middle + Vector2.RIGHT * (bounds.size.x * 0.5 - 4.0)
	var outside := middle + Vector2.DOWN * (bounds.size.y * 0.5 + 12.0)
	p.apply_fitted_posture(Actor.Posture.SUPINE,outside)
	position_unit(drone,outside+Vector2.DOWN*17.0,outside)
	drone.begin_chase(false)
	drone.stagger(0.75)
	p.perform_motion(middle-outside)
	drone._physics_process(1./60.)
	check(drone.mode != Patrol.Mode.CHASE and drone.spotted_for == 0.0,"forget during stun")
	drone.disengage()
	position_unit(drone,middle+Vector2.RIGHT*85.0,far)
	p.perform_motion(far-middle)
	check(p.global_position.distance_to(far) < 0.1,"crawl along the table")
	position_unit(box,middle+Vector2.LEFT*(bounds.size.x/2+9.0),far)
	check(box.attack_radius < box.global_position.distance_to(far),"far edge is out of reach")
	for tick in 300:
		if box.global_position.distance_to(far) <= box.attack_radius and box.has_line_to(far): break
		box.move_toward_point(far,1./60.)
	check(box.global_position.distance_to(far) <= box.attack_radius and box.has_line_to(far),"walk to a closer edge %s" % box.global_position)
	check(not bounds.has_point(box.global_position),"box stays outside")

func test_inspection(p: Actor, desk: StaticBody2D, drone: Patrol, field) -> void:
	var middle: Vector2 = desk.survey_bounds().get_center()
	var outside := middle + Vector2.DOWN*26.0
	drone.disengage()
	drone.down_left = 0.0
	position_unit(drone,outside+Vector2.DOWN*17.0,outside)
	for pending in [true,false]:
		field.reset()
		p.apply_fitted_posture(Actor.Posture.SUPINE,outside)
		check(drone.sees_actor() and field.consider(drone) and field.pending == drone,"inspection sighting")
		if not pending:
			field.advance(1./60.)
			check(field.unit == drone,"inspection assigned")
		p.perform_motion(middle-outside)
		field.advance(1./60.)
		check(p.under_table() and not field.unit and not field.pending,"no inspection under table")
		if not pending:
			check(drone.mode == Patrol.Mode.INVESTIGATE and drone.sound_origin == outside,"search last inspection sighting")
	field.reset()

func run() -> void:
	seed(31416)
	set_meta(&"opening_seed",82)
	var scene: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	change_scene_to_file(scene)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var p: Actor = stage.player
	var e = stage.get_node("PatrolEncounter")
	var drone: Patrol = e.units[0]
	var box: Patrol = e.units[1]
	var desk = stage.containers.filter(func(c): return c.table != null).front()
	var plain = stage.scenery.filter(func(c): return c is Stage.SceneFurnishing and c.kind == "workbench").front()
	check(p.marker.table_bounds.has(desk) and p.marker.table_bounds.has(plain),"indexed both models")
	try_desk(stage,desk,drone,box)
	try_desk(stage,plain,drone,box)
	test_chase_edges(p,desk,drone,box)
	position_unit(box,plain.global_position+Vector2.UP*30,plain.global_position)
	test_inspection(p,desk,drone,e.field)
	var at: Vector2 = desk.survey_bounds().get_center()
	p.apply_fitted_posture(Actor.Posture.SUPINE,at)
	var data := State.capture(stage)
	set_meta(State.Slots.PENDING, data)
	change_scene_to_file(scene)
	await scene_changed
	await physics_frame
	p = current_scene.player
	check(not has_meta(&"load_error") and p.global_position.distance_to(at) < 0.1 and p.under_table(),"restore prone cover")
	p.perform_motion(Vector2.DOWN*27.0)
	check(not p.under_table() and p.global_position.distance_to(at) > 20,"crawl out after reload")
	unload_current_scene()
	await create_timer(0.3).timeout
	print("TABLE COVER checks ",checks," failures ",failures)
	quit(int(failures > 0))
