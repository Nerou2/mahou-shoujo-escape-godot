extends "res://tools/touch_input.gd"

const State = preload("res://factory/run_state.gd")
const Method = State.Binding.Method
const Guide = preload("res://factory/guide_catalog.gd")
var checks := 0
var errors := 0

# Rewind one draw so the real contact path consumes the requested outcome.
# Select a normal contact when testing the original attack branches.
static func normal_drone_hit(player) -> void:
	var rng = player.hypnosis._rng
	while true:
		var state: int = rng.state
		if rng.randi_range(0, 99) >= 15:
			rng.state = state
			return

func next_plate(traps, kind: int) -> Variant:
	for i in 256:
		var state: int = traps.contact_rng.state
		if traps._roll_kind() == kind:
			traps.contact_rng.state = state
			for key in traps.plates:
				if not traps.spent.has(key) and not traps.hypnosis_cells.has(key): return key
			break
	return null

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Touch: " + label)

func _initialize() -> void:
	run.call_deferred()

func check_copy(s, hud) -> void:
	var mobile := str(Guide.entries(Guide.Page.HELP, true)) + str(Guide.entries(Guide.Page.SPELLS, true))
	for key in ["按 E", "按住 E", "按住 S", "Tab", "F1", "按 C", "键盘", "手柄", "快捷键", "数字键", "滚轮", "鼠标", "Esc", "按 H", "按 M"]:
		check(not mobile.contains(key), "mobile help excludes " + key)
	check(mobile.contains("双指") and mobile.contains("长按") and mobile.contains("左上角"), "touch help gestures")
	var desktop := str(Guide.entries(Guide.Page.HELP, false))
	check(desktop.contains("按住 E") and desktop.contains("按 Tab"), "desktop guide retains bindings")
	var device = s.get_node("InputDevice")
	check(device.interaction_hint("移到身侧", true, true) == "长按　移到身侧", "touch alternate hold")
	var items = hud.get_node("InventoryBar")
	check(items.shortcut.text.is_empty() and not items.action_keys[items.transfer].visible and not items.action_keys[items.discard].visible and items.transfer.text=="换位" and items.discard.text=="丢弃" and
		items.shortcut.accessibility_name=="切换道具栏" and items.transfer.accessibility_name=="换位" and items.discard.accessibility_name=="丢弃", "touch inventory labels without keycaps")
	var techniques = hud.get_node("TechniqueBar")
	check(techniques.punch.text=="近身打" and techniques.kick.text=="飞踢", "touch techniques")
	var magic = hud.get_node("MagicHUD")
	check(magic.readouts[s.player.BOLT].shortcut.text.is_empty() and magic.bolt.accessibility_description.contains("左上角"), "spell drag handle")
	check(s.minimap.device.using_touch and s.overview.device.using_touch, "map input matches HUD")

func check_detail(s) -> void:
	var survey = s.perception
	for i in survey.findings.size():
		var world: Vector2 = survey.anchor_for(survey.findings[i])
		if world == Vector2.INF or survey.scene_at(world) != i: continue
		var at: Vector2 = s.get_canvas_transform() * world
		if not root.get_visible_rect().has_point(at): continue
		finger(0,at,true)
		if s._tap_detail != i:
			finger(0,at,false,true)
			continue
		drag(0,at+Vector2(9,0))
		check(s._tap_detail==i and s.player.movement_stick()==Vector2.ZERO,"tap tolerates finger drift")
		finger(0,at,false,true)
		check(s._tap_detail==-1 and survey.selected==-1,"cancel does not inspect")
		finger(0,at,true)
		drag(0,at+Vector2(9,0))
		finger(0,at,false)
		check(survey.selected==i,"tap inspects after drift")
		survey.close_detail()
		finger(0,at,true)
		drag(0,at+Vector2(58,0))
		check(s._tap_detail==-1 and s.player.movement_stick().x>0,"drag moves instead of inspecting")
		finger(0,at,false)
		check(survey.selected==-1,"drag release does not inspect")
		return
	check(false,"visible detail fixture")

