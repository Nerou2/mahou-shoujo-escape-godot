@tool
extends "res://factory/openable.gd"

signal opened_by_player

const Stool := preload("res://pixel_top/stool.gd")
const FloorPlan := preload("res://factory/floor.gd")
const PanelArt := preload("res://factory/art/slide_panel.webp")
const Footprints := preload("res://factory/art/prop_footprints.tres")
const HALF := (FloorPlan.CELL - FloorPlan.WALL) * 0.5
const THICKNESS := 5.2
const HANDLE_INSET := 4.75
# Leave the pull accessible at the mouth of the pocket.
const TRAVEL := 2.0 * HALF - HANDLE_INSET - 2.4
const OPEN_TRAVEL := 25.0
const HANDLE_HEIGHT := THICKNESS * 0.5 + 1.15
@export var body_push_enabled := true
@export_enum("反面:-1", "正面:1") var handle_side: int = 1
var slide := 0.0
var _start_slide := 0.0
var _panel := RectangleShape2D.new()
var _leaf: CollisionShape2D
var _closed_solid: Rect2
var _sweep := RectangleShape2D.new()
var _next_panel := RectangleShape2D.new()
var _query := PhysicsShapeQueryParameters2D.new()

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_closed_solid = Footprints.shape_for(PanelArt, Vector2(2.0 * HALF, THICKNESS)).get_rect()
	_query.shape = _sweep
	_query.collision_mask = DOOR_SWEEP_MASK
	_leaf = CollisionShape2D.new()
	_leaf.shape = _panel
	add_child(_leaf)
	_update_panel()

func face_normal() -> Vector2:
	return Vector2(0, handle_side).rotated(global_rotation)

func _handle_local(side := 1) -> Vector2:
	return Vector2(-HALF + HANDLE_INSET + slide, side * handle_side * HANDLE_HEIGHT)

func interaction_point(side := 1) -> Vector2:
	return to_global(_handle_local(side))

func supports_part(actor: Actor, part: StringName) -> bool:
	# An enemy may open the panel without clearing the lock flag.
	if has_lock:
		return is_closed() and super(actor, part)
	# Pressing toward a rail stop braces the bar. The opposite push moves it.
	var push := _handle_local().x - to_local(actor.global_position).x
	if (is_closed() and push < -0.001) or (is_equal_approx(slide, TRAVEL) and push > 0.001):
		return super(actor, part)
	return false

func contains_pointer(point: Vector2) -> bool:
	return points_at_handle(point)

func survey_bounds() -> Rect2:
	return global_transform * Rect2(-HALF, -THICKNESS * 0.5 - 2, 2 * HALF, THICKNESS + 4)

func sight_leaf() -> PackedVector2Array:
	return global_transform * SightShapes.rectangle(_visible_panel(slide))

func sight_solids() -> Array[PackedVector2Array]:
	return [sight_leaf()]

func _visible_panel(offset: float) -> Rect2:
	return Rect2(-HALF + offset, -THICKNESS * 0.5, 2.0 * HALF - offset, THICKNESS)

func _solid_panel(offset: float) -> Rect2:
	var panel := _closed_solid
	panel.position.x += offset
	panel.end = Vector2(minf(panel.end.x, HALF), panel.end.y)
	return panel

func blocks_seat(point: Vector2, radius: float) -> bool:
	var at := to_local(point)
	return at.distance_to(at.clamp(_closed_solid.position, _closed_solid.end)) < radius

func _start_pull() -> void:
	_start_slide = slide

func break_panel() -> void:
	release_grip()
	breached = true
	has_lock = false
	slide = TRAVEL
	_update_panel()
	opened = true
	lock_changed.emit()
	queue_redraw()

func is_closed() -> bool:
	return is_zero_approx(slide)

func open_for_enemy(actor: Actor, _escorting := false) -> bool:
	if is_gripped():
		return false
	_slide_by(TRAVEL, actor, true)
	return is_equal_approx(slide, TRAVEL)

func close_for_enemy(actor: Actor) -> bool:
	if is_gripped():
		return false
	_slide_by(-TRAVEL, actor, true)
	return is_closed()

func opening_motion(fraction: float) -> Vector2:
	return Vector2.RIGHT.rotated(global_rotation) * TRAVEL * fraction

func _pull(motion: Vector2) -> void:
	var previous := slide
	_slide_by(motion.dot(Vector2.RIGHT.rotated(global_rotation)), _holder)
	_check_hand_slip(absf(slide - previous) / TRAVEL)

func drag_destination(displacement: Vector2) -> Vector2:
	var axis := Vector2.RIGHT.rotated(global_rotation)
	var goal := clampf(_start_slide + displacement.dot(axis), 0.0, TRAVEL)
	return _holder.global_position + axis * (goal - slide)

