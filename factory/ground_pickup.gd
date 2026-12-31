extends "res://factory/item_pickup.gd"

signal landed
const Style := preload("res://factory/interface_finish.gd")
@export var initial_item: Item
const REACH := Actor.Footprint.CONTACT_REACH
const TOSS_DISTANCE := 14.0
const RELEASE_INSET := 5.0
const CLEARANCE := 7.0
const SKIN := 0.06
const REBOUND := 0.60
const DURATION := 0.66
const SCATTER_TIMES := [0.42, DURATION - 0.42]
const BOUNCE_TIMES := [0.32, 0.21, 0.13]
const BOUNCE_HEIGHTS := [6.0, 3.0, 1.3]
var settled := false
var patrol_delay := 0.0
var _elapsed := 0.0
var _start := Vector2.ZERO
var _landing := Vector2.INF
var _direction := Vector2.DOWN
var _at_side := false
var _owner_rid: RID
var _lift := 0.0
var _support_height: Callable
var _scatter := false
var _throw_scale := 1.0
var _fall_height := 0
var _query: PhysicsShapeQueryParameters2D

static func _height_rank(mask: int) -> int:
	return 2 if mask & Item.Height.HIGH else (1 if mask & Item.Height.MEDIUM else 0)

func stock(template: Item, surface_height: Callable) -> void:
	item = template.duplicate()
	_support_height = surface_height
	_settle()

func drop_from(actor: Actor, dropped: Item, at_side: bool, direction := Vector2.ZERO, wall_point := Vector2.INF, scatter := false) -> void:
	item = dropped
	_support_height = actor.support_height_at
	_owner_rid = actor.get_rid()
	_at_side = at_side
	if wall_point != Vector2.INF:
		_direction = direction.normalized()
		_start = _clear_point(wall_point + _direction * (CLEARANCE + 0.5))
		global_position = _start
		queue_redraw()
		return
	_direction = (Vector2.RIGHT if at_side else Vector2.DOWN).rotated(actor.marker.global_rotation)
	_scatter = scatter
	if scatter and at_side:
		_direction = Vector2.from_angle(actor.spell_rng.randf() * TAU)
	elif scatter:
		_direction = Vector2.from_angle(randf() * TAU)
		_throw_scale = randf_range(0.85, 1.15)
	elif not at_side and direction.is_finite() and not direction.is_zero_approx():
		_direction = direction.normalized()
	_start = actor.global_position
	if at_side:
		global_position = _place_to_side()
		_settle()
		return
	var offset := maxf(0.0, actor.marker.radius_toward(actor.posture, _direction) - RELEASE_INSET)
	_start = _clear_point(_start + _direction * offset)
	global_position = _start
	queue_redraw()

# Spread recovered items around the defeated unit, including wall rebounds.
func scatter_from(actor: Actor, dropped: Item, origin: Vector2, avoid: PackedVector2Array) -> Vector2:
	patrol_delay = 2.0
	item = dropped
	_support_height = actor.support_height_at
	_owner_rid = actor.get_rid()
	_direction = Vector2.LEFT.rotated(avoid.size() * PI * (3.0 - sqrt(5.0)))
	_start = _clear_point(origin)
	global_position = _start
	var best := _start
	var best_score := -1.0
	for turn in [0, 45, -45, 90, -90, 135, -135, 180]:
		var target := _start + _direction.rotated(deg_to_rad(turn)) * 20.0
		var end := _trace(target, 1.0)
		var score := INF
		for point in avoid:
			score = minf(score, end.distance_squared_to(point))
		if score > best_score:
			best = end
			best_score = score
			_landing = target
		if score >= 20.0 ** 2:
			break
	return best

func _scatter_distance(direction: Vector2) -> float:
	var source := _height_rank(item.height)
	var floor_distance := (12.0 + 9.0 * source) * _throw_scale
	var surface_distance := (12.0 + 9.0 * maxi(0, source - 1)) * _throw_scale
	# On its descent the item may meet the edge of a bed before it reaches floor level.
	var samples := maxi(1, ceili(floor_distance - surface_distance))
	for i in samples:
		var distance := lerpf(surface_distance, floor_distance, float(i) / samples)
		if _support_height.call(_start + direction * distance) == Item.Height.MEDIUM:
			return distance
	return floor_distance

