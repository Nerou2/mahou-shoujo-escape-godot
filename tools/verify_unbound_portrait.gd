extends "res://tools/verify_touch.gd"

const Portrait := preload("res://factory/portrait_panel.gd")
const Kind := Portrait.Body.Binding.Kind

# A preview can select the free pose before the previous equipment lookup clears.
class PreviewBody extends Portrait.Body:
	var free_pose := false
	func has_bindings(except_garter := false) -> bool:
		return not free_pose and super.has_bindings(except_garter)

func _check_layer_isolation(panel: Portrait) -> void:
	var model := PreviewBody.new()
	model.primary_family = model.Binding.Family.LEATHER
	model.equip_binding(&"mouth",Kind.CLOTH_GAG)
	model.equip_binding(&"eyes",Kind.BLINDFOLD)
	model.equip_binding(&"neck",Kind.BELL_COLLAR)
	model.equip_binding(&"mid_thigh")
	model.equip_binding(&"ankle",Kind.ANKLE_SHACKLES)
	model.equip_binding(&"footwear",Kind.HIGH_HEELS)
	model.equip_binding(&"wrist")
	model.nipple_rings = true
	model.equip_egg(&"vagina_inner")
	model.equip_insert()
	model.equip_wand()
	panel.show_equipment(model)
	var legs := panel.leg_material
	check(panel.figure.texture == Portrait.BaseArt and panel.gag.visible and panel.blindfold.visible and panel.collar.visible, "ordinary face plates present before switch")
	check(legs.get_shader_parameter("worn_slots") != 0 and legs.get_shader_parameter("cuff_pose") == 7 and legs.get_shader_parameter("wearing_heels"), "ordinary leg plates present before switch")
	check(panel.rings.texture and panel.egg_lead.texture and panel.insert_layer.texture and panel.wand.texture, "ordinary accessory plates present before switch")
	model.free_pose = true
	for sealed in [false,true]:
		if sealed: model.fit_iron_suit()
		panel.show_equipment(model)
		var label := "type II" if sealed else "free"
		check(panel.figure.texture == (Portrait.SuitIIArt if sealed else Portrait.UnboundArt), label + " canvas")
		for child in panel.figure.get_children():
			if not child is Portrait.StandingLayer or (sealed and child == panel.blindfold): continue
			check(not (child.visible and child.surface.visible and child.surface.texture), label + " rejects ordinary plate " + str(child.texture))
		check(not panel.blindfold.visible or (sealed and panel.blindfold.texture == preload("res://factory/art/suit_ii_blindfold.png")), label + " blindfold registration")
		check(legs.get_shader_parameter("worn_slots") == 0 and legs.get_shader_parameter("cuff_pose") == 0 and not legs.get_shader_parameter("wearing_heels"), label + " no ordinary foot or leg plates")
		panel.set_blindfold_opacity(0.0)
		panel.refresh_expression(model)
		check(not panel.eye_expression.visible and panel.message_face().size() == (2 if sealed else 1), label + " no ordinary face after slider or speech refresh")
		panel.set_blindfold_opacity(1.0)
	model.free()

func point_mouse(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.relative = Vector2.ONE
	root.push_input(event, true)

func _capture(label: String) -> void:
	if OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + label)

func _check_gaze(panel, back) -> void:
	var mat: ShaderMaterial = back.shader_material
	var eye: Vector2 = back.get_global_transform_with_canvas() * Vector2(671, 530)
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		panel._clear_pointer()
		point_mouse(eye + direction * 29.0)
		panel._process(0.26)
		var gaze: Vector2 = mat.get_shader_parameter(&"back_look")
		check(gaze.dot(direction) > 0.58 and gaze.length() < 1.001, "eye direction " + str(direction))
		# Compare the four gaze directions at the same phase of the breathing cycle.
		back.seek(63.0)
		await _capture("back_" + str(direction))
	panel._clear_pointer()
	panel._process(0.85)
	check(panel.look.length() < 0.01, "gaze settles after leaving the window")
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_A
		key.pressed = down
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		panel._process(0.42)
		check(panel.look.x < -0.9 if down else absf(panel.look.x) < 0.04, "keyboard follows and releases")
	for value in [1.0, 0.0]:
		var stick := InputEventJoypadMotion.new()
		stick.axis = JOY_AXIS_LEFT_X
		stick.axis_value = value
		Input.parse_input_event(stick)
		Input.flush_buffered_events()
		panel._process(0.42)
		check(absf(panel.look.x - value) < 0.04, "stick follows and releases")

