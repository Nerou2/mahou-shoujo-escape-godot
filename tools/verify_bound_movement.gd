extends "res://tools/verify_pickups.gd"

const Save := preload("res://factory/save_slots.gd")
const Actor := preload("res://player/player.gd")
const Pose := Actor.Posture
const Tick := 1.0 / 60.0

func pad(x: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = x
	Input.parse_input_event(motion)
	Input.flush_buffered_events()

func check_turns(p: Actor) -> void:
	var start := p.position
	p.jump_preparation = true
	p.marker.rotation = 0.0
	p.set_touch_axis(Vector2.RIGHT,false)
	for i in 22: p._update_motion(Tick)
	check(is_equal_approx(p.marker.rotation,PI*0.5), "first touch steers while preparing")
	check(p.position == start and p.windup_elapsed == 0.0 and not p.step.active, "single flick cannot start travel")
	p.set_touch_axis(Vector2.ZERO,false)
	p.set_touch_axis(Vector2.RIGHT,false)
	p._update_motion(Tick)
	check(p.windup_elapsed > 0.0, "second touch starts windup")
	p.set_touch_axis(Vector2.ZERO,false)
	for i in 18: p._update_motion(Tick)
	p.marker.rotation = 0.0
	pad(0.3)
	p._update_motion(Tick)
	check(is_zero_approx(p.marker.rotation), "pad drift does not turn")
	pad(-1.0)
	for i in 22: p._update_motion(Tick)
	check(is_equal_approx(p.marker.rotation,-PI*0.5) and p.windup_elapsed == 0.0, "first deliberate pad flick only turns")
	pad(0.0)
	p.jump_preparation = true
	p.marker.rotation = 0.0
	press(KEY_W)
	press(KEY_W,false)
	press(KEY_W)
	for i in 15: p._update_motion(Tick)
	var paid_time := p.windup_elapsed
	press(KEY_D)
	press(KEY_W,false)
	p._update_motion(Tick)
	check(paid_time > 0.0 and p.windup_elapsed > paid_time, "overlapping direction keeps existing preparation")
	for i in 24: p._update_motion(Tick)
	check(is_equal_approx(p.marker.rotation,PI*0.5) and p.position == start, "direction handoff turns before launch")
	press(KEY_D,false)
	p._update_motion(Tick)
	press(KEY_A)
	p._update_motion(Tick)
	check(p.windup_elapsed == 0.0 and not p.step.active, "full release requires a new double press")
	press(KEY_A,false)
	p.jump_preparation = false

func check_gap(stage, p: Actor) -> void:
	var start := p.global_position
	var spring = stage.mana_springs.front()
	var origin: Vector2 = spring.global_position
	p.mana = 10
	p.apply_fitted_posture(Pose.SITTING,start)
	p.marker.rotation = PI * 0.5
	# The second scoot slides along a fixture in the test cell.
	spring.global_position = start + Vector2.RIGHT * (spring.REACH + 8.0)
	stage._item_area = Rect2()
	press(KEY_D)
	for i in 8: p._update_motion(Tick)
	check(not p.step.active and p.step.cooldown > stage.INTERACT_WINDOW and not stage.interaction_target(), "bound scoot has a long gap outside reach")
	press(KEY_E)
	for i in 12:
		p._update_motion(Tick)
		stage._physics_process(Tick)
	check(not stage.channel and stage._approach_left > 0.0, "hold E between scoots without extending reach")
	for i in 45:
		p._update_motion(Tick)
		stage._physics_process(Tick)
		if stage.channel: break
	check(stage.channel == spring and spring.reachable(p), "first reachable tick starts the action")
	press(KEY_E,false)
	press(KEY_D,false)
	stage._cancel_hold()
	p._interrupt_movement()
	p.apply_fitted_posture(Pose.STANDING,start)
	p.marker.rotation = PI*0.5
	spring.global_position = start + Vector2.RIGHT * (spring.REACH + 4.0)
	press(KEY_D)
	p._update_motion(p.hop_windup_duration() - 0.32)
	press(KEY_E)
	for i in 35:
		p._update_motion(Tick)
		stage._physics_process(Tick)
		if stage.channel: break
	check(stage.channel == spring and spring.reachable(p), "held interaction crosses the end of windup")
	press(KEY_E,false)
	press(KEY_D,false)
	stage._cancel_hold()
	p._interrupt_movement()
	p.position = start
	press(KEY_D)
	p._update_motion(0.1)
	press(KEY_E)
	press(KEY_D,false)
	p._update_motion(Tick)
	stage._physics_process(Tick)
	spring.global_position = start + Vector2.RIGHT * spring.REACH * 0.8
	stage._physics_process(Tick)
	check(not stage.channel and stage._approach_left <= 0.0, "abandoned preparation cannot act later")
	press(KEY_E,false)
	stage._cancel_hold()
	spring.global_position = origin
	stage._item_area = Rect2()

func check_ground(stage, p: Actor) -> void:
	var start := p.position
	var mouth := Actor.Inventory.Slot.MOUTH
	p.inventory.remove_at(mouth)
	p.inventory.select(mouth)
	p.apply_fitted_posture(Pose.SUPINE,start)
	p.marker.rotation = 0.0
	var drop = place(stage,stage.Loot.tool(1))
	var item = drop.item
	press(KEY_W)
	p._update_motion(Tick)
	check(p.step.active and stage.interaction_target() == drop, "item reached while scooting")
	var before := p.stamina
	press(KEY_F)
	for i in 6:
		p._update_motion(Tick)
		stage._physics_process(Tick)
	var stop := p.position
	check(not p.step.active and not stop.is_equal_approx(start) and p.stamina < before, "committed scoot finishes and pays")
	for i in 148:
		p._update_motion(Tick)
		stage._physics_process(Tick)
	check(stage.hold_target == drop and stage._held_seconds > 2 and stop.is_equal_approx(p.position), "holding nudge stays within reach between steps")
	press(KEY_F,false)
	check(not stage.hold_target and drop.item == item, "cancelled nudge keeps original item")
	p.step.cooldown = 0.0
	p._update_motion(Tick)
	check(p.step.active, "release returns movement immediately")
	press(KEY_W,false)
	p._interrupt_movement()
	drop.queue_free()
	p.apply_fitted_posture(Pose.STANDING,start)

func check_grip(stage, p: Actor) -> void:
	var door = stage.cell_gate
	door.unlock()
	var mouth := Actor.Inventory.Slot.MOUTH
	p.inventory.remove_at(mouth)
	p.inventory.select(mouth)
	var home: Vector2 = door.interaction_point() + door.face_normal()*12
	p.apply_fitted_posture(Pose.STANDING,home)
	p.marker.global_rotation = door.global_rotation
	p.force_update_transform()
	p.marker.force_update_transform()
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	await refresh()
	var along := Vector2.RIGHT.rotated(door.global_rotation)
	check(stage.interaction_target() == door and stage.interaction_slot(door) == mouth, "mouth can reach the real handle")
	p.set_touch_axis(along,false)
	p._update_motion(0.1)
	press(KEY_E)
	check(stage.hold_target == door, "holding E starts the grip")
	var heading := p.marker.rotation
	var before := p.stamina
	for i in 150:
		p._update_motion(Tick)
		stage._physics_process(Tick)
	check(stage.hold_target == door and stage.hold_progress() > 0.5, "approach input does not break timed grip")
	check(p.global_position.is_equal_approx(home) and is_equal_approx(p.marker.rotation,heading) and p.windup_elapsed == 0 and p.stamina >= before, "no extra jump or stamina charge during grip")
	p.set_touch_axis(Vector2.ZERO,false)
	for i in 180:
		stage._physics_process(Tick)
		if door.is_gripped(): break
	press(KEY_E,false)
	check(door.is_gripped() and p.inventory.handle_slot == mouth, "grip completes normally")
	if door.is_gripped(): door.release_grip()
	p._interrupt_movement()
	p.apply_fitted_posture(Pose.STANDING,home)
	p.marker.global_rotation = door.global_rotation
	p.set_touch_axis(along,false)
	press(KEY_E)
	p.set_touch_axis(-along,false)
	p._update_motion(Tick)
	check(p.windup_elapsed > 0.0, "deliberate reversal immediately returns steering")
	press(KEY_E,false)
	p.set_touch_axis(Vector2.ZERO,false)
	check(not stage.hold_target and not door.is_gripped(), "release cancels the unfinished grip")
	p.jump_preparation = true
	p.marker.global_rotation = door.global_rotation
	p.set_touch_axis(along,false)
	press(KEY_E)
	for i in 22:
		p._update_motion(Tick)
		stage._physics_process(Tick)
	check(stage.hold_target == door and is_equal_approx(p.marker.global_rotation,door.global_rotation), "steering-only input also settles at a handle")
	p.set_touch_axis(Vector2.ZERO,false)
	p.set_touch_axis(along,false)
	p._update_motion(Tick)
	check(p.windup_elapsed > 0.0, "same direction pushed again between ticks resumes motion")
	press(KEY_E,false)
	p.set_touch_axis(Vector2.ZERO,false)
	p.jump_preparation = false
	p.marker.global_rotation = door.global_rotation
	press(KEY_W)
	press(KEY_E)
	p._update_motion(Tick)
	check(stage.hold_target == door and p.windup_elapsed == 0.0, "held keyboard direction settles at handle")
	press(KEY_W,false)
	press(KEY_W)
	p._update_motion(Tick)
	check(p.windup_elapsed > 0.0, "fresh keyboard press takes over in one tick")
	press(KEY_W,false)
	press(KEY_E,false)

func run() -> void:
	root.size = Vector2i(1280,800)
	await process_frame
	change_scene_to_file(Save.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var p: Actor = stage.player
	stage.set_physics_process(false)
	p.set_physics_process(false)
	for part in p.body._worn.keys(): p.body.remove_binding(part)
	p.body.equip_binding(&"sole")
	p.stamina = p.stamina_limit
	await refresh()
	check_turns(p)
	check_gap(stage,p)
	check_ground(stage,p)
	await check_grip(stage,p)
	unload_current_scene()
	await create_timer(0.5).timeout
	print("BOUND MOVEMENT ",checks," checks ",errors," errors")
	quit(int(errors > 0))
