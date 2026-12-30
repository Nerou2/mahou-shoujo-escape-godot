extends "res://tools/verify_uncommon.gd"

const Binding := State.Binding

func rare_stage(rank: int):
	var stage = load(Slots.DEBUG_MAP).instantiate()
	var build = stage.get_node("Player").build
	build.skills.clear()
	build.points = Vector3i(2,5,0)
	# Firearms replace Wave Punch and are exercised separately in verify_firearms.
	for id in Skills.RARE:
		if id != &"firearms": build.skills[id] = rank
	build.skills[&"wave"] = 1
	build.extra_slots = Skills.cost(build.skills) - Skills.BASE_SLOTS
	seed(34651)
	root.add_child(stage)
	current_scene = stage
	return stage

func verify_magic(p, rank: int) -> void:
	var factor := 1.0-0.1*rank
	p.start_control_cooldown()
	check(is_equal_approx(p.control_left(),p.CONTROL_COOLDOWN*factor),"control cooldown")
	check(is_equal_approx(p.techniques.kick_interval(),1.8*factor),"kick cooldown")
	p.techniques.ranged=true
	p.techniques.punch_held=true
	p.techniques.advance(0.01,true)
	p.techniques.cancel_input()
	check(is_equal_approx(p.techniques.wave_left,1.5*factor),"wave cooldown")
	var spell := Spell.new()
	spell.conditions=Spell.Method.HANDS
	for mirrored in [false,true]:
		if mirrored: p.build.skills[&"ecstasy"] = rank
		else: p.build.skills.erase(&"ecstasy")
		p.pleasure.value=37.5 if mirrored else 62.5
		check(is_equal_approx(p.cast_chance(spell,Spell.Method.HANDS),0.75),"strict 75 percent boundary")
		p.pleasure.value=37.6 if mirrored else 62.4
		check((p.cast_chance(spell,Spell.Method.HANDS)==1.0)==(rank>=2),"lucky cast")
	p.pleasure.value=0
	var body=p.body
	body.equip_binding(&"fingers")
	check(body.is_worn(&"fingers") and (spell.best_method(body)==Spell.Method.HANDS)==(rank>=3),"toe substitution")
	body.equip_binding(&"toes")
	check(spell.best_method(body)==Spell.Method.NONE,"both blocked")
	check(body.active_gear.has(body.binding_at(&"toes")),"sensitive toe equipment")
	body.remove_binding(&"fingers")
	check(spell.best_method(body)==Spell.Method.HANDS,"hands alone")
	body.remove_binding(&"toes")
	body.equip_binding(&"nipples",Binding.Kind.VIBRATION_RING)
	var motor: Binding.Motor = body.motor
	check(motor.special_only, "luck enables the special pool")
	motor.rng.seed = 715 + rank
	for tier in 3:
		motor.switch_mode(tier)
		var seen := {}
		for i in 100:
			seen[motor._pick_clip() - tier * Binding.Motor.clips_per_tier()] = true
		check(seen.size() == 6 and seen.keys().min() == 10 and seen.keys().max() == 15, "luck draws only all six melodies in tier " + str(tier))
	body.remove_binding(&"nipples")

