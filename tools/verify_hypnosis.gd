extends SceneTree

const H := preload("res://mods/hypnosis/hypnosis.gd")
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func run() -> void:
	var h := H.new()
	h._rng.seed = 42
	var actor := {"magic_proficiency": 0, "pleasure": preload("res://player/pleasure.gd").new()}
	for i in 14:
		check(H.resistance(i) == mini(100, i * 8), "resistance %d" % i)
	for i in 101:
		h.value = i
		for eligible in [true, false]:
			var odds := h.weights(eligible)
			var expected_gain := (100-i)*100 if i <= 60 or i == 100 else 4000 - (i-60)*50
			check(odds.x + odds.y + odds.z == 10000 and odds.x == expected_gain and odds.y >= 0 and odds.z >= 0, "odds %d" % i)
			check(odds.z == (40*i if eligible else 10000-expected_gain), "pleasure share %d" % i)
	h.value = 90
	check(h.weights(true) == Vector3i(2500,3900,3600), "transfer 15 points at 90")
	check(h.weights(false) == Vector3i(2500,0,7500), "empty pool after transfer")
	h.value = 100
	check(h.weights(false) == Vector3i(0,0,10000), "full saturation")
	check(h.apply_to(actor, []) == H.Result.PLEASURE and is_equal_approx(actor.pleasure.value, 10.0), "ten base pleasure")
	actor.pleasure.value = 0.0
	h.value = -1
	check(h.value == 0 and h.apply_to(actor, []) == H.Result.GAIN and h.value == 10, "initial gain")
	h.value += 200
	check(h.value == 100 and h.weights(true) == Vector3i(0,6000,4000), "cap")
	actor.magic_proficiency = 13
	check(h.apply_to(actor, [&"hesitate"]) == H.Result.RESISTED and not h.has_effect(&"hesitate") and actor.pleasure.value == 0, "resist whole event")
	actor.magic_proficiency = 0
	for i in 12:
		var before: float = actor.pleasure.value
		if h.apply_to(actor, [&"hesitate"]) == H.Result.EFFECT:
			check(actor.pleasure.value == before, "exclusive effect")
			break
	check(h.has_effect(&"hesitate"), "effect granted")
	var previous: float = actor.pleasure.value
	check(h.apply_to(actor, [&"hesitate"]) == H.Result.PLEASURE and actor.pleasure.value > previous, "all active fallback")
	actor.pleasure.calm_left = 1.0
	h.apply_to(actor, [])
	check(h.pending_pleasure == H.Config.PLEASURE_GAIN, "deferred gain")
	actor.pleasure.calm_left = 0.0
	h.flush_pleasure(actor.pleasure)
	check(h.pending_pleasure == 0.0, "deferred gain flushed")
	h.value = 0
	check(not h.has_effect(&"hesitate"), "below threshold")
	check(H.valid(h.snapshot()), "default snapshot valid")
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var panel = stage.get_node("Overlay/Location").console
	var player = stage.get_node("Player")
	if preload("res://factory/build_mode.gd").allows_tools():
		var key := InputEventKey.new()
		key.pressed = true
		key.keycode = KEY_H
		key.ctrl_pressed = true
		key.alt_pressed = true
		player.build.points.z = 0
		panel._input(key)
		check(player.hypnosis.value == 10, "debug application")
		key.shift_pressed = true
		panel._input(key)
		check(player.hypnosis.value == 0, "debug reset")
	for width in [1280,1440,1600,1920]:
		root.content_scale_size = Vector2i(width, 900)
		player.hypnosis.value = 100 if width > 1440 else 0
		for i in 5: await process_frame
		var rect: Rect2 = panel.hypnosis.get_global_rect()
		print(width, " hypnosis ", rect, " ", panel.hypnosis.reading)
		check(panel.hypnosis.is_visible_in_tree() and rect.size.x >= 66 and panel.fall.get_global_rect().end.x <= rect.position.x and rect.end.x <= panel.run_clock.global_position.x, "meter placement")
		check(panel.hypnosis.reading == "%d / 100" % player.hypnosis.value, "HUD update")
	verify_game(stage, panel, player)
	verify_sources(stage, player)
	stage.queue_free()
	await process_frame
	await create_timer(0.30).timeout
	print("HYPNOSIS %d checks %d errors" % [checks,errors])
	quit(1 if errors else 0)

const State := preload("res://factory/run_state.gd")
const Binding := preload("res://player/restraint.gd")
const Catalog := preload("res://items/catalog.gd")
const Status := preload("res://player/status_effect.gd").Id