func run() -> void:
	var slots = load("res://factory/save_slots.gd")
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.get_node("BodyInspector")
	var panel = hud.console.portrait
	var flip: Button = hud.console.portrait_flip
	var body = current_scene.player.body
	body.primary_family = body.Binding.Family.LEATHER
	for site in body._worn.keys():
		body.unlock(site)
		body.take_off(site)
	_check_layer_isolation(panel)
	panel.show_equipment(body)
	sheet._select(&"wrist")
	await process_frame
	check(panel.figure.texture == panel.UnboundArt and panel.figure.visible and flip.is_visible_in_tree(), "unbound offers back from front")
	check(not flip.get_global_rect().intersects(hud.console.item_dock.get_global_rect()), "flip clears inventory")
	tap(flip)
	var back = panel.unbound_back
	if not back:
		check(false, "back was not created")
		quit(1)
		return
	check(back.is_visible_in_tree() and not panel.figure.visible and sheet.selected == &"wrist", "flip preserves selection")
	check(back.last_frame == 432 and back.fps == 60, "full breathing loop")
	var mat: ShaderMaterial = back.shader_material
	var frame: float = mat.get_shader_parameter(&"motion_frame")
	await process_frame
	await process_frame
	check(mat.get_shader_parameter(&"motion_frame") != frame, "automatic breathing")
	panel.set_process(false)
	back.seek(431.5)
	panel._process(1.0 / 60.0)
	check(is_equal_approx(mat.get_shader_parameter(&"motion_frame"), 0.5), "continuous wrap")
	sheet._select(&"ankle")
	check(back.visible and not panel.figure.visible, "selection keeps pinned back")
	await _check_gaze(panel, back)
	tap(flip)
	check(panel.figure.visible and not back.visible, "return to front")
	point_mouse(Vector2(90, 180))
	panel._process(0.6)
	check(panel.leg_material.get_shader_parameter(&"look").x < -0.8, "front gaze restored")
	tap(flip)
	body.nipple_rings = true
	check(panel.figure.visible and not back.visible and not flip.visible, "accessory invalidates unbound back")
	body.nipple_rings = false
	check(flip.visible and panel.figure.visible and sheet.selected == &"ankle", "accessory returns to unbound front")
	tap(flip)
	body.equip_binding(&"eyes")
	check(not back.visible and not flip.visible and panel.figure.visible, "ordinary binding clears back")
	body.take_off(&"eyes")
	check(panel.figure.visible and flip.visible, "last binding restores front")
	tap(flip)
	body.equip_binding(&"armbinder", body.Binding.Kind.ARMBINDER)
	sheet._select(&"armbinder")
	check(not back.visible and panel.armbinder_motion.visible, "sleeve takes over")
	var initial: Vector2 = panel.size
	var sleeve_scale: Vector2 = panel.armbinder_motion.scale
	var back_scale: Vector2 = back.scale
	panel.size = initial * 0.8
	check(panel.armbinder_motion.scale.x < sleeve_scale.x and back.scale.x < back_scale.x, "both motions follow a sidebar resize")
	panel.size = initial
	body.take_off(&"armbinder")
	check(panel.figure.visible and not panel.armbinder_motion.visible and not back.visible, "sleeve removal resets facing")
	tap(flip)
	body.equip_binding(&"suit")
	check(not back.visible and panel.figure.visible and panel.figure.texture == panel.SuitArt, "suit resets facing")
	tap(flip)
	check(panel.suit_back.visible and not back.visible, "suit keeps its own back")
	body.open_zipper(&"suit")
	tap(flip)
	check(panel.unbound_back == back and back.visible and not panel.suit_back.visible, "same idle resumes")
	panel.set_process(true)
	hud.get_node("PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("UNBOUND ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
