@tool
extends "res://factory/openable.gd"

const Stool := preload("res://pixel_top/stool.gd")
const FloorPlan := preload("res://factory/floor.gd")
const DoorArt := preload("res://factory/art/slide_panel.webp")
const KnobArt := preload("res://factory/art/round_knob.png")
const Footprints := preload("res://factory/art/prop_footprints.tres")
const MAX_ANGLE := deg_to_rad(120.0)
const OPEN_ANGLE := deg_to_rad(75.0)
const ANGLE_STEP := deg_to_rad(2.0)

# The pin sits toward the corridor face of the jamb so the leaf can swing clear.
var hinge := Vector2(15.3, 5.6)
var leaf_size := Vector2(32.45, 3.4)
var handle_center := Vector2(-27.7, 2.9)
var leaf_art := DoorArt
var blocked_by: Stool
var angle := 0.0
var _start_angle := 0.0
var _leaf: StaticBody2D
var _query := PhysicsShapeQueryParameters2D.new()

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_leaf = StaticBody2D.new()
	_leaf.collision_layer = collision_layer
	_leaf.name = "HingedPanel"
	add_child(_leaf)
	var panel := CollisionShape2D.new()
	panel.shape = Footprints.shape_for(leaf_art, leaf_size)
	_leaf.add_child(panel)
	_leaf.transform = _panel_transform(0.0)
	_query.shape = panel.shape
	_query.collision_mask = DOOR_SWEEP_MASK

func panel_pose() -> Transform2D:
	return global_transform * _panel_transform(angle)

func sight_leaf() -> PackedVector2Array:
	if breached:
		return global_transform * SightShapes.rectangle(Rect2(hinge - Vector2.ONE, Vector2.ONE * 2))
	return panel_pose() * SightShapes.rectangle(Rect2(-leaf_size * 0.5, leaf_size))

func sight_solids() -> Array[PackedVector2Array]:
	var solids: Array[PackedVector2Array] = [sight_leaf()]
	# The stop and hinge fill the small clearance between the closed leaf and jambs.
	var half_opening := (FloorPlan.CELL - FloorPlan.WALL) * 0.5
	var left_end := hinge.x - leaf_size.x
	var top := hinge.y - 0.5 * leaf_size.y
	for trim in [Rect2(-half_opening, top, left_end + half_opening, leaf_size.y), Rect2(hinge.x, top, half_opening - hinge.x, leaf_size.y)]:
		if trim.has_area():
			solids.append(global_transform * SightShapes.rectangle(trim))
	return solids

func map_pointer_bounds() -> Rect2:
	# Include the full sweep, even between an input event and the next survey update.
	var radius := maxf(leaf_size.length(), handle_center.length())
	var sweep := Rect2(hinge, Vector2.ZERO).grow(radius)
	return (global_transform * sweep).grow(HANDLE_HIT_RADIUS)

func survey_bounds() -> Rect2:
	if breached: return SightShapes.bounds(sight_leaf())
	var bounds := panel_pose() * Rect2(-leaf_size * 0.5, leaf_size)
	if double_sided_handle:
		bounds = bounds.merge(Rect2(interaction_point(-1) - Vector2(2.7,2.7), Vector2(5.4,5.4)))
	return bounds.merge(Rect2(interaction_point() - Vector2(2.7,2.7), Vector2(5.4,5.4)))

func _arm(a: float) -> Vector2:
	return Vector2(-cos(a), sin(a))

func _panel_transform(a: float) -> Transform2D:
	return Transform2D(-a, hinge + _arm(a) * (leaf_size.x * 0.5))

func interaction_point(side := 1) -> Vector2:
	return to_global(hinge + (handle_center * Vector2(1, side)).rotated(-angle))

func face_normal() -> Vector2:
	return Vector2(sin(angle), cos(angle)).rotated(global_rotation)

func contains_pointer(point: Vector2) -> bool:
	if breached: return survey_bounds().has_point(point)
	if super(point) or points_at_handle(point):
		return true
	var local := _panel_transform(angle).affine_inverse() * to_local(point)
	return absf(local.x) <= leaf_size.x * 0.5 + 1.5 and absf(local.y) <= leaf_size.y * 0.5 + 2.0

