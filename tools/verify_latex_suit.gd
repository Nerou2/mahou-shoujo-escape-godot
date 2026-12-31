extends "res://tools/verify_touch.gd"

const Portrait := preload("res://factory/portrait_panel.gd")
const Suit := &"suit"
const Fabric := preload("res://factory/display_options.gd")

func check_reflections() -> void:
	var art := Portrait.SuitArt.get_image()
	# The white specular streaks are part of the fabric, even at peak brightness.
	for area in [Rect2i(188,600,295,180), Rect2i(174,1200,330,220)]:
		check(art.get_region(area).detect_alpha() == Image.ALPHA_NONE, "opaque suit highlights " + str(area))
	var back := Portrait.SuitBack.get_image()
	for area in [Rect2i(193,235,145,118), Rect2i(420,910,270,365), Rect2i(350,1930,680,285)]:
		check(back.get_region(area).detect_alpha() == Image.ALPHA_NONE, "opaque back highlights " + str(area))
	check(back.get_pixel(30,150).a == 0.0, "transparent back margin")

func check_suit_motion(panel, rear: bool) -> void:
	var surface: MeshInstance2D = panel.suit_back.surface if rear else panel.figure.surface
	var mat: ShaderMaterial = surface.material
	var eye := surface.get_global_transform_with_canvas() * (Vector2(395, 478) if rear else Vector2(332, 302))
	check(mat.get_shader_parameter(&"pose_field") == (Portrait.SuitBackField if rear else Portrait.SuitFrontField), "view uses its own suit rig")
	var start: float = panel.suit_frame
	var last: Vector4
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		panel._clear_pointer()
		var event := InputEventMouseMotion.new()
		event.position = eye + direction * 26.0
		event.relative = direction
		root.push_input(event, true)
		panel._process(0.36)
		var gaze: Vector2 = mat.get_shader_parameter(&"look")
		var pose: Vector4 = mat.get_shader_parameter(&"suit_pose")
		check(gaze.dot(direction) > 0.50 and gaze.length() < 1.001, "suit gaze " + str(direction))
		check(pose != last, "standing suit motion")
		last = pose
		if not rear:
			check(panel.cloth_material.get_shader_parameter(&"suit_pose") == pose and panel.eyes_material.get_shader_parameter(&"suit_pose") == pose, "face layers follow suit")
	check(is_equal_approx(panel.suit_frame, fmod(start + 43.2, 420.0)), "suit clock advances once")
	panel._clear_pointer()
	panel._process(0.85)
	check(panel.look.length() < 0.01, "suit gaze settles")

const B := State.Binding
const Rear := B.SUIT_BACK