func verify_reach(p, rank: int) -> void:
	var body=p.body
	var bag=p.inventory
	var feet=bag.Slot.FEET
	var limit:float=p.stamina_limit
	check(body.has_sensitivity(&"toes") and body.sensitivity(&"toes")==[0,1,2,5][rank],"toe sensitivity")
	body.equip_binding(&"wrist",-1,false,false,false,false,1.0)
	var wrist=body.binding_at(&"wrist")
	check(is_equal_approx(wrist.slip_progress(),[0.0,0.025,0.05,0.1][rank]),"slip head start")
	check(p.stamina_limit==limit+rank*2,"one restraint")
	body.equip_binding(&"thigh_root")
	check(p.stamina_limit==limit+rank*4,"two restraints")
	var tool=Loot.tool(4)
	check(bag.receive(tool,feet,1),"put knife in foot slot")
	check(not p.escape.tool_at(&"wrist",feet) and not p.escape.toe_assists(&"wrist"),"standing out of reach")
	p.apply_fitted_posture(p.Posture.SITTING,p.position)
	check(not p.escape.tool_at(&"thigh_root",feet),"hands only")
	check(p.escape.tool_sources(&"wrist").get(feet)==tool,"foot tool visible")
	check(p.escape.toe_assists(&"wrist")== (rank>=2),"toe assist rank")
	check(p.dexterity_at(&"wrist")==10 and p.personal_strength_at(&"wrist")==4,"double only once")
	check(p.escape.start(&"wrist",tool.use_method,feet),"start foot tool")
	p.apply_fitted_posture(p.Posture.STANDING,p.position)
	p.escape.advance(10.0)
	check(tool.uses_spent==0 and not p.escape.target,"lost contact cancels without wear")
	p.apply_fitted_posture(p.Posture.SITTING,p.position)
	check(p.escape.start(&"wrist",tool.use_method,feet),"use foot tool")
	p.escape.advance(10.0)
	check(tool.uses_spent==1,"consume foot tool once")
	bag.remove_at(feet)
	p.apply_fitted_posture(p.Posture.SUPINE,p.position)
	check(p.escape.toes_reach(&"wrist"),"supine dexterity 5")
	p.dexterity=4
	check(not p.escape.toes_reach(&"wrist"),"supine dexterity 4")
	p.dexterity=5
	body.equip_binding(&"toes")
	check(not p.escape.toes_reach(&"wrist"),"blocked toes")
	body.remove_binding(&"toes")
	body.remove_binding(&"thigh_root")
	var tape=Binding.TAPE_OUTER
	body.equip_binding(tape)
	body.equip_binding(&"sole")
	var shears = Loot.tool(1)
	check(bag.receive(shears, feet, 1, 1) and p.escape.tool_sources(tape).get(feet) == shears, "each toe rank can cut exposed hand tape with the sole bound")
	bag.remove_at(feet)
	check(p.escape.toe_assists(tape) == (rank >= 2), "bound sole permits assistance from rank two")
	check(p.dexterity_at(tape) == (10 if rank >= 2 else 5) and p.personal_strength_at(tape) == (4 if rank >= 2 else 2), "bound sole preserves toe multiplier")
	body.equip_binding(&"toes")
	check(body.is_worn(tape) and p.escape.hand_reaches(tape) and not p.escape.hand_assists(tape),"tape permits contact but no hand assist")
	check(p.dexterity_at(tape) == 5 and p.personal_strength_at(tape) == 2, "binding toes removes both bonuses")
	body.remove_binding(&"toes")
	check(p.escape.toe_assists(tape) == (rank >= 2), "freeing only toes restores assistance")
	body.remove_binding(&"sole")
	check(p.dexterity_at(tape)==(10 if rank>=2 else 5) and p.personal_strength_at(tape)==(4 if rank>=2 else 2),"independent toe assist")
	body.remove_binding(tape)
	p.apply_fitted_posture(p.Posture.STANDING,p.position)

func verify_custody(stage, rank: int) -> void:
	var bag=stage.player.inventory
	bag.confiscate()
	check(bag.custody_protection(rank,stage.drop_rng).is_empty(),"no empty slots protected")
	var items: Array = []
	for slot in bag.Slot.values():
		var tape=Loot.recording(Skills.RARE[slot],3)
		var second=Loot.recording(Skills.RARE[slot],3)
		stage._initial_stock[stage.containers[0]].append_array([tape,second])
		bag._merge_stack(tape,second)
		check(bag.receive(tape,slot,1),"stack in enabled slot %d"%slot)
		items.append(tape)
	stage.reset_after_custody()
	var kept:=0
	for slot in bag.Slot.values():
		var item=bag.item_at(slot)
		if not item: continue
		kept+=1
		check(item==items[slot] and item.quantity==2,"retained full stack")
		for box in stage.containers:
			check(not box.loot.has(item) and not item.stack_members.any(func(member):return box.loot.has(member)),"no duplicate")
	check(kept==(4 if rank==3 else rank),"retained slots")
	stage._seize(false)
	for slot in bag.Slot.values(): check(not bag.item_at(slot),"patrol confiscation")

func run() -> void:
	var prefix := "user://rare_%d_" % OS.get_process_id()
	Progress.storage_path=prefix+"progress.cfg"
	Build.storage_path=prefix+"talents.cfg"
	for rank in [1,2,3]:
		var stage=rare_stage(rank)
		await physics_frame
		var p=stage.player
		verify_magic(p,rank)
		verify_reach(p,rank)
		var progress:float=p.body.binding_at(&"wrist").slip_progress()
		var data=State.capture(stage)
		check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"load rare skills")
		await scene_changed
		await physics_frame
		stage=current_scene
		p=stage.player
		check(not has_meta(&"load_error") and p.body.toe_rank==rank and is_equal_approx(progress,p.body.binding_at(&"wrist").slip_progress()),"no second slip bonus on load")
		p.body.remove_binding(&"wrist")
		verify_custody(stage,rank)
		await unload_fixture()
	print("RARE ",checks," checks ",errors," errors")
	quit(int(errors>0))
