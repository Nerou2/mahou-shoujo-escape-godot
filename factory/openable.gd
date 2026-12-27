@tool
extends StaticBody2D

signal panel_moved
signal lock_changed
signal open_changed

const SightShapes := preload("res://factory/sight_geometry.gd")
const Actor := preload("res://player/player.gd")
const SceneAccess := preload("res://modpanel/scene_access.gd")
var mod_temporary_grip := false
var breached := false
var casts_floor_shadow := true
var visual_panel: Texture2D
var visual_handle: Texture2D

const GripFx := preload("res://factory/grip_fx.gd")
const HandleArt := preload("res://factory/art/brass_handle.webp")
const Shadow := preload("res://factory/ground_shadow.gd")
const SLIP_CHANCE_PER_TRAVEL := 0.25
const HANDLE_HIT_RADIUS := 7.0
const HAND_REACH := Actor.Footprint.CONTACT_REACH
const DOOR_SWEEP_MASK := 1 | preload("res://factory/patrol.gd").AIRBORNE_LAYER

@export var round_knob := false
@export var double_sided_handle := false
@export var has_handle := true
@export var starts_locked := false
@export var lock_kind: StringName = &"fixture"
@onready var has_lock := starts_locked
var opened := false:
	set(value):
		if value != opened:
			opened = value
			open_changed.emit()
var _holder: Actor
var _travel_until_slip := INF
var _start_holder_pos := Vector2.ZERO
var pick_bounds := Rect2()
var passcode := ""
var is_mechanical_safe: bool:
	get: return String(lock_kind).begins_with("safe_")
var allows_magic: bool:
	get: return passcode.is_empty() and not is_mechanical_safe
var pick_difficulty := 1
var pick_label := "门锁"

func _enter_tree() -> void:
	add_to_group(&"survey_fixtures")

func survey_bounds() -> Rect2:
	return global_transform * pick_bounds

func unlock(entered := "") -> bool:
	if not has_lock or entered != passcode:
		return false
	has_lock = false
	queue_redraw()
	lock_changed.emit()
	return true

func lock_tool_slot(actor: Actor) -> int:
	if not passcode.is_empty(): return -1
	var side := handle_side_toward(actor.global_position)
	var point := interaction_point(side)
	if not has_lock or (actor.global_position - point).dot(face_normal()) * side <= 0.0:
		return -1
	if actor.global_position.distance_to(point) > HAND_REACH:
		return -1
	var preferred := actor.inventory.selected
	var fallback := -1
	for slot: int in Actor.PICKUP_ORDER:
		var tool := actor.inventory.item_at(slot)
		if not tool or not tool.opens_lock(lock_kind):
			continue
		if tool.use_method == Actor.Body.Binding.Method.PICK and not Actor.Inventory.is_hand(slot):
			continue
		if not SceneAccess.tool_reaches(actor,slot,point,Actor.Item.Height.MEDIUM):
			continue
		if slot == preferred:
			return slot
		if fallback < 0 or (tool.reusable and not actor.inventory.item_at(fallback).reusable):
			fallback = slot
	return fallback

func is_gripped() -> bool:
	return is_instance_valid(_holder)

func interaction_point(_side := 1) -> Vector2:
	return global_position

func face_normal() -> Vector2:
	return Vector2.DOWN.rotated(global_rotation)

func contains_pointer(point: Vector2) -> bool:
	return pick_bounds.has_point(to_local(point))

func handle_side_toward(point: Vector2) -> int:
	if double_sided_handle and point.distance_squared_to(interaction_point(-1)) < point.distance_squared_to(interaction_point()):
		return -1
	return 1

func handle_toward(point: Vector2) -> Vector2:
	return interaction_point(handle_side_toward(point))

func supports_part(actor: Actor, part: StringName) -> bool:
	if not has_handle or round_knob or breached or is_gripped():
		return false
	var side := handle_side_toward(actor.global_position)
	var handle := interaction_point(side)
	return (actor.global_position - handle).dot(face_normal()) * side > 0.0 and actor.environment_contact(part, handle, Actor.Item.Height.MEDIUM)

# Map doors have fixed frames. The envelope includes the handle on either side.
func map_pointer_bounds() -> Rect2:
	return survey_bounds().grow(HANDLE_HIT_RADIUS)