func check_grip(s,hud) -> void:
	var p = s.player
	for slot in p.body._worn.keys():
		p.body.unlock(slot)
		p.body.take_off(slot)
	var door = s.cell_gate
	door.unlock()
	p.global_position = door.interaction_point() + door.face_normal()*12
	p.marker.global_rotation = door.global_rotation
	p.force_update_transform()
	await physics_frame
	s.camera.reset_smoothing()
	s.camera.force_update_scroll()
	await process_frame
	await process_frame
	check(hud.prompt_target==door and hud.door_prompt.visible,"door prompt in reach")
	check(hud.door_prompt.text=="打开", "touch quick-open label")
	var at := Vector2(380,335)
	var along := Vector2.RIGHT.rotated(door.global_rotation)
	tap(hud.door_prompt)
	check(door.is_gripped(),"touch prompt grips door after lift")
	tap(hud.door_prompt)
	check(door.is_gripped(),"second tap before prompt refresh must not release the handle")
	finger(0,at,true)
	drag(0,at+along*80)
	check(door.is_gripped() and p.movement_stick().is_equal_approx(along),"tap then move keeps grip")
	finger(0,at,false)
	await process_frame
	check(hud.door_prompt.text=="松开把手", "touch release label")
	tap(hud.door_prompt)
	check(not door.is_gripped(),"release before second grip")
	tap(hud.door_prompt)
	check(not door.is_gripped(),"second release tap must not grab the handle again")
	await process_frame
	var prompt: Vector2 = hud.door_prompt.get_global_rect().get_center()
	finger(3,at,true)
	finger(0,prompt,true)
	finger(0,prompt,false)
	check(door.is_gripped() and not p.pointer_steering,"grip with second finger leaves the stick in control")
	finger(3,at,false)
	await process_frame
	tap(hud.door_prompt)
	check(not door.is_gripped(),"release second-finger grip")
	await process_frame
	# Same-contact dragging and a fresh stick stroke must never drive the door together.
	var grab_at: Vector2 = hud.door_prompt.get_global_rect().get_center()
	finger(0,grab_at,true)
	var motion := InputEventScreenDrag.new()
	motion.position = root.get_final_transform() * (grab_at+along*56)
	motion.relative = motion.position - root.get_final_transform() * grab_at
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	check(p.pointer_steering and s.walk_stick.contacts.is_empty(),"same finger drags handle directly")
	for tick in 12: p._update_motion(1.0/60)
	check(door.slide>0,"direct touch moves door")
	finger(0,grab_at+along*56,false)
	check(door.is_gripped() and not p.pointer_steering and not p._drag_goal.is_valid(),"lift ends only direct drag")
	finger(0,at,true)
	check(door.is_gripped(),"new touch does not release handle")
	drag(0,at+along*90)
	check(p.movement_stick().is_equal_approx(along),"grip uses floating stick")
	for tick in 90:
		p._update_motion(1.0/60)
		if door.opened: break
	finger(0,at,false)
	check(door.opened and door.is_gripped(),"stick opens door without losing grip")
	check(p.movement_stick()==Vector2.ZERO and not p.pointer_steering,"lift stops motion")
	finger(0,at,true)
	drag(0,at-along*7)
	finger(0,at,false,true)
	check(door.is_gripped() and not p.pointer_steering,"canceled touch keeps grip")
	await process_frame
	tap(hud.door_prompt)
	check(not door.is_gripped() and p.inventory.handle_slot<0,"prompt releases grip")
	var box = s.Fixture.new()
	box.prepare("toolbox",true)
	box.scale = Vector2.ONE * s.FIXTURE_SCALE
	# The corridor junction can spawn a patrol on the drawer's travel path.
	box.position = s.get_node("Floor").local_world("旧工具间",122,359)
	s.add_child(box)
	box.install_door()
	s.openables.append(box.door)
	for cell in s._cells_in(box.door.map_pointer_bounds().grow(2.0*box.door.HAND_REACH)):
		cell.openables.append(box.door)
	await physics_frame
	p.marker.rotation = PI
	p.apply_fitted_posture(p.Posture.SUPINE,box.door.interaction_point()+Vector2.DOWN*12)
	p.body.equip_binding(&"ankle")
	await physics_frame
	await process_frame
	# The previous stick position can land on the drawer itself after the camera moves.
	at = Vector2(140,410)
	var drawer_prompt: Vector2 = hud.door_prompt.get_global_rect().get_center()
	check(hud.prompt_target==box.door and s.needs_hold(box.door),"drawer requires timed grip")
	finger(3,at,true)
	check(not s.walk_stick.contacts.is_empty() and not s.hold_target,"first finger starts the stick clear of the drawer")
	finger(0,drawer_prompt,true)
	check(s._hold_finger==0 and s.hold_target==box.door,"second finger owns the timed grip")
	finger(3,at,false)
	s._advance_hold(0.1)
	check(s.hold_target==box.door and s._held_seconds>=0.1,"lifting stick finger keeps timed grip running")
	finger(0,drawer_prompt,false,true)
	check(not s.hold_target and not box.door.is_gripped(),"canceled grip finger stops timed interaction")
	finger(3,at,true)
	finger(0,drawer_prompt,true)
	s._advance_hold(6.0)
	finger(0,drawer_prompt,false)
	finger(3,at,false)
	check(box.door.is_gripped() and p.inventory.handle_slot==p.Inventory.Slot.FEET,"hook drawer after timed grip")
	p.body.take_off(&"ankle")
	p.toggle_reverse_mode()
	finger(0,at,true)
	drag(0,at+Vector2.DOWN*90)
	for tick in 90:
		p._update_motion(1.0/60)
		if box.door.opened: break
	finger(0,at,false)
	check(box.door.opened and box.door.is_gripped(),"reverse stick pulls drawer")
	var click := InputEventMouseButton.new()
	click.position = at
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click,true)
	click.pressed = false
	root.push_input(click,true)
	check(not box.door.is_gripped(),"desktop click still releases")

func tap_blank_map(map) -> void:
	# The map center can contain a selectable landmark.
	for x in range(100,int(map.size.x)-100,56):
		var at := Vector2(x,map.size.y*.5)
		if map._site_at(at,21) or map._near_player_edge(at):continue
		finger(0,at,true)
		finger(0,at,false)
		return
	check(false,"map has blank space to tap")

func check_map(s) -> void:
	var mini = s.minimap
	var mini_center: Vector2 = mini.get_global_rect().get_center()
	var walk := Vector2(380,335)
	finger(2,walk,true)
	drag(2,walk+Vector2(80,0))
	finger(0,mini_center,true)
	var shifted := mini_center+Vector2(53,-40)
	drag(0,shifted)
	finger(0,shifted,false)
	check(not paused and mini.get_global_rect().get_center().distance_to(shifted)<2,"second finger drags minimap during movement")
	check(s.player.movement_stick().is_equal_approx(Vector2.RIGHT),"moving minimap preserves walking contact")
	finger(2,walk,false)
	mini_center = mini.get_global_rect().get_center()
	var a := mini_center-Vector2(30,0)
	var b := mini_center+Vector2(30,0)
	finger(1,a,true)
	finger(2,b,true)
	b.x += 18
	drag(2,b)
	finger(1,a,false)
	var after_pinch: Vector2 = mini.position
	drag(2,b+Vector2(42,0))
	finger(2,b+Vector2(42,0),false)
	check(not paused and mini.position.distance_to(after_pinch+Vector2(42,0))<2,"minimap pinch flows into one-finger drag")
	mini_center = mini.get_global_rect().get_center()
	finger(0, mini_center, true)
	s.minimap.follow(s.player.position + Vector2.RIGHT, 0)
	finger(0, mini_center, false)
	await process_frame
	var map = s.overview
	check(paused and map.visible, "minimap opens overview across movement update")
	var initial: Transform2D = map._geometry.transform
	tap(map._zoom_buttons[2])
	tap(map._zoom_buttons[2])
	await process_frame
	var enlarged: Transform2D = map._geometry.transform
	check(map.visible and enlarged.x.x > initial.x.x, "zoom button enlarges map")
	var start: Vector2 = map.size * 0.5
	var finish := start - Vector2(180,115)
	finger(0,start-Vector2(50,0),true)
	finger(1,start+Vector2(50,0),true)
	finger(0,start-Vector2(50,0),false)
	var old_pan: Vector2 = map._pan
	drag(1,start+Vector2(94,0))
	finger(1,start+Vector2(94,0),false)
	check(map.visible and map._pan.is_equal_approx(old_pan+Vector2(44,0)),"overview: pan after lifting first pinch finger")
	finger(0, start, true)
	drag(0, finish)
	finger(0, finish, false)
	await process_frame
	check(paused and map.visible and not map._geometry.position.is_equal_approx(enlarged.origin), "drag pans and keeps map open")
	tap(map._zoom_buttons[1])
	check(map._geometry.transform.is_equal_approx(initial), "reset restores full plan")
	var wheel := InputEventMouseButton.new()
	wheel.position = root.get_final_transform() * start
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	Input.parse_input_event(wheel)
	Input.flush_buffered_events()
	check(map._geometry.scale.x > initial.x.x and paused, "wheel zooms without closing")
	await process_frame
	tap_blank_map(map)
	check(not paused and not map.visible, "tap closes map")
	s.open_map()
	check(map._geometry.transform.is_equal_approx(initial), "reopen restores fit")
	await process_frame
	tap_blank_map(map)
	check(not paused and not map.visible, "tap closes reopened map")
	await process_frame

