@tool
extends "res://factory/equipment.gd"

const Footprint := preload("res://player/footprint.gd")
const Height := preload("res://items/item.gd").Height
const TRANSFER_SECONDS := [1.0, 1.5, 2.0, 3.0]
const CORNER_HEIGHT := Height.MEDIUM
const SUPINE_RECOVERY := 1.75
const ESCAPE_COST := 0.70
const HALF_EPSILON := 0.00001

var custom_art: Texture2D

func _draw() -> void:
	if custom_art:
		draw_texture_rect(custom_art, Rect2(-footprint * 0.5, footprint), false)
	else:
		super()

var surface := PackedVector2Array()
var corners := PackedVector2Array()
var bounds := Rect2()
var on_surface := false
var transferring := false
var elapsed := 0.0
var retreat := Vector2.ZERO
var travel_direction := Vector2.ZERO

func _ready() -> void:
	super()
	if Engine.is_editor_hint():
		return
	if custom_art:
		var half := footprint * 0.5
		surface = PackedVector2Array([-half, Vector2(half.x,-half.y), half, Vector2(-half.x,half.y)])
	else:
		surface = Footprints.shape_for(CotArt, footprint).points
	bounds = Rect2(surface[0], Vector2.ZERO)
	for p in surface:
		bounds = bounds.expand(p)
	for corner in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]:
		var nearest := surface[0]
		for p in surface:
			if p.distance_squared_to(corner) < nearest.distance_squared_to(corner):
				nearest = p
		corners.append(nearest)

func surface_height_at(world: Vector2) -> int:
	return Height.MEDIUM if Geometry2D.is_point_in_polygon(to_local(world), surface) else Height.LOW

static func _area(polygon: PackedVector2Array) -> float:
	var twice := 0.0
	for i in polygon.size():
		twice += polygon[i - 1].cross(polygon[i])
	return absf(twice) * 0.5

func coverage(center: Vector2, heading: float, pose: int) -> float:
	var local := to_local(center)
	var axes: Vector2 = Footprint.PROPORTIONS[pose] * Footprint.RADIUS
	var reach := maxf(axes.x, axes.y)
	if not bounds.grow(reach).has_point(local):
		return 0.0
	if bounds.grow(-reach - 2.0).has_point(local):
		return 1.0
	var outline := Transform2D(heading - global_rotation, axes, 0.0, local) * Footprint.unit_outline()
	var clipped := Geometry2D.intersect_polygons(surface, outline)
	if clipped.is_empty():
		return 0.0
	return clampf(_area(clipped[0]) / _area(outline), 0.0, 1.0)

func stays_on_side(center: Vector2, heading: float, pose: int, bed_side: bool) -> bool:
	var fraction := coverage(center, heading, pose)
	return fraction >= 0.5 - HALF_EPSILON if bed_side else fraction <= 0.5 + HALF_EPSILON

# Sweep actual travel, so a jump or a diagonal across the corner cannot skip the threshold.
func constrain_travel(actor: CharacterBody2D, start: Vector2, end: Vector2) -> Vector2:
	var local_start := to_local(start)
	var local_end := to_local(end)
	if not on_surface and not bounds.grow(12.0).intersects(Rect2(local_start, Vector2.ZERO).expand(local_end), true):
		return end
	var heading: float = actor.marker.global_rotation
	var pose: int = actor.posture
	var steps := maxi(1, ceili(start.distance_to(end) / Footprint.RADIUS))
	var safe := start
	for i in range(1, steps + 1):
		var next := start.lerp(end, float(i) / steps)
		if stays_on_side(next, heading, pose, on_surface):
			safe = next
			continue
		for split in 14:
			var mid := safe.lerp(next, 0.5)
			if stays_on_side(mid, heading, pose, on_surface):
				safe = mid
			else:
				next = mid
		var required: int = actor.Posture.SITTING if on_surface else actor.Posture.STANDING
		if pose != required or actor.recovery_stage() < actor.Recovery.ACTIVE:
			return safe
		transferring = true
		retreat = safe
		travel_direction = start.direction_to(end)
		elapsed = 0.0
		return next
	return end

func duration(actor: CharacterBody2D) -> float:
	return TRANSFER_SECONDS[actor.body.trait_of("leg_bound")] * actor.action_time_factor()

func cancel_transfer(actor: CharacterBody2D) -> void:
	if transferring:
		actor.global_position = retreat
		transferring = false
		elapsed = 0.0

func advance(actor: CharacterBody2D, delta: float, intent: Vector2) -> void:
	if intent.dot(travel_direction) < -0.15 or actor.recovery_stage() < actor.Recovery.ACTIVE:
		cancel_transfer(actor)
		return
	elapsed += delta
	if elapsed + 0.000001 < duration(actor):
		return
	var destination := not on_surface
	var pose: int = actor.Posture.SITTING if destination else actor.Posture.STANDING
	var into := actor.global_position.direction_to(global_position)
	if not destination:
		into = -into
	var heading: float = actor.marker.global_rotation
	for i in range(1, 20):
		var point := actor.global_position + into * (i * 0.5)
		# Leaving the old half beyond its tolerance guarantees entry into the other.
		if stays_on_side(point, heading, pose, on_surface):
			continue
		if actor.test_move(actor.global_transform, point - actor.global_position, null, 0.001) or actor.marker.fit_center(pose, point, heading, false) == Vector2.INF:
			continue
		on_surface = destination
		transferring = false
		elapsed = 0.0
		actor.step.cooldown = 0.0
		actor.apply_fitted_posture(pose, point)
		return
	cancel_transfer(actor)

func supports_part(actor: CharacterBody2D, part: StringName) -> bool:
	if not bounds.grow(Footprint.CONTACT_REACH).has_point(to_local(actor.global_position)):
		return false
	for local in corners:
		var point := to_global(local)
		if actor.environment_contact(part, point, CORNER_HEIGHT, on_surface):
			return true
	return false
