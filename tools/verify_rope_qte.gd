extends "res://tools/verify_touch.gd"

const Binding := State.Binding
const Slots := preload("res://factory/save_slots.gd")
const Site := &"ankle"
const Neighbors := [&"sole", &"toes"]

func _wear(body) -> Array:
	var values := []
	for slot in [Site] + Neighbors:
		var item: Binding = body.binding_at(slot)
		values.append([item.durability, item.max_durability, item.slip_durability, item.slip_max_durability])
	return values

func _score(trial) -> void:
	var game := trial.round_state as State.Round
	var steps := game.scored_steps()
	# Aim the windows at full pull to exercise the live dwell, stamina and scoring paths without random misses.
	for side in 2:
		if game.is_final_pair() or game.active_side == side:
			var end := game.rest_half + game.extension
			game.zones[side] = Vector2(end - 0.6, end + 0.6) if game.is_final_pair() else Vector2(6.5, 8.0)
			trial._set_input(side, &"key", true)
	trial._advance_round(3.0)
	trial._clear_inputs()
	check(game.scored_steps() == steps + 1, "rope: score exactly one step")

func run() -> void:
	var fine := Binding.new(Binding.Kind.FINE_ROPE)
	fine.set_fit(1.2)
	check(State.Round.new(fine, 5).zone_damage() == 0.0, "rope: over-tight fine rope defers damage")
	fine.set_fit(0.75)
	check(State.Round.new(fine, 5).zone_damage() == 3.75, "rope: exact fitted boundary pays per step")
	var last := State.Round.new(Binding.new(Binding.Kind.ROPE), 5)
	last.completed = last.total_pairs - 1
	last._place_targets()
	last.zones.fill(Vector2(3.8, 4.8))
	last.press(0, true)
	last.press(1, true)
	var budget := last.hold_seconds * State.Round.DRAIN
	var spent := last.advance(3.0, budget)
	check(is_equal_approx(spent, budget) and last.zone_damage() == 10.0, "rope: simultaneous completion and exhaustion pay once")
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	p.strength = 5
	p.dexterity = 5
	p.build.points = Vector3i(p.strength, p.dexterity, p.magic_proficiency)
	p.stamina = 80.0
	p.body.primary_family = Binding.Family.ROPE
	for slot in [Site] + Neighbors:
		p.body.equip_binding(slot)
	var item: Binding = p.body.binding_at(Site)
	item.receive_escape_damage(24.0, Method.STRUGGLE, true)
	var before := _wear(p.body)
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	trial.inspector._select(Site)
	trial.inspector._act(Method.STRUGGLE)
	check(trial.live and trial.round_state.full_round_only, "rope: real tight target starts full round")
	trial._open_help()
	check(trial.help_sheet.details.text.contains("整轮"), "rope: contextual instructions")
	trial.help_sheet.dismiss()
	_score(trial)
	trial._on_end_pressed()
	check(p.stamina < 80.0 and trial.round_state.result_damage == 0 and _wear(p.body) == before, "rope: abandon costs stamina only")
	trial._on_again_pressed()
	check(trial.round_state.scored_steps() == 0, "rope: retry starts from zero")
	_score(trial)
	p._interrupt_movement()
	trial._advance_round(0.01)
	check(not trial.shade.visible and not p.escape.balance and _wear(p.body) == before, "rope: interruption discards partial round")

	p.stamina = 80.0
	trial.inspector._act(Method.STRUGGLE)
	for i in 4:
		_score(trial)
	p.stamina = 1.0
	for side in 2:
		trial._set_input(side, &"key", true)
	trial._advance_round(0.5)
	check(not p.escape.balance and p.stamina == 0 and trial.round_state.result_damage == 0 and _wear(p.body) == before, "rope: exhausting at final pair pays nothing")
	p.stamina = 80.0
	trial._on_again_pressed()
	for i in 2:
		_score(trial)
	var saved := State.capture(current_scene)
	if not Slots._can_restore(saved) or not Slots.load_run(self, saved):
		check(false, "rope: partial round loads")
		quit(1)
		return
	await scene_changed
	p = current_scene.player
	trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	item = p.body.binding_at(Site)
	check(trial.round_state.full_round_only and trial.round_state.scored_steps() == 2, "rope: saved round retains progress and settlement mode")
	for i in 2:
		_score(trial)
	check(trial.round_state.is_final_pair() and trial.round_state.result_damage == 0 and _wear(p.body) == before, "rope: all ordinary steps defer both tracks and neighbors")
	var damage := 10.0
	_score(trial)
	trial._advance_round(1.0)
	check(not p.escape.balance and trial.round_state.result_damage == damage and item.state() == Binding.State.FITTED, "rope: single full payout crosses into fitted")
	var after := _wear(p.body)
	for i in after.size():
		var loss := damage if i == 0 else damage / 2.0
		for j in 4:
			check(before[i][j] - after[i][j] == (loss if j < 2 else loss / 2.0), "rope: direct and shared wear applied once")
	saved = State.capture(current_scene)
	if not Slots._can_restore(saved) or not Slots.load_run(self, saved):
		check(false, "rope: completed round loads")
		quit(1)
		return
	await scene_changed
	p = current_scene.player
	trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	check(trial.round_state.full_round_only and not p.escape.balance and trial.round_state.result_damage == damage and _wear(p.body) == after, "rope: loaded summary retains old round without paying again")
	trial._on_again_pressed()
	check(not trial.round_state.full_round_only, "rope: new round follows fitted state")
	_score(trial)
	check(trial.round_state.result_damage == damage * 3.0 / 8.0, "rope: fitted pays first ordinary step")
	trial._close()
	for slot in [Site] + Neighbors:
		p.body.take_off(slot)
	p.body.equip_binding(&"wrist", Binding.Kind.HANDCUFFS)
	p.apply_fitted_posture(p.Posture.SITTING, p.global_position)
	for family in [Binding.Family.ROPE, Binding.Family.LEATHER]:
		p.body.primary_family = family
		p.strength = 10
		p.stamina = 80.0
		p.body.equip_binding(&"sole")
		trial.inspector._select(&"sole")
		trial.inspector._act(Method.STRUGGLE)
		check(trial.round_state.strength == 18 and not p.escape.can_untie(&"sole"), "rope: sitting reach doubles base strength only, got %s" % [[family,p.body._worn.keys(),p.body.trait_of("arm_bound"),p.posture,trial.round_state.strength,p.struggle_strength_at(&"sole"),p.escape.can_untie(&"sole")]])
		for step in 5:
			_score(trial)
		check(not p.body.is_worn(&"sole") and trial.round_state.result_damage == 65.0, "rope: full round removes fine binding")
		check(trial.portrait.figure.is_visible_in_tree() and trial.portrait.figure.texture == trial.portrait.LegAtlas,
				"rope: released target keeps leg action")
		saved = State.capture(current_scene)
		if not saved.trial.has("removed") or not Slots._can_restore(saved) or not Slots.load_run(self, saved):
			check(false, "rope: removed target summary loads")
			quit(1)
			return
		await scene_changed
		p = current_scene.player
		trial = current_scene.get_node("Overlay/Location/StruggleTrial")
		check(not p.body.is_worn(&"sole") and trial.binding.family == family and not p.escape.balance, "rope: saved summary keeps target separate from worn items")
		check(trial.round_state.scored_steps() == 5 and trial.round_state.result_damage == 65.0, "rope: released summary retains progress and damage")
		check(trial.portrait.figure.is_visible_in_tree() and trial.portrait.figure.texture == trial.portrait.LegAtlas and
				not (trial.portrait.still and trial.portrait.still.visible), "rope: reloaded summary retains leg action alone")
		trial._close()
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("ROPE QTE ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