func check_touch_bolt(s, magic, field: Vector2) -> void:
	var p = s.player
	var slot = magic.bolt
	var shots := []
	p.bolt_fired.connect(func(direction, _target, _charge, _damage): shots.append(direction))
	p.magic_proficiency = 10
	p.marker.global_rotation = 0
	p.mana = 80
	await process_frame
	await process_frame
	var center: Vector2 = slot.get_global_rect().get_center()
	finger(0,center,true)
	drag(0,center+Vector2(6,3))
	await create_timer(0.28).timeout
	check(p.casting == p.BOLT and p.bolt_aim.is_zero_approx(), "bolt: hold ignores thumb jitter")
	drag(0,center+Vector2(-60,-60))
	check(p.bolt_aim.is_equal_approx(Vector2(-1,-1).normalized()), "bolt: slide off slot to aim")
	finger(1,field,true)
	drag(1,field+Vector2.RIGHT*80)
	check(p.bolt_aim.is_equal_approx(Vector2.RIGHT) and s.walk_stick.contacts.is_empty(), "bolt: second contact aims without walking")
	finger(1,field+Vector2.RIGHT*80,false)
	check(p.casting == p.BOLT and shots.is_empty(), "bolt: steering finger cannot fire")
	finger(0,center+Vector2(-60,-60),false)
	check(shots.size()==1 and shots[0].is_equal_approx(Vector2.RIGHT), "bolt: release retains last aim and fires once")
	p._advance_cooldowns(1.0)
	magic._process(0.0)
	finger(0,field,true)
	drag(0,field+Vector2.UP*72)
	finger(1,center,true)
	await create_timer(0.28).timeout
	check(p.casting == p.BOLT and p.bolt_aim.is_equal_approx(Vector2.UP), "bolt: walking finger may press first")
	drag(1,center+Vector2.LEFT*60)
	finger(1,center+Vector2.LEFT*60,false)
	finger(0,field,false)
	check(shots.size()==2 and shots[1].is_equal_approx(Vector2.LEFT), "bolt: manual aim beats held movement on release")
	p._advance_cooldowns(1.0)
	magic._process(0.0)
	finger(0,center,true)
	await create_timer(0.28).timeout
	drag(0,center+Vector2.LEFT*70)
	finger(0,center,false,true)
	check(not p.casting and shots.size()==2 and p.bolt_aim.is_zero_approx(), "bolt: cancel clears aim without firing")
	var handle: Vector2 = slot.get_global_rect().position + Vector2(8,8)
	var other: Vector2 = magic.cast.get_global_rect().get_center()
	var slot_index: int = slot.get_index()
	var other_index: int = magic.cast.get_index()
	for cancel in [true,false]:
		finger(0,handle,true)
		var motion := InputEventScreenDrag.new()
		motion.position = root.get_final_transform() * (handle+Vector2(60,0))
		motion.relative = motion.position - root.get_final_transform() * handle
		Input.parse_input_event(motion)
		Input.flush_buffered_events()
		check(root.gui_get_drag_data()==slot and not p.casting, "bolt: corner still rearranges spells")
		drag(0,other)
		finger(0,other,false,cancel)
		check(not root.gui_is_dragging() and slot.get_index()==(slot_index if cancel else other_index),"bolt: only completed drag reorders spells")
	await process_frame
	p.marker.global_rotation = 0
	tap(slot)
	check(shots.size()==3 and shots.back().is_equal_approx(Vector2.UP), "bolt: clean tap has no stale direction")
	p._advance_cooldowns(1.0)
	magic._process(0.0)
	p.magic_proficiency = 0
	await process_frame
	await process_frame
	center = slot.get_global_rect().get_center()
	finger(0,center,true)
	drag(0,center+Vector2.RIGHT*70)
	await create_timer(0.28).timeout
	check(p.casting == p.BOLT and not root.gui_is_dragging(), "bolt: early slide stays on spell")
	finger(0,center+Vector2.RIGHT*70,false)
	p.advance_condition(p.cast_seconds(p.BOLT)+0.1,true)
	check(shots.size()==4 and shots.back().is_equal_approx(Vector2.RIGHT), "bolt: release during chant keeps the aimed direction")
	var saved_skills: Dictionary = p.build.skills
	p.build.skills = {&"bolt_mastery":3}
	p.marker.global_rotation = 0
	p._advance_cooldowns(1.0)
	magic._process(0.0)
	finger(0,center,true)
	drag(0,center+Vector2.DOWN*70)
	await create_timer(0.28).timeout
	finger(0,center+Vector2.DOWN*70,false)
	p.advance_condition(p.cast_seconds(p.BOLT)+0.1,true)
	check(shots.size()==5 and shots.back().is_equal_approx(Vector2.DOWN), "bolt: mastery fires behind from a spell slot drag")
	p.build.skills = saved_skills

