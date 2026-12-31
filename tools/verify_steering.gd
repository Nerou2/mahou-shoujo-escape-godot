extends "res://tools/verify_pickups.gd"

const Save := preload("res://factory/save_slots.gd")
const Actor := preload("res://player/player.gd")
const Pose := Actor.Posture
const Tick := 1.0 / 60.0

func check_keys(p: Actor) -> void:
	var start := p.position
	p.marker.rotation = 0.0
	press(KEY_A)
	press(KEY_D)
	p._update_motion(Tick)
	check(p.velocity.x > 0.0 and p.marker.rotation > 0.0, "second direction wins before first key releases")
	press(KEY_W)
	check(p.tethered_motion(Tick).normalized().is_equal_approx(Vector2(1,-1).normalized()), "tether keeps both axes")
	press(KEY_D,false)
	check(p.tethered_motion(Tick).normalized().is_equal_approx(Vector2(-1,-1).normalized()), "release resumes the held key")
	press(KEY_A,false)
	press(KEY_W,false)
	p._update_motion(Tick)
	check(p.velocity == Vector2.ZERO, "no residual movement after release")
	p.marker.rotation = 0.0
	p.toggle_reverse_mode()
	press(KEY_S)
	press(KEY_UP)
	p._update_motion(Tick)
	check(p.velocity.y < 0, "up arrow overrides held reverse")
	press(KEY_UP,false)
	p._update_motion(Tick)
	check(p.velocity.y > 0 and is_zero_approx(p.marker.rotation), "reverse resumes without turning")
	press(KEY_S,false)
	p.toggle_reverse_mode()
	p.marker.rotation = 0.0
	press(KEY_D)
	for i in 4: p._update_motion(Tick)
	check(p.velocity.x > p.base_move_speed() * 0.55 and p.velocity.x < p.base_move_speed(), "corner accelerates smoothly")
	check(is_equal_approx(rad_to_deg(p.marker.rotation),22.0), "steering does not rotate the attack arc faster")
	for i in 16: p._update_motion(Tick)
	check(is_equal_approx(p.velocity.length(),p.base_move_speed()), "no top speed change")
	press(KEY_D,false)
	p.position = start

func check_gaits(p: Actor) -> void:
	var start := p.position
	var pace := p.base_move_speed()
	check(is_equal_approx(p.movement_speed(true,pace),pace), "standing walk speed unchanged")
	p.toggle_gait()
	check(is_equal_approx(p.movement_speed(false,pace*p.SPRINT_MULTIPLIER),pace*1.2*1.5), "jump and sprint multipliers stack once")
	var distance := p.hop_distance()
	var stamina := p.stamina
	p.marker.rotation = 0.0
	press(KEY_W)
	var preparation := 1.5 * p.action_time_factor()
	check(is_equal_approx(p.hop_windup_duration(),preparation), "first jump has a 1.5 second base windup")
	for i in ceili(preparation / Tick) - 1: p._update_motion(Tick)
	check(not p.step.active and p.position.is_equal_approx(start) and p.approach_delay()>0 and p.approach_delay()<=Tick+0.00001, "first jump waits for the last tick")
	p._update_motion(Tick)
	check(p.step.active and is_equal_approx(distance / (p.step.cooldown + Tick),pace * 1.2), "standing jump cadence increases by 20 percent")
	for i in 5: p._update_motion(Tick)
	press(KEY_W,false)
	check(not p.step.active and absf(start.distance_to(p.position)-distance)<0.01, "standing jump covers the same distance in 0.10 seconds")
	check(is_equal_approx(stamina-p.stamina,3.0), "standing jump pays once")
	p._interrupt_movement()
	p.toggle_gait()
	p.apply_fitted_posture(Pose.CROUCHING,start)
	check(is_equal_approx(p.movement_speed(false,pace*0.5),pace*0.5), "crouch scoot speed unchanged")
	p.marker.rotation = 0.0
	p.toggle_gait()
	press(KEY_W)
	p._update_motion(Tick)
	for i in 10:
		if not p.step.active: break
		p._update_motion(Tick)
	check(p.step.cooldown > Tick and not p.step.active, "finished scoot with gap remaining")
	p.toggle_gait()
	p._update_motion(Tick)
	check(p.velocity.y < 0.0 and p.step.cooldown > 0.0, "walk during the former scoot gap")
	p.toggle_gait()
	p._update_motion(Tick)
	check(not p.step.active and p.velocity == Vector2.ZERO, "switching back cannot shorten the scoot interval")
	press(KEY_W,false)
	p.toggle_gait()
	p._interrupt_movement()
	p.apply_fitted_posture(Pose.STANDING,start)

