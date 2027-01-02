extends "res://tools/verify_touch.gd"

const Alert := preload("res://factory/alert_rules.gd")
const Slots := preload("res://factory/save_slots.gd")
const Binding := State.Binding
const A := &"anus_inner"
const B := &"vagina_inner"
const Eggs := Binding.EGG_SLOTS

func _uniform() -> void:
	var alert := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 23578
	var counts := {}
	var sites := {}
	for tier in 4:
		alert.value = [0,20,40,70][tier]
		for i in 12:
			if tier == 3: alert.value = [70,89,90,99,100,90][i%6]
			var body := Alert.Body.new()
			root.add_child(body)
			body.primary_family = Binding.Family.LEATHER if i%2 else Binding.Family.ROPE
			alert.apply_uniform(body,rng)
			var slots := body.egg_slots()
			check(slots.size() in [[0],[0],[1],[2,3]][tier],"egg alert count")
			if tier == 3:
				if alert.value < 90: check(slots.size() == 2,"two units before 90")
				elif alert.value == 100: check(slots.size() == 3,"three units at 100")
				else: counts[slots.size()] = true
			for slot in slots:
				var egg := body.binding_at(slot)
				sites[egg.egg_site] = true
				check(egg.motor.capacity == (tier+1)*90 and egg.motor.mode in ([1,3] if tier==2 else [2]),"egg uniform mode and capacity")
			body.free()
	check(counts.size() == 2 and sites.has(A) and sites.has(B),"egg random coverage")
	var body := Alert.Body.new()
	root.add_child(body)
	var alternatives := {}
	alert.value=70
	for i in 80:
		var sample := Alert.Body.new()
		sample.primary_family=Binding.Family.ROPE
		alert.apply_uniform(sample,rng,true)
		var pull := sample.binding_at(Binding.BEADS)
		check(pull!=null and sample.is_worn(Binding.INSERT)!=sample.is_worn(Binding.WAND),"one front and one rear device")
		if pull: alternatives[Vector2i(pull.kind,int(sample.is_worn(Binding.WAND)))]=true
		var repeat := alert.uniform_slots(sample,rng,true)
		check(not repeat.has(Alert.PULL_FITTING) and not repeat.has(Alert.INSERT_FITTING) and not repeat.has(Binding.WAND),"retain equipped devices")
		check(sample.egg_slots().size()==2,"recapture always fills egg quota independently")
		sample.free()
	check(alternatives.size()==4,"all front and rear combinations occur")
	var first := body.equip_egg(A)
	var initial := body.binding_at(first)
	initial.motor.charge = 15.0
	for slot in alert.uniform_slots(body,rng):
		alert.fit_uniform_piece(body,slot)
	check(body.egg_slots().size() in [2,3] and body.binding_at(first) == initial and initial.motor.charge == 15.0,"recapture only adds missing units")
	body.free()

func _click_button(button: Button) -> void:
	await process_frame
	await process_frame
	var click := InputEventMouseButton.new()
	click.position = button.get_global_transform_with_canvas() * (button.size / 2)
	check(button.is_visible_in_tree() and root.get_visible_rect().has_point(click.position), "egg control reachable " + button.text)
	click.button_index = MOUSE_BUTTON_LEFT
	for down in [true, false]:
		click.pressed = down
		root.push_input(click, true)

func _check_tools(menu, sheet, body) -> void:
	check(menu.open_menu(), "egg debug pause")
	await _click_button(menu.open_console)
	menu.console.current_tab = sheet.part_region[A]
	var buttons = menu.egg_buttons
	for site in [A, A, B]:
		await _click_button(buttons[site])
	check(body.egg_slots(A) == [Eggs[0], Eggs[1]] and body.egg_slots(B) == [Eggs[2]], "egg console mixed stack")
	check(buttons[A].disabled and buttons[B].disabled, "egg console shared limit")
	var last = body.binding_at(Eggs[2])
	await _click_button(buttons[Eggs[1]])
	check(buttons[Eggs[1]].disabled and not buttons[B].disabled and body.binding_at(Eggs[2]) == last, "egg console remove by number")
	await _click_button(buttons[B])
	check(body.egg_slots(B) == [Eggs[1], Eggs[2]], "egg console refill gap")
	for slot in Eggs:
		await _click_button(buttons[slot])
	check(body.egg_slots().is_empty(), "egg console clear")
	await _click_button(menu.back)
	await _click_button(menu.resume)
	sheet._select(A)
	sheet._open()
	await create_timer(0.3).timeout
	await _click_button(sheet.trial)
	await _click_button(sheet.equip)
	check(sheet.selected == Eggs[0] and body.egg_slots(A) == [Eggs[0]], "egg fitting from empty site")
	await _click_button(sheet.equip)
	check(body.egg_slots().is_empty(), "egg fitting removal")
	sheet._close()

