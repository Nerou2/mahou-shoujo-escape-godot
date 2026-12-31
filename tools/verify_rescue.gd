extends SceneTree

const Passage := preload("res://factory/scene_passage.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Actor := preload("res://player/player.gd")
const Binding := Actor.Body.Binding
const Catalog := preload("res://items/catalog.gd")
const State := preload("res://factory/run_state.gd")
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

func carried_layers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 998
	var body := Actor.Body.new()
	body.equip_binding(&"armbinder",Binding.Kind.ARMBINDER,false,false,false,false,0.6)
	var old_sleeve := body.binding_at(&"armbinder")
	check(old_sleeve.level == 2,"lower grade sleeve in the factory")
	Alert.rescue_uniform(body,2,rng)
	var new_sleeve := body.binding_at(&"armbinder")
	check(new_sleeve != old_sleeve and new_sleeve.level == 4 and new_sleeve.kind == Binding.Kind.ARMBINDER and new_sleeve.has_lock,"upgrade a lower grade of the same sleeve")
	body.free()

	var top := Alert.new()
	top.value = 70
	for seed_value in 64:
		rng.seed = seed_value
		if Alert._mouth_choice(4,rng) != Binding.Kind.HARNESS_GAG: continue
		body = Actor.Body.new()
		body.equip_binding(&"mouth",Binding.Kind.BALL_GAG)
		rng.seed = seed_value
		top._upgrade_rescue_wear(body,rng)
		var gag := body.binding_at(&"mouth")
		check(gag.kind == Binding.Kind.HARNESS_GAG and gag.dildo_gag and gag.has_lock,"top harness variant on replacement")
		body.free()
		break

	body = Actor.Body.new()
	body.primary_family = Binding.Family.ROPE
	var front := Alert.Upper.Front.BOX
	var back := Alert.Upper.Back.JAPANESE
	check(body.equip_upper_rope(front,back,2,0.6),"lower grade rope")
	Alert.rescue_uniform(body,1,rng)
	check(body.upper_rope.grade == 3 and body.upper_rope.front == front and body.upper_rope.back == back,"replace the complete set in the same pose")
	for point in Alert.Upper.slots_for(back):
		var piece := body.binding_at(point)
		check(piece and piece.upper_rope == body.upper_rope and piece.level == 3 and not piece.has_lock,"shared rope grade at "+String(point))
	var copy := State.residence_wear(body)
	check(State.Slots._valid_bindings(copy,copy.wear),"upgraded rope can be saved")
	body.free()

	body = Actor.Body.new()
	body.equip_binding(&"nipples",Binding.Kind.BELT,false,false,false,true,0.5)
	var chest := body.binding_at(&"nipples")
	body.equip_binding(&"armbinder",Binding.Kind.ARMBINDER)
	Alert.rescue_uniform(body,3,rng)
	check(body.nipple_rings and body.binding_at(&"nipples_outer")==chest and not chest.has_lock,"keep belt when ring moves its slot")
	var sleeve := body.binding_at(&"armbinder")
	check(sleeve and sleeve.kind == Binding.Kind.REINFORCED_ARMBINDER and sleeve.has_lock and sleeve.reinforcements.size()==2,"replace plain sleeve with reinforced sleeve")
	check(body.unlock(&"armbinder") and body.open_zipper(&"armbinder"),"open zipper before the band")
	body.remove_binding(&"armbinder_wrist_band")
	Alert.rescue_uniform(body,3,rng)
	check(body.binding_at(&"armbinder")==sleeve and sleeve.zipper_open and not sleeve.has_lock and sleeve.reinforcements.size()==1,"no duplicate sleeve or missing band reset")
	body.free()

	body = Actor.Body.new()
	body.equip_binding(Binding.JACKET_WRIST,Binding.Kind.JACKET)
	body.remove_binding(Binding.JACKET_WRIST)
	var band := body.binding_at(Binding.JACKET_UPPER)
	Alert.rescue_uniform(body,4,rng)
	check(band and body.binding_at(Binding.JACKET_UPPER)==band and not body.is_worn(Binding.JACKET_WRIST),"partial jacket retained")
	body.free()

	body = Actor.Body.new()
	check(body.equip_beads() and body.pull_beads(40.0),"partial pull")
	body.remember_bead_hook(body.binding_at(Binding.BEADS),Vector2(100,60),Vector2.ZERO)
	body.equip_binding(&"thigh_root",Binding.Kind.BELT,false,false,false,true)
	body.set_thigh_load(1)
	body.fit_site(&"thigh_root",0.1)
	var trip := State.residence_wear(body,2)
	body.free()
	body = Actor.Body.new()
	State.restore_wear(body,trip)
	body.settle_equipment()
	Alert.rescue_uniform(body,trip.stage,rng)
	var pulled := body.binding_at(Binding.BEADS)
	check(pulled and pulled.durability==60.0 and pulled.bead_return==Binding.NO_BEAD_RETURN,"keep pull progress without the old map hook")
	var thigh := body.binding_at(&"thigh_root")
	check(thigh and not thigh.has_lock and thigh.storage_gains.is_empty() and is_equal_approx(thigh.remaining_ratio(Binding.Method.STRUGGLE),0.1),"weak strap stays when inventory is left behind")
	body.free()

	body = Actor.Body.new()
	State.Terms.install({"tough":1})
	body.equip_binding(Binding.SUIT_FRONT,Binding.Kind.LATEX_SUIT_II,false,false,false,false,1.0,3,false,true)
	check(body.pierce_suit(&"wrist"),"puncture thick type II")
	trip = State.residence_wear(body,5)
	State.Terms.install()
	State.restore_wear(body,trip)
	body.settle_equipment()
	Alert.rescue_uniform(body,trip.stage,rng)
	var suit := body.binding_at(Binding.SUIT_FRONT)
	check(suit.leaking and is_equal_approx(suit.remaining_ratio(Binding.Method.STRUGGLE),Binding.FITTED_RATIO),"preserve puncture progress without material modifier")
	copy = State.residence_wear(body)
	check(State.Slots._valid_bindings(copy,copy.wear),"punctured suit can be saved")
	body.free()

func run() -> void:
	uniforms()
	carried_layers()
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
		# Isolate the two tool interactions from random motor interruptions after the bed test.
		# verify_surrender_wear exercises powered devices, charge and the real bed transfer.
		if p.has_motors():
			check(p.apply_remote(true,RandomNumberGenerator.new()),"switch off devices before tool tests")
		p.clear_pleasure_interrupts()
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