func blocks_seat(point: Vector2, radius: float) -> bool:
	if breached: return false
	# Check the whole swing, including a wedge before the door has tried to close.
	var offset := to_local(point) - hinge
	var sweep := wrapf(offset.angle_to(Vector2.LEFT), MAX_ANGLE * 0.5 - PI, MAX_ANGLE * 0.5 + PI)
	return panel_distance(point, clampf(sweep, 0.0, MAX_ANGLE)) < radius

func panel_distance(point: Vector2, at_angle := angle) -> float:
	if breached: return point.distance_to(to_global(hinge))
	var local := _panel_transform(at_angle).affine_inverse() * to_local(point)
	var half_size := leaf_size * 0.5
	return local.distance_to(local.clamp(-half_size, half_size))

func _gripped_panel() -> PhysicsBody2D:
	return _leaf

func _start_pull() -> void:
	_start_angle = angle

func break_panel() -> void:
	release_grip()
	has_lock = false
	set_leaf_state(MAX_ANGLE, true)
	opened = true
	lock_changed.emit()

func set_leaf_state(at_angle: float, broken: bool) -> void:
	# Keep the saved angle, but never pin a player behind a broken leaf.
	if breached != broken:
		breached = broken
		has_handle = not broken
		_leaf.collision_layer = 0 if broken else collision_layer
		_leaf.collision_mask = 0 if broken else 1
	angle = at_angle
	_leaf.transform = _panel_transform(angle)
	_leaf.force_update_transform()
	panel_moved.emit()
	queue_redraw()

func repair_panel() -> bool:
	# Refit directly in the frame only once the threshold is clear.
	_query.exclude = [get_rid(), _leaf.get_rid()]
	_query.transform = global_transform * _panel_transform(0.0)
	if not get_world_2d().direct_space_state.intersect_shape(_query, 1).is_empty(): return false
	set_leaf_state(0.0, false)
	opened = false
	return true

func is_closed() -> bool:
	return is_zero_approx(angle)

func open_for_enemy(actor: Actor, escorting := false, pressing := false) -> bool:
	if is_gripped():
		return false
	_turn_to(MAX_ANGLE, actor if escorting else null, true)
	# A pursuer only needs a passable gap. Keep the same wall and furniture
	# sweeps as the escort, without breaking a separate grip or seat.
	if pressing and not opened and not actor.grip_owner() and not actor.on_stool and not actor.being_escorted:
		_turn_to(minf(angle + ANGLE_STEP, OPEN_ANGLE), actor, true)
	return opened

func close_for_enemy(_actor: Actor) -> bool:
	if is_gripped():
		return false
	_turn_to(0.0, null, true)
	return is_closed()

func mouse_swivel(motion: Vector2) -> float:
	var local := motion.rotated(-global_rotation)
	return local.dot(_arm(_start_angle)) / maxf(8.0, _holder.global_position.distance_to(handle_toward(_holder.global_position)))

func opening_motion(fraction: float) -> Vector2:
	var radius := _holder.global_position - to_global(hinge)
	return radius.rotated(-MAX_ANGLE * fraction) - radius

func _pull(motion: Vector2) -> void:
	var radius := to_local(_holder.global_position) - hinge
	var intent := to_local(_holder.global_position + motion) - hinge
	var previous := angle
	_turn_to(angle - radius.angle_to(intent))
	_check_hand_slip(absf(angle - previous) / MAX_ANGLE)

func drag_destination(displacement: Vector2) -> Vector2:
	# A straight mouse stroke also follows the handle around the hinge.
	var tangent := Vector2(sin(_start_angle), cos(_start_angle))
	var local_drag := displacement.rotated(-global_rotation)
	var signed_arc := local_drag.dot(tangent)
	var target := clampf(_start_angle + signed_arc / absf(handle_center.x), 0.0, MAX_ANGLE)
	var ahead := clampf(target, angle - 0.24, angle + 0.24)
	var pivot := to_global(hinge)
	return pivot + (_holder.global_position - pivot).rotated(angle - ahead)

