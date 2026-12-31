extends "res://tools/verify_touch.gd"

const Cart = preload("res://search_fixture.gd")
const Trial = preload("res://factory/hook_trial.gd")
const Binding = State.Binding
const Slip = State.Slip
const Upper := &"armbinder_upper_band"
const Wrist := &"armbinder_wrist_band"
const Sleeve := &"armbinder"
const Left := &"shoulder_left"

func capture(label: String) -> void:
	if OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(label + ".png")
	var shot := root.get_texture().get_image()
	shot.resize(960,540,Image.INTERPOLATE_LANCZOS)
	check(shot.save_png(path) == OK, "capture " + label)

func check_overlap(target, at: Vector2, inward: Vector2) -> void:
	var p = current_scene.player
	current_scene.camera.reset_smoothing()
	current_scene.camera.force_update_scroll()
	var spring = current_scene.mana_springs.front()
	var original: Vector2 = spring.global_position
	var mana: float = p.mana
	p.mana = 0
	spring.global_position = p.global_position + inward * 18
	current_scene._item_area = Rect2()
	check(current_scene._spring_in_reach(spring) and current_scene.interaction_target() == target, "nearer contact wins over spring " + str(at))
	check(current_scene.interaction_target(spring.global_position, true) == spring, "click nearby spring")
	spring.global_position = at + inward * 8
	check(current_scene.interaction_target() == spring, "nearer spring wins")
	check(current_scene.interaction_target(at, true) == target, "direct contact inside spring " + str(at))
	var reserve: float = p.mana_stored
	p.mana = p.mana_limit
	p.mana_stored = p.mana_storage_capacity
	check(current_scene.interaction_target() == target, "full mana leaves contact available")
	p.mana_stored = reserve
	spring.global_position = original
	current_scene._item_area = Rect2()
	p.mana = mana

