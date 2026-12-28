extends Control

const Actor := preload("res://player/player.gd")
const Spell := Actor.Spell
enum Phase { READY, CAST, CHARGE, COOLDOWN }

const Face := preload("res://factory/command_face.gd")
const SpellSlot := preload("res://factory/spell_slot.gd")
const Vital := preload("res://factory/vital_meter.gd")
const ManaInk := Color("#c5b4ff")
const Warning := Color("#ff9589")

class PartMark:
	var required := false
	var blocked := false

	func display(needed: bool, available: bool) -> void:
		required = needed
		blocked = needed and not available

	func paint(canvas: CanvasItem, symbol: StringName, center: Vector2, edge: float) -> void:
		var ink := Warning if blocked else Color.WHITE
		if symbol == &"feet":
			canvas.draw_set_transform(center, 0, Vector2.ONE * edge / 40)
			Face.footprints(canvas, ink)
			canvas.draw_set_transform(Vector2.ZERO)
		else:
			var box := Rect2((center - Vector2.ONE * edge * .5).round(), Vector2.ONE * edge)
			canvas.draw_texture_rect(Face.symbol_texture(symbol), box, false, ink)
		if blocked:
			var slash := Vector2(.34,-.35) * edge
			canvas.draw_line(center - slash, center + slash, Face.Blocked, 4, true)
			canvas.draw_line(center - slash, center + slash, Warning, 2, true)

var mouth := PartMark.new()
var hands := PartMark.new()
var require_both := false
var method := Spell.Method.NONE
var using_toes := false
var summary_text := ""
var windup := -1.0
var chance := -1
var last_clock := Vector2i(-1, -1)
var has_state: bool:
	get: return clock.visible or (last_clock.y == Phase.READY and chance >= 0 and chance < 1000 and method != Spell.Method.NONE)
# GridContainer may resize children before fit_row has visited every button.
var double_row: bool:
	get: return size.y < Face.CommandHeight
var mana_cost := 0
var sustaining := false
var drain := 0
var title := Label.new()
var shortcut := Label.new()
var cost := Label.new()
var odds := Label.new()
var clock := Label.new()
var parts_box := Rect2()
var key_box := Rect2()
var jewel := Vector2.ZERO
var low_mana := false
var _flash: Tween
var _intensity := 0.0
var cooldown_fraction := 0.0
var cast_fill := 0.0
var ready_light := 0.0

func _ready() -> void:
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for label: Label in [shortcut, cost, title, odds, clock]:
		add_child(label)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
	clock.add_theme_constant_override("outline_size", 5)
	clock.add_theme_color_override("font_outline_color", Color("#080b1e"))
	shortcut.self_modulate = Face.Muted
	cost.self_modulate = ManaInk
	odds.self_modulate = Face.Style.Gold
	resized.connect(_resize)
	_resize()

func _resize() -> void:
	if size.x <= 4: return
	if title.visible:
		fit_title(title, Vector2(size.x * .5, size.y - (14 if double_row else 41)), size.x - 4, 16 if double_row else 19)
	_layout()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): _resize()

func set_input(key: String, named: bool) -> void:
	if shortcut.text != key or title.visible != named:
		shortcut.text = key
		title.visible = named
		_resize()
	queue_redraw()

func set_low_mana(low: bool) -> void:
	if low_mana == low: return
	low_mana = low
	cost.self_modulate = Warning if low else ManaInk
	queue_redraw()

func flash_restriction() -> void:
	if _flash: _flash.kill()
	_flash = create_tween()
	_flash.tween_method(_flash_frame, 1.0, 0.0, .35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _flash_frame(value: float) -> void:
	_intensity = value
	queue_redraw()

static func _place(label: Label, center: Vector2, points: int, width: float, available := INF) -> void:
	label.add_theme_font_size_override("font_size", points)
	label.size = Vector2(width, 0)
	label.scale.x = minf(1, available / maxf(1, width))
	label.position = (center - label.size * label.scale * .5).round()

func _width(text: String, points: int) -> float:
	return get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x

# Reserve a name line even at the tightest widths. Only compress beyond the readable font range.
static func fit_title(label: Label, center: Vector2, width: float, maximum: int) -> void:
	var font := label.get_theme_font("font")
	var caption := label.tr(label.text)
	var span := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, maximum).x
	var points := clampi(floori(maximum * width / maxf(span, 1)), 13, maximum)
	if points != maximum:
		span = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	_place(label, center, points, ceilf(span), width)