func _check_accessory_face(p, art) -> void:
	var body = p.body
	body.nipple_rings = true
	p.pleasure.gain(67.8)
	check(art.figure.texture == art.BaseArt and art.expression_tier == 3, "ring alone uses the current pleasure tier")
	var first = body.equip_egg(B)
	var second = body.equip_egg(A)
	p.pleasure.gain(12.2)
	check(body.restraint_count == 0 and art.expression_tier == 4 and
			art.eye_expression.current == art.Expressions.get_frame_texture(&"eyes", 3) and
			art.mouth_expression.current == art.Expressions.get_frame_texture(&"mouth", 3),
			"80 percent with a ring and two eggs updates both face layers")
	check(p.voice_tier() == p.pleasure.voice_tier(), "accessories keep the unrestrained voice thresholds")
	body.nipple_rings = false
	body.take_off(first)
	check(body.is_worn(second) and art.expression_tier == 4, "remaining egg keeps the face after slot one clears")
	p.pleasure.gain(20.0)
	check(art.expression_tier == 5, "egg alone shows the peak tier")
	p.pleasure.advance(p.pleasure.lock_left)
	check(art.expression_tier == 0 and not art.eye_expression.surface.texture and not art.mouth_expression.surface.texture,
			"face resets after peak")
	p.pleasure.advance(p.pleasure.after_left)
	p.pleasure.gain(60.0)
	check(art.expression_tier == 3, "egg alone reaches the third tier again")
	body.take_off(second)
	check(art.figure.texture == art.UnboundArt and art.expression_tier == 0 and p.portrait_expression_tier() == -1,
			"removing the last accessory restores the unbound portrait")
	p.pleasure.advance(40.0)

func _enemy_pool() -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 25481
	for row in [[0,60,2,0,0],[19,60,2,0,0],[20,75,2,15,0],[39,75,2,15,0],
			[40,100,3,20,2],[69,100,3,20,2],[70,120,4,25,3],[89,139,4,25,3],
			[90,140,4,30,3],[99,149,4,30,3],[100,150,4,35,3]]:
		rules.value = row[0]
		for drone in [false,true]:
			var body := Alert.Body.new()
			root.add_child(body)
			body.primary_family = Binding.Family.LEATHER
			rules.fit_uniform_piece(body,&"above_knee",rng)
			var piece := body.binding_at(&"above_knee")
			check(piece.level == row[2] and is_equal_approx(piece.remaining_ratio(Method.STRUGGLE),row[1]/100.0),
					"alert fit and level %d" % rules.value)
			# Replay the first roll on either side of the threshold with both categories open.
			var seen := {}
			for i in 1500:
				var before := rng.state
				var roll := rng.randi_range(0,99)
				if roll not in [maxi(0,row[3]-1),row[3]] or seen.has(roll): continue
				seen[roll] = true
				rng.state = before
				var site := rules._try_accessory(body,rng,true)
				check((site != &"") == (roll < row[3]),"equipment draw boundary %d / %d" % [rules.value,roll])
				if site: body.remove_binding(site)
				if seen.size() == 2 or row[3] == 0: break
			check(seen.size() == (1 if row[3] == 0 else 2),"both boundary rolls exercised")
			for i in 48:
				if not rules.add_random(body,rng,drone,not drone): break
			check(body.egg_slots().size() == row[4],"enemy egg cap %d / %s" % [rules.value,drone])
			check(body.nipple_rings == (rules.value >= 20) and (body.motor != null or body.bell_ring() != null) == (rules.value >= 40),
					"enemy ring threshold %d / %s" % [rules.value,drone])
			if body.nipple_rings: check(body.binding_at(&"nipples").level == row[2],"enemy ring level")
			for slot in body.egg_slots():
				check(body.binding_at(slot).level == row[2],"enemy egg level")
			check(not rules.add_random(body,rng,drone),"full loadout cannot be refitted")
			body.free()

