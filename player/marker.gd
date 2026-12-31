@tool
extends "res://player/footprint.gd"

const Actor := preload("res://player/player.gd")
const RIM_RADIUS := Actor.RIM_RADIUS
const Field := preload("res://player/field_poses.gd")
const Outfit := preload("res://factory/display_options.gd")
const CELL := Vector2(40,52)
# Only the sprite and its guide scale up. Contact tests still use the footprint.
const PIXEL_SIZE := RIM_RADIUS * 1.38 / 18.0
const PIXEL_RIM := PIXEL_SIZE * 23.0
const WALK := [3,0,6,0]
const DETAIL := 4.0
const DOT_RADIUS := 2.68
var pixel_mode := true
const LAND_TIME := 0.21
const HIT_TIME := 0.26
var _landing := 0.0
var _hurt := 0.0
var _walk_distance := 0.0
var _stride := 0.0
var _frame_offset := 0

func _ready() -> void:
	super()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not Engine.is_editor_hint():
		var player := get_parent() as Actor
		player.walked.connect(_on_walked)
		player.hop_landed.connect(func(_running):
			if pixel_mode: _landing = LAND_TIME)
		player.impacted.connect(func():
			if pixel_mode and _hurt <= 0.0: _hurt = HIT_TIME)
		player.posture_changed.connect(queue_redraw.unbind(1))
		player.inventory.changed.connect(queue_redraw)
		use_pixels(Outfit.pixel_enabled())
	else:
		set_physics_process(false)

func use_pixels(enabled: bool) -> void:
	pixel_mode = enabled
	_landing = 0.0
	_hurt = 0.0
	_stride = 0.0
	_frame_offset = 0
	_walk_distance = 0.0
	set_notify_local_transform(enabled)
	set_physics_process(enabled)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		queue_redraw()

func _on_walked(distance: float, delta: float) -> void:
	if pixel_mode:
		_walk_distance = Actor.stride_fraction(distance, delta)

# Only walking drives footsteps. A landing, teleport or change of pose must not start a stride.
func _physics_process(delta: float) -> void:
	var next := 0
	if _hurt > 0.0 or _landing > 0.0 or _walk_distance > 0.0 or _stride > 0.0:
		_hurt = maxf(0.0, _hurt - delta)
		_landing = maxf(0.0, _landing - delta)
		queue_redraw()
	if _walk_distance > 0.0:
		next = WALK[int(_stride * 2.0)]
		_stride = fmod(_stride + _walk_distance, 2.0)
		_walk_distance = 0.0
	else:
		_stride = 0.0
	if next != _frame_offset:
		_frame_offset = next
		queue_redraw()

static func _pose_row(body: Actor.Body) -> int:
	if not body: return 0
	var arms: bool = body.trait_of("arm_bound") > 0 or body.upper_rope != null or body.is_worn(&"shoulder_left") or body.is_worn(&"shoulder_right")
	var legs: bool = body.trait_of("leg_bound") > 0 or body.is_worn(&"ankle")
	return int(arms) + 2 * int(legs)

static func base_sheet(style: int, pose: int) -> Texture2D:
	if style == Outfit.MarkerStyle.ORIGINAL and pose == Actor.Posture.STANDING: return Field.Standing
	return Field.Original

