extends "res://tools/verify_pickups.gd"

const Slots := preload("res://factory/save_slots.gd")
const Actor := preload("res://player/player.gd")
const Tick := 1.0 / 60.0

func key_tap(key: Key) -> void:
	press(key)
	press(key,false)

func check_approach(stage, p: Actor) -> void:
	var spring = stage.mana_springs.front()
	var origin: Vector2 = spring.global_position
	spring.global_position = p.global_position + Vector2.RIGHT * (spring.REACH + 1.0)
	p.mana = 10.0
	p.marker.rotation = PI * 0.5
	stage._item_area = Rect2()
	p.velocity = Vector2.ZERO
	press(KEY_D)
	press(KEY_E)
	check(not stage.channel and stage._approach_left > 0.0, "first direction tick arms interaction")
	press(KEY_SHIFT)
	press(KEY_W)
	stage._physics_process(Tick)
	check(not stage.channel and stage._approach_left > 0.0, "turn and sprint keep pending reach without extending range")
	press(KEY_W,false)
	press(KEY_SHIFT,false)
	spring.global_position.x -= 3.0
	stage._physics_process(Tick)
	check(stage.channel == spring, "held E enters reach once")
	press(KEY_E,false)
	stage._cancel_hold()
	spring.global_position.x += 3.0
	press(KEY_E)
	press(KEY_D,false)
	var prior := p.inventory.selected
	key_tap(KEY_TAB)
	check(p.inventory.selected != prior and stage._approach_left == 0.0, "Tab supersedes E even when the inventory consumes the event")
	spring.global_position.x -= 3.0
	stage._physics_process(Tick)
	press(KEY_E,false)
	check(not stage.channel, "slot change cancels approach")
	spring.global_position.x += 3.0
	press(KEY_D)
	key_tap(KEY_E)
	spring.global_position.x -= 3.0
	stage._physics_process(Tick)
	press(KEY_D,false)
	check(not stage.channel and stage._approach_left == 0.0, "releasing E discards an empty reach")
	spring.global_position = origin
	stage._item_area = Rect2()

func check_strikes(p: Actor, bar) -> void:
	var moves = p.techniques
	var attacks := []
	moves.strike.connect(func(move, _direction, _reach, _heights, _damage): attacks.append(move))
	p.stamina = p.stamina_limit
	p.step.begin(Vector2.LEFT,1.0,0.1,0.3,3.0,false)
	var before := p.stamina
	key_tap(KEY_K)
	for i in 7: p.advance_condition(Tick,true)
	bar._refresh()
	check(bar.kick_pending.is_visible_in_tree() and not bar.punch_pending.visible, "only the pending kick is marked")
	check(not p.step.active and attacks.is_empty() and is_equal_approx(before - p.stamina,3.0), "jump pays only its landing cost")
	p.advance_condition(Tick,true)
	bar._refresh()
	check(not bar.kick_pending.visible, "strike clears its border")
	check(attacks == [moves.Move.KICK] and is_equal_approx(before-p.stamina,3.0+moves.KICK_COST), "late kick fires once on first free tick")
	for i in 24: p.advance_condition(Tick,true)
	attacks.clear()
	p.step.begin(Vector2.LEFT,1.0,0.075,0.3,2.0,false)
	bar._refresh()
	check(not bar.punch.disabled, "late punch accepts touch")
	tap(bar.punch)
	bar._refresh()
	check(bar.punch_pending.is_visible_in_tree() and bar.punch_pending.mouse_filter == Control.MOUSE_FILTER_IGNORE, "pending punch feedback leaves touch controls active")
	for i in 15: p.advance_condition(Tick,true)
	check(attacks == [moves.Move.PUNCH], "one touch follows the landing")
	attacks.clear()
	moves.kick_left = 0.0
	p.step.begin(Vector2.LEFT,1.0,0.1,0.3,3.0,false)
	key_tap(KEY_K)
	p.advance_condition(Tick,true)
	paused = true
	paused = false
	for i in 10: p.advance_condition(Tick,true)
	bar._refresh()
	check(attacks.is_empty() and not bar.kick_pending.visible, "pause drops landing input and feedback")
	p.step.begin(Vector2.LEFT,1.0,0.24,0.3,0.0,false)
	key_tap(KEY_K)
	for i in 18: p.advance_condition(Tick,true)
	check(attacks.is_empty(), "a delayed landing cannot revive an expired tap")
	p.stamina = moves.KICK_COST + 1
	p.step.begin(Vector2.LEFT,1.0,0.1,0.3,3.0,false)
	key_tap(KEY_K)
	for i in 12: p.advance_condition(Tick,true)
	check(attacks.is_empty() and p.stamina < moves.KICK_COST, "landing cost rechecked before kick")
	p.stamina = p.stamina_limit
	p._interrupt_movement()
	p.balance.clear()