func check_moving_actions(s) -> void:
	var p = s.player
	var hud = s.get_node("Overlay/Location")
	var attacks = hud.get_node("TechniqueBar")
	var magic = hud.get_node("MagicHUD")
	var field: Vector2 = p.get_global_transform_with_canvas().origin
	var punch: Vector2 = attacks.punch.get_global_rect().get_center()
	var hits := []
	p.techniques.strike.connect(func(move,_a,_b,_c,_d): hits.append(move))
	finger(2,punch,true)
	finger(0,field,true)
	drag(0,field+Vector2.LEFT*84)
	await physics_frame
	await process_frame
	check(p.techniques.punch_held and hits==[attacks.Move.PUNCH] and p.movement_stick().is_equal_approx(Vector2.LEFT), "punch first then walk with finger zero")
	finger(2,punch,false)
	check(not p.techniques.punch_held and p.movement_stick().is_equal_approx(Vector2.LEFT), "letting go of punch preserves movement")
	finger(0,field,false,true)
	check(s.walk_stick.contacts.is_empty() and p.movement_stick().is_zero_approx(),"canceled second finger stops walking")
	await create_timer(0.55).timeout
	field = p.get_global_transform_with_canvas().origin
	finger(0,field,true)
	drag(0,field+Vector2.RIGHT*80)
	var kick: Vector2 = attacks.kick.get_global_rect().get_center()
	finger(1,kick,true)
	finger(1,kick,false)
	await physics_frame
	await process_frame
	check(hits==[attacks.Move.PUNCH,attacks.Move.KICK],"walking then kick hits once")
	var spell: Vector2 = magic.buttons[p.Talents.BURST].get_global_rect().get_center()
	finger(1,spell,true)
	finger(1,spell,false)
	check(s.aimed_spell==p.Talents.BURST, "arm burst while walking")
	finger(1,field,true)
	var to := field + Vector2(0,-70)
	drag(1,to)
	drag(0,field+Vector2.DOWN*80)
	check(s._aim_screen.is_equal_approx(to) and p.movement_stick().is_equal_approx(Vector2.DOWN), "aim and movement have independent contacts")
	finger(0,field,false)
	check(s._aim_screen.is_equal_approx(to) and not p.casting, "lifting movement finger cannot cast")
	finger(1,to,false)
	check(p.casting==p.Talents.BURST and p.casting_location().is_equal_approx(s.get_canvas_transform().affine_inverse()*to), "aim finger casts burst at final point")
	p.cancel_cast()

