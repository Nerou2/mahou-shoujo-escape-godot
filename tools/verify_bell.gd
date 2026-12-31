extends "res://tools/verify_touch.gd"

const Alert := preload("res://factory/alert_rules.gd")
const Kind := State.Binding.Kind
const Actor := preload("res://player/player.gd")
const Cue := Actor.NoiseCue
const Left := Actor.Inventory.Slot.LEFT_HAND

func check_collars(p, panel, cues: Array) -> void:
	const Neck := &"neck"
	const Effect := preload("res://player/status_effect.gd").Id
	var b = p.body
	b.remove_binding(&"nipples")
	p.stamina = 5
	p.recover_stamina(0.1)
	var normal: float = p.stamina - 5
	b.equip_binding(&"mouth", Kind.BALL_GAG, true)
	for kind in [Kind.COLLAR, Kind.SHOCK_COLLAR, Kind.BELL_COLLAR]:
		for grade in [2,3,4]:
			b.equip_binding(Neck,kind,false,false,grade==3,grade==4)
			var neck = b.binding_at(Neck)
			check(neck.kind==kind and neck.level==grade, "collar grade and swap")
			check(panel.collar.visible and (panel.collar.texture==panel.BellCollar)==(kind==Kind.BELL_COLLAR), "collar portrait")
			for row in [[100,1.25],[76,1.25],[75,1.1],[51,1.1],[50,1.0],[25,1.0]]:
				b.set_sample_fit(Neck,row[0])
				p.stamina = 5
				check(is_equal_approx(p.spend_stamina(1),row[1]), "collar cost at " + str(row[0]))
				check(b.active_effects.has(Effect.NECK_PRESSURE)==(row[0]>50) and b.active_effects.has(Effect.BREATHLESS),"stack and clear")
				var paid: float = p.stamina
				p.recover_stamina(0.1)
				check(is_equal_approx(p.stamina-paid,normal*0.6),"independent gag recovery")
			b.set_sample_fit(Neck,100)
			cues.clear()
			p.bells.ring(0)
			var expected := [Cue.BELL_MEDIUM if grade==4 else Cue.BELL_SMALL] if kind==Kind.BELL_COLLAR else []
			check(cues==expected,"collar sound by grade")
			if kind==Kind.BELL_COLLAR: check(panel.bell_speed!=0,"collar swing")
	b.remove_binding(&"mouth")
	b.add_lock(Neck)
	p.bells.toggle(Left)
	var saved := State._actor(p)
	check(State.Slots._valid_bindings(saved,saved.wear) and not State.Slots._valid_bindings({}, {&"wrist":saved.wear[Neck]}),"bell collar save slot")
	b.remove_binding(Neck)
	check(p.bells.hand==-1 and not b.active_effects.has(Effect.NECK_PRESSURE),"removed collar")
	State._restore_actor(p,saved)
	p.bells.restore(saved.get("bell_hand",-1))
	check(b.binding_at(Neck).level==4 and b.binding_at(Neck).has_lock and p.bells.hand==Left and not p.bells.ring(0),"restore collar")
	p.bells.release()
	b.equip_binding(&"nipples",Kind.BELL_RING)
	cues.clear()
	p.bells.ring(0)
	check(cues==[Cue.BELL_MEDIUM] and panel.rings.texture==panel.BellArt and panel.collar.texture==panel.BellCollar,"single loudest bell event")
	b.remove_binding(&"nipples")
	b.remove_binding(Neck)

