extends "res://tools/verify_touch.gd"
const Slots := preload("res://factory/save_slots.gd")
const Alert := preload("res://factory/alert_rules.gd")
const B := State.Binding
const Site := B.BEADS
var hits := []
const Hook := B.Kind.ANAL_HOOK
const Neck := &"neck"

func check_view(panel) -> void:
	var view = panel.bead_view
	var frame: Rect2 = panel.portrait.get_global_rect()
	var bar: Rect2 = view.get_global_rect()
	check(bar.position.y >= frame.end.y and bar.end.y <= panel.dock.global_position.y, "closeup controls clear feet and dock")
	check(not panel.portrait_flip.visible or not panel.portrait_flip.get_global_rect().intersects(bar),"closeup clears flip")
	if view.opened:
		var detail: Rect2 = view.detail
		detail.position += view.global_position
		check(detail.end.x < frame.position.x and detail.position.y >= panel.map_header.get_global_rect().end.y and detail.end.y <= panel.spells.context.global_position.y,"closeup clears portrait and commands")

func check_window_gestures(panel) -> void:
	var view = panel.bead_view
	var before: Rect2 = view.detail
	var at: Vector2 = view.picture.get_global_rect().get_center()
	var delta := Vector2(-123,-55)
	finger(0,at,true)
	drag(0,at+delta*.5)
	drag(0,at+delta)
	check(current_scene.walk_stick.contacts.is_empty(),"moving detail does not steer player")
	finger(0,at+delta,false)
	check(view.detail.position.is_equal_approx(before.position+delta),"touch moves detail without drift")
	var moved: Rect2 = view.detail
	at = view.grip.global_position + Vector2(12,12)
	finger(0,at,true)
	drag(0,at+Vector2(70,64))
	finger(0,at+Vector2(70,64),false)
	check(view.detail.size.x < moved.size.x-60 and view.detail.end.is_equal_approx(moved.end),"resize holds opposite corner")
	var resized: Rect2 = view.detail
	tap(view.toggle)
	tap(view.toggle)
	check(view.opened and view.detail.is_equal_approx(resized),"reopen keeps chosen size and position")
	var wheel := InputEventMouseButton.new()
	wheel.position = view.picture.get_global_rect().get_center()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel,true)
	check(view.detail.size.x > resized.size.x,"wheel zooms picture")
	at = view.readout.get_global_rect().get_center()
	finger(0,at,true)
	drag(0,Vector2(-40,-40))
	finger(0,Vector2(-40,-40),false)
	check((view.position+view.detail.position).is_equal_approx(view.bounds.position),"drag stops at field boundary")
	check_view(panel)

