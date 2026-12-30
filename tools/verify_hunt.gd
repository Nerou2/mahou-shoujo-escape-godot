extends SceneTree

const Slots := preload("res://factory/save_slots.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Patrol := preload("res://factory/patrol.gd")
var checks := 0
var failures := 0
var stage
var e
var p
var unit: Patrol

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Hunt: " + label)

func bind_stage() -> void:
	stage = current_scene
	p = stage.player
	e = stage.get_node("PatrolEncounter")
	e.set_physics_process(false)
	for guard in e.units: guard.set_physics_process(false)
	unit = e._nearest_box(e.cell.global_position)

func crawl(vent) -> void:
	p.perform_motion(-vent.normal)
	stage._advance_duct()
	check(stage._duct_arrival == vent.other, "duct crossing")

func visit() -> void:
	var door = e.cell
	unit.global_position = door.to_global(Vector2(e._passage_x(door), -e._inside_side(door) * 40))
	unit.rotation = unit.global_position.angle_to_point(door.global_position)
	e._inspection_left = 0.01
	e._physics_process(1.0/60)
	check(e._visitor == unit, "box dispatched")
	for tick in 900:
		if not e._visitor: break
		e._physics_process(1.0/60)
	check(not e._visitor, "visit resolves: " + str(e._visit))

func run() -> void:
	Alert.initial = 0
	var scene = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	seed(31416)
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	bind_stage()
	e.rng.seed = 4
	var vent = stage._tool_duct[0]
	for i in vent.REQUIRED_KICKS: vent.kick(vent.global_position, -vent.normal)
	p.apply_fitted_posture(p.Posture.SUPINE, p.position)
	p.global_position = vent.landing(p)
	crawl(vent)
	visit()
	check(not e._hunt_active and e.alert.value == 10 and e._missing_reported, "first absence is reported without starting combat")
	check(e._inspection_left == 240.0, "ordinary inspection interval after first absence")
	visit()
	check(e.alert.value == 10 and not e._hunt_active, "one report per absence")
	e.field.alarm(p.global_position)
	e._schedule_inspection()
	check(e._inspection_left >= 144 and e._inspection_left <= 192, "open grille shortens interval")
	var remaining: float = e._inspection_left
	crawl(vent.other)
	check(e._inspection_left == remaining, "silent return")
	stage._refresh_counter()
	check(stage.counter._visit == "警戒中" and e.inspection_seconds == e.HUNT_ACTIVE, "no visible time")
	var snap = stage.RunState.capture(stage)
	if not Slots.load_run(self,snap):
		check(false, "load hunt")
		quit(1)
		return
	await scene_changed
	await physics_frame
	bind_stage()
	check(e._hunt_active and e._missing_reported and absf(remaining - e._inspection_left) < 0.1, "save restores hidden timer and report")
	check(e.security.execute(e.Security.Command.INSPECTION), "pause checks via console")
	remaining = e._inspection_left
	e._advance_inspection(119)
	p.noise_made.emit(p.NoiseCue.FALL, p.global_position)
	check(e._inspection_left == remaining and e.security.remaining == 120, "pause protects interval")
	check(stage.counter._visit == "警戒中", "pause keeps timer hidden")
	e.security.advance(120)
	e._advance_inspection(1.0)
	check(e._inspection_left == remaining - 1, "timer resumes")
	p.noise_made.emit(p.NoiseCue.FALL, p.global_position)
	check(e._inspection_left == remaining - 21, "loud action")
	p.global_position = e._return_point
	e.cell.unlock()
	e.cell.open_for_enemy(p)
	e.cell.close_for_enemy(p)
	check(e._inspection_left == remaining - 21, "enemy movement does not trigger recheck")
	e.cell._slide_by(e.cell.TRAVEL, p)
	e.cell.close_for_enemy(p)
	check(e._inspection_left == remaining - 36, "player opening advances once")
	p.invisible_left = 15.0
	e._visibility_changed(true)
	e._radio.line = ""
	visit()
	check(e._radio.line.is_empty() and e._hunt_active and e.alert.value == 10, "silent miss while cloaked")
	check(e._inspection_left >= 144 and e._inspection_left <= 192, "repeat visit scheduled")
	p.invisible_left = 0.0
	e._visibility_changed(false)
	visit()
	check(not e._missing_reported and e._hunt_active and unit.mode != Patrol.Mode.CHASE, "real room inspection completes during alert")
	unit._update_behavior(0.4)
	check(unit.mode != Patrol.Mode.CHASE, "reaction window")
	unit._update_behavior(0.4)
	check(unit.mode != Patrol.Mode.CHASE and not e.field.pending, "return by duct never triggers a second field check in the cell")
	unit.disengage()
	var before: int = e.alert.value
	var at: Vector2 = p.global_position
	var worn = p.body.inspection_snapshot()
	p.body.remove_binding(&"mouth")
	e._place_decoy()
	p.global_position = stage._tool_duct[1].landing(p)
	visit()
	check(e._hunt_active and e.alert.value == before + 3, "failed inspection maintains hunt")
	p.body.restore_missing(worn)
	p.global_position = at
	e._place_decoy()
	p.global_position = stage._tool_duct[1].landing(p)
	visit()
	check(not e._hunt_active and e.inspection_seconds == 240, "valid copy ends hunt")
	e._hunt_active = true
	vent = stage._tool_duct[0]
	vent.restore_grille()
	e._schedule_inspection()
	remaining = e._inspection_left
	check(remaining >= 180 and remaining <= 240, "intact grille")
	for i in vent.REQUIRED_KICKS: vent.kick(vent.global_position, -vent.normal)
	check(is_equal_approx(e._inspection_left, remaining * 0.8), "newly broken grille advances pending search")
	for row in [[0,180,240],[19,180,240],[20,150,210],[39,150,210],[40,90,150],[69,90,150],[70,60,100],[89,60,100],[90,40,70],[100,40,70]]:
		e.alert.value = row[0]
		var samples := {}
		for i in 12:
			e._schedule_inspection()
			samples[e._inspection_left] = true
			check(e._inspection_left >= row[1]*0.8 and e._inspection_left <= row[2]*0.8, "interval at %d" % row[0])
		check(samples.size() > 1, "variable delay")
	e.field.alarm(p.global_position)
	e.field.advance(29.9)
	check(e._hunt_active,"alarm lasts until timeout")
	e.field.advance(0.1)
	check(not e._hunt_active and e.search_origin == Vector2.INF,"quiet returns after thirty seconds")
	unload_current_scene()
	await create_timer(0.4).timeout
	print("HUNT ",checks," checks ",failures," failures")
	quit(int(failures > 0))
