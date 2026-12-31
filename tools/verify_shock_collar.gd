extends "res://tools/verify_touch.gd"

const Actor := preload("res://player/player.gd")
const Alert := State.Alert
const Terms := State.Terms
const B := State.Binding
const Kind := B.Kind
const Collar := B.ShockCollar
const Mode := B.Motor.Mode
const NECK := &"neck"
const DETECT := {"shock_detection":1}

func check_clocks() -> void:
	var hits := []
	var hit := func(strength: int): hits.append(strength)
	for grade in [2,3,4]:
		for tier in 3:
			var unit := Collar.new(grade)
			unit.switch_mode(tier)
			var cost: int = 15 * (tier + 1)
			hits.clear()
			unit.add_activity(150.0,hit)
			check(hits.size()*cost==180*grade and hits.all(func(s): return s==tier+1),"full battery at each grade and tier")
			check(unit.charge==0.0 and unit.activity==0.0,"no outstanding hit")
	var c := Collar.new(4)
	c.rng.seed = 2406
	c.switch_mode(Mode.HIGH)
	c.remaining = 1.0
	hits.clear()
	c.add_activity(2.5,hit)
	c.advance(1.0,hit)
	check(hits==[3] and c.activity==2.5 and c.remaining>=12 and c.remaining<=20,"random leaves activity intact")
	var remaining := c.remaining
	c.add_activity(0.5,hit)
	check(hits==[3,3] and c.remaining==remaining and c.charge==630.0,"second hit has no cooldown")
	c.charge = 45.0
	c.remaining = 0.1
	c.advance(0.1,hit)
	c.add_activity(3.0,hit)
	check(hits.size()==3 and c.charge==0.0,"last charge pays once")
	c.charge = 44.0
	c.add_activity(3.1,hit)
	c.advance(c.remaining,hit)
	check(hits.size()==3 and c.charge==44 and is_equal_approx(c.activity,0.1),"skip without consuming short residual charge")
	c.charge = c.capacity
	c.advance(0.01,hit)
	check(hits.size()==3,"recharging does not replay missed shocks")
	c.switch_mode(Mode.RANDOM)
	c.elapsed = 89.75
	c.remaining = 15.0
	for off in [true,false]:
		c.switched_off = off
		c.charge = 42.0 if off else 0.0
		var frozen := c.snapshot()
		c.add_activity(200,hit)
		c.advance(200,hit)
		check(c.snapshot()==frozen,"off and empty freeze both clocks and mode")
	c.charge = c.capacity
	var rng := RandomNumberGenerator.new()
	rng.state = c.rng.state
	var draw := rng.randi_range(0,2)
	c.advance(0.25,hit)
	check(c.tier==draw and c.elapsed==0.0 and c.remaining==14.75 and c.rng.state==rng.state,"90s phase rolls only intensity")
	c.tier = Mode.HIGH
	c.respond_to_remote(false)
	check(c.mode==Mode.HIGH and c.tier==Mode.HIGH and c.remaining==14.75 and is_equal_approx(c.activity,0.1),"random high locks without reset")

