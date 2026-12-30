extends RefCounted

const Actor := preload("res://player/player.gd")
const Openable := preload("res://factory/openable.gd")
const Fixture := preload("res://search_fixture.gd")
const TAP_SECONDS := 0.22
const PULL_SECONDS := 0.42
const SEARCH_SECONDS := 0.42

var door: Openable
var source := &""
var finger := -1
var elapsed := 0.0
var crouched := false
var browsing: Fixture

func begin(target: Openable, action: StringName, touch: int, lowered: bool) -> void:
	door = target
	source = action
	finger = touch
	elapsed = 0.0
	crouched = lowered
	browsing = null

func cancel() -> void:
	door = null
	browsing = null

func tapped(target: Openable) -> bool:
	return target != null and target == door and source == &"" and finger < 0

func input(event: InputEvent, player: Actor) -> void:
	if not door: return
	if finger >= 0:
		if not event is InputEventScreenTouch or event.index != finger or (event.pressed and not event.canceled): return
	elif source == &"move_to_pointer" and event is InputEventMouseButton and event.canceled:
		if event.button_index != MOUSE_BUTTON_LEFT: return
	elif source == &"" or not event.is_action_released(source):
		return
	if event.is_canceled():
		if player.crouch_pickup.get("target") == door or player.grip_owner() == door:
			player.cancel_current_action(true)
		cancel()
	else:
		if player.grip_owner() == door and not player.pointer_steering:
			player._end_handle_drag()
		finger = -1
		source = &""

func advance(player: Actor, delta: float) -> void:
	if not is_instance_valid(door): return
	var pending: bool = player.crouch_pickup.get("target") == door
	if not pending and player.grip_owner() != door:
		door = null
		return
	# Holding or steering leaves the live grip with the player for slow pulls.
	var held := finger >= 0 or (source != &"" and Input.is_action_pressed(source))
	if held:
		elapsed += delta
	if (elapsed >= TAP_SECONDS or player.pointer_steering
			or not player.movement_keys().is_zero_approx() or not player.movement_stick(true).is_zero_approx()):
		door = null
		return
	if held or pending: return
	var current := door
	if (not current.can_quick_open(player,player.inventory.handle_slot) or player.busy_for_action()
			or player.restraint_controls or player.being_escorted):
		cancel()
		current.release_grip()
		return
	# A tap has no further pointer displacement. Mouse motion must not undo the stroke.
	if player._drag_goal.is_valid(): player._end_handle_drag()
	var moved := current.advance_open(delta / (PULL_SECONDS * player.action_time_factor()))
	if player.grip_owner() != current or door != current:
		door = null
		return
	if moved and not current.opened: return
	door = null
	current.release_grip()
	if current.opened and crouched:
		browsing = current.get_parent() as Fixture
	if not moved: player.action_reported.emit("拉不开，前面有阻挡", &"blocked")

func finish_browsing(player: Actor, visible_box: Fixture, moving: bool) -> void:
	if not is_instance_valid(browsing): return
	if (not player.free_to_open() or player.posture != Actor.Posture.CROUCHING
			or player.busy_for_action() or player.restraint_controls or player.grip_owner()):
		browsing = null
		return
	if browsing == visible_box and not browsing.loot.is_empty() and not moving: return
	browsing = null
	if player.can_request_posture(Actor.Posture.STANDING):
		player.set_posture(Actor.Posture.STANDING,true,true)
