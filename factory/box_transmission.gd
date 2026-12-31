extends Control

const Field := preload("res://factory/playfield.gd")
const Face := preload("res://factory/art/fonts/body.otf")
const SignalColor := Color("#96efdf")
const Warning := Color("#ffb585")
var speaker: Node2D
var line := ""
var accent := SignalColor
var duration := 0.0
var remaining := 0.0

func _ready() -> void:
	name = "BoxTransmission"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	set_process(false)

func say(unit: Node2D, words: String, seconds: float, warning := false) -> void:
	speaker = unit
	line = tr(words)
	accent = Warning if warning else SignalColor
	duration = seconds
	remaining = seconds
	var heading_width := Face.get_string_size(tr(unit.title), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 78
	size = Vector2(maxf(heading_width, Face.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 34), 63)
	set_process(true)
	_process(0.0)

func _process(delta: float) -> void:
	remaining -= delta
	if remaining <= 0.0 or not is_instance_valid(speaker):
		hide()
		set_process(false)
		return
	var anchor := speaker.get_global_transform_with_canvas().origin
	var bounds := Field.rect(get_viewport_rect().size).grow(-10)
	visible = speaker.is_visible_in_tree() and bounds.has_point(anchor)
	if not visible: return
	var rise := smoothstep(0, 0.16, duration - remaining)
	modulate.a = minf(rise, smoothstep(0, 0.24, remaining))
	# Leave the interaction prompt immediately above the player unobstructed.
	var at := anchor - Vector2(size.x * 0.5, size.y + 136 + rise * 7)
	if at.y < 110: at.y = anchor.y + 94
	position = at.clamp(bounds.position, bounds.end - size).round()
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var panel := PackedVector2Array([Vector2(0,7),Vector2(7,0),Vector2(w,0),Vector2(w,54),Vector2(w-7,61),Vector2(0,61)])
	draw_colored_polygon(panel,Color("#111a2bf5"))
	draw_polyline(panel + PackedVector2Array([panel[0]]),Color(accent,0.55),1.2,true)
	draw_rect(Rect2(12,10,18,12),accent,false,1.5)
	draw_rect(Rect2(16,14,10,3),accent)
	draw_string(Face,Vector2(38,21),tr(speaker.title),HORIZONTAL_ALIGNMENT_LEFT,-1,14,accent)
	for i in 4:
		var height := 4 + 7 * absf(sin(7 * remaining + i))
		draw_rect(Rect2(w-29+i*5,21-height,2,height),accent)
	draw_string(Face,Vector2(14,47),line,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("#f1f4ff"))
	draw_line(Vector2(1,60),Vector2(1+(w-9)*remaining/duration,60),accent,2)