func check_distribution() -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 877
	for alert in [0,19,20,39,40,69,70,89,90,100]:
		rules.value = alert
		var counts := {Kind.COLLAR:0,Kind.BELL_COLLAR:0,Kind.SHOCK_COLLAR:0}
		for i in 16000: counts[rules._roll_collar(rng)] += 1
		var expected := [1.0,0.0,0.0] if alert<40 else ([0.375,0.375,0.25] if alert<70 else ([0.25,0.25,0.5] if alert<90 else [0.0,0.0,1.0]))
		for i in 3:
			var value: int = counts.values()[i]
			check(value==16000*expected[i] if expected[i] in [0.0,1.0] else absf(value/16000.0-expected[i])<0.015,"collar distribution at %d" % alert)
		var modes := [0,0,0,0]
		var draws := [0,0,0]
		var unit := Collar.new(2)
		unit.rng.seed = alert+284
		for i in 2000:
			unit.configure(rules.tier)
			modes[unit.mode]+=1
			if unit.mode==Mode.RANDOM: draws[unit.tier]+=1
		if rules.tier in [0,3]:
			check(modes[0 if alert<20 else 2]==2000,"fixed starting tier at %d"%alert)
		else:
			check(modes[3]+modes[rules.tier-1]==2000 and abs(modes[3]-1000)<90,"mixed starting mode at %d"%alert)
			check(draws.min()>260 and draws.max()<410,"random phases cover all three tiers")
	var body := Alert.Body.new()
	root.add_child(body)
	rules.value = 0
	rules.opening(body,DETECT,87)
	check(not body.is_worn(NECK) and not rules.unavailable("repeat",1,DETECT).is_empty(),"detection alone issues nothing and does not unlock repeat")
	for kind in [Kind.COLLAR, Kind.BELL_COLLAR, Kind.SHOCK_COLLAR]:
		body.equip_binding(NECK,kind,false,false,false,false,1.0,2)
		var item := body.binding_at(NECK)
		item.charm = B.Charm.TRACK
		item.charm_elapsed = 36.0
		if item.shock:
			item.shock.charge = 72.0
			item.shock.activity = 2.25
			item.shock.switched_off = true
		rules.value = 89
		rules.fit_uniform_piece(body,NECK,rng)
		check(body.binding_at(NECK)==item and item.charm_elapsed==36,"preserve existing collar below 90")
		rules.change(1)
		check(body.binding_at(NECK)==item,"alert alone does not refit")
		rules.fit_uniform_piece(body,NECK,rng)
		var neck := body.binding_at(NECK)
		if kind==Kind.SHOCK_COLLAR:
			check(neck==item and neck.shock.switched_off and neck.shock.charge==72.0 and neck.shock.activity==2.25,"existing shock collar keeps state")
		else:
			check(neck!=item and neck.shock and neck.has_lock and neck.level==4 and neck.shock.charge==720 and neck.shock.strength==3,"new four-star at 90")
	body.free()

func check_load_run() -> void:
	# The debug map deliberately ignores pre-game selections. Enter a real run first.
	set_meta(Terms.PENDING,DETECT.duplicate())
	set_meta(Terms.DRAFT_SEED,701)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var actor: Actor = current_scene.player
	check(Terms.danger==0 and not actor.shock_collar(),"ordinary start removes detection without a collar")
	Alert.initial = 90
	set_meta(Terms.PENDING,DETECT.duplicate())
	set_meta(Terms.DRAFT_SEED,701)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	actor = current_scene.player
	check(Terms.danger==1 and actor.shock_collar()!=null,"available detection survives departure with a collar")
	Alert.initial = 0
	var c := equip(actor,3)
	c.rng.seed = 205
	c.switch_mode(Mode.RANDOM)
	c.elapsed = 88.0
	c.remaining = 5.0
	c.activity = 1.75
	c.charge = 210.0
	var snapshot := c.snapshot()
	var data: Dictionary = bytes_to_var(var_to_bytes(State.capture(current_scene)))
	check(State.Slots._can_restore(data),"full save accepts active random collar")
	preload("res://factory/display_options.gd").shock_collar_enabled = false
	var loading := State.Slots.load_run(self,data)
	check(loading,"full save starts scene restore")
	if loading:
		await scene_changed
		var restored: Actor = current_scene.player
		restored.set_physics_process(false)
		var live := restored.shock_collar()
		check(live and live.snapshot()==snapshot and live.capacity==540.0,"live save restores all clocks, grade and power")
		check(Terms.rank("shock_detection")==1 and Terms.danger==1,"full save restores detection")
		await physics_frame

