extends "res://player/marker.gd"

# Multiplayer appearance only. The native marker owns the footprint, contacts,
# walk cycle, settings, and the classic (non-pixel) display.
const UPPER = 1
const LEGS = 2
const LIMBS = {
	&"upper_rope": UPPER,
	&"suit": UPPER | LEGS,
	&"armbinder": UPPER,
	&"wrist": UPPER,
	&"wrist_rope": UPPER,
	&"palm": UPPER,
	&"fingers": UPPER,
	&"tape_together": UPPER,
	&"tape_left": UPPER,
	&"tape_right": UPPER,
	&"mid_forearm": UPPER,
	&"below_elbow": UPPER,
	&"above_elbow": UPPER,
	&"mid_upper_arm": UPPER,
	&"upper_arm_top": UPPER,
	&"armbinder_wrist_band": UPPER,
	&"armbinder_upper_band": UPPER,
	&"shoulder_left": UPPER,
	&"shoulder_right": UPPER,
	&"rope_shoulder_left": UPPER,
	&"rope_shoulder_right": UPPER,
	&"thigh_root": LEGS,
	&"mid_thigh": LEGS,
	&"above_knee": LEGS,
	&"below_knee": LEGS,
	&"mid_calf": LEGS,
	&"ankle": LEGS
}
const _sheet = preload("res://multiplayer/display/field_poses.png")
var _previous = []
var restraints = 0
var fallen = false
var _left = false
var _travel = 0.
var _push = false


# Ordinary snapshots store slot numbers. The factory already supplies names.
# Neither durability ticks nor animation frames are network events.
func sync_pose(names, items, down) -> void:
	var changed = fallen != down
	fallen = down
	if not is_same(items, _previous):
		if _previous != items:
			var bits = 0
			for part in items:
				var key = part
				if part is Array:
					if part.is_empty() or not part[0] is int or part[0] < 0 or part[0] >= names.size():
						continue
					key = names[part[0]]
				bits |= LIMBS.get(key, 0)
				if bits == 3:
					break
			changed = changed or bits != restraints
			restraints = bits
		_previous = items
	if changed:
		queue_redraw()


func _physics_process(dt: float) -> void:
	var distance = (
		global_position.distance_to(_last_position)
		if pixel_mode and get_parent().posture == Actor.Posture.SUPINE
		else 0.
	)
	super._physics_process(dt)
	_travel = fmod(_travel + distance, 13.) if distance > .001 and distance < RIM_RADIUS else 0.
	var push = _travel > 6.5
	if _push != push:
		_push = push
		queue_redraw()


func _draw() -> void:
	var player = get_parent()
	if not pixel_mode or not _sheet or fallen or not player is Actor:
		super._draw()
		return
	var pose = player.posture
	var facing = Vector2.UP.rotated(global_rotation)
	var view = 0 if facing.y > .6 else (2 if facing.y < -.6 else 1)
	if absf(facing.x) > .1:
		_left = facing.x < 0.
	if not restraints and (pose == Actor.Posture.STANDING or (pose == Actor.Posture.SITTING and view == 2)):
		super._draw()
		return
	var proportions = Actor.BODY_PROPORTIONS[pose]
	var lift = _elevation(player, pose)
	_draw_guides(player, pose, proportions)
	player.techniques.draw_swing(self)
	var side = view == 1
	var flip = -1. if side and _left else 1.
	draw_set_transform(Vector2.UP.rotated(-global_rotation) * lift, -global_rotation, Vector2(flip, 1) * PIXEL_SIZE)
	_draw_pose(pose, view)
	_draw_pointer(player, proportions)


func _elevation(player, pose) -> float:
	if pose == Actor.Posture.STANDING and player.step.active:
		return 1.65 * sin(PI * player.step.phase)
	if player.bounce_left > 0.:
		var t = 1. - player.bounce_left / Actor.BOUNCE_SECONDS
		var phase = t / .62 if t < .62 else (t - .62) / .38
		return (7.5 if t < .62 else 3.2) * 4. * phase * (1. - phase)
	if player.on_stool:
		return 3.5
	if pose == Actor.Posture.SUPINE:
		return PIXEL_SIZE * (1. if _push else 0.)
	if restraints & LEGS and _frame_offset:
		return PIXEL_SIZE
	return 0.


func _part(tile: int, y: int = 0, end: int = 52, x: int = 0, right: int = 40) -> void:
	var size = Vector2(right - x, end - y)
	var corner = Vector2((tile % 6) * 40 + x, (tile / 6) * 52 + y)
	draw_texture_rect_region(_sheet, Rect2(x - 20, y - 26, size.x, size.y), Rect2(corner, size))


func _native(tile: int, y: int, end: int, dx: int = 0, dy: int = 0, x: int = 0, right: int = 40) -> void:
	draw_texture_rect_region(
		Atlas, Rect2(x - 20 + dx, y - 26 + dy, right - x, end - y), Rect2(40 * tile + x, y, right - x, end - y)
	)


