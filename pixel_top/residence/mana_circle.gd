extends Node2D

const Actor := preload("res://player/player.gd")
const RATE := 3.0

var actor: Actor
var area: Shape2D
var radius: float
var glow := ShaderMaterial.new()
var intensity := 0.0

func _init(player: Actor, center: Vector2, extent: float, square: bool) -> void:
	actor = player
	position = center
	radius = extent
	# The equipment inspector can run recovery while world physics is paused.
	actor.mana_recovery_tick.connect(_recover)
	if square:
		var mat := RectangleShape2D.new()
		mat.size = Vector2.ONE * radius * 2.0
		area = mat
	else:
		var rug := CircleShape2D.new()
		rug.radius = radius
		area = rug
	glow.shader = preload("res://pixel_top/residence/mana_circle.gdshader")
	glow.set_shader_parameter("extent",radius)
	glow.set_shader_parameter("square_mat",square)
	material = glow

func _recover(delta: float) -> void:
	var marker := actor.marker
	var airborne := actor.posture == Actor.Posture.STANDING and actor.step.active
	var touching := not airborne and area.collide(global_transform,marker.shape,marker.global_transform)
	if touching and actor.mana_room > 0.0:
		actor.recover_mana(RATE * delta,true)
	var next := move_toward(intensity,1.0 if touching else 0.0,delta * 4.0)
	if next != intensity:
		intensity = next
		glow.set_shader_parameter("intensity",intensity)

func _draw() -> void:
	var half_size := Vector2.ONE * (radius + 4.0)
	draw_rect(Rect2(-half_size,half_size*2.0),Color.WHITE)