static func draw_actor(canvas: Node2D, pose: int, heading: float, center: Vector2, pixel_size: float, stride := 0, body: Actor.Body = null, jumping := false, motion := Transform2D.IDENTITY) -> void:
	var facing := Vector2.UP.rotated(heading)
	var view := 0 if facing.y > 0.6 else (2 if facing.y < -0.6 else 1)
	var style := Outfit.marker_style
	var lying := pose == Actor.Posture.SUPINE
	var transformed: bool = body != null and body.miracle_rank > 0
	var pr4 := style == Outfit.MarkerStyle.PR4 and not transformed
	var rotate := lying and not pr4
	var flip := -1.0 if not rotate and view == 1 and facing.x < 0 else 1.0
	var angle := heading if rotate else 0.0
	var target := Rect2(-CELL * 0.5, CELL)
	var row := _pose_row(body) if pr4 else 0
	if pr4 and stride and (lying or (row & 2 and not jumping)):
		center += Vector2.UP.rotated(-canvas.global_rotation) * pixel_size
	var anchor := Transform2D(-canvas.global_rotation, center)
	canvas.draw_set_transform_matrix(anchor * motion * Transform2D(angle, Vector2(flip, 1.0) * pixel_size, 0.0, Vector2.ZERO))
	if transformed:
		_draw_miracle(canvas, 0 if lying else view, stride, pose)
	elif pr4 and (row or pose != Actor.Posture.STANDING):
		Field.draw(canvas, pose, view, stride, row)
	elif lying:
		Field.draw_supine(canvas)
	elif pose == Actor.Posture.CROUCHING:
		Field.draw_crouch(canvas, view)
	else:
		var tile := (9 if pose == Actor.Posture.SITTING else stride) + view
		canvas.draw_texture_rect_region(base_sheet(style, pose), target, Rect2(Vector2.RIGHT * tile * CELL.x, CELL))
	var actor := body.get_parent() as Actor if body else null
	if actor and actor.build.progress.wears_santa_hat:
		Field.draw_hat(canvas, pose, view, stride, pr4, row)

static func _draw_miracle(canvas: Node2D, view: int, stride: int, pose: int) -> void:
	const Ink := Color("#462765")
	const Violet := Color("#9160d6")
	const Light := Color("#d8b5ff")
	const Snow := Color("#fff6ff")
	var seated := pose == Actor.Posture.SITTING or pose == Actor.Posture.CROUCHING
	var y := 6 if seated else 2
	var swing := 0 if seated or not stride else (1 if stride==3 else -1)
	for side in [-1,1]:
		var x: int = side*3-2+(2 if seated and view==1 else 0)
		var heel: int = 16+side*swing
		canvas.draw_rect(Rect2(x,y+5,5,heel-y-2),Ink)
		canvas.draw_rect(Rect2(x+1,y+5,3,heel-y-5),Snow)
		canvas.draw_rect(Rect2(x+1,heel,3,2),Violet)
		canvas.draw_rect(Rect2(x,heel-2,4,1),Light)
		canvas.draw_rect(Rect2(side*6-2,y,4,6),Ink)
		canvas.draw_rect(Rect2(side*6-1,y,2,5),Snow)
	canvas.draw_rect(Rect2(-5,y,11,6),Ink)
	canvas.draw_rect(Rect2(-4,y,9,6),Snow)
	for n in 6:
		var w := 5+mini(n,4)
		canvas.draw_rect(Rect2(-w,y+4+n,w*2+1,1),Ink)
		canvas.draw_rect(Rect2(1-w,y+4+n,w*2-1,1),[Violet,Light,Light,Violet,Snow,Ink][n])
	for x in [-6,-2,2,6]:
		canvas.draw_rect(Rect2(x,y+6,2,2),Violet)
		canvas.draw_rect(Rect2(x,y+9,2,1),Snow)
	var tile := stride+view
	var h := 32 if view==2 else 28
	canvas.draw_texture_rect_region(Field.Standing,Rect2(-20,y-28,40,h),Rect2(tile*40,0,40,h))
	var bow := 4 if view==1 else 0
	canvas.draw_rect(Rect2(bow-3,y,7,3),Violet)
	canvas.draw_rect(Rect2(bow-1,y+1,3,2),Color("#ff62b6"))
	canvas.draw_rect(Rect2(bow,y+1,1,1),Snow)
	var wing := 11 if view==2 else -11
	canvas.draw_rect(Rect2(wing-1,y-13,3,1),Snow)
	canvas.draw_rect(Rect2(wing-1,y-12,2,2),Snow)