func _enemy_actions() -> void:
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var body: Alert.Body = p.body
	body.primary_family = Binding.Family.LEATHER
	var encounter = current_scene.get_node("PatrolEncounter")
	var rules: Alert = encounter.alert
	var notices := []
	var report := func(message, _category): notices.append(message)
	p.action_reported.connect(report)
	rules.value = 19
	for target in [20,21,39,40,69,70,89,90,99,100,100]:
		encounter.change_alert(target-rules.value)
	p.action_reported.disconnect(report)
	check(notices.size() == 5,"one equipment notice per upward threshold crossing")
	rules.value = 20
	encounter.rng.seed = 338
	var drone = encounter._spawn(encounter.Patrol.Kind.DRONE)
	body.equip_binding(&"nipples")
	var wrap := body.binding_at(&"nipples")
	for i in 48:
		if not rules.add_random(body,encounter.rng,true): break
	body.remove_binding(&"nipples")
	var stock: int = drone.stock
	p.stamina = p.stamina_limit * 0.5
	normal_drone_hit(p)
	drone._drone_action()
	check(drone.stock == stock and not body.nipple_rings,"no equipment at half stamina")
	p.stamina = p.stamina_limit * 0.4
	normal_drone_hit(p)
	drone._drone_action()
	check(drone.stock == stock-1 and body.nipple_rings and not body.motor,"last available ring uses one stock")
	check(body.binding_at(&"nipples_outer") == wrap,"enemy fitting preserves outer layer")
	rules.value = 40
	for i in 48:
		if not rules.add_random(body,encounter.rng,false,true): break
	check((body.motor != null or body.bell_ring() != null) and body.binding_at(&"nipples_outer") == wrap,"random upgrade keeps outer layer")
	# The remaining checks require a battery even if the random draw selected bells.
	if body.bell_ring():
		body.remove_binding(&"nipples")
		rules._equip_ring(body)
	check(body.motor != null and body.binding_at(&"nipples_outer") == wrap,"upgrade keeps outer layer")
	if not body.motor: return
	var motor := body.motor
	motor.charge = 12.0
	body.remove_binding(Eggs[1])
	var remaining_egg := body.binding_at(Eggs[0]).motor
	remaining_egg.charge = 0.0
	encounter._remember_loadout()
	body.remove_binding(&"above_knee")
	encounter._inspection_result()
	check(rules.value == 42 and body.is_worn(&"above_knee") and body.egg_slots().size() == 2,
			"inspection restores missing gear then adds an egg")
	check(body.motor == motor and motor.charge == motor.capacity,"penalty inspection recharges existing ring")
	check(body.binding_at(Eggs[0]).motor == remaining_egg and remaining_egg.charge == remaining_egg.capacity,"penalty inspection recharges depleted egg")
	motor.charge = 12.0
	rules.apply_uniform(body,encounter.rng)
	check(body.motor == motor and motor.charge == 12.0 and body.egg_slots().size() == 2,"recapture preserves existing devices")