func points_at_handle(point: Vector2) -> bool:
	return has_handle and point.distance_squared_to(handle_toward(point)) <= HANDLE_HIT_RADIUS * HANDLE_HIT_RADIUS

func grip_slot(actor: Actor) -> int:
	return actor.grip_slot(handle_toward(actor.global_position), round_knob) if has_handle else -1

func _mod_reaches_handle(actor: Actor, handle: Vector2) -> bool:
	return SceneAccess.hand_reaches(actor,handle,Actor.Item.Height.MEDIUM)

func reachable_grip_slot(actor: Actor) -> int:
	var side := handle_side_toward(actor.global_position)
	var handle := interaction_point(side)
	var offset := actor.global_position - handle
	if _holder or offset.length_squared() > HAND_REACH * HAND_REACH or offset.dot(face_normal()) * side <= 0.0:
		return -1
	var slot := grip_slot(actor)
	if slot < 0 and has_handle and passcode.is_empty() and not actor.zipper_hook and actor.inventory.handle_slot < 0 and _mod_reaches_handle(actor,handle):
		slot = Actor.Inventory.Slot.LEFT_HAND
	if slot >= 0 and actor.posture == Actor.Posture.SUPINE:
		var heading := (-offset).angle() - PI * 0.5
		if actor.marker.turn_center(actor.posture, heading, false) == Vector2.INF:
			return -1
	return slot

func reach_distance(actor: Actor) -> float:
	if _holder == actor:
		return 0.0
	return actor.global_position.distance_to(handle_toward(actor.global_position)) if reachable_grip_slot(actor) >= 0 else INF

func interaction_label(actor: Actor, slot: int = lock_tool_slot(actor) if has_lock else grip_slot(actor)) -> String:
	if has_lock:
		if not passcode.is_empty(): return "输入密码" if slot >= 0 else "需要自由的手指或脚趾"
		if slot < 0:
			return "已锁"
		var tool := actor.inventory.item_at(slot)
		return "撬锁" if tool.use_method == Actor.Body.Binding.Method.PICK else "钥匙开锁"
	if _holder == actor:
		return "松开把手"
	if slot == Actor.Inventory.Slot.MOUTH:
		return "咬住把手"
	return "勾住把手" if actor.posture == Actor.Posture.SUPINE else "抓住把手"

func grab(actor: Actor) -> bool:
	if has_lock: return false
	var slot := reachable_grip_slot(actor)
	var temporary := slot >= 0 and SceneAccess.enabled() and grip_slot(actor) < 0
	if not attach_grip(actor,slot,temporary):
		return false
	GripFx.new().play(self, actor, false)
	return true

# Restored grips already have a slot and can be partway through a pull.
func attach_grip(actor: Actor, slot: int, temporary := false) -> bool:
	if breached: return false
	if not actor.inventory.hold_handle(slot):
		if not temporary or not SceneAccess.enabled() or not Actor.Inventory.is_hand(slot) or actor.inventory.handle_slot >= 0: return false
		# 单独占用握把，不扩充物品栏，也不挪动手里的物品。
		actor.inventory.handle_slot = slot
		actor.inventory.changed.emit()
	mod_temporary_grip = temporary
	_holder = actor
	# Sample the distance once. Only actual panel travel consumes it, regardless of frame rate.
	_travel_until_slip = INF
	if Actor.Inventory.is_hand(slot) and actor.inventory.item_at(slot):
		_travel_until_slip = log(maxf(randf(), 0.000001)) / log(1.0 - SLIP_CHANCE_PER_TRAVEL)
	actor.begin_grip(handle_toward(actor.global_position), _pull, round_knob, _reverse_axis())
	actor.posture_changed.connect(_release_on_posture)
	actor.grip_invalidated.connect(release_grip)
	_reset_pull_origin()
	queue_redraw()
	return true

func _check_hand_slip(travel_fraction: float) -> void:
	if not _holder or travel_fraction <= 0.0 or is_inf(_travel_until_slip):
		return
	var bag := _holder.inventory
	if not Actor.Inventory.is_hand(bag.handle_slot) or not bag.item_at(bag.handle_slot):
		return
	_travel_until_slip -= travel_fraction
	if _travel_until_slip <= 0.0:
		var actor := _holder
		GripFx.new().play(self, actor, true)
		release_grip()
		actor.action_reported.emit("手滑了，没握住把手", &"release")