func _layout() -> void:
	if size.x <= 4: return
	var mid := size.x * .5
	var compact := size.x < 68
	var cost_points := 13 if compact else (16 if double_row else 18)
	var baseline := (9 if title.visible else 11) if double_row else 14
	cost.text = ("%d/s" % drain if drain else "0") if sustaining else str(mana_cost)
	var cost_width := ceilf(_width(cost.text, cost_points))
	var cost_x := size.x - (4 if double_row else 7) - cost_width * .5
	_place(cost, Vector2(cost_x, baseline), cost_points, cost_width)
	jewel = Vector2(cost.position.x - (9 if double_row else 11), baseline)
	var key_points := 15 if double_row else 18
	var cap_width := minf(maxf(20, _width(shortcut.text, key_points) + 8), jewel.x - 11)
	key_box = Rect2(2, 2, maxf(8, cap_width), 18 if double_row else 24)
	fit_title(shortcut, key_box.get_center(), key_box.size.x - 3, key_points)

	clock.visible = last_clock.y == Phase.CAST or last_clock.y == Phase.COOLDOWN
	odds.visible = not sustaining and title.visible and not clock.visible and has_state
	var slot := get_parent() as SpellSlot
	slot.set_layout(title.visible)
	if clock.visible: _place_clock(slot)
	var double_mark := mouth.required and hands.required
	var factor := 2.4 if double_mark else 1.0
	var edge := 19.0 if double_row else 24.0
	var method_y := size.y - edge * .5 - 6
	var points := 12 if size.x < 90 else (14 if double_row else 16)
	var reserve := _width(odds.text, points) + 4 if odds.visible else 0.0
	if title.visible:
		edge = minf(16 if double_row else 21, floorf((size.x - 4 - reserve) / factor))
		method_y = size.y - (32 if double_row else 16)
	parts_box.size = Vector2(edge * factor, edge)
	parts_box.position = Vector2(mid - (parts_box.size.x + reserve) * .5, method_y - edge * .5)
	if odds.visible:
		_place(odds, Vector2(parts_box.end.x + 2 + reserve * .5, method_y), points, reserve - 4)
	queue_redraw()

func _place_clock(slot: SpellSlot) -> void:
	var points := 15 if double_row else 18
	_place(clock, slot.glyph_center(), points, _width(clock.text, points), slot.get_theme_constant("icon_max_width"))

func draw_parts(canvas: CanvasItem, center: Vector2, edge: float) -> void:
	var shift := Vector2.ZERO
	if mouth.required and hands.required:
		shift.x = edge * .7
		var arm := edge * .18
		if require_both:
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				canvas.draw_line(center - axis * arm, center + axis * arm, Face.Paper, 1.6, true)
		else:
			var delta := Vector2(.12, -.28) * edge
			canvas.draw_line(center - delta, center + delta, Face.Muted, 1.5, true)
	if mouth.required: mouth.paint(canvas, &"mouth", center - shift, edge)
	if hands.required: hands.paint(canvas, &"feet" if using_toes else &"hands", center + shift, edge)

func draw_mana(canvas: CanvasItem, center: Vector2, height: float) -> void:
	var tint := Warning if low_mana else ManaInk
	Vital.mana_symbol(canvas, center, height, tint)
	if low_mana:
		var slash := Vector2(.43,-.43) * height
		canvas.draw_line(center - slash, center + slash, Face.Blocked, 3.5, true)
		canvas.draw_line(center - slash, center + slash, tint, 1.6, true)

func draw_requirements(canvas: CanvasItem, center: Vector2, mana: float, show_state := false) -> void:
	draw_parts(canvas, center, 24)
	draw_mana(canvas, center + Vector2(41, 0), 16)
	var value := "%d/%d" % [floori(mana), mana_cost] if low_mana else str(mana_cost)
	canvas.draw_string(Face.BodyFont, center + Vector2(51, 5), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, cost.self_modulate)
	if show_state and has_state:
		var state := clock if clock.visible else odds
		canvas.draw_string(Face.BodyFont,center + Vector2(94,5),state.text,HORIZONTAL_ALIGNMENT_RIGHT,48,15,Face.Style.Gold)

func _process(delta: float) -> void:
	if (get_parent() as Button).disabled or last_clock.y != Phase.READY:
		ready_light = 0
	else:
		ready_light = move_toward(ready_light,0,delta / .35)
	set_process(ready_light > 0)
	queue_redraw()