func _prepare_clearance(owner_rid: RID) -> void:
	if not _query:
		var shape := CircleShape2D.new()
		shape.radius = CLEARANCE
		_query = PhysicsShapeQueryParameters2D.new()
		_query.shape = shape
		_query.collision_mask = 1
		_query.exclude = [owner_rid]

# Check the final footprint separately. A sweep ignores shapes overlapping its start.
func relocation_block(point: Vector2, actor: Actor) -> String:
	_prepare_clearance(actor.get_rid())
	var space := get_world_2d().direct_space_state
	_query.motion = Vector2.ZERO
	_query.transform = Transform2D(0.0, point)
	if not space.intersect_shape(_query, 1).is_empty(): return "这里放不下"
	_query.transform = Transform2D(0.0, global_position)
	var motion := point - global_position
	# A closing door can press into a settled item. Only allow separation from that face.
	var contacts := space.collide_shape(_query, 8)
	for i in range(0, contacts.size(), 2):
		if motion.dot(contacts[i + 1] - contacts[i]) < 0.0: return "路径受阻"
	_query.motion = motion
	return "路径受阻" if space.cast_motion(_query)[0] < 1.0 else ""

func relocate(point: Vector2) -> void:
	global_position = point
	_settle()

# Motion casts skip shapes already overlapping the start, e.g. a moving door
# or a drone above a cart. Separate the item before sweeping its next step.
func _clear_point(origin: Vector2) -> Vector2:
	_prepare_clearance(_owner_rid)
	var space := get_world_2d().direct_space_state
	var point := origin
	_query.motion = Vector2.ZERO
	for i in 4:
		_query.transform = Transform2D(0.0, point)
		var contacts := space.collide_shape(_query, 1)
		if contacts.is_empty():
			return point
		var correction := contacts[1] - contacts[0]
		if correction.is_zero_approx() or correction.length() > CLEARANCE * 2.0:
			break
		point += correction + correction.normalized() * SKIN
	return _nearest_floor(space, origin)

func _nearest_floor(space: PhysicsDirectSpaceState2D, origin: Vector2) -> Vector2:
	for radius in range(4, 97, 4):
		for i in 16:
			var point := origin + Vector2.from_angle(i * TAU / 16.0) * radius
			_query.transform = Transform2D(0.0, point)
			if not space.intersect_shape(_query, 1).is_empty():
				continue
			var ray := PhysicsRayQueryParameters2D.create(origin, point, Item.Height.HIGH, [_owner_rid])
			if space.intersect_ray(ray).is_empty():
				return point
	return origin

# A deliberate placement has no flight. Prefer the free side of the actor.
func _place_to_side() -> Vector2:
	var origin := _clear_point(_start)
	var space := get_world_2d().direct_space_state
	var best := Vector2.ZERO
	for turn in [0, 180, 45, -45, 135, -135, 90, -90]:
		_query.transform = Transform2D(0.0, origin)
		_query.motion = _direction.rotated(deg_to_rad(turn)) * 18.0
		var safe := space.cast_motion(_query)[0]
		var travel := _query.motion * safe
		if travel.length_squared() > best.length_squared():
			best = travel
		if safe >= 1.0:
			break
	return origin + best

# Only live flight commits the reflected target for the next tick and saves.
# Candidate probes must leave the chosen landing intact.
func _trace(target: Vector2, fraction: float, update_landing := false) -> Vector2:
	var space := get_world_2d().direct_space_state
	var point := global_position
	for hit in 4:
		var motion := (target - point) * fraction
		if motion.is_zero_approx():
			break
		_query.transform = Transform2D(0.0, point)
		_query.motion = motion
		var sweep := space.cast_motion(_query)
		if sweep[0] >= 1.0:
			point += motion
			break
		var direction := motion.normalized()
		_query.motion = Vector2.ZERO
		_query.transform = Transform2D(0.0, point + motion * sweep[1] + direction * SKIN)
		var contact := space.get_rest_info(_query)
		var normal: Vector2 = contact.get("normal", -direction)
		var used := fraction * sweep[0]
		# Stop just short of contact so a separating step cannot hit the same face again.
		point += direction * maxf(0.0, motion.length() * sweep[0] - SKIN)
		target = point + (target - point).bounce(normal) * REBOUND
		fraction = (fraction - used) / (1.0 - used)
	if update_landing: _landing = target
	return point