func check_snapshots(actor: Actor) -> void:
	var body := actor.body
	var item := body.binding_at(NECK)
	var c := item.shock
	c.rng.seed = 552
	c.switch_mode(Mode.RANDOM)
	c.elapsed = 87.5
	c.remaining = 2.5
	c.activity = 2.0
	c.charge = 525.0
	item.charm = B.Charm.TIGHTEN
	item.charm_elapsed = 31.0
	var data := State._binding_state(item,{})
	var copy := State._binding(bytes_to_var(var_to_bytes(data)))
	check(State.Slots._valid_bindings({},{NECK:data}) and copy.shock.snapshot()==c.snapshot() and copy.shock.capacity==720.0,"serialized independent clocks and charge")
	var worn := body.inspection_snapshot()
	var snapshot := c.snapshot()
	c.advance(4.0,func(_s): pass)
	copy.shock.advance(4.0,func(_s): pass)
	check(c.snapshot()==copy.shock.snapshot() and c.remaining>=10.5 and c.remaining<=18.5,"same next draw after load")
	check(worn[NECK].shock.snapshot()==snapshot and worn[NECK].shock!=c,"inspection copy independent of live gear")
	body.remove_binding(NECK)
	body.restore_missing(worn)
	var restored := body.binding_at(NECK)
	check(restored.shock.snapshot()==snapshot and restored.charm==B.Charm.TIGHTEN and restored.charm_elapsed==31,"inspection restores collar and charm")
	for pair in [["charge",-1.0],["charge",721.0],["charge",NAN],["mode",4],["tier",-1],["elapsed",90.0],["activity",3.0],["remaining",0.0],["remaining",INF],["switched_off",1],["rng",false]]:
		var bad := data.duplicate(true)
		bad.shock[pair[0]] = pair[1]
		check(not State.Slots._valid_bindings({},{NECK:bad}),"reject malformed state "+pair[0])
	check(not State.Slots._valid_bindings({},{&"eyes":data}),"reject misplaced collar")
	for flag in ["navy","advanced"]:
		var bad := data.duplicate(true)
		bad[flag] = 1
		check(not State.Slots._valid_bindings({},{NECK:bad}),"reject invalid grade flag "+flag)
	data.erase("shock")
	check(not State.Slots._valid_bindings({},{NECK:data}),"shock state required")
	data.kind = Kind.COLLAR
	check(State.Slots._valid_bindings({},{NECK:data}) and not State._binding(data).shock,"legacy leather save")
	body.remove_binding(NECK)

func equip(actor: Actor, grade := 4) -> Collar:
	actor.body.equip_binding(NECK,Kind.SHOCK_COLLAR,false,false,grade==3,grade==4,1.0,grade-1)
	return actor.shock_collar()

func reset_actor(actor: Actor) -> void:
	actor.stamina = actor.stamina_limit
	actor.exhausted = false
	actor.pleasure.value = 0.0
	actor.balance.clear()

func check_equipment(actor: Actor) -> void:
	var body := actor.body
	var c := equip(actor)
	var item := body.binding_at(NECK)
	check(item.level==4 and c.capacity==720 and c.strength==3 and not actor.has_motors(),"separate device outside motor slots")
	check(B.Traits.row(item.kind).durability==60 and item.initial_for(Method.STRUGGLE)==B.new(Kind.COLLAR).initial_for(Method.STRUGGLE),"ordinary collar base durability")
	check(not item.allows(Method.STRUGGLE) and not item.allows(Method.SLIP) and item.allows(Method.UNTIE),"normal collar actions")
	check(body.add_lock(NECK) and item.allows(Method.KEY) and item.allows(Method.PICK) and item.allows(Method.CUT) and not body.take_off(NECK),"lock prevents hand removal only")
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.console.sheet
	sheet._select(NECK)
	check(sheet.shock_meter.visible and sheet.shock_meter.collar==c and sheet.struggle_meter.visible and not sheet.slip_meter.visible and not sheet.motor_label.visible,"neck shows battery and durability")
	check(hud.console.portrait.shock_collar==c and hud.console.portrait.collar.surface.material==hud.console.portrait.collar_material,"portrait has live indicator")
	var portrait = hud.console.portrait
	for grade in [2,3,4]:
		body.apply_belt_preset(grade==3,grade==4)
		check(portrait.collar.texture==portrait.ShockCollars.get_frame_texture(&"collar",grade-2),"independent collar texture for grade "+str(grade))
	sheet._open()
	sheet.trial.button_pressed=true
	check(sheet.shock_mode.is_visible_in_tree() and sheet.shock_mode.selected==Mode.HIGH,"whitebox intensity selector in neck tab")
	c.charge = 44.4
	check(not c.ready and sheet.shock_meter._details().contains("44.4/720"),"fractional battery is not rounded up to another high hit")
	c.charge = c.capacity
	sheet.shock_mode.item_selected.emit(Mode.RANDOM)
	check(c.mode==Mode.RANDOM and sheet.shock_meter._details().contains("720/720"),"whitebox and focus readout")
	sheet.trial.button_pressed=false
	sheet._close()
	var facts := Guide.binding_facts(item)
	check(facts.has("初始耐久") and facts["电量上限"]=="720","catalog retains both tracks")
	item.charm = B.Charm.TRACK
	c.switched_off = true
	var saved := c.snapshot()
	actor._advance_collar(12.0)
	actor._monitor_run(30,true,3)
	check(item.charm_elapsed==12.0 and c.snapshot()==saved and body.stamina_cost_factor==1.25 and item.has_lock,"unpowered still applies pressure, charms and lock")
	c.switched_off = false
	c.remaining = 0.5
	paused = true
	actor.advance_condition(1.0)
	paused = false
	check(c.remaining==0.5 and c.charge==720.0,"paused inspector stops shock clocks")
	c.charge = 180.0
	body.apply_belt_preset(false)
	check(c.capacity==360 and c.charge==90 and c.remaining==0.5,"changing grade keeps charge fraction and clock")
	check(item.charm==B.Charm.NONE and State.Slots._valid_bindings({},{NECK:State._binding_state(item,{})}),"downgrade preserves a valid charm pool")
	body.apply_belt_preset(false,true)
	check(body.unlock(NECK) and body.take_off(NECK) and not actor.shock_collar(),"unlock then remove")
	actor._advance_collar(30)
	check(c.remaining==0.5 and c.charge==180.0,"removed timer stops")
	c = equip(actor,2)
	body.add_lock(NECK)
	body.apply_tool(NECK,Method.CUT,1.0)
	check(not body.is_worn(NECK),"cut locked collar")
	c = equip(actor)
	c.charge = 1.0
	c.switched_off = true
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol.alert.value = 25
	patrol._recharge_for_custody()
	check(c.charge==360 and c.switched_off,"minimum recharge while disabled")
	patrol.alert.value = 80
	patrol._recharge_for_custody()
	check(c.charge==576 and c.switched_off,"80 percent custody charge")
	patrol.alert.value = 0
	patrol._recharge_for_custody()
	check(c.charge==576,"top-up never lowers charge")
	actor.recharge_equipment(true)
	check(c.charge==720 and not c.switched_off,"inspection recharges and restarts")
	var rng := RandomNumberGenerator.new()
	c.switch_mode(Mode.LOW)
	check(actor.apply_remote(true,rng) and c.switched_off,"collar-only shutdown")
	check(actor.apply_remote(false,rng) and not c.switched_off and c.strength==1,"collar-only restart")
	var slot := body.equip_egg(&"vagina_inner")
	var motor := body.binding_at(slot).motor
	motor.switch_mode(Mode.LOW)
	c.switched_off = true
	rng.seed = 42
	check(actor.apply_remote(false,rng) and motor.tier==Mode.MEDIUM and c.switched_off and c.strength==1,"off collar ignores raise for active motor")
	body.remove_binding(slot)
	body.remove_binding(NECK)