func check_steps(p: Actor) -> void:
	var start := p.position
	p.marker.use_pixels(true)
	for pose in [Pose.STANDING,Pose.CROUCHING]:
		p.apply_fitted_posture(pose,start)
		p.marker.rotation = 0.0
		p.marker._physics_process(Tick)
		check(p.marker._frame_offset == 0, "repositioning cannot animate a step")
		press(KEY_W)
		p._update_motion(Tick)
		p.marker._physics_process(Tick)
		check(p.marker._frame_offset == 3, "first moving tick shows a step")
		press(KEY_W,false)
		p._update_motion(Tick)
		p.marker._physics_process(Tick)
		check(p.marker._frame_offset == 0, "stop returns to resting sprite")
	p.apply_fitted_posture(Pose.STANDING,start)

func check_posture(p: Actor, bar) -> void:
	var start := p.position
	var stand: InputEventKey = InputMap.action_get_events(&"posture_stand")[0]
	var lower: InputEventKey = InputMap.action_get_events(&"posture_crouch")[0]
	press(lower.physical_keycode)
	press(lower.physical_keycode,false)
	p._advance_posture(0.05)
	var paid := p.stamina
	check(p.posture_target == Pose.CROUCHING and p.posture_progress > 0.0, "pose transition underway")
	bar._refresh_actions()
	check(bar.transition_bar.visible and bar.transition_bar.get_parent() == bar.buttons[Pose.CROUCHING] and is_equal_approx(bar.transition_bar.value,p.posture_progress), "pose: sweep tracks actual target and progress")
	press(stand.physical_keycode)
	press(stand.physical_keycode,false)
	bar._refresh_actions()
	check(p.posture_target < 0 and p.posture == Pose.STANDING and p.posture_progress == 0.0 and not bar.transition_bar.visible, "current pose cancels transition")
	check(p.position == start and p.stamina == paid, "cancel preserves position and cost")
	p._interrupt_movement()
	p.set_posture(Pose.SITTING)
	p._advance_posture(0.05)
	bar._refresh_actions()
	tap(bar.buttons[Pose.STANDING])
	check(p.posture_target < 0 and p.posture == Pose.STANDING, "touch cancels transition")
	p._interrupt_movement()
	var hand := p.Inventory.Slot.LEFT_HAND
	var ground = place(current_scene,current_scene.Loot.tool(1))
	var item = ground.item
	check(p.begin_crouch_interaction(ground,item,hand), "pending low pickup")
	p.set_posture(Pose.STANDING)
	check(p.crouch_pickup.is_empty() and ground.item == item and not p.inventory.item_at(hand), "canceled pickup leaves the item on the floor")
	ground.queue_free()
	p.set_posture(Pose.CROUCHING)
	var up := InputEventJoypadButton.new()
	up.button_index = JOY_BUTTON_DPAD_UP
	up.pressed = true
	root.push_input(up,true)
	up.pressed = false
	root.push_input(up,true)
	check(p.posture_target == -1 and p.posture == Pose.STANDING, "d-pad toggle cancels change")
	p._interrupt_movement()