func push_amount(motion: Vector2, actor: Actor) -> float:
	if breached or has_lock or _holder or motion.is_zero_approx() or to_local(actor.global_position).distance_to(hinge) > leaf_size.x + 14.0 + motion.length():
		return 0.0
	var hit := actor.move_and_collide(motion, true)
	if not hit or hit.get_collider() != _leaf:
		return 0.0
	var lever := clampf((to_local(hit.get_position()) - hinge).dot(_arm(angle)), 4.0, leaf_size.x)
	var normal := hit.get_normal()
	var pressure := normal * minf(0.0, motion.dot(normal))
	var tangent := Vector2(sin(angle), cos(angle)).rotated(global_rotation)
	return pressure.dot(tangent) / lever

func push_if_contact(motion: Vector2, actor: Actor) -> void:
	var turn := push_amount(motion, actor)
	if not is_zero_approx(turn):
		_turn_to(angle + turn)

func _turn_to(target: float, escortee: Actor = null, enemy_access := false) -> void:
	if breached: return
	blocked_by = null
	if has_lock and not enemy_access:
		return
	var previous := angle
	target = clampf(target, 0.0, MAX_ANGLE)
	# The holder and the panel move as a pair. Both still collide with the room.
	var excluded: Array[RID] = [get_rid(), _leaf.get_rid()]
	if _holder:
		excluded.append(_holder.get_rid())
	_query.exclude = excluded
	while absf(target - angle) > 0.00001:
		var next := move_toward(angle, target, ANGLE_STEP)
		var pose := _panel_transform(next)
		_query.transform = global_transform * pose
		var space := get_world_2d().direct_space_state
		var hits := space.intersect_shape(_query, 2)
		if not hits.is_empty():
			if hits.size() == 1 and hits[0].collider is Stool:
				blocked_by = hits[0].collider
			if not escortee or hits.size() != 1 or hits[0].collider != escortee:
				break
			# A player in the swing arc moves with the opening leaf.
			var pivot := to_global(hinge)
			var target_center := pivot + (escortee.global_position - pivot).rotated(angle - next)
			var push := target_center - escortee.global_position
			escortee.add_collision_exception_with(_leaf)
			var blocked := escortee.test_move(escortee.global_transform, push, null, 0.001)
			if not blocked:
				escortee.global_position = target_center
				escortee.force_update_transform()
			escortee.remove_collision_exception_with(_leaf)
			if blocked or not space.intersect_shape(_query, 1).is_empty():
				break
		if _holder:
			var pivot := to_global(hinge)
			var center := pivot + (_holder.global_position - pivot).rotated(angle - next)
			if not _move_holder(center, angle - next):
				break
		angle = next
		_leaf.transform = pose
		_leaf.force_update_transform()
	if is_equal_approx(previous, angle):
		return
	opened = angle + 0.000001 >= OPEN_ANGLE
	panel_moved.emit()
	queue_redraw()

func _draw() -> void:
	if breached:
		draw_circle(hinge, 1.3, Color("#364251"))
		draw_circle(hinge, 0.65, Color("#a6b2b4"))
		return
	var panel := Rect2(-leaf_size.x, -leaf_size.y * 0.5, leaf_size.x, leaf_size.y)
	if casts_floor_shadow:
		Shadow.paint(self, panel, 0.9, hinge, -angle)
	draw_set_transform(hinge, -angle)
	draw_texture_rect(visual_panel if visual_panel else leaf_art, panel, false)
	if double_sided_handle:
		draw_texture_rect(visual_handle if visual_handle else KnobArt, Rect2(handle_center * Vector2(1,-1) - Vector2(2.7,2.7), Vector2(5.4,5.4)), false)
	draw_texture_rect(visual_handle if visual_handle else KnobArt, Rect2(handle_center - Vector2(2.7,2.7), Vector2(5.4,5.4)), false)
	draw_circle(Vector2.ZERO, 1.3, Color("#364251"), true, -1, true)
	draw_circle(Vector2.ZERO, 0.65, Color("#a6b2b4"), true, -1, true)
	draw_set_transform(Vector2.ZERO)
