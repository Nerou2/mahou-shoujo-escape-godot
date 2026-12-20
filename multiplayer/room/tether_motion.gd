extends RefCounted

# Local follower only. The leader's samples are already smoothed by
# RemoteMotion. Slack and corners use the same path length as robot towing.
const SLACK = 32.
const MAX_SPEED = 250.
const MAX_POINTS = 48
var trail = PackedVector2Array()
var bearing = 0.
var facing = false


func clear():
	trail.clear()
	facing = false


func _trace(player, at: Vector2, anchor: Vector2):
	if trail.size() < 2 or not player.test_move(player.global_transform, anchor - at):
		trail.resize(2)
		trail[0] = at
		trail[1] = anchor
		return
	trail[0] = at
	# Retain the last reachable corner instead of cutting diagonally through
	# a wall. Sample the hidden leg at intervals, with a live endpoint.
	if not trail[-1].is_equal_approx(anchor):
		if trail.size() == 2 or trail[-2].distance_squared_to(trail[-1]) >= 9.:
			if trail.size() >= MAX_POINTS:
				trail.remove_at(2)
			trail.append(anchor)
		else:
			trail[-1] = anchor
	# Progress can shorten the route as the current pose clears a doorway.
	for i in range(trail.size() - 2, 1, -1):
		if not player.test_move(player.global_transform, trail[i] - at):
			trail = trail.slice(i - 1)
			trail[0] = at
			break
	while trail.size() > 2 and at.distance_squared_to(trail[1]) < 1.:
		trail.remove_at(1)


func _face(player, direction: Vector2, dt: float):
	# An active player retains steering and turning priority.
	if player.posture_target >= 0 or player.step.active or player.escape.target:
		return
	if not player.velocity.is_zero_approx() or player._pointer_moves_player():
		return
	if not player.movement_stick().is_zero_approx():
		return
	if not Input.get_vector("move_west", "move_east", "move_north", "move_south").is_zero_approx():
		return
	var marker = player.marker
	var heading = rotate_toward(
		marker.global_rotation, direction.angle() + PI * .5, deg_to_rad(player.turn_speed_degrees) * dt
	)
	if is_equal_approx(heading, marker.global_rotation):
		return
	# The sitting and prone colliders are elliptical. Never turn through
	# furniture, recenter the body, or change the pose to force a fit.
	var center = marker.turn_center(player.posture, heading, false)
	if not center.is_finite() or not player.support_allows_pose(center, heading, player.posture):
		return
	marker.global_rotation = heading
	marker.force_update_transform()


# Small staggered rows behind the parent. All coordinates are in world
# units so the same formation works in a house and in the factory.
func _offset(lane, count, angle, dt):
	if not facing:
		bearing = angle
		facing = true
	bearing = rotate_toward(bearing, angle, 4. * dt)
	var row = int(lane / 3)
	var width = mini(3, count - row * 3)
	var lateral = (lane % 3 - (width - 1) * .5) * 22.
	return Vector2(lateral, SLACK + row * 19.).rotated(bearing)


func follow(player, anchor: Vector2, dt: float, lane = -1, count = 0, angle = 0.) -> void:
	if dt <= 0. or not anchor.is_finite():
		return
	var at: Vector2 = player.global_position
	_trace(player, at, anchor)
	if player.zipper_hook:
		return
	var excess = -SLACK
	for i in range(1, trail.size()):
		excess += trail[i - 1].distance_to(trail[i])
	var leg: Vector2 = trail[1] - at
	if count > 1 and lane >= 0 and trail.size() == 2:
		var target = anchor + _offset(lane, count, angle, dt)
		# Fold back onto the ordinary trail at walls and narrow doors. Preserve
		# the player's steering when they move inside the available slack.
		var goal = target - at
		if (
			(excess > 0. or player.velocity.is_zero_approx())
			and not player.test_move(player.global_transform, goal)
		):
			leg = goal
			excess = goal.length()
	else:
		facing = false
	if excess < .03:
		return
	_face(player, leg, dt)
	# Settle gently when the leader stops. A delayed packet may tighten the
	# tether, but must never warp the follower or bypass collision checks.
	var pull = minf(MAX_SPEED * dt, maxf(excess - 12., excess * (1. - exp(-14. * dt))))
	var motion = leg.limit_length(pull)
	var previous: Vector2 = player.velocity
	# perform_motion(slide=true) consumes velocity via move_and_slide().
	player.velocity = motion / dt
	player.perform_motion(motion, true)
	player.velocity = previous
	trail[0] = player.global_position