func check_rules(p, sheet) -> void:
	var body = p.body
	var suit = body.binding_at(Suit)
	check(suit == body.binding_at(Rear) and not body._worn.has(Rear), "single garment, two contacts")
	check(suit.level == 5 and suit.durability == 999 and suit.max_durability == 999, "fixed suit level and durability")
	for method in [Method.STRUGGLE, Method.SLIP, Method.CUT, Method.OIL, Method.UNTIE]:
		check(not suit.allows(method, 100) and not p.escape.can_start(Suit, method), "suit denies method " + str(method))
	suit.set_fit(0.2)
	suit.receive_escape_damage(5000, Method.STRUGGLE, true)
	body.apply_tool(Suit, Method.CUT, 10, true)
	check(suit.durability == 999 and not body.take_off(Suit), "no damage or direct release")
	check(body.trait_of("arm_bound") == 3 and body.trait_of("leg_bound") == 3 and body.palm_finger_count == 2 and body.forefoot_binding_count == 0, "arms and legs bound, forefeet free")
	for id in [body.Status.Id.WRIST, body.Status.Id.PALM, body.Status.Id.FINGERS, body.Status.Id.ARMS_BOUND, body.Status.Id.LEGS_BOUND, body.Status.Id.ANKLE]:
		check(id in body.active_effects, "suit effect " + str(id))
	check(body.covered_by_suit(&"neck") and body.covered_by_suit(&"ankle") and not body.covered_by_suit(&"sole") and not body.covered_by_suit(&"mouth"), "neck to ankle coverage")
	check((bool(body.trait_of("ankles_together")) and body.forefoot_binding_count == 0) and body.Status.Id.SOLE not in body.active_effects and body.Status.Id.TOES not in body.active_effects, "suit and ankle restraint still leave forefoot free")
	var wrist = body.binding_at(&"wrist")
	var start: float = wrist.durability
	body.apply_tool(&"wrist", Method.CUT, 20, true)
	check(body.binding_at(&"wrist") == wrist and wrist.durability == start and not body.take_off(&"wrist") and not p.escape.can_start(&"wrist", Method.STRUGGLE), "inner gear protected")
	check(body.add_lock(Suit) and not body.add_lock(Suit) and body.add_lock(Rear), "two separate locks")
	check(not body.open_zipper(Suit) and not body.open_zipper(Rear), "both sliders blocked")
	var key = current_scene.Loot.restraint_key()
	var bag = p.inventory
	p.magic_proficiency = 5
	bag.pockets[0] = key
	check(p.escape.telekinesis.use(bag.Slot.size(), key, Rear), "use pocket key on rear")
	p.escape.advance(15.0)
	sheet._end_field_read()
	check(not body.unlock(Rear) and body.is_worn(Suit) and not body.open_zipper(Suit), "unlock alone leaves garment")
	check(not key.can_use_on(suit, Rear) and suit.locked_at(Suit) and not suit.locked_at(Rear), "unlock only targeted slider")
	check(not p._valid_cast_lock(p.UNLOCK, Suit, suit) and p._valid_cast_lock(p.Talents.REMOTE, Suit, suit)
		and not p._valid_cast_lock(p.Talents.REMOTE, Rear, suit), "suit: hands are enclosed, only the locked slider accepts ranged magic")
	check(body.inspection_locks()[Suit] and not body.inspection_locks()[Rear], "inspect each slider")
	sheet._select(Rear)
	check(not sheet.unlock_spell.visible and not sheet.struggle.visible and not sheet.slip.visible, "open rear slider")
	sheet._select(Suit)
	check(sheet.unlock_spell.visible, "locked front slider")