func verify_game(stage, panel, player) -> void:
	var body = player.body
	var h: H = player.hypnosis
	h.reset()
	player.build.points.z = 0
	var key := InputEventKey.new()
	key.pressed = true
	key.ctrl_pressed = true
	key.alt_pressed = true
	key.keycode = KEY_V
	var slots: Array = body._worn.keys()
	slots.reverse()
	for point in slots: body.remove_binding(point)
	player.apply_fitted_posture(player.Posture.STANDING,player.global_position)
	panel._input(key)
	check(h.visor != null and body.blindfold_level == 0, "visor preserves sight")
	if not h.visor: return
	check(body.sample_kinds(&"eyes").has(Binding.Kind.HYPNO_VISOR), "visor equipment option")
	h.advance(player, 9.0)
	check(h.value == 0 and h.elapsed == 9.0, "9s no pulse")
	var saved := State._actor(player)
	h.reset()
	State._restore_actor(player, saved)
	check(h.visor != null and h.elapsed == 9.0, "restore visor timer")
	h.advance(player, 1.0)
	check(h.value == 10 and h.elapsed == 0.0, "10s pulse once")
	var controls = panel.sheet.effects
	var portrait = panel.portrait
	for v in [0,19,20,59,60,99,100]:
		h.value = v
		controls._refresh(false)
		portrait.show_equipment(body)
		var tier := int(v >= 20) + int(v >= 60) + int(v >= 100)
		check(h.tier() == tier and portrait.hypnosis_tier == tier, "expression %d" % v)
		check(controls.buttons[Status.HYPNOSIS].visible == (v > 0), "value icon")
		check(h._effects.is_empty(), "threshold does not grant")
		check(portrait.blindfold.visible and not portrait.eye_expression.visible, "visor covers eyes")
	check(portrait.blindfold.texture == preload("res://mods/hypnosis/visor_complete.svg"), "completion at 100")
	body.equip_binding(&"armbinder",Binding.Kind.ARMBINDER)
	portrait.show_equipment(body)
	portrait.show_facing(body, &"armbinder", portrait.Facing.BACK)
	var rear: ShaderMaterial = portrait.armbinder_motion.shader_material
	check(rear.get_shader_parameter("rear_screen") == portrait.blindfold.texture, "back visor completion")
	portrait.set_blindfold_opacity(0.4)
	check(is_equal_approx(rear.get_shader_parameter("rear_opacity"), 0.4), "back visor opacity")
	portrait.set_blindfold_opacity(1.0)
	for amount in [0,20,60,100]:
		h.value = amount
		portrait.refresh_expression(body)
		check(rear.get_shader_parameter("rear_tier") == h.tier(), "back tier %d" % amount)
		check(rear.get_shader_parameter("rear_screen") == portrait.blindfold.texture, "back matches front")
	player.pleasure.lock_left = 1.0
	portrait.refresh_expression(body)
	check(rear.get_shader_parameter("rear_tier") == 0 and rear.get_shader_parameter("rear_screen") == preload("res://mods/hypnosis/visor_complete.svg"), "back peak priority")
	player.pleasure.lock_left = 0.0
	body.remove_binding(&"armbinder")
	portrait.show_equipment(body)
	portrait.show_facing(body, &"eyes", portrait.Facing.FRONT)
	h.value = 99
	check(portrait.blindfold.texture == preload("res://mods/hypnosis/visor.svg"), "clear text below 100")
	h.value = 100
	check(portrait.expression_tier == 0, "relaxed face at cap")
	player.pleasure.lock_left = 1.0
	player.pleasure.changed.emit()
	check(portrait.expression_tier == 5 and portrait.hypnosis_tier == 0, "original peak face")
	check(portrait.mouth_expression.texture == portrait.Expressions.get_frame_texture(&"mouth",4), "original peak mouth")
	check(portrait.blindfold.texture == preload("res://mods/hypnosis/visor_complete.svg"), "completion independent of face")
	player.pleasure.lock_left = 0.0
	player.pleasure.changed.emit()
	check(portrait.expression_tier == 0 and portrait.hypnosis_tier == 3, "return to neutral after peak")
	h._rng.seed = 123
	for id in H.Config.EFFECTS:
		var pool: Array[StringName] = [id]
		for i in 20:
			if h.apply_to(player,pool) == H.Result.EFFECT: break
		check(h.has_effect(id), "grant " + str(id))
	controls._refresh(false)
	for index in [Status.SEAL,Status.HESITATE,Status.BOW]:
		check(controls.buttons[index].visible, "suggestion icon")
	check(not player.escape.can_start(&"eyes",Binding.Method.SLIP) and not player.escape.can_untie(&"eyes"), "seal blocks")
	var sound = player.get_node("HypnosisRipple").sound
	check(sound.bus == &"Effects" and is_equal_approx(sound.stream.get_length(), 0.24), "E pulse on effects bus")
	check(controls.first_skill <= 64, "status mask capacity")
	var only_floor := {"sources":[&"floor"], "weight":2}
	check(H.Config.accepts(only_floor, &"floor") and not H.Config.accepts(only_floor, &"visor"), "source filter")
	for id in H.Config.EFFECTS:
		var rule: Dictionary = H.Config.EFFECTS[id]
		var index: int = Status.HYPNOSIS + 1 + H.Config.EFFECTS.keys().find(id)
		check(controls.buttons[index].icon != null, "icon " + id)
		check(H.Config.description(id) == rule.description + "\n" + rule.mechanic, "two paragraphs " + id)
		check(rule.weight > 0 and rule.sources.all(func(s): return s in H.Config.SOURCES), "valid pool " + id)
		for source in H.Config.SOURCES: check(H.Config.accepts(rule, source), "shared pool")
	panel._layout_status(0)
	controls.buttons[Status.HESITATE].set_pressed_no_signal(true)
	controls._choose(Status.HESITATE)
	check(controls.caption.text.ends_with("我要做什么来着\n每次挣扎或滑脱有 25% 概率中断。"), "caption includes effect on next line")
	check(controls.mirror.visible and controls.mirror.disabled, "missing mirror")
	key.keycode = KEY_4
	panel._input(key)
	var mirror_slot: int = player.inventory.find_supply(Catalog.MIRROR)
	check(mirror_slot >= 0 and not controls.mirror.disabled, "mirror in hand")
	print("Mirror ", controls.mirror.get_global_rect(), " caption ", controls.caption.get_global_rect(), " free mask bits ", 64 - controls.first_skill)
	check(controls.get_viewport_rect().encloses(controls.mirror.get_global_rect()), "mirror within viewport")
	check(controls.mirror.size.x == controls.caption.size.x and controls.mirror.global_position.y >= controls.caption.get_global_rect().end.y, "mirror layout")
	check(State.Slots._can_restore(State.capture(stage)), "mirror save")
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = controls.mirror.get_global_rect().get_center()
		click.pressed = down
		root.push_input(click, true)
	check(not h.has_effect(&"hesitate") and h.value == 100 and h.has_effect(&"seal") and h.has_effect(&"bow"), "only chosen effect")
	check(player.inventory.find_supply(Catalog.MIRROR) < 0 and not controls.mirror.visible, "one mirror consumed")
	h._effects.append(&"hesitate")
	key.keycode = KEY_V
	var record := State.capture(stage)
	check(not record.is_empty() and State.Slots._can_restore(record), "save accepted")
	var snap := h.snapshot()
	check(H.valid(snap), "full record")
	snap.value = 59
	check(not H.valid(snap), "reject impossible effects")
	verify_new(stage, player, h)
	h.value = 99
	check(not h.has_effect(&"bow") and h.has_effect(&"hesitate"), "remove bow")
	h.remove_effect(&"seal")
	verify_hesitation(player,h)
	h._effects.append(&"seal")
	h.value = 59
	check(not h.has_effect(&"hesitate") and h.has_effect(&"seal"), "remove hesitation")
	h.value = 19
	check(not h.blocked(h.visor), "release visor")
	panel._input(key)
	check(not h.visor and h.elapsed == 0.0, "visor removed")
	portrait.show_equipment(body)
	h.value = 100
	portrait.refresh_expression(body)
	check(not portrait.blindfold.visible and portrait.leg_material.get_shader_parameter(&"hypnosis_tier") == 3, "uncovered face")
	for i in 3:
		h.value = 100
		key.keycode = KEY_1 + i
		panel._input(key)
		var item = stage.supplies.offer()
		check(item and item.supply_id == Catalog.CLEANSERS[i] and item.inspect_model != null, "supply offered %d" % i)
		if not item: continue
		var slot: int = player.inventory.selected
		check(stage.supplies.finish(slot) and not player.inventory.item_at(slot), "supply consumed")
		check(h.value == 100 - (i+1)*30, "dose %d" % i)
	h.value = 90
	player.build.points.z = 7
	player.casting = player.Talents.CALM
	player._finish_cast(player.Spell.Result.SUCCESS, player.Spell.Method.MOUTH)
	check(h.value == 55 and player.pleasure.calm_left > 0, "calm keeps original effect and reduces H")
	saved.erase("hypnosis")
	State._restore_actor(player,saved)
	check(h.value == 0 and h._effects.is_empty() and h.elapsed == 0.0, "legacy defaults")