func _reset_pull_origin() -> void:
	_start_holder_pos = _holder.global_position
	_start_pull()

func pointer_destination(displacement: Vector2, reset_origin := false) -> Vector2:
	if reset_origin:
		_reset_pull_origin()
	return drag_destination(displacement)

func release_grip() -> void:
	if not _holder:
		return
	mod_temporary_grip = false
	_holder.posture_changed.disconnect(_release_on_posture)
	_holder.grip_invalidated.disconnect(release_grip)
	_holder.end_grip()
	_holder = null
	queue_redraw()

func _release_on_posture(_posture: Actor.Posture) -> void:
	release_grip()

func _exit_tree() -> void:
	if is_instance_valid(_holder):
		release_grip()

func _gripped_panel() -> PhysicsBody2D:
	return self

func _draw_handle(contact: Vector2, rotation_angle: float, handle_size: Vector2) -> void:
	# The outer brass bar stays on the same point used by the grip constraint.
	draw_set_transform(contact, rotation_angle)
	var rect := Rect2(-handle_size * Vector2(0.5, 0.16), handle_size)
	draw_texture_rect(visual_handle if visual_handle else HandleArt, rect, false, Color.WHITE if _holder else Color("#ffdfb9"))
	if visual_handle and not round_knob:
		# Two exposed metal shoulders on the outside of the pull.
		for x in [rect.position.x, rect.end.x - 1.05]:
			draw_rect(Rect2(x, rect.position.y, 1.05, 1.55), Color("#253543"))
			draw_rect(Rect2(x + 0.15, rect.position.y + 0.14, 0.75, 1.0), Color("#88a5b2"))
			draw_rect(Rect2(x + 0.15, rect.position.y + 0.14, 0.75, 0.38), Color("#ecf8f3"))
	draw_set_transform(Vector2.ZERO)

# Only a joint move may ignore the leaf's old pose. A pivot about a fixed
# handle must still collide with the leaf, including on a restored grip.
func _holder_sweep(motion: Vector2, result: PhysicsTestMotionResult2D = null) -> bool:
	var query := PhysicsTestMotionParameters2D.new()
	query.from = _holder.global_transform
	query.motion = motion
	query.margin = 0.001
	query.exclude_bodies = [_gripped_panel().get_rid()]
	return PhysicsServer2D.body_test_motion(_holder.get_rid(), query, result)

func _move_holder(target: Vector2, rotation_delta := 0.0) -> bool:
	if not _holder.support_allows_pose(target, _holder.marker.global_rotation + rotation_delta, _holder.posture):
		return false
	var motion := target - _holder.global_position
	if _holder_sweep(motion):
		return false
	if not is_zero_approx(rotation_delta) and _holder.posture != Actor.Posture.STANDING:
		var heading := _holder.marker.global_rotation + rotation_delta
		if _holder.marker.fit_center(_holder.posture, target, heading, false, _gripped_panel().get_rid()) == Vector2.INF:
			return false
	_holder.global_position = target
	_holder.marker.rotation += rotation_delta
	_holder.force_update_transform()
	_holder.marker.force_update_transform()
	_holder.queue_redraw()
	return true

func _reverse_axis() -> Vector2:
	return Vector2.ZERO

func _start_pull() -> void:
	pass

func _pull(_motion: Vector2) -> void:
	pass

func mouse_swivel(motion: Vector2) -> float:
	return motion.dot(face_normal()) / maxf(8.0, _holder.global_position.distance_to(handle_toward(_holder.global_position)))

func drag_destination(displacement: Vector2) -> Vector2:
	return _start_holder_pos + displacement

func push_amount(_motion: Vector2, _actor: Actor) -> float:
	return 0.0

func push_if_contact(_motion: Vector2, _actor: Actor) -> void:
	pass

func close_for_enemy(_actor:Actor)->bool:
	return false

func secure_after_escort(actor: Actor) -> bool:
	if not close_for_enemy(actor):
		return false
	if not has_lock:
		has_lock = true
		lock_changed.emit()
		queue_redraw()
	return true
