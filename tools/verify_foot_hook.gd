extends "res://tools/verify_hook.gd"

const Ankle := &"ankle"
const Sole := &"sole"
const Toes := &"toes"
const Knife := preload("res://items/sharp_knife.tres")

func run() -> void:
	var slots = State.Slots
	change_scene_to_file(slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var body = p.body
	var hook = p.hook_sources[0]
	var h = hook.mount_height
	var at: Vector2 = hook.global_position + hook.inward * 17.0
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(Ankle, Binding.Kind.BELT)
	hook.mount_height = hook.Height.MEDIUM
	p.apply_fitted_posture(p.Posture.SUPINE, at)
	var toward := Vector2.DOWN.angle_to(-hook.inward)
	p.marker.global_rotation = toward
	body.binding_at(Ankle).set_fit(0.5)
	check(not hook.can_use(p) and not hook.attach(p,Ankle), "ankle alone cannot use a hook")
	check(not current_scene.try_interact(hook,&"interact"), "no ankle interaction")
	for point in [Toes,Sole]:
		body.equip_binding(point, Binding.Kind.FINE_BELT)
		check(hook.available(p,point) and not body.binding_at(point).allows(Method.SLIP), "foot can hook for struggle before slip threshold")
		body.binding_at(point).set_fit(0.5)
		check(hook.available(p,point), "supine medium foot")
	hook.mount_height = hook.Height.HIGH
	check(not hook.can_use(p), "feet cannot reach high hook")
	hook.mount_height = hook.Height.LOW
	for pose in [p.Posture.STANDING,p.Posture.CROUCHING,p.Posture.SITTING]:
		p.apply_fitted_posture(pose,at)
		p.marker.global_rotation = toward + PI
		check(not hook.can_use(p), "foot hook requires supine")
	p.apply_fitted_posture(p.Posture.SUPINE,at)
	p.marker.global_rotation = toward + PI
	check(not hook.can_use(p), "head toward hook")
	p.marker.global_rotation = toward
	body.equip_binding(Sleeve,Binding.Kind.ARMBINDER)
	body.binding_at(Left).set_fit(0.5)
	check(hook.first_available(p) == Toes, "feet first when both areas can reach")
	p.marker.global_rotation = toward + PI
	check(hook.first_available(p) == Left, "turn toward hook for shoulder")
	p.marker.global_rotation = toward
	body.take_off(Sleeve)
	var tangent := Vector2(hook.inward.y,-hook.inward.x)
	for side in [-1,0,1]:
		p.apply_fitted_posture(p.Posture.SUPINE,at + tangent*side*4.)
		p.marker.global_rotation = toward
		var entry := Trial.new()
		if entry.begin(p,hook):
			check(entry.feet and is_equal_approx(entry.x-entry.pin.x,43.*side),"feet: scaled wall offset %d" % side)
			entry._close()
		else:
			entry.free()
			check(false,"feet: lateral approach within reach")
	p.apply_fitted_posture(p.Posture.SUPINE,at)
	for target in [Toes,Sole]:
		hook.mount_height = hook.Height.LOW if target == Toes else hook.Height.MEDIUM
		check(current_scene.interaction_target() == hook, "map hook prompt")
		check(current_scene.try_interact(hook,&"interact"), "normal hook input")
		var trial: Trial = current_scene.get_node("Overlay/Location").hook_trial
		if not trial or not trial.feet:
			check(false, "foot view opened")
			quit(1)
			return
		trial.set_process(false)
		check(not trial.back and trial.points.size()==2 and not trial.points.has(Ankle), "only toes and sole")
		var contact := trial.points[target]
		var mat := trial.feet.shader_material
		check(mat.get_shader_parameter("bound_sole") and mat.get_shader_parameter("bound_toes"), "both art patches")
		check(contact.path.size() == 433 and contact.radius >= 5.0, "foot mesh registration")
		trial.advance(1.3,0,0)
		await capture("feet-" + target)
		var base := trial.feet.anchor_delta(contact.path)
		p.pleasure.value = 90.0
		trial.advance(0,0,0)
		check(absf(base.x)>1 and is_equal_approx(trial.feet.anchor_delta(contact.path).x,base.x*1.8), "live foot sway")
		p.pleasure.value = 0
		trial.advance(0,0,0)
		body.take_off(Sole)
		check(mat.get_shader_parameter("bound_toes") and not mat.get_shader_parameter("bound_sole"), "toe-only variation")
		body.equip_binding(Sole, Binding.Kind.FINE_BELT)
		body.binding_at(Sole).set_fit(0.5)
		contact = trial.points[target]
		trial.advance(0,0,0)
		for i in 850:
			if trial.finished: break
			var drift := trial.pin - contact.aim
			trial.advance(0.016,clampf(drift.x/3,-1,1),clampf(-drift.y/3,-1,1))
		var item = body.binding_at(target)
		check(trial.finished and item.hook_assisted and not p.zipper_hook, "reach moving foot circle " + target)
		check(body._direct_slip_factor(item) == 2.0, "foot slip damage boost")
		check(p.posture == p.Posture.SUPINE and not p.in_jump(), "posture unchanged")
		if not trial.finished: trial._close()
		check(State.capture(current_scene).actor.wear[target].get("hook_index",-1)==0, "save assist")
		p.apply_fitted_posture(p.Posture.SITTING,at)
		hook._physics_process(0.01)
		check(not item.hook_assisted, "sitting releases foot")
		p.apply_fitted_posture(p.Posture.SUPINE,at)
		p.marker.global_rotation = toward
	hook.mount_height = h
	body.take_off(Sole)
	var cart = p.hook_sources[3]
	p.apply_fitted_posture(p.Posture.SUPINE,cart.global_position+cart.inward*14)
	p.marker.global_rotation = Vector2.DOWN.angle_to(-cart.inward)
	check(current_scene.try_interact(cart,&"interact"), "low cart with just toes")
	var trial: Trial = current_scene.get_node("Overlay/Location").hook_trial
	if trial:
		var mat := trial.feet.shader_material
		check(mat.get_shader_parameter("bound_toes") and not mat.get_shader_parameter("bound_sole"), "toe-only variation")
		body.take_off(Toes)
		check(trial.finished and not cart.can_use(p), "losing last foot target closes hook, ankle stays excluded")
	body.equip_binding(Toes, Binding.Kind.FINE_BELT)
	body.binding_at(Toes).set_fit(0.5)
	check(cart.attach(p, Toes), "attach toes to real cart")
	var data = State.capture(current_scene)
	if slots._can_restore(data) and slots.load_run(self,data):
		await scene_changed
		p = current_scene.player
		body = p.body
		check(body.binding_at(Toes).hook_assisted and p.posture == p.Posture.SUPINE, "restore cart attachment")
		await physics_frame
		var drop = current_scene.GroundPickup.new()
		current_scene.get_node("GroundItems").add_child(drop)
		drop.global_position = p.global_position
		drop.stock(Knife, p.support_height_at)
		current_scene._register_ground(drop)
		cart = p.hook_sources[3]
		var toes = body.binding_at(Toes)
		check(current_scene.interaction_target() == cart and current_scene.interaction_target(drop.global_position) == drop,
				"cart release takes priority without stealing a direct item click")
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_X
		for down in [true, false]:
			pad.pressed = down
			root.push_input(pad, true)
		check(not toes.hook_assisted and body._direct_slip_factor(toes) == 1.0 and p.posture == p.Posture.SUPINE and
				current_scene.interaction_target() == drop, "X: release restored foot hook before picking up the drop")
		check(not State.capture(current_scene).actor.wear[Toes].has("hook_index"), "released foot stays free in save")
		drop.free()
		check(cart.attach(p, Toes), "reattach foot after cancel")
		p.marker.global_rotation += PI
		p.hook_sources[3]._physics_process(0.01)
		check(not body.binding_at(Toes).hook_assisted, "turn releases assist")
	else:
		check(false,"reload foot assist")
	body.take_off(Toes)
	await _placement(p)
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("FOOT HOOK ",checks," checks ",errors," errors")
	quit(int(errors > 0))

func _placement(p) -> void:
	var hud = current_scene.get_node("Overlay/Location")
	var cue = hud.foot_placement
	var bag = p.inventory
	var feet = bag.Slot.FEET
	var hand = bag.Slot.LEFT_HAND
	var site = current_scene.crevices[0]
	site.height = site.Item.Height.MEDIUM
	p.apply_fitted_posture(p.Posture.SUPINE,site.global_position+site.INWARD*15)
	p.marker.global_rotation = Vector2.DOWN.angle_to(-site.INWARD)
	var knife = Knife.duplicate()
	check(bag.receive(knife,feet,p.held_height(feet)), "foot tool")
	bag.select(feet)
	Input.action_press(&"interact")
	check(current_scene.try_interact(site,&"interact"), "place in crevice")
	if current_scene.hold_target: current_scene._advance_hold(20)
	Input.action_release(&"interact")
	check(site.item == knife and cue.visible, "successful foot installation")
	if cue.visible:
		cue.set_process(false)
		cue._process(0.32)
		check(cue.motion._frame > 0 and not cue.motion.shader_material.get_shader_parameter("bound_sole"), "unbound foot placement")
		var bounds := Rect2(Vector2(0,hud.console.map_header.size.y), Vector2(hud.console.dock.size.x,hud.console.dock.position.y-hud.console.map_header.size.y))
		check(cue.get_parent() == hud and bounds.encloses(cue.get_rect()), "cut-in inside game controls area")
		check(not cue.get_global_rect().intersects(hud.console.portrait.get_global_rect()), "leave portrait rail clear")
		check(cue.mouse_filter == Control.MOUSE_FILTER_IGNORE, "cut-in leaves map input alone")
		await capture("feet-place")
		cue._process(2.0)
	check(not cue.visible, "return to normal portrait")
	bag.receive(Knife.duplicate(),hand,p.held_height(hand))
	p.discard_slot(hand)
	check(not cue.visible, "hand discard unaffected")
	bag.receive(Knife.duplicate(),feet,p.held_height(feet))
	p.discard_slot(feet)
	check(cue.visible, "foot discard")