func force_roll(h: H, success: bool) -> void:
	for i in 100:
		h._rng.seed = i
		if (h._rng.randi_range(0,99) < H.Config.EFFECTS[&"hesitate"].chance) == success:
			h._rng.seed = i
			return

func verify_new(stage, player, h: H) -> void:
	check(h.has_effect(&"mana_strong") and not h.has_effect(&"mana"), "strong replaces mana")
	check(h.blocked(h.visor, &"egg_2") and not h.blocked(null, &"egg_2"), "toys covered")
	var old := h.snapshot()
	old.effects = [&"seal", &"hesitate", &"approach"]
	old.erase("cooldowns")
	old.erase("still")
	old.cooldown = 15.0
	var migrated := H.new()
	check(H.valid(old), "previous save")
	migrated.restore(old, h.visor)
	check(migrated._effects == [&"seal", &"hesitate"], "drop only approach")
	player.pleasure.lock_left = 0.0
	player.pleasure.calm_left = 0.0
	player.pleasure.after_left = 0.0
	player.pleasure.value = 0.0
	player.mana = player.mana_limit
	var factor: float = player.pleasure.gain_factor
	player.spend_mana(4)
	check(is_equal_approx(player.pleasure.value, 4 * factor), "full mana")
	h.remove_effect(&"mana_strong")
	h._effects.append(&"mana")
	player.spend_mana(4)
	check(is_equal_approx(player.pleasure.value, 6 * factor), "half mana")
	player.stamina = player.stamina_limit
	player.build.points.y = 10
	player._free_hop = false
	var home: Vector2 = player.global_position
	var noises := []
	player.noise_made.connect(func(cue, at): noises.append(cue))
	h.spotted(player)
	check(player.posture == player.Posture.SUPINE and h.cooldowns[&"bow"] == 30.0 and noises.back() == player.NoiseCue.BRACE_LARGE, "bow first")
	h.spotted(player)
	check(not player.can_travel() and h.still_left == 1.0 and noises.back() == player.NoiseCue.BRACE, "greeting while bow cooling")
	var n := noises.size()
	h.spotted(player)
	check(noises.size() == n, "no repeat")
	var snap := h.snapshot()
	check(H.valid(snap), "timers saved")
	h.restore(snap, h.visor)
	h.advance(player, 1.0)
	check(h.still_left == 0.0 and h.cooldowns[&"greet"] == 9 and h.cooldowns[&"bow"] == 29, "timer restore")
	player.apply_fitted_posture(player.Posture.STANDING, home)
	var t = stage.traps
	var plates = t.plates.duplicate()
	t.plates.clear()
	var old_lines = stage.lines
	var lines = preload("res://factory/line_traps.gd").new()
	lines.actor = player
	lines.encounter = stage.get_node("PatrolEncounter")
	stage.lines = lines
	var key := Vector2i((home / 32).round()) + Vector2i.RIGHT
	t.plates[key] = -1
	h.cooldowns.erase(&"trap_walk")
	h.stop_approach()
	h.advance(player, 0.01)
	check(h.direction(home).is_equal_approx(home.direction_to(Vector2(key)*32)) and h.cooldowns.get(&"trap_walk") == 30.0, "plate movement")
	for frame in 179:
		h.advance(player, 1.0 / 60.0)
	check(h.direction(home) != Vector2.ZERO, "blocked approach before deadline")
	h.advance(player, 1.0 / 60.0)
	check(h.direction(home) == Vector2.ZERO and is_equal_approx(h.cooldowns[&"trap_walk"], 27.0), "blocked approach ends at three seconds")
	h.advance(player, 0.01)
	check(h.direction(home) == Vector2.ZERO, "timeout does not reacquire plate")
	h.cooldowns.erase(&"trap_walk")
	h.advance(player, 0.01)
	stage.traps = null
	h.advance(player, 0.01)
	check(h.direction(home) == Vector2.ZERO, "missing trap manager releases movement")
	stage.traps = t
	h.cooldowns.erase(&"trap_walk")
	h.advance(player, 0.01)
	t.plates.clear()
	h.advance(player, 0.01)
	check(h.direction(home) == Vector2.ZERO, "lost target")
	for kind in [0,1,2,3]:
		var device = lines.Device.new()
		device.kind = kind
		device.strip = Rect2(home + Vector2(16,-12),Vector2(0,24))
		lines.devices.clear()
		lines.devices.append(device)
		h.cooldowns.erase(&"trap_walk")
		h.advance(player, 0.01)
		check(h.direction(home).is_equal_approx(Vector2.RIGHT), "wire or beam %d" % kind)
		device.spent = true
		h.advance(player, 0.01)
		check(h.direction(home) == Vector2.ZERO, "spent device ignored")
		device.spent = false
		h.advance(player, 0.01)
		check(h.direction(home) == Vector2.ZERO, "trap cooldown")
	stage.lines = old_lines
	lines.free()
	t.plates.assign(plates)
	h.stop_approach()

