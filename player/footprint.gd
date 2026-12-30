@tool
extends CollisionShape2D

const RADIUS := 6.6
const BACK_CONTACT_GAP := 2.0
const CONTACT_REACH := 19.0
const ARROW_SHAPE := [Vector2(0,-3.9), Vector2(2.45,0), Vector2(-2.45,0)]
const ARROW_GAP := 0.8
const PROPORTIONS := [Vector2.ONE, Vector2(1.10, 0.78), Vector2(0.80, 1.40), Vector2.ONE]
const TURN_STEP := PI / 24.0
const SKIN := 0.008
const MAX_RECENTER := 5.0

var _shapes: Array[Shape2D] = []
@onready var _actor := get_parent() as PhysicsBody2D
@onready var _exclude: Array[RID] = [_actor.get_rid()]
var _query := PhysicsShapeQueryParameters2D.new()
var _support_circle := CircleShape2D.new()
var table_bounds: Dictionary[StaticBody2D, Rect2] = {}
var _tops: Dictionary[PhysicsBody2D, bool] = {}
var _prone_pose := -1
var _passing := false
var _sampled_at := Vector2.INF
var _overhead: StaticBody2D
var _faded: StaticBody2D
var _original_alpha := 1.0
static var _unit_outline := PackedVector2Array()

static func unit_outline() -> PackedVector2Array:
	if _unit_outline.is_empty():
		for i in 40:
			_unit_outline.append(Vector2.from_angle(TAU * i / 40.0))
	return _unit_outline

static func arrow_base(proportions: Vector2) -> Vector2:
	return Vector2.UP * (RADIUS * proportions.y + ARROW_GAP)

static func near_arrow(offset: Vector2, pose: int) -> bool:
	var point := offset - arrow_base(PROPORTIONS[pose])
	if Geometry2D.is_point_in_polygon(point, PackedVector2Array(ARROW_SHAPE)):
		return true
	for i in ARROW_SHAPE.size():
		var edge := Geometry2D.get_closest_point_to_segment(point, ARROW_SHAPE[i], ARROW_SHAPE[(i+1) % ARROW_SHAPE.size()])
		if point.distance_squared_to(edge) <= 1.0:
			return true
	return false

func _ready() -> void:
	_support_circle.radius = RADIUS + BACK_CONTACT_GAP
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	_shapes.append(circle)
	for proportion: Vector2 in PROPORTIONS.slice(1):
		if proportion == Vector2.ONE:
			_shapes.append(circle)
			continue
		var hull := ConvexPolygonShape2D.new()
		var points := PackedVector2Array()
		for point in unit_outline():
			points.append(point * RADIUS * proportion)
		hull.points = points
		_shapes.append(hull)
	shape = circle

# Only the player's prone hull passes below a tabletop. Its solid still blocks
# stools, enemies and projectiles, including the panel of a mounted drawer.
func register_table(table: StaticBody2D, bounds: Rect2, panel: PhysicsBody2D = null) -> void:
	table_bounds[table] = bounds
	_tops[table] = true
	if panel: _tops[panel] = true

func enable_tables(prone_pose: int, pose: int) -> void:
	_prone_pose = prone_pose
	_sync_passage(pose)

func _sync_passage(pose: int) -> void:
	if _passing == (pose == _prone_pose): return
	_passing = pose == _prone_pose
	_sampled_at = Vector2.INF
	for top in _tops:
		if _passing: _actor.add_collision_exception_with(top)
		else: _actor.remove_collision_exception_with(top)

func overhead_table() -> StaticBody2D:
	if not _passing: return null
	if global_position == _sampled_at: return _overhead
	_sampled_at = global_position
	_overhead = null
	for table in table_bounds:
		if table_bounds[table].has_point(_sampled_at):
			_overhead = table
			break
	return _overhead