func _physics_process(delta: float) -> void:
	var clear := _clear_point(global_position)
	if _landing == Vector2.INF:
		_start = clear
		_landing = clear + _direction * (_scatter_distance(_direction) if _scatter else TOSS_DISTANCE)
		if _scatter:
			_fall_height = maxi(0, _height_rank(item.height) - _height_rank(_support_height.call(_landing)))
	else:
		_landing += clear - global_position
	global_position = clear
	var remaining := DURATION - _elapsed
	_elapsed = minf(_elapsed + delta, DURATION)
	var fraction := 1.0 - ((DURATION - _elapsed) / remaining) ** 2
	global_position = _trace(_landing, fraction, true)
	var remainder := _elapsed
	_lift = 0.0
	var beats := SCATTER_TIMES if _scatter else BOUNCE_TIMES
	for i in beats.size():
		var duration: float = beats[i]
		if remainder < duration:
			var t := remainder / duration
			var height: float = (8.5 + 2.0 * _fall_height) * (1.0 if i == 0 else 0.46) if _scatter else BOUNCE_HEIGHTS[i]
			_lift = height * 4.0 * t * (1.0 - t)
			break
		remainder -= duration
	if _elapsed >= DURATION:
		_settle()
	else:
		queue_redraw()

func _settle() -> void:
	_query = null
	settled = true
	_lift = 0.0
	item.height = _support_height.call(global_position)
	set_physics_process(false)
	queue_redraw()
	landed.emit()

func on_support_surface() -> bool:
	return settled

func contains_pointer(point: Vector2) -> bool:
	return global_position.distance_squared_to(point) <= 8.0 * 8.0

func _within_reach(actor: Actor) -> bool:
	var distance := global_position.distance_squared_to(actor.global_position)
	if not settled or distance > REACH * REACH:
		return false
	# A drop at the actor's feet has no intervening segment to raycast.
	if distance == 0.0: return true
	var ray := PhysicsRayQueryParameters2D.create(actor.global_position, global_position, actor.collision_mask, [actor.get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

# Contact does not require a free receiving slot and never moves the item.
func can_press(actor: Actor, required_slot := -1) -> bool:
	if not item or is_queued_for_deletion() or concealed() or not _within_reach(actor): return false
	for slot in [Actor.Inventory.Slot.MOUTH, Actor.Inventory.Slot.LEFT_HAND, Actor.Inventory.Slot.FEET]:
		if required_slot >= 0 and slot != required_slot: continue
		if slot == Actor.Inventory.Slot.FEET and not actor.inventory.can_use_slot(slot): continue
		if actor.reaches_item(slot, item, interaction_point(), on_support_surface()): return true
	return false

func _after_take() -> void:
	hide()
	queue_free()

func _draw() -> void:
	if item:
		var lift_ratio := clampf(_lift/12.0,0.0,1.0)
		draw_set_transform(Vector2(0.4+_lift*0.12,1.2), 0.0, Vector2(1,0.42))
		draw_circle(Vector2.ZERO, 4.3+lift_ratio*1.4, Color(.10,.13,.15,.30-lift_ratio*.16),true,-1,true)
		draw_circle(Vector2.ZERO, 2.8-lift_ratio, Color(.10,.13,.15,.22-lift_ratio*.12),true,-1,true)
		draw_set_transform(Vector2(0,-_lift), -_lift * 0.055)
		var face := Style.stack_face(item)
		var edge: Color = Style.QualityEdge[face.rarity]
		draw_circle(Vector2.ZERO,CLEARANCE+1,Color(Style.QualityBase[face.rarity],0.76),true,-1,true)
		draw_arc(Vector2.ZERO,CLEARANCE+1,PI*0.21,PI*0.79,14,edge,0.9,true)
		face.icon.draw_rect(get_canvas_item(), Rect2(-CLEARANCE, -CLEARANCE, CLEARANCE * 2, CLEARANCE * 2), false)
		if face.rarity == Item.Rarity.RARE:
			Style.spark(self,Vector2(5,-5),2.2,Style.QualityInk[face.rarity])