func check_bolts(p: Actor, magic) -> void:
	var shots := []
	var meter = magic.readouts[p.BOLT]
	p.bolt_fired.connect(func(_dir,_target,charge,_damage): shots.append(charge))
	p.magic_proficiency = 10
	p.mana = 80.0
	p.mana_stored = 0.0
	p.mana_clock = 0.0
	var before := p.mana
	var cost: float = p.BOLT.mana_cost
	var key: String = p.BOLT.id
	p._start_cooldown(key,0.30)
	magic._process(Tick)
	key_tap(KEY_L)
	p.advance_condition(0.18,true)
	magic._process(Tick)
	check(not magic.bolt.disabled, "bolt becomes tappable inside the cooldown window")
	p.advance_condition(0.13,true)
	check(shots.is_empty() and p.mana == before, "distant taps do not queue")
	p._start_cooldown(key,0.12)
	key_tap(KEY_L)
	key_tap(KEY_L)
	p.advance_condition(0.09,true)
	magic._process(Tick)
	check(magic.bolt_pending.is_visible_in_tree() and magic.bolt_pending.size.is_equal_approx(magic.bolt.size), "accepted input highlights the whole spell slot")
	check(not p.casting and shots.is_empty() and p.mana == before, "waiting bolt costs nothing")
	p.advance_condition(0.04,true)
	magic._process(Tick)
	check(not magic.bolt_pending.visible, "firing removes the spell highlight")
	check(shots == [0.0] and p.mana == before-cost and p.cooldown_left(p.BOLT) > 0.0, "quick tap pays once at readiness")
	p._advance_cooldowns(1.0)
	p._start_cooldown(key,0.10)
	magic._process(Tick)
	# The debug loadout can have more spells than numbered shortcuts.
	if magic.bolt.get_index() >= magic.Keys.spell_codes.size():
		magic.actions.move_child(magic.bolt,1)
		magic._number_slots()
	var bolt_key: Key = magic.Keys.spell_codes[magic.bolt.get_index()]
	press(bolt_key)
	key_tap(KEY_L)
	p.advance_condition(0.12,true)
	check(p.casting == p.BOLT and is_zero_approx(p.bolt_charge), "held digit keeps ownership and starts charging only at readiness")
	magic._process(Tick)
	check(meter.last_clock.y == meter.Phase.CHARGE and meter.cast_fill == 0 and not meter.clock.visible, "instant held bolt starts with empty ring")
	p.advance_condition(0.09,true)
	magic._process(Tick)
	check(is_equal_approx(meter.cast_fill,p.bolt_charge) and meter.cast_fill > 0 and meter.cast_fill < 1, "charge follows shot strength")
	press(bolt_key,false)
	magic._process(Tick)
	check(meter.cast_fill == 0 and meter.cooldown_fraction > 0 and meter.clock.visible, "release replaces charge with cooldown")
	check(shots.size() == 2 and shots.back() > 0.0 and p.mana == before-cost*2, "held digit release fires the charged shot")
	p._advance_cooldowns(1.0)
	p._start_cooldown(key,0.08)
	magic._process(Tick)
	tap(magic.bolt)
	p.advance_condition(0.09,true)
	check(shots.size() == 3 and shots.back() == 0.0, "tap the spell bar during late cooldown")
	p._advance_cooldowns(1.0)
	magic._process(Tick)
	var at: Vector2 = magic.bolt.get_global_rect().get_center()
	finger(0,at,true)
	finger(0,at,false,true)
	p.advance_condition(Tick,true)
	check(shots.size() == 3 and not p.casting, "canceled touch cannot start a spell")
	p._start_cooldown(key,0.10)
	for down in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_RIGHT
		mouse.position = Vector2(335,340)
		mouse.pressed = down
		root.push_input(mouse)
	p.advance_condition(0.11,true)
	check(shots.size() == 4 and shots.back() == 0.0, "right click follows the same tap window")
	p._advance_cooldowns(1.0)
	p._start_cooldown(key,0.11)
	before = p.mana
	key_tap(KEY_L)
	paused = true
	paused = false
	p.advance_condition(0.13,true)
	check(p.mana == before and not p.casting, "pause clears pending shots")
	p._start_cooldown(key,0.12)
	key_tap(KEY_L)
	p.mana = 1.0
	p.advance_condition(0.13,true)
	p.mana = before
	p.advance_condition(Tick,true)
	check(p.mana == before and not p.casting, "lost mana invalidates the shot")
	p._start_cooldown(key,0.11)
	key_tap(KEY_L)
	p.set_posture(p.Posture.CROUCHING)
	p.advance_condition(0.12,true)
	p.set_posture(p.Posture.STANDING)
	p.advance_condition(Tick,true)
	check(not p.casting and p.mana == before, "posture change drops the shot")
	p.magic_proficiency = 0
	p._start_cooldown(key,0.08)
	key_tap(KEY_L)
	p.advance_condition(0.09,true)
	check(p.casting == p.BOLT and is_zero_approx(p.cast_progress) and p.mana == before-cost, "a queued tap still needs the normal chant")
	magic._process(Tick)
	check(meter.last_clock.y == meter.Phase.CAST and meter.clock.visible, "normal bolt begins with chant")
	p.cancel_cast()
	magic._process(Tick)
	check(meter.last_clock.y == meter.Phase.READY and meter.cast_fill == 0, "cancel clears chant")
	p.marker.global_rotation=0
	p.press_bolt(&"test")
	Input.action_press("move_east")
	p._advance_cast(0.0)
	Input.action_release("move_east")
	check(p.bolt_aim.is_equal_approx(Vector2.RIGHT),"steer bolt through right edge")
	p.set_touch_axis(Vector2(-1,1).normalized(),false)
	p._advance_cast(0.0)
	p.set_touch_axis(Vector2.ZERO,false)
	check(p.bolt_aim.is_equal_approx(Vector2.LEFT),"touch rear diagonal clamped to left edge")
	var chant := p.cast_windup_seconds(p.BOLT)
	p.advance_condition(chant * .5,true)
	magic._process(Tick)
	check(meter.last_clock.y == meter.Phase.CAST and is_equal_approx(meter.cast_fill,.5), "chant uses its own full scale")
	p.advance_condition(chant * .5,true)
	magic._process(Tick)
	check(meter.last_clock.y == meter.Phase.CHARGE and is_zero_approx(meter.cast_fill), "normal charge starts from zero")
	p.advance_condition(p.cast_seconds(p.BOLT)*p.BOLT.charge_casts + .1,true)
	magic._process(Tick)
	check(meter.cast_fill == 1 and not meter.clock.visible and p.casting == p.BOLT, "full ring waits for release")
	p.cancel_cast()
	magic._process(Tick)
	check(meter.cast_fill == 0 and meter.last_clock.y == meter.Phase.READY, "cancel clears full ring")
	check(p.bolt_aim.is_zero_approx(),"cancel clears manual direction")
	var fired := []
	p.bolt_fired.connect(func(dir,_target,_charge,_damage): fired.append(dir))
	p.magic_proficiency=10
	p.mana=80
	p.marker.global_rotation=0
	p.press_bolt(&"aim_test")
	Input.action_press("move_east")
	p._advance_cast(Tick)
	Input.action_release("move_east")
	p.release_bolt(&"aim_test")
	check(fired.size()==1 and fired[0].is_equal_approx(Vector2.RIGHT),"release fires along retained aim")
	p._advance_cooldowns(1.0)
	p.press_bolt(&"")
	check(fired.size()==2 and fired[1].is_equal_approx(Vector2.UP),"next shot uses facing again")
	var damage_samples := []
	p.bolt_fired.connect(func(_dir,_target,_charge,damage): damage_samples.append(damage))
	var saved_skills := p.build.skills
	var expected := [[4,8,12],[5,10,15],[6,12,18],[6,12,18]]
	for rank in 4:
		p.build.skills = {&"bolt_mastery":rank} if rank else {}
		damage_samples.clear()
		fired.clear()
		for fraction in [0.0,0.5,1.0]:
			p._advance_cooldowns(1.0)
			p.press_bolt(&"bolt_button")
			if fraction == 0.0: Input.action_press("move_south")
			if fraction == 0.5: p.aim_touch_bolt(Vector2(-0.5,0.5))
			p._advance_cast(p.cast_seconds(p.BOLT) * p.BOLT.charge_casts * fraction)
			Input.action_release("move_south")
			p.release_bolt(&"bolt_button")
		check(damage_samples == expected[rank], "bolt damage at rank %d: " % rank + str(damage_samples))
		check(fired.size() == 3 and fired[0].is_equal_approx(Vector2.DOWN if rank == 3 else Vector2.UP), "bolt rear keyboard aim at rank %d" % rank)
		check(fired.size() == 3 and fired[1].is_equal_approx(Vector2(-1,1).normalized() if rank == 3 else Vector2.LEFT), "bolt touch angle at rank %d" % rank)
		check(fired.size() == 3 and fired[2].is_equal_approx(Vector2.UP), "bolt resets after aiming at rank %d" % rank)
	p.build.skills = saved_skills

func run() -> void:
	root.size = Vector2i(1280,800)
	await process_frame
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var p: Actor = stage.player
	stage.set_physics_process(false)
	p.set_physics_process(false)
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	await refresh()
	var hud = stage.get_node("Overlay/Location")
	check_approach(stage,p)
	check_strikes(p,hud.get_node("TechniqueBar"))
	check_bolts(p,hud.get_node("MagicHUD"))
	unload_current_scene()
	await create_timer(0.5).timeout
	print("ACTION TIMING ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