func sync_table_visual() -> void:
	var table := overhead_table()
	if table == _faded: return
	if _faded: _faded.modulate.a = _original_alpha
	_faded = table
	if _faded:
		_original_alpha = table.modulate.a
		table.modulate.a *= 0.21
	queue_redraw()

func use_pose(pose: int) -> void:
	_sync_passage(pose)
	shape = _shapes[pose]
	force_update_transform()

func radius_toward(pose: int, world_direction: Vector2) -> float:
	var local := world_direction.rotated(-global_rotation).normalized()
	return RADIUS / (local / PROPORTIONS[pose]).length() if not local.is_zero_approx() else 0.0

func _prepare_query(hull: Shape2D, mask: int, ignored := RID(), pose := -1) -> PhysicsDirectSpaceState2D:
	# Only the actor is permanent. Doors and spell exceptions can change between queries.
	_exclude.resize(1)
	# Test the requested pose, not the exceptions of the current pose.
	var pass_tables := _passing if pose < 0 else pose == _prone_pose
	for exception in _actor.get_collision_exceptions():
		if _passing and not pass_tables and _tops.has(exception): continue
		_exclude.append(exception.get_rid())
	if pass_tables and not _passing:
		for top in _tops: _exclude.append(top.get_rid())
	if ignored.is_valid():
		_exclude.append(ignored)
	_query.exclude = _exclude
	_query.collision_mask = mask
	_query.shape = hull
	return get_world_2d().direct_space_state

# A change in silhouette may need a small push away from a wall. A constrained
# grip always tests the exact pose so the hand or foot stays on the handle.
func fit_center(pose: int, center: Vector2, heading: float, allow_recenter: bool, ignored := RID()) -> Vector2:
	var space := _prepare_query(_shapes[pose], _actor.collision_mask, ignored, pose)
	return _fit(space, center, heading, allow_recenter)

func clear_path_to_seat(target: PhysicsBody2D) -> bool:
	var space := _prepare_query(shape, _actor.collision_mask, target.get_rid())
	_query.transform = global_transform
	_query.motion = target.global_position - global_position
	var clear := space.cast_motion(_query)[0] >= 1.0
	_query.motion = Vector2.ZERO
	return clear

func _fit(space: PhysicsDirectSpaceState2D, center: Vector2, heading: float, allow_recenter: bool) -> Vector2:
	var at := center
	for attempt in 6:
		_query.transform = Transform2D(heading, at)
		var hits := space.collide_shape(_query, 16)
		var correction := Vector2.ZERO
		for i in range(0, hits.size(), 2):
			var separation := hits[i + 1] - hits[i]
			if separation.length_squared() > correction.length_squared():
				correction = separation
		if correction.length_squared() <= 0.000001:
			return at
		if not allow_recenter:
			break
		at += correction + correction.normalized() * SKIN
		if at.distance_squared_to(center) > MAX_RECENTER * MAX_RECENTER:
			break
	return Vector2.INF

func turn_center(pose: int, target_heading: float, allow_recenter: bool) -> Vector2:
	var start := global_position
	var heading := global_rotation
	var arc := angle_difference(heading, target_heading)
	if PROPORTIONS[pose] == Vector2.ONE or is_zero_approx(arc):
		return start
	# The hull and collision exceptions stay fixed during this sweep.
	var space := _prepare_query(_shapes[pose], _actor.collision_mask)
	var at := start
	var count := maxi(1, ceili(absf(arc) / TURN_STEP))
	for i in range(1, count + 1):
		at = _fit(space, at, heading + arc * i / count, allow_recenter)
		if at == Vector2.INF or at.distance_squared_to(start) > MAX_RECENTER * MAX_RECENTER:
			return Vector2.INF
	return at

func solid_in_reach(support_layer: int) -> bool:
	var space := _prepare_query(_support_circle, support_layer)
	_query.transform = Transform2D(0.0, global_position)
	return not space.intersect_shape(_query, 1).is_empty()
