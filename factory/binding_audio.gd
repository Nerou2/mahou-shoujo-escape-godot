extends AudioStreamPlayer

const Binding := preload("res://player/restraint.gd")
const Kind := Binding.Kind
enum MaterialType { LEATHER, ROPE, METAL, TAPE, RUBBER, FABRIC, CLASP, DEVICE, WOOD }

const Tension := preload("res://factory/audio/rope-leather-tension.mp3")

# Equipping and pulling have separate players so a
# completed fitting cannot swallow the first damage tick in the same frame.
const Sounds := {
	MaterialType.WOOD: [preload("res://factory/audio/gear/wood_fit.wav"), preload("res://factory/audio/gear/wood_strain.wav")],
	MaterialType.LEATHER: [Tension, Tension],
	MaterialType.ROPE: [Tension, Tension],
	MaterialType.METAL: [preload("res://factory/audio/gear/metal_fit.wav"), preload("res://factory/audio/gear/metal_strain.wav")],
	MaterialType.TAPE: [preload("res://factory/audio/gear/tape_fit.wav"), preload("res://factory/audio/gear/tape_strain.wav")],
	MaterialType.RUBBER: [preload("res://factory/audio/gear/rubber_fit.wav"), preload("res://factory/audio/gear/rubber_strain.wav")],
	MaterialType.FABRIC: [preload("res://factory/audio/gear/fabric_fit.wav"), preload("res://factory/audio/gear/fabric_strain.wav")],
	MaterialType.CLASP: [preload("res://factory/audio/gear/clasp_fit.wav"), preload("res://factory/audio/gear/clasp_strain.wav")],
	MaterialType.DEVICE: [preload("res://factory/audio/gear/device_fit.wav"), preload("res://factory/audio/gear/device_strain.wav")],
}

var fitting := AudioStreamPlayer.new()
var last_fit := -1
var last_effort := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = preload("res://factory/audio_mix.gd").route(&"Effects")
	fitting.bus = bus
	add_child(fitting)

# 这些种类有专门的声音，其余按材质。
const SOUND := {
	Kind.TAPE_SEPARATE: MaterialType.TAPE,
	Kind.TAPE_TOGETHER: MaterialType.TAPE,
	Kind.X_GAG: MaterialType.TAPE,
	Kind.LATEX_SUIT: MaterialType.RUBBER,
	Kind.LATEX_SUIT_II: MaterialType.RUBBER,
	Kind.PLUG_CORE: MaterialType.RUBBER,
	Kind.MOUTH_PLUG: MaterialType.RUBBER,
	Kind.HARNESS_PLUG: MaterialType.RUBBER,
	Kind.BALL_GAG: MaterialType.RUBBER,
	Kind.ANKLE_STOCKS: MaterialType.WOOD,
	Kind.CLOTH_WAD: MaterialType.FABRIC,
	Kind.CLOTH_GAG: MaterialType.FABRIC,
	Kind.FINGER_CUFFS: MaterialType.CLASP,
	Kind.TOE_CUFFS: MaterialType.CLASP,
	Kind.BIT_GAG: MaterialType.CLASP,
	Kind.HARNESS_BIT: MaterialType.CLASP,
	Kind.OPENER: MaterialType.CLASP,
	Kind.HARNESS_OPENER: MaterialType.CLASP,
	Kind.ANAL_HOOK: MaterialType.CLASP,
	Kind.TENSION_RING: MaterialType.CLASP,
	Kind.VIBRATION_RING: MaterialType.CLASP,
	Kind.BELL_RING: MaterialType.CLASP,
	Kind.VIBRATION_EGG: MaterialType.DEVICE,
	Kind.WAND: MaterialType.DEVICE,
	Kind.INSERT_WAND: MaterialType.DEVICE,
	Kind.CLASSIC_INSERT: MaterialType.DEVICE,
	Kind.BEADS: MaterialType.DEVICE,
}

static func material_for(item: Binding) -> MaterialType:
	var sound: Variant = SOUND.get(item.kind)
	if sound != null: return sound
	match item.family:
		Binding.Family.CUFF: return MaterialType.METAL
		Binding.Family.ROPE: return MaterialType.ROPE
	return MaterialType.LEATHER

func _play_cue(channel: AudioStreamPlayer, sample: AudioStream, gain_db: float) -> void:
	if channel.stream != sample:
		channel.stream = sample
		# The original recording peaks around -22 dBFS before gain.
		channel.volume_db = 11.0 if sample == Tension else gain_db
		channel.max_polyphony = 2 if sample == Tension else 1
	channel.play()

func on_equipped(item: Binding) -> void:
	var frame := Engine.get_process_frames()
	if frame == last_fit: return
	last_fit = frame
	_play_cue(fitting, Sounds[material_for(item)][0], -9.0)

func on_tension(item: Binding, continuing := false) -> void:
	var frame := Engine.get_process_frames()
	if frame == last_effort: return
	var sample: AudioStream = Sounds[material_for(item)][1]
	if continuing and playing and stream == sample: return
	last_effort = frame
	_play_cue(self, sample, -10.0)
