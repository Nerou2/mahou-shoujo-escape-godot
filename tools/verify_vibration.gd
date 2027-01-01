extends "res://tools/verify_touch.gd"

const Motor := preload("res://player/vibration/motor.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Slot := &"nipples"
const Outer := &"nipples_outer"

var points := 0.0
var starts := 0

func pulse(band: int) -> void:
	points += band * 0.5

func start() -> void:
	starts += 1

func _check_qte(p, seed_value: int) -> void:
	var b = p.body
	var hud = current_scene.get_node("Overlay/Location")
	var sheet = hud.get_node("BodyInspector")
	var trial = hud.get_node("StruggleTrial")
	b.take_off(&"wrist")
	b.equip_binding(&"ankle")
	var item = b.binding_at(&"ankle")
	p.pleasure.value = 50
	check(p.pleasure.qte_interrupt_cooldown() == 3.0, "QTE cooldown at threshold")
	p.pleasure.value = 99
	check(p.pleasure.qte_interrupt_cooldown() < 1.1, "QTE cooldown near maximum")
	p.pleasure.value = 75
	sheet._select(&"ankle")
	sheet._act(Method.STRUGGLE)
	var game = p.escape.balance
	check(game != null and trial.live, "QTE struggle fixture")
	if not game: return
	var motor = b.motor
	motor.switch_mode(Motor.Mode.LOW)
	motor.offset = 0
	motor.clip = 0
	trial._set_input(0,&"key",true)
	trial._set_input(1,&"mouse",true)
	# Start, high pulses and the stamina roll are independent ways to lose a held input.
	p.pleasure.calm(p.Talents.CALM.duration, p.Talents.CALM.retain)
	p.pleasure.rng.seed = seed_value
	motor.rng.seed = seed_value
	var old_rng: int = motor.rng.state
	var meter_rng: int = p.pleasure.rng.state
	p._motor_started(motor)
	p._vibration_pulse(3,Slot)
	var stamina: float = p.stamina
	p.escape._pay_qte(1.0)
	check(game.held.all(func(held): return held) and trial.live and p.qte_interrupt_left == 0.0, "calm: both grips survive startup, pulse and stamina")
	check(p.stamina < stamina and p.pleasure.value == 75 and p.pleasure.rng.state == meter_rng and motor.rng.state == old_rng, "calm: effort still costs stamina without rolling an interruption")
	p.pleasure.advance(p.pleasure.calm_left)
	p.pleasure.value = 75
	p._advance_vibration(0.01)
	check(trial.live and p.escape.balance == game and not game.held.has(true) and not p.locked, "QTE startup releases both sides without exit")
	check(hud.interruption.visible and hud.interruption.cause==p.Disruption.MOTOR_RELEASE and trial.recoil.min()>0,"QTE startup shows only released inputs")
	hud.interruption.clear()
	check(is_equal_approx(p.qte_interrupt_left,2.0), "QTE cooldown set at current value")
	check(State.capture(current_scene).actor.values.qte_interrupt_left == p.qte_interrupt_left, "QTE shared cooldown saved")
	trial._set_input(0,&"key",true)
	check(not game.held[0], "QTE holding cannot bypass forced release")
	trial._set_input(1,&"mouse",false)
	trial._set_input(0,&"key",false)
	trial._set_input(0,&"key",true)
	p.pleasure.rng.seed = seed_value
	p.escape._pay_qte(1.0)
	check(game.held[0], "QTE vibration blocks pleasure interruption")
	check(not hud.interruption.visible, "QTE shared cooldown suppresses release feedback")
	p._advance_vibration(2.0)
	p.pleasure.rng.seed = seed_value
	p.escape._pay_qte(1.0)
	check(not game.held[0] and p.qte_interrupt_left > 0.0, "QTE pleasure releases after shared cooldown")
	check(hud.interruption.visible and hud.interruption.cause==p.Disruption.RELEASE,"QTE lost grip is distinct from vibration")
	trial._close()
	item.durability = item.max_durability * 0.4
	sheet._act(Method.SLIP)
	var slip = p.escape.slip_round
	check(slip != null and trial.live, "QTE slip fixture")
	if not slip: return
	trial._set_input(slip.lead,&"key",true)
	var second = b.equip_egg(&"anus_inner")
	var other = b.binding_at(second).motor
	other.offset = 0
	other.clip = 0
	p._advance_vibration(0.01)
	check(slip.held[slip.lead], "QTE cooldown survives different motor and round")
	p._advance_vibration(2.1)
	other.rng.seed = seed_value
	p._vibration_pulse(3,second)
	check(trial.live and p.escape.slip_round == slip and not slip.held.has(true), "QTE high pulse releases slip without exit")
	trial._close()
	b.take_off(second)
	p._advance_vibration(3.0)
	p.balance.sequence = PackedInt32Array([KEY_A,KEY_D])
	p.balance.start_input_window()
	p.answer_balance(KEY_A)
	p._motor_started(motor)
	p.answer_balance(KEY_D)
	check(p.balance.cursor == 1 and p.balance.checking(), "QTE balance blocks key without losing progress")
	p._advance_vibration(0.2)
	p.answer_balance(KEY_D)
	check(not p.balance.checking(), "QTE balance resumes")
	p._advance_vibration(3.0)
	hud.interruption.clear()
	var lock = State.PickTrial.begin(p,item,1.0,func(_result): pass,&"ankle")
	lock.ready_in = 0.0
	lock.phase = lock.zones[0].x + 0.01
	lock.strike()
	motor.switch_mode(Motor.Mode.LOW)
	motor.offset = 0
	motor.clip = 0
	await physics_frame
	await physics_frame
	lock.phase = lock.zones[1].x + 0.01
	lock.strike()
	check(paused and motor.elapsed > 0 and p.qte_input_left > 0 and lock.hits == 1 and lock.misses == 0, "QTE pick clock and blocked input")
	check(lock.interruption.visible and not hud.interruption.visible,"lockpick feedback uses only the active canvas")
	var menu = hud.get_node("PauseMenu")
	menu.pause_trial(lock)
	var elapsed: float = motor.elapsed
	await physics_frame
	await physics_frame
	check(motor.elapsed == elapsed, "QTE pause menu freezes motors")
	menu._resume()
	lock._physics_process(0.2)
	lock.phase = lock.zones[1].x + 0.01
	lock.strike()
	check(lock.hits == 2, "QTE pick input returns")
	lock.end(lock.Result.CANCEL)
	check(not paused and not p.external_qte_release.is_valid(), "QTE pick cleanup")
	p.pleasure.value = 0
	# Let the previous input pause elapse without starting a new random pulse.
	motor.switch_mode(Motor.Mode.LOW)
	motor.offset = 5000
	p.advance_condition(3.0)
	b.take_off(&"ankle")
	b.equip_binding(&"armbinder", b.Binding.Kind.REINFORCED_ARMBINDER)
	var hook = p.hook_sources[0]
	hook.mount_height = hook.Height.MEDIUM
	p.apply_fitted_posture(p.Posture.CROUCHING,hook.global_position+hook.inward*13)
	p.marker.global_rotation = Vector2.DOWN.angle_to(-hook.inward)
	var attempt = preload("res://factory/hook_trial.gd").new()
	if not attempt.begin(p,hook):
		check(false, "QTE hook fixture")
		attempt.free()
		return
	var pos: Vector2 = attempt.field.get_global_transform_with_canvas() * attempt._controls[1].get_center()
	finger(7,pos,true)
	check(attempt._down(1), "QTE hook held")
	p._motor_started(motor)
	var before: float = attempt.x
	attempt._process(0.02)
	check(not attempt.finished and not attempt._down(1) and attempt.x == before, "QTE hook releases without exit")
	check(hud.interruption.visible and hud.interruption.cause==p.Disruption.MOTOR_RELEASE,"hook release feedback")
	finger(7,pos,false)
	finger(7,pos,true)
	check(attempt._down(1), "QTE hook accepts fresh touch")
	finger(7,pos,false)
	p.interrupt_for_defeat()
	check(attempt.finished and not p.external_qte_release.is_valid(), "QTE defeat still exits hook")

func _resume(v: Motor) -> Motor:
	var current := v.snapshot()
	var saved := current.duplicate(true)
	var local := v.clip % Motor.clips_per_tier()
	# Old saves had no stride field. Keep the original local number in each tier.
	if local < 14:
		saved.erase("clips_per_tier")
		saved.clip = 14 * (v.clip / Motor.clips_per_tier()) + local
	var copy := Motor.new(2)
	copy.restore(bytes_to_var(var_to_bytes(saved)))
	check(copy.snapshot() == current, "clip and pulse cursor restored " + str(v.clip))
	copy.restore(copy.snapshot())
	check(copy.snapshot() == current, "no second migration " + str(v.clip))
	return copy

func _check_library() -> void:
	var count := Motor.clips_per_tier()
	check(Motor.Library.CLIPS.size() == 48 and count == 16 and Motor.REGULAR_COUNT == 10, "three tiers of ten ordinary and six special clips")
	var old := Motor.new(2).snapshot()
	old.erase("clips_per_tier")
	var loaded := Motor.new(2)
	loaded.restore(old)
	check(loaded.clip == -1, "legacy idle keeps sentinel")
	old.clip = 28
	loaded.restore(old)
	check(loaded.drive_tier == 0 and loaded.clip == 2 * count, "legacy c1 follows the playing file even across a tier change")
	for tier in 3:
		old.clips_per_tier = 15
		old.clip = tier * 15 + 14
		loaded.restore(old)
		check(loaded.clip == tier * count + 14, "preserve previous melody on load")
		var sampler := Motor.new(2)
		sampler.rng.seed = 530 + tier
		sampler.switch_mode(tier)
		var melodies := 0
		var seen := {}
		for draw in 100000:
			var index := sampler._pick_clip() - count * tier
			seen[index] = seen.get(index, 0) + 1
			if index >= 10: melodies += 1
		check(seen.size() == count and seen.keys().min() == 0 and seen.keys().max() == count - 1, "clips stay in tier " + str(tier))
		check(abs(melodies - 5000) <= 400, "5%% melodies in tier %d: %d/100000" % [tier, melodies])
		for special in range(10, count):
			check(absi(seen.get(special, 0) - roundi(5000.0 / (count - Motor.REGULAR_COUNT))) <= 160, "equal chance per melody %d/%d" % [tier, special])
		print("Tier %d melodies: %d/100000, clip 15: %d" % [tier, melodies, seen.get(14, 0)])
	for i in Motor.Library.CLIPS.size():
		var tier := i / count
		var audio: AudioStreamWAV = Motor.Library.CLIPS[i][0]
		var path := "res://player/vibration/%s%d.wav" % ["abc"[tier], i % count + 1]
		check(audio.resource_path == path and is_equal_approx(audio.get_length(), 6.0), "six-second audio " + path)
		var v := Motor.new(2)
		v.switch_mode(tier)
		if i == count:
			v.switch_mode(Motor.Mode.LOW)
			v.raise_in_combat()
		elif i == count * 2:
			v.switch_mode(Motor.Mode.LOW)
			v.set_overdrive(true)
		v.clip = i
		v.offset = 0
		points = 0
		starts = 0
		for frame in 360:
			if frame == 165: v = _resume(v)
			v.advance(1.0/60.0,pulse,start)
		check(points == 6 * (1 + tier) and starts == 1 and v.tick == Motor.Library.CLIPS[i][2].size() and
				v.clip == -1 and v.light == 0.0, "six-second total " + str(i))
	var random := Motor.new(2)
	random.rng.seed = 530
	random.switch_mode(Motor.Mode.RANDOM)
	random.advance(random.offset / 1000.0 + 0.25, pulse, start)
	_resume(random)

func _check_song(p, number: int) -> void:
	p.body.nipple_rings = true
	p.body.set_sensitivity(Slot, 0)
	var motor: Motor = p.body.motor
	var channel: AudioStreamPlayer = p.motor_channels[Slot]
	var panel = current_scene.get_node("Overlay/Location").console.portrait
	check(not motor.special_only, "normal pool without luck")
	for tier in 3:
		motor.rng.seed = 715 + tier
		motor.switch_mode(tier)
		motor.offset = 0.0
		var index := tier * Motor.clips_per_tier() + number - 1
		# Replay an actual rare draw, including the player's channel startup.
		for draw in 20000:
			var before := motor.rng.state
			if motor._pick_clip() == index:
				motor.rng.state = before
				break
		var song: Array = Motor.Library.CLIPS[index]
		var initial: float = p.pleasure.value
		for span in song[1]:
			p._advance_vibration((span[0] + 1.0 - motor.elapsed) / 1000.0)
			panel._process(0.0)
			check(motor.clip == index and channel.playing and channel.stream == song[0], "clip %d " % number + "channel " + str(tier))
			check(motor.band == span[2] and is_equal_approx(panel.ring_material.get_shader_parameter(&"ring_light"),
					[0.0, 0.28, 0.62, 1.0][span[2]]), "clip %d " % number + "light " + str(span))
			p._advance_vibration((span[1] + 1.0 - motor.elapsed) / 1000.0)
			panel._process(0.0)
			check(channel.playing and motor.band == 0 and panel.ring_material.get_shader_parameter(&"ring_light") == 0.0,
					"clip %d " % number + "dark between notes " + str(span))
		p._advance_vibration((6000.0 - motor.elapsed) / 1000.0)
		panel._process(0.0)
		check(motor.clip == -1 and not channel.playing and panel.ring_material.get_shader_parameter(&"ring_light") == 0.0,
				"clip %d " % number + "ends with audio and light off")
		check(is_equal_approx(p.pleasure.value - initial, (tier + 1) * 12 * Motor.RING_BASE), "clip %d " % number + "player total " + str(tier))

func _check_protection(p) -> void:
	var b = p.body
	b.nipple_rings = true
	var motor: Motor = b.motor
	motor.switch_mode(Motor.Mode.LOW)
	motor.offset = 5000.0
	p.advance_condition(p.VIBRATION_PAUSE_SECONDS)
	p.pleasure.value = 90.0
	p.pleasure.calm(0.1,0.2)
	motor.switch_mode(Motor.Mode.LOW)
	motor.offset = 0.0
	motor.clip = 0
	motor.start_interrupt_cd = 0.0
	var charge := motor.charge
	check(p.escape.start(Slot,Method.UNTIE), "calm: start an action")
	p.advance_condition(0.1)
	check(p.escape.target != null and not p.locked and motor.start_interrupt_cd == 0.0, "calm: startup during last protected tick does not cancel an action")
	check(is_equal_approx(p.pleasure.value,18.0) and motor.charge < charge and p.motor_channels[Slot].playing, "calm: uninterrupted decay with normal battery and sound")
	motor.switch_mode(Motor.Mode.LOW)
	motor.offset = 50.0
	motor.clip = 0
	p.pleasure.calm(0.05,0.2)
	p.advance_condition(0.1)
	check(p.escape.target == null and p.locked and motor.start_interrupt_cd > 0.0, "calm: a startup after expiry in the same tick interrupts normally")
	p.qte_input_left = 0.1
	p.qte_interrupt_left = 1.0
	current_scene.miracle.transform_now(true)
	check(not p.locked and not p.qte_input_left and not p.qte_interrupt_left, "transformation clears prior vibration pauses")
	var saved := motor.snapshot()
	var before: float = p.pleasure.value
	p._motor_started(motor)
	p._vibration_pulse(3,Slot)
	p._advance_vibration(0.2)
	check(not p.has_motors() and not p.locked and p.pleasure.value == before and motor.snapshot() == saved, "transformation ignores even stale motor callbacks")
	p.pleasure.value = 90.0
	check(b.equip_beads(2) and p.pleasure.value == 90 and not p.locked and not p.bead_pending, "transformation ignores immediate feedback from new equipment")
	current_scene.miracle.finish()
	check(b.effective_binding_at(b.Binding.BEADS) != null, "transformation restores the new equipment")
	p.pleasure.value = before
	check(p.has_motors() and b.motor == motor and motor.snapshot() == saved, "transformation restores the original motor")
	p._vibration_pulse(1,Slot)
	check(p.pleasure.value > before, "transformation: vibration resumes on expiry")

func run() -> void:
	_check_library()
	for mode in 4:
		var v := Motor.new(5)
		v.rng.seed = 530
		v.switch_mode(mode)
		var seen := {}
		for cycle in 12:
			v.charge = v.capacity
			seen[v.tier] = true
			points = 0
			starts = 0
			var expected: float = (v.tier+1) * v.WINDOW[v.tier] / 1000
			check(v.offset >= 0 and v.offset + v.WINDOW[v.tier] <= v.PERIOD,"window")
			v.advance(90,pulse,start)
			check(starts == 1 and v.elapsed == 0 and points == expected,"window score and single start")
		check(seen.size() == (3 if mode==3 else 1),"random reroll")
	var m := Motor.new(1)
	m.switch_mode(0)
	m.offset = 0
	m.clip = 0
	check(m.capacity == 90.0 and Motor.DRAIN == [0.1875,0.75,1.125,1.5], "power and drain scale together")
	var old := m.snapshot()
	old.erase("capacity")
	old.charge = 48.0
	m.restore(old)
	check(m.charge == 36.0, "preserve legacy charge fraction")
	m.restore(m.snapshot())
	check(m.charge == 36.0, "no repeated conversion")
	m.charge = 0.375
	points = 0
	m.advance(1,pulse,start)
	check(m.charge == 0 and points == 0.5 and m.band == 0 and m.clip == -1,"empty stops before pulse")
	check(Motor.new(2).capacity > m.capacity,"level capacity")
	check(m.interruption_chance(49.99) == 0 and m.interruption_chance(50) > 0 and m.interruption_chance(99) > m.interruption_chance(50),"high frequency threshold")
	for tier in 4:
		var a := Alert.new()
		a.value = [0,20,40,70][tier]
		var b := Alert.Body.new()
		root.add_child(b)
		a.apply_uniform(b)
		check(b.nipple_rings == (tier>0) and (b.motor != null) == (tier>=2),"uniform ring " + str(tier))
		check(b.is_worn(b.chest_belt_slot()) == (tier > 0), "uniform belt " + str(tier))
		if tier >= 2:
			check(b.motor.mode in ([1,3] if tier == 2 else [2]),"mode by alert")
			check(b.motor.capacity == 90 * (tier+1),"level by alert")
		b.free()
	change_scene_to_file(preload("res://factory/save_slots.gd").DEBUG_MAP)
	await scene_changed
	await physics_frame
	_check_song(current_scene.player, 15)
	_check_song(current_scene.player, 16)
	_check_protection(current_scene.player)
	change_scene_to_file(preload("res://factory/save_slots.gd").DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p = current_scene.player
	var b = p.body
	b.primary_family = State.Binding.Family.LEATHER
	b.equip_binding(Slot, b.Binding.Kind.BELT,false,true)
	var belt = b.binding_at(Slot)
	belt.durability = 17
	b.nipple_rings = true
	check(b.binding_at(Outer) == belt and belt.has_lock and belt.durability == 17, "belt moved intact")
	check(b.active_effects.has(b.Status.Id.TINGLE),"passive")
	b.set_sensitivity(Slot,10)
	check(b.vibration_gain(1.0)==1.25 and b.decay_factor()==0.0 and b.sensitivity(Outer)==10,"sensitivity cap")
	b.set_sensitivity(Slot,0)
	check(b.vibration_gain(1.0)==1.0 and b.decay_factor()==1.0,"zero sensitivity")
	b.set_sensitivity(Slot,5)
	p.pleasure.value = 30.0
	p.pleasure.advance(6,0,b.decay_factor())
	check(is_equal_approx(p.pleasure.value,29),"final natural decay")
	b.motor.offset = 0
	b.motor.clip = 0
	check(p.escape.start(Slot,Method.UNTIE),"start untie")
	p._advance_vibration(0.05)
	check(not p.escape.target and b.motor.start_interrupt_cd > 0 and b.motor.light > 0 and p.motor_channels[Slot].playing,"start interrupts untie and plays")
	var ghost = current_scene.get_node("Overlay/Location").interruption
	check(ghost.visible and ghost.cause==p.Disruption.MOTOR,"startup snapshots an active action")
	ghost.clear()
	var copy := Motor.new(2)
	copy.restore(b.motor.snapshot())
	check(copy.snapshot()==b.motor.snapshot(),"snapshot")
	check(p.locked and not p.escape.start(Slot,Method.UNTIE), "startup pause blocks immediate retry")
	p.advance_condition(p.VIBRATION_PAUSE_SECONDS)
	check(p.escape.start(Slot,Method.UNTIE),"retry untie")
	p._motor_started(b.motor)
	check(p.escape.target != null and not p.locked,"startup cooldown")
	check(not ghost.visible,"motor cooldown has no break feedback")
	p.pleasure.lock_left = 1
	b.motor.start_interrupt_cd = 0
	p._motor_started(b.motor)
	check(p.pleasure.lock_left == 1 and p.escape.target != null and p.vibration_pause_left == 0.0,"climax immune")
	p.pleasure.lock_left = 0
	p.pleasure.value = 70
	var seed_value := 1
	while true:
		b.motor.rng.seed = seed_value
		if b.motor.rng.randf() < 0.1: break
		seed_value += 1
	b.motor.rng.seed = seed_value
	b.motor.start_interrupt_cd = 2
	p._vibration_pulse(3,Slot)
	check(p.escape.target == null and b.motor.pulse_interrupt_cd > 0 and p.locked,"high pulse independent")
	check(ghost.visible and ghost.cause==p.Disruption.MOTOR,"high pulse snapshots an interrupted action")
	ghost.clear()
	p.advance_condition(p.VIBRATION_PAUSE_SECONDS)
	check(not p.locked, "high pulse releases controls")
	p.pleasure.value = 0
	p.pleasure.apply_mark()
	b.set_sensitivity(Slot,10)
	check(p.escape.start(Slot,Method.UNTIE),"untie available")
	p.escape.advance(p.escape.duration + 0.01)
	check(not b.nipple_rings and b.binding_at(Slot)==belt and not b.is_worn(Outer) and belt.has_lock and belt.durability==17,"outer returns intact")
	check(is_equal_approx(p.pleasure.value,18.75) and not p.motor_channels[Slot].playing,"removal multipliers")
	check(not b.active_effects.has(b.Status.Id.TINGLE),"no stale passive")
	b.nipple_rings = true
	var motor = b.motor
	motor.switch_mode(Motor.Mode.LOW)
	motor.offset = 0
	motor.clip = 0
	p.marker.rotation = 0
	var at: Vector2 = p.global_position
	Input.action_press("move_north")
	p.advance_condition(0.01,true)
	check(p.locked and p.global_position == at and p.velocity == Vector2.ZERO, "held walk stops on trigger tick")
	var charge: float = motor.charge
	p.advance_condition(p.VIBRATION_PAUSE_SECONDS - 0.01,true)
	check(p.global_position == at and p.locked and motor.charge < charge and p.tethered_motion(0.01).is_zero_approx(), "pause holds motion but motor runs")
	p.advance_condition(0.01,true)
	Input.action_release("move_north")
	check(not p.locked and p.global_position.y < at.y, "held walk resumes without repress")
	p.step.begin(Vector2.UP, 4.0, 0.1, 0.2, 1.0, false)
	motor.start_interrupt_cd = 0
	p._motor_started(motor)
	p.advance_condition(0.1,true)
	check(p.step.active and p.step.phase == 0.0 and p.velocity.is_zero_approx(), "active step frozen")
	p.advance_condition(0.1,true)
	check(not p.step.active and p.step.phase == 1.0, "active step finishes after pause")
	b.equip_binding(&"wrist")
	b.nipple_rings = true
	check(not p.escape.can_untie(Slot),"hands needed")
	var panel = current_scene.get_node("Overlay/Location/BodyInspector")
	var sidebar = panel.get_parent().console
	sidebar._peek(true)
	panel._select(Slot)
	await process_frame
	check(panel.motor_label.visible and panel.ratings.visible and panel.ratings.percent == ceili(100.0*b.motor.charge/b.motor.capacity) and panel.ratings.rows.has("剩余电量") and not panel.motor_label.text.contains("电量") and not panel.struggle_meter.visible,"equipment charge readout")
	var original_charge: float = b.motor.charge
	for sample in [[100,5],[57,3],[40,2],[1,1],[0,0]]:
		b.motor.charge = b.motor.capacity * sample[0] / 100.0
		panel._motor_readout()
		check(panel.ratings.rows["剩余电量"] == sample[1] and panel.ratings.percent == sample[0], "live battery %d" % sample[0])
		check(panel.hud_charge.is_visible_in_tree() and panel.hud_charge.text == "%d%%" % sample[0], "HUD charge %d" % sample[0])
	b.motor.charge = original_charge
	panel._select(&"wrist")
	check(not panel.hud_charge.visible, "no HUD battery on a non-powered item")
	panel._select(Slot)
	panel._open()
	check(panel.ratings.is_visible_in_tree() and not panel.hud_charge.visible, "detail shows the battery only in ratings")
	panel._close()
	sidebar._peek(true)
	check(panel.hud_charge.is_visible_in_tree() and panel.hud_charge.text == "%d%%" % ceili(100.0*original_charge/b.motor.capacity), "HUD charge restored after detail")
	panel.motor_mode.item_selected.emit(3)
	check(b.motor.mode == 3, "whitebox mode picker")
	await _check_qte(p,seed_value)
	current_scene.get_node("Overlay/Location/PauseMenu")._return_to_title()
	await scene_changed
	await create_timer(0.45).timeout
	print("VIBRATION ",checks," checks ",errors," errors")
	quit(int(errors > 0))