func _draw() -> void:
	title.self_modulate = Face.Disabled if (get_parent() as Button).disabled else Face.Paper
	if sustaining:
		draw_rect(Rect2(Vector2(2,2),size-Vector2(4,4)), Face.Style.Gold, false, 2.0)
		title.self_modulate = Face.Style.Gold
	if cooldown_fraction > 0:
		Face.cooldown_sweep(self, Rect2(Vector2.ZERO,size).grow(-2), cooldown_fraction)
	elif ready_light > 0 and not (get_parent() as Button).disabled:
		Face.ready_glow(self,ready_light)
	if shortcut.text.is_empty():
		var dot := 2 if double_row else 3
		for x in [dot, dot * 3]:
			for y in [dot * 2, dot * 4, dot * 6]:
				draw_rect(Rect2(x + 3, y + 2, dot, dot), Face.Muted)
	else:
		Face.keycap(self,key_box,shortcut.self_modulate)
	if not double_row and title.visible:
		var center := Vector2(roundf(size.x*.5),50)
		for side in [-1,1]:
			var start := center + Vector2(side*31,0)
			var end := Vector2(center.x+side*minf(45,center.x-6),50)
			Face.Night.line(self,start,end,Color(ManaInk,.54))
	if not title.visible:
		var center := parts_box.get_center()
		for side in [-1,1]:
			var start := center + Vector2(side * (parts_box.size.x * .5 + 4),0)
			var end := Vector2(center.x + side * minf(54,center.x - 5),center.y)
			if (end.x - start.x) * side > 9:
				Face.Night.wash(self,Rect2(start, Vector2(end.x - start.x,1)),Color(ManaInk,.44),Color(ManaInk,0))
	if last_clock.y == Phase.CHARGE:
		_draw_charge(get_parent() as SpellSlot)
	elif last_clock.y == Phase.CAST:
		var track := Rect2(4,size.y-6,size.x-8,4)
		draw_rect(track,Face.Track)
		track.size.x *= cast_fill
		draw_rect(track,Face.Style.Mint)
		var slot := get_parent() as SpellSlot
		draw_circle(slot.glyph_center(), slot.get_theme_constant("icon_max_width") * .5, Color("#0a1026cf"), true, -1, true)
	if _intensity > 0:
		if low_mana: draw_circle(jewel, 10, Color(Warning, .55 * _intensity), true, -1, true)
		if method == Spell.Method.NONE: draw_rect(parts_box, Color(Warning, .35 * _intensity))
		if clock.visible: draw_rect(clock.get_rect(), Color(Face.Style.Gold, .35 * _intensity))
	draw_mana(self, jewel, 12 if double_row else 16)
	if sustaining:
		var center := parts_box.get_center()
		var r := 5.0 if double_row else 6.0
		draw_line(center - Vector2(r,0), center + Vector2(r,0), Face.Style.Gold, 2*r, true)
		draw_circle(center - Vector2(r,0), r, Face.Style.Gold, true, -1, true)
		draw_circle(center + Vector2(r,0), r, Face.Style.Gold, true, -1, true)
		draw_circle(center + Vector2(r,0), r - 1.5, Face.Track, true, -1, true)
	else:
		draw_parts(self, parts_box.get_center(), parts_box.size.y)

func _draw_charge(slot: SpellSlot) -> void:
	var center := slot.glyph_center()
	var radius := minf(slot.get_theme_constant("icon_max_width") * .5, size.x * .5 - 5)
	if title.visible and double_row:
		center.y -= 2
		radius -= 2
	var full := cast_fill >= 1.0
	var ink := Face.Style.Gold if full else Color("#a5eaff")
	var start := -PI * .5
	var end := start + TAU * cast_fill
	draw_arc(center,radius,start,start + TAU,64,Face.Track,2,true)
	if cast_fill > 0:
		draw_arc(center,radius,start,end,64,Color(ink,.18),6,true)
		draw_arc(center,radius,start,end,64,ink,2,true)
	if full:
		var area := Rect2(Vector2.ZERO,size).grow(-3)
		Face.Night.wash(self,area,Color(ink,0),Color(ink,.22),true)
		draw_rect(area,Color(ink,.85),false,1.5,true)
		for side in [-1,1]:
			Face.Style.spark(self,center + Vector2(side*radius,0),5,ink)
	else:
		Face.Style.spark(self,center + Vector2.from_angle(end)*radius,4,Face.Paper)

func refresh_parts(spell: Spell, actor: Actor) -> void:
	var body := actor.body
	method = actor.cast_method(spell)
	require_both = spell.require_both
	using_toes = body.palm_finger_count > 0 and body.can_cast_with_toes
	mouth.display(not actor.sage_ready and bool(spell.conditions & Spell.Method.MOUTH), spell.part_chance(Spell.Method.MOUTH, body) > 0.0)
	hands.display(not actor.sage_ready and bool(spell.conditions & Spell.Method.HANDS), spell.part_chance(Spell.Method.HANDS, body) > 0.0)
	_layout()

