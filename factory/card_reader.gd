@tool
extends Node2D

const Actor := preload("res://player/player.gd")
const ReaderArt := preload("res://factory/art/card_reader.png")
const FACE := Rect2(-5.0, -3.0, 10.0, 6.0)
const ART_RECT := Rect2(-8.5, -4.75, 17.0, 9.5)
var art_bounds:=ART_RECT
var visual_art: Texture2D
var progress := 0.0
var granted := false
var _confirmation := 0.0
const PASS_TIME := 0.48

func _ready() -> void:
	set_process(false)

func confirm_scan() -> void:
	_confirmation = PASS_TIME
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_confirmation = maxf(0.0, _confirmation - delta)
	if _confirmation == 0.0: set_process(false)
	queue_redraw()

func _enter_tree() -> void:
	add_to_group(&"survey_fixtures")

func survey_bounds() -> Rect2:
	return global_transform * FACE

func in_front(actor: Actor) -> bool:
	var local := to_local(actor.global_position)
	return local.y > 0.0 and local.length_squared() <= Actor.Footprint.CONTACT_REACH ** 2

func card_slot(actor: Actor, code: StringName) -> int:
	if not in_front(actor):
		return -1
	for slot: int in Actor.PICKUP_ORDER:
		var card := actor.inventory.item_at(slot)
		if not card or not card.has_key(code) or not actor.inventory.can_use_slot(slot):
			continue
		if actor.reaches_height(slot, Actor.Item.Height.HIGH, global_position):
			return slot
	return -1

func display(value: float, unlocked: bool) -> void:
	if is_equal_approx(value, progress) and granted == unlocked:
		return
	progress = value
	granted = unlocked
	if not granted:
		_confirmation = 0.0
		set_process(false)
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(visual_art if visual_art else ReaderArt, art_bounds, false)
	var strip:=Rect2(-2.55,-2.4,5.1,.95)
	if art_bounds!=ART_RECT:
		strip=Rect2(-1.65,-1.15,3.3,.65)
	draw_rect(strip,Color("#1e313d"))
	if granted:
		draw_rect(strip, Color("#8ce5b5"))
		if _confirmation > 0:
			var t := 1.0 - _confirmation / PASS_TIME
			var fade := 1.0 - smoothstep(0.5, 1.0, t)
			draw_arc(Vector2.ZERO, 5 + 7 * t, 0, TAU, 40, Color(0.55,1,0.81,1.0-t), 0.85, true)
			draw_set_transform(Vector2.ZERO, -global_rotation)
			var tick := PackedVector2Array([Vector2(-3,0),Vector2(-1,2),Vector2(3,-2.5)])
			draw_polyline(tick, Color(0.07,0.13,0.19,fade), 2.2, true)
			draw_polyline(tick, Color(0.56,1,0.77,fade), 1.1, true)
	elif progress > 0.0:
		var scan := Vector2(0, lerpf(-2.8, 2.8, progress))
		draw_line(scan - Vector2(4,0), scan + Vector2(4,0), Color("#7de6ff60"), 1.5, true)
		draw_line(scan - Vector2(4,0), scan + Vector2(4,0), Color("#c2feff"), 0.5, true)
		draw_rect(Rect2(strip.position,Vector2(strip.size.x*progress,strip.size.y)), Color("#8fe6eb"))
		draw_set_transform(Vector2.ZERO, -global_rotation)
		draw_arc(Vector2.ZERO, 6.2, -PI/2, TAU*progress - PI/2, 36, Color("#123044"), 1.55, true)
		draw_arc(Vector2.ZERO, 6.2, -PI/2, TAU*progress - PI/2, 36, Color("#88eeff"), 0.85, true)
	else:
		draw_circle(strip.position+Vector2.ONE*strip.size.y*.5, strip.size.y*.54, Color("#ffb770"), true, -1, true)