func check_anchors() -> void:
	var sample := Alert.Body.new()
	root.add_child(sample)
	check(not sample.equip_beads(3,false,Hook),"hook needs anchor")
	sample.equip_binding(&"wrist",B.Kind.BELT)
	check(not sample.equip_beads(3,false,Hook),"wrist belt cannot anchor")
	sample.take_off(&"wrist")
	sample.primary_family = B.Family.ROPE
	sample.equip_binding(&"wrist",B.Kind.ROPE)
	check(sample.equip_beads(3,false,Hook) and not sample.equip_beads(),"wrist rope and exclusion")
	var item := sample.binding_at(Site)
	if not item:
		sample.free()
		return
	var pulses := []
	sample.bead_pulses.connect(func(n,g): pulses.append([n,g]))
	var pulse := sample._pulse_damage(item)
	var paid := []
	sample.stimulate(0,1,paid.append)
	check(paid.is_empty(),"below linked threshold")
	sample.stimulate(0,1,paid.append)
	sample.stimulate(0,2,paid.append,true)
	sample.stimulate(0,2,paid.append,false,true)
	check(paid==[pulse,pulse*2,pulse*2],"linked walk and posture tension")
	sample.equip_binding(Neck,B.Kind.BELL_COLLAR)
	sample.apply_tool(Neck,B.Method.CUT,0.01)
	check(pulses==[[0,pulse]],"linked collar damage")
	var none: Array[StringName] = []
	sample._apply_escape_wear(&"wrist",B.Method.STRUGGLE,2,2,INF,none,Callable(),Callable(),false)
	check(pulses.size()==2,"linked wrist damage")
	check(sample.take_off(Neck) and item.durability==50 and sample.active_gear[item].stamina_interval==2,"one anchor remains")
	check(sample.take_off(&"wrist") and item.durability==25 and sample.active_gear[item].stamina_interval==3,"last anchor released")
	check(item.bead_count()==1 and item.bead_strength()==3,"single weakened hook")
	sample.stimulate(0,3,paid.append,true)
	check(paid.size()==4 and paid.back()==pulse*2,"unlinked movement")
	sample.equip_binding(Neck,B.Kind.COLLAR)
	check(sample.active_gear[item].stamina_interval==2,"late collar")
	sample.apply_tool(Neck,B.Method.CUT,1.0)
	check(pulses.size()==3 and item.durability==12.5,"sever pulse and halve once")
	sample.take_off(Site)
	check(pulses.back()[0]==1 and pulses.back()[1]==5*(5+sample.sensitivity(&"anus")),"single exit half full strand")
	for rear in [0,1,2]:
		check(sample.equip_upper_rope(0,rear,2,1.,true) and sample.has_hook_anchor(),"upper rope wrist anchor")
		check(sample.equip_beads(3,false,Hook),"upper rope fitting")
		sample.remove_upper_rope()
		check(sample.binding_at(Site).durability==50 and not sample.has_hook_anchor(),"set release once")
		sample.take_off(Site)
	sample.free()
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rules.value = 40
	rng.seed = 870
	var rolled := {}
	for i in 60:
		var body := Alert.Body.new()
		root.add_child(body)
		body.equip_binding(Neck,B.Kind.COLLAR)
		if i%2: rules.stimulus_trap(body,rng)
		else: rules._try_accessory(body,rng,false)
		if body.is_worn(Site) and body.binding_at(Site).kind==Hook: rolled[i%2]=true
		body.free()
	check(rolled.size()==2,"hook in trap and accessory pools")

func check_ring_entry() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var hook = p.hook_sources[0]
	var hud = current_scene.get_node("Overlay/Location")
	var at: Vector2 = hook.global_position + hook.inward*14.
	var tangent := Vector2(hook.inward.y,-hook.inward.x)
	check(p.body.equip_beads(),"beads: equip for ring alignment")
	var wear: float = hook.remaining
	for lateral: float in [-6.,-2.,-.125,.125,2.,6.,0.]:
		p.apply_fitted_posture(p.Posture.STANDING,at + tangent*lateral)
		p.marker.global_rotation = Vector2.DOWN.angle_to(-hook.inward)
		p.velocity = tangent * 25.
		if lateral == 0.: Input.action_press("move_west")
		var opened: bool = current_scene._finish_interaction(hook,0,&"interact")
		var trial = hud.hook_trial
		if not opened or not trial:
			Input.action_release("move_west")
			check(false,"beads: missing ring trial at offset %s" % lateral)
			return
		trial.set_process(false)
		check(is_equal_approx(trial.x - trial.pin.x,lateral*324./16.),"beads: signed wall offset %s" % lateral)
		if lateral != 0.:
			trial._close()
			continue
		check(trial.x==trial.FIELD.x*.5 and trial.pin.x==trial.x,"beads: stationary center is not biased by approach velocity")
		trial._process(.05)
		Input.action_release("move_west")
		trial._process(.05)
		for i in 180: trial.advance(.05,0.,0.)
		check(not trial.finished and trial.x==trial.pin.x and not p.zipper_hook and hook.remaining==wear,
				"beads: incoming key and a full sway cycle cannot latch on entry")
		trial.advance(.025,0.,1.)
		check(trial.finished and p.zipper_hook==hook,"beads: deliberate adjustment catches centered ring")
		hook.release()
	p.velocity = Vector2.ZERO

