extends "res://tools/verify_pickups.gd"

const Actor = preload("res://player/player.gd")
const Pose = Actor.Posture
const Slots = Actor.Inventory.Slot
const Height = Actor.Item.Height
const Save = preload("res://factory/save_slots.gd")

func duration(actor, target) -> float:
	actor.set_posture(target)
	if actor.posture_target != target:
		check(false, "cannot begin timed posture " + str(target))
		return -1
	actor._advance_posture(0.01)
	var seconds: float = 0.01 / actor.posture_progress
	actor._advance_posture(10)
	check(actor.posture == target, "timed posture finished")
	return seconds

func check_gaits(p: Actor, bar) -> void:
	await physics_frame
	var start := p.position
	var heading := p.marker.rotation
	p.marker.rotation = -PI / 2
	p.jump_preparation = true
	press(KEY_A)
	for i in 8:
		await physics_frame
	press(KEY_A, false)
	var standing := start.x - p.position.x
	check(standing > 0, "standing reference")
	p.position = start
	duration(p, Pose.CROUCHING)
	check(bar.mode_button.visible and not bar.preparation.visible, "crouch gait controls")
	check(not p.uses_standing_hop() and not p.uses_scoot(), "default crouch walk")
	press(KEY_A)
	for i in 8:
		await physics_frame
	press(KEY_A, false)
	check(absf(start.x-p.position.x-standing*0.5)<0.002, "crouch walk half standing speed")
	p.position = start
	press(KEY_Q)
	press(KEY_Q, false)
	check(p.uses_scoot() and bar.mode_button.text.ends_with("挪动"), "keyboard switches to scoot")
	p.set_touch_axis(Vector2.LEFT, false)
	await physics_frame
	check(p.step.active and not p.in_jump() and p.windup_elapsed==0, "grounded scoot with jump preparation enabled")
	check(is_equal_approx(p.step._distance/(p.step.cooldown+p.get_physics_process_delta_time()),p.base_move_speed()*0.5), "half speed per scoot cycle")
	p.set_touch_axis(Vector2.ZERO, false)
	for tick in 30:
		if not p.step.active and p.step.cooldown <= 0:
			break
		await physics_frame
	check(absf(start.x-p.position.x-p.SCOOT_DISTANCE)<0.002, "one complete scoot")
	await refresh()
	tap(bar.mode_button)
	check(not p.uses_scoot() and bar.mode_button.text.ends_with("步行"), "touch switches to walk")
	await physics_frame
	p.body.equip_binding(&"sole")
	check(p.uses_scoot() and bar.mode_button.disabled and not bar.preparation.visible, "bound feet force scoot")
	p.set_touch_axis(Vector2.LEFT, false)
	p.set_touch_axis(Vector2.ZERO, false)
	p.set_touch_axis(Vector2.LEFT, false)
	await physics_frame
	p.set_touch_axis(Vector2.ZERO, false)
	check(p.step.active and not p.in_jump() and p.windup_elapsed==0, "double tilt cannot jump in crouch")
	for tick in 12:
		if not p.step.active:
			break
		await physics_frame
	duration(p, Pose.STANDING)
	check(p.uses_standing_hop() and bar.preparation.visible, "standing hop restored")
	p.body.take_off(&"sole")
	p.position = start
	p.marker.rotation = heading
	p.jump_preparation = false
	p.stamina = p.stamina_limit
	p.balance.clear()

