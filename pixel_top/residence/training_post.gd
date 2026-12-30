extends StaticBody2D

const FontBody := preload("res://factory/art/fonts/body.otf")
const INK := Color("392638")
const DURATION := .68
var hull_radius := 9.0
var heights := 7
# The training post always remains a valid target.
var health := 1
var last_damage := 0
var hits := 0
var remaining := 0.0
var recoil := Vector2.ZERO
var tint := Color.WHITE

func _ready() -> void:
	var shape := CircleShape2D.new()
	shape.radius = hull_radius
	var block := CollisionShape2D.new()
	block.shape = shape
	add_child(block)
	collision_layer = heights
	add_to_group(&"melee_targets")
	set_process(false)

func take_hit(damage: int, kick: bool) -> void:
	hits += 1
	last_damage = damage
	tint = Color("7dffeb") if kick else Color("ffdc78")
	recoil = Vector2.UP.rotated(get_parent().player.techniques.swing_angle) * (4.0 if kick else 2.5)
	remaining = DURATION
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	remaining = maxf(0.0,remaining-delta)
	set_process(remaining > 0)
	queue_redraw()

func _draw() -> void:
	var t := DURATION-remaining
	var shift := recoil * sin(t*36) * exp(-10*t)
	draw_circle(Vector2(1,2),11,Color("17192a74"))
	draw_circle(Vector2.ZERO,10,INK)
	draw_circle(Vector2.ZERO,9,Color("734733"))
	draw_circle(Vector2.ZERO,8,Color("bf8151"))
	for i in 4:
		draw_circle(Vector2.from_angle(PI*.25+i*PI*.5)*8.4,.7,Color("ffdfa1"))
	draw_set_transform(shift)
	for side in [-1,1]:
		draw_rect(Rect2(side*9-4,-2,8,5),INK)
		draw_rect(Rect2(side*9-4,-1,8,3),Color("ebac6e"))
		draw_rect(Rect2(side*12-2,-3,4,7),INK)
		draw_rect(Rect2(side*12-1.5,-2,3,5),Color("de6454"))
		draw_rect(Rect2(side*12-1.5,-1,3,1),Color("ffb06e"))
	for layer in [[7.6,INK],[6.6,Color("e2a061")],[5.8,Color("934934")],[5.0,Color("ffe3ac")],[3.9,Color("c14445")],[2.3,Color("ffead0")],[1.4,Color("d44440")]]:
		draw_circle(Vector2(0,-1),layer[0],layer[1])
	if remaining <= 0: return
	draw_circle(Vector2.ZERO,7,Color(1,1,.9,maxf(0,.7-t*5)))
	var alpha := minf(1.0,remaining*4)
	draw_set_transform(Vector2(-8,-14-t*15),0,Vector2.ONE*.22)
	draw_string_outline(FontBody,Vector2.ZERO,str(last_damage),HORIZONTAL_ALIGNMENT_CENTER,72,34,7,Color(INK,alpha))
	draw_string(FontBody,Vector2.ZERO,str(last_damage),HORIZONTAL_ALIGNMENT_CENTER,72,34,Color(tint,alpha))