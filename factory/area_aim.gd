extends Node2D

const Style := preload("res://factory/interface_finish.gd")
const MINT := Color("#8cf5dc")
const LILAC := Color("#cfb1ff")
const BLOCKED := Color("#ff997f")
const INK := Color("#142131cc")

var reach := 0.0
var radius := 0.0
var target := Vector2.INF
var valid := false
var chant := -1.0
var framed := false

func _init() -> void:
	z_index = 5
	hide()

func present(origin: Vector2, point: Vector2, limit: float, area: float, allowed: bool, progress := -1.0, frame := false) -> void:
	global_position = origin
	var local := point - origin
	if visible and target == local and reach == limit and radius == area and valid == allowed and chant == progress and framed == frame:
		return
	target = local
	reach = limit
	radius = area
	valid = allowed
	chant = progress
	framed = frame
	show()
	queue_redraw()

func _draw() -> void:
	if reach > 0.0:
		draw_arc(Vector2.ZERO, reach, 0, TAU, 100, Color("#a8d5e99c"), 0.65, true)
	if not target.is_finite(): return
	var tint := MINT if reach > 0.0 else LILAC
	if framed:
		# Corner marks identify the cursor. The circle is the actual damage boundary.
		for side in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var corner: Vector2 = target + side * 12.0
			var mark := PackedVector2Array([corner - Vector2(5*side.x,0),corner,corner - Vector2(0,5*side.y)])
			draw_polyline(mark, INK, 2.4, true)
			draw_polyline(mark, tint if valid else BLOCKED, 1.2, true)
	if valid:
		draw_circle(target, radius, Color(tint, 0.08))
		draw_arc(target, radius, 0, TAU, 80, INK, 1.6, true)
		draw_arc(target, radius, 0, TAU, 80, tint, 0.8, true)
		if chant > 0.0:
			# The inner arcs converge while the outer boundary stays at the damage radius.
			var inner := lerpf(radius - 4.5, 5.0, chant)
			for i in 4:
				var a := PI * (i * 0.5 + chant)
				draw_arc(target, inner, a, a + 0.92, 20, Color("#ddcaffb8"), 0.6, true)
				Style.spark(self, target + Vector2.from_angle(a + 0.92) * inner, 1.7, Color.WHITE)
		for i in 4:
			var dir := Vector2.from_angle(i * PI / 2)
			if reach > 0.0:
				draw_line(target + dir * (radius - 4), target + dir * (radius + 2), tint, 1.15, true)
			else:
				Style.spark(self, target + dir * radius, 3.5, Color.WHITE)
		if reach > 0.0:
			draw_circle(target, 2.2, INK, true, -1, true)
			draw_circle(target, 1.3, tint, true, -1, true)
		else:
			Style.spark(self, target, 7.2, INK)
			Style.spark(self, target, 5.8, LILAC)
			Style.spark(self, target, 3.7, Color.WHITE)
	else:
		draw_circle(target, 5.5, INK, true, -1, true)
		for side in [-1, 1]:
			var d := Vector2(2.5, side * 2.5)
			draw_line(target - d, target + d, BLOCKED, 1.2, true)