func run() -> void:
	var slots = load("res://factory/save_slots.gd")
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var gate = current_scene.cell_gate
	for side in [-1, 1]:
		var handle: Vector2 = gate.interaction_point(side)
		var outward: Vector2 = gate.face_normal() * side
		p.marker.global_rotation = Vector2.DOWN.angle_to(-outward)
		p.apply_fitted_posture(p.Posture.STANDING, handle + outward * 10)
		check_overlap(gate, handle, outward)
	var body = p.body
	var hud = current_scene.get_node("Overlay/Location")
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(Sleeve,Binding.Kind.REINFORCED_ARMBINDER)
	var sleeve = body.binding_at(Sleeve)
	var upper = body.binding_at(Upper)
	var wrist = body.binding_at(Wrist)
	upper.set_fit(0.3)
	wrist.set_fit(0.3)
	check(not upper.allows(Method.SLIP,20) and not upper.allows(Method.OIL), "upper strap cannot slip or oil")
	check(wrist.allows(Method.SLIP,0), "wrist still slips")
	var carts = current_scene.scenery.filter(func(node): return node is Cart and node.kind == "cart")
	check(carts.size() > 0 and p.hook_sources.size()==3+carts.size(),"one low hook per corridor cart")
	var hook = p.hook_sources[0]
	var original_height = hook.mount_height
	hook.mount_height = hook.Height.MEDIUM
	p.apply_fitted_posture(p.Posture.STANDING,hook.global_position+hook.inward*13)
	var facing := Vector2.DOWN.angle_to(-hook.inward)
	p.marker.global_rotation = facing
	var original_strength: int = p.strength
	p.strength = 10
	check(not hook.available(p,Sleeve), "standing sleeve cannot latch medium hook")
	hook.mount_height = hook.Height.HIGH
	check(hook.available(p,Sleeve), "strength ten reaches standing sleeve zipper")
	p.marker.global_rotation = facing + PI
	check(not hook.available(p,Sleeve), "strength ten still requires rear sleeve contact")
	p.marker.global_rotation = facing
	p.strength = 9
	check(not hook.available(p,Sleeve), "strength nine cannot latch standing sleeve")
	p.strength = original_strength
	hook.mount_height = hook.Height.MEDIUM
	p.apply_fitted_posture(p.Posture.CROUCHING, p.position)
	check(hook.available(p,Sleeve), "zipper rear")
	p.marker.global_rotation = facing + deg_to_rad(45)
	check(hook.available(p,Sleeve), "rear boundary included")
	p.marker.global_rotation = facing + deg_to_rad(46)
	check(not hook.available(p,Sleeve), "outside rear")
	var saved_marker: Transform2D = p.marker.global_transform
	for side in [-1,1]:
		var normal := Vector2.RIGHT * float(side)
		p.marker.global_position = Vector2(1441,1475)
		var point: Vector2 = p.marker.global_position - normal*9
		var axis := Vector2.DOWN.angle_to(-normal)
		p.marker.global_rotation = axis + deg_to_rad(45)
		check(p._in_contact_area(&"sleeve_zip",point,false),"rear edge on distant wall")
		p.marker.global_rotation = axis + deg_to_rad(45.1)
		check(not p._in_contact_area(&"sleeve_zip",point,false),"outside distant wall edge")
	p.marker.global_transform = saved_marker
	p.marker.global_rotation = facing
	p.posture = p.Posture.SITTING
	check(not hook.available(p,Sleeve), "seated zipper below wall hook")
	p.posture = p.Posture.CROUCHING
	hook.mount_height = hook.Height.HIGH
	check(not hook.available(p,Sleeve), "high hook cannot reach zipper")
	hook.mount_height = hook.Height.MEDIUM
	check(body.add_lock(Sleeve) and not body.open_zipper(Sleeve) and not hook.available(p,Sleeve), "locked zipper")
	check(hook.available(p,Upper) and not hook.available(p,Wrist), "locked zipper leaves crouched upper reinforcement available at mid height")
	var menu = hud.get_node("PauseMenu")
	check(menu.open_menu(), "pause for per-slot fit")
	menu._console()
	menu.console.current_tab = menu.fit_list.get_parent().get_index()
	await process_frame
	await process_frame
	check(menu.fit_rows.has(Left) and menu.fit_rows.has(Upper) and menu.fit_rows.has(Wrist), "shoulders and both bands in console")
	var row: Dictionary = menu.fit_rows[Left]
	var right = body.binding_at(&"shoulder_right")
	row.slider.value = 65
	check(body.binding_at(Left).state() == Binding.State.FITTED and right.state() == Binding.State.TIGHT and sleeve.has_lock, "adjust only left shoulder")
	check(is_equal_approx(row.percent.value,65) and is_equal_approx(body.binding_at(Left).remaining_ratio(Method.SLIP),0.65), "fit updates percent and slip")
	row.percent.value = 50
	check(row.slider.value==50 and body.binding_at(Left).state()==Binding.State.LOOSE, "typed fit reaches threshold")
	menu.fit_rows[Upper].slider.value = 150
	check(is_equal_approx(sleeve.slip_floor_ratio(),1.5) and is_equal_approx(wrist.remaining_ratio(Method.STRUGGLE),0.3), "reinforcement floor follows own slider")
	body.set_sample_fit(Upper,201)
	check(is_equal_approx(sleeve.slip_floor_ratio(),1.5), "reject fit over cap")
	await process_frame
	await capture("hook-fit")
	menu.fit_rows[Upper].slider.value = 30
	row.slider.value = 100
	menu._home()
	menu._resume()
	body.unlock(Sleeve)
	p.dexterity = 0
	check(not hook.available(p,Left), "strap requires slip threshold")
	hud.get_node("BodyInspector")._select(&"shoulder_right")
	# A fitted posture suppresses rest for one tick. Render frames alone may
	# not advance physics on a headless runner.
	await physics_frame
	await process_frame
	check(not p.posture_just_changed, "posture settled before measuring recovery")
	await process_frame
	check(current_scene.interaction_target()==hook and hud.prompt_target==hook and hud.door_prompt.visible, "normal hook prompt")
	check_overlap(hook, hook.interaction_point(), hook.inward)
	await capture("hook-field")
	var interact := InputEventAction.new()
	interact.action = &"interact"
	interact.pressed = true
	root.push_input(interact,true)
	interact.pressed = false
	root.push_input(interact,true)
	if not hud.hook_trial:
		push_error("Trial did not start")
		quit(1)
		return
	var trial = hud.hook_trial
	check(hud.event_log.get_index() > trial.get_index() and hud.action_feed.get_index() > trial.get_index(), "both live feeds above hook field")
	p.action_reported.emit("体力恢复", &"info")
	hud.action_feed.post_speech("呼……",hud.console.portrait,0,2.0)
	check(hud.event_log.list.is_visible_in_tree() and hud.action_feed.lines[0].is_visible_in_tree(), "hook feedback visible")
	tap(hud.event_log.toggle)
	check(hud.event_log.expanded and not trial.finished, "open history during hook by touch")
	tap(hud.event_log.toggle)
	check(not hud.event_log.expanded, "collapse history during hook")
	check(hud.event_log.list.position.y > hud.console.map_header.size.y + trial._exit.size.y * trial.field.scale.y, "live events clear the close button")
	check(not paused and p.restraint_controls and not current_scene.is_processing_unhandled_input(), "trial owns input but not the world clock")
	var start_time: float = current_scene.run_seconds
	var start_pos: Vector2 = p.position
	p.stamina = 20
	var start_stamina: float = p.stamina
	await physics_frame
	await physics_frame
	check(current_scene.run_seconds > start_time and p.stamina > start_stamina, "world time and stamina advance during hook")
	check(trial.position.y == hud.console.map_header.size.y and trial.size.x == hud.console.dock.size.x and trial.get_rect().end.y == hud.size.y, "trial fits the map column below status")
	check(trial.get_global_rect().encloses(trial.monitor.get_global_rect()) and trial.world_copy.get_index() == 0, "live inset captures field before HUD")
	check(p.position == start_pos, "trial leaves map position fixed")
	var speech = hud.action_feed.lines[0]
	check(speech.get_global_rect().end.y <= trial.get_global_rect().end.y - 95*trial.field.scale.y + 1, "speech clears trial controls")
	trial.set_process(false)
	var zip: Trial.Contact = trial.points[Sleeve]
	check(trial.points.size()==5 and trial.points[Upper].enabled and not trial.points[Wrist].enabled and zip.enabled and not trial.points[Left].enabled, "all worn points tracked independently of eligibility")
	check("使用挂钩" in hud.door_prompt.text, "one entry without a preselected body part")
	check(trial.portrait.armbinder_motion.visible and zip.zipper, "animated back")
	check(trial._controls.size() == 4, "only horizontal and vertical controls")
	check(zip.radius > 3.9 and zip.radius < 4.2, "zipper radius follows pull tab")
	trial.portrait.armbinder_motion.seek(0)
	trial.advance(0,0,0)
	var entry_x: float = trial.x
	var idle_x: float = zip.aim.x
	var spread := Vector2(idle_x,idle_x)
	check(trial.portrait.armbinder_motion.mesh == preload("res://factory/art/qte/armbinder_hook.res") and hud.console.portrait.armbinder_clip == preload("res://factory/art/qte/armbinder_idle.res"), "dedicated hook motion stays local")
	for i in 270:
		trial.advance(1.0/30,0,0)
		spread.x = minf(spread.x,zip.aim.x)
		spread.y = maxf(spread.y,zip.aim.x)
	check(spread.x < idle_x-4 and spread.y > idle_x+4 and is_equal_approx(trial.x,entry_x), "uncontrolled Live2D motion in both directions")
	check(absf(zip.aim.x-idle_x)<0.05 and is_zero_approx(trial.portrait.rotation), "motion loops without rotating panel")
	trial.lift = 0.0
	var start_x: float = trial.x
	for i in 8: trial.advance(1.0/60,1,0)
	var step_height: float = trial.bob
	var stop_x: float = trial.x
	trial.advance(1.0/60,0,0)
	check(absf(step_height)>0.1 and absf(trial.bob-step_height)<0.2 and trial.x==stop_x, "walking settles without drift or snap")
	for i in 8: trial.advance(1.0/60,0,0)
	check(is_zero_approx(trial.bob), "step settles at rest")
	trial.x = start_x
	var motion = trial.portrait.armbinder_motion
	motion.seek(42.5)
	trial.advance(0,0,0)
	var base_aim: Vector2 = zip.aim
	var base_travel: Vector2 = motion.shader_material.get_shader_parameter(&"travel")
	for value in [50.0, 51.0, 75.0, 99.0, 50.0, 0.0]:
		p.pleasure.value = value
		trial.advance(0,0,0)
		var factor := 1.0 + maxf(value - 50.0,0.0)/50.0
		var travel: Vector2 = motion.shader_material.get_shader_parameter(&"travel")
		check(is_equal_approx(travel.x,base_travel.x*factor) and is_equal_approx(travel.y,base_travel.y), "live horizontal gain %s" % value)
		check(absf(zip.aim.x-idle_x-(base_aim.x-idle_x)*factor)<0.01 and is_equal_approx(zip.aim.y,base_aim.y), "anchor matches sway %s" % value)
		if value == 99.0: await capture("hook-peak")
	p.pleasure.value = 99
	motion.seek(102)
	trial.advance(0,0,0)
	await capture("hook-left")
	p.pleasure.value = 0
	motion.seek(0)
	trial.advance(0,0,0)
	await capture("hook-zip")
	var touch_pos: Vector2 = trial.field.get_global_transform_with_canvas() * trial._controls[1].get_center()
	finger(2,touch_pos,true)
	check(trial._down(1), "press move right")
	var edge: Vector2 = trial.field.get_global_transform_with_canvas() * (trial._controls[1].get_center()+Vector2(0,40))
	drag(2,edge)
	check(trial._down(1),"small drift keeps hook direction held")
	drag(2,trial.field.get_global_transform_with_canvas() * (trial._controls[1].get_center()-Vector2(0,64)))
	check(not trial._down(1),"dragging clear releases hook direction")
	drag(2,touch_pos)
	check(trial._down(1),"same finger can return to hook direction")
	var up_pos: Vector2 = trial.field.get_global_transform_with_canvas() * trial._controls[2].get_center()
	finger(3,up_pos,true)
	check(trial._down(1) and trial._down(2), "move and lift together")
	finger(3,up_pos,false,true)
	check(trial._down(1) and not trial._down(2), "cancel single touch")
	drag(2,trial.field.get_global_transform_with_canvas() * trial._controls[0].get_center())
	check(trial._down(0) and not trial._down(1), "switch directions by touch")
	finger(2,touch_pos,false)
	check(not trial._down(0) and not trial._down(1), "release direction")
	drag(2,touch_pos)
	check(not trial._down(1),"unowned drag cannot start hook movement")
	finger(2,touch_pos,false,true)
	finger(2,touch_pos,true)
	trial._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	drag(2,touch_pos)
	check(not trial._down(1),"old finger cannot restart hook after focus loss")
	finger(2,touch_pos,false,true)
	var center: Vector2 = trial.pin
	check(Trial.hook_in_front(false) and trial.hook_symbol.get_index() < trial.portrait.get_index(), "only rear view occludes hook")
	p.build.skills[&"eye"]=1
	trial._order_hook()
	check(trial.hook_symbol.get_index()>trial.portrait.get_index() and not Trial.reveal_hook,"eye passive reveals hook without debug toggle")
	p.build.skills.erase(&"eye")
	trial._order_hook()
	trial.x += center.x-zip.aim.x
	trial.advance(0.01,0,0)
	var point: Vector2 = zip.aim
	await capture("hook-hidden")
	var toggle: Vector2 = trial.field.get_global_transform_with_canvas() * trial._reveal.get_center()
	finger(2,toggle,true)
	finger(2,toggle,false)
	check(trial.hook_symbol.get_index() > trial.portrait.get_index() and trial.hook_symbol.get_index() < trial.marks.get_index(), "touch reveal above portrait")
	check(zip.aim == point and trial.pin == center and not zip.armed and not trial.finished, "reveal does not count as contact")
	await capture("hook-reveal")
	check(not zip.hit(center,center+Vector2(-40,0),center), "no side hit")
	check(not zip.hit(center,center,center-Vector2(0,30)), "upstroke only arms")
	check(not zip.hit(center,center-Vector2(0,30),center+Vector2(38,0)), "lateral exit disarms")
	var miss := center+Vector2(zip.radius+0.1,0)
	check(not zip.hit(center,miss,miss-Vector2(0,20)) and not zip.armed,"outside narrow tab")
	trial.x += center.x-zip.aim.x
	trial.lift = 1.0
	trial.advance(0.01,0,0)
	check(zip.armed, "aligned above hook")
	for i in 70:
		if trial.finished: break
		trial.advance(0.016,0,-1)
	check(trial.finished and not sleeve.zipper_open and body.is_worn(Sleeve), "hook only, no auto unzip")
	await create_timer(0.55,true).timeout
	check(not paused and not p.restraint_controls and current_scene.is_processing_unhandled_input() and not hud.hook_trial,"resume after zipper")
	check(hud.action_feed.play_corner == Vector2.ZERO and hud.event_log.play_inset == 0, "field feed positions restored")
	check(p.zipper_hook == hook and not hook.can_use(p), "one persistent latch blocks reentry")
	p.strength = 9
	Input.action_press("move_east")
	for i in 10: p._update_motion(0.05)
	Input.action_release("move_east")
	check(p.position == start_pos and p.zipper_hook == hook and is_zero_approx(angle_difference(p.marker.rotation, PI / 2)), "turn without travel below force threshold")
	p.set_posture(p.Posture.STANDING)
	for i in 200:
		if p.posture_target < 0: break
		p._update_motion(0.05)
	check(not p.zipper_hook and sleeve.zipper_open and body.is_worn(Sleeve), "rise opens zipper but upper band retains sleeve")
	check(hud.event_log.entries.back().words == "拉开了单手套拉链，还需卸下大臂加固带", "sleeve: retained notice names blocker")
	body.take_off(Sleeve)
	body.equip_binding(Sleeve,Binding.Kind.REINFORCED_ARMBINDER)
	sleeve = body.binding_at(Sleeve)
	right = body.binding_at(&"shoulder_right")
	upper = body.binding_at(Upper)
	upper.set_fit(0.3)
	wrist = body.binding_at(Wrist)
	wrist.set_fit(0.3)
	p.marker.global_rotation = facing
	p.apply_fitted_posture(p.Posture.STANDING, start_pos)
	right.set_fit(0.3)
	body.equip_binding(&"footwear",Binding.Kind.HIGH_HEELS)
	body.equip_binding(&"ankle",Binding.Kind.BELT)
	var heels := Trial.new()
	check(heels.begin(p,hook), "start in heels")
	check(heels.hook_symbol.get_index() > heels.portrait.get_index(), "reveal remembered on reentry")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_V
	root.push_input(key,true)
	key.pressed = false
	root.push_input(key,true)
	check(heels.hook_symbol.get_index() < heels.portrait.get_index(), "V restores occlusion")
	check(heels.lift == 1.0 and heels._hopping, "heels begin raised, bound feet hop")
	check(is_equal_approx(heels._speed,p.base_move_speed()*p.SPEED_FACTORS[body.movement_penalty(false)]*1.2),"hook trial: bound jumping pace")
	var before_jump: float = p.stamina
	var hop_start := heels.x
	heels.advance(1.0/60.0,1,0)
	check(heels.x > hop_start and heels.bob > 0.0 and is_equal_approx(heels.hop,1.0-1.2/(60.0*0.22)),"hook trial: hop animation follows faster gait")
	for i in 10: heels.advance(1.0/60.0,1,0)
	check(is_equal_approx(before_jump - p.stamina, p._hop_cost(false)*body.stamina_cost_factor) and p.position == start_pos, "in-place landing pays once without moving across the map")
	check(is_equal_approx(heels._cooldown,1.0/60.0) and heels.hop == 0.0, "hook trial: landing and next jump cadence align on 60 Hz frames")
	for i in 30: heels.advance(0.05,0,-1)
	heels.advance(0.05,1,0)
	check(heels.hop_dx > 0 and heels.hop_dx < heels.points[Sleeve].radius*2, "short hop can reach narrow target")
	p.interrupt_for_defeat()
	check(heels.finished and not p.restraint_controls and not hud.hook_trial, "interruption restores world input")
	await process_frame
	body.take_off(&"footwear")
	body.take_off(&"ankle")
	p.apply_fitted_posture(p.Posture.STANDING, start_pos)
	p.marker.global_rotation = facing - deg_to_rad(18)
	p.dexterity = 4
	var strap = body.binding_at(Left)
	check(p.dexterity_at(Left)==4 and p.dexterity_at(Sleeve)==4, "hook contact gives no dexterity")
	strap.set_fit(0.67)
	check(not hook.available(p,Left), "hook cannot bypass durability threshold")
	strap.set_fit(0.65)
	check(hook.reaches(p,Left) and not hook.reaches(p,&"shoulder_right"),"left side")
	var plain := Slip.new(strap,p.dexterity_at(Left),3)
	right.set_fit(0.65)
	hud.get_node("BodyInspector")._select(Sleeve)
	var high := Trial.new()
	hook.mount_height = hook.Height.HIGH
	check(high.begin(p,hook), "enter high hook without selecting shoulder")
	check(not high.points[Sleeve].enabled and high.points[Left].enabled and high.points[&"shoulder_right"].enabled, "high hook leaves zipper inactive")
	high.x += high.pin.x - high.points[&"shoulder_right"].aim.x
	high.advance(0.001,0,0)
	check(high.finished and right.hook_assisted and not strap.hook_assisted, "side shift hits right shoulder without selecting it")
	hook._physics_process(0.01)
	check(right.hook_assisted, "assistance survives standing on opposite side within contact")
	if not high.finished: high._close()
	await _tap_release(hud, hook, right)
	p.apply_fitted_posture(p.Posture.CROUCHING, start_pos)
	hook.mount_height = hook.Height.MEDIUM
	await process_frame
	await process_frame
	check(hud.prompt_target==hook and hud.door_prompt.visible, "shoulder uses same prompt")
	tap(hud.door_prompt)
	var assist: Trial = hud.hook_trial
	check(assist != null and assist.points.size()==5,"tap starts unified trial")
	if not hud.hook_trial:
		quit(1)
		return
	assist.set_process(false)
	assist.lift = 0.0
	var shoulder := assist.points[Left]
	check(assist.points[Sleeve].enabled and shoulder.enabled and assist.points[&"shoulder_right"].enabled, "all three eligible together")
	var low_radius: float = shoulder.radius
	p.dexterity = 8
	assist.advance(0.01, 0, 0)
	check(shoulder.radius > low_radius, "live dexterity increases radius")
	p.dexterity = 4
	assist.advance(0.01,0,0)
	check(shoulder.radius > 4.6 and shoulder.radius < 6.8, "shoulder radius follows strap and dexterity")
	var outside := assist.pin + Vector2(shoulder.radius+0.1,0)
	check(not shoulder.hit(assist.pin,outside,outside), "outside strap misses")
	check(shoulder.hit(assist.pin,outside,assist.pin+Vector2(shoulder.radius-0.1,0)), "inside strap hits")
	await capture("hook-shoulder")
	center = assist.pin
	assist.x += center.x-shoulder.aim.x
	assist.advance(0.0,0,0)
	check(not assist.finished and shoulder.aim.y < center.y-shoulder.radius, "shoulder above medium hook when standing")
	for i in 40:
		if assist.finished: break
		# Follow the visible shoulder as it drifts during the descent.
		var drift := center.x - shoulder.aim.x
		assist.advance(0.016,signf(drift) if absf(drift) > 1.5 else 0.0,-1)
	check(assist.finished and strap.hook_assisted and not right.hook_assisted and assist.lift < -0.65, "crouching engages left shoulder in the same view")
	await create_timer(0.55,true).timeout
	check(p.dexterity_at(Left)==4 and strap.allows(Method.SLIP,4), "assist keeps original dexterity and gate")
	var easier := Slip.new(strap,p.dexterity_at(Left),3)
	check(easier.hold_seconds < plain.hold_seconds and easier.green.y-easier.green.x > plain.green.y-plain.green.x and easier.drive_speed < plain.drive_speed, "assist difficulty")
	var baseline := Slip.damage_for(Slip.Grade.CLEAN,strap,p.dexterity_at(Left))
	var before: float = strap.slip_durability
	body.resolve_escape(Left,Method.SLIP,p.struggle_strength_at,p.dexterity_at,null,Slip.Grade.CLEAN)
	check(is_equal_approx(before-strap.slip_durability,baseline*2), "double stroke")
	strap.set_fit(0.5)
	var elapsed: float = body.advance_loose_escape(Left,Method.SLIP,p.struggle_strength_at,p.dexterity_at,0.1,false,true)
	var boosted: float = strap.slip_durability
	strap.set_fit(0.5)
	p.position += hook.inward*32
	hook._physics_process(0.01)
	check(not strap.hook_assisted, "leave hook clears assistance")
	p.position -= hook.inward*32
	body.advance_loose_escape(Left,Method.SLIP,p.struggle_strength_at,p.dexterity_at,elapsed*2,false,true)
	check(is_equal_approx(boosted,strap.slip_durability),"double channel speed")
	p.apply_fitted_posture(p.Posture.STANDING, start_pos)
	hook.mount_height = original_height
	check(hook.attach(p,Left), "reattach before save")
	check(body.open_zipper(Sleeve) and body.is_worn(Sleeve), "upper band delays zipper release")
	var data = State.capture(current_scene)
	check(slots._can_restore(data) and slots.load_run(self,data),"save pending zipper")
	await scene_changed
	p = current_scene.player
	body = p.body
	check(body.binding_at(Left).hook_assisted and p.hook_sources[0].mount_height == original_height, "same hook restored")
	check(body.binding_at(Sleeve).zipper_open and not body.binding_at(Upper).allows(Method.SLIP,20),"saved zipper and strap")
	body.apply_tool(Upper,Method.CUT,1.0)
	check(not body.is_worn(Sleeve) and not body.is_worn(Wrist) and not body.is_worn(Left),"delayed whole release")
	var history = current_scene.get_node("Overlay/Location").event_log.entries
	check(history[-2].words == "切断了大臂加固带" and history.back().words == "加固单手套随之脱落",
			"sleeve: cut and linked release are separate results")
	body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	check(body.open_zipper(Sleeve) and not body.is_worn(Sleeve),"plain release")
	await _check_trial_messages()
	await _check_shoulders(slots)
	await _check_pulls(slots)
	await _check_wear(slots)
	await _check_core_pull(slots)
	await _check_new_sites(slots)
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("HOOK ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))

func _check_wear(slots) -> void:
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var hook = p.hook_sources[0]
	var cart = p.hook_sources[3]
	for roll in [0,24,25,79,80,99]:
		hook.configure_quality(roll)
		check(hook.remaining == (80 if roll < 25 else (130 if roll < 80 else 200)), "wear: grade boundaries")
	check(cart.remaining == 130,"wear: cart standard")
	var at: Vector2 = hook.global_position + hook.inward*13
	p.apply_fitted_posture(p.Posture.STANDING, at)
	p.marker.global_rotation = Vector2.UP.angle_to(-hook.inward)
	p.body.equip_binding(&"mouth",Binding.Kind.BALL_GAG)
	var item = p.body.binding_at(&"mouth")
	item.set_fit(0.45)
	var cues := []
	p.noise_made.connect(func(cue,_point): cues.append(cue))
	check(hook.attach(p,&"mouth") and hook.remaining == 198,"wear: catch")
	hook.release()
	check(hook.remaining == 198 and not item.hook_assisted,"wear: voluntary release")
	check(hook.attach(p,&"mouth"),"wear: effort catch")
	var prior: float = item.max_durability
	p.body.advance_loose_escape(&"mouth",Method.STRUGGLE,p.struggle_strength_at,p.dexterity_at,0.12,false,true)
	check(item.max_durability < prior and is_equal_approx(hook.remaining,196.0-(prior-item.max_durability)*0.4),"wear: actual struggle loss")
	prior = item.slip_durability
	var budget: float = hook.remaining
	p.body.advance_loose_escape(&"mouth",Method.SLIP,p.struggle_strength_at,p.dexterity_at,0.12,false,true)
	check(item.slip_durability < prior and is_equal_approx(hook.remaining,budget-(prior-item.slip_durability)*0.3),"wear: actual slip loss")
	hook.release()
	hook.remaining = 2.1
	check(hook.attach(p,&"mouth"),"wear: last use")
	var before: float = item.slip_durability
	p.body.advance_loose_escape(&"mouth",Method.SLIP,p.struggle_strength_at,p.dexterity_at,0.5,false,true)
	check(item.slip_durability < before and hook.remaining == 0 and not item.hook_assisted,"wear: damage before break")
	check(p.posture != p.Posture.STANDING and cues == [p.NoiseCue.HOOK_BREAK],"wear: one medium impact and fall")
	check(not hook.attach(p,&"mouth",true) and not hook.can_use(p),"wear: broken unusable")
	cues.clear()
	p.apply_fitted_posture(p.Posture.SITTING,cart.global_position + cart.inward*12)
	cart.spend(p,130)
	check(p.posture == p.Posture.SITTING and cues == [p.NoiseCue.HOOK_BREAK],"wear: no seated fall")
	var other = p.hook_sources[1]
	p.apply_fitted_posture(p.Posture.STANDING,other.global_position+other.inward*13)
	p.marker.global_rotation = Vector2.UP.angle_to(-other.inward)
	check(other.attach(p,&"mouth"),"wear: attach before a regular fall")
	var pre_fall: float = other.remaining
	p._lose_balance()
	check(other.remaining == pre_fall-20,"wear: fall cost once")
	other.release()
	other.spend(p, 7.25)
	var saved: float = other.remaining
	var pos: Vector2 = hook.position
	current_scene.reset_after_custody()
	check(hook.position == pos and hook.remaining == 0 and other.remaining == saved,"wear: custody preserves wear")
	var data = State.capture(current_scene)
	if not slots.load_run(self,data):
		check(false,"wear: reload")
		return
	await scene_changed
	await physics_frame
	var hooks = current_scene.player.hook_sources
	check(hooks[0].remaining == 0 and hooks[0].position == pos and hooks[1].remaining == saved and hooks[3].remaining == 0,"wear: saved hooks")

func _check_core_pull(slots) -> void:
	const Core := Binding.PLUG_CORE
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var hook = p.hook_sources[0]
	var at: Vector2 = hook.global_position + hook.inward * 13
	p.apply_fitted_posture(p.Posture.STANDING,at)
	p.body.equip_binding(&"mouth",Binding.Kind.MOUTH_PLUG)
	var core = p.body.binding_at(Core)
	var durability: float = core.durability
	p.marker.global_rotation = Vector2.DOWN.angle_to(-hook.inward)
	check(not hook.available(p,Core),"core: rear approach")
	p.marker.global_rotation += PI
	check(not p.hook_sources[3].available(p,Core),"core: distant cart")
	var original_height: int = hook.mount_height
	hook.mount_height = hook.Height.LOW
	check(not hook.available(p,Core),"core: low hook out of standing reach")
	hook.mount_height = original_height
	check(p.body.add_lock(&"mouth") and hook.available(p,Core),"core: locked plug permits hook")
	var hud = current_scene.get_node("Overlay/Location")
	var initial_wear: float = hook.remaining
	check(hook.first_available(p)==Core and not hook.available(p,&"mouth"),"core: insert owns the shared face point")
	check(current_scene.interaction_slot(hook)==0 and current_scene._finish_interaction(hook,0,&"interact"),"core: normal use")
	var trial: Trial = hud.hook_trial
	if not trial or not trial.points.has(Core):
		check(false,"core: expected the hook trial")
		return
	check(not trial.back and not trial.points.has(&"mouth") and trial.points[Core].enabled,"core: single front socket")
	check(p.restraint_controls and not p.zipper_hook and hook.remaining==initial_wear,"core: no latch before alignment")
	trial._close()
	check(not p.restraint_controls and not p.zipper_hook and hook.remaining==initial_wear and p.body.is_worn(Core),"core: cancel without wear")
	p.body.equip_binding(&"eyes",Binding.Kind.BLINDFOLD)
	p.body.binding_at(&"eyes").set_fit(0.45)
	check(current_scene._finish_interaction(hook,0,&"interact"),"core: reopen trial")
	trial = hud.hook_trial
	if not trial or not trial.points.has(Core):
		check(false,"core: missing on retry")
		return
	check(trial.points.has(&"eyes") and trial.points[&"eyes"].enabled,"core: keep the independent eye target")
	var held = ["move_east","move_south","move_west","move_north"][roundi(hook.inward.angle()/(PI/2.0))]
	Input.action_press(held)
	for i in 150:
		if trial.finished: break
		var offset: Vector2 = trial.pin - trial.points[Core].aim
		trial.advance(0.025,clampf(offset.x/10.0,-1,1),clampf(-offset.y/6.0,-1,1))
	var caught_at: Vector2 = p.global_position
	for i in 15: p.advance_condition(1.0/60.0,true)
	Input.action_release(held)
	p.advance_condition(1.0/60.0,true)
	check(p.global_position==caught_at and hook.tension()==0.0,"core: held direction does not start pulling")
	check(trial.finished and p.zipper_hook==hook and not p.restraint_controls and not core.hook_assisted,"core: alignment latches without granting assistance")
	p.body.remove_binding(&"eyes")
	if not p.zipper_hook: return
	var strip = current_scene.get_node("Overlay/Location/BodyInspector").effects
	strip._refresh()
	strip._hover(strip.Id.THIN_HOOK,true)
	check(strip.caption.text.contains("口栓内件") and not strip.caption.text.contains("拉链"),"core: status identifies the attached piece")
	strip._hover(strip.Id.THIN_HOOK,false)
	hook.pull(hook.inward,0.05)
	check(hook.tension()>0 and hook.tension()<1 and core.durability==durability,"core: partial travel leaves durability intact")
	check(current_scene._finish_interaction(hook,hook.RELEASE_SLOT,&"interact") and not p.zipper_hook and p.body.is_worn(Core),"core: manual release")
	check(p.body.unlock(&"mouth") and hook.attach(p,Core),"core: reattach with unlocked plug")
	check(p.body.add_lock(&"mouth") and p.zipper_hook == hook,"core: relock keeps the line")
	if not p.zipper_hook: return
	hook.pull(hook.inward,0.08)
	var start: Vector2 = hook.pull_origin
	var wear: float = hook.remaining
	var before: float = hook.tension()
	var data = State.capture(current_scene)
	check(data.actor.wear[&"mouth"].has_lock,"core: save the locked outer piece")
	var invalid = data.duplicate(true)
	invalid.actor.wear[Core].has_lock = true
	check(not slots._can_restore(invalid),"core: reject a lock on the core itself")
	if not slots._can_restore(data) or not slots.load_run(self,data):
		check(false,"core: load a partial pull")
		return
	await scene_changed
	await physics_frame
	p = current_scene.player
	hook = p.hook_sources[0]
	check(p.zipper_hook==hook and hook.remaining==wear and is_equal_approx(hook.tension(),before),"core: restore travel without wear")
	if not p.zipper_hook: return
	var plug = p.body.binding_at(&"mouth")
	var outer_wear := Vector2(plug.durability,plug.slip_durability)
	var direction = ["move_east","move_south","move_west","move_north"][roundi(hook.inward.angle()/(PI/2.0))]
	Input.action_press(direction)
	for i in 30:
		p.advance_condition(1.0/60.0,true)
		if not p.zipper_hook: break
	Input.action_release(direction)
	check(not p.zipper_hook and not p.body.is_worn(Core) and plug.plug_open and p.body.trait_of("breathless") == 0,"core: short outward move releases only the core")
	check(p.body.binding_at(&"mouth")==plug and plug.has_lock and Vector2(plug.durability,plug.slip_durability)==outer_wear,"core: outer lock and wear intact")
	var anchor: Vector2 = hook.interaction_point()
	check(absf(p.global_position.distance_to(anchor)-start.distance_to(anchor)-2.0)<0.01,"core: actual radial travel")
	check(not State.capture(current_scene).actor.has("zipper"),"core: no stale latch")
	check(p.body.face_hook_exposed(&"mouth") and not p.body.face_hook_exposed(Core),"core: expose outer ring after removal")
	p.body.remove_binding(&"mouth")
	p.body.equip_binding(&"mouth",Binding.Kind.MOUTH_PLUG)
	p.apply_fitted_posture(p.Posture.STANDING,at)
	p.marker.global_rotation = Vector2.DOWN.angle_to(hook.inward)
	hook.quality = hook.MAGNETIC
	hook.remaining = 2.0
	check(hook.attach(p,Core),"core: magnetic hook")
	if p.zipper_hook: hook.pull(hook.inward,1.0)
	check(hook.remaining==1 and not p.body.is_worn(Core),"core: magnetic hook spends one use")
	p.body.remove_binding(&"mouth")
	p.body.equip_binding(&"mouth",Binding.Kind.MOUTH_PLUG)
	p.body.equip_binding(Binding.SUIT_FRONT,Binding.Kind.LATEX_SUIT_II)
	check(p.body.is_worn(Core) and p.body.sealed_suit and not hook.available(p,Core),"core: sealed cover")
	var panel = current_scene.get_node("Overlay/Location").console
	for point in [&"mouth",Core]:
		panel.sheet._select(point)
		check(panel.equipment_meta.text == panel.tr("先脱下拘束衣。"),"core: show cover before removal hint for %s" % point)

func _check_new_sites(slots) -> void:
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var body = p.body
	var hook = p.hook_sources[0]
	var at: Vector2 = hook.global_position + hook.inward * 13
	var rear := Vector2.DOWN.angle_to(-hook.inward)
	p.apply_fitted_posture(p.Posture.STANDING,at)
	body.primary_family = Binding.Family.LEATHER
	hook.mount_height = hook.Height.HIGH
	for kind in Binding.CHOICES_BY_SLOT[&"mouth"]:
		body.equip_binding(&"mouth",kind)
		p.marker.global_rotation = rear
		check(not hook.available(p,&"mouth"),"face: reject rear approach")
		p.marker.global_rotation = rear + PI
		if Binding.Traits.of(kind, "plug_socket"):
			body.remove_binding(Binding.PLUG_CORE)
		if kind == Binding.Kind.CLOTH_WAD:
			check(not hook.available(p,&"mouth"),"face: no tab on a wad")
		else:
			_catch_site(p,hook,&"mouth")
		body.remove_binding(&"mouth")
	body.equip_binding(&"mouth",Binding.Kind.HARNESS_GAG,true)
	body.equip_binding(Binding.MUZZLE)
	body.binding_at(Binding.MUZZLE).set_fit(0.45)
	check(not hook.available(p,&"mouth"),"face: cover hides the harness")
	_catch_site(p,hook,Binding.MUZZLE)
	body.remove_binding(Binding.MUZZLE)
	_catch_site(p,hook,&"mouth")
	body.remove_binding(&"mouth")
	body.equip_binding(&"eyes",Binding.Kind.BLINDFOLD)
	check(not hook.available(p,&"eyes"),"face: tight blindfold cannot slip")
	body.binding_at(&"eyes").set_fit(0.45)
	hook.mount_height = hook.Height.LOW
	check(not hook.available(p,&"eyes"),"face: low hook out of standing reach")
	p.apply_fitted_posture(p.Posture.CROUCHING,at)
	_catch_site(p,hook,&"eyes")
	body.remove_binding(&"eyes")
	p.apply_fitted_posture(p.Posture.STANDING,at)
	for family in [Binding.Family.LEATHER, Binding.Family.ROPE]:
		hook.configure_quality(80)
		body.primary_family = family
		for site in Binding.LEG_HOOKS: body.equip_binding(site)
		for site in Binding.LEG_HOOKS:
			hook.mount_height = hook.Height.MEDIUM if site in body.THIGH_SITES else hook.Height.LOW
			p.marker.global_rotation = rear
			check(not hook.available(p,site), "legs: no rear point " + str(site))
			p.marker.global_rotation = rear + PI
			_catch_site(p,hook,site)
		for site in Binding.LEG_HOOKS: body.take_off(site)
		hook.mount_height = hook.Height.MEDIUM
		var arms := [&"wrist", &"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm"]
		for site in arms: body.equip_binding(site)
		p.marker.global_rotation = rear
		for side in [-1,1]:
			var along := Vector2(hook.inward.y, -hook.inward.x)
			p.apply_fitted_posture(p.Posture.STANDING,at + side * along * 4)
			var entry := Trial.new()
			if entry.begin(p,hook):
				check(is_equal_approx((entry.x-entry.pin.x)*side,81.0), "arms: quarter-width approach from either wall side")
				var origin := entry.x
				entry.advance(0.016,-side,0)
				check(not entry.finished and (entry.x-origin)*side < 0, "arms: steer toward hook")
				entry._close()
			else:
				entry.free()
				check(false, "arms: approach within reach")
		p.apply_fitted_posture(p.Posture.STANDING,at)
		for site in arms:
			p.marker.global_rotation = rear + PI
			check(not hook.available(p,site), "arms: reject wrong side " + str(site))
			p.marker.global_rotation = rear
			_catch_site(p,hook,site)
		for site in arms: body.take_off(site)
	for method in Binding.Upper.Back.values():
		check(body.equip_upper_rope(0,method), "arms: equip rope set")
		for site in [&"mid_upper_arm",&"above_elbow",&"below_elbow",&"mid_forearm",Binding.Upper.WRIST_SLOT]:
			if site == &"below_elbow" and method == Binding.Upper.Back.JAPANESE: continue
			if site == Binding.Upper.WRIST_SLOT and method == Binding.Upper.Back.PRAYER: hook.mount_height = hook.Height.HIGH
			_catch_site(p,hook,site)
			hook.mount_height = hook.Height.MEDIUM
		body.remove_upper_rope()
	body.equip_binding(&"wrist", Binding.Kind.HANDCUFFS)
	check(not hook.available(p,&"wrist"), "arms: no cuff assist")
	body.take_off(&"wrist")
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(Sleeve, Binding.Kind.REINFORCED_ARMBINDER)
	p.marker.global_rotation = rear
	hook.mount_height = hook.Height.MEDIUM
	for site in [Upper,Wrist]: _catch_site(p,hook,site)

func _catch_site(p, hook, site: StringName) -> void:
	var trial := Trial.new()
	if not trial.begin(p,hook):
		check(false,"assist: cannot open " + str(site))
		trial.free()
		return
	var target: Trial.Contact = trial.points[site]
	var item = p.body.binding_at(site)
	var base: float = p.body._struggle_factor(item)
	check(target.enabled and not target.zipper, "assist: active point " + str(site))
	# Find the reachable height before approaching sideways.
	for i in 201:
		trial.lift = i * 0.01 - 1.0
		trial._pose(0)
		if absf(target.aim.y - trial.pin.y) < target.radius * 0.5: break
	trial.x += trial.pin.x - target.aim.x
	trial.advance(0,0,0)
	check(trial.finished and item.hook_assisted and not p.zipper_hook, "assist: hit " + str(site))
	check(is_equal_approx(p.body._struggle_factor(item),base*2), "assist: struggle " + str(site))
	if not trial.finished: trial._close()
	hook.release()
	check(not item.hook_assisted, "assist: release " + str(site))

func _tap_release(hud, hook, strap) -> void:
	await process_frame
	await process_frame
	var stage = current_scene
	var p = stage.player
	var slot: int = stage.interaction_slot(hook)
	check(slot == hook.RELEASE_SLOT and not hook.can_use(p) and stage.interaction_slot(hook, true) < 0,
			"shoulder: only the primary release action is available")
	check(hud.prompt_target == hook and hud.door_prompt.is_visible_in_tree() and "脱钩" in hud.door_prompt.text and
			not stage.needs_hold(hook, slot), "shoulder: immediate release prompt even with the other shoulder available")
	check(not stage._finish_interaction(p.hook_sources[1], slot, &"interact") and not stage._finish_interaction(hook, 0, &"interact")
			and strap.hook_assisted and not hud.hook_trial, "shoulder: wrong fixture and stale catch rejected")
	var durability: float = strap.slip_durability
	await capture("hook-caught")
	var history = hud.event_log.entries
	var before: int = history.size()
	tap(hud.door_prompt)
	check(not strap.hook_assisted and strap.slip_durability == durability and p.body.binding_at(&"shoulder_right") == strap and
			not hud.hook_trial and hook.can_use(p), "shoulder: tap clears assistance without slipping or starting a trial")
	tap(hud.door_prompt)
	check(not hud.hook_trial and not stage._finish_interaction(hook, slot, &"interact") and
			history.size() == before + 1 and history.back().cue == &"release", "shoulder: stale release neither repeats nor reopens the trial")
	await process_frame
	await process_frame
	check(hud.prompt_target == hook and "使用挂钩" in hud.door_prompt.text, "shoulder: normal prompt returns")
	await capture("hook-released")
	tap(hud.door_prompt)
	check(hud.hook_trial != null, "shoulder: fresh tap starts the next trial")
	if hud.hook_trial: hud.hook_trial._close()

func _check_trial_messages() -> void:
	var hud = current_scene.get_node("Overlay/Location")
	var p = current_scene.player
	var log_panel = hud.event_log
	var trial = hud.get_node("StruggleTrial")
	p.body.equip_binding(&"ankle")
	check(p.escape.start(&"ankle",Method.STRUGGLE), "open live trial with event feed")
	await process_frame
	p.action_reported.emit("体力恢复", &"info")
	check(trial.shade.visible and log_panel.list.get_parent() == trial.shade and log_panel.list.is_visible_in_tree(), "live struggle events over shade")
	await capture("struggle-events")
	if trial.shade.visible: trial._close()
	check(log_panel.list.get_parent() == log_panel, "restore struggle event feed")
	var pick = preload("res://factory/lockpick_trial.gd").begin(p,p.body.binding_at(&"ankle"),1.0,func(_result): pass,&"ankle")
	p.action_reported.emit("开始撬锁", &"info")
	check(log_panel.list.get_parent() == pick and log_panel.list.is_visible_in_tree(), "live lockpick events over veil")
	await capture("pick-events")
	pick._cancel()
	check(log_panel.list.get_parent() == log_panel and not paused, "restore lockpick event feed")
	p.body.take_off(&"ankle")
	await process_frame
	var fall = current_scene.get_node("Overlay/FallHUD")
	p.balance.accumulate(0, p.fall_limit(), 1.0, p.fall_limit() * 2.0)
	check(fall.intro.visible and log_panel.z_index > fall.z_index, "fall intro keeps events visible")
	p.balance.clear()
	fall._process(0)
	check(not paused and log_panel.z_index == 0, "fall intro restores event depth")

func _catch_shoulder(p, hook, rear: bool, slot: StringName, label: String) -> void:
	p.marker.global_rotation = (Vector2.DOWN if rear else Vector2.UP).angle_to(-hook.inward)
	check(current_scene.interaction_target() == hook, label + " map prompt")
	var hud = current_scene.get_node("Overlay/Location")
	if not current_scene._finish_interaction(hook, 0, &"interact"):
		check(false, label + " normal interaction")
		return
	var trial: Trial = hud.hook_trial
	trial.set_process(false)
	check(trial.back == rear and trial.portrait.figure.visible != rear, label + " correct facing")
	check(trial.points.has(Sleeve) == (rear and p.body.is_worn(Sleeve)), label + " rear zipper only")
	if not trial.points.has(slot):
		check(false, label + " missing shoulder")
		trial._close()
		return
	var target := trial.points[slot]
	check(target.enabled and not target.zipper and target.radius > 3.0, label + " usable assist circle")
	if trial.points.has(Left) and trial.points.has(&"shoulder_right"):
		check((trial.points[Left].aim.x < trial.points[&"shoulder_right"].aim.x) == rear, label + " anatomical sides")
	if label in ["rope-0-0-front","rope-1-2-back","strap-front"]:
		await capture(label)
	# Retain slip eligibility through the largest dexterity penalty.
	var prior_dex: int = p.dexterity
	p.dexterity = 10
	var old: float = p.pleasure.value
	p.pleasure.value = 50
	trial.advance(0.95,0,0)
	var base := target.aim.x - (trial.x - 265 + target.anchor.x)
	check(absf(base) > 4, label + " hook sway without input")
	for value in [75,99,50,0]:
		p.pleasure.value = value
		trial.advance(0,0,0)
		var dx := target.aim.x - (trial.x - 265 + target.anchor.x)
		check(absf(dx - base * (1.0 + maxf(value - 50,0)/50)) < 0.001, label + " live gain %d" % value)
		check(target.aim.is_equal_approx(trial.portrait.get_transform() * target.anchor), label + " ring on moving portrait")
	p.pleasure.value = old
	p.dexterity = prior_dex
	# Move across clear of the other shoulder, then lower onto the pin.
	trial.lift = 1.0
	trial.advance(0,0,0)
	trial.x += trial.pin.x - target.aim.x
	trial.advance(0,0,0)
	for i in 90:
		if trial.finished: break
		var drift := trial.pin.x - target.aim.x
		trial.advance(0.016, clampf(drift / 4.0, -1, 1), -1)
	check(trial.finished and p.body.binding_at(slot).hook_assisted and not p.zipper_hook, label + " catch intended shoulder")
	if not trial.finished: trial._close()

func _check_shoulders(slots) -> void:
	var p = current_scene.player
	var body = p.body
	var hook = p.hook_sources[0]
	hook.remaining = hook.CAPACITY[hook.quality]
	var height: int = hook.mount_height
	var at: Vector2 = hook.global_position + hook.inward * 13
	p.dexterity = 0
	p.stamina = p.stamina_limit
	hook.mount_height = hook.Height.MEDIUM
	for kind in [Binding.Kind.ARMBINDER, Binding.Kind.REINFORCED_ARMBINDER]:
		body.equip_binding(Sleeve,kind)
		body.binding_at(Left).set_fit(0.5)
		p.apply_fitted_posture(p.Posture.SITTING,at)
		await _catch_shoulder(p,hook,false,Left,"strap-front")
		var strap = body.binding_at(Left)
		body.take_off(Sleeve)
		check(not strap.hook_assisted, "removing sleeve clears attached strap")
	body.primary_family = Binding.Family.ROPE
	p.dexterity = 4
	for front in Binding.Upper.Front.values():
		hook.remaining = hook.CAPACITY[hook.quality]
		for rear in Binding.Upper.Back.values():
			var label := "rope-%d-%d-" % [front,rear]
			check(body.equip_upper_rope(front,rear,2+rear), label + " equip")
			p.apply_fitted_posture(p.Posture.STANDING,at)
			hook.mount_height = hook.Height.HIGH
			check(hook.can_use(p) and not body.binding_at(Left).allows(Method.SLIP,4), label + " tight ropes support struggle only")
			var factor: float = body._struggle_factor(body.binding_at(Left))
			check(hook.attach(p,Left) and body._struggle_factor(body.binding_at(Left)) == 2.0 * factor, label + " double struggle damage")
			hook.release()
			var left = body.binding_at(Left)
			var right = body.binding_at(&"shoulder_right")
			left.set_fit(0.60)
			right.set_fit(0.60)
			var plain := Slip.new(left,p.dexterity_at(Left),3)
			await _catch_shoulder(p,hook,false,Left,label+"front")
			var easier := Slip.new(left,p.dexterity_at(Left),3)
			check(not right.hook_assisted and easier.hold_seconds < plain.hold_seconds, label + " only one side easier")
			var before: float = left.slip_durability
			var normal := Slip.damage_for(Slip.Grade.CLEAN,left,p.dexterity_at(Left),body._escape_divisor(body.occupied_neighbors(Left,Method.SLIP)))
			body.resolve_escape(Left,Method.SLIP,p.struggle_strength_at,p.dexterity_at,null,Slip.Grade.CLEAN)
			check(is_equal_approx(before-left.slip_durability,normal*2), label + " double slip damage")
			hook.release()
			hook.mount_height = hook.Height.MEDIUM
			p.apply_fitted_posture(p.Posture.SITTING,at)
			await _catch_shoulder(p,hook,true,&"shoulder_right",label+"back")
			check(not left.hook_assisted, label + " independent sides")
			body.remove_upper_rope()
			check(not right.hook_assisted and not hook.can_use(p), label + " removal")
			await process_frame
	body.equip_upper_rope(0,1,2,0.5)
	body.take_off(Left)
	var cart = p.hook_sources[3]
	p.apply_fitted_posture(p.Posture.CROUCHING,cart.global_position+cart.inward*12)
	await _catch_shoulder(p,cart,false,&"shoulder_right","single shoulder on low hook")
	cart.release()
	hook.mount_height = height
	p.apply_fitted_posture(p.Posture.STANDING,at)
	await _catch_shoulder(p,hook,true,&"shoulder_right","remaining shoulder")
	var data = State.capture(current_scene)
	if slots._can_restore(data) and slots.load_run(self,data):
		await scene_changed
		p = current_scene.player
		body = p.body
		hook = p.hook_sources[0]
		check(not body.is_worn(Left) and body.binding_at(&"shoulder_right").hook_assisted, "restore partial rope assist")
	else:
		check(false, "restore partial rope save")
	p.position += hook.inward*32
	hook._physics_process(0.01)
	check(not body.binding_at(&"shoulder_right").hook_assisted, "departing clears rope assist")
	body.remove_upper_rope()
	body.primary_family = Binding.Family.LEATHER

func _check_pulls(slots) -> void:
	var p = current_scene.player
	p.body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	p.strength = 0
	for cart in p.hook_sources.slice(3):
		var at: Vector2 = cart.global_position + cart.inward * 12.0
		for side in [-1,1]:
			p.marker.global_rotation = Vector2.DOWN.angle_to(-cart.inward)
			p.apply_fitted_posture(p.Posture.SITTING,at)
			check(p.marker.fit_center(p.posture, at, p.marker.global_rotation, false) != Vector2.INF, "clear cart approach")
			check(current_scene.interaction_target() == cart and cart.attach(p,Sleeve), "cart reachable through normal interaction")
			var direction: Vector2 = cart.inward.orthogonal() * side
			var action: String = "move_east" if direction.x > 0.5 else ("move_west" if direction.x < -0.5 else ("move_north" if direction.y < 0 else "move_south"))
			Input.action_press(action)
			for frame in 16:
				if not p.zipper_hook: break
				p._update_motion(1.0/60)
			Input.action_release(action)
			check(not p.body.is_worn(Sleeve) and not p.zipper_hook and absf((p.position-at).dot(direction)-3.0)<0.01, "lateral travel at cart %s side %s" % [cart.position,side])
			cart.release()
			p.body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	var hook = p.hook_sources[3]
	hook.configure_quality(25)
	var foot: Vector2 = hook.global_position + hook.inward * 12.0
	var facing := Vector2.DOWN.angle_to(-hook.inward)
	p.stamina = p.stamina_limit
	p.body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	p.apply_fitted_posture(p.Posture.SITTING, foot)
	p.marker.global_rotation = facing
	check(hook.mount_height == hook.Height.LOW and current_scene.interaction_target() == hook, "seated cart interaction")
	p.body.equip_binding(&"sole")
	p.balance.clear()
	var seated := Trial.new()
	check(p.body.forefoot_binding_count > 0, "seated trial with bound feet")
	if not seated.begin(p,hook):
		check(false, "seated hook entry")
		seated.free()
		return
	seated.set_process(false)
	var seated_origin := seated.x
	for i in 35: seated.advance(0.016,1,1)
	check(not seated._hopping and seated.x > seated_origin and p.stamina < p.stamina_limit, "seated scoot spends stamina without hopping")
	p.stamina = 0.1
	for i in 35: seated.advance(0.016,-1,0)
	check(p.exhausted and not seated.finished and p.posture == p.Posture.SITTING and not p.balance.checking() and p.balance.added == 0, "seated exhaustion does not trigger fall")
	seated._close()
	p.body.take_off(&"sole")
	p.stamina = p.stamina_limit
	var low := Trial.new()
	if not low.begin(p,hook):
		check(false, "low trial starts")
		low.free()
		return
	low.set_process(false)
	low.lift = 0.0
	low.advance(0.0,0,0)
	var zip := low.points[Sleeve]
	low.x += low.pin.x - zip.aim.x
	low.advance(0.01,0,0)
	for i in 50:
		if low.finished: break
		low.advance(0.016,0,-1)
	check(low.finished and p.zipper_hook == hook, "downstroke catches low cart hook")
	if not low.finished: low._close()
	p.strength = 9
	hook.pull(hook.inward, 0.5)
	check(p.position == foot, "low hook refuses forward movement")
	hook.pull(hook.inward.orthogonal(), 0.1)
	check(p.position.distance_to(foot) > 1 and p.zipper_hook == hook, "small lateral travel")
	p.marker.global_rotation += PI
	var data = State.capture(current_scene)
	var saved_wear: float = hook.remaining
	var held = p.body.binding_at(Sleeve)
	var at_half: Vector2 = p.position
	var turned: float = p.marker.global_rotation
	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_E
	for down in [true, false]:
		key_event.pressed = down
		root.push_input(key_event, true)
	check(not p.zipper_hook and not held.zipper_open and p.body.binding_at(Sleeve) == held and
			p.position == at_half and p.posture == p.Posture.SITTING and p.marker.global_rotation == turned,
			"E: release a turned half-pull in place without opening the sleeve")
	check(not State.capture(current_scene).actor.has("zipper"), "manual release clears saved zipper")
	var bad = data.duplicate(true)
	bad.actor.zipper.origin = Vector2.INF
	check(not slots._can_restore(bad), "reject invalid pull origin")
	check(slots._can_restore(data) and slots.load_run(self,data),"save turned latch")
	await scene_changed
	p = current_scene.player
	hook = p.hook_sources[3]
	check(p.zipper_hook == hook and is_equal_approx(hook.tension(),0.5), "load low hook and partial travel")
	var field = current_scene.get_node("Overlay/Location").ui_sounds.field
	check(hook.remaining == saved_wear, "wear: restoring a latch is free")
	check(not hook._feedback, "restoring a latch is silent and skips the catch effect")
	var history = current_scene.get_node("Overlay/Location").event_log.entries
	var count: int = history.size()
	var sounds := []
	field.requested.connect(func(): sounds.append(true))
	if p.zipper_hook: hook.pull(hook.inward.orthogonal(), 0.12)
	check(hook._feedback.cue == hook.Feedback.Cue.SLIDE and field.pending == field.Slide, "lateral pull plays slider cue")
	check(sounds.size() == 1 and history.size() == count + 1 and history.back().words == "拉开了拉链，单手套脱落",
			"sleeve: one normal release message and sound")
	check(hook.remaining == saved_wear - 25, "wear: normal zipper")
	check(not p.zipper_hook and not p.body.is_worn(Sleeve), "low sideways pull opens sleeve")
	p.body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	p.marker.global_rotation = facing
	p.apply_fitted_posture(p.Posture.SITTING,foot)
	check(hook.attach(p,Sleeve), "catch from seated again")
	p.set_posture(p.Posture.STANDING)
	check(p.posture_target >= 0 and current_scene.interaction_slot(hook) < 0 and
			not current_scene._finish_interaction(hook, hook.RELEASE_SLOT, &"interact"), "rise blocks a late release request")
	for i in 180:
		if p.posture_target < 0: break
		p._update_motion(0.05)
	check(not p.zipper_hook and not p.body.is_worn(Sleeve) and p.posture == p.Posture.STANDING, "low seated to standing normal release")
	p.body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	p.apply_fitted_posture(p.Posture.SITTING,foot)
	# Fresh fixture for the two independent forced openings.
	hook.configure_quality(25)
	check(hook.attach(p,Sleeve), "catch for force")
	check(hook._feedback.cue == hook.Feedback.Cue.CATCH, "catch pulse before pull")
	p.strength = 10
	hook.pull(hook.inward,1.0)
	check(p.zipper_hook == hook and is_equal_approx(hook.tension(),0.5), "strength ten slow half step")
	p.pleasure.value = 55
	hook.pull(hook.inward,1.1)
	check(p.zipper_hook == hook and is_equal_approx(hook.tension(),0.5), "strength penalty stops force")
	p.pleasure.value = 0
	sounds.clear()
	count = history.size()
	hook.pull(hook.inward,1.1)
	check(hook.remaining == 78, "wear: catch plus forced zipper")
	check(not p.zipper_hook and not p.body.is_worn(Sleeve) and p.posture == p.Posture.SITTING, "forced snap seated")
	check(hook._feedback.cue == hook.Feedback.Cue.SNAP and field.pending == field.Snap, "forced pull plays snap cue")
	check(sounds.size() == 1 and history.size() == count + 1 and history.back().words == "拉链崩开，单手套脱落",
			"sleeve: one forced release message and sound")
	hook._feedback._process(0.6)
	check(not hook._feedback.visible and not hook._feedback.is_processing(), "snap effect stops")
	p.body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	p.apply_fitted_posture(p.Posture.SITTING, foot)
	check(hook.attach(p,Sleeve), "catch before forced rise")
	var axis: Vector2 = hook.inward
	var key: String = "move_east" if axis.x > 0.5 else ("move_west" if axis.x < -0.5 else ("move_north" if axis.y < 0 else "move_south"))
	Input.action_press(key)
	for frame in 20: p._update_motion(0.05)
	check(p.zipper_hook == hook and absf(hook.tension()-0.5)<0.005, "held direction starts slow force step")
	p.set_posture(p.Posture.STANDING)
	for frame in 180:
		if p.posture_target < 0: break
		p._update_motion(0.05)
	Input.action_release(key)
	check(not p.zipper_hook and not p.body.is_worn(Sleeve) and p.posture == p.Posture.SITTING and p.bounce_left > 0, "sustained force on rise snaps and falls")
	p.body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	p.marker.global_rotation = facing
	p.apply_fitted_posture(p.Posture.SITTING, foot)
	check(hook.attach(p,Sleeve), "miracle: catch zipper before transformation")
	var sleeve = p.body.binding_at(Sleeve)
	current_scene.miracle.transform_now(true)
	check(not p.zipper_hook and not hook.can_use(p) and not hook.attach(p,Sleeve,true), "miracle: free movement and no hidden zipper attachment")
	current_scene.miracle.finish()
	check(p.body.binding_at(Sleeve) == sleeve and not sleeve.zipper_open, "miracle: release does not unzip")
	check(hook.attach(p,Sleeve), "attach before relock")
	p.body.add_lock(Sleeve)
	hook._physics_process(0.01)
	check(not p.zipper_hook and not p.body.binding_at(Sleeve).zipper_open, "lock cancels tether")
	check(hook._feedback.cue == hook.Feedback.Cue.CATCH, "relocking does not play a release effect")
