extends "res://tools/verify_crouch.gd"

const Upper := Actor.Body.Upper
# At strength and dexterity 5, with no leg restraints or support.
const CuffSpeed := 0.96 # Heavy cuffs reduce strength from five to four.
const SitSeconds := 0.94
const CrouchSeconds := SitSeconds * 0.5

func _gain(p: Actor, factor: float, label: String, stacked := false) -> void:
	var body := p.body
	var raw := Actor.FallBalance.raw_load(body.trait_of("arm_bound"), 0, body.impairment_sources, 0, 2.0 if stacked else 1.0)
	var load_factor := Actor.FallBalance.multiplier(raw, 5)
	var gain := 7.2 * load_factor * factor * (2.0 if stacked else 1.0)
	var seconds := CrouchSeconds * factor * (1.8 * 2.0 if stacked else 1.0)
	if body.is_worn(&"wrist"): seconds /= CuffSpeed
	p.stamina = p.stamina_limit
	p.balance.added = 3.0
	p.land_in_place()
	check(is_equal_approx(p.balance.added, 3.0 + gain), label + " landing adds only the new gain")
	check(is_equal_approx(duration(p, Pose.CROUCHING), seconds), label + " crouch time")
	check(is_equal_approx(p.balance.added, 3.0 + gain), label + " crouching neither adds nor clears")
	check(is_equal_approx(duration(p, Pose.STANDING), 2.0 * seconds), label + " rise time")
	check(is_equal_approx(p.balance.added, 3.0 + 2.0 * gain), label + " rising adds one landing")
	p.balance.clear()

func _postures(p: Actor) -> void:
	var seconds := SitSeconds * 1.25
	p.balance.added = 5.0
	var start := p.stamina
	p.set_posture(Pose.SITTING)
	p.advance_condition(seconds * 0.4, true)
	check(is_equal_approx(p.posture_progress, 0.4) and is_equal_approx(start - p.stamina, seconds * 0.4 * 2.5),
			"prayer: real progress, unchanged stamina per second")
	p.advance_condition(seconds * 0.6 - 0.001, true)
	check(p.posture == Pose.STANDING and p.posture_target == Pose.SITTING, "prayer: still standing just before deadline")
	p.advance_condition(0.001, true)
	check(p.posture == Pose.SITTING and p.posture_target < 0 and p.balance.added == 0.0, "prayer: sitting clears accumulation at deadline")
	p.apply_fitted_posture(Pose.CROUCHING, p.global_position)
	check(is_equal_approx(duration(p, Pose.SITTING), seconds * 0.5), "prayer: crouch to sitting")
	start = p.stamina
	p.set_posture(Pose.SUPINE)
	check(p.posture == Pose.SUPINE and p.posture_target < 0 and p.stamina == start, "prayer: lie down immediately")
	check(is_equal_approx(duration(p, Pose.SITTING), seconds * 1.6 * 2.2), "prayer: supine to sitting includes existing arm penalty")
	check(is_equal_approx(duration(p, Pose.STANDING), seconds * 2.0), "prayer: seated rise")
	p.apply_fitted_posture(Pose.SUPINE, p.global_position)
	check(p.posture == Pose.SUPINE and p.posture_target < 0, "prayer: forced posture stays immediate")
	check(is_equal_approx(duration(p, Pose.STANDING), seconds * 1.6), "prayer: direct rise")
	check(p.balance.added == 0.0 and p.action_time_factor() == 1.0, "prayer: no other rise gain or general action slowdown")

func _balance(p: Actor) -> void:
	p.land_in_place()
	var added := p.balance.added
	p.advance_condition(5.0)
	check(p.balance.added == added and p.fall_limit() == 200.0, "prayer: unchanged rest delay and limit")
	p.advance_condition(0.05)
	check(is_equal_approx(p.balance.added, added - 5.0), "prayer: decay remains half the gauge per second")
	p.balance.added = 199.0
	p.land_in_place()
	# Full arm restraint at dexterity 5 needs four directions, five if the bonus leaks into the QTE.
	check(p.balance.checking() and p.balance.sequence.size() == 4, "prayer: threshold keeps normal direction count")
	p.balance.clear()
	await refresh()

func _braced(p: Actor) -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = Height.LOW | Height.MEDIUM | Height.HIGH
	var surface := CollisionShape2D.new()
	surface.shape = RectangleShape2D.new()
	surface.shape.size = Vector2(2, 20)
	wall.add_child(surface)
	wall.position = p.position + Vector2(9, 0)
	current_scene.add_child(wall)
	await physics_frame
	await physics_frame
	check(p.has_back_support(), "prayer: wall fixture")
	p.balance.added = 5.0
	p.land_in_place()
	check(p.balance.added == 0.0, "prayer: supported landing clears accumulation")
	check(is_equal_approx(duration(p, Pose.CROUCHING), CrouchSeconds * 1.25 * 0.7), "prayer: brace still shortens posture")
	p.balance.added = 5.0
	duration(p, Pose.STANDING)
	check(p.balance.added == 0.0, "prayer: supported rise clears accumulation")
	wall.queue_free()
	await physics_frame
	await physics_frame

