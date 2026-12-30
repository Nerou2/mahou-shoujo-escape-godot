extends "res://tools/verify_touch.gd"

const Binding = State.Binding
const Balance = preload("res://player/balance_struggle.gd")
const Slip = preload("res://player/slip_practice.gd")
const SITE := &"ankle"

func check_bed(p, belt: Binding) -> void:
	var floor_at: Vector2 = p.global_position
	var trial = current_scene.get_node("Overlay/Location/StruggleTrial")
	belt.has_lock = false
	belt.oiled_slips = 0
	p.stamina = 0.0
	p.recover_stamina(1.0)
	var base: float = p.stamina
	for setup in [[true,p.Posture.SITTING], [true,p.Posture.SUPINE], [false,p.Posture.SUPINE]]:
		var on_bed: bool = setup[0]
		var pose: int = setup[1]
		p.bed.on_surface = on_bed
		p.apply_fitted_posture(pose, p.bed.global_position if on_bed else floor_at)
		p.stamina = 0.0
		p.recover_stamina(1.0)
		var recovery := 1.75 if on_bed and pose == p.Posture.SUPINE else 1.0
		check(is_equal_approx(p.stamina, base * recovery), "bed recovery %s/%s" % [on_bed,pose])
		for way in [Method.STRUGGLE, Method.SLIP]:
			for loose in [false,true]:
				var label := "bed %s/%s action %s loose %s" % [on_bed,pose,way,loose]
				p.stamina = 60.0
				belt.set_fit(0.4 if loose else 0.65)
				if not p.escape.start(SITE, way):
					check(false, label + " starts")
					continue
				if not loose:
					if way == Method.SLIP:
						p.escape.slip_round.press(p.escape.slip_round.lead,true)
					else:
						p.escape.balance.press(0,true)
					check(trial.drain.visible and trial.drain.text == ("−2.8/s" if on_bed else "−4/s"), label + " HUD rate " + trial.drain.text)
				p.escape.advance(0.1)
				var cost := (0.3 if loose else 0.4) * (0.7 if on_bed else 1.0)
				check(is_equal_approx(60.0 - p.stamina, cost), label + " actual cost")
				if not loose: trial._close()
				p.escape.cancel()

func check_slip_transition(belt: Binding) -> void:
	var slip := Slip.new(belt,5,42)
	var scores := []
	slip.stroke_resolved.connect(func(grade): scores.append(grade))
	var previous := slip.lead
	slip.press(previous,true)
	slip.pose = slip.green.x
	slip.dwell = slip.hold_seconds - 0.005
	slip.advance(0.01,60)
	check(scores == [Slip.Grade.CLEAN] and slip.lead != previous,"slip advances on clean hit")
	var pose := slip.pose
	slip.press(previous,false)
	for i in 4:
		slip.press(previous,true)
		slip.press(previous,false)
		check(slip.advance(0.1,60)==0.0,"extra taps cost no stamina")
	slip.press(slip.lead,true)
	check(slip.advance(0.12,60)==0.0 and slip.pose==pose and scores.size()==1,"held key never carries into next stroke")
	slip.press(slip.lead,false)
	slip.press(slip.lead,true)
	check(slip.advance(0.05,60)>0 and slip.pose!=pose,"fresh input starts next stroke")
	slip.clear_input()
	slip.advance(1.0,60)
	slip.press(1-slip.lead,true)
	check(scores == [Slip.Grade.CLEAN,Slip.Grade.TIGHTEN],"wrong direction still fails outside grace period")