func check_return_to_hook() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var hook = p.hook_sources[3]
	var start: Vector2 = hook.global_position + hook.inward*12.
	p.apply_fitted_posture(p.Posture.SITTING,start)
	p.marker.global_rotation = Vector2.DOWN.angle_to(-hook.inward)
	check(p.body.equip_beads(),"beads: equip for return trip")
	check_bead_trial(p,hook,false)
	if p.zipper_hook != hook: return
	hook.pull(hook.inward,.16)
	var wear: float = hook.remaining
	check(p.body.binding_at(Site).bead_count()==9 and hook.in_contact_range(p),"beads: one out inside ordinary reach")
	check(current_scene._finish_interaction(hook,hook.RELEASE_SLOT,&"interact"),"beads: release after one")
	var hud = current_scene.get_node("Overlay/Location")
	check(not current_scene._finish_interaction(hook,0,&"interact") and not hud.hook_trial and not p.zipper_hook,
			"beads: cannot retry from the end of a pull")
	check(not hook.attach(p,Site) and hook.remaining==wear,"beads: rejected latch costs no wear")
	var data = State.capture(current_scene)
	var bad = data.duplicate(true)
	bad.actor.wear[Site].bead_return = Vector3(0.,0.,p.Footprint.CONTACT_REACH+1.)
	check(not Slots._can_restore(bad),"beads: invalid return radius")
	bad.actor.wear[Site].bead_return = Vector3(NAN,0.,1.)
	check(not Slots._can_restore(bad),"beads: invalid hook tip")
	if not Slots.load_run(self,data):
		check(false,"beads: load detached")
		return
	await scene_changed
	await physics_frame
	p = current_scene.player
	hook = p.hook_sources[3]
	check(not hook.available(p,Site) and p.body.binding_at(Site).bead_count()==9,"beads: reload still requires return")
	p.apply_fitted_posture(p.Posture.SITTING,start+hook.inward*.5)
	check(not hook.available(p,Site),"beads: incomplete return")
	p.apply_fitted_posture(p.Posture.SITTING,start)
	check(hook.first_available(p)==Site,"beads: original reach is sufficient")
	check_bead_trial(p,hook,true)
	check_bead_trial(p,hook,false)
	if p.zipper_hook != hook: return
	hook.pull(hook.inward,.5)
	hook.release()
	check(not hook.available(p,Site) and p.body.binding_at(Site).bead_count()==6,"beads: second pull advances from previous count")
	p.body.refill_beads()
	check(hook.available(p,Site),"beads: refill resets return range")
	p.apply_fitted_posture(p.Posture.SITTING,start)
	check(hook.attach(p,Site),"beads: start fresh after refill")
	hook.pull(hook.inward,.09)
	hook.release()
	check(p.body.binding_at(Site).bead_count()==10 and not hook.available(p,Site),"beads: short pull still needs return")
	p.body.refill_beads()
	check(hook.available(p,Site),"beads: inspection also resets a partial step")

func check_interrupted_pull() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var hook = p.hook_sources[3]
	var start: Vector2 = hook.global_position + hook.inward*16. + hook.inward.orthogonal()*4.
	p.apply_fitted_posture(p.Posture.SITTING,start)
	p.marker.global_rotation = Vector2.DOWN.angle_to(-hook.inward)
	check(p.body.equip_beads() and hook.attach(p,Site),"off-axis hook attach")
	var item = p.body.binding_at(Site)
	p.pleasure.value = p.pleasure.maximum - 22.
	var key = ["move_east","move_south","move_west","move_north"][roundi(hook.inward.angle()/(PI/2.))]
	Input.action_press(key)
	for i in 60:
		p.advance_condition(1./60.,true)
		if p.movement_locked: break
	check(item.bead_count()==5 and p.posture==p.Posture.SUPINE and p.pleasure.lock_left>0.,"fifth bead interrupts travel and causes a fall")
	var stop: Vector2 = p.global_position
	p.advance_condition(p.pleasure.lock_left+.01,true)
	check(p.global_position==stop and p.zipper_hook==hook and not p.movement_locked,"lock preserves attachment and progress")
	for i in 100:
		p.advance_condition(1./60.,true)
		if not p.zipper_hook: break
	Input.action_release(key)
	check(not p.body.is_worn(Site) and not p.zipper_hook,"resume off-axis pull after climax without manual removal")

