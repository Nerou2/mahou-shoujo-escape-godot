extends "res://pixel_top/furnishing.gd"

signal shifted(previous: Rect2)

var home: Vector2
var radius: float
var sprite: Sprite2D
var _kick_tween: Tween
var _query := PhysicsShapeQueryParameters2D.new()

func _ready() -> void:
	home = position
	var seat := CircleShape2D.new()
	radius = minf(extent.x, extent.y) * 0.5
	seat.radius = radius
	var collision := CollisionShape2D.new()
	collision.shape = seat
	add_child(collision)
	_query.shape = seat
	_query.collision_mask = Height.LOW
	_query.exclude = [get_rid()]
	_query.margin = 0.02

func interaction_label(_actor, _slot: int, _detail := true) -> String:
	return "坐下"

func overlaps_body(marker: CollisionShape2D) -> bool:
	return _query.shape.collide(global_transform, marker.shape, marker.global_transform)

func relocate(at: Vector2) -> void:
	if position == at: return
	var previous := survey_bounds()
	position = at
	force_update_transform()
	shifted.emit(previous)

func travel(motion: Vector2, offset := Vector2.ZERO) -> Vector2:
	if motion.is_zero_approx(): return Vector2.ZERO
	_query.transform = global_transform.translated(offset)
	_query.motion = motion
	var limit := get_world_2d().direct_space_state.cast_motion(_query)[0]
	return motion * limit

func push(motion: Vector2) -> void:
	relocate(position + travel(motion))

# Pull out of a recess before moving sideways. Sweep both legs separately so
# the stool can round the corner without cutting through the end of a shelf.
func clear_lane(origin: Vector2, axis: Vector2, hull: float) -> bool:
	var side := axis.orthogonal()
	var offset := side.dot(global_position-origin)
	if offset < 0: side = -side
	for depth in [0.0, radius, radius*2.0]:
		var lead := travel(-axis * float(depth))
		for lateral in [side,-side]:
			var shift := lead + travel(lateral*(radius+hull+absf(offset)+3.0),lead)
			if absf(offset+axis.orthogonal().dot(shift)) < radius+hull+0.5: continue
			_slide(shift,lead)
			return true
	return false

func kick(direction: Vector2, outward := Vector2.ZERO, pass_radius := 0.0) -> void:
	var forward := direction.normalized()
	if forward.is_zero_approx(): return
	# A pinned seat must slide clear of the jamb before it can deflect sideways.
	var lead := travel(forward * 14.0) if pass_radius<=0 and not outward.is_zero_approx() else Vector2.ZERO
	var turn := -0.7 if forward.cross(outward) < 0.0 else 0.7
	var best := Vector2.ZERO
	for angle in [turn, -turn, 0.0, 1.45, -1.45]:
		var step := lead + travel(forward.rotated(angle) * (28.0 - lead.length()), lead)
		# On the open floor, only move if the full hull can pass on its original line.
		if pass_radius>0 and absf(forward.cross(outward+step)) < radius+pass_radius: continue
		if step.length_squared() > best.length_squared(): best = step
		if best.length() >= 26.0: break
	if best.length() < 0.05: return
	_slide(best,lead)

func _slide(best: Vector2, lead: Vector2) -> void:
	relocate(position + best)
	if _kick_tween: _kick_tween.kill()
	sprite.position -= best
	_kick_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if not lead.is_zero_approx():
		_kick_tween.tween_property(sprite, "position", lead - best, 0.06)
	_kick_tween.tween_property(sprite, "position", Vector2.ZERO, 0.10)