func check_pool() -> void:
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 318
	for alert in [0,39,40,69,70,89,90,100]:
		rules.value = alert
		var bells := 0
		var shocks := 0
		var enchanted := 0
		for i in 24:
			var body := Alert.Body.new()
			root.add_child(body)
			var shot := (2 + i % 3) if i%2==1 else 0
			for attempt in 60:
				var slot := rules.add_random(body,rng,false,i%2==0,shot)
				if slot == &"neck" or slot == &"": break
			var neck := body.binding_at(&"neck")
			if not neck:
				check(false, "random collar not reached")
				body.free()
				continue
			check(neck.level==(shot if shot else maxi(2,rules.tier+1)), "collar alert grade")
			check(neck.has_lock == (i%2==0 or alert>=70), "collar lock by source")
			if neck.charm: enchanted += 1
			if neck.kind==Kind.BELL_COLLAR: bells+=1
			if neck.kind==Kind.SHOCK_COLLAR: shocks+=1
			body.free()
		check(enchanted>0,"random source rolls charms")
		check(bells==0 if alert<40 or alert>=90 else bells>0 and bells<24,"bell collar threshold "+str(alert))
		check(shocks==24 if alert>=90 else (shocks==0 if alert<40 else shocks>0 and shocks<24),"shock collar threshold "+str(alert))

