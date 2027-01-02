extends Control

const Style := preload("res://factory/interface_finish.gd")
const Pleasure := preload("res://player/pleasure.gd")

const GAUGE_LEFT := 34.0
const HYPNOSIS := 4
const GAUGE_TOP := 17.0
const GAUGE_HEIGHT := 11.0
var caption: String
var color: Color
var reading := ""
var ratio := -1.0
var base_color: Color
var base_ratio := 0.0
var _last_value := -1.0
var _last_max := -1.0
var warning := false
var recovery_lock := 0.0:
	set(value):
		if recovery_lock == value: return
		recovery_lock = value
		queue_redraw()
var threshold: float
var glyph: int
var _trail := -1.0
var _spark_left := 0.0
const PulseTime := 0.32

const Rose := Color("#ff608f")
const Lilac := Color("#d6a6ff")
const Mint := Color("#8feede")
var _high := false
var _lock_arc := 0
var _afterglow := false
var _tolerance := 0
var _calm := false
var _beat_phase := 0.0
var heartbeat := 0.0
var _crossing := 0.0
var _gain := 0.0
var _gain_start := 0.0

func _init(title: String, kind: int, tone: Color, mark := -1.0) -> void:
	caption = title
	glyph = kind
	color = tone
	threshold = mark
	custom_minimum_size.y = 39
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL
	accessibility_name = caption
	tooltip_text = caption
	set_process(false)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func display_stamina(player: CharacterBody2D) -> void:
	var maximum: float = player.stamina_limit
	if player.exhausted:
		var stage: int = player.recovery_stage()
		threshold = player.recovery_threshold(stage + 1, maximum) / maximum
		var hint: String = player.body.Status.NEXT_RECOVERY[stage]
		if tooltip_text != hint: tooltip_text = hint
	else:
		if warning: tooltip_text = caption
		threshold = player.RESUME_FRACTION
	display(player.stamina, maximum, player.exhausted)

func display_pleasure(state: Pleasure, restoring := false) -> void:
	var lock := ceili(90.0 * state.lock_left / state.lock_duration) if state.lock_duration > 0.0 else 0
	var after := state.after_left > 0.0
	var calm := state.calm_left > 0.0
	var rank := state.tolerance_level
	if not restoring and state.value == _last_value and state.maximum == _last_max and lock == _lock_arc and after == _afterglow and calm == _calm and rank == _tolerance:
		return
	var high := state.penalty() > 0
	if ratio >= 0.0 and high != _high and is_visible_in_tree():
		_crossing = 1.0
	_high = high
	_lock_arc = lock
	_afterglow = after
	_calm = calm
	_tolerance = rank
	if restoring or lock > 0 or _last_max != state.maximum or state.value < _last_value:
		_gain = 0.0
	elif state.value > _last_value:
		if _gain <= 0.0: _gain_start = ratio
		_gain = minf(1.0, maxf(.29,_gain)+7.0*(state.value-_last_value)/state.maximum)
	display(state.value, state.maximum)
	if lock > 0 or restoring:
		# Never leave a full-width ghost over the retained amount.
		_spark_left = 0.0
		_crossing = 0.0
	if not high or calm or lock > 0 or restoring:
		_beat_phase = 0.0
		heartbeat = 0.0
	set_process(_gain > 0.0 or _spark_left > 0.0 or _crossing > 0.0 or (high and not calm and lock == 0))
	queue_redraw()

func display(current: float, maximum: float, alert := false, base := 0.0) -> void:
	var portion := clampf(base / maximum, 0.0, 1.0)
	if current == _last_value and maximum == _last_max and warning == alert and base_ratio == portion:
		return
	_last_value = current
	_last_max = maximum
	base_ratio = portion
	var next := clampf(current / maximum, 0.0, 1.0)
	# Only discrete spends/awards leave a trail. Regeneration never loops a flash.
	if ratio >= 0 and absf(next - ratio) >= 0.018 and is_visible_in_tree():
		_trail = ratio
		_spark_left = PulseTime
		set_process(true)
	ratio = next
	warning = alert
	var amount := "%.1f" % current if glyph == 0 else String.num(current, 1).trim_suffix(".0")
	reading = "%s / %s" % [amount, String.num(maximum, 1).trim_suffix(".0")]
	accessibility_description = reading + " · " + tooltip_text if glyph == 0 and warning else reading
	queue_redraw()