func _draw_pixel_rim(proportions: Vector2, half_arc: float, center: float) -> void:
	# The tip stays at the real interaction point. Leave room for it in the front arc.
	draw_set_transform(Vector2.ZERO, 0.0, proportions / DETAIL)
	var radius := PIXEL_RIM * DETAIL
	var start := -PI * 0.5 + 0.32
	var end := PI * 1.5 - 0.32
	var left := center - half_arc
	var right := center + half_arc
	draw_arc(Vector2.ZERO, radius, start, end, 96, Color("#101726d9"), 1.06 * DETAIL, true)
	draw_arc(Vector2.ZERO, radius, start, end, 96, Color("#c1cee684"), 0.24 * DETAIL, true)
	draw_arc(Vector2.ZERO, radius, left, right, 64, Color("#fff4da"), 0.61 * DETAIL, true)
	if half_arc == PI:
		return
	for angle in [left, right]:
		var dir := Vector2.from_angle(angle)
		draw_line(dir * (radius - 0.65 * DETAIL), dir * (radius + 0.65 * DETAIL), Color("#fff4da"), 0.44 * DETAIL, true)

func _draw_classic(lift: Vector2, proportions: Vector2, half_arc: float, dot_scale: float, center: float) -> void:
	draw_set_transform(lift, 0.0, proportions / DETAIL)
	var paper := Color("#fff6e8")
	var ink := Color("#131a29")
	draw_circle(Vector2.ZERO, RIM_RADIUS * DETAIL, Color("#29394822"), true, -1, true)
	draw_arc(Vector2.ZERO, RIM_RADIUS * DETAIL, 0, TAU, 96, Color("#273141c4"), 1.37 * DETAIL, true)
	draw_arc(Vector2.ZERO, RIM_RADIUS * DETAIL, 0, TAU, 96, paper, 0.92 * DETAIL, true)
	if half_arc < PI:
		draw_arc(Vector2.ZERO, RIM_RADIUS * DETAIL, center + half_arc, center + TAU - half_arc, 72, ink, 0.72 * DETAIL, true)
	draw_set_transform(lift, 0.0, proportions * dot_scale / DETAIL)
	draw_circle(Vector2.ZERO, (DOT_RADIUS + 0.42) * DETAIL, paper, true, -1, true)
	draw_circle(Vector2.ZERO, DOT_RADIUS * DETAIL, ink, true, -1, true)

func jump_guide_radius() -> float:
	return (PIXEL_RIM if pixel_mode else RIM_RADIUS) + 1.7

# Screen-space squash around the feet. The footprint, arrow and hit tests stay fixed.
func _sprite_motion(player: Actor, jumping: bool) -> Transform2D:
	var shift := Vector2.ZERO
	var roll := 0.0
	var stretch := 0.0
	var standing := player.posture == Actor.Posture.STANDING
	var pivot := 19.0 * PIXEL_SIZE if standing else 0.0
	if player.bounce_left > 0.0:
		var t := 1.0 - player.bounce_left / Actor.BOUNCE_SECONDS
		var phase := t / 0.62 if t < 0.62 else (t - 0.62) / 0.38
		var weight := 1.0 if t < 0.62 else 0.47
		stretch = -0.22 * cos(TAU * phase) * weight * (1.0 - smoothstep(0.84, 1.0, t))
		roll = sin(t * TAU * 1.7) * (1.0 - t) * 0.48
		shift.x = sin(t * TAU) * (1.0 - t) * 2.0
	elif jumping:
		stretch = 0.15 * cos(PI * player.step.phase) + 0.05
		roll = sin(TAU * player.step.phase) * 0.08
	elif player.windup_elapsed > 0.0:
		stretch = -0.18 * smoothstep(0.0, player.hop_windup_duration(), player.windup_elapsed)
	elif _landing > 0.0 and standing:
		var t := 1.0 - _landing / LAND_TIME
		stretch = -0.24 * cos(t * TAU) * (1.0 - t) * (1.0 - t)
	elif _walk_distance > 0.0 or _stride > 0.0:
		var stride := sin(PI * _stride)
		var rise := stride * stride
		var weight := 1.0 if standing else 0.52
		shift = Vector2(stride * 0.55, -rise * 1.45) * weight
		roll = stride * 0.075 * weight
		stretch = (rise - 0.5) * 0.105 * weight
	var move := player.techniques
	if move.swing_left > 0.0 and player.bounce_left <= 0.0:
		var t := 1.0 - move.swing_left / move.swing_seconds()
		var kick := move.swing == Actor.Techniques.Move.KICK
		var reach := sin(PI * pow(t, 0.7))
		var push := reach - 0.34 * sin(t * TAU + PI * 0.5) * (1.0 - t)
		var axis := Vector2.UP.rotated(move.swing_angle)
		if not kick and move.gun_rank == move.Firearm.SNIPER:
			shift -= axis * reach * 4.6
		else:
			shift += axis * push * (-2.3 if move.swing_ranged or (not kick and move.gun_rank) else 2.1)
		roll += (0.23 if kick else 0.12 * move.hand_side) * push
		stretch += sin(t * TAU) * (0.14 if kick else 0.09)
	if _hurt > 0.0 and player.bounce_left <= 0.0:
		var t := 1.0 - _hurt / HIT_TIME
		var recoil := sin(t * TAU * 1.75) * (1.0 - t)
		shift += Vector2(recoil * 1.8, -absf(recoil) * 1.4)
		roll -= recoil * 0.2
		stretch -= recoil * 0.16
	shift.y -= pivot * stretch
	return Transform2D(roll, Vector2(1.0 - stretch * 0.72, 1.0 + stretch), 0.0, shift)

