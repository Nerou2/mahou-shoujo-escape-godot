extends Node2D

func _ready() -> void:
	var disc := ShaderMaterial.new()
	disc.shader = preload("res://pixel_top/residence/astral_spring.gdshader")
	material = disc

func _draw() -> void:
	draw_rect(Rect2(-24,-24,48,48),Color.WHITE)
