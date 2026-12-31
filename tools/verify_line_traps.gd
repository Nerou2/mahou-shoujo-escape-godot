extends "res://tools/touch_input.gd"

const Terms := preload("res://factory/terms.gd")

const Settings := preload("res://factory/display_options.gd")
const State := preload("res://factory/run_state.gd")
const Slots := State.Slots
const Loot := preload("res://factory_loot.gd")
const Bolt := preload("res://factory/magic_bolt.gd")
var stage
var p
var lines
var card
var wires
var beams
var checks:=0
var failures:=0

func _initialize():
	run.call_deferred()

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error("Line traps: "+label)

func bind():
	stage=current_scene
	p=stage.player
	lines=stage.lines
	card=stage.perception.magic_hud
	wires=lines.devices.filter(func(d):return d.kind==0)
	beams=lines.devices.filter(func(d):return d.kind!=0)
	for unit in stage.get_node("PatrolEncounter").enemies:unit.set_physics_process(false)

func clear_gear():
	for point in p.body._worn.keys():p.body.remove_binding(point)

func place(d,offset:float):
	var axis:=Vector2.RIGHT if d.strip.size.y else Vector2.DOWN
	p.apply_fitted_posture(p.Posture.STANDING,d.strip.get_center()+axis*offset)
	p.marker.rotation=Vector2.UP.angle_to(axis)
	p.force_update_transform()
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	lines.previous=p.global_position

func cross_line(d):
	place(d,-6)
	p.global_position=d.strip.get_center()*2-p.global_position
	lines._physics_process(.016)

