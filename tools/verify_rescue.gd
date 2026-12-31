extends SceneTree

const Passage := preload("res://factory/scene_passage.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Actor := preload("res://player/player.gd")
const Binding := Actor.Body.Binding
const Catalog := preload("res://items/catalog.gd")
var failures := 0
var checks := 0

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("Rescue: "+message)

func _initialize() -> void:
	run.call_deferred()

func uniforms() -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	for family in [Binding.Family.ROPE,Binding.Family.LEATHER]:
		for level in [0,19,20,39,40,69,70,89,90,99,100]:
			var body := Actor.Body.new()
			body.primary_family = family
			rules.value = level
			var reference := Actor.Body.new()
			reference.primary_family = family
			var base := Alert.new()
			base.value = [20,40,70,90,100,100][rules.security_stage]
			base.order = {"padlocks":3}
			if level == 100: base.order.suit = 2
			var before := rng.state
			base.apply_uniform(reference,rng,true)
			base.finish_order(reference,rng)
			rng.state = before
			Alert.rescue_uniform(body,rules.security_stage,rng)
			check(body._worn.size()==reference._worn.size(),"same number of layers")
			for site in reference._worn:
				var original: Binding = reference.binding_at(site)
				var actual: Binding = body.binding_at(site)
				check(actual and actual.kind==original.kind,"same piece at "+String(site))
				if not actual: continue
				var adjustable := not original.trait_of("accessory") and not original.trait_of("full_suit")
				var base_ratio := original.remaining_ratio(Binding.Method.STRUGGLE)
				var scale := minf(1.5,2.0/base_ratio) if adjustable else 1.0
				var expected := Vector2(original.durability,original.slip_durability)*scale
				check(expected.is_equal_approx(Vector2(actual.durability,actual.slip_durability)),"fit at %d %s: %s" % [level,site,actual.display_name])
				check(actual.worn_fit.is_equal_approx(expected),"recorded fit "+String(site))
				if adjustable and base_ratio * 1.5 >= 2.0:
					check(is_equal_approx(actual.remaining_ratio(Binding.Method.STRUGGLE),2.0),"rescue capped at 200%")
					actual.receive_escape_damage(-1.0,Binding.Method.STRUGGLE,true)
					check(expected.is_equal_approx(Vector2(actual.durability,actual.slip_durability)),"failed struggle keeps extra tension")
			reference.free()
			var eye := body.binding_at(&"eyes")
			if eye:
				var expected_ratios := [1.125,1.5,1.8,2.0,2.0,2.0]
				check(is_equal_approx(eye.remaining_ratio(Binding.Method.STRUGGLE),expected_ratios[rules.security_stage]),"rescue tier %d" % level)
			var sleeve := body.binding_at(&"armbinder")
			check((sleeve != null)==(level>=40),"sleeve threshold")
			if sleeve: check((sleeve.trait_of("sleeve") >= 2)==(level>=70),"reinforced threshold")
			check(body.is_worn(Binding.SUIT_FRONT)==(level>=90) and body.sealed_suit==(level==100),"suit threshold")
			for item: Binding in body._worn.values():
				check(not item.trait_of("lockable") or item.has_lock,"unlocked "+item.display_name)
			body.free()

func try_pick(home) -> void:
	var p: Actor = home.player
	p.apply_fitted_posture(Actor.Posture.SITTING,home.kit.position+Vector2.UP*18)
	p.marker.rotation = PI
	var suit := p.body.binding_at(Binding.SUIT_FRONT)
	home.release._open()
	home.release._select(Binding.SUIT_FRONT)
	check(suit.suit_locks==3 and home.release.tool_buttons[Actor.EscapeActions.WALL_SOURCE].visible,"kit reaches front zipper")
	check(home.release.tool_buttons[Actor.EscapeActions.WALL_SOURCE].get_meta(&"tool", null)==home.kit.item,"shared equipment panel shows desk picks")
	if not home.release.tool_buttons[Actor.EscapeActions.WALL_SOURCE].visible: return
	home.release.tool_buttons[Actor.EscapeActions.WALL_SOURCE].pressed.emit()
	for i in 900:
		await physics_frame
		if not p.escape.target: break
		if not p.escape.picking: continue
		var trial = get_first_node_in_group("active_lockpick")
		for j in trial.zones.size():
			if trial.cleared & (1<<j): continue
			if trial.cursor>=trial.zones[j].x and trial.cursor<=trial.zones[j].y: trial.strike()
	check(not paused and not p.escape.target and suit.suit_locks==2,"only selected zipper unlocked")
	check(home.kit.item.uses_spent==0,"reusable picks")
	home.release._close()

func cut(home) -> void:
	var p: Actor = home.player
	var knife = home.desk.item
	var suit := p.body.binding_at(Binding.SUIT_FRONT)
	check(not knife.can_use_on(suit,Binding.SUIT_FRONT) and not Catalog.make(&"knife").can_use_on(suit,&"wrist"),"no torso hit or ordinary knife")
	check(knife.can_use_on(suit,&"wrist"),"enchanted knife can puncture hand")
	p.apply_fitted_posture(Actor.Posture.SITTING,home.desk.position+Vector2.UP*16)
	p.marker.rotation = 0.0
	home.release._open()
	home.release._select(&"wrist")
	for attempt in 12:
		if not p.body.sealed_suit: break
		if not home.release.tool_buttons[Actor.EscapeActions.WALL_SOURCE].visible: break
		home.release.tool_buttons[Actor.EscapeActions.WALL_SOURCE].pressed.emit()
		for i in 1000:
			await physics_frame
			if not p.escape.target: break
		await physics_frame
		if attempt==0: check(suit.leaking and p.body.sealed_suit,"first action only punctures")
	check(not p.body.sealed_suit and knife.uses_spent==0 and p.body.has_bindings(),"cut only outer layer")
	home.release._close()

func run() -> void:
	uniforms()
	for stage in [4,5]:
		set_meta(Passage.rescue_key(),{"stage":stage,"family":Binding.Family.LEATHER})
		change_scene_to_file(Passage.HOME)
		await scene_changed
		var home = current_scene
		var p: Actor = home.player
		check(p.posture==Actor.Posture.SUPINE and p.bed.on_surface and p.position==p.bed.position,"bed spawn")
		check(home.shade_mask.visible and p.body.trait_of("blinded")>0,"blindfold mask")
		home.hub.depart()
		check(not home.hub.visible,"locked departure")
		for i in 900:
			await physics_frame
			if not p.locked: break
		home.interact()
		for i in 60: await physics_frame
		check(not p.bed.on_surface and p.posture==Actor.Posture.SITTING,"leave bed")
		var panel = home.release
		panel._open()
		panel._select(Binding.SUIT_FRONT if stage==4 else &"wrist")
		check(panel.backdrop.visible and paused and panel == home.hud.console.sheet,"shared equipment overview")
		panel._select(&"eyes")
		check(panel.selected == &"eyes" and panel.displayed_binding(panel.selected) == p.body.binding_at(&"eyes"),"inspect worn blindfold")
		panel._close()
		if stage==4:
			await try_pick(home)
		else:
			await cut(home)
		var saved_fit := p.body.binding_at(&"eyes").durability
		home.leave_residence()
		await scene_changed
		change_scene_to_file(Passage.HOME)
		await scene_changed
		var returned = current_scene
		check(is_equal_approx(returned.player.body.binding_at(&"eyes").durability,saved_fit),"no second bonus on reentry")
		check(returned.player.body.has_bindings() and not returned.player.body.sealed_suit,"home reload retains progress")
		if stage==4: check(returned.player.body.binding_at(Binding.SUIT_FRONT).suit_locks==2,"opened lock stays open")
		remove_meta(Passage.rescue_key())
	unload_current_scene()
	await process_frame
	await process_frame
	print("RESCUE ",checks," checks ",failures," failures")
	quit(int(failures>0))
