extends Node

const Inventory := preload("res://player/inventory.gd")
const Clips := [preload("res://factory/audio/bell_0.wav"), preload("res://factory/audio/bell_1.wav"), preload("res://factory/audio/bell_2.wav")]
const SMALL_RADIUS := 50.0
const MONITOR_RADIUS := SMALL_RADIUS * 1.2
enum Volume { SMALL, MEDIUM, LARGE }
var actor
var hand: int:
	get: return actor.inventory.bell_hand
	set(value): actor.inventory.bell_hand = value
var stride_left := 0.0
var voices: Array[AudioStreamPlayer] = []

func setup(player) -> void:
	actor = player
	actor.inventory.changed.connect(_validate_hand)
	actor.body.equipment_changed.connect(_validate_hand)
	actor.body.struggle_tension.connect(_on_effort)
	actor.body.slip_motion.connect(ring.bind(Volume.SMALL))
	actor.action_reported.connect(_action)
	actor.techniques.strike.connect(_strike)
	for clip in Clips:
		var voice := AudioStreamPlayer.new()
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		voice.stream = clip
		voice.max_polyphony = 12
		voice.bus = preload("res://factory/audio_mix.gd").route(&"Effects")
		voice.volume_db = [-16.0,-11.0,-6.0][voices.size()]
		add_child(voice)
		voices.append(voice)

func can_hold(slot: int) -> bool:
	var inv: Inventory = actor.inventory
	return actor.body.loudest_bell() != null and actor.body.trait_of("arm_bound") == 0 and Inventory.is_hand(slot) and inv.slot_enabled(slot) and inv.handle_slot != slot and inv.item_at(slot) == null

func toggle(slot: int) -> void:
	if hand == slot:
		release()
	elif can_hold(slot):
		hand = slot
		actor.inventory.changed.emit()
		actor.action_reported.emit("按住了铃铛", &"info")

func release() -> void:
	if hand < 0: return
	hand = -1
	actor.inventory.changed.emit()
	actor.action_reported.emit("松开了铃铛", &"info")

func restore(slot: int) -> void:
	hand = slot if can_hold(slot) else -1
	actor.inventory.changed.emit()

func _validate_hand() -> void:
	if hand >= 0 and not can_hold(hand): release()

func _action(_message: String, cue: StringName) -> void:
	if cue == &"hop": ring(Volume.SMALL)
	if cue == &"walk": stride_left = 0.0

func _strike(move: int, _direction: Vector2, _reach: float, _heights: int, _damage: int) -> void:
	if move == actor.Techniques.Move.PUNCH: release()
	ring(Volume.LARGE if move == actor.Techniques.Move.KICK else Volume.MEDIUM)

func _on_effort(_item, continuing: bool) -> void:
	if not continuing: ring(Volume.MEDIUM)

func walk(distance: float, sprinting: bool, delta: float) -> void:
	if not actor.body.loudest_bell(): return
	var upright: bool = actor.posture == actor.Posture.STANDING
	stride_left -= actor.stride_fraction(distance, delta)
	while stride_left <= 0.0:
		stride_left += 1.0
		ring(Volume.MEDIUM if upright and sprinting else Volume.SMALL)

func ring(power: int, shared_impact := false) -> bool:
	var item = actor.body.loudest_bell()
	if not item or hand >= 0: return false
	var volume := mini(Volume.LARGE, power + int(item.level >= 4))
	var cues := [actor.NoiseCue.BELL_SMALL, actor.NoiseCue.BELL_MEDIUM, actor.NoiseCue.BELL_LARGE]
	var audible: int = actor.noise_volume(cues[volume]) if shared_impact else actor.emit_noise(cues[volume],actor.global_position)
	if audible >= 0: voices[audible].play()
	actor.body.bell_rang.emit(volume)
	return true

