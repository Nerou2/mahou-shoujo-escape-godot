extends "res://player/player.gd"
const NetSpell = preload("res://player/spell.gd")


func cast_spell(
	spell: Resource,
	point: StringName = &"",
	fixture: Node2D = null,
	held_by: StringName = &"",
	location: Vector2 = Vector2.INF
) -> NetSpell.Result:
	if room_down or chat_active or shadow_play:
		return NetSpell.Result.NO_METHOD
	# The native teleport selects rooms in the single-player factory.
	if (
		spell
		and (
			spell.resource_path.get_file()
			in [
				"muscle_spell.tres",
				"unlock_spell.tres",
				"remote_spell.tres",
				"blade_spell.tres",
				"teleport_spell.tres"
			]
		)
	):
		return NetSpell.Result.NO_METHOD
	return super.cast_spell(spell, point, fixture, held_by, location)


var lead_control
var room_down = false
var chat_active = false
var shadow_play = false
var wolf_walk_only = false
var shadow_crawling = false
var after_controls = false
var _crawl_phase = 0.
const CRAWL_SPEED = 0.52
const WOLF_CRAWL_SPEED = 0.36
const WOLF_WALK_SPEED = 0.9
const CRAWL_DISTANCE = 1200.
const RECOVERY_RATE = 1.8


func recover_stamina(delta: float) -> void:
	super.recover_stamina(delta * RECOVERY_RATE)


func recover_from_furniture(seconds: float) -> void:
	super.recover_stamina(seconds)


func _input(event: InputEvent) -> void:
	if not room_down and not chat_active:
		super._input(event)


func can_request_posture(value: Posture) -> bool:
	return not shadow_play and super.can_request_posture(value)


func _physics_process(delta: float) -> void:
	if room_down or chat_active:
		velocity = Vector2.ZERO
		if is_instance_valid(lead_control) and not shadow_play:
			lead_control.pull(self, delta)
		return
	if shadow_play:
		techniques.cancel_input()
		if shadow_crawling:
			_crawl(delta)
			return
	super._physics_process(delta)
	if is_instance_valid(lead_control) and not shadow_play:
		lead_control.pull(self, delta)


# Wolf rounds use one slower pace for keyboard, mouse and touch. Other
# competitive modes keep the previous exhausted-only speed limit.
func _update_motion(delta: float) -> void:
	if not shadow_play or shadow_crawling or (not wolf_walk_only and not exhausted) or posture != Posture.STANDING:
		super._update_motion(delta)
		return
	velocity = Vector2.ZERO
	var keys = Input.get_vector("move_west", "move_east", "move_north", "move_south")
	var pace = movement_speed(true, base_move_speed()) * (WOLF_WALK_SPEED if wolf_walk_only else 1.0)
	var requested = _requested_velocity(pace, delta, keys, movement_stick())
	if requested.is_zero_approx():
		_rest(delta)
		return
	if wolf_walk_only:
		# Both round poses use a circular footprint. Face the input immediately
		# without making movement wait for the old pivot or rotating the camera.
		marker.rotation = wrapf(requested.angle() + PI * .5, -PI, PI)
		velocity = requested.limit_length(pace)
	else:
		var heading = requested.angle() + PI * .5
		var turn = rotate_toward(marker.rotation, heading, deg_to_rad(turn_speed_degrees) * delta)
		var pivot = marker.turn_center(posture, global_rotation + turn, true)
		if pivot != Vector2.INF and support_allows_pose(pivot, global_rotation + turn, posture):
			global_position = pivot
			marker.rotation = turn
			marker.force_update_transform()
		velocity = requested * clampf(cos(angle_difference(marker.rotation, heading)), 0., 1.)
	velocity *= door_motion_factor(velocity * delta)
	var start = global_position
	perform_motion(velocity * delta, true)
	var distance = global_position.distance_to(start)
	if distance > .01:
		walked.emit(distance, delta)
	if _can_rest():
		recover_stamina(delta)


func enter_crawl() -> void:
	shadow_crawling = true
	_crawl_phase = 0.
	apply_fitted_posture(Posture.SUPINE, global_position)
	# Keep a round collider for narrow house doorways. The rendered pose and
	# replicated posture remain prone, independent of the collision shape.
	marker.use_pose(Posture.STANDING)
	marker.queue_redraw()


func _crawl(delta: float) -> void:
	velocity = Vector2.ZERO
	posture_just_changed = false
	pleasure.advance(delta, body.restraint_count, body.decay_factor())
	if after_controls or wolf_walk_only:
		_advance_vibration(delta)
	if pleasure.lock_left > 0.:
		return
	if stamina < stamina_limit:
		recover_stamina(delta)
	var keys = Input.get_vector("move_west", "move_east", "move_north", "move_south")
	var pace = (
		speed * (WOLF_CRAWL_SPEED if wolf_walk_only else CRAWL_SPEED) * (.5 if pleasure.after_left > 0. else 1.)
	)
	# Short reach-and-pull cycles instead of standing hops. Keyboard, controller,
	# mouse steering and the native touch stick all use the same movement path.
	var desired = _requested_velocity(pace * (1. + .20 * cos(_crawl_phase)), delta, keys, movement_stick())
	if desired.is_zero_approx():
		return
	if wolf_walk_only:
		marker.rotation = wrapf(desired.angle() + PI * .5, -PI, PI)
		velocity = desired
	else:
		marker.rotation = rotate_toward(marker.rotation, desired.angle() + PI * .5, TAU * delta)
		velocity = desired * maxf(0., Vector2.UP.rotated(marker.rotation).dot(desired.normalized()))
	var start = global_position
	perform_motion(velocity * delta, true)
	var distance = minf(start.distance_to(global_position), velocity.length() * delta)
	if distance <= .0001:
		return
	_crawl_phase = fmod(_crawl_phase + distance * TAU / 16., TAU)
	walked.emit(distance, delta)
	# Only distance actually crawled counts. Teleports, held input against a
	# wall, meetings and idle time must never advance this meter.
	pleasure.gain(distance * pleasure.maximum / CRAWL_DISTANCE)


# The original player still computes posture, step mode, immobility and fall gains.
var net_stride_relief = 0.0
var net_balance_relief = 0.0


func base_move_speed() -> float:
	return super.base_move_speed() * (1.0 + net_stride_relief)


func fall_limit() -> float:
	return super.fall_limit() * (1.0 + net_balance_relief)


func has_back_support() -> bool:
	# A wardrobe hook holds the player while pulling the front or rear tab.
	if is_instance_valid(zipper_hook) and zipper_hook.has_method("in_trial"):
		return true
	return super.has_back_support()
