extends "res://tools/touch_input.gd"

const Slots := preload("res://factory/save_slots.gd")
var checks := 0
var errors := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, reason: String):
	checks += 1
	if not ok:
		errors += 1
		push_error(reason)

func turning(p):
	var start: Vector2 = p.global_position
	p.marker.global_rotation = 0.0
	p.posture_just_changed = false
	Input.action_press("move_east")
	p._update_motion(.05)
	check(is_equal_approx(rad_to_deg(p.marker.global_rotation),16.5), "standing turn at 330 degrees per second")
	Input.action_release("move_east")
	p.global_position = start

func walking(p):
	var b = p.body
	b.primary_family = b.Binding.Family.LEATHER
	var origin: Vector2 = p.global_position
	p.strength = 5
	p.marker.global_rotation = 0.0
	p.posture_just_changed = false
	Input.action_press("move_north")
	var count := 0
	for slot in [&"", &"vagina_outer", &"eyes", &"neck", &"mouth", &"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm", &"wrist", &"palm", &"fingers"]:
		if slot != &"": b.equip_binding(slot)
		check(b.worn_restraints == count, "piece count %d at %s got %d" % [count, slot, b.worn_restraints])
		p.global_position = origin
		p.stamina = 45.0
		p._update_motion(0.1)
		check(p.global_position.distance_to(origin) > 0.1, "walking %d" % count)
		check(is_equal_approx(p.stamina, 45.0 + 0.35 * maxf(0,1 - 0.1*count)), "walking recovery %d got %f" % [count,p.stamina])
		count += 1
	Input.action_release("move_north")
	p.stamina = 45.0
	p._update_motion(0.1)
	check(is_equal_approx(p.stamina,45.35), "stationary recovery")
	for slot in b._worn.keys(): b.remove_binding(slot)
	check(b.worn_restraints == 0,"removed gear")
	Input.action_press("move_north")
	Input.action_press("sprint")
	p._update_motion(0.1)
	check(p.stamina < 45.35,"sprinting costs stamina")
	Input.action_release("move_north")
	Input.action_release("sprint")

func blindfold_casting(p):
	p.magic_proficiency = 5
	p.strength = 5
	p.pleasure.value = 0.0
	var calm = p.Talents.CALM
	var bar = current_scene.perception.magic_hud
	var standard: float = p.action_time_factor()
	var charge: float = p.cast_seconds(p.BOLT)
	check(is_equal_approx(charge, 0.5), "bolt: higher price keeps original charge timing")
	check(is_equal_approx(p.cast_seconds(calm),3.0),"calm: three-second base chant")
	p.mana = 100
	check(p.cast_spell(calm) == p.Spell.Result.STARTED and p.mana == 70,"calm: pay thirty on start")
	p._advance_cast(1.5)
	check(is_equal_approx(p.cast_progress,0.5),"calm: halfway before blindfold")
	p.body.equip_binding(&"eyes",p.body.Binding.Kind.BLINDFOLD)
	check(p.body.trait_of("blinded") > 0 and p.action_time_factor() > standard,"blindfold: physical actions still slower")
	check(is_equal_approx(p.cast_seconds(p.BOLT),charge),"blindfold: standard bolt charge unaffected")
	check(is_equal_approx(bar.spell_readout(calm).windup,3.0),"blindfold: HUD shows unchanged windup")
	p._advance_cast(1.49)
	check(p.casting == calm and not p.pleasure.calm_left,"calm: still chanting before three seconds")
	p._advance_cast(0.01)
	check(not p.casting and p.pleasure.calm_left == 20.0,"blindfold: no mid-chant delay")
	p.body.remove_binding(&"eyes")
	p.advance_condition(20.0,true)
	check(is_equal_approx(p.cooldown_left(calm),25.0),"calm: cooldown starts at exact expiry")
	p._advance_cooldowns(25.0)

