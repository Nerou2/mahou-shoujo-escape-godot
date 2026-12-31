extends "res://tools/verify_rope_qte.gd"

const Upper := Binding.Upper
const Chest := &"nipples"
const Outer := &"nipples_outer"
const Hand := preload("res://player/inventory.gd").Slot.LEFT_HAND
const Loot := preload("res://factory_loot.gd")

func _stock_tool(method: int):
	# The saved tool must retain its ID in the original cabinet stock.
	for box in current_scene.containers:
		for item in box.loot:
			if item.use_method == method and item.maximum_uses >= 2:
				box.loot.erase(item)
				return item
	return null

func _paused_replacement() -> void:
	for method in [Method.OIL, Method.CUT]:
		seed(31417 if method == Method.OIL else 31416) # Keep each tool in the original cabinet stock.
		change_scene_to_file(State.Slots.DEBUG_MAP)
		await scene_changed
		await physics_frame
		var player = current_scene.player
		var body = player.body
		var menu = current_scene.get_node("Overlay/Location/PauseMenu")
		body.primary_family = Binding.Family.ROPE
		body.equip_upper_rope(Upper.Front.BOX, Upper.Back.JAPANESE)
		var site := Chest if method == Method.OIL else Outer
		if site == Outer: body.equip_binding(Chest, Binding.Kind.TENSION_RING)
		body.set_sample_worn(site, true, Binding.Kind.BELT)
		var belt = body.binding_at(site)
		var tool = _stock_tool(method)
		check(tool and player.inventory.receive(tool, Hand, player.held_height(Hand), player.held_height(Hand)), "chest: stock tool %d" % method)
		if not tool: return
		var mana: float = player.mana
		check(player.escape.telekinesis.use(Hand, tool, site), "chest: begin remote action on belt")
		player.escape.advance(0.4)
		var progress: float = player.escape.progress
		check(progress > 0.0 and menu.open_menu(), "chest: pause a live tool action")
		menu._console()
		body.set_sample_worn(Chest, site == Chest, Binding.Kind.TENSION_RING)
		var moved := Outer if site == Chest else Chest
		var saved := State.capture(current_scene)
		check(player.escape.target == belt and player.escape.slot == moved and player.escape.progress == progress and
				saved.has("action") and saved.action.slot == moved and State.Slots._can_restore(saved), "chest: keep tool and progress on the same moved belt")
		body.set_sample_worn(Chest, site == Outer, Binding.Kind.TENSION_RING)
		body.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.STRAIGHT, 3, 1.0, true)
		check(player.escape.target == belt and player.escape.slot == site and player.escape.progress == progress, "chest: same belt after front swap")
		for toggle in menu.switches:
			if toggle.get_meta(&"slot") == Chest and toggle.get_meta(&"kind") == Binding.Kind.ROPE:
				check(not toggle.disabled, "chest: replacement enabled")
				toggle.button_pressed = true
		menu._home()
		saved = State.capture(current_scene)
		check(body.binding_at(site).is_chest_rope and not player.escape.target and not saved.has("action")
				and State.Slots._can_restore(saved), "chest: swap cancels before saving %d" % method)
		menu._resume()
		if not State.Slots.load_run(self, bytes_to_var(var_to_bytes(saved))):
			check(false, "chest: restore after replacing belt")
			return
		await scene_changed
		player = current_scene.player
		player.escape.advance(10.0)
		check(not player.escape.target and player.body.binding_at(site).durability == 108.0 and
				player.inventory.item_at(Hand).uses_spent == 0 and player.mana == mana, "chest: no action or costs rebound to replacement")
		if method == Method.CUT:
			tool = player.inventory.item_at(Hand)
			var rope = player.body.binding_at(Outer)
			check(player.escape.telekinesis.use(Hand, tool, Outer), "chest: start cut on new rope")
			player.escape.advance(0.4)
			progress = player.escape.progress
			player.body.set_sample_worn(Chest, false, Binding.Kind.TENSION_RING)
			player.body.equip_upper_rope(Upper.Front.BOX, Upper.Back.STRAIGHT, 2, 1.0, true)
			saved = State.capture(current_scene)
			check(player.escape.target == rope and player.escape.slot == Chest and player.escape.progress == progress and
					saved.has("action") and saved.action.slot == Chest and State.Slots._can_restore(saved), "chest: migrated rope holds the live action")
			if not State.Slots.load_run(self, bytes_to_var(var_to_bytes(saved))):
				check(false, "chest: restore live cut after ring removal")
				return
			await scene_changed
			player = current_scene.player
			check(player.escape.target == player.body.binding_at(Chest) and player.escape.progress == progress, "chest: restored cut follows rope")
			player.escape.advance(10.0)
			check(not player.escape.target and player.inventory.item_at(Hand).uses_spent == 1 and player.mana == mana - 1.0, "chest: migrated cut spends exactly once")
		elif method == Method.OIL:
			player.body.set_sample_worn(Chest, true, Binding.Kind.BELT, false, false)
			var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
			player.body.apply_tool(Chest, Method.OIL, 0.249)
			trial.inspector._select(Chest)
			trial.inspector._act(Method.STRUGGLE)
			check(trial.live and player.escape.balance, "chest: begin real belt QTE")
			if trial.live:
				_score(trial)
				saved = State.capture(current_scene)
				check(not player.body.is_worn(Chest) and saved.has("trial") and saved.trial.has("removed") and
						not saved.has("action") and State.Slots._can_restore(saved), "chest: spent belt preserves its finished QTE summary")
				trial._close()
		unload_current_scene()

