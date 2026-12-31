extends Node

const Actor := preload("res://player/player.gd")
const HeelStep := [
	preload("res://factory/audio/hop/heel_step_01.wav"),
	preload("res://factory/audio/hop/heel_step_02.wav"),
	preload("res://factory/audio/hop/heel_step_03.wav"),
	preload("res://factory/audio/hop/heel_step_04.wav"),
]
const HeelLand := [
	preload("res://factory/audio/hop/heel_land_01.wav"),
	preload("res://factory/audio/hop/heel_land_02.wav"),
	preload("res://factory/audio/hop/heel_land_03.wav"),
	preload("res://factory/audio/hop/heel_land_04.wav"),
]
const Soft := [
	preload("res://factory/audio/hop/soft_01.wav"),
	preload("res://factory/audio/hop/soft_02.wav"),
	preload("res://factory/audio/hop/soft_03.wav"),
	preload("res://factory/audio/hop/soft_04.wav"),
]
const Firm := [
	preload("res://factory/audio/hop/firm_01.wav"),
	preload("res://factory/audio/hop/firm_02.wav"),
	preload("res://factory/audio/hop/firm_03.wav"),
	preload("res://factory/audio/hop/firm_04.wav"),
]
const Cuff := [
	preload("res://factory/audio/hop/cuff_01.wav"),
	preload("res://factory/audio/hop/cuff_02.wav"),
	preload("res://factory/audio/hop/cuff_03.wav"),
	preload("res://factory/audio/hop/cuff_04.wav"),
]
const Lift := [
	preload("res://factory/audio/hop/lift_01.wav"),
	preload("res://factory/audio/hop/lift_02.wav"),
	preload("res://factory/audio/hop/lift_03.wav"),
	preload("res://factory/audio/hop/lift_04.wav"),
]

var actor: Actor
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
var variant := 0
var heel_variant := 0
var stride_left := 0.0
var hit_wait := 0.0
var landing_wait := 0.0
var heavy_landing := false

func _init(player: Actor) -> void:
	name = "HopAudio"
	# The balance intro can pause the scene on the very frame of impact.
	process_mode = Node.PROCESS_MODE_ALWAYS
	actor = player
	# Keep the previous landing's tail audible during fast hops.
	for i in 3:
		var voice := AudioStreamPlayer.new()
		voice.bus = preload("res://factory/audio_mix.gd").route(&"Effects")
		add_child(voice)
		voices.append(voice)
	actor.action_reported.connect(_on_action)
	actor.hop_landed.connect(_on_landing)
	actor.toppled.connect(_on_topple)
	actor.pleasure.value_changed.connect(_on_value)
	actor.walked.connect(_on_walked)
	actor.impacted.connect(_on_impact)
	actor.techniques.strike.connect(_on_strike)

func _physics_process(delta: float) -> void:
	if get_tree().paused: return
	hit_wait = maxf(0.0, hit_wait - delta)
	if landing_wait > 0:
		landing_wait = maxf(0.0,landing_wait-delta)
		if landing_wait == 0.0:
			_play(preload("res://factory/audio/fall_impact.wav"), -8.0 if heavy_landing else -14.0, .92 if heavy_landing else 1.08)

func _on_topple(origin: Actor.Posture, sounded: bool) -> void:
	# SoundWave already played a normal fall or hook break. This foley never alerts enemies.
	landing_wait = 0.0 if sounded else Actor.impact_delay(origin)
	heavy_landing = origin == Actor.Posture.STANDING

func _on_value(amount: float) -> void:
	if amount == 0.0: landing_wait = 0.0

func _on_impact() -> void:
	if hit_wait > 0.0: return
	hit_wait = 0.26
	_play(preload("res://factory/audio/hop/bump.wav"), -8.0)

func _on_strike(move: int, _direction, _reach, _heights, _damage) -> void:
	if actor.techniques.swing_ranged or (actor.techniques.gun_rank and move == Actor.Techniques.Move.PUNCH): return
	var kick: bool = move == Actor.Techniques.Move.KICK
	_play(preload("res://factory/audio/hop/swish.wav"), -9.0 if kick else -12.0, 0.86 if kick else 1.25)

func _cuffed() -> bool:
	var ankle := actor.body.effective_binding_at(&"ankle")
	return ankle != null and ankle.kind in Actor.Body.Binding.CUFFS_BY_SLOT[&"ankle"]

func _on_action(_message: String, cue: StringName) -> void:
	if cue == &"walk":
		stride_left = 0.0
	elif cue == &"hop":
		if not actor.body.wearing_heels and _cuffed():
			_play(Lift[variant], -6.0)
		else:
			_play(preload("res://factory/audio/hop/spring.wav"), -12.0)

func _on_walked(distance: float, delta: float) -> void:
	# Use actual travel, with shorter strides when movement is restricted.
	stride_left -= Actor.stride_fraction(distance, delta)
	if stride_left <= 0.0:
		if actor.body.wearing_heels:
			_play(HeelStep[heel_variant], -7.0)
		else:
			_play(preload("res://factory/audio/hop/stride.wav"), -14.0, 0.94 + 0.04 * heel_variant)
		heel_variant = (heel_variant + 1) % HeelStep.size()
		stride_left += 1.0

func _on_landing(sprinting: bool) -> void:
	stride_left = 0.0
	if actor.body.wearing_heels:
		_play(HeelLand[variant], -2.5)
	elif _cuffed():
		_play(Cuff[variant], -6.0)
	else:
		_play(Firm[variant] if sprinting else Soft[variant], -10.0)
	variant = (variant + 1) % Soft.size()

func _play(sample: AudioStream, gain_db: float, pitch := 1.0) -> void:
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = sample
	voice.volume_db = gain_db
	voice.pitch_scale = pitch
	voice.play()
