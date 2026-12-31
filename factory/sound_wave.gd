extends Node2D

const Actor := preload("res://player/player.gd")
const SoundZones := preload("res://factory/sound_zones.gd")
const Ring := preload("res://factory/sound_wave.gdshader")
const SOUNDS := {
	Actor.NoiseCue.POCKET: preload("res://factory/audio/field/blink.wav"),
	Actor.NoiseCue.POCKET_LARGE: preload("res://factory/audio/field/blink.wav"),
	Actor.NoiseCue.BRACE: preload("res://factory/audio/container_latch.wav"),
	Actor.NoiseCue.BRACE_LARGE: preload("res://factory/audio/vent_clatter.wav"),
	Actor.NoiseCue.HOOK_BREAK: preload("res://factory/audio/vent_clatter.wav"),
	Actor.NoiseCue.ALARM: preload("res://factory/audio/floor_alarm.wav"),
	Actor.NoiseCue.CONTAINER: preload("res://factory/audio/container_latch.wav"),
	Actor.NoiseCue.CONTAINER_SMALL: preload("res://factory/audio/container_latch.wav"),
	Actor.NoiseCue.FALL: preload("res://factory/audio/fall_impact.wav"),
	Actor.NoiseCue.VENT: preload("res://factory/audio/vent_clatter.wav"),
}

var _regions: Array[Rect2] = []
var _ring := ShaderMaterial.new()
var _duration := 0.0
var _elapsed := 0.0

func _set_front(front: SoundZones.Front, base: float, loud: bool) -> void:
	global_position = front.center
	z_as_relative = false
	z_index = 8
	_duration = 0.96 if loud else 0.72
	for area in front.regions:
		_regions.append(Rect2(area.position - front.center, area.size))
	_ring.shader = Ring
	_ring.set_shader_parameter("reach", front.radius)
	_ring.set_shader_parameter("source_reach", base)
	_ring.set_shader_parameter("travelled", front.travelled)
	_ring.set_shader_parameter("loud", loud)
	material = _ring
	queue_redraw()

func play(cue: Actor.NoiseCue, fronts: Array[SoundZones.Front], volume: int, listener: Vector2) -> void:
	# A wrong code sounds immediately while the keypad pauses the scene.
	if cue == Actor.NoiseCue.ALARM and get_tree().paused:
		process_mode = PROCESS_MODE_ALWAYS
	var source := fronts[0]
	var loud := volume == Actor.Bells.Volume.LARGE
	_set_front(source, source.radius, loud)
	# Relay only the visual wave at a doorway, never replay the sound.
	for i in range(1, fronts.size()):
		var relay := new()
		add_child(relay)
		relay._set_front(fronts[i], source.radius, loud)
	# HopAudio and the voice track handle their own cues, including during a balance pause.
	if SOUNDS.has(cue):
		# The player's own foley stays local. A remote alarm can be heard via
		# more than one doorway, but plays only once at its strongest level.
		var gain := 1.0
		if cue == Actor.NoiseCue.ALARM:
			gain = 0.0
			for front in fronts:
				if front.contains(listener):
					gain = maxf(gain, (front.radius - front.center.distance_to(listener)) / source.radius)
			if gain <= 0.0: return
		var sound := AudioStreamPlayer.new()
		sound.bus = preload("res://factory/audio_mix.gd").route(&"Effects")
		sound.stream = SOUNDS[cue]
		sound.volume_db = -17.0 if volume == Actor.Bells.Volume.SMALL else (-6.0 if loud else -12.0)
		sound.volume_db += linear_to_db(gain)
		add_child(sound)
		sound.play()

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		queue_free()
	else:
		_ring.set_shader_parameter("progress", _elapsed / _duration)

func _draw() -> void:
	for region in _regions:
		draw_rect(region, Color.WHITE)