func verify_hesitation(player, h: H) -> void:
	player.body.fit_site(&"eyes", 0.4)
	for success in [false,true]:
		force_roll(h,success)
		var attempt = player.escape
		check(attempt.start(&"eyes",Binding.Method.SLIP), "begin slip")
		attempt.advance(0.01)
		check((attempt.target == null) == success, "hesitation result")
		var state := h._rng.state
		attempt.advance(0.01)
		check(state == h._rng.state, "no second roll on same action")
		attempt.cancel()

func verify_sources(stage, p) -> void:
	var h: H = p.hypnosis
	var t = stage.traps
	var e = stage.get_node("PatrolEncounter")
	var wave = p.get_node("HypnosisRipple")
	wave._process(1.0)
	h.reset()
	p.build.points.z = 0
	p.miracle_time = 0
	for alert in [0, 20, 40, 70]:
		var original: Dictionary = t.hypnosis_cells.duplicate()
		e.change_alert(alert - e.alert.value, true)
		t._top_up()
		check(t.hypnosis_cells.size() == roundi(t.plates.size() * 0.30), "30 percent at %d" % alert)
		check(t.hypnosis_cells.has_all(original.keys()), "top up keeps fixed plates")
	var saved := State.capture(stage)
	var cells: Dictionary = t.hypnosis_cells.duplicate()
	check(saved.world.hypnosis_cells == cells, "capture plate positions")
	t.restore_hypnosis({})
	var legacy: Dictionary = t.hypnosis_cells.duplicate()
	t.restore_hypnosis({})
	check(legacy == t.hypnosis_cells and legacy.size() == cells.size(), "stable migration")
	t.restore_hypnosis(saved.world)
	check(t.hypnosis_cells == cells, "restore plate positions")
	var key = cells.keys()[0]
	var at: Vector2 = Vector2(key) * t.GRID
	t.spent.erase(key)
	check(t.decoy_trigger(at) and h.value == 0 and wave.ages.is_empty(), "decoy")
	t.spent.erase(key)
	check(t._trigger_at(at, false) and h.value == 30 and wave.ages.size() == 1, "floor gain and pulse")
	check(not t._trigger_at(at, false) and h.value == 30, "spent")
	wave._process(0.6)
	check(not wave.is_processing() and wave.ages.is_empty(), "pulse cleanup")
	var unit = e._spawn(e.Patrol.Kind.DRONE)
	p.stamina = p.stamina_limit
	p.dodge_ready = false
	p.orb_ready = false
	var hp: float = p.stamina
	var stock: int = unit.stock
	var rolls := {}
	for i in 2000:
		h._rng.seed = i
		var state := h._rng.state
		rolls[h._rng.randi_range(0,99)] = state
		if rolls.has_all([14,15]): break
	for elite in [false,true]:
		unit.elite = elite
		h.reset()
		h._rng.state = rolls[14]
		unit._drone_action()
		check(h.value == (20 if elite else 10) and p.stamina == hp and unit.stock == stock, "drone replacement %s" % elite)
	check(wave.ages.size() == 2, "one pulse per success")
	p.build.points.z = 10
	p.miracle_time = 1.0
	h._rng.state = rolls[14]
	unit._drone_action()
	check(wave.ages.size() == 2 and h.value == 20 and p.stamina == hp, "resisted without fallback")
	p.dodge_ready = true
	h._rng.state = rolls[14]
	unit._drone_action()
	check(h._rng.state == rolls[14] and not p.dodge_ready, "dodge first")
	h._rng.state = rolls[15]
	unit._drone_action()
	check(p.stamina < hp and wave.ages.size() == 2, "15 is ordinary attack")