func tilt(x: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = x
	Input.parse_input_event(motion)
	Input.flush_buffered_events()

func check_sticks(p: Actor) -> void:
	var start := p.position
	p.marker.rotation = 0.0
	p.set_touch_axis(Vector2(0.05,-0.76),false)
	p._update_motion(Tick)
	check(is_zero_approx(p.velocity.x) and is_equal_approx(p.velocity.length(),Vector2(0.05,-0.76).length()*p.base_move_speed()), "analog straight assist retains speed")
	p.set_touch_axis(Vector2(0.4,-0.8),false)
	p._update_motion(Tick)
	check(p.velocity.normalized().is_equal_approx(Vector2(0.4,-0.8).normalized()), "deliberate diagonal keeps both axes")
	p.marker.rotation = 0.0
	p.toggle_reverse_mode()
	p.set_touch_axis(Vector2.DOWN * 0.6,false)
	p._update_motion(Tick)
	check(p.velocity.is_equal_approx(Vector2.DOWN * p.base_move_speed() * 0.6), "analog reverse respects the deflection")
	p.toggle_reverse_mode()
	p.set_touch_axis(Vector2.LEFT,true)
	press(KEY_W)
	p._update_motion(Tick)
	check(p.velocity.is_equal_approx(Vector2.UP * p.base_move_speed()), "keyboard takeover does not inherit touch sprint")
	press(KEY_W,false)
	p.set_touch_axis(Vector2.ZERO,false)
	p.position = start
	p.body.equip_binding(&"sole")
	p.jump_preparation = true
	p.marker.rotation = PI * 0.5
	tilt(0.3)
	tilt(0.0)
	tilt(0.9)
	p._update_motion(Tick)
	check(p.movement_stick().is_zero_approx() and p.windup_elapsed == 0.0, "small drift followed by a single flick cannot prepare a jump")
	tilt(0.8)
	tilt(1.0)
	check(p.movement_stick().is_zero_approx(), "continuous deflection cannot count twice")
	tilt(0.0)
	tilt(-1.0)
	check(p.movement_stick().is_zero_approx(), "opposite flick is not a double tap")
	tilt(0.0)
	tilt(-1.0)
	p._update_motion(Tick)
	check(p.movement_stick() == Vector2.LEFT and p.windup_elapsed > 0.0, "same direction starts preparation")
	tilt(0.0)
	for tick in 14: p._update_motion(Tick)
	check(p.windup_elapsed == 0.0 and not p.step.active, "releasing prepared jump never launches")
	p.set_touch_axis(Vector2.RIGHT,false)
	p.set_touch_axis(Vector2.ZERO,false)
	tilt(1.0)
	check(p.movement_stick().is_zero_approx(), "a touch cannot arm the physical stick")
	tilt(0.0)
	paused = true
	paused = false
	tilt(1.0)
	check(p.movement_stick().is_zero_approx(), "pause clears the initial flick")
	tilt(0.0)
	p.jump_preparation = false
	tilt(1.0)
	p._update_motion(Tick)
	check(p.windup_elapsed > 0.0, "single flick when preparation off")
	tilt(0.0)
	p._interrupt_movement()
	p.body.take_off(&"sole")
	p.position = start

func check_wall(p: Actor) -> void:
	var wall := StaticBody2D.new()
	var collider := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(6,48)
	collider.shape = rect
	wall.add_child(collider)
	current_scene.add_child(wall)
	var start := Vector2(-200,-200)
	wall.global_position = start + Vector2.RIGHT * (p.RIM_RADIUS + 3.2)
	p.apply_fitted_posture(Pose.CROUCHING,start)
	p.marker.rotation = PI * 0.25
	p.toggle_gait()
	await physics_frame
	var before := p.stamina
	press(KEY_W)
	press(KEY_D)
	for i in 5: p._update_motion(Tick)
	press(KEY_W,false)
	press(KEY_D,false)
	var along := start.y - p.global_position.y
	check(along > 4.0 and along < 4.5 and p.global_position.x <= start.x + 0.21, "slide diagonally along the wall without crossing it")
	var charged_distance := (before - p.stamina) * p.base_move_speed() * 0.5 / 4.0
	check(is_equal_approx(p.step._travelled,charged_distance) and absf(charged_distance - along) < 0.15, "bill the actual scoot, not the blocked component")
	p._interrupt_movement()
	p.marker.rotation = PI * 0.5
	press(KEY_D)
	p._update_motion(Tick)
	press(KEY_D,false)
	check(not p.step.active and absf(start.y - p.global_position.y - along) < 0.01, "straight contact never chooses a side")
	p._interrupt_movement()
	p.apply_fitted_posture(Pose.STANDING,start)
	p.marker.rotation = PI * 0.25
	p.step.begin(Vector2(1,-1).normalized(),12,0.12,0.25,3.0,false)
	p._advance_step(Tick)
	check(not p.step.active and p.global_position.distance_to(start) < 0.5, "jump still stops at first contact")
	wall.queue_free()

func run() -> void:
	root.size = Vector2i(1280,576)
	await process_frame
	change_scene_to_file(Save.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var p: Actor = stage.player
	stage.set_physics_process(false)
	p.set_physics_process(false)
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	await refresh()
	check_keys(p)
	check_gaits(p)
	check_steps(p)
	check_posture(p,stage.get_node("Overlay/Location/PostureControls"))
	check_sticks(p)
	await check_wall(p)
	unload_current_scene()
	await create_timer(0.5).timeout
	print("STEERING ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
