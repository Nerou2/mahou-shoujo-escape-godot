extends RefCounted

var active := false
var cooldown := 0.0
var phase := 0.0
var moving_seconds := 0.0
var _direction := Vector2.ZERO
var _distance := 0.0
var _travelled := 0.0
var _cost := 0.0
var _duration := 0.0
var _grounded := false

func begin(direction: Vector2, distance: float, duration: float, interval: float, cost: float, grounded: bool) -> void:
	_direction = direction
	_distance = distance
	_travelled = 0.0
	_cost = cost
	_duration = duration
	_grounded = grounded
	phase = 0.0
	# Carry fractional ticks across repeated grounded steps to preserve average speed.
	cooldown = interval + (minf(0.0, cooldown) if grounded else 0.0)
	active = true

func grounded_cost_so_far() -> float:
	return _cost * clampf(_travelled / _distance, 0.0, 1.0) if _grounded and _distance > 0.0 else 0.0

func collide(actor: CharacterBody2D, motion: Vector2) -> bool:
	var hit := actor.move_and_collide(motion)
	if not hit:
		return false
	if not active or not _grounded or not hit.get_collider() is StaticBody2D:
		return true
	# Use only the unspent tangent. A head-on push or second wall ends this step.
	var normal := hit.get_normal()
	if absf(normal.dot(_direction)) > cos(PI / 6.0):
		return true
	var along := hit.get_remainder().slide(normal)
	if along.is_zero_approx():
		return true
	return actor.move_and_collide(along) != null

func advance(actor: CharacterBody2D, delta: float) -> float:
	moving_seconds = 0.0
	# Sample the current pace even mid-step, including the gap before the next step.
	var travel_delta: float = delta * actor.cast_move_factor
	var probe := _direction * (_distance * travel_delta / maxf(travel_delta, _duration))
	var elapsed: float = travel_delta * actor.door_motion_factor(probe)
	cooldown -= elapsed
	if not active:
		return 0.0
	var next_phase := minf(1.0, phase + elapsed / _duration)
	# Six 60 Hz ticks can leave a 0.1 s hop one rounding unit short of landing.
	if is_equal_approx(next_phase, 1.0): next_phase = 1.0
	var motion := _direction * (_distance * (next_phase - phase))
	var start := actor.position
	var blocked: bool = actor.perform_motion(motion)
	var actual := actor.position - start
	var forward := actual.dot(_direction)
	var travelled := actual.length() if _grounded and forward > 0.0 else forward
	# World positions are single precision. Use the phase clock for a free hop,
	# and the shortened travel only if a collision stopped it early.
	if not _grounded and forward > 0.001 and elapsed > 0.0 and _distance > 0.0:
		var flown := next_phase - phase
		if blocked: flown = minf(flown, forward / _distance)
		moving_seconds = delta * minf(1.0, flown * _duration / elapsed)
	_travelled += clampf(travelled, 0.0, motion.length())
	actor.velocity = actual / delta
	phase = next_phase
	if phase < 1.0 and not blocked:
		return 0.0
	active = false
	if blocked and _travelled < 0.001:
		return 0.0
	if _grounded and _travelled < _distance - 0.001:
		return grounded_cost_so_far()
	return _cost