func run():
	Settings.foundry=true
	State.Alert.initial=0
	var scene=load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	seed(131)
	root.add_child(scene)
	current_scene=scene
	await physics_frame
	bind()
	check(wires.size() in range(5,9) and beams.size() in range(4,7),"device counts")
	for d in lines.devices:
		check(d.room!="旧工具间" and d.nearest(p.position).distance_to(p.position)>=155,"clear start")
		for other in lines.devices:
			if d!=other:check(d.strip.get_center().distance_to(other.strip.get_center())>=155,"separate sites")
	for pose in range(4):
		p.apply_fitted_posture(pose,p.position)
		for kind in range(4):
			var safe=[[false,false,false,false],[true,false,true,true],[true,false,true,true],[false,false,false,true]]
			check(lines._safe(kind)==safe[pose][kind],"pose %s height %s"%[pose,kind])
	p.apply_fitted_posture(0,p.position)
	p.step.active=true
	check(lines._safe(0) and lines._safe(1) and not lines._safe(2) and not lines._safe(3),"jump")
	p.step.active=false
	p.invisible_left=1.0
	check(not lines._safe(0) and lines._safe(1) and lines._safe(2) and lines._safe(3),"cloak")
	p.invisible_left=0
	var beam=beams[0]
	var rules=lines.encounter.alert
	for level in [0,39,40,69,70,100]:
		rules.value=level
		var duration=3 if level<40 else (4 if level<70 else 5)
		beam.clock=duration-.01
		check(lines.active(beam),"on boundary")
		beam.clock=duration
		check(not lines.active(beam),"off boundary")
	rules.value=0
	place(beam,-14)
	await physics_frame
	var target=lines.get_global_transform_with_canvas()*beam.strip.get_center()
	check(lines.inspect_at(target) and card.power.visible and card.power.text=="断电","beam off indicator")
	check(card.panel.get_parent()==stage.perception.hud.console.scene_info and card.panel.visible,"upper left item card")
	check(card.title.text=="红外线" and card.line_height.mask==1<<(beam.kind-1),"beam name and height")
	check(not card.preview.visible and not stage.perception.hud.findings_lens.visible,"no stale item preview")
	beam.clock=.5
	card._sync_line()
	check(card.power.text=="通电" and not card.cut.visible,"live beam indicator")
	beam.clock=5.0
	cross_line(beam)
	check(beam.cooldown==0 and rules.value==0,"pass during off phase")
	var doors=lines.Layout.near_doors(stage,beam.strip,beam.room)
	var door=doors[0]
	var index=stage.openables.find(door)
	door.unlock()
	beam.clock=.5
	cross_line(beam)
	check(beam.cooldown==30 and rules.value==3 and door.has_lock,"alarm and lock")
	check(lines.inspect_at(lines.get_global_transform_with_canvas()*beam.strip.get_center()) and card.power.text=="冷却","cooldown indicator")
	stage.perception.close_detail()
	check(not card.panel.visible and not lines.focus,"shared close clears line")
	cross_line(beam)
	check(rules.value==3,"no duplicate alarm")
	lines.destroy(wires[0],wires[0].strip.position)
	var saved=State.capture(stage)
	check(Slots._can_restore(saved),"valid snapshot")
	var bad=saved.duplicate(true)
	bad.world.lines.seals[-1]={}
	check(not Slots._can_restore(bad),"invalid door index")
	bad=saved.duplicate(true)
	bad.world.lines.rows[beam.strip.position]=[]
	check(not Slots._can_restore(bad),"invalid device row")
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(saved))),"slot accepted")
	await scene_changed
	await physics_frame
	bind()
	door=stage.openables[index]
	check(wires[0].spent and beams[0].cooldown>29 and lines.locks.has(door) and door.has_lock,"reload trap and temporary lock")
	lines._advance_locks(10)
	check(not door.has_lock,"temporary lock released")
	door.secure_after_escort(p)
	lines._seal(beams[0],10)
	lines._advance_locks(10)
	check(door.has_lock,"original lock kept")
	door.unlock()
	lines._seal(beams[0],10)
	door.unlock()
	lines._advance_locks(.1)
	check(not lines.locks.has(door) and not door.has_lock,"early unlock")
	lines._seal(beams[0],10)
	Settings.foundry=false
	check(Slots.load_run(self,State.capture(stage)),"load classic")
	await scene_changed
	await physics_frame
	check(not current_scene.lines and not current_scene.openables[index].has_lock,"no orphan seal on classic floor")
	Settings.foundry=true
	check(Slots.load_run(self,State.capture(current_scene)),"return to test map")
	await scene_changed
	await physics_frame
	bind()
	check(wires[0].spent and lines.locks.is_empty(),"disabled wire survives map style change")
	rules=lines.encounter.alert
	for level in [40,70]:
		rules.value=level
		beam=beams[1 if level==40 else 2]
		beam.clock=.2
		cross_line(beam)
		check(rules.value==level+(6 if level==40 else 10),"alarm tier")
		lines._advance_locks(14 if level==40 else 19)
		check(not lines.locks.is_empty(),"seal still active")
		lines._advance_locks(1)
		check(lines.locks.is_empty(),"seal expired")
	var before=lines.snapshot().rows.keys()
	stage.reset_after_custody()
	check(lines.snapshot().rows.keys()==before and wires[0].spent,"sites and destruction persist")
	clear_gear()
	for slot in [1,2]:p.inventory.remove_at(slot)
	var wire=wires[1]
	place(wire,-6)
	check(p.can_switch_gait() and not p.uses_standing_hop(),"free legs default to walking")
	p.toggle_gait()
	check(p.uses_standing_hop() and State.capture(stage).actor.values._free_hop,"unbound hop selection saved")
	p._prepare_hop(8.0,p.base_move_speed(),false,1.0,p.hop_windup_duration())
	lines._physics_process(.016)
	var axis:=Vector2.RIGHT if wire.strip.size.y else Vector2.DOWN
	check((p.global_position-wire.strip.get_center()).dot(axis)>0 and not wire.spent,"landing segment clears tripwire")
	p.toggle_gait()
	check(not p.uses_standing_hop(),"back to walking")
	place(wire,-14)
	await physics_frame
	await process_frame
	var screen=lines.get_global_transform_with_canvas()*wire.strip.get_center()
	finger(0,screen,true)
	finger(0,screen,false)
	check(lines.focus==wire and not card.cut.visible,"inspect without knife")
	await process_frame
	check(not card.power.visible and card.panel.size.y<=68 and card.title.text=="绊线","compact wire row")
	check(card.line_height.mask==1 and card.panel.global_position.x<40,"low wire height in item card")
	stage.perception.cycle(1)
	check(not lines.focus and not card.line_facts.visible and card.preview.visible,"cycle back to item")
	check(lines.inspect_at(screen),"return to wire")
	var knife=Loot.tool(4)
	check(p.inventory.receive(knife,1,p.held_height(1),p.held_height(1)),"hold knife")
	await physics_frame
	await process_frame
	check(card.cut.visible,"cut action")
	tap(card.cut)
	check(wire.spent and knife.uses_spent==1,"cut once by touch")
	p.inventory.remove_at(1)
	wire=wires[2]
	place(wire,-14)
	await physics_frame
	var magic=p.make_magic_knife(3)
	p.magic_knives.append(magic)
	check(p.inventory.receive(magic,2,p.held_height(2),p.held_height(2)),"hold magic knife")
	check(lines.inspect_at(lines.get_global_transform_with_canvas()*wire.strip.get_center()),"inspect other wire")
	lines.cut()
	check(wire.spent and magic.uses_spent==1,"magic knife spent")
	for side in 2:
		var end_wire=wires[3+side]
		place(end_wire,-12)
		var goal:Vector2=end_wire.strip.position if side==0 else end_wire.strip.end
		p.global_position+=goal-end_wire.strip.get_center()
		lines.previous=p.global_position
		stage.perception.show_line(end_wire)
		card._sync_line()
		check(card.unfasten.visible,"release at end "+str(side))
		lines.unfasten()
		check(end_wire.spent and magic.uses_spent==1,"release preserves blade")
	var sensor=beams[1]
	place(sensor,-14)
	await physics_frame
	stage.perception.on_spell_cast(p.PERCEPTION,p.Spell.Result.SUCCESS,p.Spell.Method.HANDS)
	check(sensor.scanned,"perception")
	var bolt=Bolt.new()
	stage.add_child(bolt)
	bolt.direction=p.marker.global_position.direction_to(sensor.strip.position)
	bolt.launch(p,stage.get_node("Sight"),sensor.strip.position)
	check(sensor.spent,"bolt destroys endpoint")
	rules=lines.encounter.alert
	for level in [0,40,70,100]:
		clear_gear()
		if level==100:p.body.primary_family=State.Alert.Binding.Family.ROPE
		rules.value=level
		wire=wires[3]
		wire.spent=false
		wire.crossed=false
		cross_line(wire)
		check(wire.spent and p.posture!=0,"trip and fall")
		check(p.body._worn.size()==maxi(1,rules.tier) and p.body.is_worn(&"ankle"),"leg gear count")
		if level>=70:check(p.body.binding_at(&"ankle").has_lock,"high alert lock")
	check_terms()
	unload_current_scene()
	await process_frame
	OS.delay_msec(200)
	await process_frame
	print("LINES ",checks," checks ",failures," failures")
	quit(int(failures>0))