class ContactScrew extends Node2D:
	func screw_contacts(_actor, point) -> bool:
		return point == B.BEADS

func check_pull_strength(p) -> void:
	p.strength=5
	p.pleasure.value=0.
	var screw := ContactScrew.new()
	p.screw_sources.append(screw)
	p.muscle_uses=2
	var action = p.escape
	check(action.bead_margin()==0 and action.can_start(Site,B.Method.STRUGGLE),"contact and pending muscle reach ten strength")
	check(action.start(Site,B.Method.UNTIE),"start assisted drag")
	p.screw_sources.erase(screw)
	check(not action.drag_bead(1.,1.) and p.muscle_uses==2,"lose contact before pull without spending a charge")
	action.cancel()
	p.screw_sources.append(screw)
	check(action.start(Site,B.Method.UNTIE) and action.drag_bead(1.,1.) and action.drag_bead(1.,1.),"temporary strength assists consecutive beads")
	action.cancel()
	check(p.muscle_uses==1 and not p.muscle_active,"one muscle charge per successful drag session")
	p.body.refill_beads()
	p.pleasure.value=0.
	check(action.start(Site,B.Method.STRUGGLE) and p.body.binding_at(Site).durability==90.,"instant pull uses the same ten strength")
	check(p.muscle_uses==0 and not p.muscle_active and action.bead_margin()==-1,"last charge expires after instant pull")
	p.screw_sources.erase(screw)
	screw.free()
	p.body.refill_beads()
	p.pleasure.value=0.

func check_saved_pull() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	p.strength=8
	p.muscle_uses=1
	p.body.equip_beads()
	p.pleasure.value=0.
	check(p.escape.start(Site,B.Method.UNTIE) and p.escape.drag_bead(1.,1.),"save during last muscle charge")
	p.escape.drag_bead(.1,1.)
	var effort: float = p.escape.bead_effort
	var data = State.capture(current_scene)
	var legacy = data.duplicate(true)
	legacy.action.erase("bead_pull")
	legacy.action.muscle = false
	legacy.actor["values"].muscle_uses = 1
	var bad = data.duplicate(true)
	bad.action.bead_pull.bead_steps = 0
	check(not Slots._can_restore(bad),"reject zero-step manual pull")
	for saved in [data,legacy]:
		if not Slots.load_run(self,saved):
			check(false,"restore manual pull")
			return
		await scene_changed
		await physics_frame
		p=current_scene.player
		var old: bool = not saved.action.has("bead_pull")
		check(p.escape.bead_steps==(9 if old else 10) and is_equal_approx(p.escape.bead_effort,0. if old else effort),"restore manual effort or resume legacy count")
		p.escape.advance(.1)
		check(p.escape.bead_steps>0 and p.body.is_worn(Site) and p.body.binding_at(Site).bead_count()==9,"reload does not auto-remove the strand")
		check(p.muscle_active and p.muscle_uses==int(old) and p.escape.drag_bead(1.,1.) and p.muscle_uses==0,"charge once across legacy and current saves")
		p.escape.cancel()