func check_area_aim() -> void:
	change_scene_to_file(preload("res://factory/save_slots.gd").DEBUG_MAP)
	await scene_changed
	var s = current_scene
	var p = s.player
	var button: Button = s.throw_button
	var slot = p.Inventory.Slot.LEFT_HAND
	var height = p.held_height(slot)
	p.inventory.select(slot)
	var capsule = preload("res://items/shock_capsule.tres").duplicate()
	check(p.inventory.receive(capsule,slot,height,height),"hold capsule")
	await physics_frame
	s.camera.reset_smoothing()
	s.camera.force_update_scroll()
	await process_frame
	var origin: Vector2 = p.get_global_transform_with_canvas().origin
	var at: Vector2 = p.get_canvas_transform() * (p.global_position + Vector2.RIGHT * 26)
	finger(0,origin,true)
	drag(0,origin + Vector2.RIGHT * 80)
	check(p.movement_stick() == Vector2.RIGHT,"held capsule still allows stick movement")
	finger(0,origin,false,true)
	await process_frame
	await process_frame
	check(button.is_visible_in_tree() and not s.area_aim.visible,"throw button waits for press")
	finger(0,origin,true)
	var throw_at := button.get_global_rect().get_center()
	finger(1,throw_at,true)
	finger(1,throw_at,false)
	finger(1,origin,true)
	drag(1,at)
	check(s._aim_screen.is_equal_approx(at),"secondary throw tracks the aiming finger")
	finger(1,at,false,true)
	check(s._held_capsule()==capsule and not button.button_pressed and not s.walk_stick.contacts.is_empty(),"canceling the throw preserves movement and item")
	finger(0,origin,false)
	tap(button)
	check(button.button_pressed,"arm throw")
	finger(0,origin,true)
	drag(0,at)
	await physics_frame
	await process_frame
	check(s.area_aim.visible and s.area_aim.valid and p.movement_stick().is_zero_approx(),"preview without movement")
	# Compare the displayed center to the touch, avoiding cancellation at large world coordinates.
	var preview: Vector2 = s.area_aim.get_global_transform_with_canvas() * s.area_aim.target
	check(s.area_aim.radius == capsule.RADIUS and preview.distance_to(at) < 0.01,"preview follows finger")
	finger(1,origin,true)
	drag(1,origin + Vector2.LEFT * 80)
	check(p.movement_stick().is_equal_approx(Vector2.LEFT) and s._aim_screen.is_equal_approx(at),"start moving after aiming without stealing the preview")
	finger(1,origin,false)
	check(button.button_pressed and s._held_capsule()==capsule and p.movement_stick().is_zero_approx(),"lifting movement finger keeps throw armed")
	finger(0,at,false,true)
	check(not button.button_pressed and s._held_capsule()==capsule and not s.area_aim.visible,"system cancel preserves capsule")
	tap(button)
	finger(0,at,true)
	var outside := button.get_global_rect().get_center()
	drag(0,outside)
	finger(0,outside,false)
	check(not button.button_pressed and s._held_capsule()==capsule,"release over inventory cancels")
	tap(button)
	finger(0,at,true)
	paused = true
	paused = false
	finger(0,at,false)
	check(not button.button_pressed and s._held_capsule()==capsule,"pause clears pending throw")
	var magic = s.get_node("Overlay/Location/MagicHUD")
	var burst = p.Talents.BURST
	var spell: Button = magic.buttons[burst]
	var moves = s.get_node("Overlay/Location/TechniqueBar")
	var row: Rect2 = magic.actions.get_global_rect()
	var inventory = s.get_node("Overlay/Location/InventoryBar")
	check(row.end.x <= moves.global_position.x and moves.get_global_rect().end.x <= inventory.global_position.x, "inventory, attacks and spells keep separate hit areas")
	var occupied: Array[Rect2] = []
	for slot_button: Button in magic.buttons.values():
		var bounds := slot_button.get_global_rect()
		var label := slot_button.accessibility_name
		check(slot_button.is_visible_in_tree() and row.grow(1).encloses(bounds) and root.get_visible_rect().encloses(bounds), "visible spell " + label)
		check(bounds.size.x >= 64 and bounds.size.y >= 80 and slot_button.mouse_filter != Control.MOUSE_FILTER_IGNORE, "spell touch area " + label)
		for other in occupied:
			check(not bounds.intersects(other), "separate spell " + label)
		occupied.append(bounds)
		var hover := InputEventMouseMotion.new()
		hover.device = InputEvent.DEVICE_ID_EMULATION
		hover.position = bounds.get_center()
		hover.relative = Vector2.RIGHT
		root.push_input(hover, true)
		check(root.gui_get_hovered_control() == slot_button, "unobstructed spell " + label)
	tap(button)
	tap(spell)
	check(not button.button_pressed and s.aimed_spell==burst and spell.aiming,"spell takes over throw")
	await process_frame
	await process_frame
	var summary: Label = magic.context
	var info = magic.spell_readout(burst)
	var strip = s.get_node("Overlay/Location").action_strip
	check(strip.is_visible_in_tree() and strip.title == burst.resource_name and strip.accessibility_description.contains(burst.required_parts_text()), "targeting shows name with accessible method")
	check(not summary.visible and summary.text == strip.title and summary.accessibility_description.contains(burst.required_parts_text()), "context yields to the action strip")
	check(strip.Face.BodyFont.get_string_size(strip.title,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x <= strip.stop.position.x-67, "targeted spell fits action strip")
	check(info.mouth.required and not info.hands.required and info.parts_box.has_area() and info.cost.text == str(burst.mana_cost).trim_suffix(".0"), "targeting shows mouth icon and cost")
	var font := summary.get_theme_font("font")
	check(font.get_string_size(summary.text,HORIZONTAL_ALIGNMENT_LEFT,-1,summary.get_theme_font_size("font_size")).x <= summary.size.x, "spell summary fits header")
	tap(spell)
	check(not s.aimed_spell and not spell.aiming,"second tap cancels targeting")
	await process_frame
	await process_frame
	check(not strip.visible and not summary.visible, "cancel clears touch summary")
	tap(spell)
	tap(button)
	check(button.button_pressed and not s.aimed_spell,"throw takes over spell")
	finger(0,at,true)
	finger(0,at,false)
	check(not button.visible and not s._held_capsule(),"release throws once")
	tap(spell)
	finger(0,origin,true)
	drag(0,at)
	await physics_frame
	await process_frame
	check(s.area_aim.visible and s.area_aim.valid and s.area_aim.radius==s.spell_reach(burst) and p.casting==null,"preview precedes chant")
	finger(0,at,false)
	check(p.casting==burst and not s.aimed_spell and not spell.aiming and not s.area_aim.visible,"release starts one chant")
	var point: Vector2 = p.global_position + Vector2.RIGHT * 26
	check(p.casting_location().is_equal_approx(point),"chant targets release point")
	await physics_frame
	await physics_frame
	check(s.area_aim.visible and s.area_aim.chant >= 0.0 and s.area_aim.to_global(s.area_aim.target).is_equal_approx(point),"impact marker persists through chant")
	p.cancel_cast()
	await physics_frame
	await physics_frame
	check(not s.area_aim.visible and not p.casting_location().is_finite(),"interrupt clears marker")
	await check_touch_bolt(s,magic,origin)
	await check_map(s)
	await check_moving_actions(s)

func _check_term_list(menu) -> void:
	check(menu.review.disabled and menu.clear.disabled,"terms: empty draft")
	var rest: Dictionary = menu.options.rest
	check(rest.less.disabled and rest.value.text=="0","terms: no negative tier")
	for i in range(1,5):
		tap(rest.more)
		check(menu.selected.get("rest")==i and rest.value.text==["1","2","3.5","4.5"][i-1],"terms: raise to %d"%i)
		if i==3: check(not rest.more.disabled and rest.desc.text.contains("45%"),"terms: third tier can still rise")
	check(rest.more.disabled and rest.desc.text.contains("60%"),"terms: fourth step cap")
	for i in 4: tap(rest.less)
	check(not menu.selected.has("rest") and rest.less.disabled,"terms: zero removes clause")
	tap(menu.tabs[4])
	await process_frame
	var drones: Dictionary = menu.options.drones
	tap(drones.more)
	check(drones.value.text=="2" and menu.summary.total==29,"terms: two points above opening danger 27")
	tap(drones.more)
	check(drones.value.text=="4" and drones.more.disabled,"terms: final reinforcement costs four")
	tap(menu.clear)
	for key in ["effort","slow","rest","tough","arms","sensitive","chant","repair","sight","dark","floor","chest"]:
		menu.toggle(key,2)
	tap(menu.tabs[4])
	await process_frame
	check(not menu.options.chase.more.disabled and menu.summary.total==47.5,"terms: opening danger plus twelve second-tier rules")
	check(not menu.start.disabled and menu.summary.score.text=="47.5","terms: fractional danger can launch without rounding")
	check(menu.summary.quality.text=="9 / 20" and menu.summary.rates[11].text=="17.55%","terms: nine full danger steps")
	tap(menu.review)
	for i in 3: await process_frame
	check(menu.options.size()==12 and menu.review.button_pressed,"terms: review across groups")
	var at: Vector2 = menu.options.rest.more.get_global_rect().get_center()
	finger(0,at,true)
	menu.list.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	drag(0,at-Vector2(0,70))
	finger(0,at,false)
	check(menu.list.scroll_vertical==0 and menu.summary.total==47.5,"terms: interrupted drag cannot scroll or activate a row")
	finger(0,at,true)
	drag(0,at-Vector2(0,112))
	finger(0,at-Vector2(0,112),false)
	await process_frame
	check(menu.list.scroll_vertical>90 and menu.summary.total==47.5,"terms: swipe over tier without toggling")
	tap(menu.options.arms.less)
	check(menu.selected.arms==1 and not menu.start.disabled and menu.summary.total==47 and menu.summary.score.text=="47","terms: change tier from review")
	tap(menu.options.arms.less)
	await process_frame
	check(not menu.options.has("arms") and menu.list.scroll_vertical>90,"terms: remove and keep place")
	tap(menu.review)
	check(menu.group==4 and menu.tabs[4].button_pressed,"terms: return to prior group")
	tap(menu.clear)
	check(menu.summary.total==27 and menu.selected.is_empty() and not menu.options.chase.more.disabled,"terms: clear keeps opening alert only")
	check(not menu.catalogue.has("mark"),"terms: retired mark unavailable for new games")
	tap(menu.tabs[7])
	await process_frame
	check(menu.options.weak_start.more.disabled,"terms: weak start requires an early inspection")
	menu.toggle("early",1)
	check(not menu.options.weak_start.more.disabled,"terms: early inspection enables weak start")
	tap(menu.clear)
	check(menu.options.weak_start.more.disabled,"terms: clear restores prerequisite")

func check_range_slider() -> void:
	var slider := preload("res://factory/device/range_slider.gd").new()
	slider.configure(100,1,true,20,80)
	slider.position = Vector2(80,80)
	slider.size = Vector2(218,40)
	root.add_child(slider)
	var low := Vector2(129,100)
	var high := Vector2(249,100)
	finger(3,low,true)
	finger(1,high,true)
	drag(1,high+Vector2(20,0))
	finger(1,high,false)
	drag(3,low+Vector2(20,0))
	check(slider.min_value==30 and slider.max_value==80,"slider: second finger cannot change or release the active handle")
	slider.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	drag(3,low+Vector2(60,0))
	finger(3,low,false)
	check(slider.min_value==30 and slider.max_value==80,"slider: ignore old drag after focus loss")
	slider.free()

func run() -> void:
	if OS.get_cmdline_user_args().size() == 2:
		var dims := OS.get_cmdline_user_args()
		# Resize the physical window and keep the game's canvas stretch settings.
		var screen := Vector2i(int(dims[0]),int(dims[1]))
		root.size = screen
		await process_frame
		check(root.size == screen and (root.get_final_transform() * root.get_visible_rect().size).is_equal_approx(Vector2(screen)), "touch viewport matches the requested screen")
	check_range_slider()
	const TouchBuild := preload("res://player/talent_build.gd")
	TouchBuild.Progress.profile_prefix = "user://touch_%d_" % Time.get_ticks_usec()
	TouchBuild.storage_path = "user://touch_build_%d.cfg" % OS.get_process_id()
	TouchBuild.Progress.storage_path = "user://touch_progress_%d.cfg" % OS.get_process_id()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await process_frame
	tap(current_scene.get_node("Menu/Actions/Start"))
	await create_timer(.35).timeout
	tap(current_scene.get_node("SaveMenu").rows[0])
	await scene_changed
	current_scene.player.position = Vector2(23,144)
	await process_frame
	await process_frame
	tap(current_scene.prompt)
	await process_frame
	const Allocation := preload("res://factory/talent_menu.gd")
	var talents := current_scene.hub.get_child(-1) as Allocation
	check(talents != null and not talents.launch_after_save and not talents.save_button.disabled, "touch start opens allocation")
	if errors:
		quit(1)
		return
	check(talents.skill_panel != null and not talents.allocation.visible, "touch start shows skills first")
	tap(talents.skill_panel.next_button)
	await process_frame
	check(talents.save_button.is_visible_in_tree(), "touch advances to allocation")
	tap(talents.save_button)
	check(talents.is_queued_for_deletion(), "touch confirms the allocation")
	await process_frame
	await process_frame
	current_scene.hub.opening_seed = 23456
	current_scene.player.position = Vector2(278,208)
	await process_frame
	await process_frame
	tap(current_scene.prompt)
	await process_frame
	var terms = current_scene.hub.get_node("TermsMenu")
	tap(terms.levels[4])
	check(terms.alert==40,"touch chooses alert step")
	await _check_term_list(terms)
	tap(terms.levels[0])
	check(terms.summary.total==0,"terms: clear opening alert")
	tap(terms.start)
	if errors:
		quit(1)
		return
	await scene_changed
	await process_frame
	var s = current_scene
	var p = s.player
	var hud = s.get_node("Overlay/Location")
	var tr = hud.get_node("StruggleTrial")
	var sheet = hud.get_node("BodyInspector")
	var at := Vector2(380,225)
	var alt := Vector2(790,415)
	check(s.get_node("InputDevice").using_touch or not OS.has_feature("mobile"),"mobile hints")
	for point in [at,alt]:
		finger(0,point,true)
		check(not p.pointer_steering and p.movement_stick()==Vector2.ZERO,"no movement on tap")
		drag(0,point+Vector2(6,3))
		check(p.movement_stick()==Vector2.ZERO,"dead zone")
		drag(0,point+Vector2(90,0))
		check(p.movement_stick().is_equal_approx(Vector2.RIGHT),"floating origin")
		check(not p._touch_sprint,"full walk without sprint")
		drag(0,point+Vector2(130,0))
		check(p._touch_sprint and p.movement_stick().is_equal_approx(Vector2.RIGHT),"sprint beyond ring")
		drag(0,point+Vector2(108,0))
		check(p._touch_sprint,"sprint threshold jitter")
		drag(0,point+Vector2(88,0))
		check(not p._touch_sprint and p.movement_stick().is_equal_approx(Vector2.RIGHT),"ease back to walk")
		drag(0,point+Vector2(135,0))
		finger(0,point,false,true)
		check(p.movement_stick()==Vector2.ZERO and not p._touch_sprint,"canceled sprint")
	check(s.get_node("InputDevice").using_touch,"touch device")
	check_copy(s,hud)
	var panel = hud.console
	if not panel.drawer.visible:
		tap(panel.portrait)
		for frame in 16: await process_frame
	var list_rect: Rect2 = panel.worn_grid.get_global_rect()
	var selected: Rect2 = panel.quick_slots[sheet.selected].get_global_rect()
	check(panel.quick_slots[sheet.selected].is_visible_in_tree() and not sheet.part_index.is_visible_in_tree(), "worn shortcut visible with full part list closed")
	check(list_rect.grow(1).encloses(selected), "current part visible without scrolling")
	check(panel.gear_surface.global_position.y >= sheet.effects.get_global_rect().end.y and sheet.effects.size.y >= 47, "status icons have a row above details")
	var mouse := InputEventMouseButton.new()
	mouse.position = at
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	root.push_input(mouse,true)
	check(p.pointer_steering and s.walk_stick.contacts.is_empty(),"desktop pointer")
	mouse.pressed = false
	root.push_input(mouse,true)
	check(not p.pointer_steering,"desktop release")
	check(hud.get_node("InventoryBar").shortcut.text=="Tab" and hud.get_node("TechniqueBar").kick.text.begins_with("K"), "return to keyboard labels")
	check(not hud.get_node("MagicHUD").readouts[p.BOLT].shortcut.text.is_empty(), "restore spell digits")
	var pad := InputEventJoypadMotion.new()
	pad.axis = JOY_AXIS_RIGHT_X
	pad.axis_value = 0.4
	root.push_input(pad,true)
	check(hud.get_node("InventoryBar").shortcut.text=="LB" and hud.get_node("TechniqueBar").kick.text.begins_with("RT"), "gamepad labels")
	check(s.get_node("InputDevice").interaction_hint("移到身侧", true, true)=="长按 B　移到身侧", "gamepad hold")
	pad.axis_value = 0.0
	root.push_input(pad,true)
	await process_frame
	check_detail(s)
	finger(0,at,true)
	check(Input.is_action_pressed("move_to_pointer"),"touch mapped to left click")
	drag(0,at+Vector2(45,0))
	check(p.movement_stick().x > 0.2 and p.movement_stick().x < 0.8,"analog travel")
	drag(0,at+Vector2(135,0))
	check(hud.get_node("PauseMenu").open_menu(),"pause while moving")
	finger(0,at,false)
	hud.get_node("PauseMenu").resume.pressed.emit()
	check(p.movement_stick()==Vector2.ZERO and not p._touch_sprint and not Input.is_action_pressed("move_to_pointer"),"no stuck direction")
	if p.uses_standing_hop():
		p.jump_preparation=true
		for press in 2:
			finger(0,at,true)
			drag(0,at+Vector2(88,0))
			check(p.movement_stick().x==float(press),"two flicks to jump")
			finger(0,at,false)
		p.jump_preparation=false
	var point := &""
	for slot in p.body._worn:
		if p.escape.can_choose_qte_method(slot,Method.STRUGGLE):
			point = slot
			break
	check(point != &"","struggle fixture")
	sheet._select(point)
	sheet._act(Method.STRUGGLE)
	await process_frame
	at = tr.board.get_global_rect().get_center()
	alt = Vector2(210,320)
	var field_area := Rect2(0,panel.map_header.size.y,panel.dock.size.x,hud.size.y - panel.map_header.size.y)
	check(root.get_visible_rect().encloses(tr.instrument_panel.get_global_rect()),"QTE fits")
	check(tr.instrument_panel.get_global_rect().is_equal_approx(field_area), "struggle fills playfield below status bar")
	check(tr.board.keys==PackedStringArray(["向左","向右"]) and tr.slip_board.keys==tr.board.keys,"touch directions on both boards")
	check(tr.monitor.is_visible_in_tree() and tr.monitor.world_copy.get_index() == 0, "live monitor samples scene before HUD")
	check(tr.readout.global_position.x >= tr.monitor.get_global_rect().end.x and tr.readout.get_global_rect().end.y <= tr.portrait.global_position.y, "gauges beside live feed and above figure")
	check(tr.instrument_panel.dial.encloses(tr.page.get_rect()) and not tr.page.get_rect().intersects(tr.portrait.get_rect()), "interaction stays inside frame and clears figure")
	check(tr.board.get_global_rect().end.y <= tr.voice.global_position.y and tr.voice.get_global_rect().end.y <= tr.footer.global_position.y, "speech clears board and actions")
	check(tr.monitor.get_global_rect().end.y <= tr.portrait.global_position.y and not tr.board.get_global_rect().intersects(tr.voice.get_global_rect()), "monitor and board clear portrait and messages")
	tap(tr.help_button)
	await process_frame
	check(tr.help_sheet.visible and not tr.help_sheet.controls.visible and tr.help_sheet.instructions.text.contains("双指"), "touch struggle instructions")
	tap(tr.help_sheet.back)
	await process_frame
	check(not tr.help_sheet.visible, "dismiss touch help")
	tr.help_sheet.present(true, true)
	check(not tr.help_sheet.controls.visible and tr.help_sheet.instructions.text.contains("圆环") and not tr.help_sheet.instructions.text.contains("双指"), "touch slip instructions")
	tr.help_sheet.present(false, false)
	check(tr.help_sheet.controls.visible, "restore keyboard and gamepad help")
	tr.help_sheet.dismiss()
	var game = tr.round_state
	var right: Vector2 = tr.board.get_global_transform_with_canvas() * (tr.board.key_origin(1) + Vector2(0,16))
	var left: Vector2 = tr.board.get_global_transform_with_canvas() * (tr.board.key_origin(0) + Vector2(0,16))
	finger(0,right,true)
	check(game.held==[false,true],"right key on press")
	drag(0,right-Vector2(65,0))
	check(game.held==[false,true],"key press stays on its side")
	finger(1,left,true)
	check(game.held==[true,true],"two keys together")
	finger(0,right,false)
	check(game.held==[true,false],"right released without left tap")
	finger(0,at,true)
	drag(0,at-Vector2(68,0))
	finger(1,left,false,true)
	check(game.held==[true,false],"same side still held by stick")
	finger(0,at,false)
	check(game.held==[false,false],"last contact released")
	finger(0,at,true)
	check(game.held==[false,false],"emulated mouse ignored")
	drag(0,at+Vector2(21,2))
	check(game.held==[false,true],"short right swipe on struggle board")
	drag(0,at+Vector2(72,0))
	check(game.held==[false,true],"right only")
	finger(1,alt,true)
	drag(1,alt-Vector2(68,0))
	check(game.held==[true,true],"two thumbs")
	finger(0,at,false)
	check(game.held==[true,false],"one thumb lifted")
	finger(1,alt,false,true)
	check(game.held==[false,false],"touch canceled")
	finger(0,at,true)
	finger(0,at,false)
	check(game.held==[false,false],"tap release")
	var key := InputEventKey.new()
	key.physical_keycode=KEY_D
	key.pressed=true
	root.push_input(key,true)
	check(game.held==[false,true] and not s.get_node("InputDevice").using_touch,"keyboard")
	key.pressed=false
	root.push_input(key,true)
	tap(tr.help_button)
	check(tr.help_sheet.visible and tr.sticks.contacts.is_empty(),"help tap")
	tr.help_sheet.dismiss()
	finger(0,at,true)
	drag(0,at-Vector2(64,0))
	tr.pause_button.pressed.emit()
	finger(0,at,false)
	hud.get_node("PauseMenu").resume.pressed.emit()
	tr._physics_process(.001)
	check(game.held==[false,false] and tr.sticks.contacts.is_empty(),"no stale press after pausing")
	tap(tr.pause_button)
	check(paused and hud.get_node("PauseMenu").visible,"pause tap")
	await process_frame
	tap(hud.get_node("PauseMenu").resume)
	check(not paused and tr.can_process(),"resume tap")
	tr._close()
	check(tr.monitor.world_copy == null and not tr.shade.visible, "release monitor on leaving struggle")
	for slot in p.body._worn:
		p.body.binding_at(slot).durability = p.body.binding_at(slot).max_durability * 0.4
		if p.escape.can_choose_qte_method(slot,Method.SLIP):
			point = slot
			break
	sheet._select(point)
	sheet._act(Method.SLIP)
	await process_frame
	var slip = tr.slip_board.trial
	check(slip != null,"slip fixture")
	check(tr.instrument_panel.get_global_rect().is_equal_approx(field_area) and tr.monitor.is_visible_in_tree() and tr.monitor.world_copy != null, "slip shares playfield and live monitor")
	at = tr.slip_board.get_global_rect().get_center()
	finger(0,at,true)
	drag(0,at+Vector2(8,7))
	finger(0,at,false)
	check(slip.phase==slip.Phase.READY and slip.feedback==0 and not slip.held.has(true),"blank slip tap never presses left")
	var lead_key: Vector2 = tr.slip_board.get_global_transform_with_canvas() * (tr.slip_board.key_origin(slip.lead) + Vector2(0,16))
	finger(0,lead_key,true)
	check(slip.held[slip.lead] and not slip.held[1-slip.lead],"slip key")
	finger(0,lead_key,false)
	check(slip.held==[false,false],"slip key release")
	finger(0,at,true)
	drag(0,at+Vector2(-64 if slip.lead==0 else 64,0))
	check(slip.held[slip.lead] and not slip.held[1-slip.lead],"slip lead")
	tr._advance_round(0.08)
	finger(0,at,false)
	check(slip.held==[false,false],"slip release")
	tr._close()
	p.balance.sequence = PackedInt32Array([KEY_D,KEY_D,KEY_W,KEY_A,KEY_S])
	p.balance.cursor = 0
	p.balance.start_input_window()
	finger(0,alt,true)
	drag(0,alt+Vector2(28,26))
	check(p.balance.cursor==0 and p.balance.checking(),"diagonal start waits for a clear direction")
	drag(0,alt+Vector2(21,2))
	check(p.balance.cursor==1,"short swipe submits a single balance answer")
	drag(0,alt+Vector2(48,0))
	drag(0,alt+Vector2(72,0))
	check(p.balance.cursor==1,"held direction counted once")
	drag(0,alt+Vector2(60,58))
	drag(0,alt+Vector2(58,60))
	check(p.balance.checking() and p.balance.cursor==1,"diagonal drift does not submit another direction")
	drag(0,alt)
	for dir in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		drag(0,alt+dir*64)
	finger(0,alt,false)
	check(not p.balance.checking() and p.balance.extra_letters>0,"four directions and repeat")
	var item = p.body.binding_at(point)
	var lock = State.PickTrial.begin(p,item,1.0,func(_result):pass,point)
	lock.ready_in = 0.1
	finger(0,alt,true)
	lock.ready_in = 0.0
	finger(0,alt,false)
	check(lock.misses==0 and lock.hits==0,"lift after preparation does not strike")
	finger(0,alt,true)
	finger(0,alt,false,true)
	check(lock.misses==0 and lock.hits==0,"cancel doesn't strike")
	lock.phase = lock.zones[0].x + 0.01
	finger(0,alt,true)
	finger(0,alt,false)
	check(lock.hits==1 and lock.misses==0,"tap once")
	lock.phase = lock.zones[1].x + 0.01
	finger(0,at,true)
	drag(0,at+Vector2(0,64))
	drag(0,at+Vector2(0,72))
	drag(0,at)
	drag(0,at+Vector2(0,-40))
	finger(0,at,false)
	check(lock.hits==2 and lock.misses==0,"one lockpick strike per continuous touch")
	var pause = hud.get_node("PauseMenu")
	finger(0,at,true)
	finger(1,lock.PAUSE_RECT.get_center(),true)
	finger(1,lock.PAUSE_RECT.get_center(),false)
	check(pause.paused_trial==lock and lock.stick.contacts.is_empty(),"second finger pauses lockpick without a strike")
	if pause.paused_trial==lock: pause._resume()
	finger(0,at,false)
	check(lock.hits==2 and lock.misses==0,"resume ignores old lockpick contact")
	finger(0,at,true)
	finger(1,lock._close_center(),true)
	finger(1,lock._close_center(),false)
	finger(0,at,false)
	check(not lock.finished.is_valid(),"second finger closes lockpick")
	if lock.finished.is_valid(): lock.end(lock.Result.CANCEL)
	await process_frame
	await check_grip(s,hud)
	await check_area_aim()
	hud = current_scene.get_node("Overlay/Location")
	hud.get_node("PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	for path in [TouchBuild.storage_path, TouchBuild.Progress.storage_path, preload("res://factory/terms_presets.gd").path()]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("RESULT ", checks, " checks ", errors, " errors")
	quit(int(errors>0))
