extends RefCounted

# The outer service corridors leave just under six units of centre-line clearance.
const STEP := 5

# Patrols of the same radius and collision mask share map geometry. Queries run
# synchronously on the physics thread; the route and retry timer stay per unit.
class Grid extends AStarGrid2D:
	const MAX_HITS := 1024
	const EDGE_EPSILON := 0.002
	var query := PhysicsShapeQueryParameters2D.new()
	var space: PhysicsDirectSpaceState2D
	var dirty: Dictionary[Rect2i, bool] = {}
	var revision := 0
	var changed_areas: Array[Rect2] = []
	var next_row: int
	var _background_frame := -1

	func _init(world: World2D, bounds: Rect2i) -> void:
		space = world.direct_space_state
		region = Rect2i(bounds.position / STEP, bounds.size / STEP + Vector2i.ONE)
		cell_size = Vector2.ONE * STEP
		default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		# Reserve the grid during stage setup, before the first live physics tick.
		update()
		next_row = region.position.y

	func configure_hull(radius: float, mask: int) -> void:
		var circle := CircleShape2D.new()
		circle.radius = radius
		query.shape = circle
		query.collision_mask = mask

	func door_moved(sweep: Rect2, layers: int) -> void:
		if not (query.collision_mask & layers):
			return
		# Unbuilt rows will sample the new pose on their first pass.
		var built := Rect2i(region.position.x, region.position.y, region.size.x, next_row - region.position.y)
		var area := _cells(sweep.grow(query.shape.radius)).intersection(built)
		if area.has_area():
			dirty[area] = true

	func can_stand(point: Vector2) -> bool:
		query.transform = Transform2D(0.0, point)
		query.motion = Vector2.ZERO
		return space.intersect_shape(query, 1).is_empty()

	func clear_between(origin: Vector2, target: Vector2) -> bool:
		query.transform = Transform2D(0.0, origin)
		query.motion = target - origin
		return space.cast_motion(query)[0] >= 1.0

	func _scan(area: Rect2i) -> void:
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var id := Vector2i(x, y)
				set_point_solid(id, not can_stand(get_point_position(id)))

	func _cells(bounds: Rect2) -> Rect2i:
		var first := Vector2i((bounds.position / STEP).ceil())
		var last := Vector2i((bounds.end / STEP).floor())
		return Rect2i(first, last - first + Vector2i.ONE)

	# Release the temporary query shape before sampling corners. Resized door
	# panels must be visible to the physics broad phase in this same tick.
	func _row_shapes(area: Rect2i) -> Array[Dictionary]:
		var window := Rect2(get_point_position(area.position), Vector2(area.size - Vector2i.ONE) * STEP)
		var shape := RectangleShape2D.new()
		shape.size = window.grow(query.shape.radius + STEP * 0.5).size
		var probe := PhysicsShapeQueryParameters2D.new()
		probe.shape = shape
		probe.transform = Transform2D(0.0, window.get_center())
		probe.collision_mask = query.collision_mask
		probe.exclude = query.exclude
		return space.intersect_shape(probe, MAX_HITS)

	func _populate(area: Rect2i) -> void:
		var hits := _row_shapes(area)
		if hits.size() == MAX_HITS:
			_scan(area)
			return
		for hit in hits:
			var body: CollisionObject2D = hit.collider
			var source := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as CollisionShape2D
			if not source:
				_scan(area)
				return
			_mark_shape(source, area)

	func _mark_shape(source: CollisionShape2D, area: Rect2i) -> void:
		var pose := source.global_transform
		var radius: float = query.shape.radius
		var box := pose * source.shape.get_rect()
		var reach := box.grow(radius)
		var outer := _cells(reach.grow(EDGE_EPSILON)).intersection(area)
		if not outer.has_area():
			return
		# Let physics resolve rotated shapes, polygons and near-tangent grid points.
		if (not source.shape is RectangleShape2D or not _axis_aligned(pose, source.shape.size)
				or outer != _cells(reach.grow(-EDGE_EPSILON)).intersection(area)):
			_scan(outer)
			return
		# Mark the full-width middle first. Only points past both edges need a distance test.
		var inner := _cells(box)
		var low := inner.position.clamp(outer.position, outer.end)
		var high := inner.end.clamp(outer.position, outer.end)
		if high.y > low.y:
			fill_solid_region(Rect2i(outer.position.x, low.y, outer.size.x, high.y - low.y), true)
		for band: Vector2i in [Vector2i(outer.position.y, low.y), Vector2i(high.y, outer.end.y)]:
			if band.x == band.y: continue
			if high.x > low.x:
				fill_solid_region(Rect2i(low.x, band.x, high.x - low.x, band.y - band.x), true)
			for y in range(band.x, band.y):
				for x in range(outer.position.x, low.x):
					_mark_corner(Vector2i(x, y), box, radius)
				for x in range(high.x, outer.end.x):
					_mark_corner(Vector2i(x, y), box, radius)

	func _mark_corner(id: Vector2i, box: Rect2, radius: float) -> void:
		var point := get_point_position(id)
		var distance := point.distance_to(point.clamp(box.position, box.end))
		if absf(distance - radius) <= EDGE_EPSILON:
			_scan(Rect2i(id, Vector2i.ONE))
		elif distance < radius:
			set_point_solid(id, true)

	func _axis_aligned(pose: Transform2D, size: Vector2) -> bool:
		# Measure drift in world units so a quarter-turn tolerates float rounding.
		var x := (pose.x * size.x).abs()
		var y := (pose.y * size.y).abs()
		return minf(x.y + y.x, x.x + y.y) < EDGE_EPSILON

	func build_rows(count: int) -> bool:
		if next_row == region.end.y:
			return true
		var rows := mini(count, region.end.y - next_row)
		_populate(Rect2i(region.position.x, next_row, region.size.x, rows))
		next_row += rows
		return next_row == region.end.y

	# An alarm can send the whole sector to the same door in one tick.
	func reserve_background_search() -> bool:
		var frame := Engine.get_physics_frames()
		if frame == _background_frame:
			return false
		_background_frame = frame
		return true

	func sync() -> void:
		build_rows(region.size.y)
		if dirty.is_empty():
			return
		changed_areas.clear()
		for area: Rect2i in dirty:
			# Rebuild the sweep like a fresh strip, including space vacated by the leaf.
			fill_solid_region(area, false)
			_populate(area)
			# A changed cell can also block the adjacent diagonal step.
			changed_areas.append(Rect2(get_point_position(area.position), Vector2(area.size) * STEP).grow(STEP))
		dirty.clear()
		revision += 1

	func nearest(point: Vector2) -> Vector2i:
		var center := Vector2i((point / STEP).round())
		# A clear point strictly inside the center cell has a unique nearest node.
		if is_in_boundsv(center) and not is_point_solid(center):
			var at := get_point_position(center)
			var offset := (point - at).abs()
			if maxf(offset.x, offset.y) < STEP * 0.5 and clear_between(point, at):
				return center
		var found := region.end
		var best := INF
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var id := center + Vector2i(dx, dy)
				if not is_in_boundsv(id) or is_point_solid(id):
					continue
				var at := get_point_position(id)
				var distance := point.distance_squared_to(at)
				if distance < best and clear_between(point, at):
					best = distance
					found = id
		return found