func check_effects(actor: Actor) -> void:
	var c := equip(actor)
	reset_actor(actor)
	check(not actor.has_back_support(),"open ground for balance tests")
	for tier in 3:
		reset_actor(actor)
		c.charge = c.capacity
		c.switch_mode(tier)
		var start := actor.stamina
		var limit := actor.fall_limit()
		c.remaining = 0.25
		actor._advance_collar(0.25)
		check(actor.stamina==start-5*c.strength and actor.pleasure.value==c.strength,"direct loss, base gain, no pressure multiplier")
		check(is_equal_approx(actor.balance.added,limit*0.1*c.strength) and c.capacity-c.charge==15*c.strength,"fall fraction and proportional battery cost")
	reset_actor(actor)
	var stamina := actor.stamina
	c.charge = c.capacity
	c.activity = 2.5
	c.remaining = 0.5
	actor._monitor_run(50.0,true,0.5)
	actor._advance_collar(0.5)
	check(c.charge==630 and actor.stamina==stamina-30 and actor.pleasure.value==6 and is_equal_approx(actor.balance.added,actor.fall_limit()*0.6),"two fully independent high hits")
	check(c.flash>0.0,"discharge lamp")
	reset_actor(actor)
	actor.pleasure.apply_mark()
	actor._collar_activity(3.0)
	check(is_equal_approx(actor.pleasure.value,4.5),"normal gain modifier")
	actor.pleasure.mark_left = 0.0
	reset_actor(actor)
	var triggers := []
	actor.balance.threshold_reached.connect(func(): triggers.append(true))
	actor.balance.added = actor.fall_limit()*0.8
	c.remaining = 0.1
	actor._advance_collar(0.1)
	actor.balance.start_input_window()
	actor.balance.cursor = 1
	actor.balance.remaining = 1.75
	var sequence := actor.balance.sequence.duplicate()
	actor._collar_activity(3.0)
	check(triggers.size()==1 and actor.balance.checking() and is_equal_approx(actor.balance.added,actor.fall_limit()*1.4),"threshold enters only one check")
	check(actor.balance.sequence==sequence and actor.balance.cursor==1 and actor.balance.remaining==1.75,"second shock preserves input and time")
	reset_actor(actor)
	paused = false
	var exhausted := []
	actor.stamina_depleted.connect(func(): exhausted.append(true))
	actor.stamina = 2.0
	actor._collar_activity(6.0)
	check(actor.stamina==0 and exhausted.size()==1,"loss clamps to zero and signals once")
	reset_actor(actor)
	actor.body.remove_binding(NECK)