func check_hook(p, hud, rear: bool, cancel := false, standing := false) -> void:
	var hook = p.hook_sources[0]
	var original = hook.mount_height
	hook.mount_height = hook.Height.HIGH if standing else hook.Height.MEDIUM
	p.apply_fitted_posture(p.Posture.STANDING if standing else p.Posture.CROUCHING, hook.global_position + hook.inward * 13)
	p.marker.global_rotation = (Vector2.DOWN if rear else Vector2.UP).angle_to(-hook.inward)
	var slot := Rear if rear else Suit
	if standing:
		p.strength = 9
		check(p.current_strength == 9 and not hook.available(p,slot), "neck: strength nine cannot latch standing")
		p.strength = 10
		check(p.current_strength == 10 and p.body.add_lock(slot) and not hook.available(p,slot), "neck: strength ten cannot bypass lock")
		check(p.body.unlock(slot), "neck: unlock high slider")
		hook.mount_height = hook.Height.MEDIUM
		check(not hook.available(p,slot), "neck: standing still requires high hook")
		hook.mount_height = hook.Height.HIGH
	check(hook.available(p,slot) and not hook.available(p,Suit if rear else Rear), "directional neck target")
	check(current_scene.interaction_target() == hook, "map finds hook")
	check(current_scene._finish_interaction(hook,0,&"interact"), "enter hook trial")
	var trial = hud.hook_trial
	if not trial: return
	var face: bool = not rear and p.body.is_worn(&"mouth") and not p.body.sealed_suit
	check(trial.points.size() == 1 + int(face) and trial.points.has(slot) and trial.back == rear and
			trial.points.has(&"mouth") == face, "only visible neck zipper and exposed front mouthpiece shown")
	var contact = trial.points[slot]
	var old: float = p.pleasure.value
	if standing:
		p.pleasure.value = 75
		check(p.current_strength < 10 and not hook.available(p,slot), "neck: use effective strength after penalties")
	else:
		p.pleasure.value = 50
		trial.advance(0.95,0,0)
		var base: float = contact.aim.x - (trial.x - 265 + contact.anchor.x)
		p.pleasure.value = 75
		trial.advance(0,0,0)
		var shifted: float = contact.aim.x - (trial.x - 265 + contact.anchor.x)
		check(absf(base) > 4 and absf(shifted - base*1.5) < 0.001, "suit live hook sway")
	p.pleasure.value = old
	trial.advance(0,0,0)
	trial.x += trial.pin.x - contact.aim.x
	for i in 26: trial.advance(0.05,0,1)
	if standing: check(contact.aim.y <= trial.pin.y - contact.radius, "neck: high slider clears the tip")
	for i in 20:
		if trial.finished: break
		# Once aligned, descend without starting another sideways hop.
		var steer := 0.0 if standing else clampf((trial.pin.x - contact.aim.x)/12.0,-1,1)
		trial.advance(0.05,steer,-1)
	check(p.zipper_hook == hook and p.body.is_worn(Suit), "downstroke catches without unzipping")
	if cancel:
		var garment = p.body.binding_at(Suit)
		var locks: int = garment.suit_locks
		check(current_scene.try_interact(hook, &"interact") and not hud.hook_trial and not p.zipper_hook and
				p.body.binding_at(Suit) == garment and garment.suit_locks == locks, "neck: release preserves slider locks " + slot)
		check(not p.can_request_posture(p.Posture.STANDING) and hook.attach(p, slot), "neck: support lost until reattached " + slot)
	if standing and p.zipper_hook:
		hook.pull(hook.inward, 1.0)
		check(is_equal_approx(hook.tension(), 0.5) and p.posture == p.Posture.STANDING, "neck: slow force from standing")
		hook.pull(hook.inward, 1.1)
		check(not p.zipper_hook and not p.body.is_worn(Suit) and p.posture != p.Posture.STANDING and p.bounce_left > 0, "neck: strength ten snaps high rear slider and falls")
	hook.mount_height = original

func rise_on_hook(p, hud) -> void:
	var bar = hud.get_node("PostureControls")
	var stand: Button = bar.buttons[p.Posture.STANDING]
	bar._refresh_actions()
	check(p.posture == p.Posture.CROUCHING and not p.has_back_support() and p.body.trait_of("leg_bound") == 3, "neck: crouched beyond wall support")
	check(not stand.disabled, "neck: latched zipper enables standing")
	var at: Vector2 = p.global_position
	var stamina: float = p.stamina
	tap(stand)
	check(p.posture_target == p.Posture.STANDING and p.zipper_hook != null, "neck: standing starts a timed rise")
	for i in 200:
		if p.posture_target < 0: break
		p._update_motion(0.05)
	check(p.posture == p.Posture.STANDING and p.global_position == at and p.stamina < stamina, "neck: rise costs stamina without moving")
	check(not p.zipper_hook and not p.body.is_worn(Suit), "neck: completed rise opens zipper")

func _guide_frame() -> void:
	# Let the preview render before the next guide action replaces its viewport.
	await process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw

