extends Control

const Keys := preload("res://factory/key_bindings.gd")

const Playfield := preload("res://factory/playfield.gd")
const WindowSkin := preload("res://factory/folded_page.gd")
var window_skin := WindowSkin.new()
const Actor := preload("res://player/player.gd")
const Marker := preload("res://player/marker.gd")
const DIRECTIONS := {JOY_BUTTON_DPAD_UP: KEY_W, JOY_BUTTON_DPAD_LEFT: KEY_A, JOY_BUTTON_DPAD_DOWN: KEY_S, JOY_BUTTON_DPAD_RIGHT: KEY_D}
const ARROWS := {KEY_W: Vector2.UP, KEY_A: Vector2.LEFT, KEY_S: Vector2.DOWN, KEY_D: Vector2.RIGHT}
const MINT := Color("#89f4e0")
const GOLD := Color("#ffcd90")
const ALERT := Color("#ff897b")
const KEY_PITCH := 54.0
const RESULT_TIME := 0.45
var anticipating := false
var result_left := 0.0
var steadied := false
const PAPER := Color("#e8eafa")
const HIGHLIGHT := Color("#b2b9fa")
const INK := Color("#202339f5")
const WarningFont := preload("res://factory/art/fonts/display.otf")
@onready var actor: Actor = $"../../Player"
@onready var hud = $"../Location"
@onready var device = $"../../InputDevice"
var intro := preload("res://factory/portrait_motion.gd").new()
var elapsed := 0.0
const TouchSticks := preload("res://factory/touch_sticks.gd")
var stick := TouchSticks.new(TouchSticks.Mode.DIRECTIONS)

func _ready() -> void:
	intro.hide()
	add_child(intro)
	if preload("res://factory/display_options.gd").healthy: intro.self_modulate.a = 0.0
	add_child(stick)
	stick.changed.connect(_answer_touch)
	actor.balance.threshold_reached.connect(_start_intro)
	actor.physical_reaction.connect(_on_reaction)
	resized.connect(_fit_intro)
	_fit_intro()

func _fit_intro() -> void:
	var area := Playfield.rect(size)
	intro.fit(area.grow(-roundf(area.size.y * 0.04)))

func _on_reaction(cue: Actor.PhysicalCue) -> void:
	if anticipating and cue in [Actor.PhysicalCue.STEADIED, Actor.PhysicalCue.FELL]:
		steadied = cue == Actor.PhysicalCue.STEADIED
		result_left = RESULT_TIME
		anticipating = false
		stick.clear()

func _start_intro() -> void:
	if not intro.mesh:
		intro.set_clip(preload("res://factory/art/qte/fall_motion.res"), preload("res://factory/display_options.gd").fabric("res://factory/art/qte/fall_atlas.webp"))
		_fit_intro()
	result_left = 0.0
	stick.clear()
	elapsed = 0.0
	intro.seek(0.0)
	intro.modulate.a = 0.0
	intro.show()
	# Keep the spoken warning legible over the intro dimmer.
	hud.action_feed.z_index = z_index + 1
	hud.event_log.z_index = z_index + 1
	show()
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	queue_redraw()

func _process(delta: float) -> void:
	var checking := actor.balance.checking()
	if intro.visible:
		var duration := intro.last_frame / intro.fps
		elapsed += delta
		if elapsed >= duration or not checking:
			intro.hide()
			hud.action_feed.z_index = 0
			hud.event_log.z_index = 0
			if checking:
				actor.balance.start_input_window()
			get_tree().paused = false
			process_mode = Node.PROCESS_MODE_INHERIT
		else:
			intro.seek(elapsed * intro.fps)
			intro.modulate.a = smoothstep(0.0, 0.12, elapsed) * smoothstep(0.0, 0.12, duration - elapsed)
	if anticipating and not checking:
		stick.clear()
	anticipating = actor.balance.remaining > 0.0
	result_left = 0.0 if checking else maxf(0.0, result_left - delta)
	visible = actor.in_jump() or checking or result_left > 0.0
	if visible:
		queue_redraw()

func _answer_touch(axis: Vector2) -> void:
	if axis == Vector2.ZERO: return
	var key := KEY_A if axis.x < 0 else KEY_D
	if axis.y != 0: key = KEY_W if axis.y < 0 else KEY_S
	actor.answer_balance(key)
	if not actor.balance.checking(): stick.clear()

func _input(event: InputEvent) -> void:
	if intro.visible:
		get_viewport().set_input_as_handled()
		return
	if not actor.balance.checking():
		return
	if actor.qte_input_left > 0.0:
		stick.clear()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		stick.touch(event)
		get_viewport().set_input_as_handled()
		return
	var key := 0
	if event is InputEventKey and event.pressed and not event.echo:
		key = Keys.fall_code(event)
	elif event is InputEventJoypadButton and event.pressed:
		key = DIRECTIONS.get(event.button_index, 0)
	actor.answer_balance(key)
	get_viewport().set_input_as_handled()

