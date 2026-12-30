extends "res://tools/verify_pickups.gd"

const Slots := preload("res://factory/save_slots.gd")
const Loot := preload("res://factory_loot.gd")
const Motor := State.Binding.Motor

func roll_seed(value: int) -> int:
	var rng:=RandomNumberGenerator.new()
	for i in 5000:
		rng.seed=i
		if rng.randi_range(0,99)==value: return i
	return -1

func use_key() -> void:
	press(KEY_U)
	press(KEY_U,false)

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage=current_scene
	var actor=stage.player
	var bag=actor.inventory
	var common:Loot.Remote
	var rare:Loot.Remote
	for box in stage.containers:
		for item in box.loot.duplicate():
			if not item is Loot.Remote: continue
			if item.rarity==Loot.Item.Rarity.RARE: rare=item
			elif not common: common=item
			else: continue
			stage.finish_box_pickup(box,item)
	check(common.display_name==rare.display_name and common.inspection_note==rare.inspection_note and common.icon==rare.icon,"same appearance")
	var left=bag.Slot.LEFT_HAND
	var right=bag.Slot.RIGHT_HAND
	check(bag.receive(common,left,1) and bag.receive(rare,right,1),"held remotes")
	bag.select(left)
	var button:Button=stage.get_node("Overlay/Location/InventoryBar").remote_button
	var initial=stage.drop_rng.state
	use_key()
	check(stage.drop_rng.state==initial and common.ready_at==0,"no active motors")
	actor.body.equip_binding(&"neck",State.Binding.Kind.SHOCK_COLLAR)
	var collar = actor.shock_collar()
	collar.charge = 0.0
	use_key()
	check(stage.drop_rng.state==initial and common.ready_at==0,"empty collar spends no roll or cooldown")
	collar.charge = 135.0
	collar.activity = 1.25
	collar.switch_mode(Motor.Mode.LOW)
	var slot=actor.body.equip_egg(&"anus_inner")
	var other=actor.body.equip_egg(&"vagina_inner")
	var a=actor.body.binding_at(slot).motor
	var b=actor.body.binding_at(other).motor
	a.switch_mode(Motor.Mode.LOW)
	b.switch_mode(Motor.Mode.MEDIUM)
	stage.drop_rng.seed=roll_seed(10)
	var rng:=RandomNumberGenerator.new()
	rng.state=stage.drop_rng.state
	rng.randi_range(0,99)
	use_key()
	check(a.tier==1 and b.tier==2 and stage.drop_rng.state==rng.state,"one roll for all motors at 10")
	check(collar.strength==2 and collar.charge==135.0 and collar.activity==1.25,"same roll raises collar without a discharge")
	check(button.disabled and common.cooldown_left(stage.run_seconds)==60 and rare.ready_at==0,"independent cooldown")
	stage.run_seconds+=59.99
	use_key()
	check(a.tier==1 and stage.drop_rng.state==rng.state,"cooldown rejects early use")
	stage.run_seconds=common.ready_at
	stage.drop_rng.seed=roll_seed(10)
	b.elapsed=1234.0
	use_key()
	check(a.tier==2 and b.tier==2 and b.elapsed==1234.0 and common.uses_spent==0,"reuse and high cap")
	bag.select(right)
	await refresh()
	initial=stage.drop_rng.state
	check(button.is_visible_in_tree() and not button.disabled and button.icon != null and button.accessibility_name.contains("稀有") and button.text == "U","visible use action with rarity on demand")
	var click:=InputEventMouseButton.new()
	click.position=button.get_global_transform_with_canvas()*(button.size/2)
	click.button_index=MOUSE_BUTTON_LEFT
	for down in [true,false]:
		click.pressed=down
		root.push_input(click,true)
	check(a.switched_off and b.switched_off and not a.running and a.clip==-1 and stage.drop_rng.state==initial,"button shutdown without roll")
	check(collar.switched_off and collar.strength==3,"rare remote stops collar and motors together")
	var charge=a.charge
	a.advance(300.0,Callable(),Callable())
	check(charge==a.charge and not a.running,"no further drain or pulses")
	var data:=State.capture(stage)
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"save load")
	await scene_changed
	await physics_frame
	stage=current_scene
	actor=stage.player
	bag=actor.inventory
	common=bag.item_at(left)
	rare=bag.item_at(right)
	check(common.cooldown_left(stage.run_seconds)==60 and rare.cooldown_left(stage.run_seconds)==60 and rare.rarity==3,"persist timers and rarity")
	check(actor.body.binding_at(slot).motor.switched_off and actor.body.binding_at(other).motor.switched_off,"persist shutdown")
	collar = actor.shock_collar()
	check(collar.switched_off and collar.activity==1.25 and collar.charge==135.0,"collar restored alongside motors")
	a=actor.body.binding_at(slot).motor
	b=actor.body.binding_at(other).motor
	bag.select(right)
	stage.run_seconds=rare.ready_at-0.01
	use_key()
	check(a.switched_off and b.switched_off, "cannot restart during cooldown")
	stage.run_seconds=rare.ready_at
	initial=stage.drop_rng.state
	use_key()
	check(a.running and b.running and a.tier==2 and b.tier==2 and a.charge==charge, "rare remote restarts at previous tier after load")
	check(not collar.switched_off and collar.strength==3,"rare remote restarts collar at saved strength")
	check(stage.drop_rng.state==initial and rare.cooldown_left(stage.run_seconds)==60, "restart consumes cooldown without a roll")
	actor._advance_vibration(0.05)
	check(a.clip>=0 and a.charge<charge,"restart resumes playback and battery drain")
	await create_timer(actor.VIBRATION_PAUSE_SECONDS+0.05).timeout
	bag.select(left)
	stage.drop_rng.seed=roll_seed(9)
	use_key()
	check(a.switched_off and b.switched_off, "common shutdown after restart")
	check(collar.switched_off,"10 percent shutdown includes collar")
	actor.body.remove_binding(&"neck")
	var third=actor.body.equip_egg(&"anus_inner")
	var c=actor.body.binding_at(third).motor
	bag.move_pocket_item(right,bag.Slot.size(),1)
	var ground=stage.GroundPickup.new()
	stage.get_node("GroundItems").add_child(ground)
	ground.global_position=actor.global_position
	ground.item=bag.remove_at(left)
	ground._support_height=actor.support_height_at
	ground._settle()
	stage._register_ground(ground)
	check(stage._remote_target()==common,"standing foot contact")
	ground.global_position=actor.marker.to_global(Vector2(0,10))
	check(stage._remote_target()==null,"standing misses a low item outside foot area")
	actor.apply_fitted_posture(actor.Posture.CROUCHING,actor.global_position)
	check(stage._remote_target()==common,"crouching hand contact")
	actor.being_escorted=true
	check(stage._remote_target()==null,"a busy action blocks the remote")
	actor.being_escorted=false
	check(stage._remote_target()==common,"the remote works again once the action ends")
	ground.global_position=actor.global_position
	actor.apply_fitted_posture(actor.Posture.SUPINE,actor.global_position)
	check(actor.reaches_item(bag.Slot.MOUTH,common,ground.global_position,true) and stage._remote_target()==common,"supine mouth contact")
	ground.item.height=Loot.Item.Height.HIGH
	check(stage._remote_target()==null,"wrong contact height")
	ground.item.height=Loot.Item.Height.LOW
	use_key()
	check(not c.switched_off and c.tier==0,"ground cooldown")
	stage.run_seconds=common.ready_at
	c.switch_mode(Motor.Mode.RANDOM)
	var prior_tier=c.tier
	stage.drop_rng.seed=roll_seed(9)
	ground.global_position+=Vector2(100,0)
	use_key()
	check(stage._remote_target()==null and not c.switched_off,"ground distance")
	ground.global_position=actor.global_position
	use_key()
	check(c.switched_off and ground.item==common and not ground.is_queued_for_deletion(),"ground shutdown at 9 without pickup")
	check(a.switched_off and b.switched_off, "mixed shutdown keeps other devices off")
	stage.run_seconds=common.ready_at
	stage.drop_rng.seed=roll_seed(9)
	initial=stage.drop_rng.state
	b.charge=0.0
	use_key()
	check(a.running and c.running and not b.running and b.switched_off,"ground remote restarts only charged devices")
	check(c.mode==Motor.Mode.RANDOM and c.tier==prior_tier,"restart preserves random mode and tier")
	check(stage.drop_rng.state==initial and common.cooldown_left(stage.run_seconds)==60,"common restart skips shutdown roll")
	stage.run_seconds=common.ready_at
	a.charge=0.0
	c.charge=0.0
	use_key()
	check(stage.drop_rng.state==initial and common.cooldown_left(stage.run_seconds)==0,"empty batteries do not consume cooldown or RNG")
	actor.recharge_motors()
	stage.drop_rng.seed=roll_seed(9)
	use_key()
	stage.reset_after_custody()
	var counts:=[0,0,0]
	if bag.pockets[0]==rare: counts[2]+=1
	for box in stage.containers:
		for item in box.loot:
			if item is Loot.Remote: counts[item.rarity-1]+=1
	check(counts==[3,0,1] and common.cooldown_left(stage.run_seconds)==60,"custody stock and cooldown")
	unload_current_scene()
	await create_timer(0.5).timeout
	print("REMOTE ",checks," checks ",errors," errors")
	quit(int(errors>0))
