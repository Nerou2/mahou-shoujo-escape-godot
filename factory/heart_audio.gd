extends AudioStreamPlayer

const Pleasure := preload("res://player/pleasure.gd")
var _phase := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	bus = preload("res://factory/audio_mix.gd").route(&"Effects")

func tick(delta: float, ratio: float, calm: bool, meter: Pleasure) -> void:
	if delta == 0.0:
		_phase = 0.0
		stop()
		return
	var locked := meter.lock_left > 0.0
	if calm or (not locked and ratio <= .5):
		_phase = 0.0
		return
	var drive := (ratio - .5) * 2.0
	var quiet := locked and meter.voice == Pleasure.Voice.QUIET
	if locked:
		drive = smoothstep(0.0, meter.lock_duration, meter.lock_left)
		if quiet: drive *= .65
	# Lead the two gauge peaks (.14 and .37) by the soft attack and mixer latency.
	var step := delta * lerpf(1.05, 1.95, drive)
	_phase = fmod(_phase + step, 1.0)
	var before := _phase - step
	var first := before < .07 and _phase >= .07
	var second := before < .30 and _phase >= .30
	if not first and not second: return
	if not stream: stream = _thump()
	pitch_scale = (.95 if first else 1.12) + .06 * drive
	volume_db = lerpf(-28.0, -12.0, drive) - (0.0 if first else 5.0)
	if quiet: volume_db -= 4.0
	play()

# A short falling resonance with soft, filtered friction. Keep gameplay RNG untouched.
static func _thump() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 12000
	var pcm := PackedByteArray()
	pcm.resize(2 * 1500)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7103
	var rustle := 0.0
	for i in 1500:
		var t := i / 12000.0
		var decay := exp(-34.0 * t)
		var envelope := smoothstep(0.0,.012,t) * decay * (1.0 - smoothstep(.085,.125,t))
		var body := sin(TAU * (53.0*t + .88*(1.0-decay))) + .25*sin(TAU*133.0*t)
		rustle = lerpf(rustle, rng.randf_range(-1.0,1.0), .085)
		pcm.encode_s16(2*i, roundi(23000.0 * envelope * (body + rustle)))
	sound.data = pcm
	return sound