func run() -> void:
	_uniform()
	_enemy_pool()
	await _enemy_actions()
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var b = p.body
	b.primary_family = Binding.Family.LEATHER
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.get_node("BodyInspector")
	var art = hud.console.portrait
	await _check_tools(hud.get_node("PauseMenu"),sheet,b)
	_check_accessory_face(p, art)
	b.equip_binding(&"nipples")
	var belt = b.binding_at(&"nipples")
	check(b.equip_egg(&"vagina_outer") == &"","outer site excluded")
	sheet.add_egg_buttons[A].pressed.emit()
	check(b.binding_at(&"nipples")==belt and not b.is_worn(&"nipples_outer"),"egg leaves chest alone")
	b.nipple_rings = true
	sheet.add_egg_buttons[A].pressed.emit()
	sheet.add_egg_buttons[B].pressed.emit()
	check(b.egg_slots(A).size()==2 and b.egg_slots(B).size()==1 and b.equip_egg(A)==&"" and sheet.add_egg_buttons[B].disabled,"shared cap")
	sheet._select(A)
	check(sheet.selected==Eggs[0] and sheet.motor_label.visible,"site selection")
	sheet._select(Eggs[1])
	sheet.motor_mode.item_selected.emit(3)
	check(b.binding_at(Eggs[1]).motor.mode==3 and b.binding_at(Eggs[0]).motor.mode==0,"independent debug modes")
	b.set_sensitivity(A,10)
	b.set_sensitivity(B,10)
	b.set_sensitivity(&"nipples",0)
	check(is_equal_approx(b.vibration_gain(1,A),1.25) and is_equal_approx(b.vibration_gain(1,B),1.5),"sensitivity multipliers")
	var fitted := [&"nipples"] + Eggs
	for i in fitted.size():
		var slot = fitted[i]
		var m = b.binding_at(slot).motor
		var tier: int = [0,0,1,2][i]
		m.switch_mode(tier)
		m.offset = 0
		m.clip = tier * Binding.Motor.clips_per_tier()
	p.pleasure.value = 0
	p._advance_vibration(0.1)
	check(is_equal_approx(p.pleasure.value,0.4+0.15*1.25+0.3*1.25+0.45*1.5),"combined pulses")
	var streams := {}
	var playbacks := {}
	for slot in fitted:
		var channel = p.motor_channels[slot]
		check(channel.playing and channel.stream == Binding.Motor.Library.CLIPS[b.binding_at(slot).motor.clip][0],"sounding " + slot)
		streams[channel] = true
		playbacks[channel.get_stream_playback()] = true
	check(streams.size()==4 and playbacks.size()==4 and not playbacks.has(null),"four concurrent channels")
	art._sync_lights()
	check(art.egg_material.get_shader_parameter(&"lights").is_equal_approx(Vector3(0.28,0.62,1.0)),"independent green lights")
	check(p.locked and p.vibration_pause_left == p.VIBRATION_PAUSE_SECONDS, "simultaneous motors share one pause")
	p.advance_condition(p.VIBRATION_PAUSE_SECONDS)
	check(not p.locked, "simultaneous pauses do not stack")
	b.equip_binding(&"mid_thigh")
	check(art.egg_layers[2].current.region.position == Vector2(520,348),"belt registration")
	b.set_sample_worn(&"mid_thigh",true,Binding.Kind.ROPE)
	check(art.egg_layers[2].current.region.position == Vector2(520,696),"rope registration")
	b.set_sample_worn(&"mid_thigh",false)
	b.equip_binding(&"vagina_outer")
	check(not p.escape.can_untie(Eggs[1]) and not b.take_off(Eggs[1]),"belt blocks interior")
	b.take_off(&"anus")
	b.equip_binding(&"wrist")
	check(not p.escape.can_untie(Eggs[1]),"arms required")
	b.take_off(&"wrist")
	var before: float = p.pleasure.value
	check(p.escape.start(Eggs[1],Method.UNTIE),"untie single unit")
	p.escape.advance(p.escape.duration+0.1)
	check(is_equal_approx(p.pleasure.value,before) and not b.is_worn(Eggs[1]) and b.binding_at(&"nipples_outer")==belt,"no removal gain or chest shift")
	check(not art.egg_layers[1].surface.visible and art.egg_layers[0].surface.visible and art.egg_layers[2].surface.visible,"middle removed without shifting")
	check(not p.motor_channels[Eggs[1]].playing and p.motor_channels[Eggs[0]].playing and p.motor_channels[Eggs[2]].playing and p.motor_channels[&"nipples"].playing,"only removed channel stops")
	b.binding_at(Eggs[0]).motor.charge=0.01
	p._advance_vibration(0.1)
	check(not p.motor_channels[Eggs[0]].playing and p.motor_channels[Eggs[2]].playing and p.motor_channels[&"nipples"].playing,"battery stops its own channel")
	var snapshot = b.inspection_snapshot()
	b.take_off(Eggs[2])
	b.restore_missing(snapshot)
	check(b.binding_at(Eggs[2]).egg_site==B,"inspection restores site")
	var data = State.capture(current_scene)
	check(Slots._can_restore(data) and Slots.load_run(self,data),"egg save")
	await scene_changed
	await physics_frame
	b=current_scene.player.body
	check(b.egg_slots()==[Eggs[0],Eggs[2]] and b.egg_slots(B)==[Eggs[2]],"saved stack gap and locations")
	check(b.binding_at(Eggs[0]).motor.charge==0.0 and b.binding_at(Eggs[2]).motor.start_interrupt_cd>0.0 and b.motor!=null,"restored independent power and cooldown")
	check(b.equip_egg(B)==Eggs[1],"reuse gap")
	for slot in Eggs: b.take_off(slot)
	for i in 3: b.equip_egg(B)
	check(b.egg_slots(B).size()==3 and b.equip_egg(A)==&"","all three at one site")
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("EGGS ",checks," checks ",errors," errors")
	quit(int(errors>0))