func check_bead_trial(p,hook,cancel: bool) -> void:
	var hud = current_scene.get_node("Overlay/Location")
	var item = p.body.binding_at(Site)
	var wear: float = hook.remaining
	var durability: float = item.durability
	var step: int = 10-item.bead_count()
	var start: Vector2 = p.global_position
	check(current_scene._finish_interaction(hook,0,&"interact"),"beads: map interaction")
	var trial = hud.hook_trial
	if not trial or not trial.strand or not trial.points.has(Site):
		check(false,"beads: missing hook trial or ring")
		if trial: trial._close()
		return
	trial.set_process(false)
	var ring = trial.points[Site]
	check(trial.back and trial.points.size()==1 and ring.enabled and not ring.zipper and ring.radius>0.,"beads: single rear ring")
	check(p.restraint_controls and not p.zipper_hook and hook.remaining==wear,"beads: no latch on entry")
	trial.advance(.05,0,1)
	var handle: Vector2 = trial.strand.to_global(trial.strand.handle(step))
	check(trial.strand.is_visible_in_tree() and trial.strand.art!=null and trial.strand.progress==step and
			ring.aim.is_equal_approx(trial.field.get_global_transform().affine_inverse()*handle),"beads: moving ring tracks visible handle at step %d" % step)
	if cancel:
		# A sweep from the canvas origin would cross the pin, though the ring stood still.
		trial.lift = -0.8
		trial._pose(0.)
		trial.x += trial.pin.x * ring.aim.y / trial.pin.y - ring.aim.x
		trial._pose(0.)
		check(ring.aim.distance_to(trial.pin)>ring.radius,"beads: ring is clear of the hook")
		p.body.settle_equipment()
		trial.advance(0.,0.,0.)
		check(not trial.finished and not p.zipper_hook,"beads: equipment refresh cannot latch a stationary ring")
		var event := InputEventAction.new()
		event.action = &"ui_cancel"
		event.pressed = true
		root.push_input(event,true)
		check(not p.zipper_hook and hook.remaining==wear,"beads: cancel without latch or wear")
	else:
		for i in 240:
			if trial.finished: break
			var offset: Vector2 = trial.pin-ring.aim
			trial.advance(.025,clampf(offset.x/8.,-1.,1.),clampf(-offset.y/5.,-1.,1.))
		check(p.zipper_hook==hook and hook.bead_start==durability and hook.remaining==wear-2,"beads: ring hit latches once at current progress")
	check(trial.finished and not hud.hook_trial and not p.restraint_controls and
			p.global_position==start and item.durability==durability,"beads: return to map before pulling")
	if not trial.finished: trial._close()