func run() -> void:
	Fabric.settings_path = "user://suit-test-%s-%s.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	check_reflections()
	var slots = load("res://factory/save_slots.gd")
	seed(12538)
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.get_node("BodyInspector")
	var panel = hud.console.portrait
	var body = current_scene.player.body
	body.equip_binding(Suit)
	check(bool(body.trait_of("ankles_together")) and body.forefoot_binding_count == 0 and body.Status.Id.ANKLE in body.active_effects, "suit alone holds ankles together")
	check(body.trait_of("leg_bound") == 3 and body.Status.Id.LEGS_BOUND in body.active_effects, "suit still binds legs")
	var mover = current_scene.player
	var hopping: bool = mover.uses_standing_hop()
	check(mover.can_switch_gait(), "suit alone allows gait switch")
	mover.toggle_gait()
	check(mover.uses_standing_hop() != hopping, "switch gait while suited")
	mover.toggle_gait()
	var legs: ShaderMaterial = panel.leg_material
	for slot in body.ForefootEffects:
		var effect = body.ForefootEffects[slot]
		check(effect not in body.active_effects and body.forefoot_binding_count == 0, "no implicit forefoot effect " + str(slot))
		body.equip_binding(slot)
		check(body.forefoot_binding_count == 1 and effect in body.active_effects and not mover.can_switch_gait(), "independent foot effect " + str(slot))
		check(legs.get_shader_parameter(&"worn_slots") == 1 << body.LIMBS[1].find(slot), "suit shows only " + str(slot))
		check(body.take_off(slot) and (bool(body.trait_of("ankles_together")) and body.forefoot_binding_count == 0) and mover.can_switch_gait(), "foot item removable while suited " + str(slot))
		check(legs.get_shader_parameter(&"worn_slots") == 0, "suit clears " + str(slot))
	body.equip_binding(&"sole", State.Binding.Kind.FINE_ROPE, false, false, false, true, 0.0, -1, true)
	body.equip_binding(&"toes", State.Binding.Kind.TOE_CUFFS)
	var sole: int = 1 << body.LIMBS[1].find(&"sole")
	var toes: int = 1 << body.LIMBS[1].find(&"toes")
	check(legs.get_shader_parameter(&"worn_slots") == (sole | toes) and legs.get_shader_parameter(&"rope_slots") == sole and
			legs.get_shader_parameter(&"navy_slots") == sole and legs.get_shader_parameter(&"foot_plate") == Portrait.ToeCuffs,
			"suit shows the sole rope and toe cuffs together")
	body.equip_binding(&"footwear")
	check(legs.get_shader_parameter(&"wearing_heels") and legs.get_shader_parameter(&"worn_slots") == 0, "suit shows shoes replacing both bands")
	check(body.take_off(&"footwear") and not legs.get_shader_parameter(&"wearing_heels"), "suit clears shoes")
	check(body.open_zipper(Suit) and not body.trait_of("leg_bound") == 3 and not bool(body.trait_of("feet_bound")), "suit releases leg and ankle effects")
	body.equip_binding(&"wrist")
	body.equip_binding(&"ankle")
	body.equip_binding(&"mouth")
	var old_art = panel.figure.texture
	sheet._open()
	await process_frame
	sheet.trial.button_pressed = true
	sheet.region_buttons[1].pressed.emit()
	sheet.points[Suit].pressed.emit()
	await process_frame
	check(sheet.equip.is_visible_in_tree() and sheet.studio.source == load("res://items/models/gear/latex_suit_black.glb" if Fabric.suit_black else "res://items/models/gear/latex_suit.glb"), "suit fitting preview")
	sheet.equip.pressed.emit()
	check(body.is_worn(Suit) and sheet.selected_name.text == "乳胶全身拘束衣", "equip suit")
	check(hud.event_log.entries.back().words == "穿上了乳胶全身拘束衣", "suit: fitting names garment, not front slider")
	sheet.equip.pressed.emit()
	check(hud.event_log.entries.back().words == "脱下了乳胶全身拘束衣", "suit: manual removal without zipper message")
	sheet.equip.pressed.emit()
	sheet._close()
	await process_frame
	check(panel.figure.texture == Portrait.SuitArt and panel.gag.visible, "suit with face layers")
	check(panel.figure.surface.texture == Fabric.fabric(Portrait.SuitArt.resource_path), "suit surface follows outfit")
	check(not panel.arms.visible and panel.leg_material.get_shader_parameter("worn_slots") == 0, "no inner layers over suit")
	var flip: Button = hud.console.portrait_flip
	check(flip.is_visible_in_tree() and panel.figure.visible, "suit starts on front")
	check_suit_motion(panel, false)
	var front_frame: float = panel.suit_frame
	tap(flip)
	check(is_equal_approx(front_frame, panel.suit_frame), "flip preserves suit phase")
	check(panel.suit_back.is_visible_in_tree() and not panel.figure.visible and not panel.gag.is_visible_in_tree(), "isolated suit back")
	check_suit_motion(panel, true)
	var actor = current_scene.player
	actor.apply_fitted_posture(actor.Posture.SITTING, actor.global_position)
	panel._process(0.4)
	check(panel.suit_back.surface.material.get_shader_parameter(&"suit_pose") == Vector4.ZERO, "seated suit settles")
	actor.apply_fitted_posture(actor.Posture.STANDING, actor.global_position)
	panel._process(0.4)
	check(panel.suit_back.surface.material.get_shader_parameter(&"suit_pose") != Vector4.ZERO, "standing resumes suit")
	check(panel.suit_back.texture == Portrait.SuitBack and flip.text == "看正面" and flip.accessibility_name == "显示正面立绘", "suit back texture and action")
	sheet._select(&"wrist")
	await process_frame
	check(panel.suit_back.visible and is_equal_approx(panel.suit_back.get_rect().end.y, panel.size.y), "selection keeps bottom alignment")
	tap(flip)
	check(panel.figure.visible and panel.gag.visible and not panel.suit_back.visible, "restore front layers")
	var trial = hud.get_node("StruggleTrial")
	trial.portrait.present(body, Suit)
	check(trial.portrait.still.figure.texture == Portrait.SuitArt, "trial portrait")
	check_rules(current_scene.player, sheet)
	check_hook(current_scene.player, hud, true, true)
	var saved = State.capture(current_scene)
	check(slots._can_restore(saved) and slots.load_run(self, saved), "reload suit")
	await scene_changed
	await physics_frame
	hud = current_scene.get_node("Overlay/Location")
	sheet = hud.get_node("BodyInspector")
	panel = hud.console.portrait
	body = current_scene.player.body
	sheet._select(Suit)
	check(body.is_worn(Suit) and panel.figure.texture == Portrait.SuitArt, "restored suit")
	sheet._select(&"wrist")
	if sheet.launcher.is_visible_in_tree():
		tap(sheet.launcher)
	else:
		var inspect := InputEventAction.new()
		inspect.action = &"inspect_body"
		inspect.pressed = true
		root.push_input(inspect)
		inspect.pressed = false
		root.push_input(inspect)
	await process_frame
	check(sheet.studio.is_visible_in_tree(), "wrist model opens in equipment details")
	check(sheet.studio.model != null and sheet.studio.texture.texture == sheet.studio.viewport.get_texture(), "model after suit")
	tap(sheet.close_button)
	sheet._select(Suit)
	await process_frame
	tap(hud.console.portrait_flip)
	check(panel.suit_back.visible, "restored suit flip")
	check(body.binding_at(Suit).suit_locks == 1 and current_scene.player.zipper_hook != null, "rear latch and front lock saved")
	var player = current_scene.player
	var history = hud.event_log.entries
	var count: int = history.size()
	rise_on_hook(player, hud)
	check(not body.is_worn(Suit) and panel.figure.texture == old_art, "rear release despite front lock")
	check(history.slice(count).filter(func(entry): return entry.cue in [&"open", &"unequip"]).size() == 1 and
			history.back().words == "拉开了后颈拉链，乳胶全身拘束衣脱落",
			"suit: one rear release notice despite front lock")
	check(not panel.leg_material.get_shader_parameter(&"suit_enabled") and panel.leg_material.get_shader_parameter(&"pose_field") == Portrait.PoseField, "normal rig after removal")
	check(not panel.suit_back.visible and not hud.console.portrait_flip.visible, "remove last rear view")
	check(body.is_worn(&"wrist") and body.is_worn(&"ankle") and panel.arms.visible and panel.leg_material.get_shader_parameter("worn_slots") != 0, "inner gear restored")
	body.equip_binding(&"armbinder")
	var sleeve = body.binding_at(&"armbinder")
	body.equip_binding(Suit)
	check(not body.open_zipper(&"armbinder") and body.add_lock(Rear), "inner zipper blocked")
	check_hook(player, hud, false, true)
	check(body.add_lock(Suit) and not player.zipper_hook, "locking the latched slider disconnects it")
	check(not player.can_request_posture(player.Posture.STANDING), "neck: detached zipper supplies no support")
	check(body.unlock(Suit) and history.back().words == "打开了前颈拉链的锁", "suit: unlock names actual slider")
	check_hook(player, hud, false)
	rise_on_hook(player, hud)
	body.equip_binding(Suit)
	player.hook_sources[0].remaining = player.hook_sources[0].CAPACITY[player.hook_sources[0].quality]
	check(body.add_lock(Rear), "suit: prepare front snap")
	check_hook(player, hud, false)
	player.strength = 15
	count = history.size()
	if player.zipper_hook: player.zipper_hook.pull(player.zipper_hook.inward, 2.1)
	check(history.size() == count + 1 and history.back().words == "前颈拉链崩开，乳胶全身拘束衣脱落",
			"suit: one front snap notice")
	check(not body.is_worn(Suit) and body.binding_at(&"armbinder") == sleeve, "front release preserves sleeve")
	body.open_zipper(&"armbinder")
	body.equip_binding(Suit)
	player.hook_sources[0].remaining = player.hook_sources[0].CAPACITY[player.hook_sources[0].quality]
	check_hook(player, hud, true, false, true)
	for front in body.Upper.Front.values():
		check(body.equip_upper_rope(front, body.Upper.Back.STRAIGHT, 2, 1.0, true), "straight rope")
		var rope = body.upper_rope
		body.equip_binding(Suit)
		check(body.is_worn(Suit) and body.upper_rope == rope and not body.remove_upper_rope(), "straight rope under suit")
		check(body.open_zipper(Suit) and body.upper_rope == rope, "rope survives release")
		body.remove_upper_rope()
	hud.get_node("PauseMenu")._return_to_title()
	await scene_changed
	var book = load("res://factory/field_guide.gd").new()
	current_scene.add_child(book)
	await _guide_frame()
	book._switch_page(Guide.Page.BINDINGS)
	await _guide_frame()
	book._filter("乳胶全身拘束衣")
	await _guide_frame()
	check(book.heading.text == "乳胶全身拘束衣" and book.studio.source == preload("res://items/models/gear/latex_suit.glb"), "guide search and preview")
	var choices := {}
	for button in book.reader.find_children("*","Button",true,false):
		choices[button.text] = button
	check(not choices.has("黑色") and not choices.has("蓝色"),"guide has no suit color controls")
	for label in ["背面","正面"]:
		tap(choices[label])
		await _guide_frame()
		check(choices[label].button_pressed and (book.studio.yaw > 0) == (label=="背面"),"guide suit facing " + label)
	book.queue_free()
	var wardrobe := preload("res://pixel_top/residence/outfits.gd").new()
	root.add_child(wardrobe)
	wardrobe.tabs[1].pressed.emit()
	wardrobe.filters[3].pressed.emit()
	for black in [true,false,true]:
		wardrobe.choices[wardrobe.Suit+int(black)].pressed.emit()
		check(Fabric.suit_black==black and wardrobe.preview.texture.resource_path.contains("_black")==black,"wardrobe suit preview")
	wardrobe.free()
	Fabric.settings_path = Fabric.settings_path
	check(Fabric.suit_black, "reload black finish")
	check(Fabric.fabric(Portrait.SuitIIArt.resource_path) == Portrait.SuitIIArt, "type II unchanged")
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	current_scene.player.body.equip_binding(Suit)
	await process_frame
	var console = current_scene.get_node("Overlay/Location").console
	var display = console.portrait
	check(display.figure.surface.texture.resource_path.ends_with("/hero_latex_suit_black.png"), "guide finish reaches gameplay front")
	tap(console.portrait_flip)
	check(display.suit_back.surface.texture.resource_path.ends_with("/hero_latex_suit_back_black.png"), "guide finish reaches gameplay back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Fabric.settings_path))
	await create_timer(0.4).timeout
	print("SUIT ",checks," checks ",errors," errors")
	quit(int(errors>0))