func push_amount(motion: Vector2, actor: Actor) -> float:
	if has_lock or not body_push_enabled or _holder:
		return 0.0
	var pos := to_local(actor.global_position)
	var proportions: Vector2 = Actor.BODY_PROPORTIONS[actor.posture]
	var broad_radius := Actor.RIM_RADIUS * maxf(proportions.x, proportions.y)
	if absf(pos.x) > HALF + broad_radius + motion.length() or absf(pos.y) > THICKNESS * 0.5 + broad_radius + motion.length():
		return 0.0
	var travel := clampf(motion.rotated(-global_rotation).x, -slide, TRAVEL - slide)
	if is_zero_approx(travel):
		return 0.0
	# The flat back can be slid along the rail. An exposed end can also be pushed edge-on.
	if pos.y * handle_side < 0.0:
		var toward_panel := face_normal() * 0.18
		if actor.marker.shape.collide_with_motion(actor.marker.global_transform, toward_panel, _panel, _leaf.global_transform, Vector2.ZERO):
			return travel
	var hit := actor.move_and_collide(motion, true)
	if hit and hit.get_collider() == self and absf(hit.get_normal().rotated(-global_rotation).x) > 0.65:
		return travel
	return 0.0

func push_if_contact(motion: Vector2, actor: Actor) -> void:
	var amount := push_amount(motion, actor)
	if not is_zero_approx(amount):
		_slide_by(amount, actor)

func _slide_by(amount: float, actor: Actor, enemy_access := false) -> void:
	if breached: return
	if has_lock and not enemy_access:
		return
	var next := clampf(slide + amount, 0.0, TRAVEL)
	var axis := Vector2.RIGHT.rotated(global_rotation)
	if _holder and not is_equal_approx(slide, next):
		var hit := PhysicsTestMotionResult2D.new()
		if _holder_sweep(axis * (next - slide), hit):
			next = slide + hit.get_travel().dot(axis)
	if is_equal_approx(slide, next):
		return
	var stool: Stool
	var shift := Vector2.ZERO
	if next < slide:
		var left := _closed_solid.position.x + next
		var hits := _closing_contacts(left, _closed_solid.position.x + slide, actor)
		if not hits.is_empty():
			if hits.size() != 1 or not hits[0].collider is Stool: return
			stool = hits[0].collider
			# The leading edge touches a chord when the seat is off the rail centre.
			var centre := to_local(stool.global_position)
			var dy := centre.y - clampf(centre.y, _closed_solid.position.y, _closed_solid.end.y)
			var edge := centre.x + sqrt(maxf(0.0, stool.radius ** 2 - dy ** 2))
			var push := clampf(edge - left, 0.0, slide - next)
			shift = stool.travel(-axis * push)
			next = minf(slide, next + push - shift.length())
			if is_equal_approx(next, slide): return
	var panel := _solid_panel(next)
	var target := actor.global_position
	if _holder:
		target = _holder.global_position + axis * (next - slide)
	_next_panel.size = panel.size
	var next_transform := global_transform * Transform2D(0.0, panel.get_center())
	if actor.marker.shape.collide(Transform2D(actor.marker.global_rotation, target), _next_panel, next_transform):
		return
	if _holder and not _move_holder(target):
		return
	if stool:
		stool.relocate(stool.position + shift)
	var was_open := opened
	slide = next
	opened = slide >= OPEN_TRAVEL
	if not enemy_access and opened and not was_open: opened_by_player.emit()
	_update_panel()
	queue_redraw()

func _closing_contacts(from_x: float, to_x: float, actor: Actor) -> Array[Dictionary]:
	# Test the newly occupied strip inside the opening, excluding masonry at either jamb.
	var clear_half := HALF - 0.1
	var left := maxf(from_x, -clear_half)
	var right := minf(to_x, clear_half)
	if right <= left:
		return []
	_sweep.size = Vector2(right - left, _closed_solid.size.y)
	_query.transform = global_transform * Transform2D(0.0, Vector2((left + right) * 0.5, _closed_solid.get_center().y))
	_query.exclude = [get_rid(), actor.get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(_query, 2)

func _update_panel() -> void:
	var panel := _solid_panel(slide)
	_panel.size = panel.size
	_leaf.position = panel.get_center()
	_leaf.force_update_transform()
	panel_moved.emit()

func _draw() -> void:
	var panel := _visible_panel(slide)
	var art := visual_panel if visual_panel else PanelArt
	var pixels := Vector2(art.get_size())
	# As the leaf enters the pocket, crop its hidden end instead of stretching the paint.
	var source := Rect2(0, 0, pixels.x * panel.size.x / (2.0 * HALF), pixels.y)
	draw_rect(Rect2(-HALF, -1.5, 2.0 * HALF, 3.0), Color("#191e2a"))
	draw_line(Vector2(-HALF, -0.8), Vector2(HALF, -0.8), Color("#abb9c1"), 0.55)
	if casts_floor_shadow:
		Shadow.paint(self, panel, 0.8)
	draw_texture_rect_region(art, panel, source)
	draw_rect(Rect2(HALF, -FloorPlan.WALL * 0.5, 2.2, FloorPlan.WALL), Color("#424e56"))
	draw_rect(Rect2(HALF + 0.5, -1.3, 1.2, 2.6), Color("#93e1c8") if opened else Color("#ffb968"))
	if has_handle:
		if double_sided_handle:
			_draw_handle(_handle_local(-1), PI if handle_side < 0 else 0.0, Vector2(6.4, 2.1))
		_draw_handle(_handle_local(), 0.0 if handle_side < 0 else PI, Vector2(6.4, 2.1))
