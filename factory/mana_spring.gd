extends Node2D

const Actor := preload("res://player/player.gd")
const Wisp := preload("res://factory/art/mana_wisp.svg")
enum Size { SMALL, MEDIUM, LARGE }
const CAPACITIES := [50.0, 100.0, 150.0]
const NAMES := ["小型", "中型", "大型"]
const REACH := 24.0
const ABSORPTION_RATE := 10.0
# Includes the largest wisp at full scale, rotation and vertical bob.
const MOTION_BOUNDS := Rect2(-24, -24, 48, 48)

@export var grade := Size.SMALL
# Stable save identity, including saves that predate the access check.
var rolled_position: Vector2
@onready var remaining: float = CAPACITIES[grade]
var phase := 0.0

func _enter_tree()->void:
	add_to_group(&"survey_fixtures")

func survey_bounds()->Rect2:
	var radius:=11.0+2.0*grade
	return Rect2(global_position-Vector2.ONE*radius,Vector2.ONE*radius*2.0)

func interaction_point() -> Vector2:
	return global_position

func reachable(actor: Actor) -> bool:
	return remaining > 0.0 and global_position.distance_squared_to(actor.global_position) <= REACH * REACH

func contains_pointer(point: Vector2) -> bool:
	return to_local(point).length() <= 11.0 + 2.0 * grade

func title() -> String:
	return tr("%s魔力漩涡") % tr(NAMES[grade])

func interaction_label(_actor: Actor, _slot: int) -> String:
	return "%s · %d" % [title(), ceili(remaining)]

func absorb(actor: Actor, delta: float) -> void:
	var rate := ABSORPTION_RATE * (2.0 if actor.build.skill(&"affinity") else 1.0)
	var accepted := actor.recover_mana(minf(remaining, rate * delta))
	remaining -= accepted / actor.mana_gain_factor()
	if remaining <= 0.000001:
		remaining = 0.0
		hide()
		set_process(false)

func _process(delta: float) -> void:
	phase = fmod(phase + delta * 2.0, TAU)
	if get_viewport_rect().intersects(get_global_transform_with_canvas() * MOTION_BOUNDS):
		queue_redraw()

func _draw() -> void:
	var ratio: float = remaining / CAPACITIES[grade]
	var radius := (12.0 + 3.0 * grade) * (0.72 + 0.28 * ratio)
	var center := Vector2(0, -1.5 + sin(phase) * 1.2)
	draw_set_transform(center, 0.06 * sin(phase), Vector2.ONE * (1.0 + 0.035 * cos(phase)))
	draw_texture_rect(Wisp, Rect2(-Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false)
	for i in 3:
		var angle := phase + i * TAU / 3.0
		var mote := Vector2(cos(angle) * radius * 0.74, sin(angle) * radius * 0.47)
		draw_circle(mote, 0.45 + 0.2 * sin(angle), Color("#b8edff"), true, -1, true)