func spells(p):
	p.magic_proficiency = 10
	p.mana = 7.49
	check(p.cast_spell(p.BOLT) == p.Spell.Result.NO_MANA and p.cooldown_left(p.BOLT) == 0, "no cooldown on rejection")
	p.mana = 100
	p.cast_spell(p.PERCEPTION)
	p.cancel_cast()
	check(p.mana == 100 - p.spell_cost(p.PERCEPTION), "forced interruption retains paid mana")
	check(p.cooldown_left(p.PERCEPTION) == 0, "no cooldown on interruption")
	p.mana = 100
	p.cast_spell(p.BOLT, &"", null, &"bolt_button")
	check(p.casting == p.BOLT and p.mana == 92.5, "charge pays 7.5 mana")
	var hud = current_scene.get_node("Overlay/Location")
	hud._sync_interrupt()
	tap(hud.interrupt_button)
	p.release_bolt(&"bolt_button")
	check(not p.casting and p.mana == 96.25 and not p.cooldown_left(p.BOLT), "canceling charge returns 3.75 without firing")
	for spell in [p.PERCEPTION,p.BOLT,p.UNLOCK]+p.Talents.OPTIONS:
		if spell == p.Talents.INVISIBLE: continue # Timed from reveal in verify_invisibility.
		var slot := &""
		if spell.effect == p.Spell.Effect.UNLOCK:
			slot = &"mid_thigh"
			p.body.equip_binding(slot,p.body.Binding.Kind.BELT,false,true)
		p.mana = 100
		var name: String = spell.resource_name
		var origin: Vector2 = p.global_position
		var dest := origin
		if spell == p.Talents.BLINK:
			for dir in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
				if p.blink_allowed.call(origin + dir * 16):
					dest = origin + dir * 16
					break
		var result = p.cast_spell(spell,slot,null,&"",dest)
		check(result == p.Spell.Result.STARTED,"cast " + name)
		if p.casting: p._advance_cast(21.0)
		if spell == p.Talents.CALM:
			check(p.cooldown_left(spell) == 0 and p.pleasure.calm_left == 20.0,"calm defers cooldown")
		else:
			check(spell.cooldown > 0 and is_equal_approx(p.cooldown_left(spell),spell.cooldown),"cooldown " + name)
		var paid = p.mana
		check(p.cast_spell(spell,slot,null,&"",origin) == p.Spell.Result.INTERRUPTED and p.mana == paid, "repeat " + name)
		if slot != &"": p.body.remove_binding(slot)
	var saved = current_scene.RunState.capture(current_scene)
	p._advance_cooldowns(0.6)
	check(p.cooldown_left(p.BOLT) == 0 and p.cooldown_left(p.PERCEPTION) > 0,"independent timers")
	check(saved.actor.values.spell_cooldowns.has(p.BOLT.id),"snapshot frozen")
	p._advance_cooldowns(30)
	check(is_equal_approx(p.cooldown_left(p.Talents.TELEPORT),149.4), "long teleport timer survives short cooldowns")
	p._advance_cooldowns(149.4)
	check(p.cooldown_left(p.Talents.TELEPORT) == 0 and is_equal_approx(p.cooldown_left(p.Talents.BLINK),60.0),"only blink still cooling down")
	p._advance_cooldowns(60)
	check(p.spell_cooldowns.is_empty(),"all timers cleared")
	var calm = p.Talents.CALM
	p.advance_condition(19.5,true)
	check(not p.recast_block(calm).is_empty() and p.cooldown_left(calm)==0,"calm active only")
	p.advance_condition(0.75,true)
	check(is_equal_approx(p.cooldown_left(calm),24.75),"calm cooldown uses only elapsed time after expiration")
	p.advance_condition(24.75,true)
	check(p.recast_block(calm).is_empty(),"calm available after cooldown")

