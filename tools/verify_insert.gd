extends "res://tools/verify_touch.gd"
const Slots := preload("res://factory/save_slots.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Binding := State.Binding
const I := Binding.INSERT

func run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 493
	var rules := Alert.new()
	for score in [0,69,70,100]:
		rules.value = score
		var sample := Alert.Body.new()
		root.add_child(sample)
		rules.apply_uniform(sample,rng)
		check(sample.is_worn(I) == (score>=70),"insert uniform %d"%score)
		sample.free()
		var trap := false
		var random := false
		for j in 40:
			sample = Alert.Body.new()
			root.add_child(sample)
			rules.stimulus_trap(sample,rng)
			trap = trap or sample.is_worn(I)
			sample.free()
			sample = Alert.Body.new()
			root.add_child(sample)
			random = random or rules._try_accessory(sample,rng,false)==I
			sample.free()
		check(trap==(score>=70) and random==(score>=70),"insert pool %d"%score)
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p=current_scene.player
	var b=p.body
	var panel=current_scene.get_node("Overlay/Location").console.portrait
	check(b.equip_insert(3) and not b.equip_insert(3),"unique insert")
	var device=b.binding_at(I)
	check(device.display_name=="啵啵贝","insert display name")
	check(device.level==4 and device.motor.capacity==Binding.Motor.new(4,true).capacity,"fixed grade and power")
	var values := []
	b.stimulate(0.,3.,func(amount): values.append(amount))
	check(values.size()==1 and is_equal_approx(values[0],0.2),"movement tension")
	for band in [1,2,3]:
		p.pleasure.value=0.
		p._vibration_pulse(band,I)
		check(is_equal_approx(p.pleasure.value,[0.,0.25,0.43,0.61][band]),"pulse %d"%band)
	device.motor.switch_mode(0)
	device.motor.offset=0.
	device.motor.clip=1
	p._advance_vibration(.1)
	panel._process(0.)
	check(panel.covered_waves.visible and panel.insert_layer.texture!=null,"insert wave")
	for kind in [Binding.Kind.CROTCH_ROPE, Binding.Kind.CROTCH_BELT]:
		b.equip_binding(&"vagina_outer",kind,false,false,false,false,0.,-1,true)
		check(panel.insert_material.get_shader_parameter("insert_light") == device.motor.light and device.motor.light > 0., "insert pulse through strap or rope")
		b._remove_binding(&"vagina_outer")
	p._advance_vibration(.23)
	panel._process(0.)
	check(not panel.covered_waves.visible,"insert rest")
	for i in 3: b.equip_egg(I)
	check(b.egg_slots(I).size()==3 and b.binding_at(I)==device,"independent eggs")
	check(b.wear_garter(3) and panel.garter.current and panel.insert_material.get_shader_parameter("garter"), "insert backing clears standalone garter")
	check(b.take_off(&"thigh_root") and not panel.insert_material.get_shader_parameter("garter"), "insert clears garter mask on removal")
	check(b.equip_wand(3) and panel.wand.get_index()>panel.insert_layer.get_index(),"wand overlay")
	b.equip_binding(&"vagina_outer",Binding.Kind.CROTCH_BELT,false,false,false,false,0.,-1,true)
	check(not b.take_off(I) and panel.insert_layer.texture.atlas.resource_path.ends_with("insert_belt_2.png"),"covered")
	check(panel.insert_motor == null and panel.insert_material.get_shader_parameter("insert_light") == 0., "external wand blocks insert light")
	var data=State.capture(current_scene)
	check(Slots._can_restore(data),"insert save")
	var invalid=data.duplicate(true)
	invalid.actor.wear[I].level=3
	check(not Slots._can_restore(invalid),"reject insert level override")
	if Slots.load_run(self,data):
		await scene_changed
		await physics_frame
		b=current_scene.player.body
		check(b.is_worn(I) and b.egg_slots(I).size()==3,"reload")
		b.take_off(&"vagina_outer")
		check(b.take_off(I) and b.egg_slots(I).size()==3,"separate removal")
	else: check(false,"insert load")
	print("INSERT ",checks," errors ",errors)
	await create_timer(.4).timeout
	quit(int(errors>0))
