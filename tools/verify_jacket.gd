extends "res://tools/verify_hook.gd"

const Rules = preload("res://factory/alert_rules.gd")

func check_prayer_bands(panel, body, arm: bool, wrist: bool) -> void:
	panel.show_facing(body,Sleeve,panel.Facing.BACK)
	check(panel.prayer_back.visible,"prayer rear pose")
	var mat: ShaderMaterial = panel.prayer_back.material
	check(mat.get_shader_parameter(&"hide_upper_band") == (not arm),"lower arm belt follows the upper arm slot")
	check(mat.get_shader_parameter(&"hide_wrist_band") == (not wrist),"top wrist belt follows the wrist slot")

func run() -> void:
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var body = p.body
	var hud = current_scene.get_node("Overlay/Location")
	var hook = p.hook_sources[0]
	var at: Vector2 = hook.global_position + hook.inward * 17.0
	hook.mount_height = hook.Height.MEDIUM
	p.apply_fitted_posture(p.Posture.STANDING, at)
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(Sleeve,Binding.Kind.JACKET)
	var wrist = body.binding_at(Sleeve)
	var band = body.binding_at(Upper)
	check(body.hand_capacity == 0 and body.arm_grade == 3 and body.covered_for_tools(Left), "full jacket coverage")
	check(wrist.level == 4 and band.level == 4 and wrist.durability == 432 and band.durability == 324, "jacket tracks")
	for part in [wrist,band]:
		check(not part.has_slip_track and not part.allows(Method.SLIP,20) and part.allows(Method.CUT) and part.allows(Method.STRUGGLE), "methods")
		check(body._struggle_factor(part)==0.5,"mutual protection")
	for pose in [0,1,2,3]:
		for profile in [&"upper_arm",&"forearm",&"hand"]:
			var contact = body.Contact
			check(contact.heights(profile,pose,3,body.upper_back_method) == contact.heights(profile,pose,3,body.Upper.Back.JAPANESE),"jacket heights")
			check(contact.in_area(profile,pose,Vector2.UP,false,body.upper_back_method) and not contact.in_area(profile,pose,Vector2.DOWN,false,body.upper_back_method),"front reach")
	var toward := Vector2.UP.angle_to(-hook.inward)
	p.marker.global_rotation = toward + PI
	check(not hook.available(p,Sleeve) and not hook.available(p,Upper),"rear unavailable")
	p.marker.global_rotation = toward
	check(hook.available(p,Sleeve) and hook.available(p,Upper),"front availability")
	var trial := Trial.new()
	check(trial.begin(p,hook),"enter hook trial")
	check(trial.points.size()==5,"five front targets")
	var targets := trial.points.keys()
	trial._close()
	for key in targets:
		var test := Trial.new()
		check(test.begin(p,hook),"start buckle trial")
		var contact = test.points[key]
		test._pose(0.)
		var low: float = contact.aim.y
		test.lift = 1.
		test._pose(0.)
		var span: float = low - contact.aim.y
		test.lift = clampf((low-test.pin.y)/span,-1.,1.)
		test.x += test.pin.x - contact.aim.x
		test._pose(0.)
		test.advance(0.,0.,0.)
		check(test.finished and body.binding_at(contact.slot).hook_assisted,"catch correct buckle "+str(key))
		if not test.finished: test._close()
		hook.release()
	for slot in [Sleeve,Upper]:
		check(hook.attach(p,slot),"attach jacket")
		check(body._struggle_factor(body.binding_at(slot))==1.0 and State.capture(current_scene).actor.wear[slot].hook_index==0,"hook offsets reduction")
		hook.release()
	var snapshot = body.inspection_snapshot()
	check(p.part_heights(Sleeve)==p.part_heights(&"wrist") and p.part_heights(Upper)==p.part_heights(&"mid_upper_arm"),"tool heights")
	check(p.environment_contact(Sleeve,hook.interaction_point(),hook.Height.MEDIUM),"front tool")
	check(body.occupied_neighbors(Sleeve).is_empty() and body.occupied_neighbors(Upper).is_empty(),"separate damage")
	body.apply_tool(Upper,Method.CUT,1.0)
	check(body.jacket_wrist() and not body.jacket_upper() and body._struggle_factor(wrist)==1.0 and wrist.durability==432,"upper only removed")
	check(hud.console.portrait.armbinder_front.current.resource_path.ends_with("jacket_light.tres"),"light portrait")
	body.restore_missing(snapshot)
	check(body.jacket_upper() and body.jacket_wrist(),"restore upper")
	body.apply_tool(Sleeve,Method.CUT,1.0)
	check(body.jacket_upper() and not body.jacket_wrist() and p.inventory.hand_capacity==1 and body.Status.Id.WRIST not in body.active_effects,"shared grip")
	check(hud.console.portrait.armbinder_front.current.resource_path.ends_with("jacket_open.tres"),"open portrait")
	var save := State.capture(current_scene)
	check(State.Slots._can_restore(save),"partial save")
	State._restore_actor(p,save.actor)
	check(body.jacket_upper() and not body.jacket_wrist() and p.inventory.hand_capacity==1,"partial restore")
	body.apply_tool(Upper,Method.CUT,1.0)
	check(not body.wearing_jacket() and p.inventory.hand_capacity==2,"both off")
	var rules := Rules.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 422
	var hits := 0
	for i in 500:
		if rules._roll_sleeve(body,Binding.Kind.ARMBINDER,rng)==Binding.Kind.JACKET: hits+=1
	check(hits>200 and hits<300,"leather split")
	hits = 0
	for i in 500:
		if rules._roll_sleeve(body,Binding.Kind.REINFORCED_ARMBINDER,rng)==Binding.Kind.PRAYER_ARMBINDER: hits+=1
	check(hits>200 and hits<300,"reinforced leather split")
	for shoulders in [true,false]:
		body.equip_binding(&"wrist")
		check(body.is_worn(&"wrist"),"inner wrist setup")
		body.equip_binding(Sleeve,Binding.Kind.PRAYER_ARMBINDER)
		body.equip_binding(&"wrist",-1,false,false,false,false,1.0)
		check(p.prayer_bound and not body.is_worn(&"wrist") and not body.can_equip_tape(Binding.Kind.TAPE_TOGETHER),"exclusive prayer")
		var outer = body.binding_at(Sleeve)
		check(not body.take_off(Sleeve) and p.escape.can_start(Sleeve,Method.STRUGGLE),"bag can be struggled against but not unhooked yet")
		body.apply_tool(Sleeve,Method.CUT,0.25,true)
		check(outer.durability < outer.worn_fit.x and not hook.attach(p,Sleeve,true),"bag takes cuts without a zipper latch")
		check(not body.open_zipper(Sleeve) and Sleeve in body.occupied_neighbors(Upper),"bag has linked wear and no zipper")
		check(not body.binding_at(Left).bag_strap and body.sleeve_allows_slip_attempt(outer),"straps only hold the liner")
		body.binding_at(Left).set_fit(0.5)
		check(p.escape.can_start(Left,Method.SLIP),"inner strap available")
		if not shoulders:
			body.apply_tool(Left,Method.CUT,1.0)
			check(not body.is_worn(Left) and p.prayer_bound and not body.open_zipper(Sleeve),"strap only")
		var panel = hud.console.portrait
		panel.show_facing(body,Sleeve,panel.Facing.BACK)
		check(panel.prayer_back.visible and panel.prayer_back.texture != null,"prayer portrait")
		var rear: Rect2 = panel.prayer_back.get_rect()
		check(is_equal_approx(rear.end.y,panel.size.y) and is_equal_approx(rear.get_center().x,panel.size.x*0.5),"prayer rear bottom center")
		check(is_equal_approx(rear.size.aspect(),panel.prayer_back.texture.get_size().aspect()),"prayer rear keeps source aspect")
		var original_size: Vector2 = panel.size
		for frame in [Vector2(188,630), Vector2(212,689), Vector2(254,462)]:
			panel.size = frame
			var view: Rect2 = panel.prayer_back.get_rect()
			var sleeve_height := minf((frame.x - 6.0) * 2274.0 / 640.0, frame.y - 10.0)
			check(view.size.y >= sleeve_height * 0.90 and view.position.y >= 0.0,"prayer rear matches sleeve height without clipping crown")
			var scale_x: float = view.size.x / panel.prayer_back.texture.get_width()
			for anchor in Trial.PrayerAnchors.values():
				check(Rect2(Vector2.ZERO,frame).has_point(view.position + anchor * scale_x),"prayer rear keeps fastenings in view")
		panel.size = original_size
		check(panel.prayer_back.get_rect().is_equal_approx(rear),"prayer rear restores framing on resize")
		var full := State.capture(current_scene)
		check(State.Slots._can_restore(full),"prayer save")
		State._restore_actor(p,full.actor)
		var shell = body.binding_at(Sleeve)
		check(p.prayer_bound and shell.reinforcements.size()==2,"prayer restore")
		body._remove_binding(Upper)
		check_prayer_bands(panel,body,false,true)
		check(p.prayer_bound and body.wearing_prayer_sleeve() and not body.open_zipper(Sleeve),"lower belt alone leaves bag")
		var partial := State.capture(current_scene)
		check(State.Slots._can_restore(partial),"bag without arm belt save")
		var invalid := partial.duplicate(true)
		invalid.actor.wear[Sleeve].zipper_open = true
		check(not State.Slots._can_restore(invalid),"leather bag rejects a zipper")
		invalid = partial.duplicate(true)
		invalid.actor.wear[Upper] = invalid.actor.wear[Sleeve]
		check(not State.Slots._can_restore(invalid),"invalid arm belt rejected")
		State._restore_actor(p,partial.actor)
		var strap = body.binding_at(Left)
		var saved = body.binding_at(Sleeve)
		check(p.prayer_bound and saved.reinforcements.size()==1 and not body.is_worn(Upper),"bag without arm belt restore")
		saved.has_lock = true
		p.marker.global_rotation = toward + PI
		check(not hook.available(p,Sleeve) and not body.take_off(Sleeve) and body.unlock(Sleeve),"locked bag blocks hook")
		p.marker.global_rotation = toward
		check(not hook.available(p,Sleeve),"front hook blocked")
		p.marker.global_rotation = toward + PI
		check(hook.available(p,Sleeve),"back hook enabled")
		catch_bag(p,hook)
		panel.show_facing(body,Sleeve,panel.Facing.BACK)
		check(not panel.prayer_back.visible and panel.armbinder_motion.visible,"regular portrait")
		var inner = body.binding_at(Sleeve)
		check(not p.prayer_bound and inner.kind==Binding.Kind.ARMBINDER and inner!=saved and inner.durability==saved.worn_fit.x,"intact inner sleeve revealed")
		check(body.is_worn(Left)==shoulders and strap==body.binding_at(Left) and not body.is_worn(Wrist) and inner.reinforcements.is_empty(),"only surviving inner straps retained")
		if shoulders:
			check(strap.durability==strap.initial_for(Method.STRUGGLE)*0.5 and inner.can_unzip(Sleeve),"inner strap wear and ordinary zipper")
		check(State.Slots._can_restore(State.capture(current_scene)) and body.open_zipper(Sleeve) and not body.is_worn(Left),"ordinary sleeve removable")
	body.equip_binding(Sleeve,Binding.Kind.PRAYER_ARMBINDER)
	p.marker.global_rotation = toward + PI
	body.binding_at(Left).set_fit(0.5)
	for buckle in [Upper,Wrist,Left]:
		var rear := Trial.new()
		if not rear.begin(p,hook):
			check(false,"prayer hook available")
			continue
		check(rear.points.size()==5 and not rear.points[Sleeve].enabled and not rear.points[Sleeve].zipper and rear.points[Upper].anchor.y > rear.points[Wrist].anchor.y,"bands and straps without zipper")
		var art: TextureRect = rear.portrait.prayer_back
		check(rear.points[buckle].anchor.is_equal_approx(art.position + Trial.PrayerAnchors[buckle] * art.size / art.texture.get_size()),"prayer hook target matches drawn strap")
		var pin_target = rear.points[buckle]
		var piece = body.binding_at(buckle)
		var before: float = body._direct_slip_factor(piece) if buckle==Left else body._struggle_factor(piece)
		rear._pose(0.)
		var start_y: float = pin_target.aim.y
		rear.lift = 1.
		rear._pose(0.)
		rear.lift = clampf((start_y-rear.pin.y)/(start_y-pin_target.aim.y),-1.,1.)
		rear.x += rear.pin.x-pin_target.aim.x
		rear._pose(0.)
		rear.advance(0.,0.,0.)
		var after: float = body._direct_slip_factor(piece) if buckle==Left else body._struggle_factor(piece)
		check(rear.finished and piece.hook_assisted and after==before*2,"catch and assist "+str(buckle))
		if not rear.finished: rear._close()
		hook.release()
	body._remove_binding(Wrist)
	check(p.prayer_bound,"wrist removal keeps prayer")
	check_prayer_bands(hud.console.portrait,body,true,false)
	var inspection = body.inspection_snapshot()
	body.apply_tool(Upper,Method.CUT,1.0)
	check(p.prayer_bound and not body.is_worn(Wrist) and body.can_unhook_bag(),"cut lower after wrist")
	body.apply_tool(Sleeve,Method.CUT,1.0)
	check(not p.prayer_bound and body.binding_at(Sleeve).kind==Binding.Kind.ARMBINDER,"cut bag keeps liner")
	check(hook.available(p,Left) and hook.attach(p,Left),"ordinary shoulder hook restored")
	hook.release()
	body.apply_tool(Sleeve,Method.CUT,0.25)
	var inner_wear: float = body.binding_at(Sleeve).durability
	var inner_strap = body.binding_at(Left)
	body.restore_missing(inspection)
	check(p.prayer_bound and body.is_worn(Upper) and not body.is_worn(Wrist) and body.binding_at(Left)==inner_strap,"restore prayer without wrist")
	var rewrapped := State.capture(current_scene)
	check(State.Slots._can_restore(rewrapped),"recovered bag saves inner wear")
	var nested := rewrapped.duplicate(true)
	nested.actor.wear[Sleeve].liner.kind = Binding.Kind.PRAYER_ARMBINDER
	check(not State.Slots._can_restore(nested),"reject nested bags")
	State._restore_actor(p,rewrapped.actor)
	var bag_snapshot = body.inspection_snapshot()
	body.miracle_rank = 3
	body._remove_binding(Sleeve)
	body.miracle_rank = 0
	body._refresh_equipment()
	check(body.is_worn(Left) and body.binding_at(Sleeve).durability==inner_wear,"transformation reveals the worn liner")
	body.apply_tool(Sleeve,Method.CUT,0.25)
	check(bag_snapshot[Sleeve].liner.durability==inner_wear,"inspection remains independent")
	body._remove_binding(Sleeve)
	body.equip_binding(Sleeve,Binding.Kind.PRAYER_ARMBINDER)
	body.miracle_rank = 2
	body.apply_tool(Sleeve,Method.CUT,1.0)
	body.miracle_rank = 0
	body._refresh_equipment()
	check(body.binding_at(Sleeve).kind==Binding.Kind.ARMBINDER and not body.is_worn(Upper) and not body.is_worn(Wrist),"cut full bag removes both outer bands")
	body._remove_binding(Sleeve)
	rules.value = 75
	for i in 12:
		rules.fit_uniform_piece(body,Sleeve,rng)
		check(body.jacket_wrist()==body.jacket_upper() and body.is_worn(Sleeve),"uniform complete")
		check(State.Slots._can_restore(State.capture(current_scene)),"uniform saveable")
	rules.value = 95
	rules.fit_uniform_piece(body,Sleeve,rng)
	check(body.binding_at(Sleeve).kind in Binding.REINFORCED_SLEEVES and not body.jacket_upper(),"reinforced kept separate")
	body._remove_binding(Sleeve)
	if body.is_worn(Sleeve): body._remove_binding(Sleeve)
	body.primary_family = Binding.Family.ROPE
	body.equip_binding(Sleeve,Binding.Kind.PRAYER_ARMBINDER)
	check(not body.is_worn(Sleeve),"leather only")
	hits = 0
	for i in 500:
		var pick := rules._roll_sleeve(body,Binding.Kind.REINFORCED_ARMBINDER,rng)
		if pick == Binding.Kind.PRAYER_BAG: hits += 1
		else: check(pick == Binding.Kind.REINFORCED_ARMBINDER,"rope reinforced alternative")
	check(hits > 200 and hits < 300,"reinforced rope split")
	for i in 32:
		rules.fit_uniform_piece(body,Sleeve,rng)
		if body.wearing_prayer_bag(): break
		body._remove_binding(Sleeve)
	check(body.wearing_prayer_bag(),"rope bag from uniform")
	if body.wearing_prayer_bag():
		var hands: StringName = body.exposed_tape_slot() if body.covered_by_tape(&"palm") else &"palm"
		check(body.is_worn(hands) and p.prayer_bound and body.binding_at(Left).bag_strap,"bag contains hands and prayer")
		check(body.binding_at(Sleeve).reinforcements.size()==2 and not body.open_zipper(Sleeve),"bag has two bands and no zipper")
		check_prayer_bands(hud.console.portrait,body,true,true)
		var bag_save := State.capture(current_scene)
		check(body.unlock(Wrist) and body.take_off(Wrist),"remove top wrist belt first")
		check_prayer_bands(hud.console.portrait,body,true,false)
		check(body.unlock(Upper) and body.take_off(Upper),"remove lower arm belt second")
		check_prayer_bands(hud.console.portrait,body,false,false)
		check(State.Slots._can_restore(bag_save),"bag save")
		var malformed := bag_save.duplicate(true)
		malformed.actor.wear[Sleeve].zipper_open = true
		check(not State.Slots._can_restore(malformed),"bag cannot have open zipper")
		malformed = bag_save.duplicate(true)
		malformed.actor.upper_rope.y = body.Upper.Back.STRAIGHT
		check(not State.Slots._can_restore(malformed),"bag rejects straight rear")
		State._restore_actor(p,bag_save.actor)
		check_prayer_bands(hud.console.portrait,body,true,true)
		var saved_hand = body.binding_at(hands)
		var saved_rope = body.binding_at(body.Upper.INNER_SHOULDERS[Left])
		check(body.binding_at(Left).display_name=="背祷拘束袋肩带" and body.is_worn(Wrist),"bag strap and wrist restore")
		p.marker.global_rotation = toward + PI
		check(not hook.available(p,Sleeve) and body.unlock(Upper) and body.take_off(Upper),"bag upper band removed first")
		check_prayer_bands(hud.console.portrait,body,false,true)
		check(not hook.available(p,Sleeve) and body.unlock(Sleeve) and not body.open_zipper(Sleeve),"bag lock blocks hook")
		p.marker.global_rotation = toward
		check(not hook.available(p,Sleeve),"bag faces away from front hook")
		p.marker.global_rotation = toward + PI
		catch_bag(p,hook)
		check(not body.is_worn(Sleeve),"rope bag leaves no sleeve")
		check(p.prayer_bound and saved_rope and body.binding_at(Left)==saved_rope and saved_hand and body.binding_at(hands)==saved_hand,"bag exposes original hand and shoulder pieces")
	for i in 8: check(rules._roll_sleeve(body,Binding.Kind.ARMBINDER,rng)==Binding.Kind.ARMBINDER,"rope pool")
	unload_current_scene()
	await create_timer(0.25).timeout
	print("JACKET ",checks," checks ",errors," errors")
	quit(int(errors>0))

func catch_bag(p,hook) -> void:
	var bag_trial := Trial.new()
	if bag_trial.begin(p,hook):
		var target = bag_trial.points[Sleeve]
		check(target.enabled and not target.zipper,"bag hook contact")
		bag_trial._pose(0.)
		var base_y: float = target.aim.y
		bag_trial.lift = 1.
		bag_trial._pose(0.)
		bag_trial.lift = clampf((base_y-bag_trial.pin.y)/(base_y-target.aim.y),-1.,1.)
		bag_trial.x += bag_trial.pin.x-target.aim.x
		bag_trial._pose(0.)
		bag_trial.advance(0.,0.,0.)
		check(bag_trial.finished and not p.body.prayer_pose() and not p.body.is_worn(Wrist) and not p.zipper_hook,"bag detaches instantly")
		if not bag_trial.finished: bag_trial._close()
	else: check(false,"bag hook trial")
