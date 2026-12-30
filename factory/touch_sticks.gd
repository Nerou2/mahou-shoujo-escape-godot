extends Control

# One coordinate system for all sticks. The owner chooses which presses belong to play.
enum Mode { MOVE, SIDES, DIRECTIONS, STRIKE }
const RADIUS := 76.0
const STRIKE_ENGAGE := 26.0
const RELEASE := 14.0
const MOVE_ENGAGE := 18.0
const TURN_MARGIN := 8.0
const SPRINT_ON := 120.0
const SPRINT_OFF := 96.0
const MOVE_LIMIT := SPRINT_ON + 16.0
const MINT := Color("#89f4e0")
const INK := Color("#10192bc9")
signal changed(axis: Vector2)
signal tapped(point: Vector2)

class Contact:
	var origin: Vector2
	var offset := Vector2.ZERO
	var axis := Vector2.ZERO
	var moved := false
	var button := false

var mode: Mode
var sprinting := false
var contacts: Dictionary[int, Contact] = {}

func _init(kind: Mode) -> void:
	mode = kind
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 10

func press_side(id: int, side: int) -> void:
	var finger := Contact.new()
	finger.button = true
	finger.axis = Vector2.LEFT if side == 0 else Vector2.RIGHT
	contacts[id] = finger
	changed.emit(finger.axis)

func begin(id: int, point: Vector2) -> void:
	if not contacts.is_empty() and mode != Mode.SIDES: return
	var finger := Contact.new()
	finger.origin = point
	contacts[id] = finger

func drag(id: int, point: Vector2) -> void:
	var finger := contacts.get(id) as Contact
	if not finger or finger.button: return
	var delta := point - finger.origin
	if mode == Mode.SIDES:
		delta.y = 0
	elif mode == Mode.MOVE and delta.length_squared() > MOVE_LIMIT * MOVE_LIMIT:
		# Follow long swipes so a reversal never has to cross the entire screen.
		delta = delta.limit_length(MOVE_LIMIT)
		finger.origin = point - delta
	var distance := delta.length()
	finger.offset = delta if distance <= RADIUS else (delta / distance) * RADIUS
	var axis := Vector2.ZERO
	var was_sprinting := sprinting
	if mode == Mode.MOVE:
		sprinting = distance >= (SPRINT_OFF if sprinting else SPRINT_ON)
		if distance >= (MOVE_ENGAGE if finger.axis.is_zero_approx() else RELEASE):
			axis = (delta / distance) * clampf((distance - RELEASE) / (RADIUS - RELEASE), 0.0, 1.0)
	elif mode == Mode.STRIKE:
		# A flick and its return stroke belong to the same strike.
		if finger.moved or distance >= STRIKE_ENGAGE: axis = Vector2.RIGHT
	elif distance >= (MOVE_ENGAGE if finger.axis == Vector2.ZERO else RELEASE):
		if absf(delta.x) >= absf(delta.y):
			axis.x = signf(delta.x)
		else:
			axis.y = signf(delta.y)
		if mode == Mode.DIRECTIONS:
			# Wait for a clear direction both on first contact and during turns.
			if finger.axis == Vector2.ZERO and absf(absf(delta.x) - absf(delta.y)) < TURN_MARGIN:
				axis = Vector2.ZERO
			elif delta.dot(finger.axis) > 0 and delta.dot(axis - finger.axis) < TURN_MARGIN:
				axis = finger.axis
	if axis != finger.axis or sprinting != was_sprinting:
		finger.axis = axis
		finger.moved = true
		changed.emit(axis)
	if finger.moved: queue_redraw()

func end(id: int, canceled: bool) -> void:
	var finger := contacts.get(id) as Contact
	if not finger: return
	contacts.erase(id)
	sprinting = false
	if finger.axis != Vector2.ZERO: changed.emit(Vector2.ZERO)
	if not canceled and not finger.button and not finger.moved: tapped.emit(finger.origin)
	queue_redraw()

func clear() -> void:
	if contacts.is_empty(): return
	contacts.clear()
	sprinting = false
	changed.emit(Vector2.ZERO)
	queue_redraw()

func held(x: float) -> bool:
	for id in contacts:
		if contacts[id].axis.x == x: return true
	return false

func touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed: begin(event.index, event.position)
		else: end(event.index, event.canceled)
	elif event is InputEventScreenDrag:
		drag(event.index, event.position)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED or what == NOTIFICATION_WM_SIZE_CHANGED:
		clear()

func _draw() -> void:
	for id in contacts:
		var finger := contacts[id]
		if not finger.moved: continue
		var center := finger.origin
		var thumb := center + finger.offset
		draw_circle(center, RADIUS, INK, true, -1, true)
		draw_arc(center, RADIUS, 0, TAU, 72, Color("#b6dcff99"), 2.5, true)
		if sprinting:
			var heading := finger.axis.angle()
			for radius in [RADIUS + 34, RADIUS + 44]:
				draw_arc(center, radius, heading - 0.32, heading + 0.32, 16, Color("#ffce87"), 5, true)
		for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			if mode == Mode.SIDES and dir.y != 0: continue
			var tip: Vector2 = center + dir * (RADIUS - 8.0)
			var base: Vector2 = tip - dir * 9.0
			var normal: Vector2 = dir.orthogonal() * 8.0
			var lit := mode != Mode.STRIKE and finger.axis.dot(dir) > 0.5
			draw_polyline(PackedVector2Array([base - normal, tip, base + normal]), MINT if lit else Color("#aac6dd9c"), 4, true)
		draw_line(center, thumb, Color("#85ebd957"), 10, true)
		draw_circle(center, 5, MINT, true, -1, true)
		draw_circle(thumb, 26, Color("#345b70dc"), true, -1, true)
		draw_arc(thumb, 26, 0, TAU, 40, MINT, 3, true)