func run() -> void:
	var belt := Binding.new(Binding.Kind.BELT)
	var game := Balance.new(belt, 0, 42)
	check(game.zone_damage() == 1.0, "base zone at zero strength")
	game.set_attributes(5, 0)
	check(game.zone_damage() == 1.25, "strength between tier thresholds")
	game.set_attributes(8, 0)
	check(game.zone_damage() == 2.8 and game.zone_damage(2) == 1.4, "tier and neighbor divisor")
	game.completed = game.total_pairs
	check(game.zone_damage() == 11.2, "final pair scales once")
	belt.set_fit(0.65)
	check(Balance.new(belt, 10, 42).zone_damage() == 7.5, "fitted zone")
	check_slip_transition(belt)
	var stroke := 14.0 / 1.35 * 0.65 / 3.0
	check(is_equal_approx(Slip.damage_for(Slip.Grade.CLEAN, belt, 5), stroke * 1.35), "clean stroke scales")
	check(is_equal_approx(Slip.damage_for(Slip.Grade.TIGHTEN, belt, 5), -stroke * 0.5), "miss penalty unchanged")
	check(Slip.damage_for(Slip.Grade.GRAZE, belt, 5) == 0.0, "graze unchanged")
	belt.set_fit(1.2)
	check(belt.slip_damage_factor() == 1.0, "over-tight starts at zero progress")
	belt.set_fit(0.25)
	check(belt.slip_damage_factor() == 1.75, "late bonus")
	belt.set_fit(0.0)
	check(belt.slip_damage_factor() == 2.0, "bonus ceiling")
	var sleeve := Binding.new(Binding.Kind.REINFORCED_ARMBINDER)
	sleeve.reinforcements.append(belt)
	belt.set_fit(0.6)
	sleeve.set_fit(0.2)
	check(sleeve.slip_damage_factor() == 1.4 and sleeve.slip_room() == 0.0, "reinforcement floor")

	change_scene_to_file(load("res://factory/save_slots.gd").DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	p.strength = 5
	p.dexterity = 5
	p.stamina = 80.0
	var body = p.body
	body.primary_family = Binding.Family.LEATHER
	body.equip_binding(SITE, Binding.Kind.BELT)
	belt = body.binding_at(SITE)
	check(p.escape.start(SITE, Method.STRUGGLE), "start tight struggle")
	p.escape.balance.zone_scored.emit()
	check(belt.durability == 108.0 - 1.25, "live strength without final hand multiplier")
	p.escape.cancel()
	belt.set_fit(0.65)
	belt.oiled_slips = 3
	check(p.escape.start(SITE, Method.SLIP), "start fitted slip")
	p.escape.slip_round.stroke_resolved.emit(Slip.Grade.CLEAN)
	check(is_equal_approx(35.1 - belt.slip_durability, stroke * 1.35 * 2) and belt.oiled_slips == 2, "oil stacks once")
	var next_factor := 2.0 - belt.slip_durability / 54.0
	var before := belt.slip_durability
	p.escape.slip_round.stroke_resolved.emit(Slip.Grade.CLEAN)
	check(is_equal_approx(before - belt.slip_durability, stroke * next_factor * 2), "recompute progress between strokes")
	current_scene.get_node("Overlay/Location/StruggleTrial")._close()
	belt.oiled_slips = 0
	belt.set_fit(0.5)
	var used: float = body.advance_loose_escape(SITE, Method.SLIP, p.struggle_strength_at, p.dexterity_at, 0.8, false, true)
	var remaining := belt.slip_durability
	belt.set_fit(0.5)
	for frame in 48:
		body.advance_loose_escape(SITE, Method.SLIP, p.struggle_strength_at, p.dexterity_at, 1.0/60, false, frame == 0)
	check(used == 0.8 and is_equal_approx(belt.slip_durability, remaining), "frame independent channel")
	belt.set_fit(0.5)
	var start_stamina: float = p.stamina
	check(p.escape.start(SITE, Method.SLIP), "start loose channel")
	p.escape.advance(5.0)
	check(not body.is_worn(SITE), "channel releases target")
	check(is_equal_approx(start_stamina - p.stamina, 3.0 * 1.226626186), "only charge elapsed time")
	body.equip_binding(SITE, Binding.Kind.BELT)
	belt = body.binding_at(SITE)
	belt.set_fit(0.5)
	belt.oiled_slips = 3
	used = body.advance_loose_escape(SITE, Method.SLIP, p.struggle_strength_at, p.dexterity_at, 5.0, true, true)
	check(is_equal_approx(used, 1.226626186 / 2) and belt.oiled_slips == 2, "oiled channel costs one use")
	body.equip_binding(SITE, Binding.Kind.BELT)
	belt = body.binding_at(SITE)
	belt.receive_escape_damage(54.0, Method.STRUGGLE, true)
	body.advance_loose_escape(SITE, Method.STRUGGLE, p.struggle_strength_at, p.dexterity_at, 1.0, false, true)
	check(is_equal_approx(54.0 - belt.durability, 108.0 * (exp(14.0 / 1.35 * 1.25 / 108.0) - 1)), "continuous strength scaling")
	belt.set_fit(1.0)
	belt.receive_escape_damage(53.4, Method.STRUGGLE, true)
	belt.has_lock = true
	game = Balance.new(belt, 5, 42)
	body.resolve_escape(SITE, Method.STRUGGLE, p.struggle_strength_at, p.dexterity_at, game, Slip.Grade.CLEAN)
	check(belt.durability == 54.0 and is_equal_approx(game.result_damage, 0.6), "lock floor still caps damage")
	check_bed(p, belt)
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.4).timeout
	print("ESCAPE SCALING ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