func _keep_rear(p: Actor, remaining: StringName) -> void:
	for point in Upper.BACK_SLOTS:
		if point != remaining: p.body.take_off(point)
	check(p.body.is_worn(remaining) and p.body.upper_back_method == Upper.Back.PRAYER, "prayer: one rear piece active")
	_gain(p, 1.25, "prayer: remaining " + remaining)

func _survivor(p: Actor) -> void:
	p.body.equip_binding(&"wrist", Actor.Body.Binding.Kind.HANDCUFFS)
	check(p.current_strength == 4, "prayer: cuff strength penalty")
	_keep_rear(p, Upper.WRIST_SLOT)
	p.set_posture(Pose.CROUCHING)
	p._advance_posture(CrouchSeconds * 1.25 * 0.25 / CuffSpeed)
	var saved := State.capture(current_scene)
	if not Save._can_restore(saved) or not Save.load_run(self, bytes_to_var(var_to_bytes(saved))):
		check(false, "prayer: restore mid-crouch")
		return
	await scene_changed
	p = current_scene.player
	var cuffs := p.body.binding_at(&"wrist")
	check(p.body.cuffed_wrist(p.body.binding_at(Upper.WRIST_SLOT)), "prayer: wrist rope and cuff both restored")
	check(p.body.upper_back_method == Upper.Back.PRAYER and p.posture_target == Pose.CROUCHING and
			is_equal_approx(p.posture_progress, 0.25), "prayer: saved wrist rope and progress")
	p._advance_posture(CrouchSeconds * 1.25 * 0.25 / CuffSpeed)
	check(is_equal_approx(p.posture_progress, 0.5), "prayer: resumed speed")
	check(p.body.take_off(Upper.WRIST_SLOT) and p.body.upper_rope != null and p.body.upper_back_method == -1 and
			p.body.binding_at(&"wrist") == cuffs and cuffs.has_lock, "prayer: front rope and locked cuff remain")
	p._advance_posture(CrouchSeconds * 0.5 / CuffSpeed + 0.000001)
	check(p.posture == Pose.CROUCHING, "prayer: last rear removal immediately restores normal speed")
	# The remaining cuff still impairs the hands. Only the upper arm counts towards the limb load.
	check(is_equal_approx(duration(p, Pose.STANDING), SitSeconds / CuffSpeed) and is_equal_approx(p.balance.added, 7.2 * 1.45 * 1.12),
			"prayer: cuff alone retains its strength penalty without prayer")
	check(p.body.unlock(&"wrist"), "prayer: expose front rope alone")
	_gain(p, 1.0, "prayer: front only")

func run() -> void:
	change_scene_to_file(Save.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p: Actor = current_scene.player
	p.strength = 5
	p.dexterity = 5
	p.build.points = Vector3i(5, 5, p.magic_proficiency)
	p.body.primary_family = Actor.Body.Binding.Family.LEATHER
	p.body.equip_binding(&"armbinder", Actor.Body.Binding.Kind.PRAYER_ARMBINDER)
	_gain(p, 1.25, "prayer: reinforced prayer sleeve")
	p.body.remove_binding(Actor.Body.Binding.JACKET_UPPER)
	_gain(p, 1.25, "prayer: removing arm belt leaves outer bag")
	check(p.body.take_off(&"armbinder"), "prayer: bag removal")
	_gain(p, 1.0, "prayer: inner sleeve")
	p.body.remove_binding(&"armbinder")
	p.body.primary_family = Actor.Body.Binding.Family.ROPE
	check(not p.has_back_support(), "prayer: unbraced fixture")
	_gain(p, 1.0, "prayer: bare")
	for back in [Upper.Back.STRAIGHT, Upper.Back.JAPANESE]:
		check(p.body.equip_upper_rope(Upper.Front.BOX, back), "prayer: fit comparison")
		_gain(p, 1.0, "prayer: other back %d" % back)
		p.body.remove_upper_rope()
	for point in [&"below_elbow", &"mid_forearm"]:
		check(p.body.equip_upper_rope(Upper.Front.BOX, Upper.Back.PRAYER), "prayer: fit box front")
		_keep_rear(p, point)
		p.body.remove_upper_rope()
	check(p.body.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.PRAYER, 4), "prayer: fit complete set")
	_gain(p, 1.25, "prayer: full")
	_postures(p)
	await _balance(p)
	await _braced(p)
	p.body.equip_binding(&"eyes")
	p.body.equip_binding(&"footwear")
	check(p.body.wearing_heels and p.body.trait_of("blinded") == 2, "prayer: stacked fixture")
	_gain(p, 1.25, "prayer: heels and blindfold", true)
	p.body.take_off(&"eyes")
	p.body.take_off(&"footwear")
	await _survivor(p)
	unload_current_scene()
	await create_timer(0.4).timeout
	print("PRAYER ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
