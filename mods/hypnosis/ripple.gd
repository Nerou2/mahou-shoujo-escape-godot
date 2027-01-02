extends Node2D

const DURATION := 0.56
# ObsydianX, Interface SFX Pack 1 (CC0), back_style_3_001.
# https://obsydianx.itch.io/interface-sfx-pack-1 — descending pitch, low-pass and fade.
var sound := AudioStreamPlayer.new()
var ages: Array[float] = []

func _ready() -> void:
	name = "HypnosisRipple"
	z_index = 12
	sound.stream = preload("res://mods/hypnosis/pulse.wav")
	sound.bus = preload("res://factory/audio_mix.gd").route(&"Effects")
	sound.volume_db = -6.0
	add_child(sound)
	set_process(false)

func pulse() -> void:
	sound.play()
	ages.append(0.0)
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	for i in ages.size(): ages[i] += delta
	while not ages.is_empty() and ages.front() >= DURATION: ages.pop_front()
	set_process(not ages.is_empty())
	queue_redraw()

func _draw() -> void:
	for age in ages:
		var t := age / DURATION
		var radius := 7.0 + 37.0 * (1.0 - (1.0 - t) * (1.0 - t))
		var alpha := 1.0 - smoothstep(0.12, 1.0, t)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, Color(1, 0.08, 0.54, 0.32 * alpha), 5.0, true)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, Color(1, 0.49, 0.8, alpha), 2.0, true)