func _anchor_release(player) -> void:
	var body = player.body
	for method in [Method.STRUGGLE, Method.SLIP]:
		body.equip_upper_rope(Upper.Front.BOX, Upper.Back.STRAIGHT)
		body.equip_binding(Outer)
		var anchor = body.binding_at(&"above_elbow")
		anchor.receive_escape_damage(anchor.remaining_for(method) - 1.0, method, true)
		check(player.escape.start(&"above_elbow", method), "chest: start arm release %d" % method)
		player.escape.advance(10.0)
		check(not body.is_worn(&"above_elbow") and not body.is_worn(Outer) and body.is_worn(&"mid_upper_arm"),
				"chest: one arm release drops the wrap %d" % method)
		body.remove_upper_rope()
	body.equip_upper_rope(Upper.Front.BOX, Upper.Back.STRAIGHT)
	body.equip_binding(Outer)
	body.binding_at(&"above_elbow").receive_escape_damage(119.9, Method.STRUGGLE, true)
	body.binding_at(&"below_elbow").receive_escape_damage(65.0, Method.STRUGGLE, true)
	check(player.escape.start(&"below_elbow", Method.STRUGGLE), "chest: start adjacent struggle")
	player.escape.advance(1.0)
	player.escape.cancel()
	check(body.is_worn(&"below_elbow") and not body.is_worn(&"above_elbow") and not body.is_worn(Outer),
			"chest: indirect arm release also drops the wrap")
	body.remove_upper_rope()