func check_bed_pickup() -> void:
	seed(31415)
	change_scene_to_file(Save.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var s = current_scene
	var p: Actor = s.player
	var hand := Slots.LEFT_HAND
	p.bed.on_surface = true
	p.global_position = p.bed.global_position
	s.camera.reset_smoothing()
	s.camera.force_update_scroll()
	p.marker.global_rotation = 0
	p.body.equip_binding(&"toes")
	p.inventory.select(hand)
	var drop = place(s,s.Loot.restraint_key())
	drop.global_position += Vector2.DOWN * 5
	var key = drop.item
	await physics_frame
	await refresh()
	s.camera.reset_smoothing()
	s.camera.force_update_scroll()
	check(key.height == Height.MEDIUM and not p.can_crouch_pickup(hand,Height.LOW), "bed: use bed height, not floor")
	check(drop.pickup_slot(p) == hand and s.try_interact(drop,&"interact"), "bed: take with selected hand despite bound toes")
	check(p.posture_target == Pose.CROUCHING and not p.inventory.item_at(hand), "bed: wait for crouch")
	if p.posture_target >= 0: p._advance_posture(10)
	check(p.inventory.item_at(hand) == key and p.posture_target == Pose.STANDING, "bed: receive key and rise")
	if p.posture_target >= 0: p._advance_posture(10)

func check_low_drawer() -> void:
	seed(31416)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var s = current_scene
	var p: Actor = s.player
	for part in p.body._worn.keys(): p.body.remove_binding(part)
	# Use the starting room so a tripwire cannot change the posture under test.
	var box = s.containers.filter(func(b):return b.room=="旧工具间" and b.door and b.door.height==Height.LOW).front()
	var door = box.door
	var hand := Slots.LEFT_HAND
	p.inventory.select(hand)
	var paper = s.Loot.document(0)
	p.inventory._contents[hand] = paper
	p.marker.global_rotation = door.axis().angle() + PI/2
	p.apply_fitted_posture(Pose.STANDING, door.interaction_point() + door.axis()*10)
	p.force_update_transform()
	s.camera.reset_smoothing()
	await physics_frame
	await refresh()
	p.stamina=0.0
	p.stamina=p.stamina_limit*0.2
	check(not p.can_crouch_pickup(hand,Height.LOW) and not s.try_interact(door,&"interact") and not door.is_gripped(),"recovery: drawer cannot start an automatic crouch below 35%")
	p.stamina=p.stamina_limit*0.35
	check(p.can_crouch_pickup(hand,Height.LOW),"recovery: auto crouch returns at 35%")
	p.stamina=p.stamina_limit
	check(s.interaction_target()==door and door.interaction_label(p)=="蹲下打开", "standing low drawer prompt")
	check(s.interaction_target(box.global_position,true)==door, "closed toolbox body reaches pull")
	check(not door.grab(p), "no direct grip before crouching")
	p.body.equip_binding(&"wrist")
	check(s.interaction_slot(door)<0, "bound arms cannot auto grip drawer")
	p.body.take_off(&"wrist")
	p.inventory.select(hand)
	press(KEY_E)
	press(KEY_E,false)
	check(p.posture_target==Pose.CROUCHING and not door.is_gripped(), "keyboard starts crouch before grip")
	p._interrupt_movement()
	check(p.crouch_pickup.is_empty() and not door.is_gripped(), "interrupt cancels queued grip")
	var hud = s.get_node("Overlay/Location")
	await refresh()
	tap(hud.door_prompt)
	check(p.posture_target==Pose.CROUCHING, "touch starts drawer crouch")
	var start := p.global_position
	p.global_position += door.axis().orthogonal()*28
	p.force_update_transform()
	if p.posture_target>=0: p._advance_posture(10)
	check(not door.is_gripped() and p.posture==Pose.CROUCHING,"leaving reach cancels drawer grip")
	p.global_position = start
	p.force_update_transform()
	duration(p,Pose.STANDING)
	p.balance.clear()
	check(s.try_interact(door,&"interact"),"retry drawer")
	p.inventory.select(Slots.RIGHT_HAND)
	if p.posture_target>=0: p._advance_posture(10)
	check(not door.is_gripped(),"changed hand cancels drawer grip")
	p.inventory.select(hand)
	duration(p,Pose.STANDING)
	p.balance.clear()
	var click := InputEventMouseButton.new()
	click.position = s.get_canvas_transform()*box.global_position
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click,true)
	# Long press keeps manual drag control across the save.
	s.quick_open.advance(p,0.25)
	click.pressed = false
	root.push_input(click,true)
	check(p.posture_target==Pose.CROUCHING and not door.is_gripped(),"toolbox click starts crouch")
	var save := State.capture(s)
	if not save.has("crouch_pickup"):
		check(false,"pending drawer save")
		return
	var bad := save.duplicate(true)
	bad.crouch_pickup.door = save.world.doors.size()
	check(not Save._can_restore(bad),"reject invalid pending drawer index")
	var index: int = save.crouch_pickup.door
	check(Save.load_run(self,save),"load pending drawer grip")
	await scene_changed
	await physics_frame
	s = current_scene
	p = s.player
	door = s.openables[index]
	if p.posture_target>=0: p._advance_posture(10)
	check(p.posture==Pose.CROUCHING and p.posture_target<0 and door.is_gripped(),"stay crouched while holding drawer")
	check(p.inventory.handle_slot==hand and p.inventory.item_at(hand)!=null and p._drag_goal.is_valid(),"keep held item and pointer drag")
	for tick in 20:
		p.perform_motion(door.axis())
		if door.opened: break
	check(door.opened and door.is_gripped(),"drawer opens while gripped")
	door.release_grip()
	check(not door.points_at_handle(door.get_parent().global_position),"open toolbox body leaves contents selectable")
	unload_current_scene()

