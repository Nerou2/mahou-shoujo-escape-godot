extends "res://tools/verify_touch.gd"
const Slots := preload("res://factory/save_slots.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Binding := State.Binding
const W := Binding.WAND
const T := &"thigh_root"

func _patterns() -> void:
	var actor := preload("res://player/player.gd")
	var wand := Binding.Motor.new(3,true)
	var egg := Binding.Motor.new(3)
	for tier in 3:
		var tone: AudioStreamWAV = actor.WAND_AUDIO[tier]
		check(tone.format == AudioStreamWAV.FORMAT_16_BITS and not tone.stereo and tone.mix_rate == 24000 and tone.data.size() == 288000,"wand source PCM")
		wand.tier = tier
		egg.tier = tier
		wand.rng.seed = 617
		egg.rng.seed = 617
		var same := true
		for i in 100:
			if wand._pick_clip() != egg._pick_clip(): same = false
		check(same,"shared pattern selection")
	wand.offset = 0.0
	wand.clip = 1
	var pulses := []
	var pulse := func(band): pulses.append(band)
	var start_motor := func(): pass
	wand.advance(0.15,pulse,start_motor)
	check(is_equal_approx(wand.pulse_phase(),150.0/295.0) and pulses == [2],"short pulse phase")
	wand.advance(0.2,pulse,start_motor)
	check(wand.pulse_phase() < 0.0 and pulses == [2],"intermittent rest")
	wand.advance(0.15,pulse,start_motor)
	check(is_equal_approx(wand.pulse_phase(),25.0/195.0) and pulses == [2,2],"second pulse restarts")
	var restored := Binding.Motor.new(3,true)
	restored.restore(wand.snapshot())
	check(restored.clip == wand.clip and restored.pulse_phase() == wand.pulse_phase(),"restore pulse")
	for clip in Binding.Motor.Library.CLIPS.size():
		var pcm: PackedByteArray = actor.wand_audio(clip).data
		check(pcm.size() == 288000,"six second wand stream %d" % clip)
		var previous := 0
		for span in Binding.Motor.Library.CLIPS[clip][1]:
			var start := int(span[0]) * 48
			var finish := int(span[1]) * 48
			if previous < start:
				check(pcm.slice(previous,start).count(0) == start - previous,"silent interval %d" % clip)
			var source: PackedByteArray = actor.WAND_AUDIO[span[2]-1].data
			check(pcm.slice(start+144,finish-144) == source.slice(start+144,finish-144),"wand band %d" % clip)
			previous = finish
		if previous < pcm.size(): check(pcm.slice(previous).count(0) == pcm.size()-previous,"silent tail %d" % clip)

func run() -> void:
	_patterns()
	var rng := RandomNumberGenerator.new()
	rng.seed = 776
	var rules := Alert.new()
	for score in [0,39,40,69,70,100]:
		rules.value = score
		var b := Alert.Body.new()
		root.add_child(b)
		rules.apply_uniform(b,rng)
		check(b.is_worn(W)==(score>=40),"wand uniform threshold %d" % score)
		if b.is_worn(W):
			check(b.binding_at(W).level==rules.tier+1 and b.is_worn(T),"wand uniform support")
		b.free()
		var trap := false
		var enemy := false
		for i in 24:
			b=Alert.Body.new()
			root.add_child(b)
			rules.stimulus_trap(b,rng)
			trap = trap or b.is_worn(W)
			b.free()
			b=Alert.Body.new()
			root.add_child(b)
			enemy = rules._try_accessory(b,rng,false)==W or enemy
			b.free()
		check(trap==(score>=40) and enemy==(score>=40),"wand pools %d" % score)
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p=current_scene.player
	var b=p.body
	var hud=current_scene.get_node("Overlay/Location")
	var sheet=hud.get_node("BodyInspector")
	var panel=hud.console.portrait
	check(b.equip_wand(3) and not b.equip_wand(2),"wand limit")
	check(b.wears_garter() and p.inventory.garter.tier==4 and b.binding_at(T).level==4,"wand garter")
	check(not b.take_off(W) and not p.escape.can_untie(W),"wand no direct release")
	check(panel.wand.texture!=null and panel.garter.texture==null,"wand attached art")
	sheet._select(W)
	check(sheet.motor_label.visible,"wand readable")
	b.nipple_rings=true
	for i in 3:b.equip_egg(&"vagina_inner")
	b.equip_binding(&"vagina_outer",Binding.Kind.CROTCH_BELT,false,false,false,false,0.,-1,true)
	check(b.is_worn(&"vagina_outer") and b.egg_slots().size()==3,"wand independent")
	var five_motors := [W,&"nipples"] + Binding.EGG_SLOTS
	for point in five_motors:
		var motor=b.binding_at(point).motor
		motor.switch_mode(0)
		motor.offset=0.
		motor.clip=0
	p.pleasure.value=0.
	p._advance_vibration(.1)
	check(is_equal_approx(p.pleasure.value,1.45),"wand five pulses")
	for point in five_motors:check(p.motor_channels[point].playing,"wandaudio "+point)
	check(p.motor_channels[W].stream==p.WAND_AUDIO[0],"wand tone")
	check(panel.wand.get_index()>panel.egg_layers[0].get_index(),"wand above egg")
	var drive = b.binding_at(W).motor
	panel._process(0.0)
	check(drive.light > 0 and panel.wand_material.get_shader_parameter("wand_light") > 0.5,"wand light follows active motor")
	var wave: Vector2 = panel.wand_material.get_shader_parameter("wand_wave")
	check(wave.x > 0 and is_equal_approx(wave.y,drive.light),"wave follows pulse and intensity")
	check(not panel.covered_waves.visible, "covered eggs do not double the visible wand pulse")
	drive.switched_off = true
	panel._process(0.0)
	var egg = b.binding_at(Binding.EGG_SLOTS[0]).motor
	check(panel.covered_waves.visible and panel.wave_material.get_shader_parameter("lower_wave") ==
			Vector2(egg.pulse_phase(),egg.light), "covered eggs follow the motor while wand is silent")
	drive.switched_off = false
	b.equip_binding(&"suit")
	panel._process(0.0)
	check(not panel.wand_motor and not panel.ring_motor and not panel.egg_lead.texture and
			panel.covered_waves.visible and panel.wave_material.get_shader_parameter("chest_wave") ==
			Vector2(b.motor.pulse_phase(),b.motor.light), "suit shows waves without revealing equipment")
	for point in five_motors:
		if point != W: b.binding_at(point).motor.switched_off = true
	panel._process(0.0)
	check(panel.wave_material.get_shader_parameter("lower_wave") == wave and
			panel.wave_material.get_shader_parameter("chest_wave") == Vector2.ZERO, "suit wand alone")
	drive.charge = 0.0
	panel._process(0.0)
	check(not panel.covered_waves.visible, "covered motors off or depleted")
	drive.charge = drive.capacity
	for point in five_motors: b.binding_at(point).motor.switched_off = false
	b.open_zipper(&"suit")
	check(not panel.covered_waves.visible and panel.wand_motor == drive, "uncover returns to visible wand pulse")
	var elapsed = drive.elapsed
	drive.elapsed += 300.0
	panel._process(0.0)
	check(panel.wand_material.get_shader_parameter("wand_light") == 0.0,"light fades between continuous pulses")
	check(panel.wand_material.get_shader_parameter("wand_wave").x > wave.x,"wave travels out after light fades")
	drive.elapsed = elapsed
	drive.switched_off = true
	panel._process(0.0)
	check(panel.wand_material.get_shader_parameter("wand_light") == 0.0,"wand switch off")
	check(panel.wand_material.get_shader_parameter("wand_wave") == Vector2.ZERO,"wave cleared: wand switch off")
	drive.switched_off = false
	var patrol = current_scene.get_node("PatrolEncounter")
	patrol._remember_loadout()
	for point in five_motors:
		b.binding_at(point).motor.charge = 0.0
	panel._process(0.0)
	check(panel.wand_material.get_shader_parameter("wand_light") == 0.0,"wand flat battery")
	check(panel.wand_material.get_shader_parameter("wand_wave") == Vector2.ZERO,"wave cleared: wand flat battery")
	var wand = b.binding_at(W).motor
	wand.switched_off = true
	patrol._decoy_count = patrol._last_count
	patrol._decoy_locks = patrol._last_locks.duplicate()
	patrol._inspection_result(true)
	check(wand.switched_off and wand.charge == 0.0, "decoy inspection leaves real batteries unchanged")
	patrol._inspection_result()
	for point in five_motors:
		var unit = b.binding_at(point).motor
		check(unit.charge == unit.capacity, "routine inspection recharges " + point)
	check(not wand.switched_off and wand.running, "inspection restarts remotely disabled wand")
	wand.switched_off = false
	b.binding_at(W).motor.charge=176.
	var data=State.capture(current_scene)
	check(Slots._can_restore(data),"wand save")
	var bad=data.duplicate(true)
	bad.actor.wear.erase(T)
	bad.items.garter=0
	check(not Slots._can_restore(bad),"wand no orphan")
	if Slots.load_run(self,data):
		await scene_changed
		await physics_frame
		p=current_scene.player
		b=p.body
		panel=current_scene.get_node("Overlay/Location").console.portrait
		check(b.is_worn(W) and b.binding_at(W).motor.capacity==720. and absf(b.binding_at(W).motor.charge-176.)<1.,"wand reload")
	else:check(false,"wand load")
	var before_release = b.inspection_snapshot()
	check(b.take_off(T) and not b.is_worn(W) and not p.motor_channels[W].playing,"wand garter release")
	check(panel.wand_motor == null and panel.wand_material.get_shader_parameter("wand_light") == 0.0,"wand light cleared")
	check(panel.wand_material.get_shader_parameter("wand_wave") == Vector2.ZERO,"wave cleared: wand light cleared")
	b.restore_missing(before_release)
	check(not b.is_worn(T) and not b.is_worn(W),"inspection cannot duplicate garter")
	for kind in [Binding.Kind.ROPE,Binding.Kind.BELT]:
		b.equip_binding(T,kind,false,true,false,false,0.,-1,true)
		var anchor=b.binding_at(T)
		check(b.equip_wand(2) and b.binding_at(T)==anchor and b.binding_at(W).motor.capacity==540.,"wand keep anchor")
		check(panel.wand_motor == b.binding_at(W).motor,"plain wand uses current motor")
		if kind == Binding.Kind.BELT:
			b.equip_binding(&"vagina_outer",Binding.Kind.CROTCH_BELT,false,false,false,true,0.,-1,true)
			check(panel.belt.texture and not panel.insert_layer.texture and panel.belt.get_index() < panel.wand.get_index(),"navy belt backing stays behind wand without insert")
			check(not b.take_off(T) and b.unlock(T) and b.is_worn(W),"wand unlock alone")
		else:
			check(not anchor.trait_of("lockable") and not b.unlock(T) and b.is_worn(W),"wand rope has no lock")
		check(b.take_off(T) and not b.is_worn(W),"wand release")
	unload_current_scene()
	await create_timer(.5).timeout
	print("WAND ",checks," checks ",errors," errors")
	quit(int(errors>0))