func _chest_rope(player) -> void:
	var body = player.body
	var ring = body.binding_at(Chest)
	body.equip_binding(Chest, Binding.Kind.ROPE)
	check(not body.is_worn(Outer) and not body.can_equip_chest_rope(), "chest: reject standalone rope")
	for point in Upper.CHEST_ANCHORS: body.equip_binding(point)
	body.set_sample_worn(Outer, true, Binding.Kind.ROPE)
	check(not body.is_worn(Outer), "chest: ordinary arm ropes cannot support a chest wrap")
	for point in Upper.CHEST_ANCHORS: body.take_off(point)
	_anchor_release(player)
	for front in Upper.Front.values():
		check(body.equip_upper_rope(front, Upper.Back.STRAIGHT), "chest: fit front %d" % front)
		for point in Upper.CHEST_ANCHORS:
			body.equip_binding(Chest, Binding.Kind.ROPE)
			var wrap = body.binding_at(Outer)
			check(wrap and wrap.is_chest_rope and body.active_gear.has(wrap), "chest: supported outer rope")
			if not wrap: return
			check(not wrap.trait_of("slip_track") and wrap.slip_durability == 0.0 and not wrap.trait_of("lockable"), "chest: no slip or lock")
			for method in Method.values():
				check(wrap.allows(method, 20) == (method in [Method.UNTIE, Method.CUT]), "chest: method %d" % method)
			check(not player.escape.start(Outer, Method.STRUGGLE) and not player.escape.start(Outer, Method.SLIP), "chest: reject QTEs")
			check(not player.escape.can_untie(Outer), "chest: back prevents hand removal")
			body.apply_tool(Outer, Method.OIL, 1.0)
			wrap.receive_escape_damage(100.0, Method.STRUGGLE, false)
			check(wrap.durability == 108.0 and wrap.oiled_slips == 0, "chest: no oil or linked wear")
			check(body.set_sample_upper_piece(point, false), "chest: remove supporting rope")
			check(not body.is_worn(Outer) and not body.active_gear.has(wrap) and body.binding_at(Chest) == ring, "chest: lose only outer rope")
			body.equip_binding(Outer)
			check(not body.is_worn(Outer) and Binding.Kind.ROPE not in body.sample_kinds(Outer), "chest: no refit without both anchors")
			body.set_sample_upper_piece(point, true)
			check(not body.is_worn(Outer), "chest: refit does not regrow the rope")
		body.remove_upper_rope()
	body.equip_upper_rope(Upper.Front.BOX, Upper.Back.STRAIGHT)
	body.equip_binding(Outer)
	var chest = body.binding_at(Outer)
	body.apply_tool(Outer, Method.CUT, 0.05)
	check(is_equal_approx(chest.durability,64.8), "chest: normal rope cutting factor")
	body.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.STRAIGHT, 3, 1.0, true)
	check(body.binding_at(Outer) == chest and is_equal_approx(chest.durability,64.8), "chest: atomic front swap preserves wear")
	body.equip_binding(Binding.SUIT_FRONT)
	body.apply_tool(Outer, Method.CUT, 1.0, true)
	check(body.is_worn(Binding.SUIT_FRONT) and is_equal_approx(chest.durability,64.8) and not body.can_equip_chest_rope(), "chest: suit blocks access")
	body.set_sample_worn(Binding.SUIT_FRONT, false)
	for point in Upper.BACK_SLOTS: body.take_off(point)
	check(body.trait_of("arm_bound") == 1 and player.escape.can_untie(Outer), "chest: remaining front ropes allow hand removal")
	check(not ring.is_chest_rope and not ring.allows(Method.CUT) and player.escape.can_untie(Chest) == player.escape.hand_reaches(Chest),
			"chest: inner ring keeps its own removal methods")
	for pose in player.Posture.values():
		player.apply_fitted_posture(pose, player.global_position)
		check(player.escape.can_untie(Outer) == player.escape.hand_reaches(Outer), "chest: obey hand reach for posture %d" % pose)
		if pose in [player.Posture.STANDING, player.Posture.CROUCHING, player.Posture.SITTING]:
			check(player.escape.can_untie(Outer), "chest: hand removal in posture %d" % pose)
	player.apply_fitted_posture(player.Posture.STANDING, player.global_position)
	body.equip_binding(&"wrist", Binding.Kind.HANDCUFFS)
	check(not player.escape.hand_reaches(Outer) and not player.escape.can_untie(Outer), "chest: wrist blocks hand reach")
	body.unlock(&"wrist")
	var knife := Loot.tool(4)
	player.inventory.confiscate()
	check(player.inventory.receive(knife, Hand, player.held_height(Hand), player.held_height(Hand)), "chest: hold knife")
	check(player.escape.start(Outer, Method.CUT, Hand), "chest: cut by hand with only front ropes")
	player.escape.advance(10.0)
	check(knife.uses_spent == 1 and not body.is_worn(Outer) and body.can_equip_chest_rope(), "chest: cut leaves support intact")
	body.equip_binding(Outer)
	for point in Upper.SHOULDERS: body.take_off(point)
	check(body.is_worn(Outer) and player.escape.start(Outer, Method.UNTIE), "chest: shoulder removal leaves hand untie")
	player.escape.advance(10.0)
	check(not body.is_worn(Outer) and body.binding_at(Chest) == ring and body.can_equip_chest_rope(), "chest: untie leaves ring and arms")
	body.set_sample_worn(Chest, false)
	body.set_sample_worn(Chest, true, Binding.Kind.BELT)
	var leather = body.binding_at(Chest)
	check(not leather.is_chest_rope and leather.trait_of("slip_track") and leather.allows(Method.STRUGGLE) and
			player.escape.can_untie(Chest) == player.escape.hand_reaches(Chest), "chest: same site keeps ordinary belt methods")
	body.set_sample_worn(Chest, true, Binding.Kind.ROPE)
	chest = body.binding_at(Chest)
	check(chest.is_chest_rope and player.escape.can_untie(Chest), "chest: wrap in inner slot")
	body.apply_tool(Upper.CHEST_ANCHORS[0], Method.CUT, 1.0)
	check(not body.is_worn(Chest) and not body.active_gear.has(chest), "chest: cut anchor releases inner wrap")
	body.set_sample_upper_piece(Upper.CHEST_ANCHORS[0], true)
	body.equip_binding(Chest)
	check(player.escape.start(Chest, Method.UNTIE), "chest: begin untie before arm replacement")
	body.set_sample_worn(&"above_elbow", true, Binding.Kind.ROPE)
	check(not player.escape.target and not body.is_worn(Chest), "chest: arm replacement cancels pending untie")
	body.set_sample_worn(&"above_elbow", false)
	body.set_sample_upper_piece(&"above_elbow", true)
	body.equip_binding(Chest)
	body.set_sample_worn(&"armbinder", true, Binding.Kind.ARMBINDER)
	check(body.is_worn(&"armbinder") and body.upper_rope and body.is_worn(Chest), "chest: sleeve retains straight set and wrap")
	body.set_sample_worn(&"armbinder", false)
	body.remove_upper_rope()
	body.equip_binding(Chest, Binding.Kind.TENSION_RING)