func check_charms(p, cues: Array) -> void:
	const C := State.Binding.Charm
	const N := &"neck"
	var rng := RandomNumberGenerator.new()
	rng.seed = 651
	var b := Alert.Body.new()
	root.add_child(b)
	for grade in [2,3,4]:
		var seen := {}
		var count := 0
		for i in 500:
			b.equip_binding(N,[Kind.COLLAR,Kind.BELL_COLLAR,Kind.SHOCK_COLLAR][i%3],false,false,grade==3,grade==4,0.5,-1,false,false,rng)
			var roll = b.binding_at(N).charm
			if roll: count += 1
			seen[roll] = true
		check(seen.size()==(5 if grade==2 else 10) and (grade!=2 or seen.keys().max()==C.GUARD),"collar pool")
		check(absf(count/500.0-[0.25,0.5,0.8][grade-2])<0.08,"collar chance")
	b.free()
	b = p.body
	b.equip_binding(N,Kind.COLLAR,false,false,false,true,0.5)
	var neck = b.binding_at(N)
	neck.charm = C.TIGHTEN
	p._advance_collar(59.0)
	var row := State._binding_state(neck,{})
	check(State.Slots._valid_bindings({}, {N:row}) and State._binding(row).charm_elapsed==59 and State._binding(row).charm==C.TIGHTEN,"charm save")
	row.charm = 10
	check(not State.Slots._valid_bindings({}, {N:row}),"invalid charm")
	check(neck.durability==54,"tighten early")
	p._advance_collar(1.0)
	check(neck.durability==59 and b.stamina_cost_factor>1,"tighten threshold")
	p._advance_collar(600.0)
	check(neck.durability==81,"fitted cap")
	neck.set_fit(0.5)
	neck.charm = C.SENSE
	b.equip_binding(&"eyes",Kind.BLINDFOLD,false,false,false,false,1.0)
	check(b.take_off(&"eyes") and neck.durability==59,"sense removal")
	neck.charm = C.GUARD
	var before: float = neck.max_durability
	neck.apply_tool(State.Binding.Method.CUT,0.1)
	check(is_equal_approx(before-neck.max_durability,108.0*(6-neck.difficulty)*0.085),"guard cut")
	var ping := []
	p.collar_ping.connect(func(at): ping.append(at))
	neck.charm = C.TRACK
	p._advance_collar(60.0)
	check(ping==[p.global_position],"single ping")
	cues.clear()
	neck.charm = C.MOTION
	p.posture = Actor.Posture.STANDING
	p._monitor_run(1,false,0.1)
	check(cues.is_empty(),"quiet walk")
	p._monitor_run(1,true,0.1)
	check(cues==[Cue.MONITOR],"monitored sprint")
	neck.charm = C.COST
	check(p.spell_cost(Actor.UNLOCK)==roundi(p.build.spell_cost(Actor.UNLOCK)*1.1),"spell cost")
	p.stamina = 1
	p.recover_stamina(0.1)
	var gain: float = p.stamina-1
	neck.charm = C.BREATH
	p.stamina = 1
	p.recover_stamina(0.1)
	check(is_equal_approx(p.stamina-1,gain*0.9),"breathing")
	neck.charm = C.MANA
	p.magic_proficiency = 5
	p.mana = 0
	p.mana_stored = 0
	p.mana_clock = 0
	p._refill_mana(5)
	check(is_equal_approx(p.mana,1.5*0.85*p.mana_gain_factor()),"mana suppression")
	neck.charm = C.ALARM
	cues.clear()
	check(b.take_off(N) and cues==[Cue.BELL_MEDIUM] and b.collar_charm==C.NONE,"alarm and cleanup")

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	change_scene_to_file(preload("res://factory/save_slots.gd").DEBUG_MAP)
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	var bar = hud.get_node("InventoryBar")
	var panel = hud.console.portrait
	var p = current_scene.player
	var b = p.body
	var inv = p.inventory
	var rules := Alert.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 719
	for alert in [20,40,70]:
		rules.value = alert
		var count := 0
		for i in 24:
			check(rules._equip_ring(b,rng) == &"nipples","ring equip")
			var ring = b.bell_ring()
			if ring:
				count += 1
				check(ring.level == rules.tier + 1,"bell level")
				check(is_equal_approx(b.active_gear[ring].base_pleasure,0.3 if alert == 40 else 0.5),"pull")
			b.remove_binding(&"nipples")
		check(count == 0 if alert == 20 else count > 0 and count < 24,"random pool")
	var cues := []
	p.noise_made.connect(func(cue,_pos): cues.append(cue))
	p.bells.walk(50.0,false,1.0)
	check(cues.is_empty(),"unequipped")
	b.equip_binding(&"nipples",Kind.BELL_RING)
	await process_frame
	check(panel.rings.texture == panel.BellArt,"portrait")
	var family = b.primary_family
	b.primary_family = State.Binding.Family.LEATHER
	b.equip_binding(&"nipples_outer",Kind.BELT,false,false,false,true)
	check(panel.bell_mount.current == panel.ChestLayers.get_frame_texture(&"tension_rings", panel.RingFrame.BELT) and panel.ring_material.get_shader_parameter("pendant_only"),"belt cutout with swinging bells")
	b.remove_binding(&"nipples_outer")
	b.primary_family = family
	check(not panel.bell_mount.current and not panel.ring_material.get_shader_parameter("pendant_only"),"restore standalone bells after belt removal")
	p.bells.walk(50.0,false,1.0)
	check(cues == [Cue.BELL_SMALL,Cue.BELL_SMALL,Cue.BELL_SMALL],"three steps")
	check(panel.bell_speed != 0,"swing")
	cues.clear()
	p.action_reported.emit("",&"hop")
	p.techniques.strike.emit(Actor.Techniques.Move.KICK,Vector2.RIGHT,1.0,1,1)
	b.struggle_tension.emit(b.bell_ring(),false)
	b.struggle_tension.emit(b.bell_ring(),true)
	b.slip_motion.emit()
	check(cues == [Cue.BELL_SMALL,Cue.BELL_LARGE,Cue.BELL_MEDIUM,Cue.BELL_SMALL],"no cooldown")
	inv.select(Left)
	bar.caption.pressed.emit()
	check(p.bells.hand == Left and not inv.has_room(Left),"hold")
	check(not p.bells.ring(2),"silent")
	var data = State._actor(p)
	p.bells.release()
	p.bells.restore(data.get("bell_hand",-1))
	check(p.bells.hand == Left,"restore")
	check(inv.hold_handle(Left) and p.bells.hand == -1,"release for handle")
	inv.release_handle()
	p.bells.toggle(Left)
	b.remove_binding(&"nipples")
	check(p.bells.hand == -1,"release on removal")
	b.equip_binding(&"nipples",Kind.BELL_RING,false,false,false,true,1.2,3)
	cues.clear()
	for i in 3: p.bells.ring(i)
	check(cues == [Cue.BELL_MEDIUM,Cue.BELL_LARGE,Cue.BELL_LARGE],"level four")
	check_collars(p,panel,cues)
	check_pool()
	check_charms(p,cues)
	# Let overlapping one-shot effects complete while their players still exist.
	await create_timer(2.0).timeout
	unload_current_scene()
	await process_frame
	print("BELL ",checks," checks ",errors," errors")
	quit(int(errors > 0))