func _field_pose_rows() -> void:
	const Marker := preload("res://player/marker.gd")
	var body := Actor.Body.new()
	root.add_child(body)
	const Style := Marker.Outfit.MarkerStyle
	check(Marker.Field.Standing.get_size() == Marker.CELL * Vector2(9, 1), "field: straight hair for all standing strides")
	check(Marker.base_sheet(Style.ORIGINAL, Pose.STANDING) == Marker.Field.Standing, "field: original standing art")
	check(Marker.base_sheet(Style.ORIGINAL, Pose.SITTING) == Marker.Field.Original and Marker.base_sheet(Style.ORIGINAL, Pose.SUPINE) == Marker.Field.Original, "field: original sheet supplies seated art and supine limbs")
	check(Marker.base_sheet(Style.PR4, Pose.STANDING) == Marker.Field.Original, "field: PR4 keeps its own hair")
	check(Marker.Field.Original.get_size() == Marker.CELL * Vector2(13, 1), "field: original atlas")
	check(Marker.Field.Poses.get_size() == Marker.CELL * Vector2(6, 5), "field: PR4 pose atlas")
	check(Marker.Field.SantaHat.get_size() == Marker.Field.Standing.get_size(), "field: hat matches all nine standing frames")
	for view in 3:
		check(Marker.Field.hat_offset(Pose.SUPINE,view,false,0) == Vector2(0,-6), "field: lying rotates with original face")
		check(Marker.Field.hat_offset(Pose.CROUCHING,view,false,0).y == 4 and Marker.Field.hat_offset(Pose.CROUCHING,view,true,0).y == 2, "field: crouch height by style")
		check(Marker.Field.hat_offset(Pose.SITTING,view,false,0).y == 4, "field: seated crown")
	check(Marker.Field.hat_offset(Pose.SITTING,2,true,0).y == 4 and Marker.Field.hat_offset(Pose.SITTING,2,true,1).y == 0, "field: PR4 rear seated torso swap")
	check(Marker._pose_row(body) == 0, "field: free")
	body.equip_binding(&"mouth", Actor.Body.Binding.Kind.CLOTH_GAG)
	check(Marker._pose_row(body) == 0, "field: face overlay leaves pose unchanged")
	body.equip_binding(&"wrist")
	check(Marker._pose_row(body) == 1, "field: arms only")
	body.equip_binding(&"ankle")
	check(Marker._pose_row(body) == 3, "field: arms and legs")
	body.take_off(&"wrist")
	check(Marker._pose_row(body) == 2, "field: legs only")
	body.take_off(&"ankle")
	check(Marker._pose_row(body) == 0, "field: release")
	body.equip_binding(&"toes")
	check(Marker._pose_row(body) == 0, "field: PR4 has no toe-only leg wrap")
	body.take_off(&"toes")
	body.equip_binding(&"suit")
	check(Marker._pose_row(body) == 3, "field: suit")
	body.free()