func check_ring_light(plate: AtlasTexture, left: Vector2i, right: Vector2i) -> void:
	var pixels := plate.atlas.get_image()
	var offset := Vector2i(plate.region.position - plate.margin.position)
	# The emissive center is brighter than the pink spill on either side.
	for point in [left, right]:
		var core := pixels.get_pixelv(offset + point)
		check(core.a > 0.9 and core.r > 0.95 and core.g > 0.75 and core.b > 0.9, "ring light on metal")
		for side in [Vector2i.LEFT, Vector2i.RIGHT]:
			var spill := pixels.get_pixelv(offset + point + side * 2)
			check(spill.a > 0.9 and spill.r > 0.75 and spill.b > spill.g + 0.16 and spill.g < core.g - 0.12, "pink falloff on both edges")

func run() -> void:
	var slots = load("res://factory/save_slots.gd")
	await _paused_replacement()
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.get_node("BodyInspector")
	var portrait = hud.console.portrait
	var body = current_scene.player.body
	body.primary_family = State.Binding.Family.LEATHER
	var site := &"nipples"
	sheet._select(site)
	tap(sheet.launcher)
	await process_frame
	await process_frame
	check(sheet.nipple_rings.is_visible_in_tree() and not portrait.rings.surface.visible, "rings initially absent")
	var count = body.restraint_count
	tap(sheet.nipple_rings)
	await process_frame
	check(body.nipple_rings and sheet.selected == site, "tap toggles accessory without changing selection")
	check(body.restraint_count == count and body.binding_at(site).motor != null, "ring occupies inner slot without extra restraint")
	var single = portrait.ChestLayers.get_frame_texture(&"rings", portrait.RingFrame.SINGLE)
	check(portrait.rings.current == single and portrait.rings.surface.visible, "ring-only layer")
	check_ring_light(single, Vector2i(208,801), Vector2i(487,788))
	tap(sheet.close_button)
	await process_frame
	check(not paused, "chest: return to play after fitting")
	for full in [false, true]:
		if full:
			body.equip_binding(&"wrist")
			body.equip_binding(&"mid_forearm")
		for color in range(3):
			body.equip_binding(site,body.Binding.Kind.BELT,false,false,color==1,color==2)
			var item = body.binding_at(&"nipples_outer")
			var leather = portrait.chest.current
			var expected = portrait.NavyLayers if color==2 else portrait.ChestLayers
			check(leather == expected.get_frame_texture(&"chest_black" if color==1 else &"chest",int(full)), "belt palette preserved")
			var plate = portrait.rings.current
			check(item and leather and plate and plate != single, "combined belt and ring plate")
			if not plate: continue
			check(plate == portrait.ChestLayers.get_frame_texture(&"rings", 2 if full else 1), "torso mask matches posture")
			var pixels = plate.atlas.get_image()
			for pt in [Vector2i(206,745),Vector2i(493,742)]:
				check(pixels.get_pixelv(pt+Vector2i(plate.region.position-plate.margin.position)).a>0.9,"exposed skin retained")
			check_ring_light(plate, Vector2i(215,810 if full else 811), Vector2i(481,799 if full else 797))
			for pt in [Vector2i(206,781),Vector2i(488,765)]:
				check(pixels.get_pixelv(pt+Vector2i(plate.region.position-plate.margin.position)).a==0.0,"belt stays visible")
			body.nipple_rings = false
			check(not portrait.rings.surface.visible and portrait.chest.current == leather and body.binding_at(site) == item, "belt alone unchanged")
			body.nipple_rings = true
			check(portrait.rings.current == plate and body.binding_at(&"nipples_outer") == item, "rings after belt")
		body.set_sample_worn(&"nipples_outer",false)
		check(portrait.rings.current == single and not portrait.chest.surface.visible, "remove belt restores rings")
	body.equip_binding(site)
	body.motor.switch_mode(2)
	body.motor.offset = 0
	body.motor.advance(2.0,func(_band): pass,func(): pass)
	var saved_charge = body.motor.charge
	var saved_clip = body.motor.clip
	var data = State.capture(current_scene)
	check(slots._can_restore(data) and slots.load_run(self,data),"reload together")
	await scene_changed
	hud = current_scene.get_node("Overlay/Location")
	check(hud.get_node("BodyInspector").nipple_rings.button_pressed and hud.console.portrait.rings.surface.visible and hud.console.portrait.chest.surface.visible,"restored accessory and belt")
	var loaded = current_scene.player.body.motor
	check(loaded.mode == 2 and loaded.clip == saved_clip and loaded.charge <= saved_charge and loaded.elapsed >= 2000 and loaded.elapsed < 3000,"saved running motor")
	data.actor.wear[site] = data.actor.wear[&"nipples_outer"]
	data.actor.wear.erase(&"nipples_outer")
	data.actor.nipple_rings = true
	check(slots._can_restore(data) and slots.load_run(self,data),"legacy accessory")
	await scene_changed
	check(current_scene.player.body.nipple_rings and current_scene.player.body.is_worn(&"nipples_outer"),"legacy ring under belt")
	data.actor.erase("nipple_rings")
	check(slots._can_restore(data) and slots.load_run(self,data),"older save")
	await scene_changed
	hud = current_scene.get_node("Overlay/Location")
	check(not current_scene.player.body.nipple_rings and not hud.console.portrait.rings.surface.visible and hud.console.portrait.chest.surface.visible,"legacy default")
	var player = current_scene.player
	body = player.body
	sheet = hud.get_node("BodyInspector")
	portrait = hud.console.portrait
	var belt = body.binding_at(site)
	var kind := State.Binding.Kind.TENSION_RING
	var method = State.Binding.Method
	body.set_sensitivity(site, 0)
	body.equip_binding(site,kind)
	var ring = body.binding_at(site)
	check(ring.kind == kind and not body.motor and body.binding_at(&"nipples_outer") == belt, "silver rings fit under existing belt")
	check(body.active_effects.has(body.Status.Id.TINGLE) and body.decay_factor() == 1.0, "passive at zero sensitivity")
	check(not ring.trait_of("slip_track") and not ring.trait_of("lockable") and not ring.allows(method.STRUGGLE) and not ring.allows(method.CUT), "ring removal methods")
	check(is_equal_approx(body._pulse_damage(ring),0.2), "silver ring base")
	sheet._select(site)
	check(not sheet.motor_label.visible and not sheet.nipple_rings.disabled and not sheet.struggle_meter.visible and sheet.notes.text.contains("牵扯"), "passive ring UI")
	check(not player.escape.can_untie(site) and portrait.rings.current == portrait.ChestLayers.get_frame_texture(&"tension_rings",portrait.RingFrame.FULL_BELT), "bound arms prevent untie and use full plate")
	body.set_sample_worn(&"mid_forearm",false)
	body.set_sample_worn(&"wrist",false)
	check(portrait.rings.current == portrait.ChestLayers.get_frame_texture(&"tension_rings",portrait.RingFrame.BELT) and not portrait.ring_motor, "silver rings with belt")
	body.set_sensitivity(site,10)
	check(body.decay_factor() == 0.0 and is_equal_approx(body._pulse_damage(ring),0.25), "ring sensitivity")
	player.spend_stamina(1.5)
	data = State.capture(current_scene)
	check(slots._can_restore(data) and slots.load_run(self,data), "reload silver ring and belt")
	await scene_changed
	player = current_scene.player
	body = player.body
	hud = current_scene.get_node("Overlay/Location")
	portrait = hud.console.portrait
	ring = body.binding_at(site)
	belt = body.binding_at(&"nipples_outer")
	check(ring.kind == kind and not body.motor and body.active_gear[ring].spent == 1.5 and body.active_gear.has(belt), "silver ring remainder and both sources restored")
	body.set_sensitivity(site,10)
	player.pleasure.value = 0
	player.spend_stamina(1.5)
	check(is_equal_approx(player.pleasure.value,0.25+body._pulse_damage(belt)), "independent ring and belt gains")
	player.pleasure.value = 0
	check(player.escape.start(site,method.UNTIE), "silver ring untie")
	player.escape.advance(player.escape.duration+0.01)
	check(is_equal_approx(player.pleasure.value,2.5) and not body.active_gear.has(ring) and not body.active_effects.has(body.Status.Id.TINGLE), "release gain once and passive cleared")
	check(body.binding_at(site) == belt and not body.is_worn(&"nipples_outer"), "original belt returns")
	body.set_sample_worn(site,false)
	body.equip_binding(site,kind)
	check(portrait.rings.current == portrait.ChestLayers.get_frame_texture(&"tension_rings",0), "silver rings alone")
	body.primary_family = State.Binding.Family.ROPE
	_chest_rope(player)
	check(body.equip_upper_rope(Upper.Front.BOX, Upper.Back.STRAIGHT), "chest: set before fitting the outer wrap")
	body.equip_binding(site,State.Binding.Kind.ROPE)
	check(not portrait.rings.current and body.active_effects.has(body.Status.Id.TINGLE) and body.active_gear.has(body.binding_at(site)), "chest rope hides only the art")
	var alert = preload("res://factory/alert_rules.gd").new()
	alert.value = 40
	alert.fit_uniform_piece(body,site)
	var motor = body.motor
	body.equip_binding(site,kind)
	check(motor and body.motor == motor and body.binding_at(&"nipples_outer").kind == State.Binding.Kind.ROPE, "alert upgrade swaps rings without losing rope")
	alert.value = 20
	for point in alert.uniform_slots(body):
		alert.fit_uniform_piece(body,point)
	check(body.motor == motor and body.binding_at(&"nipples_outer").kind == State.Binding.Kind.ROPE, "low alert recapture preserves motor")
	hud.get_node("PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("CHEST ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