func _draw_table_cover() -> void:
	draw_set_transform(Vector2.UP.rotated(-global_rotation) * 18.0, -global_rotation)
	var mint := Color("#85f4de")
	draw_circle(Vector2.ZERO,4.8,Color("#101d2df2"),true,-1,true)
	draw_arc(Vector2.ZERO,4.6,0.0,TAU,32,Color("#68cbbebb"),0.42,true)
	draw_rect(Rect2(-3.3,-2,6.6,0.85),mint)
	for x: float in [-2.9,2.3]:
		draw_rect(Rect2(x,-1.2,0.6,3.2),mint)
	draw_circle(Vector2(1.25,1.0),0.68,Color.WHITE,true,-1,true)
	draw_line(Vector2(-1.8,1.26),Vector2(0.4,1.26),Color.WHITE,0.82,true)

func _draw() -> void:
	var lift := Vector2.ZERO
	var proportions := Vector2.ONE
	var pose := Actor.Posture.STANDING
	var jumping := false
	var dot_scale := 1.0
	var half_arc := PI * 0.5
	var arc_center := PI * 0.5
	if not Engine.is_editor_hint():
		var player := get_parent() as Actor
		pose = player.posture
		proportions = Actor.BODY_PROPORTIONS[pose]
		if player.on_stool and pixel_mode:
			lift = Vector2.UP.rotated(-global_rotation) * 3.5
		if player.bounce_left > 0.0:
			var t := 1.0 - player.bounce_left / Actor.BOUNCE_SECONDS
			var first := t < 0.62
			var phase := t / 0.62 if first else (t - 0.62) / 0.38
			lift = Vector2.UP.rotated(-global_rotation) * (7.5 if first else 3.2) * 4.0 * phase * (1.0 - phase)
			draw_set_transform(Vector2.ZERO, -global_rotation, Vector2(1.0, 0.46))
			draw_circle(Vector2.ZERO, RIM_RADIUS, Color("#19203465"), true, -1, true)
		if Actor.Inventory.is_hand(player.inventory.selected) or (player.inventory.hand_capacity == 0 and player.inventory.selected != Actor.Inventory.Slot.FEET):
			var half_angle: float = Actor.HAND_HALF_ANGLE[player.body.trait_of("arm_bound")]
			var sources := Actor.Contact.hand_sources(pose, player.body.upper_back_method)
			if player.body.wearing_jacket():
				half_angle = PI * 0.5
				arc_center = -PI * 0.5
			elif &"upper_arm" in sources:
				half_angle = PI * 0.5
				if pose == Actor.Posture.SUPINE: arc_center = -PI * 0.5
			elif &"shoulder_left" in sources:
				half_angle = PI if pose == Actor.Posture.STANDING else PI * 0.75
			half_arc = PI if half_angle == PI else atan2(sin(half_angle) * proportions.y, cos(half_angle) * proportions.x)
		if player.posture == Actor.Posture.CROUCHING:
			dot_scale = 0.68
		jumping = pose == Actor.Posture.STANDING and player.step.active
		if jumping:
			if pixel_mode:
				lift = Vector2.UP.rotated(-global_rotation) * 4.6 * sin(PI * player.step.phase)
			else:
				dot_scale += 0.18 * sin(PI * player.step.phase)
		if player.windup_elapsed > 0.0:
			draw_set_transform(Vector2.ZERO, -global_rotation)
			var radius := jump_guide_radius()
			var end := -PI * 0.5 + TAU * minf(1.0, player.windup_elapsed / player.hop_windup_duration())
			draw_arc(Vector2.ZERO, radius, 0, TAU, 96, Color("#15192bdd"), 1.45, true)
			draw_arc(Vector2.ZERO, radius, -PI * 0.5, end, 96, Color("#ffc267"), 0.8, true)
			draw_circle(Vector2.from_angle(end) * radius, 0.86, Color("#fff5ce"), true, -1, true)
	var ink := Color("#131a29")
	# A jumping sprite rises above its ground footprint.
	var origin := Vector2.ZERO if pixel_mode else lift
	if pixel_mode:
		_draw_pixel_rim(proportions, half_arc, arc_center)
		if not Engine.is_editor_hint():
			(get_parent() as Actor).techniques.draw_swing(self)
		var body: Actor.Body = null if Engine.is_editor_hint() else (get_parent() as Actor).body
		if pose == Actor.Posture.SUPINE and Outfit.marker_style != Outfit.MarkerStyle.PR4:
			lift += Vector2.DOWN * PIXEL_SIZE * 1.5
		var motion := Transform2D.IDENTITY
		if not Engine.is_editor_hint():
			motion = _sprite_motion(get_parent() as Actor, jumping)
		if jumping or _landing > 0.0:
			draw_set_transform(Vector2.DOWN.rotated(-global_rotation) * 19.0 * PIXEL_SIZE, -global_rotation, Vector2(1, 0.28))
			draw_circle(Vector2.ZERO, 6.0 if jumping else 7.5, Color("#10162862"), true, -1, true)
		draw_actor(self, pose, global_rotation, lift, PIXEL_SIZE, _frame_offset, body, jumping, motion)
	else:
		_draw_classic(lift, proportions, half_arc, dot_scale, arc_center)
	# Shorten the pixel arrow from its base, keeping the tip on the interaction point.
	var arrow_tip := arrow_base(proportions) + ARROW_SHAPE[0] + origin
	var arrow_scale := Vector2(1.0, 0.72) if pixel_mode else Vector2.ONE
	draw_set_transform(arrow_tip - ARROW_SHAPE[0] * arrow_scale, 0.0, arrow_scale / DETAIL)
	var tip := PackedVector2Array()
	for corner: Vector2 in ARROW_SHAPE:
		tip.append(corner * DETAIL)
	draw_colored_polygon(tip, Color("#ffc267"))
	tip.append(tip[0])
	draw_polyline(tip, ink, 0.55 * DETAIL, true)
	if not Engine.is_editor_hint():
		var player := get_parent() as Actor
		if not pixel_mode:
			player.techniques.draw_swing(self)
		player.techniques.draw_contact(self)
		if player.under_table(): _draw_table_cover()
		if player.casting == Actor.BOLT:
			draw_set_transform(arrow_tip)
			var radius := (1.0 + 1.6 * player.bolt_charge) * player.cast_progress
			draw_circle(Vector2.ZERO, radius + 1.0, Color("#b38aef6a"), true, -1, true)
			draw_circle(Vector2.ZERO, radius, Color("#f3e8ff"), true, -1, true)
			if player.bolt_charge > 0.0:
				draw_arc(Vector2.ZERO, radius + 1.6, -PI/2, -PI/2 + TAU * player.bolt_charge, 32, Color("#dcbdff"), 0.5, true)