func _leg_fall_gain(p: Actor, free_gain: float) -> void:
	var stamina := p.stamina
	var stacked := Actor.FallBalance.new()
	var prior := 0.0
	for grade in 4:
		var raw := Actor.FallBalance.raw_load(3, grade, 2 + mini(grade, 1), 0, 2.0)
		stacked.clear()
		stacked.accumulate(199.0, 200.0, raw, 7.2, grade, 5)
		check(stacked.added > prior, "fall: heavier legs still add risk above the soft cap %d" % grade)
		check(stacked.sequence.size() == ceili(1.7 * Actor.FallBalance.multiplier(raw, 5)), "fall: original sequence length %d" % grade)
		prior = stacked.added
	# Add one site at a time. All four loads stay below the diminishing-returns threshold.
	for grade in 4:
		if grade > 0:
			p.body.equip_binding([&"mid_thigh", &"mid_calf", &"sole"][grade - 1])
		check(p.body.trait_of("leg_bound") == grade, "fall: leg fixture %d" % grade)
		var expected: float = free_gain * [1.0, 1.28 * 0.9, 1.56 * 0.9, 1.72 * 1.35][grade]
		p.balance.clear()
		p.stamina = p.stamina_limit
		p.land_in_place()
		check(is_equal_approx(p.balance.added, expected), "fall: landing gain at leg grade %d" % grade)
		duration(p, Pose.CROUCHING)
		duration(p, Pose.STANDING)
		check(is_equal_approx(p.balance.added, expected * 2), "fall: rise gain at leg grade %d" % grade)
	for point in [&"sole", &"mid_calf", &"mid_thigh"]: p.body.take_off(point)
	p.stamina = stamina
	p.balance.clear()