func teleport(p):
	var spell = p.Talents.TELEPORT
	var field = current_scene
	var bar = field.perception.magic_hud
	check(spell.cooldown == 180.0 and spell.slot_cost == 2 and spell.conditions == 0 and spell.required_parts_text() == "不限", "teleport spec")
	check(bar.buttons.has(spell) and bar.buttons[spell].icon.region.end.y <= bar.buttons[spell].icon.atlas.get_height(), "teleport HUD icon")
	var origin: Vector2 = p.global_position
	p.body.toe_rank = 0
	p.body.set_sample_worn(&"palm", true)
	p.body.set_sample_worn(&"mouth", true)
	check(spell.best_method(p.body) == p.Spell.Method.FREE and spell.success_chance(p.Spell.Method.FREE,p.body,0.75) == 0.5, "teleport ignores limbs, retains chance penalty")
	p.mana = 100
	bar._process(0)
	bar.buttons[spell].pressed.emit()
	check(p.casting == spell and field.aimed_spell == null, "teleport starts without aim")
	var hud = field.get_node("Overlay/Location")
	hud._sync_interrupt()
	check(hud.interrupt_button.visible,"interrupt appears during chant")
	p._advance_cast(0.25)
	hud._sync_interrupt()
	bar._process(0)
	var strip = hud.action_strip
	check(strip.fraction == p.cast_progress and strip.fraction > 0 and strip.value.ends_with("s") and not bar.context.visible,"one active cast strip with time")
	check(strip.get_global_rect().encloses(hud.interrupt_button.get_global_rect()),"stop inside strip")
	var preview = hud.console.preview
	preview.source = bar.buttons[spell]
	bar.describe_spell(preview,spell)
	preview.show()
	preview._reposition()
	check(not preview.get_global_rect().intersects(strip.get_global_rect()),"preview clears action strip")
	check(absf(preview.global_position.x-strip.global_position.x)<1,"preview and cast share left edge")
	preview.dismiss()
	var key := InputEventKey.new()
	key.physical_keycode = hud.Keys.bindings[&"interrupt"]
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	check(not p.casting and not hud.interrupt_button.visible,"keyboard interrupts chant")
	var ghost = hud.interruption
	check(ghost.visible and ghost.cause == p.Disruption.CANCEL and ghost.fraction > 0 and ghost.glyph == strip.glyph,"cancel captures the chant before its timer clears")
	check(ghost.mouse_filter == Control.MOUSE_FILTER_IGNORE and not strip.visible,"cancel trail cannot take input")
	var after_cancel: float = 100.0 - spell.mana_cost * 0.5
	check(p.mana == after_cancel,"manual interrupt refunds half the paid mana")
	p.cancel_cast(true)
	check(p.mana == after_cancel, "duplicate cancellation cannot refund twice")
	field.aimed_spell = p.Talents.BLINK
	p.being_escorted = true
	check(not hud._can_interrupt(),"cannot interrupt escort")
	p.being_escorted = false
	hud._sync_interrupt()
	check(strip.fraction < 0 and strip.value.is_empty(),"aim has no timer")
	check(not ghost.visible, "new aim replaces previous cancel trail")
	tap(hud.interrupt_button)
	check(not field.aimed_spell and not hud._can_interrupt(), "button cancels aim and hides when idle")
	check(p.mana == after_cancel, "canceling unpaid aim does not refund an earlier cast")
	check(p.global_position == origin and not p.cooldown_left(spell), "interruption stays in place")
	p.set_posture(p.Posture.SITTING)
	hud._sync_interrupt()
	check(hud.interrupt_button.visible and p.posture_target == p.Posture.SITTING,"can stop posture change")
	tap(hud.interrupt_button)
	check(p.posture_target == -1 and p.posture == p.Posture.STANDING,"cancel retains original posture")
	check(ghost.visible and ghost.caption==strip.title and ghost.cause==p.Disruption.CANCEL,"posture cancellation snapshots action")
	ghost.clear()
	p.cancel_current_action()
	check(not ghost.visible, "idle cleanup has no interruption feedback")
	var sites = field.traps.sites.duplicate()
	field.traps.sites.clear()
	var before = p.mana
	p.cast_spell(spell)
	p._advance_cast(10.0)
	check(p.global_position == origin and p.mana == before and not p.cooldown_left(spell), "no landing refunds cast")
	field.traps.sites = sites
	var rooms := {}
	var map_state = field.traps.rng.state
	for pose in p.Posture.values():
		for i in 16:
			p.apply_fitted_posture(pose,p.global_position)
			p.mana = 100
			origin = p.global_position
			check(p.cast_spell(spell) == p.Spell.Result.STARTED, "teleport starts")
			p._advance_cast(10.0)
			var at: Vector2 = p.global_position
			var room = field.get_node("Floor").location_at(at)
			rooms[room] = true
			check(room not in ["","出口","东侧出口"] and at != origin and p.posture == pose, "teleport inside and keep pose")
			check(p.marker.fit_center(pose,at,p.marker.global_rotation,false) == at, "teleport collision")
			check(p.mana == 100 - spell.mana_cost and p.cooldown_left(spell) == 180.0, "teleport cost and cooldown")
			p._advance_cooldowns(180.0)
	p.body.set_sample_worn(&"palm", false)
	p.body.set_sample_worn(&"mouth", false)
	check(rooms.size() > 1 and field.traps.rng.state == map_state, "independent random destinations")

func proficiency(p):
	var original: int = p.magic_proficiency
	var amount: float = p.mana
	var old_pleasure: float = p.pleasure.value
	var old_skills = p.build.skills.duplicate()
	p.build.skills.clear()
	p.pleasure.value = p.pleasure.maximum * 0.75
	var spell = p.PERCEPTION
	var method = spell.best_method(p.body)
	var base: float = spell.mana_cost * 0.1 / (1.0 + 0.04 * (p.current_strength - 5))
	for rank in 11:
		p.magic_proficiency = rank
		p.mana = 0.0
		p.mana_clock = 0.0
		var regen := 0.0 if rank < 5 else (1.5 if rank < 10 else 3.0)
		p._refill_mana(4.9)
		check(p.mana == 0, "early mana tick")
		p._refill_mana(0.1)
		check(p.mana == regen, "magic %d initial tick" % rank)
		p._refill_mana(10.0)
		check(p.mana == 3 * regen, "magic %d accumulated ticks" % rank)
		check(is_equal_approx(p.cast_seconds(spell),base * (0.8 if rank == 10 else 1.0) / (0.75 + 0.05 * rank)), "cast time %d" % rank)
		check(is_equal_approx(p.cast_chance(spell,method),0.8 if rank == 10 else 0.5), "mastery %d" % rank)
		check((p.cast_windup_seconds(p.BOLT) == 0.0) == (rank >= 5), "instant bolt %d" % rank)
	p.pleasure.value = 0.0
	check(p.cast_chance(spell,method) == 1.0 and p.cast_chance(spell,p.Spell.Method.NONE) == 0.0,"mastery bounds")
	p.magic_proficiency = original
	p.mana = amount
	p.pleasure.value = old_pleasure
	p.build.skills.assign(old_skills)

func run():
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	proficiency(p)
	turning(p)
	walking(p)
	blindfold_casting(p)
	spells(p)
	teleport(p)
	unload_current_scene()
	await create_timer(0.5).timeout
	print("WALK AND CAST ",checks," checks ",errors," errors")
	quit(int(errors>0))