func check_hook_scene() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var b = p.body
	var view = current_scene.get_node("Overlay/Location").console.bead_view
	b.equip_binding(Neck,B.Kind.COLLAR)
	check(b.equip_beads(3,false,Hook) and view.visible and not view.strand.visible and view.picture.texture.resource_path.ends_with("anal_hook.png"),"static hook picture")
	p.strength=10
	p.pleasure.value=0.
	check(p.escape.start(Site,B.Method.STRUGGLE) and b.binding_at(Site).durability==90,"hook struggle")
	check(p.escape.start(Site,B.Method.UNTIE) and p.escape.bead_steps==1 and not p.escape.bead_risk(),"single pull")
	view.show_pull(p.escape)
	check_view(view.get_parent())
	var before: Rect2 = view.detail
	var at: Vector2 = view.picture.get_global_rect().get_center()
	finger(0,at,true)
	drag(0,at+Vector2(0,30))
	check(view.pointer==0 and view.detail==before,"active picture drag stays with the action")
	finger(0,at+Vector2(0,30),false)
	at = view.readout.get_global_rect().get_center()
	finger(0,at,true)
	drag(0,at-Vector2(40,20))
	finger(0,at-Vector2(40,20),false)
	check(view.pointer==-2 and view.detail.position.is_equal_approx(before.position-Vector2(40,20)),"footer moves detail during action")
	check(p.escape.drag_bead(1.,1.) and view.closing and view.free_back.visible and view.picture.texture==null,"static free back")
	check(view.free_back.transform.x.x<0 and view.free_back.transform.y.y>0 and (view.free_back.transform*Vector2(804,1350)).is_equal_approx(view.picture.size*.5),"mirror free back about center")
	await create_timer(1.1).timeout
	check(not view.visible,"hook closes")
	p.pleasure.value=0.
	b.equip_beads(4,false,Hook)
	var wall = p.hook_sources[3]
	p.apply_fitted_posture(p.Posture.SITTING,wall.global_position + wall.inward*12.)
	p.marker.global_rotation=Vector2.DOWN.angle_to(-wall.inward)
	check(current_scene._finish_interaction(wall,0,&"interact") and p.zipper_hook==wall and
			not current_scene.get_node("Overlay/Location").hook_trial,"anal hook: direct wall attachment")
	if not p.zipper_hook: return
	wall.pull(wall.inward,.5)
	check(b.binding_at(Site).durability==70,"partial wall pull")
	b.take_off(Neck)
	var data=State.capture(current_scene)
	check(Slots._can_restore(data) and data.actor.wear[Site].durability==35,"save without anchor")
	var bad = data.duplicate(true)
	bad.actor.wear[Site].bead_return = Vector3(0.,0.,8.)
	check(not Slots._can_restore(bad),"anal hook: reject bead return state")
	if not Slots.load_run(self,data):
		check(false,"load unlinked hook")
		return
	await scene_changed
	await physics_frame
	p=current_scene.player
	b=p.body
	check(p.zipper_hook and b.binding_at(Site).kind==Hook and b.binding_at(Site).durability==35,"restored hook")
	if p.zipper_hook: p.zipper_hook.pull(p.zipper_hook.inward,2.)
	check(not b.is_worn(Site) and not p.zipper_hook,"wall release")