func run() -> void:
	_field_pose_rows()
	change_scene_to_file(Save.DEBUG_MAP)
	await scene_changed
	await physics_frame
	await refresh()
	var s = current_scene
	var p: Actor = s.player
	var hud = s.get_node("Overlay/Location")
	var bar = hud.get_node("PostureControls")
	var hand := Slots.LEFT_HAND
	p.inventory.select(hand)
	await check_gaits(p, bar)
	check(not p.has_back_support(), "unbraced startup fixture")
	var sitting := duration(p, Pose.SITTING)
	check(not p.can_request_posture(Pose.CROUCHING), "no sitting to crouch")
	p.set_posture(Pose.SUPINE)
	check(not p.can_request_posture(Pose.CROUCHING), "no supine to crouch")
	duration(p, Pose.SITTING)
	var standing := duration(p, Pose.STANDING)
	p.balance.added = 3
	check(is_equal_approx(duration(p, Pose.CROUCHING) * 2, sitting), "crouch down is half sit down")
	check(p.balance.added == 3, "no gain or reset on crouch")
	check(p.can_request_posture(Pose.SITTING) and not p.can_request_posture(Pose.SUPINE), "crouch exits")
	check(p.held_height(hand)==(Height.LOW|Height.MEDIUM), "free hand range")
	for profile in Actor.Contact.PROFILES:
		for grade in 4:
			var original := Actor.Contact.heights(profile, Pose.STANDING, grade)
			var expected := int(bool(original & 3)) | (2 if original & 4 else 0)
			check(Actor.Contact.heights(profile,Pose.CROUCHING,grade)==expected,"lower " + str(profile))
	p.body.equip_binding(&"wrist")
	check(p.held_height(hand)==Height.LOW, "restricted hand low only")
	p.body.take_off(&"wrist")
	check(is_equal_approx(duration(p, Pose.STANDING) * 2, standing), "rise is half sit to stand")
	var gain := p.balance.added - 3
	check(gain > 0, "unbraced rise adds fall")
	_leg_fall_gain(p, gain)
	p.body.equip_binding(&"footwear")
	check(p.body.wearing_heels,"heels fixture")
	check(is_equal_approx(duration(p,Pose.CROUCHING),sitting),"heels double crouch time")
	check(is_equal_approx(duration(p,Pose.STANDING),standing),"heels double rise time")
	check(is_equal_approx(p.balance.added,gain*2),"heels double rise gain")
	p.body.take_off(&"footwear")
	p.balance.clear()
	var wall := StaticBody2D.new()
	wall.collision_layer = Height.LOW | Height.MEDIUM | Height.HIGH
	var surface := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(2, 20)
	surface.shape = rect
	wall.add_child(surface)
	wall.position = p.position+Vector2(9,0)
	s.add_child(wall)
	await physics_frame
	await physics_frame
	check(p.has_back_support(),"wall fixture")
	duration(p,Pose.CROUCHING)
	duration(p,Pose.STANDING)
	check(p.balance.added==0, "braced rise adds no fall")
	wall.queue_free()
	await refresh()
	p.stamina=0.01
	p.set_posture(Pose.CROUCHING)
	p._advance_posture(1)
	check(p.posture==Pose.STANDING and p.posture_target<0 and p.balance.added==0,"unfunded crouch fails safely")
	p.stamina=p.stamina_limit
	press(KEY_F4)
	press(KEY_F4,false)
	check(p.posture_target == Pose.CROUCHING, "F4 crouch")
	if p.posture_target >= 0: p._advance_posture(10)
	await physics_frame
	await refresh()
	check(bar.buttons[Pose.CROUCHING].button_pressed, "selected posture")
	check(bar.size.x<=318 and bar.buttons[Pose.SUPINE].get_global_rect().end.x<=bar.get_global_rect().end.x+1, "buttons fit")
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().is_empty():
		await RenderingServer.frame_post_draw
		var screen := root.get_texture().get_image()
		screen.save_png(OS.get_cmdline_user_args()[0])
	check(Save._can_restore(State.capture(s)), "crouch save accepted")
	tap(bar.buttons[Pose.SITTING])
	check(p.posture_target==Pose.SITTING,"touch crouch to sit")
	if p.posture_target >= 0: p._advance_posture(10)
	duration(p,Pose.STANDING)
	await physics_frame
	await refresh()
	tap(bar.buttons[Pose.CROUCHING])
	check(p.posture_target == Pose.CROUCHING,"touch crouch")
	if p.posture_target >= 0: p._advance_posture(10)
	duration(p,Pose.STANDING)
	p.balance.clear()
	var drop = place(s,s.Loot.tool(1))
	var item = drop.item
	p.inventory.select(Slots.FEET)
	check(not p.can_crouch_pickup(Slots.FEET, Height.LOW), "feet do not trigger")
	check(drop.pickup_slot(p) == hand, "pickup: free hands crouch even with feet selected")
	p.inventory.select(hand)
	p.body.equip_binding(&"wrist")
	check(drop.pickup_slot(p)!=hand, "restricted hand cannot auto crouch")
	p.body.take_off(&"wrist")
	p.inventory.select(hand)
	await refresh()
	check(not p.can_crouch_pickup(hand,Height.MEDIUM) and not p.reaches_height(hand,Height.LOW,p.position), "no passive low reach")
	check(hud.prompt_target==drop and hud.door_prompt.text.contains("蹲下"),"auto pickup prompt")
	tap(hud.door_prompt)
	check(p.posture_target==Pose.CROUCHING and drop.item==item and not p.inventory.item_at(hand),"wait for crouch")
	for tick in 150:
		if p.posture_target!=Pose.CROUCHING:break
		await physics_frame
	check(p.inventory.item_at(hand)==item and p.posture_target==Pose.STANDING, "receive then rise")
	for tick in 200:
		if p.posture_target!=Pose.STANDING:break
		await physics_frame
	check(p.posture==Pose.STANDING and is_equal_approx(p.balance.added,gain),"automatic rise adds fall")
	p.inventory.remove_at(hand)
	await refresh()
	drop = place(s,s.Loot.tool(2))
	await refresh()
	press(KEY_E)
	press(KEY_E,false)
	check(p.posture_target==Pose.CROUCHING, "keyboard low pickup")
	drop.global_position += Vector2(50,0)
	if p.posture_target>=0: p._advance_posture(10)
	check(drop.item and not p.inventory.item_at(hand),"out of range never taken")
	if p.posture_target>=0: p._advance_posture(10)
	drop.global_position = p.global_position
	await refresh()
	s.try_interact(drop,&"interact")
	p._interrupt_movement()
	check(not p.inventory.item_at(hand) and p.crouch_pickup.is_empty(), "interrupt clears pickup")
	duration(p,Pose.CROUCHING)
	check(p.posture_target<0 and drop.item,"manual crouch never takes stale item")
	duration(p,Pose.STANDING)
	p.balance.clear()
	p.inventory.select(Slots.FEET)
	await refresh()
	s.try_interact(drop,&"interact")
	var data := State.capture(s)
	check(data.has("crouch_pickup") and Save._can_restore(data),"save pending pickup")
	var bad := data.duplicate(true)
	bad.crouch_pickup.item = -1
	check(not Save._can_restore(bad),"reject invalid pickup id")
	check(Save.load_run(self,data),"resume pickup")
	await scene_changed
	await physics_frame
	await refresh()
	s = current_scene
	p = s.player
	if p.posture_target==Pose.CROUCHING: p._advance_posture(10)
	check(p.inventory.item_at(hand)!=null and p.posture_target==Pose.STANDING, "restored item identity")
	check(p.inventory.selected == Slots.FEET, "pickup: restoring a hand pickup keeps the selected slot")
	p.inventory.select(hand)
	if p.posture_target>=0: p._advance_posture(10)
	var spare_drop = place(s,s.Loot.tool(1))
	var spare_item = spare_drop.item
	check(s.try_interact(spare_drop,&"interact") and p.posture_target==Pose.CROUCHING,"use other free hand")
	if p.posture_target>=0:p._advance_posture(10)
	check(p.inventory.remove_at(Slots.RIGHT_HAND)==spare_item,"other hand receives item")
	if p.posture_target>=0:p._advance_posture(10)
	p.inventory.remove_at(hand)
	var removed = place(s,s.Loot.tool(1))
	s.try_interact(removed,&"interact")
	removed.queue_free()
	await refresh()
	if p.posture_target>=0:p._advance_posture(10)
	check(not p.inventory.item_at(hand) and p.posture_target==Pose.STANDING,"deleted pickup never transferred")
	if p.posture_target>=0:p._advance_posture(10)
	p.balance.clear()
	await refresh()
	var low = s.Fixture.new()
	low.prepare("locker-low",true)
	low.scale = Vector2.ONE*s.FIXTURE_SCALE
	s.add_child(low)
	low.install_door()
	p.inventory.select(hand)
	low.global_position += p.global_position+Vector2.UP*12-low.door.interaction_point()
	p.marker.rotation = 0
	await physics_frame
	check(low.door.points_at_handle(low.global_position) and low.door.needs_crouch(p),"closed low locker has a crouch shortcut")
	check(s.try_interact(low.door,&"interact") and p.posture_target==Pose.CROUCHING,"low locker crouch starts")
	if p.posture_target>=0:p._advance_posture(10)
	check(low.door.is_gripped(),"low locker grip after crouch")
	low.door.release_grip()
	low.queue_free()
	p.apply_fitted_posture(Pose.STANDING,p.position)
	await refresh()
	var box = s.Fixture.new()
	box.prepare("toolbox",true)
	box.scale = Vector2.ONE*s.FIXTURE_SCALE
	box.position = p.position + Vector2(0,-19)
	s.add_child(box)
	box.install_door()
	box.door.opened = true
	var loot = s.Loot.tool(1)
	box.loot.assign([s.Loot.tool(3),loot])
	await physics_frame
	p.inventory.select(hand)
	check(s.accessible_slot(box,box.interaction_point(),loot)==hand,"low container in reach")
	check(s._receive_from_box(box,loot,hand) and not p.inventory.item_at(hand),"listed item waits")
	if p.posture_target>=0: p._advance_posture(10)
	check(p.inventory.item_at(hand)==loot and box.loot.size()==1, "selected box item only")
	if p.posture_target>=0: p._advance_posture(10)
	box.queue_free()
	await refresh()
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_UP
	for goal in [Pose.CROUCHING, Pose.STANDING]:
		pad.pressed = true
		root.push_input(pad,true)
		pad.pressed = false
		root.push_input(pad,true)
		check(p.posture_target==goal,"gamepad up toggles crouch")
		if p.posture_target>=0:p._advance_posture(10)
	p.balance.added = p.fall_limit()-0.1
	duration(p,Pose.CROUCHING)
	duration(p,Pose.STANDING)
	check(p.balance.checking(), "rise starts balance check")
	p.balance.clear()
	s.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await check_bed_pickup()
	await check_low_drawer()
	await create_timer(0.4).timeout
	print("CROUCH ",checks," checks ",errors," errors")
	quit(int(errors>0))