func check_support(actor: Actor) -> void:
	const Height := Actor.Item.Height
	var wall := StaticBody2D.new()
	wall.collision_layer = Height.LOW | Height.MEDIUM | Height.HIGH
	var surface := CollisionShape2D.new()
	surface.shape = RectangleShape2D.new()
	surface.shape.size = Vector2(2,20)
	wall.add_child(surface)
	wall.position = actor.position + Vector2(9,0)
	current_scene.add_child(wall)
	await physics_frame
	await physics_frame
	reset_actor(actor)
	var c := equip(actor)
	var start := actor.stamina
	c.remaining = 0.5
	actor._advance_collar(0.5)
	check(actor.has_back_support() and actor.balance.added==0 and not actor.balance.checking(),"wall prevents fall load")
	check(actor.stamina==start-15 and actor.pleasure.value==3 and c.charge==675,"support leaves all other effects intact")
	actor.body.remove_binding(NECK)
	wall.queue_free()
	await physics_frame
	await physics_frame
	reset_actor(actor)

func check_effort(actor: Actor) -> void:
	var c := equip(actor)
	c.switch_mode(Mode.LOW)
	var body := actor.body
	var escape := actor.escape
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	var start := actor.position
	actor.record_escape_effort(3.0)
	actor._monitor_run(0.0,true,1.0)
	actor._monitor_run(40.0,false,1.0)
	actor._prepare_hop(1.0,50,true,1.0,0.05)
	actor._cancel_windup()
	check(c.activity==0 and c.charge==720,"idle, walking, windup and default escape effort ignored")
	actor._monitor_run(20.0,true,1.0)
	actor._advance_collar(2.0)
	check(c.activity==1.0,"stopping keeps sprint time")
	for fast in [false,true]:
		actor._hop_sprinting = fast
		actor.step.begin(Vector2.UP,4.0,1.0,1.1,0.0,false)
		actor._advance_step(0.4)
		actor._advance_step(0.8)
		actor._advance_step(0.1)
		check(absf(c.activity-(2.0 if fast else 1.0))<0.000001,"only fast hop movement, no cooldown or extra landing time")
		actor.position=start
	actor._hop_sprinting=false
	Terms.install(DETECT)
	check(Terms.danger==1 and Terms.rank("shock_detection")==1,"detection costs exactly one")
	const SLOT := &"above_knee"
	body.equip_binding(SLOT,body.default_kind(SLOT))
	var binding := body.binding_at(SLOT)
	trial.inspector._select(SLOT)
	trial.inspector._act(Method.STRUGGLE)
	check(trial.live and escape.balance!=null,"live struggle")
	if escape.balance:
		escape.advance(0.5)
		check(is_equal_approx(c.activity,2.0),"waiting does not count")
		escape.balance.press(escape.balance.active_side,true)
		escape.advance(0.25)
		check(is_equal_approx(c.activity,2.25),"raw effort independent of pressure")
		trial._close()
	binding.set_fit(0.6)
	trial.inspector._act(Method.SLIP)
	check(trial.live and escape.slip_round!=null,"live slip")
	if escape.slip_round:
		var game := escape.slip_round
		game.press(game.lead,true)
		escape.advance(0.1)
		game.press(game.lead,false)
		escape.advance(0.3)
		check(is_equal_approx(c.activity,2.35),"push counts, recoil does not")
		trial._close()
	binding.set_fit(0.45)
	check(escape.start(SLOT,Method.STRUGGLE),"loose struggle channel")
	escape.advance(0.25)
	escape.cancel()
	check(is_equal_approx(c.activity,2.60),"channel effort counted")
	check(escape.start(SLOT,Method.SLIP),"loose slip channel")
	escape.advance(0.4)
	escape.cancel()
	check(is_zero_approx(c.activity) and c.charge==705.0,"mixed activity pays exactly once at three seconds")
	check(escape.start(SLOT,Method.UNTIE),"ordinary hand removal")
	escape.advance(0.2)
	escape.cancel()
	check(is_zero_approx(c.activity),"hand removal ignored")
	body.remove_binding(SLOT)
	body.equip_beads(2)
	body.binding_at(B.BEADS).durability = 1.0
	check(escape.start(B.BEADS,Method.STRUGGLE) and not body.is_worn(B.BEADS),"instant effort removes its target")
	check(is_equal_approx(c.activity,1.0),"instant effective struggle counts once, no completion bonus")
	escape._pay_qte(2.0)
	check(is_equal_approx(c.activity,1.5),"shared mechanical arm / iron grip payment")
	Terms.install()
	body.remove_binding(NECK)