func _draw() -> void:
	if intro.visible:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.07, 0.11, 0.58 * intro.modulate.a))
		_draw_intro_warning()
	elif actor.balance.remaining > 0.0:
		_draw_sequence()
	else:
		if actor.in_jump(): _draw_risk()
		if result_left > 0.0: _draw_result()

func _draw_risk() -> void:
	var transform := actor.get_global_transform_with_canvas()
	var marker := actor.marker as Marker
	var gap := marker.jump_guide_radius() * transform.y.length() + 7.0 if marker and marker.pixel_mode else 38.0
	var maximum := actor.fall_limit()
	var baseline := actor.fall_baseline()
	var base := clampf(baseline / maximum, 0.0, 1.0)
	var total := clampf((baseline + actor.balance.added) / maximum, 0.0, 1.0)
	var tint := ALERT if total >= 0.9 else GOLD if total >= 0.75 else HIGHLIGHT
	var dimensions := Vector2(210 if actor.build.points.y >= 10 else 136, 22)
	var bounds := Playfield.rect(size).grow(-5)
	var box := Rect2(transform.origin + Vector2(-dimensions.x * 0.5, gap), dimensions)
	box.position.x = clampf(box.position.x, bounds.position.x, bounds.end.x - dimensions.x)
	var above := box.end.y > bounds.end.y
	for prompt: Control in [hud.door_prompt, hud.nudge_prompt, hud.pickup_list]:
		if prompt.visible and box.intersects(prompt.get_global_rect().grow(3)):
			above = true
			break
	if above:
		var top := transform.origin.y - gap - dimensions.y - (24 if actor.invisible_left > 0 else 0)
		box.position.y = maxf(bounds.position.y, top)
	box.position = box.position.round()
	draw_rect(box, INK)
	var at := box.position
	draw_string(hud.ui_font, at + Vector2(5, 16), tr("摔倒"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
	var track := Rect2(at + Vector2(39, 7), Vector2(90, 8))
	draw_rect(track, Color("#4d5673"))
	draw_rect(Rect2(track.position, Vector2(90 * total, 8)), tint)
	draw_rect(Rect2(track.position, Vector2(90 * base, 8)), Color("#df98bc"))
	for mark in [0.25, 0.5, 0.75]:
		draw_rect(Rect2(track.position + Vector2(roundf(90 * mark), 0), Vector2(2, 8)), INK)
	draw_rect(Rect2(at + Vector2(129, 4), Vector2(2, 14)), ALERT if total >= 0.9 else PAPER)
	if actor.build.points.y >= 10:
		var text := "%d / %d" % [roundi(total * maximum), roundi(maximum)]
		draw_string(hud.ui_font, at + Vector2(136, 16), text, HORIZONTAL_ALIGNMENT_RIGHT, 68, 14, PAPER)

func _exit_tree() -> void:
	if intro.visible:
		get_tree().paused = false

func _draw_intro_warning() -> void:
	var field := Playfield.rect(size)
	var anchor := intro.position + intro.canvas_size * intro.scale * Vector2(0.73, 0.22)
	var pop := Tween.interpolate_value(0.75, 0.25, minf(elapsed, 0.24), 0.24, Tween.TRANS_BACK, Tween.EASE_OUT) as float
	var scale_factor := pop * minf(field.size.x / 936.0, field.size.y / 840.0)
	var alpha := intro.modulate.a
	draw_set_transform(anchor.round(), -0.12, Vector2.ONE * scale_factor)
	var accent := Color("#ffae7e", alpha)
	draw_colored_polygon(PackedVector2Array([Vector2(-12, 14), Vector2(8, 5), Vector2(2, 12)]), accent)
	draw_colored_polygon(PackedVector2Array([Vector2(160,-43), Vector2(176,-59), Vector2(169,-44)]), accent)
	draw_colored_polygon(PackedVector2Array([Vector2(169,-34), Vector2(189,-40), Vector2(174,-31)]), accent)
	_warning_word("要", Vector2(0, 0), 35, PAPER, alpha)
	_warning_word("摔倒", Vector2(35, 2), 51, Color("#ffcd90"), alpha)
	_warning_word("了", Vector2(138, 0), 38, PAPER, alpha)
	draw_set_transform(Vector2.ZERO)

func _warning_word(word: String, baseline: Vector2, points: int, fill: Color, alpha: float) -> void:
	var shadow := baseline + Vector2(2, 4)
	draw_string_outline(WarningFont, shadow, word, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 6, Color("#46243c", alpha))
	draw_string_outline(WarningFont, shadow, word, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 3, Color("#cb5866", alpha))
	draw_string_outline(WarningFont, baseline, word, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 3, Color("#3c2334", alpha))
	draw_string(WarningFont, baseline, word, HORIZONTAL_ALIGNMENT_LEFT, -1, points, Color(fill, alpha))

func _visible_count(field: Rect2, length: int) -> int:
	return mini(length, clampi(floori((field.size.x - 44.0) / KEY_PITCH), 1, 8))

func _sequence_box(field: Rect2, count: int) -> Rect2:
	var width := minf(field.size.x - 16, maxf(210, 24 + count * KEY_PITCH))
	var y := minf(size.y * 0.26, field.get_center().y - 185)
	return Rect2(Vector2(field.get_center().x - width * 0.5, maxf(8, y)).round(), Vector2(width, 112))

func _draw_sequence() -> void:
	var board := actor.balance
	var length := board.sequence.size()
	var field := Playfield.rect(size)
	var count := _visible_count(field, length)
	var box := _sequence_box(field, count)
	# Keep completed keys in place. Scroll only when the whole sequence cannot fit.
	var first := clampi(board.cursor - 1, 0, length - count)
	var locked := actor.qte_input_left > 0.0
	var accent := Color("#ff96cf") if locked else GOLD
	draw_style_box(window_skin, box)
	var at := box.position + Vector2(16, 27)
	var heading := "按箭头滑动" if device.using_touch else "保持平衡"
	draw_string(hud.ui_font, at, heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, PAPER)
	draw_string(hud.ui_font, at, "%d / %d" % [board.cursor, length], HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 32, 17, MINT)
	var center := Vector2(box.get_center().x - (count - 1) * KEY_PITCH * 0.5, at.y + 36)
	for i in range(first, first + count):
		var key := Rect2(center - Vector2(23, 21), Vector2(46, 42))
		var active := i == board.cursor
		if i < board.cursor:
			draw_rect(key, Color("#283f49"))
			_draw_check(center, MINT)
		else:
			draw_rect(key, accent if active else Color("#3b445e"))
			if active:
				draw_colored_polygon(PackedVector2Array([center + Vector2(-6, 21), center + Vector2(6, 21), center + Vector2(0, 27)]), accent)
			_draw_direction(center, board.sequence[i], INK if active else PAPER)
			if active and locked:
				for x in [13, 17]:
					draw_rect(Rect2(center + Vector2(x, -17), Vector2(2, 7)), INK)
		center.x += KEY_PITCH
	var bar := Rect2(box.position + Vector2(16, 95), Vector2(box.size.x - 32, 7))
	draw_rect(bar, Color("#48516c"))
	var fraction := board.remaining / Actor.FallBalance.WINDOW
	bar.size.x *= fraction
	draw_rect(bar, ALERT if fraction <= 0.25 else HIGHLIGHT)

func _draw_direction(center: Vector2, code: int, tint: Color) -> void:
	if device.using_gamepad or device.using_touch:
		var dir: Vector2 = ARROWS[code]
		var side := dir.orthogonal() * 9
		draw_line(center - dir * 11, center + dir * 10, tint, 3.5, true)
		draw_polyline(PackedVector2Array([center + side, center + dir * 10, center - side]), tint, 3.5, true)
	else:
		var caption := Keys.fall_label(code)
		var points := Keys.fit_key(hud.ui_font, caption, 42, 25)
		draw_string(hud.ui_font, center + Vector2(-23, points * .36), caption, HORIZONTAL_ALIGNMENT_CENTER, 46, points, tint)

func _draw_check(center: Vector2, tint: Color) -> void:
	draw_polyline(PackedVector2Array([center + Vector2(-10, 0), center + Vector2(-3, 7), center + Vector2(10, -7)]), tint, 3.5, true)

func _draw_result() -> void:
	var center := _sequence_box(Playfield.rect(size), 2).get_center()
	var alpha := smoothstep(0.0, 0.18, result_left)
	var at := center + Vector2(-36, -8 * (1.0 - alpha))
	var tint := Color(MINT if steadied else ALERT, alpha)
	draw_rect(Rect2(at - Vector2(23, 21), Vector2(118, 42)), Color(INK, alpha * 0.95))
	if steadied:
		_draw_check(at, tint)
	else:
		for y in [-8, 8]:
			var offset := Vector2(8, y)
			draw_line(at - offset, at + offset, tint, 3.5, true)
	draw_string(hud.ui_font, at + Vector2(18, 7), tr("稳住了") if steadied else tr("摔倒了"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, tint)