# The face, fringe, star clip, and walking feet come straight from the
# character sheet. The posture sheet only needs to supply the missing limbs.
func _draw_pose(pose, view) -> void:
	var arms = restraints & UPPER
	var legs = restraints & LEGS
	match pose:
		Actor.Posture.STANDING:
			var torso = [1, 9, 11][view]
			if not arms:
				_native(view, 0, 36)
				_part(torso, 36)
			else:
				_native(view, 0, 28)
				_part(torso, 28, 35)
				if legs:
					_part(torso, 35)
				elif _frame_offset or view == 2:
					# Exclude stray hair tips at both edges of the original walk cycle.
					_native(_frame_offset + view, 35, 52, 0, 0, 13, 29)
				else:
					_part(2 if not view else 10, 35)
		Actor.Posture.CROUCHING:
			_native(view, 0, 27, 0, 2)
			if arms:
				_part([4, 12, 13][view] if legs else 18 + view, 29)
			else:
				if view == 2:
					_native(2, 27, 33, 0, 2)
				else:
					_part(3 if not view else 14, 29, 35)
				_part([4, 12, 13][view] if legs else 18 + view, 35)
		Actor.Posture.SITTING:
			if view == 2 and not arms:
				_native(11, 0, 52)
				if legs:
					_part(16, 36, 37, 16, 24)
			else:
				_native(view, 0, 27, -2 if view == 1 else 0)
				if arms:
					var chair = [15, 6, 16][view] if legs else 21 + view
					if view == 0:
						_part(1, 27, 33)
						_part(chair, 33, 52, 14, 27)
					else:
						_part(chair, 27)
				else:
					_part(17 if not view else 5, 27)
					if legs:
						if view == 0:
							_part(15, 37, 38)
						else:
							_part(6, 36, 40, 25, 30)
		Actor.Posture.SUPINE:
			if view == 0:
				_part(25 if legs else 24, 0, 16)
				_part(25 if arms else 24, 16)
				return
			if view == 2:
				_part(27 if arms else 26, 0, 38)
				_part(27 if legs else 26, 38)
				return
			_part(8 if arms else 7)
			if legs:
				# The gold boot trim is present even without a restraint. Place the
				# same two-loop ankle wrap used for the seated side view over it.
				draw_texture_rect_region(_sheet, Rect2(-12, 8, 4, 4), Rect2(25, 52 + 36, 4, 4))


# Keep the original inventory reach, windup, aiming, and cast indicators.
func _draw_guides(player, pose, proportions) -> void:
	draw_set_transform(Vector2.ZERO, -global_rotation, Vector2(1, .46))
	draw_circle(Vector2.ZERO, RIM_RADIUS, Color("#19203465"), true, -1., true)
	var arc = PI * .5
	var center = arc
	if (
		Actor.Inventory.is_hand(player.inventory.selected)
		or (player.inventory.hand_capacity == 0 and player.inventory.selected != Actor.Inventory.Slot.FEET)
	):
		var angle = Actor.HAND_HALF_ANGLE[player.body.arm_grade]
		var contacts = Actor.Contact.hand_sources(pose, player.body.upper_back_method)
		if "upper_arm" in contacts:
			angle = PI * .5
			if pose == Actor.Posture.SUPINE:
				center = -PI * .5
		elif "shoulder_left" in contacts:
			angle = PI if pose == Actor.Posture.STANDING else PI * .75
		arc = PI if angle == PI else atan2(sin(angle) * proportions.y, cos(angle) * proportions.x)
	if player.windup_elapsed > 0.:
		draw_set_transform(Vector2.ZERO, -global_rotation)
		var radius = jump_guide_radius()
		var end = -PI * .5 + TAU * minf(1., player.windup_elapsed / player.hop_windup_duration())
		draw_arc(Vector2.ZERO, radius, 0., TAU, 96, Color("#15192bdd"), 1.45, true)
		draw_arc(Vector2.ZERO, radius, -PI * .5, end, 96, Color("#ffc267"), .8, true)
		draw_circle(Vector2.from_angle(end) * radius, .86, Color("#fff5ce"), true, -1., true)
	_draw_pixel_rim(proportions, arc, center)


func _draw_pointer(player, proportions) -> void:
	var tip = arrow_base(proportions) + ARROW_SHAPE[0]
	var squeeze = Vector2(1, .72)
	draw_set_transform(tip - ARROW_SHAPE[0] * squeeze, 0, squeeze / DETAIL)
	var points = PackedVector2Array()
	for corner in ARROW_SHAPE:
		points.append(corner * DETAIL)
	draw_colored_polygon(points, Color("#ffc267"))
	points.append(points[0])
	draw_polyline(points, Color("#131a29"), .55 * DETAIL, true)
	if player.casting == Actor.BOLT:
		draw_set_transform(tip)
		var radius = (1. + 1.6 * player.bolt_charge) * player.cast_progress
		draw_circle(Vector2.ZERO, radius + 1., Color("#b38aef6a"), true, -1., true)
		draw_circle(Vector2.ZERO, radius, Color("#f3e8ff"), true, -1., true)
		if player.bolt_charge > 0.:
			draw_arc(
				Vector2.ZERO,
				radius + 1.6,
				-PI * .5,
				-PI * .5 + TAU * player.bolt_charge,
				32,
				Color("#dcbdff"),
				.5,
				true
			)