func _process(delta: float) -> void:
	if glyph == 2 and get_tree().paused: return
	var beating := _high and not _calm and _lock_arc == 0
	if beating:
		_beat_phase = fmod(_beat_phase + delta * lerpf(1.05, 1.95, (ratio - threshold) / (1.0 - threshold)), 1.0)
		var previous := heartbeat
		heartbeat = 1.0 - smoothstep(0.0, 0.14, absf(_beat_phase - 0.14))
		heartbeat += 0.5 * (1.0 - smoothstep(0.0, 0.11, absf(_beat_phase - 0.37)))
		if heartbeat == previous and _crossing == 0.0 and _spark_left == 0.0 and _gain == 0.0:
			return
	if _gain > 0.0:
		_gain = maxf(0.0,_gain-1.55*delta)
		_gain_start = lerpf(_gain_start,ratio,1.0-exp(-delta*4))
	_crossing = maxf(0.0, _crossing - delta * 2.5)
	_spark_left = maxf(0.0, _spark_left - delta)
	_trail = lerpf(_trail,ratio,1.0 - exp(-delta * 11))
	if _gain == 0.0 and _spark_left == 0.0 and _crossing == 0.0 and not beating: set_process(false)
	queue_redraw()

func _heart(at: Vector2) -> Color:
	var tint := Rose if _high else color
	if _lock_arc > 0:
		tint = Rose
		draw_circle(at, 15, Color(tint,.16), true, -1, true)
		draw_arc(at, 15, -PI/2, -PI/2 + TAU * _lock_arc / 90.0, 48, tint.lightened(.3), 2, true)
	elif _afterglow:
		tint = tint.lerp(Lilac, .45 if _high else .85)
		for angle in [0.0, PI]:
			draw_arc(at, 15, angle - .68, angle + .68, 16, Lilac, 1.6, true)
	if _calm:
		tint = Mint
		draw_line(at + Vector2(-8,14), at + Vector2(8,14), Mint, 1.6, true)
	if heartbeat > 0.0:
		draw_circle(at, 13 + 3 * heartbeat, Color(Rose,.2 * heartbeat), true, -1, true)
	symbol(self, glyph, at, 26 + 3 * heartbeat, tint.lightened(.22 * heartbeat))
	return tint

func _fill(rail: Rect2, fraction: float, tint: Color) -> void:
	var fill := Rect2(rail.position, Vector2(rail.size.x * fraction, rail.size.y))
	var a := fill.position
	var b := fill.end
	# Satin edge and a brighter leading face. Keep subpixel readings drawable.
	if fill.size.x <= 1.0:
		draw_rect(fill,tint)
		return
	draw_polygon(PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),
		PackedColorArray([tint,tint.lightened(.26),tint,tint.darkened(.30)]))
	draw_rect(Rect2(a.x,a.y,fill.size.x,1), Color(Color.WHITE,.32))
	draw_rect(Rect2(b.x-1,a.y,1,fill.size.y),tint.lightened(.48))

func _draw() -> void:
	var tint := Color("#f1a994") if warning else color
	var font := get_theme_default_font()
	var rail := Rect2(GAUGE_LEFT, GAUGE_TOP, size.x - GAUGE_LEFT, GAUGE_HEIGHT)
	var hovered := get_viewport().gui_get_hovered_control()
	var focus := get_viewport().gui_get_focus_owner()
	var selected := has_focus() or hovered == self or (hovered and is_ancestor_of(hovered)) or (focus and is_ancestor_of(focus))
	if glyph == 2:
		tint = _heart(Vector2(13, 19))
	else:
		symbol(self, glyph, Vector2(13, 19), 26, tint)
	if recovery_lock > 0.0:
		draw_arc(Vector2(13,19),15,-PI/2,TAU*recovery_lock-PI/2,48,Style.Gold,2,true)
	if selected or glyph == HYPNOSIS or (warning and glyph != 0):
		var value := reading
		var points := 16
		# Reserve the full stamina range so the title and font size stay fixed while recovering.
		var sample := "%.1f / %s" % [_last_max, String.num(_last_max, 1).trim_suffix(".0")] if glyph == 0 else value
		var width := font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		if width > rail.size.x and value.contains(" / "):
			value = reading.replace(" / ", "/")
			sample = sample.replace(" / ", "/")
			width = font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		if width > rail.size.x:
			points = 14
			if glyph == HYPNOSIS: value = str(int(_last_value))
			width = font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		var label_width := rail.size.x - width - 6
		draw_string(font, Vector2(GAUGE_LEFT, 13), value, HORIZONTAL_ALIGNMENT_RIGHT, rail.size.x, points, Style.Print)
		var title := tr(caption)
		if label_width >= font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x:
			draw_string(font, Vector2(GAUGE_LEFT, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, tint)
	if has_focus():
		draw_rect(Rect2(Vector2(-3,-3),size+Vector2(6,4)),Style.Print,false,1)
	draw_rect(rail, Color("#2d3a4c"))
	if _spark_left > 0 and _trail > ratio:
		draw_rect(Rect2(rail.position,Vector2(rail.size.x*_trail,rail.size.y)), Color(tint,.48))
	if ratio > 0:
		_fill(rail, ratio, tint)
	if base_ratio > 0:
		_fill(rail, base_ratio, base_color)
		if base_ratio < ratio:
			draw_rect(Rect2(rail.position.x + floorf(rail.size.x * base_ratio), rail.position.y, 1, rail.size.y), Style.Midnight)
	for i in range(1, 4):
		var x := rail.position.x + roundf(rail.size.x * i / 4)
		draw_line(Vector2(x+2, rail.position.y), Vector2(x-2, rail.end.y), Style.Midnight, 2, true)
	if _gain > 0.0:
		var end := Vector2(rail.position.x+ratio*rail.size.x,rail.get_center().y)
		var tail := maxf(rail.position.x,minf(end.x-3.0,rail.position.x+_gain_start*rail.size.x))
		var shine := Color("#fff8ec",_gain*.86)
		draw_rect(Rect2(tail,rail.position.y,end.x-tail,rail.size.y),Color("#ffd4de",.58*_gain))
		draw_circle(end,7.0+7.0*_gain,Color(Rose,.20*_gain),true,-1,true)
		draw_line(end-Vector2(0,7),end+Vector2(0,7),shine,2.0,true)
		var left := maxf(rail.position.x,end.x-17.0)
		draw_line(Vector2(left,end.y),end,shine,1.2,true)
	if _spark_left > 0.0:
		var life := _spark_left / PulseTime
		var at := Vector2(rail.position.x + rail.size.x * ratio,rail.get_center().y)
		draw_circle(at,9*life,Color(tint,.24*life),true,-1,true)
		if glyph != 2: Style.spark(self,at,7*life,Color(Color.WHITE,life))
	if threshold >= 0:
		var x := rail.position.x + roundf(rail.size.x * threshold)
		if _high:
			draw_line(Vector2(x+2,rail.position.y), Vector2(x-2,rail.end.y), Style.Print, 1.2, true)
		if _crossing > 0.0:
			var center := Vector2(x,rail.get_center().y)
			draw_circle(center, 12 - 9 * _crossing, Color(tint,_crossing), false, 1.5, true)
			draw_circle(center,3*_crossing,Style.Print)
		for i in _tolerance:
			var end := Vector2(rail.end.x - 3 - 6 * i, rail.end.y + 3)
			draw_line(end, end + Vector2(-3,5), Lilac, 2.5, true)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4, rail.end.y + 6), Vector2(x, rail.end.y + 1), Vector2(x + 4, rail.end.y + 6)]), tint)