func run() -> void:
	check_anchors()
	var rng := RandomNumberGenerator.new()
	rng.seed = 156
	for level in [2,3,4]:
		var rules := Alert.new()
		rules.value = [20,40,70][level-2]
		var trap := false
		var pool := false
		for i in 60:
			var body := Alert.Body.new()
			root.add_child(body)
			rules.stimulus_trap(body,rng)
			if body.is_worn(Site):
				trap = true
				check(body.binding_at(Site).level==level,"trap grade")
			body.free()
			body = Alert.Body.new()
			root.add_child(body)
			if rules._try_accessory(body,rng,false)==Site:
				pool = true
				check(body.binding_at(Site).level==level,"pool grade")
			body.free()
		check(trap and pool,"bead pools")
		var sample := Alert.Body.new()
		root.add_child(sample)
		sample.bead_pulses.connect(func(n,g): hits.append([n,g]))
		check(sample.equip_beads(level),"size equip")
		var worn = sample.binding_at(Site)
		check(worn.bead_strength()==[7,10,13][level-2],"strength per size")
		check(sample.active_gear[worn].base_pleasure==[1.,1.5,2.][level-2],"tension per size")
		sample.pull_beads(50)
		check(worn.bead_strength()==[4,5,7][level-2],"partial strength rounds up")
		sample.pull_beads(50)
		check(hits.back()[1]==5*([3,5,7][level-2]+sample.sensitivity(&"anus")),"final size gain after removal")
		sample.free()
		hits.clear()
	check(B.new(B.Kind.BEADS,0).level==3,"legacy size")
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var b = p.body
	var hud = current_scene.get_node("Overlay/Location")
	var view = hud.console.bead_view
	b.bead_pulses.connect(func(n,g): hits.append([n,g]))
	check(b.equip_beads() and not b.equip_beads(),"only one")
	var item = b.binding_at(Site)
	check(item.max_durability == 100 and not item.trait_of("lockable") and not item.trait_of("slip_track") and hits[0][0]==10,"fixed durability")
	check(view.visible and view.opened,"closeup open")
	check_view(hud.console)
	view.zoom.pressed.emit()
	check(view.enlarged,"zoom")
	check_view(hud.console)
	view.toggle.pressed.emit()
	check(not view.opened and not view.picture.visible,"close")
	check_view(hud.console)
	view.toggle.pressed.emit()
	await process_frame
	check_window_gestures(hud.console)
	var full = b._pulse_damage(item)
	b.pull_beads(9)
	check(view.strand.target==0 and hits.size()==1 and item.bead_count()==10,"partial step")
	b.pull_beads(41)
	check(hits.size()==2 and hits.back()[0]==5 and hits.back()[1]==5*(5+b.sensitivity(&"anus")),"five pops one gain")
	check(view.strand.target==5 and view.strand.progress==0,"five steps queued")
	view.strand.advance(.09)
	check(is_equal_approx(view.strand.progress,1.0),"one bead per pulse")
	check(is_equal_approx(b._pulse_damage(item),full*.5),"half tension")
	p.pleasure.value=0.
	p.strength=6
	var strength = p.current_strength
	check(strength==6 and p.escape.start(Site,B.Method.STRUGGLE) and item.durability==50-strength,"manual strength")
	check(is_equal_approx(hits.back()[1],full*.5),"one manual pulse")
	b.equip_binding(&"vagina_outer",B.Kind.CROTCH_BELT,false,false,false,false,0.,-1,true)
	check(not b.pull_beads(10) and not p.escape.can_start(Site,B.Method.STRUGGLE) and not b.take_off(Site),"outer cover")
	b.take_off(&"vagina_outer")
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol._remember_loadout()
	patrol._inspection_result(true)
	check(item.durability<100,"decoy")
	patrol._inspection_result()
	check(item.durability==100 and view.strand.target==0,"inspection")
	p.pleasure.value=0.
	var hook = p.hook_sources[3]
	var foot: Vector2 = hook.global_position + hook.inward * 12.0
	p.apply_fitted_posture(p.Posture.SITTING,foot)
	p.marker.global_rotation=Vector2.DOWN.angle_to(hook.inward)
	check(not hook.available(p,Site),"wrong facing")
	p.marker.global_rotation=Vector2.DOWN.angle_to(-hook.inward)
	check(hook.first_available(p)==Site,"beads: rear hook available")
	check_bead_trial(p,hook,true)
	check_bead_trial(p,hook,false)
	if p.zipper_hook:
		hook.pull(hook.inward,.5)
		var low = item.durability
		check(low==70,"radial pull")
		hook.pull(-hook.inward,.25)
		hook.pull(hook.inward,.25)
		check(item.durability==low,"retrace")
		var data=State.capture(current_scene)
		check(Slots._can_restore(data),"save tether")
		var saved=data.duplicate(true)
		for grade in [0,2,3,4,5]:
			data.actor.wear[Site].level=grade
			check(Slots._can_restore(data)==(grade!=5),"saved bead grade")
			if grade!=5:
				var loaded=State._binding(data.actor.wear[Site])
				check(loaded.level==(3 if grade==0 else grade) and loaded.bead_count()==7,"size round trip")
		data.actor.wear[Site].level=0
		data.actor.zipper.bead_start=0.
		check(not Slots._can_restore(data),"bad tether")
		check(Slots.load_run(self,saved),"load hooked")
		await scene_changed
		await physics_frame
		p=current_scene.player
		b=p.body
		view=current_scene.get_node("Overlay/Location").console.bead_view
		hook=p.hook_sources[3]
		check(view.strand.progress==3 and p.zipper_hook==hook and b.binding_at(Site).durability==low,"restore peak")
		hook.pull(hook.inward,2.)
		check(not b.is_worn(Site) and not p.zipper_hook and view.closing,"immediate detach")
		await create_timer(1.65).timeout
		check(not view.visible and view.strand.progress==10,"last bead before close")
		change_scene_to_file(Slots.DEBUG_MAP)
		await scene_changed
		await physics_frame
		p=current_scene.player
		b=p.body
		view=current_scene.get_node("Overlay/Location").console.bead_view
		p.strength=9
		check(b.equip_beads() and p.escape.can_start(Site,B.Method.UNTIE) and not p.escape.can_start(Site,B.Method.STRUGGLE),"strength below remaining")
		check_pull_strength(p)
		p.pleasure.value=0.
		p.strength=10

		check(p.escape.can_start(Site,B.Method.STRUGGLE) and p.escape.start(Site,B.Method.UNTIE),"start drag at threshold")
		p.strength=9
		check(not p.escape.drag_bead(1.,1.) and b.binding_at(Site).durability==100,"strength drop blocks drag")
		check(p.escape.bead_effort>0. and p.escape.bead_effort<1.,"weak drag has tension")
		p.escape.drag_bead(1.,-1.)
		check(p.escape.bead_effort==0.,"weak drag springs back")
		p.strength=10
		p.escape.advance(5.)
		check(b.binding_at(Site).durability==100,"time alone cannot remove")
		check(not p.escape.drag_bead(.6,1.) and p.escape.drag_bead(.31,1.),"equal strength resistance")
		check(p.escape.drag_bead(.66,1.),"one spare point reduces resistance")
		check(b.binding_at(Site).durability==80 and view.strand.target==2,"partial drag removal")
		p.escape.cancel()
		check(b.binding_at(Site).durability==80 and p.escape.bead_steps==0,"cancel preserves completed steps")
		check(p.escape.start(Site,B.Method.UNTIE) and p.escape.bead_steps==8,"resume remaining steps")
		for i in 3: p.escape.drag_bead(1.,1.)
		check(p.escape.bead_chain==0 and b.binding_at(Site).bead_count()==5,"margin four does not trigger")
		check(p.escape.bead_risk() and p.escape.drag_bead(1.,1.) and p.escape.bead_chain==1,"margin five latches")
		p.strength=0
		p.escape.drag_bead(1.,-1.)
		p.escape.advance(.14)
		check(b.binding_at(Site).bead_count()==4,"release keeps chain timing")
		p.escape.advance(.01)
		check(b.binding_at(Site).bead_count()==3 and p.escape.bead_interval()<.148,"chain accelerates")
		p.escape.advance(1.)
		check(not b.is_worn(Site) and view.closing,"finish drag removal")
		# Keep successive fixtures from jointly triggering the action lock.
		p.pleasure.value=0.
		p.strength=10
		check(b.equip_beads(4) and view.strand.radius_px==50.,"large art")
		p.pleasure.value=0.
		check(p.escape.bead_margin()==-3 and not p.escape.can_start(Site,B.Method.STRUGGLE),"large strength gate")
		b.pull_beads(30)
		p.pleasure.value=0.
		check(p.escape.bead_margin()==0 and p.escape.can_start(Site,B.Method.STRUGGLE),"large after hook")
		b.pull_beads(20)
		p.pleasure.value=0.
		hook=p.hook_sources[3]
		p.apply_fitted_posture(p.Posture.SITTING,hook.global_position+hook.inward*12.)
		p.marker.global_rotation=Vector2.DOWN.angle_to(-hook.inward)
		check(b.binding_at(Site).bead_count()==5,"beads: half removed before re-entry")
		check_bead_trial(p,hook,false)
		b.take_off(Site)
		check(b.equip_beads(2) and view.strand.radius_px==31.,"small art")
		p.pleasure.value=0.
		p.strength=7
		check(p.escape.bead_margin()==0 and p.escape.can_start(Site,B.Method.STRUGGLE),"small strength gate")
	await check_ring_entry()
	await check_return_to_hook()
	await check_interrupted_pull()
	await check_saved_pull()
	await check_hook_scene()
	unload_current_scene()
	await create_timer(.3).timeout
	print("BEADS ",checks," checks ",errors," errors")
	quit(int(errors>0))