func check_live_balance(actor: Actor) -> void:
	const SLOT := &"above_knee"
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	var sheet = trial.inspector
	var hud = current_scene.get_node("Overlay/FallHUD")
	Terms.install(DETECT)
	reset_actor(actor)
	var c := equip(actor)
	c.activity = 2.95
	actor.balance.added = actor.fall_limit() * 0.8
	actor.body.equip_binding(SLOT,actor.body.default_kind(SLOT))
	sheet._select(SLOT)
	sheet._open()
	sheet._act(Method.STRUGGLE)
	check(trial.live and not paused and sheet.backdrop.visible,"live struggle lends the sheet's pause")
	if actor.escape.balance:
		actor.escape.balance.press(actor.escape.balance.active_side,true)
		trial._advance_round(0.1)
		check(c.charge==675 and actor.balance.checking() and hud.intro.visible and paused,"activity shock starts balance intro during live struggle")
		check(not sheet.backdrop.visible and not trial.shade.visible and not actor.restraint_controls,"live struggle yields input to balance")
		hud._process(10.0)
		check(not paused and hud.anticipating and actor.balance.remaining>0,"only the balance timer owns the next input")
	reset_actor(actor)
	hud._process(0.01)
	actor.body.remove_binding(SLOT)
	actor.body.remove_binding(NECK)
	Terms.install()

func check_recapture(actor: Actor) -> void:
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol.change_alert(82-patrol.alert.value,true)
	var carrier = patrol._nearest_box(actor.global_position)
	check(carrier != null,"box available for ordinary escort")
	if not carrier: return
	actor.body.equip_binding(NECK,Kind.BELL_COLLAR)
	var bell := actor.body.binding_at(NECK)
	bell.charm = B.Charm.TRACK
	patrol._start_escort(carrier)
	check(actor.body.binding_at(NECK)==bell and patrol.alert.value==82,"no premature swap on pickup")
	patrol._stage = patrol.Transfer.RETURN_PLAYER
	carrier.global_position = patrol._return_point.move_toward(patrol.destination_door.global_position,17.0)
	actor.global_position = patrol._return_point
	patrol._trail = PackedVector2Array([actor.global_position,carrier.global_position])
	patrol._route.assign([{"at":carrier.global_position}])
	patrol._advance_escort(0.0)
	check(patrol.alert.value==90 and NECK in patrol._fitting_slots,"ordinary escort 82 to 90")
	while NECK in patrol._fitting_slots: patrol._advance_fitting()
	var neck := actor.body.binding_at(NECK)
	check(neck.shock and neck.level==4 and neck.has_lock and neck.shock.strength==3 and neck.shock.charge==720,"post-arrival loadout replaces enchanted bell")

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	Terms.install()
	check_clocks()
	check_distribution()
	await check_load_run()
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	if has_meta(&"load_error"):
		push_error(get_meta(&"load_error"))
		quit(1)
		return
	set_meta(Terms.DRAFT_SEED,702)
	change_scene_to_file(State.Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var actor: Actor = current_scene.player
	actor.set_physics_process(false)
	actor.strength = 5
	actor.dexterity = 5
	reset_actor(actor)
	check_equipment(actor)
	equip(actor)
	check_snapshots(actor)
	await check_support(actor)
	check_effort(actor)
	check_live_balance(actor)
	check_effects(actor)
	await process_frame
	check_recapture(actor)
	unload_current_scene()
	await process_frame
	print("SHOCK COLLAR ",checks," checks ",errors," errors")
	quit(int(errors>0))