func check_terms() -> void:
	var plates=stage.traps
	var key=plates.plates.keys()[0]
	var center=Vector2(key)*plates.GRID
	var wire=wires[3]
	var contact=wire.strip.get_center()
	# Old saves still dispatch every nearby guard.
	Terms.install({"plate_range":3,"tamper":1,"signal":1,"rearm":1},{},true)
	check(not plates.decoy_trigger(center+Vector2(13.6,0)),"outside wider plate")
	plates.contact_rng.seed=130
	var unit=lines.encounter.units[0]
	var nearby=lines.encounter.units[1]
	unit.mode=unit.Mode.PATROL
	unit.global_position=center+Vector2(40,0)
	nearby.mode=nearby.Mode.PATROL
	nearby.global_position=center
	var same_zone=lines.encounter.support_zone(unit.global_position)==lines.encounter.support_zone(center)
	check(plates.decoy_trigger(center+Vector2(13.5,0)) and not plates.spent.has(key),"protected plate")
	check(nearby.mode==nearby.Mode.INVESTIGATE and nearby.sound_origin==center,"same-zone trap dispatch")
	if same_zone or unit.elite or unit.iron: check(unit.mode==unit.Mode.INVESTIGATE and unit.sound_origin==center,"trap dispatch")
	else: check(unit.mode==unit.Mode.PATROL,"no radio dispatch across patrol zones")
	lines._trigger(wire,contact,true)
	check(not wire.spent and wire.cooldown==0,"protected wire")
	var beam=beams[0]
	beam.cooldown=0.0
	lines._trigger(beam,beam.strip.get_center(),true)
	check(beam.cooldown==0,"protected beam")
	Terms.install({"junction":2,"tamper":1})
	var orders=lines.encounter.orders
	nearby.mode=nearby.Mode.PATROL
	plates.after_trigger(center,true,plates.Kind.ALARM)
	lines._trigger(beam,beam.strip.get_center(),true)
	check(orders.runs.is_empty(),"no second dispatch for alarm traps or infrared")
	nearby.mode=nearby.Mode.PATROL
	lines._trigger(wire,contact,true)
	check(orders.runs.size()==1 and orders.runs.values()[0].left==40.0,"tripwire dispatches one patrol to a junction")
	Terms.install({"junction":1})
	plates.after_trigger(contact,true,plates.Kind.BIND)
	check(orders.runs.size()==1 and orders.runs.values()[0].left==20.0,"quiet trap updates existing junction patrol")
	Terms.install({"rearm":1})
	check(not plates.decoy_trigger(center+Vector2(9.1,0)),"normal plate range")
	check(plates.decoy_trigger(center) and plates.spent.has(key),"timer starts")
	plates._advance_rearm(119)
	check(plates.rearm[key]==1,"before reset")
	p.global_position=center
	plates._advance_rearm(1)
	check(plates.spent.has(key),"occupied plate")
	p.global_position=center+Vector2(20,0)
	plates._advance_rearm(.01)
	check(not plates.spent.has(key) and not plates.rearm.has(key),"clear plate")
	lines._trigger(wire,contact,true)
	check(wire.spent and wire.cooldown==120 and lines.valid_snapshot(lines.snapshot(),stage.openables.size()),"wire timer save")
	check(lines.overlaps(contact),"reserve temporary wire footprint")
	place(wire,0)
	lines._physics_process(120)
	check(not wire.spent and wire.crossed,"wire waits for exit")
	Terms.install({"chain":3,"tamper":1})
	var reports: Array=[]
	var record:=func(message,channel):
		if message.begins_with("替身触发了"): reports.append(message)
	p.action_reported.connect(record)
	plates.contact_rng.seed=172
	var chains:=0
	for i in 100:
		reports.clear()
		plates.decoy_trigger(center)
		check(reports.size() in [1,2],"non-recursive chain")
		if reports.size()==2:
			check(reports[0]!=reports[1],"distinct secondary effect")
			chains+=1
	check(chains>30 and chains<90,"chain and non-chain cases")
	p.action_reported.disconnect(record)
	Terms.install()