var path := PackedVector2Array()
var _next := 0
var _grid: Grid
var _revision := -1
var goal := Vector2.INF
var _allow_partial := false
var retry := 0.0

func invalidate() -> void:
	_grid = null

func _route_affected(origin: Vector2) -> bool:
	if _revision == _grid.revision:
		return false
	# Only the latest edit is retained. A dormant unit can miss several edits.
	if _revision + 1 != _grid.revision or _next >= path.size():
		return true
	# The first leg can skip many cells. The remaining path uses adjacent cells.
	var first := Rect2(origin, path[_next] - origin).abs()
	for area in _grid.changed_areas:
		if first.intersects(area, true):
			return true
		for i in range(_next + 1, path.size()):
			if area.has_point(path[i]):
				return true
	return false

func waypoint(origin: Vector2, target: Vector2, grid: Grid, delta: float, approach_only := false, background := false) -> Vector2:
	if grid.clear_between(origin, target):
		path.clear()
		_next = 0
		retry = 0.0
		return target
	if background and grid.next_row < grid.region.end.y:
		return Vector2.INF # Let the encounter finish building the grid in slices.
	grid.sync()
	retry -= delta
	var changed := _allow_partial != approach_only or goal.distance_squared_to(target) > STEP * STEP
	if grid != _grid or changed or (_next == path.size() and retry <= 0.0) or _route_affected(origin):
		if background and not grid.reserve_background_search():
			return Vector2.INF
		var start := grid.nearest(origin)
		var end := grid.nearest(target)
		# A sound can come from the solid face of a cabinet or vent.
		if approach_only and end == grid.region.end:
			end = Vector2i((target / STEP).round())
		if start != grid.region.end and grid.is_in_boundsv(end):
			path = grid.get_point_path(start, end, approach_only)
		else:
			path.clear()
		_grid = grid
		_next = 0
		goal = target
		_allow_partial = approach_only
		retry = 0.5
	_revision = grid.revision
	while _next < path.size() and origin.distance_squared_to(path[_next]) < 0.25:
		_next += 1
	while _next + 1 < path.size() and grid.clear_between(origin, path[_next + 1]):
		_next += 1
	return path[_next] if _next < path.size() else origin