func parts_text(spell: Spell) -> String:
	if method == Spell.Method.FREE: return "不限"
	var parts := spell.required_parts_text()
	return parts.replace("手部","脚趾") if using_toes else parts

func blocked_parts(spell: Spell) -> String:
	if spell.conditions != Spell.Method.BOTH: return parts_text(spell) + "受限"
	if mouth.blocked and hands.blocked: return "口部和手部均受限"
	return "口部受限" if mouth.blocked else "手部受限"

func parts_hint(spell: Spell) -> String:
	var requirement := "施法部位　" + parts_text(spell)
	if method == Spell.Method.FREE: return requirement
	var either := spell.conditions == Spell.Method.BOTH
	if method == Spell.Method.NONE:
		if not either: return requirement + "（受限）"
		if mouth.blocked and hands.blocked: return requirement + "（均受限）"
		return requirement + "（" + blocked_parts(spell) + "）"
	if spell.require_both: return requirement
	if either:
		var using_part := "施法部位　" + (("脚趾" if using_toes else "手部") if method == Spell.Method.HANDS else "口部")
		if mouth.blocked or hands.blocked:
			using_part += " · " + ("口部受限" if mouth.blocked else "手部受限")
		return using_part if mouth.blocked or hands.blocked else requirement
	return requirement

static func chance_text(per_mille: int) -> String:
	return String.num(per_mille / 10.0, 1).trim_suffix(".0") + "%"

static func time_text(seconds: float) -> String:
	return "瞬发" if seconds <= 0.0 else seconds_label(seconds).trim_suffix("s") + "秒"

static func seconds_label(seconds: float) -> String:
	return String.num(maxf(0.0, snappedf(seconds, 0.1)), 1).trim_suffix(".0") + "s"

func refresh_stats(actor: Actor, spell: Spell) -> bool:
	var next_chance := roundi(actor.cast_chance(spell, method) * 1000)
	var seconds := actor.cast_windup_seconds(spell)
	var next_cost := actor.spell_cost(spell)
	var enabled := spell == Actor.PERCEPTION and actor.sight_enabled
	if chance == next_chance and windup == seconds and mana_cost == next_cost and enabled == sustaining and (not enabled or drain == actor.sight_drain()):
		return false
	sustaining = enabled
	if spell == Actor.PERCEPTION:
		drain = actor.sight_drain()
		title.text = "感知中" if sustaining else spell.resource_name
		_resize()
		queue_redraw()
	chance = next_chance
	windup = seconds
	mana_cost = next_cost
	odds.text = chance_text(chance)
	_layout()
	summary_text = "%d 魔力 · %s · %s" % [mana_cost, odds.text, time_text(windup)]
	if sustaining: summary_text = "持续感知中，再按关闭"
	if actor.casting != spell:
		display_clock(actor, spell)
	return true

func display_clock(actor: Actor, spell: Spell) -> void:
	var phase := Phase.READY
	var fraction := 0.0
	var fill := 0.0
	var tenths := roundi(windup * 10)
	if actor.casting == spell:
		if actor.charging_burst() and (actor.burst_aiming or actor.burst_capped):
			phase = Phase.CHARGE
			fill = actor.cast_progress
			tenths = 0
		elif spell == Actor.BOLT and (windup == 0 or actor.cast_progress >= 1.0):
			phase = Phase.CHARGE
			fill = actor.bolt_charge
			tenths = 0
		else:
			phase = Phase.CAST
			fill = actor.cast_progress
			tenths = ceili(windup * (1.0 - fill) * 10)
	elif not sustaining and actor.cooldown_left(spell) > 0.0:
		phase = Phase.COOLDOWN
		var left := actor.cooldown_left(spell)
		tenths = ceili(left) * 10 if left >= 1.0 else ceili(left * 10)
		fraction = clampf(left / maxf(.01, actor.spell_duration(spell)), 0, 1)
	if cooldown_fraction != fraction or cast_fill != fill:
		cast_fill = fill
		cooldown_fraction = fraction
		queue_redraw()
	var clock_state := Vector2i(tenths, phase)
	if clock_state == last_clock:
		return
	if last_clock.y == Phase.COOLDOWN and phase == Phase.READY and not (get_parent() as Button).disabled:
		ready_light = 1
		set_process(true)
	var changed_phase := last_clock.y != phase
	if changed_phase:
		clock.add_theme_color_override("font_color", Face.Style.Gold if phase == Phase.COOLDOWN else Face.Style.Mint)
	last_clock = clock_state
	clock.text = "" if phase == Phase.CHARGE else seconds_label(tenths / 10.0)
	if changed_phase:
		_layout()
	elif clock.visible:
		_place_clock(get_parent() as SpellSlot)