static func mana_symbol(canvas: CanvasItem, at: Vector2, height: float, tint: Color) -> void:
	canvas.draw_set_transform(at, 0, Vector2.ONE * height / 26.0)
	canvas.draw_polyline(PackedVector2Array([Vector2(0,-13),Vector2(10,0),Vector2(0,13),Vector2(-10,0),Vector2(0,-13)]), tint, maxf(2, 34.0 / height), true)
	Style.spark(canvas, Vector2.ZERO, 8.5, tint)
	canvas.draw_set_transform(Vector2.ZERO)

static func symbol(canvas: CanvasItem, kind: int, at: Vector2, height: float, tint: Color) -> void:
	if kind == 1:
		mana_symbol(canvas, at, height, tint)
		return
	canvas.draw_set_transform(at, 0, Vector2.ONE * height / 26.0)
	match kind:
		HYPNOSIS:
			var spiral := PackedVector2Array()
			for i in 97:
				var t := i / 96.0
				spiral.append(Vector2.from_angle(2.25 * TAU * t - PI) * (1.0 + 11.0 * t))
			canvas.draw_polyline(spiral, tint, 2.6, true)
			canvas.draw_circle(spiral[-1], 1.3, tint, true, -1, true)
		0:
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-2,-13),Vector2(9,-13),Vector2(2,-2),Vector2(10,-2),Vector2(-7,14),Vector2(-3,3),Vector2(-10,3)]), tint)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-3,3),Vector2(10,-2),Vector2(-7,14)]), tint.darkened(.23))
		2:
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(0,11),Vector2(-11,0),Vector2(-11,-6),Vector2(-7,-10),Vector2(-3,-10),Vector2(0,-7),Vector2(3,-10),Vector2(7,-10),Vector2(11,-6),Vector2(11,0)]), tint)
			canvas.draw_polyline(PackedVector2Array([Vector2(-11,-1),Vector2(-5,-1),Vector2(-2,-5),Vector2(1,3),Vector2(4,-1),Vector2(11,-1)]), Color(Style.Midnight,tint.a), 1.6, true)
		3:
			canvas.draw_circle(Vector2(7,-9), 3.3, tint, true, -1, true)
			canvas.draw_line(Vector2(4,-5), Vector2(-3,3), tint, 4, true)
			canvas.draw_polyline(PackedVector2Array([Vector2(-7,-9),Vector2(-3,-4),Vector2(3,-3),Vector2(10,2)]), tint, 2.5, true)
			canvas.draw_polyline(PackedVector2Array([Vector2(-12,0),Vector2(-8,4),Vector2(-3,3),Vector2(1,6),Vector2(8,6)]), tint, 3, true)
			canvas.draw_rect(Rect2(-11,10,22,2), tint)
	canvas.draw_set_transform(Vector2.ZERO)
