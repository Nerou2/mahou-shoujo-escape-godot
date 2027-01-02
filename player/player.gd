extends CharacterBody2D

const Rooms := preload("res://factory/rooms.gd")
const Terms := preload("res://factory/terms.gd")

enum Posture { STANDING, SITTING, SUPINE, CROUCHING }
enum Recovery { REST, CRAWL, ACTION, ACTIVE, FULL }
enum PhysicalCue { EXHAUSTED, UNSTEADY, STEADIED, FELL }
enum NoiseCue { HEELS, CONTAINER, FALL, VENT, ALARM, CLIMAX, BELL_SMALL, BELL_MEDIUM, BELL_LARGE, HOOK_BREAK, MONITOR, CONTAINER_SMALL, BRACE, BRACE_LARGE, POCKET, POCKET_LARGE }
signal noise_made(cue: NoiseCue, origin: Vector2)
var _emitted_volume := -1
signal hop_landed(sprinting: bool)
signal zipper_opened(forced: bool)
signal walked(distance: float, delta: float)
signal physical_reaction(cue: PhysicalCue)
# Presentation only. A supported climax or a failed fit has no landing.
signal toppled(origin: Posture, sounded: bool)
enum Disruption { CANCEL, ACTION, MOTOR, RELEASE, MOTOR_RELEASE }
signal disrupted(cause: Disruption)
signal posture_changed(value: Posture)
signal crouch_pickup_ready(request: Dictionary)
signal stamina_changed
signal stamina_depleted
signal voluntary_action
signal mana_changed(amount: float)
signal mana_storage_changed
signal mana_recovery_tick(delta: float)
signal gait_changed
signal reverse_mode_changed
signal motion_requested(motion: Vector2)
signal action_resolved(success: bool)
signal grip_invalidated
signal enemy_stamina_lost(amount: float)
signal impacted
signal vibration_started
var motor_channels: Dictionary[StringName, AudioStreamPlayer] = {}
var _active_motors: Dictionary[StringName, Body.Binding.Motor] = {}
var _empathy_sync_cd := 0.0
var _last_toy_bands: Dictionary = {}
signal actions_interrupted
signal action_reported(message: String, cue: StringName)
# Optional context for synchronous listeners. Audio still receives the original cue.
var action_subject: RefCounted
var action_brief := ""
signal spell_cast(spell: Resource, result: int, method: int)

const Body := preload("res://player/body_parts.gd")
const WAND_AUDIO := [preload("res://player/vibration/wand0.wav"),preload("res://player/vibration/wand1.wav"),preload("res://player/vibration/wand2.wav")]
const MOTOR_SLOTS := [&"nipples", Body.Binding.WAND, Body.Binding.INSERT] + Body.Binding.EGG_SLOTS
const VIBRATION_PAUSE_SECONDS := 0.2
const OVERDRIVE_SECONDS := 60.0
var overdrive_left := 0.0
const ENERGY_SECONDS := 40.0
const ENERGY_RATE := 3.0
var energy_left := 0.0
var vibration_pause_left := 0.0
var qte_interrupt_left := 0.0
var qte_input_left := 0.0
var external_qte_release: Callable
const Bed := preload("res://factory/bed.gd")
const Stool := preload("res://pixel_top/stool.gd")
const SEATED_RECOVERY := 1.5
const EscapeActions := preload("res://player/escape_actions.gd")
const Contact := Body.Contact
const SLEEVE_PROFILES := [&"upper_arm", &"forearm", &"hand"]
const Inventory := preload("res://player/inventory.gd")
const Item := preload("res://items/item.gd")
const Spell := preload("res://player/spell.gd")
const CONTROL_COOLDOWN := 1.0
const CONTROL_KEY := "telekinesis"
# Uses of a knife made without the blade skill. The multiplayer branch also reads this name, to check knives it receives.
static var BLADE_USES: int:
	get: return Talents.Skills.blade_uses(0)
const MAX_MAGIC_KNIVES := 2
static var PERCEPTION: Spell = Talents.PERCEPTION
static var UNLOCK: Spell = Talents.UNLOCK
static var BOLT: Spell = Talents.BOLT
signal bolt_fired(direction: Vector2, target: Node2D, charge: float, damage: int)
var bolt_charge := 0.0
var bolt_front := Vector2.ZERO
var bolt_aim := Vector2.ZERO
var _bolt_touch_axis := Vector2.ZERO
var scene_aim_point: Callable
var scene_bolt_selection: Callable
var _bolt_tap_left := 0.0
const BOLT_TAP_SECONDS := 0.2
var _bolt_mouse := Vector2.INF
var _bolt_drag_origin := Vector2.INF
const BOLT_POINTER_SLOP := 6.0
var _bolt_source: StringName
var _pending_bolt := {}
var bolt_pending: bool:
	get: return not _pending_bolt.is_empty()
const Charm := Body.Binding.Charm
const ShockCollar := Body.Binding.ShockCollar
signal collar_ping(origin: Vector2)
var _monitor_stride := 0.0
signal manual_unlock
var _paid_mana := 0.0
var _cast_remote_unlock := false
var casting: Spell
var cast_progress := 0.0
var _cast_slot: StringName
var _cast_target: Object
var scene_lock_in_reach: Callable

const Talents := preload("res://player/talent_build.gd")
static var MUSCLE: Spell = Talents.MUSCLE
@export var debug_all_spells := false:
	set(value): debug_all_spells = value and preload("res://factory/build_mode.gd").allows_tools()
var build := Talents.new()
var home_rank := 0
var _skill_position := Vector2.INF

func sync_skill_room() -> void:
	if not build.skill(&"home") or position == _skill_position: return
	_skill_position = position
	var floor_node := get_node_or_null("../Floor")
	if not floor_node or not floor_node.has_method("location_at"): return
	var next := build.skill(&"home") if Rooms.info(floor_node.location_at(position)).has("home") else 0
	if home_rank != next:
		home_rank = next
		_sync_stamina_limit()

func breathing_bonus() -> float:
	var level := build.skill(&"breath")
	if not level: return 0.0
	if not body.effective_gag(): return 0.25
	if level == 1 or body.breathless: return 0.0
	return 0.125 if level == 2 else 0.25

func blade_limit() -> int:
	return Talents.Skills.blade_uses(build.skill(&"blade"))

func direct_blade() -> bool:
	return build.skill(&"blade") >= 3 and has_magic_knife()

signal visibility_spell_changed(active: bool)
signal dazzle_cast
signal burst_at(point: Vector2)
signal decoy_cast(at: Vector2)
var decoy_allowed: Callable
var steering_decoy := false
signal knife_conjured(item: Item)
var invisible_left := 0.0
var invisible_cooldown := 0.0
# Spells are keyed by id, with "shared:" in front for the interference term. The other keys are plain timers.
# Assigning restores a save, which may still hold file paths.
var spell_cooldowns: Dictionary = {}:
	set(saved):
		spell_cooldowns = {}
		for key: String in saved:
			var shared := key.begins_with(SHARED)
			spell_cooldowns[(SHARED if shared else "") + Spell.id_of(key.trim_prefix(SHARED))] = saved[key]
const SHARED := "shared:"
var _expired_cooldowns: Array[String] = []
var cooldown_revision := 0
var magic_knives: Array[Item] = []
var magic_knife: Item:
	get:
		for knife in magic_knives:
			if knife.usable(): return knife
		return null
var scene_lock_metres: Callable
var teleport_randomly: Callable
var blink_allowed: Callable
var blink_to: Callable
const BLINK_LOCK := "blink_damage"
const STAMINA_LOCK := "stamina_damage"
const HIT_LOCK_SECONDS := 3.0
# The dagger shortens Blink to this.
const DAGGER_COOLDOWN := 15.0
const STONE_CAPACITY := 15.0
var stamina_lock_left: float:
	get: return spell_cooldowns.get(STAMINA_LOCK, 0.0)
var orb_clock := 0.0
var starlight := 0
var miracle_time := 0.0
var finale_time := 0.0
var finale_axis := Vector2.UP
var sage_ready := false
# A charge belongs to the resolved spell, including its active effect and full blink timer.
var sage_cooldowns: Dictionary = {}
var orb_ready := false
var carries_orb := false
var carries_dagger := false
var _cast_location := Vector2.INF

func unlock_spell() -> Spell:
	return Talents.REMOTE if not debug_all_spells and Talents.REMOTE in build.loadout else UNLOCK

func casting_equipment_spell() -> bool:
	return casting != null and _cast_slot != &"" and casting.effect == Spell.Effect.UNLOCK

static func make_magic_knife(limit := BLADE_USES) -> Item:
	var knife: Item = preload("res://items/sharp_knife.tres").duplicate()
	knife.display_name = "魔力小刀"
	knife.icon = preload("res://items/magic_knife.svg")
	knife.inspect_model = preload("res://items/models/magic_knife.glb")
	knife.inspection_note = "由魔力凝成，可切割 %d 次。"
	knife.note_arguments = [limit]
	knife.maximum_uses = limit
	knife.tier = 2
	knife.rarity = Item.Rarity.UNCOMMON
	return knife

func has_magic_knife() -> bool:
	return magic_knife != null

func magic_knife_count() -> int:
	var count := 0
	for knife in magic_knives:
		if knife.usable(): count += 1
	return count

func blade_uses_left() -> int:
	var uses := 0
	for knife in magic_knives:
		if knife.usable(): uses += knife.remaining_uses
	return uses

func dispel_magic_knife(item: Item) -> bool:
	if item not in magic_knives: return false
	magic_knives.erase(item)
	item.uses_spent = item.maximum_uses
	return true

func blade_full() -> bool:
	return direct_blade() or magic_knife_count() >= MAX_MAGIC_KNIVES

func conjure_knife(uses := -1) -> void:
	if blade_full(): return
	# Tools can be spent in a hand or a crevice. Reclaim their slots on the next cast.
	magic_knives = magic_knives.filter(func(item): return item.usable())
	var limit := blade_limit()
	var knife := make_magic_knife(limit)
	if uses >= 0: knife.uses_spent = limit - clampi(uses, 0, limit)
	magic_knives.append(knife)
	if not direct_blade(): knife_conjured.emit(knife)

func busy_for_action(required := Recovery.ACTION) -> bool:
	return locked or escape.target != null or posture_target >= 0 or (bed and bed.transferring) or recovery_stage() < required

func busy_for_spell() -> bool:
	return busy_for_action(Recovery.ACTIVE)

var muscle_uses := 0
var muscle_active := false
var mana_clock := 0.0
var mana_limit: float:
	get: return Talents.mana_capacity(magic_proficiency)
const RESERVE_REFILL_RATE := 5.0
@export_range(0, 1000) var mana_storage_capacity := 100
var mana_stored := 0.0
var mana_refill_limit := 100.0
var mana_room: float:
	get: return (mana_limit - mana) + (mana_storage_capacity - mana_stored)
var mana := 100.0:
	set(next):
		var bounded := clampf(next, 0.0, mana_limit)
		var difference := bounded - mana
		mana = bounded
		if difference != 0.0:
			mana_changed.emit(difference)
const FallBalance := preload("res://player/fall_balance.gd")
var balance := FallBalance.new()
var _hop_supported := false
var _hop_sprinting := false
const BOUNCE_SECONDS := 0.56
var bounce_left := 0.0
signal fall_item_dropped(item: Item)
const Pleasure := preload("res://player/pleasure.gd")
var pleasure := Pleasure.new()
var hypnosis := preload("res://mods/hypnosis/hypnosis.gd").new()
var bead_audio := AudioStreamPlayer.new()
var bead_pending := 0
var bead_interval := Timer.new()

func _bead_feedback(count: int, gain: float) -> void:
	if body.miracle_rank: return
	pleasure.gain(gain)
	bead_pending += count
	if bead_pending > 0 and bead_interval.is_stopped(): _pop_bead()

func _pop_bead() -> void:
	if body.miracle_rank: bead_pending = 0
	if bead_pending <= 0: return
	bead_pending -= 1
	bead_audio.pitch_scale = [1.0,1.06,.94,1.03][bead_pending%4]
	bead_audio.play()
	bead_interval.start(.09)

var stamina_limit: float:
	get:
		var extra := 2 * build.skill(&"endurance") * body.worn_restraints if body else 0
		return (Talents.stamina_capacity(strength) + 10 * home_rank + extra) * (1.0-Terms.factor("capacity")) * (0.5 if pleasure.after_left > 0.0 else 1.0)
# Tracks pursuit even without the skill. All enemies share one combat entry.
var focus_active := false
var dodge_ready := false

func sync_focus(chasing: bool) -> void:
	if chasing == focus_active: return
	focus_active = chasing
	dodge_ready = chasing and build.skill(&"focus") >= 3
	if not chasing: spell_cooldowns.erase(STAMINA_LOCK)

func dodge_attack() -> bool:
	if carries_orb and orb_ready:
		orb_ready = false
	elif dodge_ready:
		dodge_ready = false
	else:
		return false
	action_reported.emit("闪避", &"info")
	return true

var current_strength: int:
	get: return _adjust_attribute(strength, false)
var current_dexterity: int:
	get: return _adjust_attribute(dexterity, false)
var prayer_bound: bool:
	get: return body.upper_back_method == Body.Upper.Back.PRAYER
var movement_locked: bool:
	get: return being_escorted or pleasure.lock_left > 0.0 or balance.checking() or vibration_pause_left > 0.0
var cast_move_factor: float:
	get: return Spell.CHANT_MOVE_FACTOR if casting else 1.0
var tow_source: Node
var being_escorted := false
var restraint_controls := false
var restraint_moving := false
var menu_paused := false
var locked: bool:
	get: return casting != null or movement_locked
var spell_rng := RandomNumberGenerator.new()
const Footprint := preload("res://player/footprint.gd")
const RIM_RADIUS := Footprint.RADIUS
const HAND_EXTENSION := [12.4, 9.6, 6.8, 4.0]
const HAND_HALF_ANGLE := [PI, 3.0 * PI / 4.0, PI / 2.0, PI / 4.0]
const EXTRA_HOP_COST := [0.0, 0.0, 1.0, 2.0]
const BODY_PROPORTIONS := Footprint.PROPORTIONS
const INVENTORY_PROFILES := [&"mouth", &"hand", &"foot"]
const PICKUP_ORDER := [Inventory.Slot.LEFT_HAND, Inventory.Slot.RIGHT_HAND, Inventory.Slot.MOUTH, Inventory.Slot.FEET]
signal foot_item_placed(item: Item)
signal item_to_ground(item: Item, at_side: bool, direction: Vector2)
signal discard_choice_requested(slot: int, stack: Item, direction: Vector2)
const MovementStep := preload("res://player/movement_step.gd")
const HOP_WINDUP := 1.5
const HOP_DISTANCE := 12.0
const HOP_SPEED_FACTOR := 1.2
const HOP_DURATION := 0.12 / HOP_SPEED_FACTOR
const HOP_COST := 3.0
const HOP_SPRINT_COST := 4.5
const SCOOT_DISTANCE := 6.0
const SCOOT_DURATION := 0.075
const SPEED_FACTORS := [1.0, 0.85, 0.35, 0.18, 0.09]
const FOOT_CARRY_WALK_PENALTY := 4
const BRACED_TIME_FACTOR := 0.70

const POSTURE_MOVEMENT := {
	Posture.STANDING: {"move": 1.0, "turn": 1.0, "drain": 0.0},
	Posture.CROUCHING: {"move": 0.50, "turn": 0.85, "drain": 4.0},
	Posture.SITTING: {"move": 0.50, "turn": 0.75, "drain": 4.0},
	Posture.SUPINE: {"move": 0.25, "turn": 0.60, "drain": 8.0},
}
const BASE_STAMINA := 100.0
const REFERENCE_STRENGTH := 5
const CRAWL_STAMINA := 10.0
const ACTION_FRACTION := 0.20
const ACTIVE_FRACTION := 0.35
const RESUME_FRACTION := 0.5
const RECOVERY_PACE := 0.65
const SCOOT_RECOVERY := 0.5
const BASE_REST_RECOVERY := 3.0
const RECOVERY_PER_STRENGTH := 0.1
const SPRINT_MULTIPLIER := 1.5
const SPRINT_EXTRA_DRAIN := 8.0

var magic_proficiency: int:
	get: return build.points.z + (3 if miracle_time > 0 else 0)
	set(value):
		var count := Inventory.pocket_capacity(value)
		for i in range(count, inventory.pockets.size()):
			if inventory.pockets[i]: return
		build.points.z = clampi(value, 0, 10)
		if count != inventory.pockets.size():
			inventory.pockets.resize(count)
			inventory.changed.emit()
@export var speed := 64.0
var strength: int:
	get:
		var penalty := body.shackle_strength_penalty() if body else 0
		return maxi(0, build.points.x + (3 if miracle_time > 0 else 0) + build.skill(&"power") + home_rank - penalty - (Terms.rank("weak") if body and (body.hands_bound or body.hand_capacity<2) else 0))
	set(value):
		build.points.x = clampi(value, 0, 10)
		if is_node_ready():
			_sync_stamina_limit()
var dexterity: int:
	get: return maxi(0,build.points.y + (3 if miracle_time > 0 else 0) + home_rank - (Terms.rank("clumsy") if body and body.leg_pieces else 0))
	set(value): build.points.y = clampi(value, 0, 10)
@export_range(30.0, 720.0, 5.0, "suffix:°/s") var turn_speed_degrees := 330.0
@onready var marker: Footprint = $Marker
@onready var body: Body = $BodyParts
@onready var escape := EscapeActions.new(self, body)
const Techniques := preload("res://player/techniques.gd")
@onready var techniques := Techniques.new(self)
const CORNER_STRENGTH := 2
const SCREW_STRENGTH := 3
var screw_sources: Array[Node2D] = []
var hook_sources: Array[Node2D] = []
var capture_arm: Node2D
var _arm_method := Spell.Method.NONE
var _arm_chance := 0.0
var zipper_hook: Node2D
var corner_sources: Array[Node2D] = []
var brace_times: Dictionary[String, float] = {}
var surface_source: Node2D
var bed: Bed
# Keep the collision exception until the player has cleared the stool on departure.
var seat: Stool
var on_stool := false
var step := MovementStep.new()
const POCKET_COST := 5
const Bells := preload("res://player/bell_ring.gd")
var bells := Bells.new()
var inventory := Inventory.new()
var transfer_destination := -1
var transfer_progress := 0.0
var _transfer_source := -1
var _transfer_outgoing: Item
var _transfer_returning: Item
var windup_elapsed := 0.0
var _hop_chain_started := false
var _travel_reported := false
const HOP_TAP_WINDOW_MS := 300
const PAD_FLICK := 0.30
const MOVE_KEYS := [&"move_west", &"move_east", &"move_north", &"move_south"]
var _last_direction := Vector2.ZERO
var jump_preparation := false:
	set(value):
		jump_preparation = value
		_clear_hop_keys()
		_cancel_windup()
var _first_tap: StringName
var _first_tap_ms := 0
var _held_hop_key: StringName
var _stick_grace_left := 0.0
var _interaction_axis := Vector2.ZERO
var _touch_axis := Vector2.ZERO
var _touch_sprint := false
var _touch_tap: StringName
var _pad_tap: StringName
var _prefer_hop := true
var _free_hop := false
var jump_landing_frame := -1
var _prefer_scoot := false
var reverse_mode := false
var _pending_posture := -1
var k9_prone: bool:
	get: return get_meta(&"k9_prone", false)
	set(value): set_meta(&"k9_prone", value)

func k9_lie_down() -> void:
	if not Body.K9.can_lie_down(self): return
	var at := _posture_center(Posture.SUPINE, marker.global_rotation)
	if at == Vector2.INF:
		action_reported.emit("空间不足，无法趴下", &"blocked")
		return
	_interrupt_movement()
	k9_prone = true
	apply_fitted_posture(Posture.SUPINE, at)

var posture: Posture = Posture.STANDING
var crouch_pickup := {}
var _quick_rise := false
var posture_target := -1:
	set(value):
		posture_target = value
		_quick_rise = false
		if value != Posture.CROUCHING:
			crouch_pickup = {}
var posture_progress := 0.0
var exhausted := false
var _last_stamina_limit := 0.0
var stamina := BASE_STAMINA:
	set(value):
		# Movement discards subpixel energy. A timed posture can still use it on its final tick.
		var next := clampf(value, 0.0, stamina_limit)
		if posture_target < 0 and next < 0.001:
			next = 0.0
		if stamina != next:
			stamina = next
			if stamina == 0.0:
				var newly_exhausted := not exhausted
				exhausted = true
				_cancel_windup()
				if newly_exhausted:
					physical_reaction.emit(PhysicalCue.EXHAUSTED)
				stamina_depleted.emit()
			elif stamina > stamina_limit * RESUME_FRACTION:
				exhausted = false
			stamina_changed.emit()
var door_resistance: Callable
var _gripped_move: Callable
var _grip_trace: Array[Vector3] = []
var _grip_span := 0.0
var _grip_reverse_axis := Vector2.ZERO
var _contact_offset := Vector2.ZERO
var _holding_round_knob := false
var _grip_aim_rotation := 0.0
var _drag_goal: Callable
var _mouse_swivel: Callable
var _pending_swivel := 0.0
var _drag_displacement := Vector2.ZERO
var _drag_needs_origin := false
var pointer_steering := false
var posture_just_changed := false

func _enter_tree() -> void:
	inventory.pockets.resize(Inventory.pocket_capacity(magic_proficiency))
	if build.skills.has(&"firearms"):
		debug_all_spells = false
		build.trim_spells()
	elif debug_all_spells:
		build.loadout.assign(Talents.OPTIONS)
	$BodyParts.toe_rank = build.skill(&"toes")
	if build.skill(&"contortion"): $BodyParts.slip_head_start = _initial_slip
	pleasure.maximum = (Pleasure.MAXIMUM + 20 * build.skill(&"patience")) * (1.0-Terms.factor("sensitive"))
	mana_storage_capacity = Talents.mana_capacity(magic_proficiency)
	mana_refill_limit = mana_limit
	mana = mana_limit

func _ready() -> void:
	var ripple := preload("res://mods/hypnosis/ripple.gd").new()
	add_child(ripple)
	hypnosis.succeeded.connect(ripple.pulse)
	add_child(bells)
	bells.setup(self)
	for slot in MOTOR_SLOTS:
		var channel := AudioStreamPlayer.new()
		channel.bus = preload("res://factory/audio_mix.gd").route(&"Motor")
		channel.volume_db = -9.0 if slot == &"nipples" else -14.0
		add_child(channel)
		motor_channels[slot] = channel
	if body.toe_rank:
		body.set_sensitivity(&"toes", Talents.Skills.TOE_BONUS[body.toe_rank])
	for site: StringName in Talents.SENSITIVE_SITES:
		body.set_sensitivity(site, build.sensitivity.get(site, 0))
	_last_stamina_limit = stamina_limit
	stamina = stamina_limit
	pleasure.changed.connect(_sync_stamina_limit)
	pleasure.climax.connect(_on_climax)
	pleasure.voice_resolved.connect(func():
		if not pleasure.voice_masked: emit_noise(NoiseCue.CLIMAX, global_position))
	inventory.can_access_pocket = can_access_pocket
	inventory.pocket_used.connect(func(): spend_mana(POCKET_COST))
	inventory.changed.connect(_validate_transfer)
	inventory.changed.connect(_sync_relics)
	impacted.connect(_on_hit_or_binding)
	body.binding_equipped.connect(_on_hit_or_binding)
	_sync_relics()
	inventory.feet_occupancy_changed.connect(gait_changed.emit)
	inventory.foot_overflow.connect(item_to_ground.emit.bind(true, Vector2.ZERO))
	inventory.thigh_load_changed.connect(body.set_thigh_load)
	bead_audio.stream = preload("res://player/bead_pop.wav")
	bead_audio.bus = preload("res://factory/audio_mix.gd").route(&"Motor")
	bead_audio.max_polyphony = 4
	bead_audio.volume_db = -7
	add_child(bead_audio)
	bead_interval.one_shot = true
	bead_interval.timeout.connect(_pop_bead)
	add_child(bead_interval)
	body.bead_pulses.connect(_bead_feedback)
	body.equipment_changed.connect(_equipment_changed)
	if Terms.rank("k9_mode"): add_child(preload("res://mods/k9/ending.gd").new())
	body.binding_notice.connect(_collar_notice)
	_equipment_changed()

func _has_restraint_expression() -> bool:
	if body.miracle_rank: return false
	return body.restraint_count > 0 or not body.active_gear.is_empty() or body.wearing_heels

# -1 uses the unbound illustration, 0 uses the bound base, and 1–5 use its face plates.
func portrait_expression_tier() -> int:
	# Rings and eggs use the same face plates without raising the restraint floor.
	if body.miracle_rank or (not _has_restraint_expression() and not MOTOR_SLOTS.any(body.is_worn)):
		return -1
	return _worn_expression_tier()

func _worn_expression_tier() -> int:
	if pleasure.lock_left > 0.0:
		return 5
	var by_pleasure := floori(5.0 * pleasure.value / pleasure.maximum)
	var by_count := floori(body.restraint_count / 3.0)
	return clampi(maxi(by_pleasure, by_count), 0, 4)

func voice_tier() -> int:
	if not _has_restraint_expression():
		return pleasure.voice_tier()
	return clampi(_worn_expression_tier() - 1, Pleasure.ExpressionStage.COOL, Pleasure.ExpressionStage.BREATHLESS)

# Exhaustion is latched at zero. The stage follows the current cap, including
# afterglow and equipment changes, without a second state to save or restore.
func recovery_threshold(required: Recovery, limit := stamina_limit) -> float:
	match required:
		Recovery.CRAWL: return CRAWL_STAMINA
		Recovery.ACTION: return maxf(CRAWL_STAMINA, limit * ACTION_FRACTION)
		Recovery.ACTIVE: return limit * ACTIVE_FRACTION
		Recovery.FULL: return limit * RESUME_FRACTION
	return 0.0

func recovery_stage() -> Recovery:
	if not exhausted: return Recovery.FULL
	if stamina < CRAWL_STAMINA: return Recovery.REST
	var limit := stamina_limit
	if stamina < recovery_threshold(Recovery.ACTION, limit): return Recovery.CRAWL
	if stamina < recovery_threshold(Recovery.ACTIVE, limit): return Recovery.ACTION
	return Recovery.ACTIVE

func recovery_block(required: Recovery) -> String:
	if recovery_stage() >= required: return ""
	if required == Recovery.FULL: return "体力需超过一半"
	return tr("体力需恢复至 %s 点") % String.num(ceilf(recovery_threshold(required) * 10.0) / 10.0, 1).trim_suffix(".0")

func stamina_label() -> String:
	var shown := stamina_limit if is_equal_approx(stamina, stamina_limit) else floorf(stamina)
	return "%s / %s" % [String.num(shown, 1).trim_suffix(".0"), String.num(stamina_limit, 1).trim_suffix(".0")]

func _sync_stamina_limit() -> void:
	var limit := stamina_limit
	if is_equal_approx(limit, _last_stamina_limit):
		return
	_last_stamina_limit = limit
	if stamina > limit:
		stamina = limit
	else:
		if exhausted and stamina > limit * RESUME_FRACTION:
			exhausted = false
		stamina_changed.emit()

func tool_time_factor(tool: Item) -> float:
	return tool.use_time_factor

func action_time_factor(force := -1) -> float:
	return attribute_time_factor(current_strength if force < 0 else clampi(force, 0, 10))

func _attribute_speed(attribute: int) -> float:
	return 1.0 + 0.04 * (attribute - REFERENCE_STRENGTH)

func attribute_time_factor(attribute: int) -> float:
	return body.action_time_factor / _attribute_speed(attribute)

var travel_factor: float:
	get: return 0.75 if not body.miracle_rank and body.wearing_stocks else 1.0

var move_cost_factor: float:
	get: return 1.25 if not body.miracle_rank and body.wearing_stocks else 1.0

func hop_distance() -> float:
	return travel_factor * HOP_DISTANCE * (1.0 + 0.06 * (current_strength - REFERENCE_STRENGTH)) * (0.5 if body.wearing_heels else 1.0)

func _initial_slip() -> float:
	return current_dexterity * Talents.Skills.SLIP_PER_DEX[build.skill(&"contortion")]

func _equipment_changed() -> void:
	hypnosis.sync_visor(body.binding_at(&"eyes"))
	Body.K9.sync_posture(self)
	# Equipment changes are announced after replacement, so a displaced garter
	# can release its contents even if the new binding provides the same slots.
	if body.wears_garter():
		if not inventory.garter: inventory.garter = preload("res://items/catalog.gd").make(&"garter")
		inventory.garter.tier = body.binding_at(&"thigh_root").level
	var lost_garter := inventory.garter != null and not body.wears_garter()
	if lost_garter:
		var removed := inventory.garter
		inventory.garter = null
		item_to_ground.emit(removed, true, Vector2.ZERO)
	if inventory.thigh_count():
		if lost_garter or not Body.THIGH_SITES.any(body.is_worn):
			for item in inventory.empty_thighs(): item_to_ground.emit(item, true, Vector2.ZERO)
		else:
			body.set_thigh_load(inventory.thigh_count())
	_sync_stamina_limit()
	var motors_changed := false
	for slot in MOTOR_SLOTS:
		var item := body.effective_binding_at(slot)
		var motor := item.motor if item else null
		if motor == _active_motors.get(slot): continue
		motor_channels[slot].stop()
		motors_changed = true
		if motor:
			_active_motors[slot] = motor
			motor.special_only = build.skill(&"luck") >= 1
			motor.set_overdrive(overdrive_left > 0.0)
		else: _active_motors.erase(slot)
	if motors_changed:
		_sync_empathy_device(0.0, true)
	if casting == BOLT and body.blindfold_level > 0:
		_cast_target = null
	pleasure.gain_factor = body.pleasure_factor
	var hands := body.hand_capacity
	var feet := body.can_hold_with_toes
	var mouth := body.effective_gag() == null
	var slot := inventory.handle_slot
	if (_holding_round_knob and not _can_hold_knob(slot)) or (slot == Inventory.Slot.MOUTH and not mouth) or (slot == Inventory.Slot.FEET and not feet) or (Inventory.is_hand(slot) and (hands == 0 or not in_operation_area(slot, grip_contact(), false))):
		grip_invalidated.emit()
	var foot_mode := Inventory.FootMode.FREE
	if not body.foot_slot_available:
		foot_mode = Inventory.FootMode.DISABLED
	elif not feet:
		foot_mode = Inventory.FootMode.TOES_BOUND if body.is_worn(&"toes") else Inventory.FootMode.SOLE_BOUND
	for dropped in inventory.set_limits(hands, foot_mode, mouth):
		item_to_ground.emit(dropped, false, Vector2.ZERO)
	inventory.apply_posture(_held_heights())
	marker.queue_redraw()
	gait_changed.emit()

func cast_method(spell: Spell) -> Spell.Method:
	return Spell.Method.FREE if sage_ready or miracle_time > 0 else spell.best_method(body)

func cast_pleasure_fraction() -> float:
	var fraction := pleasure.value / pleasure.maximum
	return 1.0 - fraction if build.skill(&"ecstasy") else fraction

func cast_chance(spell: Spell, method: Spell.Method) -> float:
	if sage_ready: return 1.0
	if method == Spell.Method.NONE:
		return 0.0
	# Transformation bypasses equipment requirements, keeping the usual pleasure and talent modifiers.
	var fraction := cast_pleasure_fraction()
	var chance := 1.0 - Spell.pleasure_penalty(fraction) if miracle_time > 0 and method == Spell.Method.FREE else spell.success_chance(method, body, fraction)
	chance = minf(1.0, chance + (0.30 if build.points.z >= 10 else 0.0))
	return 1.0 if chance > 0.75 and build.skill(&"luck") >= 2 else chance

func spell_cost(spell: Spell) -> float:
	var base := build.spell_cost(spell)
	if body.collar_charm == Charm.COST: base = roundi(base * 1.1)
	return ceili(base * 0.5) if body.miracle_rank >= 2 else base

func cast_seconds(spell: Spell) -> float:
	if spell.instant:
		return 0.0
	var proficiency_rate := 1.0 + 0.05 * (clampi(magic_proficiency, 0, 10) - 5)
	# Chanting shares the strength modifier with physical actions, but bypasses blindfold delay.
	var base := spell.base_cast_seconds if spell.base_cast_seconds > 0.0 else maxf(0.1, spell.mana_cost * 0.1)
	var seconds := base / _attribute_speed(current_strength)
	return (1.0 + Terms.factor("chant")) * seconds / proficiency_rate * (0.8 if build.points.z >= 10 else 1.0)

func cast_windup_seconds(spell: Spell) -> float:
	return 0.0 if body.miracle_rank >= 2 or (spell == BOLT and build.points.z >= 5) else cast_seconds(spell)

func casting_scene_unlock() -> bool:
	return casting != null and casting.effect == Spell.Effect.UNLOCK and _cast_slot == &""

func casting_location() -> Vector2:
	return _cast_location if casting else Vector2.INF

func casting_fixture() -> Node2D:
	return _cast_target as Node2D if casting_scene_unlock() and is_instance_valid(_cast_target) else null

enum LockBlock { MISSING = -1, FINGERS = -2, CONTACT = -3, BLINDFOLD = -4, SIGHT = -5, SUGGESTION = -6 }

func can_touch_lock() -> bool:
	return body.miracle_rank > 0 or (body.hand_capacity > 0 and not Body.K9.no_hands(body)
		and not body.is_worn(&"fingers") and not body.covered_for_tools(&"fingers"))

func unlock_reason(cost: int) -> String:
	match cost:
		LockBlock.SUGGESTION: return "暗示生效中"
		LockBlock.MISSING: return "没有可开的锁"
		LockBlock.FINGERS: return "手指受限"
		LockBlock.CONTACT: return "手够不到锁"
		LockBlock.BLINDFOLD: return "戴着眼罩，无法隔空开锁"
		LockBlock.SIGHT: return "看不见锁"
	return tr("需要 %d 魔力") % cost if mana < cost else ""

# The preview and the cast use the same price. A negative result identifies a blocked route.
func unlock_cost(spell: Spell, point: StringName = &"", target: Variant = null, continuing := false) -> int:
	var worn := point != &""
	if worn:
		var item := body.effective_binding_at(point)
		if hypnosis.blocked(item, point): return LockBlock.SUGGESTION
		if not item or (target != null and target != item) or body.covered_for_tools(point) or not item.locked_at(point):
			return LockBlock.MISSING
	elif not is_instance_valid(target) or not target is Node2D or target.is_queued_for_deletion():
		return LockBlock.MISSING
	# Never turn an already paid contact cast into a free ranged cast, or vice versa.
	if not continuing or not _cast_remote_unlock or spell != Talents.REMOTE:
		var fingers := can_touch_lock()
		if fingers and (escape.hand_reaches(point) if worn else scene_lock_in_reach.is_valid() and scene_lock_in_reach.call(target)):
			return spell_cost(spell)
		if spell != Talents.REMOTE or continuing:
			return LockBlock.CONTACT if fingers else LockBlock.FINGERS
	if body.blindfold_level > 0:
		return LockBlock.BLINDFOLD
	var metres := 0.0
	if not worn:
		if not scene_lock_metres.is_valid(): return LockBlock.MISSING
		metres = scene_lock_metres.call(target)
		if metres < 0: return LockBlock.SIGHT
	if continuing: return _paid_mana
	# A rotated handle can land a few float units past an exact metre.
	var cost := spell_cost(spell) * (spell.remote_factor + metres * spell.remote_per_metre)
	return ceili(snappedf(cost, 0.0001))

func _valid_cast_lock(spell: Spell, point: StringName, target: Variant, continuing := false) -> bool:
	return is_instance_valid(target) and unlock_cost(spell,point,target,continuing) >= 0

func skill_cooldown(seconds: float) -> float:
	return seconds * (1.0 - 0.1 * build.skill(&"lucid"))

func _sync_relics() -> void:
	carries_orb = inventory.carries_relic(Item.Relic.ORB)
	if not carries_orb:
		orb_clock = 0.0
		orb_ready = false
	var dagger := inventory.carries_relic(Item.Relic.DAGGER)
	if dagger != carries_dagger:
		carries_dagger = dagger
		cooldown_revision += 1

func _spell_cooldown(key: String, seconds: float, next_cast := false) -> float:
	var doubled := sage_ready if next_cast else sage_cooldowns.has(key)
	return skill_cooldown(seconds) * (1.0 + Terms.factor("cooldown")) * (2.0 if doubled else 1.0)

func spell_duration(spell: Spell, preview := false) -> float:
	var seconds := DAGGER_COOLDOWN if spell == Talents.BLINK and carries_dagger else spell.cooldown
	# A new charge must not change an active effect, its timer or the cooldown ring.
	var next_cast := preview and _active_spell_block(spell).is_empty() and _own_cooldown(spell) <= 0.0
	return _spell_cooldown(spell.id, seconds, next_cast)

# Keep the full timer running behind the shorter dagger window.
func delay_active_spells(seconds: float) -> void:
	if invisible_cooldown > 0: invisible_cooldown += seconds
	for key: String in spell_cooldowns:
		if key == Talents.BLINK.id and _blink_recovery() <= 0: continue
		if Talents.find(key) or key.begins_with(SHARED) or (key == BLINK_LOCK and carries_dagger):
			spell_cooldowns[key] += seconds
	cooldown_revision += 1

func _blink_recovery() -> float:
	var base: float = spell_cooldowns.get(Talents.BLINK.id, 0.0)
	return maxf(0.0, base - (_spell_cooldown(Talents.BLINK.id, Talents.BLINK.cooldown) - spell_duration(Talents.BLINK)))

func _on_hit_or_binding(_binding = null) -> void:
	hypnosis.stop_approach()
	if focus_active and not build.skill(&"focus"):
		spell_cooldowns[STAMINA_LOCK] = HIT_LOCK_SECONDS
	if not carries_dagger or Talents.BLINK not in build.loadout or _blink_recovery() > 0.0: return
	spell_cooldowns[BLINK_LOCK] = HIT_LOCK_SECONDS
	cooldown_revision += 1

func cooldown_left(spell: Spell) -> float:
	return maxf(_own_cooldown(spell),spell_cooldowns.get(SHARED+spell.id,0.0) if Terms.rank("shared") else 0.0)

func _own_cooldown(spell: Spell) -> float:
	if spell == Talents.BLINK: return maxf(_blink_recovery(), spell_cooldowns.get(BLINK_LOCK, 0.0))
	if spell == Talents.INVISIBLE: return invisible_cooldown
	return spell_cooldowns.get(spell.id, 0.0)

func _start_cooldown(key: String, seconds: float, elapsed := 0.0) -> void:
	var left := (skill_cooldown(seconds) if key == CONTROL_KEY else _spell_cooldown(key, seconds)) - elapsed
	if left > 0.0:
		spell_cooldowns[key] = left
	else:
		spell_cooldowns.erase(key)
		sage_cooldowns.erase(key)
	cooldown_revision += 1

func control_left() -> float:
	return spell_cooldowns.get(CONTROL_KEY, 0.0)

func start_control_cooldown() -> void:
	_start_cooldown(CONTROL_KEY, CONTROL_COOLDOWN)

func _advance_cooldowns(delta: float) -> void:
	if carries_orb:
		orb_clock += delta
		if orb_clock >= 12.0:
			orb_clock = fmod(orb_clock, 12.0)
			orb_ready = true
	if spell_cooldowns.is_empty(): return
	var waiting_for_dagger := carries_dagger and _blink_recovery() > 0.0
	# Erase only after iteration, without copying all keys each tick.
	for key: String in spell_cooldowns:
		var left: float = spell_cooldowns[key] - delta
		if left <= 0.000001:
			_expired_cooldowns.append(key)
		else:
			spell_cooldowns[key] = left
	if not _expired_cooldowns.is_empty():
		for key in _expired_cooldowns:
			spell_cooldowns.erase(key)
			sage_cooldowns.erase(key)
		cooldown_revision += _expired_cooldowns.size()
		_expired_cooldowns.clear()
	if waiting_for_dagger and _blink_recovery() == 0.0: cooldown_revision += 1

func reveal_on_damage(amount: float) -> void:
	if amount > 0.0 and invisible_left > 0.0:
		_end_invisibility()

func _end_invisibility() -> void:
	# Only natural expiry can carry unused time into the cooldown.
	invisible_cooldown = maxf(0.0, spell_duration(Talents.INVISIBLE) + minf(invisible_left, 0.0))
	if invisible_cooldown == 0.0: sage_cooldowns.erase(Talents.INVISIBLE.id)
	invisible_left = 0.0
	cooldown_revision += 1
	visibility_spell_changed.emit(false)

func _active_spell_block(spell: Spell) -> String:
	if spell == Talents.INVISIBLE and invisible_left > 0.0: return "正在隐身"
	if spell == Talents.CALM and pleasure.calm_left > 0.0: return "净心咒生效中"
	return ""

func recast_block(spell: Spell) -> String:
	var active := _active_spell_block(spell)
	if not active.is_empty(): return active
	if cooldown_left(spell) > 0.0: return tr("%s冷却中") % tr(spell.resource_name)
	if spell == Talents.BLADE and blade_full():
		return tr("魔力刃还可切割 %d 次") % magic_knife.remaining_uses if direct_blade() else "已有两把魔力小刀"
	return ""

func bolt_press_window() -> bool:
	var left := cooldown_left(BOLT)
	return left > 0.0 and left <= Techniques.PRESS_WINDOW

func bolt_damage(charge: float) -> int:
	var base: int = BOLT.damage + Talents.Skills.BOLT_BONUS[build.skill(&"bolt_mastery")]
	return roundi(lerpf(base, base * BOLT.charge_multiplier, charge))

func press_bolt(source: StringName, target: Node2D = null) -> void:
	# A second device must not steal the release of a held shot.
	if bolt_pending and not _pending_bolt.has("release_axis"): return
	if casting != BOLT:
		var hotkey := source in [&"cast_bolt", &"bolt_digit"]
		var steering := hotkey and not movement_keys().is_zero_approx()
		var tracking := hotkey and not steering and scene_bolt_selection.is_valid() and scene_bolt_selection.call() != null
		_bolt_tap_left = maxf(BOLT_TAP_SECONDS, cast_windup_seconds(BOLT)) if tracking else 0.0
		_bolt_drag_origin = _bolt_mouse if target or steering or tracking else Vector2.INF
	if (bolt_press_window() and not busy_for_spell() and not restraint_controls
			and mana >= spell_cost(BOLT) and cast_method(BOLT) != Spell.Method.NONE):
		_pending_bolt = {"source": source, "target": target}
		return
	cast_spell(BOLT, &"", target, source)

func clear_bolt_press() -> void:
	_pending_bolt.clear()

func _advance_bolt_press(with_controls: bool) -> void:
	if not with_controls or restraint_controls or busy_for_spell() or transfer_destination >= 0:
		clear_bolt_press()
		return
	if cooldown_left(BOLT) > 0.0:
		return
	var source: StringName = _pending_bolt.source
	var target: Node2D = _pending_bolt.target if is_instance_valid(_pending_bolt.target) else null
	var release_axis: Vector2 = _pending_bolt.get("release_axis", Vector2.INF)
	clear_bolt_press()
	# Only the actual cast pays mana and starts charging. A released press is a tap.
	cast_spell(BOLT, &"", target, source)
	if release_axis.is_finite() and casting == BOLT:
		_release_bolt(release_axis)

func cast_spell(spell: Spell, point: StringName = &"", fixture: Node2D = null, held_by: StringName = &"", location := Vector2.INF) -> Spell.Result:
	if spell == UNLOCK:
		spell = unlock_spell()
	if spell == Talents.DECOY and build.skill(&"projection") >= 2 and location != Vector2.INF and (not decoy_allowed.is_valid() or not decoy_allowed.call(location)):
		report_action("无法在这里放置替身", &"blocked", spell)
		return Spell.Result.NO_TARGET
	if spell == Talents.BLINK and (not blink_allowed.is_valid() or not blink_allowed.call(location)):
		report_action("闪现 · 无法落脚", &"blocked", spell, "无法落脚")
		return Spell.Result.NO_TARGET
	if spell == Talents.BURST and not location.is_finite():
		report_action(tr("%s · 先选择目标位置") % tr(spell.resource_name), &"blocked", spell, "先选择目标位置")
		return Spell.Result.NO_TARGET
	var missing := spell.slot_cost > 0 and spell not in build.loadout
	if missing or busy_for_spell():
		var reason := "未装备该法术" if missing else recovery_block(Recovery.ACTIVE)
		if reason.is_empty(): reason = "动作进行中"
		report_action("%s · %s" % [tr(spell.resource_name), tr(reason)], &"blocked", spell, reason)
		return Spell.Result.INTERRUPTED
	var blocked := recast_block(spell)
	if not blocked.is_empty():
		report_action(blocked, &"blocked", spell)
		return Spell.Result.INTERRUPTED
	var method := cast_method(spell)
	var target: Object = fixture if fixture else body.binding_at(point)
	var result := Spell.Result.STARTED
	var unlocking := spell.effect == Spell.Effect.UNLOCK
	var price: float = unlock_cost(spell, point, target) if unlocking else spell_cost(spell)
	if price < 0:
		var reason := unlock_reason(price)
		report_action("%s · %s" % [tr(spell.resource_name),tr(reason)], &"blocked", spell, reason)
		return Spell.Result.NO_TARGET
	elif method == Spell.Method.NONE:
		result = Spell.Result.NO_METHOD
	elif mana < price:
		result = Spell.Result.NO_MANA
	else:
		clear_bolt_press()
		if method in [Spell.Method.HANDS, Spell.Method.BOTH]: bells.release()
		voluntary_action.emit()
		_cast_remote_unlock = unlocking and price > spell_cost(spell)
		_paid_mana = price
		spend_mana(_paid_mana)
		cancel_transfer()
		casting = spell
		_cast_location = location
		_cast_slot = point
		_cast_target = null if spell == BOLT and body.blindfold_level > 0 else target
		if spell == BOLT:
			bolt_front = Vector2.UP.rotated(marker.global_rotation)
			bolt_aim = Vector2.ZERO
			_bolt_source = held_by
			bolt_charge = 0.0
			marker.queue_redraw()
		cast_progress = 0.0
	spell_cast.emit(spell, result, method)
	if result == Spell.Result.STARTED and spell.instant:
		_advance_cast(0.0)
	if result == Spell.Result.STARTED and spell == BOLT and cast_windup_seconds(BOLT) == 0 and held_by == &"" and casting == BOLT:
		_advance_cast(0.0)
	return result

func _finish_cast(result: Spell.Result, method: Spell.Method, manual_cancel := false) -> void:
	_cast_remote_unlock = false
	_arm_method=Spell.Method.NONE
	var spell := casting
	var used_sage := sage_ready
	var point := _cast_slot
	var target := _cast_target
	casting = null
	_cast_target = null
	_cast_slot = &""
	cast_progress = 0.0
	if spell == BOLT:
		if result == Spell.Result.SUCCESS:
			var direction := Vector2.UP.rotated(marker.global_rotation) if bolt_aim.is_zero_approx() else bolt_aim
			var level := body.blindfold_level
			if level > 0:
				target = null
				if spell_rng.randf() < level * spell.blind_deviation:
					direction = direction.rotated(deg_to_rad(spell_rng.randf_range(-30.0, 30.0)))
			bolt_fired.emit(direction, target if is_instance_valid(target) else null, bolt_charge, bolt_damage(bolt_charge))
		_bolt_source = &""
		_bolt_touch_axis = Vector2.ZERO
		bolt_aim = Vector2.ZERO
		bolt_front = Vector2.ZERO
		bolt_charge = 0.0
		marker.queue_redraw()
	if result == Spell.Result.INTERRUPTED and manual_cancel:
		# The paid price includes range and skill modifiers, even after a reload.
		var refunded := minf(_paid_mana * 0.5, mana_limit - mana)
		mana += refunded
		var stone := inventory.carried_relic(Item.Relic.STONE)
		if stone and _paid_mana > 0:
			stone.stored_mana = minf(STONE_CAPACITY, stone.stored_mana + (_paid_mana - refunded) * 0.5)
	if result == Spell.Result.SUCCESS:
		match spell.effect:
			Spell.Effect.MUSCLE: muscle_uses = spell.uses
			Spell.Effect.CALM:
				pleasure.calm(spell.duration, spell.retain)
				hypnosis.value -= magic_proficiency * spell.cleanse_per_point
				clear_pleasure_interrupts()
			Spell.Effect.DECOY:
				var at := _cast_location if build.skill(&"projection") >= 2 else Vector2.INF
				if at != Vector2.INF and (not decoy_allowed.is_valid() or not decoy_allowed.call(at)):
					mana = minf(mana_limit,mana + _paid_mana)
					result = Spell.Result.NO_TARGET
				else:
					decoy_cast.emit(at)
			Spell.Effect.INVISIBLE:
				invisible_left = spell.duration
				visibility_spell_changed.emit(true)
			Spell.Effect.DAZZLE: dazzle_cast.emit()
			Spell.Effect.BURST: burst_at.emit(_cast_location)
			Spell.Effect.BLADE: conjure_knife()
			Spell.Effect.BLINK:
				if not blink_to.is_valid() or not blink_to.call(_cast_location):
					mana = minf(mana_limit, mana + _paid_mana)
					result = Spell.Result.NO_TARGET
			Spell.Effect.TELEPORT:
				if not teleport_randomly.is_valid() or not teleport_randomly.call():
					mana = minf(mana_limit, mana + (_paid_mana if _paid_mana else spell.mana_cost))
					result = Spell.Result.NO_TARGET
	if result == Spell.Result.SUCCESS and spell.effect == Spell.Effect.UNLOCK:
		var unlocked: bool = target.unlock() if point == &"" else body.unlock(point)
		if not unlocked:
			result = Spell.Result.NO_TARGET
	# A target can disappear during the chant. Only a resolved spell spends the charge.
	if result == Spell.Result.SUCCESS:
		var stone := inventory.carried_relic(Item.Relic.STONE)
		if stone and _paid_mana > 0 and stone.stored_mana > 0.0:
			# A refund never goes through recovery bonuses or the overflow reserve.
			var returned := stone.stored_mana
			stone.stored_mana = 0.0
			mana += returned
		if used_sage:
			sage_cooldowns[spell.id] = true
			sage_ready = false
		else:
			sage_cooldowns.erase(spell.id)
		if Terms.rank("shared"):
			for other in Talents.BASICS+build.loadout:
				if other!=spell: spell_cooldowns[SHARED+other.id]=2.0*Terms.rank("shared")
			cooldown_revision+=1
		if Terms.rank("recharge"):
			for motor: Body.Binding.Motor in _active_motors.values():
				if motor.running and motor.charge<motor.capacity:
					motor.charge=minf(motor.capacity,motor.charge+_paid_mana*Terms.factor("recharge"))
					break
		if Terms.rank("feedback"): pleasure.gain(_paid_mana*Terms.factor("feedback"))
		if spell.cooldown_after.is_empty():
			_start_cooldown(spell.id, spell.cooldown)
	spell_cast.emit(spell, result, method)

func release_bolt(source: StringName) -> void:
	if _pending_bolt.get("source") == source and not _pending_bolt.has("release_axis"):
		_pending_bolt.release_axis = _bolt_input(source)
	if casting == BOLT and _bolt_source == source:
		_release_bolt(_bolt_input(source))

func _release_bolt(axis: Vector2) -> void:
	# Sample the release even when it arrives between physics ticks.
	_aim_bolt(axis)
	_bolt_source = &""
	if cast_windup_seconds(BOLT) == 0:
		_advance_cast(0.0)

func cancel_cast(manual := false) -> void:
	if casting: disrupted.emit(Disruption.CANCEL if manual else Disruption.ACTION)
	_clear_cast(manual)

func _clear_cast(manual: bool) -> void:
	clear_bolt_press()
	if casting:
		_finish_cast(Spell.Result.INTERRUPTED, Spell.Method.NONE, manual)

func preserve_arm_cast() -> void:
	# Equipment applied mid-chant only restricts the next cast.
	if casting and _arm_method==Spell.Method.NONE:
		_arm_method=cast_method(casting)
		_arm_chance=cast_chance(casting,_arm_method)

func aim_touch_bolt(axis: Vector2) -> void:
	# A released shot can still be chanting. Keep its last direction until it fires.
	if casting == BOLT and _bolt_source != &"bolt_button": return
	_bolt_touch_axis = axis
	if casting == BOLT and not axis.is_zero_approx():
		_aim_bolt(axis)

func cancel_touch_bolt() -> void:
	if _pending_bolt.get("source") == &"bolt_button":
		clear_bolt_press()
	if casting == BOLT and _bolt_source == &"bolt_button":
		cancel_cast()

func _bolt_input(source: StringName) -> Vector2:
	if not _bolt_touch_axis.is_zero_approx(): return _bolt_touch_axis
	var mouse := _bolt_pointer_axis(source)
	if not mouse.is_zero_approx(): return mouse
	var keys := movement_keys()
	return movement_stick(true) if keys.is_zero_approx() else keys

func _bolt_pointer_axis(source: StringName) -> Vector2:
	if source not in [&"cast_bolt", &"bolt_digit", &"bolt_pointer", &"bolt_button"] or not _bolt_mouse.is_finite() or not scene_aim_point.is_valid():
		return Vector2.ZERO
	# Ignore jitter until a deliberate drag takes over from keys or a clicked target.
	if _bolt_mouse.distance_to(_bolt_drag_origin) < BOLT_POINTER_SLOP:
		return Vector2.ZERO
	var world: Vector2 = scene_aim_point.call(_bolt_mouse)
	if not world.is_finite() or _bolt_mouse.distance_to(marker.get_global_transform_with_canvas().origin) < BOLT_POINTER_SLOP:
		return Vector2.ZERO
	_bolt_drag_origin = Vector2.INF
	return world - marker.global_position

func _aim_bolt(input: Vector2) -> void:
	if capture_arm or steering_decoy or restraint_controls or input.is_zero_approx(): return
	if build.skill(&"bolt_mastery") >= 3:
		bolt_aim = input.normalized()
		return
	if bolt_front.is_zero_approx(): bolt_front = Vector2.UP.rotated(marker.global_rotation)
	var angle := bolt_front.angle_to(input)
	# Straight back has no preferred side. Keep the previous aim on that boundary.
	if is_equal_approx(absf(angle),PI):
		if bolt_aim.is_zero_approx(): bolt_aim = bolt_front
		return
	bolt_aim = bolt_front.rotated(clampf(angle,-PI/2,PI/2))

func _advance_cast(delta: float) -> void:
	var method := cast_method(casting) if _arm_method==Spell.Method.NONE else _arm_method
	if method == Spell.Method.NONE or (casting.effect == Spell.Effect.UNLOCK and not _valid_cast_lock(casting, _cast_slot, _cast_target, true)):
		cancel_cast()
		return
	var seconds := cast_windup_seconds(casting)
	var quick_left := (1.0 - cast_progress) * seconds
	if seconds == 0.0:
		cast_progress = 1.0
		quick_left = 0.0
	else:
		cast_progress = minf(1.0, cast_progress + delta / seconds)
	if casting == BOLT:
		# A stationary cursor may take over a selected target only after a hotkey hold.
		if _bolt_tap_left > 0.0:
			_bolt_tap_left -= delta
			if _bolt_tap_left <= 0.0 and bolt_aim.is_zero_approx():
				_bolt_drag_origin = Vector2.INF
		if _bolt_source != &"" or bolt_aim.is_zero_approx():
			_aim_bolt(_bolt_input(_bolt_source))
		marker.queue_redraw()
	if not is_equal_approx(cast_progress, 1.0):
		return
	if casting == BOLT and _bolt_source != &"":
		bolt_charge = minf(1.0, bolt_charge + maxf(0.0, delta - quick_left) / (cast_seconds(BOLT) * BOLT.charge_casts))
		return
	var chance := cast_chance(casting, method) if _arm_method==Spell.Method.NONE else _arm_chance
	var success := chance >= 1.0 or (chance > 0.0 and spell_rng.randf() < chance)
	_finish_cast(Spell.Result.SUCCESS if success else Spell.Result.FAILED, method)

func _can_transfer_from(source: int) -> bool:
	return (inventory.slot_enabled(source) and source != inventory.handle_slot and inventory.item_at(source) != null
			and not locked and posture_target < 0 and not (bed and bed.transferring) and recovery_stage() >= Recovery.ACTION)

func can_start_transfer(source: int) -> bool:
	return transfer_destination < 0 and _can_transfer_from(source)

# Negative excludes a destination, zero moves immediately, positive uses the impairment timer.
func _destination_grade(source: int, destination: int) -> int:
	if not inventory.can_swap_held(source, destination):
		return -1
	var involves_feet := source == Inventory.Slot.FEET or destination == Inventory.Slot.FEET
	if involves_feet:
		if Inventory.is_hand(source) or Inventory.is_hand(destination):
			if not escape.foot_in_reach(&"toes"): return -1
		elif posture != Posture.SITTING:
			return -1
	if body.arm_impairment < 2 and not body.hands_bound:
		return 0
	if involves_feet and (Inventory.is_hand(source) or Inventory.is_hand(destination)) and inventory.has_empty_slot():
		return maxi(body.arm_grade, body.leg_grade())
	return -1

func _thigh_hand_block(hand: int) -> String:
	if recovery_stage() < Recovery.ACTION: return recovery_block(Recovery.ACTION)
	if not Inventory.is_hand(hand): return "请用手部栏存取"
	if body.arm_grade > 1: return "双手受限"
	if not inventory.slot_enabled(hand): return "这只手受限"
	if hand == inventory.handle_slot: return "先松开把手"
	if locked or restraint_controls or posture_target >= 0 or transfer_destination >= 0 or (bed and bed.transferring):
		return "暂时无法存取"
	return ""

func can_equip_garter() -> bool:
	var hand := inventory.selected
	var item := inventory.item_at(hand)
	return (item != null and item.is_garter and _thigh_hand_block(hand).is_empty()
		and body.can_wear_garter())

func equip_garter() -> bool:
	if not can_equip_garter(): return false
	var hand := inventory.selected
	inventory.garter = inventory.item_at(hand)
	if not body.wear_garter():
		inventory.garter = null
		return false
	inventory.remove_at(hand)
	voluntary_action.emit()
	action_resolved.emit(true)
	return true

func thigh_move_block(source: int, destination: int) -> String:
	var storing := Inventory.is_thigh(destination)
	if not storing and not Inventory.is_thigh(source): return "无法存取"
	var reason := _thigh_hand_block(source if storing else destination)
	if not reason.is_empty(): return reason
	var site := body.thigh_storage_site()
	if not site: return "收纳格不可用"
	if not escape.hand_reaches(site): return "手够不到收纳格"
	var item := inventory.drag_item(source)
	if not item: return "没有可移动的道具"
	var other := inventory.drag_item(destination)
	if other and not Inventory.can_stack(other, item):
		if Inventory.same_stack_type(other, item): return "超出堆叠上限"
		return "收纳格已占用" if storing else "手里已有道具"
	return ""

func can_move_thigh(source: int, destination: int) -> bool:
	return thigh_move_block(source, destination).is_empty()

func move_thigh(source: int, destination: int) -> bool:
	if not can_move_thigh(source, destination): return false
	var storing := Inventory.is_thigh(destination)
	var hand := source if storing else destination
	var item := inventory.drag_item(source)
	var label := item.inventory_label()
	inventory.move_thigh_item(hand, destination if storing else source, storing, held_height(hand))
	var where := "大腿根" if storing else inventory.slot_label(hand)
	report_action(tr("%s已放入大腿根收纳格" if storing else "从大腿根收纳格取出了%s") % label, &"info", item, label + " → " + tr(where))
	return true

func take_from_thigh(slot: int) -> bool:
	if not Inventory.is_thigh(slot): return false
	if Inventory.is_hand(inventory.selected) and move_thigh(slot,inventory.selected): return true
	return move_thigh(slot,Inventory.Slot.LEFT_HAND) or move_thigh(slot,Inventory.Slot.RIGHT_HAND)

func can_access_pocket(reserved_mana := 0) -> bool:
	return mana >= POCKET_COST + reserved_mana and not locked and posture_target < 0 and transfer_destination < 0 and recovery_stage() >= Recovery.ACTION

func can_move_pocket(source: int, destination: int, allow_swap := true) -> bool:
	return can_access_pocket() and inventory.can_move_pocket_item(source,destination,allow_swap)

func report_action(message: String, cue: StringName, subject: RefCounted, brief := "") -> void:
	var previous := action_subject
	var previous_brief := action_brief
	action_subject = subject
	action_brief = brief
	action_reported.emit(message, cue)
	action_subject = previous
	action_brief = previous_brief

func move_pocket(source: int, destination: int) -> bool:
	if not can_move_pocket(source, destination):
		return false
	var held := mini(source,destination)
	var item := inventory.drag_item(source)
	var label := item.inventory_label()
	var other := inventory.drag_item(destination)
	var exchange := other != null and not Inventory.can_stack(other,item)
	inventory.move_pocket_item(source, destination, held_height(held))
	# Auto-stacking emits pocket_used too. Only explicit transfers reach this point.
	var echo := Terms.rank("pocket_echo")
	if echo:
		if spell_cooldowns.has("pocket_echo"):
			emit_noise(NoiseCue.POCKET_LARGE if echo==2 else NoiseCue.POCKET,global_position)
		spell_cooldowns["pocket_echo"] = 10.0
	if exchange:
		var taken := inventory.drag_item(held)
		var stored := inventory.drag_item(maxi(source,destination))
		var summary := "%s ↔ %s" % [taken.inventory_label(),stored.inventory_label()]
		report_action(tr("取出%s，存入%s") % [taken.inventory_label(),stored.inventory_label()], &"transfer", taken, summary)
		return true
	var storing := destination >= Inventory.Slot.size()
	var where := "背包" if storing else inventory.slot_label(destination)
	report_action(tr("%s已存入空间背包" if storing else "%s已从背包取出") % label, &"info", item, label + " → " + tr(where))
	return true

func transfer_targets(source: int) -> int:
	if not can_start_transfer(source):
		return 0
	var targets := 0
	for slot: int in PICKUP_ORDER:
		if _destination_grade(source, slot) >= 0:
			targets |= 1 << slot
	return targets

func transfer_item(source: int, destination: int) -> bool:
	if not can_start_transfer(source):
		return false
	var grade := _destination_grade(source, destination)
	if grade < 0:
		return false
	voluntary_action.emit()
	if grade == 0:
		_commit_transfer(source, destination)
	else:
		_transfer_source = source
		transfer_destination = destination
		_transfer_outgoing = inventory.item_at(source)
		_transfer_returning = inventory.item_at(destination)
		transfer_progress = 0.0
	return true

func cancel_transfer() -> void:
	_transfer_source = -1
	transfer_destination = -1
	_transfer_outgoing = null
	_transfer_returning = null
	transfer_progress = 0.0

func _pending_transfer_grade() -> int:
	if not _can_transfer_from(_transfer_source) or inventory.item_at(_transfer_source) != _transfer_outgoing or inventory.item_at(transfer_destination) != _transfer_returning:
		return -1
	return _destination_grade(_transfer_source, transfer_destination)

func _validate_transfer() -> void:
	if transfer_destination >= 0 and _pending_transfer_grade() < 0:
		cancel_transfer()

func _advance_transfer(delta: float) -> void:
	var grade := _pending_transfer_grade()
	if grade < 0:
		cancel_transfer()
		return
	if grade > 0:
		var seconds: float = EscapeActions.TOOL_SECONDS[grade] * action_time_factor()
		transfer_progress = minf(1.0, transfer_progress + delta / seconds)
		if not is_equal_approx(transfer_progress, 1.0):
			return
	_commit_transfer(_transfer_source, transfer_destination)

func _commit_transfer(source: int, destination: int) -> void:
	cancel_transfer()
	inventory.swap_held(source, destination, held_height(source), held_height(destination))
	action_resolved.emit(true)
	var item := inventory.item_at(destination)
	var where := inventory.slot_label(destination)
	report_action(tr("你把%s换到了%s") % [item.inventory_label(), tr(where)], &"transfer", item, item.inventory_label() + " → " + tr(where))

func discard_selected(aim_with_mouse := false) -> void:
	var direction := Vector2.ZERO
	if aim_with_mouse and scene_aim_point.is_valid():
		var target: Vector2 = scene_aim_point.call(get_viewport().get_mouse_position())
		if target.is_finite(): direction = global_position.direction_to(target)
	discard_slot(inventory.selected, null, false, direction)

func discard_slot(slot: int, member: Item = null, whole_stack := false, direction := Vector2.ZERO) -> void:
	if locked:
		return
	if recovery_stage() < Recovery.ACTION:
		action_reported.emit(recovery_block(Recovery.ACTION), &"blocked")
		return
	var stack := inventory.item_at(slot)
	if not member and not whole_stack and stack and stack.quantity > 1 and stack.key_group():
		discard_choice_requested.emit(slot, stack, direction)
		return
	var item := inventory.remove_at(slot, member)
	if item:
		voluntary_action.emit()
		item_to_ground.emit(item, false, direction)
		if slot == Inventory.Slot.FEET: foot_item_placed.emit(item)
		action_resolved.emit(true)
		report_action(tr("你放下了%s") % item.inventory_label(), &"discard", item, tr("放下 ") + item.inventory_label())

func uses_standing_hop() -> bool:
	if posture != Posture.STANDING:
		return false
	if step.active or body.forefoot_binding_count > 0:
		return true
	if _free_stride(): return _free_hop
	return _prefer_hop and can_switch_gait()

func _free_stride() -> bool:
	return not body.feet_bound and body.leg_pieces == 0 and not inventory.feet_occupied()

func uses_scoot() -> bool:
	if posture == Posture.CROUCHING:
		return _prefer_scoot or body.forefoot_binding_count > 0
	return posture in [Posture.SITTING, Posture.SUPINE]

func can_switch_gait() -> bool:
	if posture == Posture.CROUCHING:
		return body.forefoot_binding_count == 0
	return posture == Posture.STANDING and (body.leg_pieces == 0 or body.ankles_only or inventory.feet_occupied())

func gait_label() -> String:
	if uses_standing_hop():
		return "跳跃"
	return "挪动" if uses_scoot() else "步行"

func toggle_reverse_mode() -> void:
	if not movement_locked and not uses_standing_hop():
		reverse_mode = not reverse_mode
		reverse_mode_changed.emit()
		action_reported.emit("开始后退" if reverse_mode else "停止后退", &"info")

func toggle_gait() -> void:
	if not movement_locked and can_switch_gait():
		_cancel_windup()
		_clear_hop_keys()
		if posture == Posture.CROUCHING:
			_prefer_scoot = not _prefer_scoot
		elif _free_stride():
			_free_hop = not _free_hop
		else:
			_prefer_hop = not _prefer_hop
		gait_changed.emit()
		action_reported.emit(tr("切换为%s") % tr(gait_label()), &"info")

const SUPPORT_HEIGHTS := [Item.Height.HIGH, Item.Height.MEDIUM, Item.Height.LOW, Item.Height.MEDIUM]
const SUPPORT_ANGLES := [0.0, -PI/6.0, PI/6.0]
@onready var _support_ray := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, 0, [get_rid()])

func has_back_support() -> bool:
	var height := supported_heights(SUPPORT_HEIGHTS[posture])
	if posture == Posture.STANDING or posture == Posture.CROUCHING:
		return marker.solid_in_reach(height)
	var center := marker.global_position
	var heading := marker.global_rotation
	var space := get_world_2d().direct_space_state
	var ray := _support_ray
	ray.from = center
	ray.collision_mask = height
	for angle: float in SUPPORT_ANGLES:
		var direction := Vector2.DOWN.rotated(heading + angle)
		ray.to = center + direction * (marker.radius_toward(posture, direction) + Footprint.BACK_CONTACT_GAP)
		if not space.intersect_ray(ray).is_empty():
			return true
		# The walkable bed has no blocking layer. Its actual footprint can brace from the floor.
		if bed and not bed.on_surface and bed.surface_height_at(ray.to) == Item.Height.MEDIUM:
			return true
	return false

func direct_rise(value: Posture) -> bool:
	return build.points.x >= 5 and posture == Posture.SUPINE and value == Posture.STANDING and not body.wearing_heels

func _requires_back_support(value: Posture) -> bool:
	return not direct_rise(value) and value == Posture.STANDING and body.fully_bound and body.arm_grade > 0

# A taut zipper can support the rise without granting the wall bonus.
func _has_rise_support(target: Posture, braced: bool) -> bool:
	return braced or (zipper_hook != null and zipper_hook.supports_rise(target))

func _heels_block_rising(target: Posture) -> bool:
	return target == Posture.STANDING and posture == Posture.SITTING and body.wearing_heels and body.fully_bound and body.arm_grade >= 2

func _posture_path(value: Posture) -> bool:
	if k9_prone: return value == Posture.SUPINE
	if value == Posture.STANDING and Body.K9.no_feet(body): return false
	if posture == Posture.SITTING and value == Posture.CROUCHING and Body.K9.active(body): return true
	match posture:
		Posture.STANDING: return value in [Posture.CROUCHING, Posture.SITTING]
		Posture.CROUCHING: return value in [Posture.STANDING, Posture.SITTING]
		Posture.SITTING: return value in [Posture.STANDING, Posture.SUPINE]
		Posture.SUPINE: return value == Posture.SITTING or direct_rise(value)
	return false

func _posture_recovery(value: Posture) -> Recovery:
	if value == Posture.SUPINE: return Recovery.REST
	return Recovery.CRAWL if value == Posture.SITTING else Recovery.ACTIVE

func can_request_posture(value: Posture, on_seat := false) -> bool:
	if capture_arm:return false
	if not (on_seat and value == Posture.SITTING) and recovery_stage() < _posture_recovery(value): return false
	if locked or not _posture_path(value) or posture_target >= 0 or (bed and bed.transferring):
		return false
	return not _heels_block_rising(value) and (not _requires_back_support(value) or _has_rise_support(value, has_back_support()))

func can_sit_on(target: Stool) -> bool:
	if capture_arm:return false
	if posture != Posture.STANDING or step.active or zipper_hook or inventory.handle_slot >= 0:
		return false
	if not can_request_posture(Posture.SITTING, true) or (bed and bed.on_surface):
		return false
	var at := target.global_position
	if global_position.distance_squared_to(at) > Footprint.CONTACT_REACH ** 2 or marker.to_local(at).y < -0.0001:
		return false
	if seat and seat != target:
		return false
	return (support_allows_pose(at, marker.global_rotation, Posture.SITTING)
		and marker.fit_center(Posture.SITTING, at, marker.global_rotation, false, target.get_rid()) != Vector2.INF
		and marker.clear_path_to_seat(target))

func sit_on(target: Stool) -> void:
	pointer_steering = false
	velocity = Vector2.ZERO
	attach_seat(target, true)
	apply_fitted_posture(Posture.SITTING, target.global_position)
	bells.ring(Bells.Volume.SMALL)

func attach_seat(target: Stool, sitting: bool) -> void:
	if seat != target:
		seat = target
		add_collision_exception_with(seat)
	on_stool = sitting

func sync_seat() -> void:
	if on_stool and (posture != Posture.SITTING or not global_position.is_equal_approx(seat.global_position)):
		on_stool = false
		marker.queue_redraw()
		inventory.apply_posture(_held_heights())
	if not on_stool and not seat.overlaps_body(marker):
		remove_collision_exception_with(seat)
		seat = null

func under_table() -> bool:
	return posture == Posture.SUPINE and marker.overhead_table() != null

func _posture_center(value: Posture, heading: float) -> Vector2:
	var at := marker.fit_center(value, global_position, heading, not zipper_hook)
	return at if at != Vector2.INF and support_allows_pose(at, heading, value) else Vector2.INF

func set_posture(value: Posture, automatic := false, quick_rise := false) -> void:
	if k9_prone:
		if value == Posture.SUPINE and can_request_posture(value):
			k9_prone = false
			posture_changed.emit(posture)
		return
	if value == Posture.STANDING and Body.K9.no_feet(body):
		action_reported.emit("后爪套限制站立", &"blocked")
		return
	if not automatic and value == posture:
		# The original pose stays fitted until completion. Keep the cost already spent.
		_pending_posture = -1
		posture_target = -1
		posture_progress = 0.0
		return
	if not can_request_posture(value):
		if value == posture_target:
			return
		var reason := "动作进行中"
		if not locked and posture_target < 0 and not (bed and bed.transferring):
			if not _posture_path(value):
				reason = "先站起来" if value == Posture.CROUCHING else ("先坐起来" if posture == Posture.SUPINE else "先坐下")
			elif recovery_stage() < _posture_recovery(value):
				reason = recovery_block(_posture_recovery(value))
			elif _heels_block_rising(value):
				reason = "穿着高跟鞋，站不起来"
			else:
				reason = "靠墙才能站起来"
		action_reported.emit(reason, &"blocked")
		return
	if step.active:
		_pending_posture = value
		return
	var at := _posture_center(value, marker.global_rotation)
	if at == Vector2.INF:
		action_reported.emit("先爬出桌底" if under_table() else "空间不足，无法换姿势", &"blocked")
		return
	if not automatic and (value == Posture.SUPINE or stamina > 0.0):
		voluntary_action.emit()
	_cancel_windup()
	if value == Posture.SUPINE:
		apply_fitted_posture(value, at)
		bells.ring(Bells.Volume.SMALL)
		return
	cancel_transfer()
	posture_target = value
	_quick_rise = quick_rise and automatic and posture == Posture.CROUCHING and value == Posture.STANDING
	posture_progress = 0.0
	if stamina <= 0.0:
		_fail_posture_change()

func _advance_posture(delta: float) -> void:
	var target := posture_target as Posture
	var braced := has_back_support()
	var needs_support := _requires_back_support(target)
	if _heels_block_rising(target) or (needs_support and not _has_rise_support(target, braced)):
		_fail_posture_change()
		return
	var grade := body.leg_grade()
	var seconds := 1.0
	var rate := 1.0 + 0.5 * body.arm_grade
	if posture == Posture.SUPINE:
		grade = maxi(grade, body.arm_grade)
		seconds = 1.6
		rate = 1.5
	elif target == Posture.STANDING:
		seconds = 2.0
		rate = 2.5 + body.arm_grade
	if posture == Posture.CROUCHING or target == Posture.CROUCHING:
		seconds *= 0.5
	if _quick_rise and free_to_open():
		# Shorten the return from a low box, keeping the stamina cost of standing up.
		seconds *= 0.45
		rate /= 0.45
	if direct_rise(target):
		rate = 1.5 + body.leg_grade()
		grade = body.leg_grade()
	seconds *= action_time_factor() * (1.0 + 0.4 * grade) * (1.0 - 0.006 * (REFERENCE_STRENGTH + current_dexterity))
	if body.wearing_heels:
		seconds *= 2.0
	if prayer_bound:
		seconds *= Body.Upper.PRAYER_POSTURE_FACTOR
	if braced and not needs_support:
		seconds *= BRACED_TIME_FACTOR
	var remaining := (1.0 - posture_progress) * seconds
	var used := minf(delta, remaining)
	var cost := used * rate
	var budget := stamina_budget()
	var funded := budget + 0.000001 >= cost
	var completes := remaining <= used + 0.000001
	var left := budget - cost
	spend_stamina(budget if completes and left <= 0.000001 else cost, false, true)
	if locked:
		return
	if not funded or (stamina == 0.0 and not completes):
		_fail_posture_change()
	elif completes:
		var at := _posture_center(target, marker.global_rotation)
		if at == Vector2.INF:
			_fail_posture_change()
		else:
			var request := crouch_pickup
			var rising := posture == Posture.CROUCHING and target == Posture.STANDING
			apply_fitted_posture(target, at)
			bells.ring(Bells.Volume.SMALL)
			if rising and posture == Posture.STANDING:
				if braced or has_back_support():
					balance.clear()
				elif _add_fall_gain():
					_interrupt_movement()
			elif target == Posture.CROUCHING and not request.is_empty():
				crouch_pickup_ready.emit(request)
				if request.item and not locked and posture == Posture.CROUCHING:
					set_posture(Posture.STANDING, true)
	else:
		posture_progress += used / seconds

func _fail_posture_change() -> void:
	var message := "没能站起来" if posture_target == Posture.STANDING else "没能坐起来"
	action_reported.emit("没能蹲下" if posture_target == Posture.CROUCHING else message, &"blocked")
	var fall := posture in [Posture.SITTING, Posture.CROUCHING] and posture_target == Posture.STANDING
	posture_target = -1
	posture_progress = 0.0
	if not fall:
		return
	_land_fall(Posture.SUPINE, true)

func landing_pose(pose: Posture) -> Transform2D:
	# In a narrow passage the fallen body can settle along the obstacle.
	for offset: float in [0.0, PI/8, -PI/8, PI/4, -PI/4, 3*PI/8, -3*PI/8, PI/2]:
		var heading := marker.global_rotation + offset
		var at := _posture_center(pose, heading)
		if at != Vector2.INF:
			return Transform2D(heading, at)
	return Transform2D(0.0, Vector2.INF)

func _fit_landing(pose: Posture) -> void:
	var landing := landing_pose(pose)
	if landing.origin != Vector2.INF:
		marker.global_rotation = landing.get_rotation()
		apply_fitted_posture(pose, landing.origin)

func apply_fitted_posture(value: Posture, at: Vector2) -> void:
	if value == Posture.STANDING and Body.K9.no_feet(body): value = Posture.SITTING
	if value != Posture.SUPINE and k9_prone: k9_prone = false
	_travel_reported = false
	if value != posture:
		if value in [Posture.SITTING, Posture.SUPINE]:
			balance.clear_accumulation()
		_clear_hop_keys()
		cancel_transfer()
	posture_target = -1
	posture_progress = 0.0
	_cancel_windup()
	global_position = at
	posture = value
	marker.use_pose(posture)
	if seat: sync_seat()
	posture_just_changed = true
	inventory.apply_posture(_held_heights())
	posture_changed.emit(value)
	gait_changed.emit()
	if zipper_hook: zipper_hook.posture_settled()

func in_operation_area(slot: Inventory.Slot, point: Vector2, on_support_surface: bool, hand_contact := Vector2.INF) -> bool:
	var profile: StringName = INVENTORY_PROFILES[Inventory.PART_BY_SLOT[slot]]
	if profile == &"hand" and hand_contact != Vector2.INF:
		point = hand_contact
	return _profile_contacts(profile, point, Contact.HIGH | Contact.MID | Contact.LOW, on_support_surface)

func suit_hand_contact(part: StringName, point: Vector2, height: int) -> bool:
	return body.suit_hand(part) and _part_contacts(part, point, height, false)

func environment_contact(part: StringName, point: Vector2, target_height: int, on_support := false) -> bool:
	if global_position.distance_squared_to(point) > Footprint.CONTACT_REACH * Footprint.CONTACT_REACH:
		return false
	if part == &"":
		for profile: StringName in Contact.PROFILES:
			if _profile_contacts(profile, point, target_height, on_support):
				return true
		return false
	if body.covered_for_tools(part):
		return false
	if part == &"armbinder" and not body.jacket_wrist():
		for profile: StringName in SLEEVE_PROFILES:
			if _profile_contacts(profile, point, target_height, on_support):
				return true
		return false
	var item := body.binding_at(part)
	if item and item.gear:
		for covered in item.gear.covered:
			if _part_contacts(covered, point, target_height, on_support):
				return true
		return false
	return _part_contacts(part, point, target_height, on_support)

func _part_contacts(part: StringName, point: Vector2, target_height: int, on_support: bool) -> bool:
	return _profile_contacts(body.contact_profile(part), point, target_height, on_support)

func _profile_contacts(profile: StringName, point: Vector2, target_height: int, on_support: bool) -> bool:
	if Body.K9.contact_blocked(body, profile): return false
	if profile == &"":
		return false
	# Match height and direction on the same limb, especially for seated low targets.
	if profile == &"hand":
		var sources := Contact.hand_sources(posture, body.upper_back_method)
		if not sources.is_empty():
			if global_position.distance_squared_to(point) > Footprint.CONTACT_REACH ** 2: return false
			for source: StringName in sources:
				if _profile_contacts(source, point, target_height, on_support): return true
			return false
	var common_height := _contact_heights(profile) & target_height
	if on_support:
		common_height &= support_height()
	if common_height == 0:
		return false
	return _in_contact_area(profile, point, on_support)

# Hooks still need the head's contact area to reach the core directly.
func _can_use_leverage(part: StringName) -> bool:
	return part != Body.Binding.PLUG_CORE and not body.covered_for_tools(part)

func corner_support(part: StringName) -> Node2D:
	if not _can_use_leverage(part):
		return null
	for source in corner_sources:
		if source == surface_source: return source.supporting_corner(self, part)
		if source.supports_part(self, part):
			return source
	return null

func has_sharp_corner(part: StringName = &"") -> bool:
	return corner_support(part) != null

func rattle_support(source: Node2D, hook: bool) -> void:
	var key: String
	if hook:
		if source.quality == source.MAGNETIC: return
		key = "hook" + str(hook_sources.find(source))
	else:
		if not source.has_method("handle_toward"): return
		# Either side of the same door shares a cooldown, even as the panel slides.
		key = "handle" + str(source.global_position)
	var now: float = get_parent().run_seconds
	if now - brace_times.get(key, -10.0) < 10.0: return
	brace_times[key] = now
	var at: Vector2 = source.interaction_point() if hook else source.handle_toward(global_position)
	emit_noise(NoiseCue.BRACE_LARGE if Terms.rank("brace_noise") == 2 else NoiseCue.BRACE, at)

func has_protruding_screw(part: StringName = &"") -> bool:
	if not _can_use_leverage(part):
		return false
	for source in screw_sources:
		if source.screw_contacts(self, part):
			return true
	return false

func environment_strength(corner: bool, screw: bool) -> int:
	return (CORNER_STRENGTH if corner else 0) + (SCREW_STRENGTH if screw else 0)

func _adjust_attribute(base: int, assisted: bool, pending := false) -> int:
	var muscle := muscle_active or (pending and muscle_uses > 0)
	return maxi(0, base * (2 if assisted else 1) + (MUSCLE.bonus if muscle else 0) - pleasure.penalty())

func dexterity_at(part: StringName) -> int:
	return _adjust_attribute(dexterity, escape.hand_assists(part))

func surface_bonus_at(part: StringName) -> Vector2i:
	if not surface_source or not part or not _can_use_leverage(part): return Vector2i.ZERO
	return surface_source.surface_bonus(part, body.effective_binding_at(part))

func slip_dexterity_at(part: StringName) -> int:
	return dexterity_at(part) + surface_bonus_at(part).y

func personal_strength_at(part: StringName, pending := false) -> int:
	return _adjust_attribute(strength, escape.hand_assists(part), pending)

func environment_at(part: StringName) -> Vector2i:
	var local := surface_bonus_at(part)
	local.x = maxi(environment_strength(has_sharp_corner(part), has_protruding_screw(part)), local.x)
	return local

func strength_at(part: StringName) -> int:
	return personal_strength_at(part) + environment_at(part).x

# Share one reach query across both readouts. XYZ match StrengthReadout.display.
func equipment_stats_at(part: StringName) -> Vector4i:
	var assisted := escape.hand_assists(part)
	var base := strength
	var local := environment_at(part)
	return Vector4i(_adjust_attribute(base, assisted), base, local.x, _adjust_attribute(dexterity, assisted) + local.y)

func struggle_strength_at(part: StringName) -> int:
	return personal_strength_at(part, true) + environment_at(part).x

func support_height() -> int:
	return Item.Height.MEDIUM if bed and bed.on_surface else Item.Height.LOW

func support_height_at(point: Vector2) -> int:
	return bed.surface_height_at(point) if bed else Item.Height.LOW

func support_allows_pose(at: Vector2, heading: float, pose: Posture) -> bool:
	return not bed or bed.stays_on_side(at, heading, pose, bed.on_surface)

func _in_contact_area(profile: StringName, point: Vector2, on_ground: bool) -> bool:
	# Subtract world positions before rotating to preserve the cone boundary on distant walls.
	var offset := marker.global_transform.affine_inverse().basis_xform(point - marker.global_position)
	if profile == &"hand" and not offset.is_zero_approx():
		var rim := marker.radius_toward(posture, point - global_position)
		var reach: float = rim + HAND_EXTENSION[body.arm_grade]
		var distance := offset.length()
		if distance > reach and not is_equal_approx(distance, reach):
			return false
		if body.upper_back_method != Contact.JACKET and absf(Vector2.DOWN.angle_to(offset)) > HAND_HALF_ANGLE[body.arm_grade] + 0.00001:
			return false
	return Contact.in_area(profile, posture, offset, on_ground, body.upper_back_method)

# Preview only. Height checks for actual transfers still use the current posture.
func can_crouch_pickup(slot: int, height: int) -> bool:
	return (posture == Posture.STANDING and height == support_height() and body.arm_grade == 0
		and Inventory.is_hand(slot) and (inventory.hand_capacity == 2 or Inventory.is_hand(inventory.selected)) and inventory.handle_slot < 0
		and not step.active and recovery_stage() >= Recovery.ACTIVE)

func hands_free_for_pickup() -> bool:
	return body.arm_grade == 0 and inventory.hand_capacity == 2

func free_to_open() -> bool:
	# A storage garter alone does not restrict movement.
	return (not body.has_bindings(true)
		and hands_free_for_pickup() and not on_stool and not zipper_hook and not step.active
		and posture != Posture.SUPINE and recovery_stage() >= Recovery.ACTIVE)

func pickup_stack(item: Item, slot: int) -> int:
	return inventory.stack_slot(item, 0, Inventory.is_hand(slot) and hands_free_for_pickup())

func can_take_item(slot: Inventory.Slot, item: Item) -> bool:
	return inventory.can_receive_stack(slot, item, pickup_stack(item, slot))

func receive_pickup(item: Item, slot: Inventory.Slot, height := -1) -> bool:
	return inventory.receive(item, slot, held_height(slot), height, 0, Inventory.is_hand(slot) and hands_free_for_pickup())

func pickup_hand(item: Item, height: int, point: Vector2, resting := false) -> int:
	var first := Inventory.Slot.RIGHT_HAND if inventory.selected == Inventory.Slot.RIGHT_HAND else Inventory.Slot.LEFT_HAND
	var crouch := can_crouch_pickup(first, height)
	if crouch:
		if not in_operation_area(first, point, false): return -1
	elif not hands_free_for_pickup() or not reaches_height(first, height, point, resting):
		return -1
	var stack := inventory.stack_slot(item, 0, hands_free_for_pickup())
	if Inventory.is_hand(stack) and inventory.can_receive_stack(stack, item, stack):
		return stack
	var other := Inventory.Slot.RIGHT_HAND if first == Inventory.Slot.LEFT_HAND else Inventory.Slot.LEFT_HAND
	for hand in [first, other]:
		if hand != inventory.bell_hand and inventory.can_receive_stack(hand, item, stack):
			return hand
	return -1

func begin_crouch_interaction(target: Node2D, item: Item, slot: int, source := &"") -> bool:
	if posture_target >= 0 or (item and not can_take_item(slot,item)):
		return false
	set_posture(Posture.CROUCHING, true)
	if posture_target != Posture.CROUCHING:
		return false
	crouch_pickup = {"target":target, "item":item, "slot":slot, "selected":inventory.selected, "source":source}
	return true

func pickup_slot(item: Item, point: Vector2, on_support_surface := false, hand_contact := Vector2.INF) -> int:
	var hand := pickup_hand(item, item.height, hand_contact if hand_contact != Vector2.INF else point, on_support_surface and item.height == support_height())
	if hand >= 0:
		return hand
	var existing := inventory.stack_slot(item)
	if existing >= 0 and existing < Inventory.Slot.size() and _can_pickup(existing, existing, item, point, on_support_surface, hand_contact):
		return existing
	if _can_pickup(inventory.selected, existing, item, point, on_support_surface, hand_contact):
		return inventory.selected
	var relocation := -1
	for slot: Inventory.Slot in PICKUP_ORDER:
		if slot == inventory.selected or not _can_pickup(slot, existing, item, point, on_support_surface, hand_contact):
			continue
		if inventory.has_room(slot):
			return slot
		if relocation < 0:
			relocation = slot
	return relocation

func _held_heights() -> Array:
	var heights: Array[int] = []
	for profile: StringName in INVENTORY_PROFILES:
		heights.append(_contact_heights(profile))
	return heights

func part_heights(part: StringName) -> int:
	if part == &"armbinder" and not body.jacket_wrist():
		var heights := 0
		for profile: StringName in SLEEVE_PROFILES:
			heights |= _contact_heights(profile)
		return heights
	var profile := body.contact_profile(part)
	return _contact_heights(profile) if profile != &"" else 0

func _contact_heights(profile: StringName, pose: Posture = posture) -> int:
	if Body.K9.contact_blocked(body, profile): return 0
	if pose == Posture.SUPINE and profile == &"mouth" and Body.K9.active(body): return supported_heights(Item.Height.LOW)
	if on_stool and pose == Posture.SITTING:
		var standing := Contact.heights(profile, Posture.STANDING, body.arm_grade, body.upper_back_method)
		return Contact.MID if standing == Contact.HIGH else standing & ~Contact.HIGH
	return supported_heights(Contact.heights(profile, pose, body.arm_grade, body.upper_back_method))

func supported_heights(heights: int) -> int:
	if support_height() == Item.Height.MEDIUM:
		return ((heights & (Item.Height.LOW | Item.Height.MEDIUM)) << 1) | (heights & Item.Height.HIGH)
	return heights

func held_height(slot: Inventory.Slot) -> int:
	return _contact_heights(INVENTORY_PROFILES[Inventory.PART_BY_SLOT[slot]])

func _can_pickup(slot: Inventory.Slot, stack: int, item: Item, point: Vector2, on_support_surface: bool, hand_contact: Vector2) -> bool:
	if not inventory.can_receive_stack(slot, item, stack) and not inventory.moves_to_side(slot):
		return false
	return reaches_item(slot, item, point, on_support_surface, hand_contact)

func reaches_item(slot: Inventory.Slot, item: Item, point: Vector2, resting: bool, hand_contact := Vector2.INF) -> bool:
	# A settled item on a worktop is above the floor under it.
	return reaches_height(slot, item.height, point, resting and item.height == support_height(), hand_contact)

func reaches_height(slot: Inventory.Slot, height: int, point: Vector2, resting := false, hand_contact := Vector2.INF) -> bool:
	var same_support := resting and support_height_at(point) == support_height()
	var profile: StringName = INVENTORY_PROFILES[Inventory.PART_BY_SLOT[slot]]
	if profile == &"hand" and hand_contact != Vector2.INF:
		point = hand_contact
	return _profile_contacts(profile, point, height, same_support)

func _can_hold_knob(slot: int) -> bool:
	if Inventory.is_hand(slot):
		return body.palm_finger_count == 0
	return slot == Inventory.Slot.FEET and body.can_hold_with_toes

func grip_slot(handle := Vector2.INF, round_knob := false, height := Item.Height.MEDIUM, prefer_hand := false) -> int:
	if k9_prone: return -1
	if zipper_hook: return -1
	if inventory.handle_slot >= 0:
		return inventory.handle_slot
	if handle == Vector2.INF:
		return -1
	var mouth := Inventory.Slot.MOUTH
	var can_bite := not round_knob and inventory.can_hold_handle(mouth) and (held_height(mouth) & height) != 0 and in_operation_area(mouth, handle, false)
	if inventory.selected == mouth and can_bite and not prefer_hand:
		return mouth
	if posture == Posture.SUPINE and (held_height(Inventory.Slot.FEET) & height) != 0 and inventory.can_hold_handle(Inventory.Slot.FEET) and in_operation_area(Inventory.Slot.FEET, handle, false):
		return Inventory.Slot.FEET
	if (on_stool or posture in [Posture.STANDING, Posture.CROUCHING] or height == Item.Height.LOW or not Contact.hand_sources(posture, body.upper_back_method).is_empty()) and (not round_knob or _can_hold_knob(Inventory.Slot.LEFT_HAND)):
		if Inventory.is_hand(inventory.selected) and inventory.can_hold_handle(inventory.selected) and reaches_height(inventory.selected, height, handle):
			return inventory.selected
		for slot in [Inventory.Slot.LEFT_HAND, Inventory.Slot.RIGHT_HAND]:
			if inventory.can_hold_handle(slot) and reaches_height(slot, height, handle):
				return slot
	return mouth if can_bite else -1

func difficult_interaction(slot: Inventory.Slot) -> bool:
	return slot == Inventory.Slot.FEET and (body.leg_impairment >= 2 or body.effective_binding_at(&"ankle") != null)

func begin_grip(handle: Vector2, pull: Callable, round_knob := false, reverse_axis := Vector2.ZERO) -> void:
	_grip_reverse_axis = reverse_axis
	_holding_round_knob = round_knob
	var offset := handle - global_position
	if posture == Posture.SUPINE:
		marker.global_rotation = offset.angle() - PI * 0.5
		marker.force_update_transform()
	set_grip_contact(handle)
	_grip_aim_rotation = marker.rotation
	_grip_trace.clear()
	_grip_span = 0.0
	_gripped_move = pull
	pointer_steering = false
	queue_redraw()

func end_grip() -> void:
	_holding_round_knob = false
	_gripped_move = Callable()
	_grip_reverse_axis = Vector2.ZERO
	inventory.release_handle()
	_end_handle_drag()
	queue_redraw()

func _end_handle_drag() -> void:
	_drag_goal = Callable()
	_mouse_swivel = Callable()
	_pending_swivel = 0.0
	pointer_steering = false

# Both live and restored grips bind the panel's pull method directly.
func grip_owner() -> Object:
	return _gripped_move.get_object() if _gripped_move.is_valid() else null

func grip_contact() -> Vector2:
	return global_position + _contact_offset.rotated(marker.global_rotation)

func set_grip_contact(handle: Vector2) -> void:
	_contact_offset = (handle - global_position).rotated(-marker.global_rotation)

# Slow pointer drags cross the input dead zone in short full-speed bursts.
func _sample_grip(delta: float) -> void:
	var point := grip_contact()
	_grip_trace.append(Vector3(point.x, point.y, delta))
	_grip_span += delta
	while _grip_span - _grip_trace[0].z >= 0.15:
		_grip_span -= _grip_trace.pop_front().z

func slow_pull() -> bool:
	if uses_scoot(): return true
	if step.active or _grip_trace.is_empty(): return false
	var start := _grip_trace[0]
	var travel := grip_contact().distance_to(Vector2(start.x, start.y))
	return travel <= base_move_speed() * 0.5 * _grip_span + 0.001

func _pivot_grip(turn: float) -> void:
	# Sweep the body around the same local contact point on the handle.
	var anchor := grip_contact()
	while absf(turn) > 0.00001:
		var arc := clampf(turn, -Footprint.TURN_STEP, Footprint.TURN_STEP)
		var heading := marker.global_rotation + arc
		var center := anchor - _contact_offset.rotated(heading)
		if not support_allows_pose(center, heading, posture) or test_move(global_transform, center - global_position, null, 0.001) or marker.fit_center(posture, center, heading, false) == Vector2.INF:
			break
		global_position = center
		marker.global_rotation = heading
		force_update_transform()
		marker.force_update_transform()
		turn -= arc
	queue_redraw()

func _draw() -> void:
	if zipper_hook:
		var pin := to_local(zipper_hook.global_position)
		var tension: float = zipper_hook.tension()
		var tint := Color("#88ddcf").lerp(Color("#ffbb62"), tension)
		draw_line(Vector2.ZERO, pin, Color("#182330"), 1.8, true)
		draw_line(Vector2.ZERO, pin, tint, 0.8, true)
		draw_circle(pin, 2.2, Color("#182330"), true, -1, true)
		draw_arc(pin, 2.2, -PI/2, -PI/2 + TAU * maxf(0.08, tension), 24, tint, 0.9, true)
	if not _gripped_move.is_valid():
		return
	var tip := to_local(grip_contact())
	var rim := 9.0 if posture == Posture.SUPINE else 6.4
	var base := tip.limit_length(rim)
	draw_line(base, tip, Color("#263a32"), 1.5, true)
	draw_circle(tip, 1.7, Color("#263a32"), true, -1, true)
	draw_circle(tip, 0.9, Color("#f3d193"), true, -1, true)

func perform_motion(motion: Vector2, allow_slide := false) -> bool:
	if bed and bed.transferring:
		return true
	if _gripped_move.is_valid():
		var start := global_position
		_gripped_move.call(motion)
		if start.is_equal_approx(global_position) and not _pointer_moves_player():
			# Pulling against a stop must not swivel a side-on grip around the handle.
			if not _grip_reverse_axis.is_zero_approx() and motion.normalized().is_equal_approx(_grip_reverse_axis):
				return true
			var radial := global_position - grip_contact()
			if radial.length_squared() > 0.00001:
				_pivot_grip(radial.cross(motion) / radial.length_squared())
		return start.distance_squared_to(global_position) < 0.00000001
	motion_requested.emit(motion)
	var origin := global_position
	var blocked := move_and_slide() if allow_slide else step.collide(self, motion)
	if seat: sync_seat()
	if bed and origin != global_position:
		var allowed := bed.constrain_travel(self, origin, global_position)
		if allowed != global_position or bed.transferring:
			global_position = allowed
			_pending_posture = -1
			_cancel_windup()
			return true
	return blocked

func begin_handle_drag(destination: Callable, initial_displacement := Vector2.ZERO, swivel := Callable()) -> void:
	_drag_goal = destination
	_mouse_swivel = swivel
	_pending_swivel = float(swivel.call(initial_displacement)) if swivel.is_valid() else 0.0
	_drag_needs_origin = false
	_drag_displacement = initial_displacement
	pointer_steering = initial_displacement.length_squared() >= 1.0

func _pointer_moves_player() -> bool:
	return pointer_steering and (Input.is_action_pressed("move_to_pointer") or (_gripped_move.is_valid() and _drag_goal.is_valid()))

func _pointer_destination() -> Vector2:
	if _drag_goal.is_valid():
		return _drag_goal.call(_drag_displacement)
	return get_global_mouse_position()

func door_motion_factor(motion: Vector2) -> float:
	return door_resistance.call(motion) if door_resistance.is_valid() else 1.0

func _input(event: InputEvent) -> void:
	# Mouse events are already in viewport coordinates. Reproject while the camera moves.
	if event is InputEventMouse:
		_bolt_mouse = Vector2.INF if event.device == InputEvent.DEVICE_ID_EMULATION else event.position
	elif event is InputEventScreenTouch or event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.25):
		_bolt_mouse = Vector2.INF
	# Release held movement inputs even during a fall.
	if event is InputEventMouseMotion and not preload("res://factory/playfield.gd").rect(get_viewport_rect().size).has_point(event.position):
		pointer_steering = false
		return
	if event is InputEventKey:
		for action: StringName in MOVE_KEYS:
			if event.is_action(action):
				if not event.echo:
					if event.pressed:
						if _pending_bolt.get("source", _bolt_source) in [&"cast_bolt", &"bolt_digit"]:
							_bolt_tap_left = 0.0
							_bolt_drag_origin = _bolt_mouse
						match action:
							&"move_west": _last_direction.x = -1.0
							&"move_east": _last_direction.x = 1.0
							&"move_north": _last_direction.y = -1.0
							&"move_south": _last_direction.y = 1.0
						if not _drag_goal.is_valid():
							pointer_steering = false
					_update_hop_key(action, event.pressed)
				if uses_standing_hop() and not movement_locked:
					get_viewport().set_input_as_handled()
				return
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var axis := _pad_axis()
		if axis.is_zero_approx(): _release_interaction_axis()
		var pushed := axis.length_squared() >= PAD_FLICK * PAD_FLICK
		if pushed and not _drag_goal.is_valid():
			pointer_steering = false
		# A physical stick passes through the dead zone gradually. Require a full release.
		if pushed or axis.is_zero_approx():
			_pad_tap = _stick_flick(axis, _pad_tap, "pad")
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _drag_goal.is_valid():
		# Lift ends the direct drag, not the grip. Later touches belong to the virtual stick.
		_end_handle_drag()
	elif event.is_action("move_to_pointer") and not _drag_goal.is_valid():
		pointer_steering = false
		if event.is_action_released("move_to_pointer"):
			_end_hops_if_input_released()
	elif event is InputEventMouseMotion and _drag_goal.is_valid() and not movement_locked:
		if _drag_needs_origin:
			_drag_goal.call(Vector2.ZERO, true)
			_drag_displacement = Vector2.ZERO
			_pending_swivel = 0.0
			_drag_needs_origin = false
		var inverse := get_canvas_transform().affine_inverse()
		var motion: Vector2 = inverse * event.relative - inverse.origin
		_drag_displacement += motion
		if _mouse_swivel.is_valid():
			_pending_swivel += float(_mouse_swivel.call(motion))
		if _drag_displacement.length_squared() >= 1.0:
			pointer_steering = true

func _update_hop_key(action: StringName, pressed: bool) -> void:
	if not pressed:
		_release_interaction_axis()
		if action == _held_hop_key:
			_held_hop_key = &""
			# Rolling from one held direction onto another is one continuous press.
			for key in MOVE_KEYS:
				if key != action and Input.is_action_pressed(key):
					_held_hop_key = key
					break
		_end_hops_if_input_released()
		return
	if steering_decoy or not jump_preparation or not uses_standing_hop() or movement_locked or posture_target >= 0:
		return
	if _held_hop_key in MOVE_KEYS and action in MOVE_KEYS:
		return
	var now := Time.get_ticks_msec()
	if _first_tap == action and now - _first_tap_ms <= HOP_TAP_WINDOW_MS:
		_held_hop_key = action
		_first_tap = &""
	else:
		_first_tap = action
		_first_tap_ms = now

func _clear_hop_keys() -> void:
	_first_tap = &""
	_held_hop_key = &""
	_touch_tap = &""
	_pad_tap = &""

func _stick_flick(axis: Vector2, held: StringName, source: String) -> StringName:
	if axis.is_zero_approx():
		if _held_hop_key == held: _held_hop_key = &""
		return &""
	if held != &"" or not jump_preparation or not uses_standing_hop():
		return held
	var direction := "north" if axis.y < 0 else "south"
	if absf(axis.x) > absf(axis.y):
		direction = "west" if axis.x < 0 else "east"
	var tap := StringName(source + "_" + direction)
	_update_hop_key(tap, true)
	return tap

func set_touch_axis(axis: Vector2, sprinting: bool) -> void:
	_touch_sprint = sprinting
	_touch_tap = _stick_flick(axis, _touch_tap, "touch")
	_touch_axis = axis
	if axis.is_zero_approx(): _release_interaction_axis()

func _pad_axis() -> Vector2:
	return Input.get_vector("stick_west", "stick_east", "stick_north", "stick_south")

func movement_stick(allow_turn := false) -> Vector2:
	var touch := not _touch_axis.is_zero_approx()
	if jump_preparation and uses_standing_hop():
		var tap := _touch_tap if touch else _pad_tap
		# A single flick may steer, but must not drive travel, a hook or a tether.
		if tap == &"" or (not allow_turn and _held_hop_key != tap):
			return Vector2.ZERO
	return _touch_axis if touch else _pad_axis()

static func _straighten(axis: Vector2) -> Vector2:
	# Blend back to the original direction between roughly 6 and 14 degrees.
	var length := axis.length()
	var minor := 0 if absf(axis.x) < absf(axis.y) else 1
	if absf(axis[minor]) >= length * 0.24:
		return axis
	axis[minor] *= smoothstep(0.10, 0.24, absf(axis[minor]) / length)
	return axis.normalized() * length

func movement_keys() -> Vector2:
	# Resolve an overlap per axis. The actual down state still owns release and focus loss.
	var keys := Input.get_vector("move_west", "move_east", "move_north", "move_south")
	if keys.x == 0.0 and Input.is_action_pressed("move_west") and Input.is_action_pressed("move_east"):
		keys.x = _last_direction.x
	if keys.y == 0.0 and Input.is_action_pressed("move_north") and Input.is_action_pressed("move_south"):
		keys.y = _last_direction.y
	return keys.limit_length()

func _keyboard_hop_requested(keys: Vector2) -> bool:
	return not keys.is_zero_approx() and (not jump_preparation or (_held_hop_key in MOVE_KEYS and Input.is_action_pressed(_held_hop_key)))

func _end_hops_if_input_released() -> void:
	var keys := movement_keys()
	if _keyboard_hop_requested(keys) or _pointer_moves_player():
		return
	if movement_stick().is_zero_approx():
		_cancel_windup()

func _notification(what: int) -> void:
	if menu_paused:
		if what == NOTIFICATION_PAUSED:
			_release_controls()
		elif what == NOTIFICATION_UNPAUSED:
			menu_paused = false
			# Releases may have gone to the menu. Resolve the shot on the next game tick.
			if _bolt_source != &"cast_bolt" or not Input.is_action_pressed("cast_bolt"):
				_bolt_source = &""
	elif what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_field_input()

func set_restraint_controls(active: bool) -> void:
	restraint_controls = active
	restraint_moving = false
	set_process_input(not active)
	if active:
		velocity = Vector2.ZERO
		_clear_field_input()

func _clear_field_input() -> void:
	if casting == BOLT:
		cancel_cast()
	_release_controls()
	_cancel_windup()
	cancel_transfer()
	posture_target = -1
	posture_progress = 0.0
	_pending_posture = -1
	if bed:
		bed.cancel_transfer(self)

func _release_controls() -> void:
	clear_bolt_press()
	_bolt_mouse = Vector2.INF
	_interaction_axis = Vector2.ZERO
	if techniques:
		techniques.cancel_input()
	_last_direction = Vector2.ZERO
	pointer_steering = false
	_drag_needs_origin = true
	_clear_hop_keys()

func _cancel_windup() -> void:
	_hop_chain_started = false
	_stick_grace_left = 0.0
	if windup_elapsed > 0.0:
		windup_elapsed = 0.0
		marker.queue_redraw()

func _requested_velocity(move_speed: float, delta: float, keys: Vector2, stick: Vector2) -> Vector2:
	if _pointer_moves_player():
		var to_pointer := _pointer_destination() - global_position
		return (to_pointer / delta).limit_length(move_speed) if to_pointer.length_squared() > 4.0 else Vector2.ZERO
	return (keys if not keys.is_zero_approx() else stick) * move_speed

func switch_decoy_control(enabled: bool) -> void:
	steering_decoy = enabled
	pointer_steering = false
	_cancel_windup()
	_clear_hop_keys()
	# A held direction must not carry the caster onto the same trap.
	var axis := movement_keys()
	if axis.is_zero_approx(): axis = _touch_axis if not _touch_axis.is_zero_approx() else _pad_axis()
	_interaction_axis = Vector2.ZERO if enabled else axis.normalized()

func decoy_motion(origin: Vector2, delta: float) -> Vector2:
	var keys := movement_keys()
	var axis := keys if not keys.is_zero_approx() else _straighten(_touch_axis if not _touch_axis.is_zero_approx() else _pad_axis())
	var sprint := not hypnosis.has_effect(&"etiquette") and (Input.is_action_pressed("sprint") or (_touch_sprint and keys.is_zero_approx()))
	var distance := base_move_speed() * delta * (SPRINT_MULTIPLIER if sprint else 1.0)
	if _pointer_moves_player():
		return (get_global_mouse_position()-origin).limit_length(distance)
	return axis.limit_length()*distance

func base_move_speed() -> float:
	return speed * (1.2 if build.points.y >= 10 else 1.0) * (1.0 + 0.05 * build.skill(&"swift"))

static func stride_fraction(distance: float, delta: float) -> float:
	return distance / clampf(0.56 * distance / maxf(delta,0.00001), 6.0, 24.0)

func movement_speed(walking: bool, posture_speed: float) -> float:
	if k9_prone: return 0.0
	var penalty := body.movement_penalty(walking)
	if walking and inventory.feet_occupied():
		penalty = maxi(penalty, FOOT_CARRY_WALK_PENALTY)
	var divisor := Body.K9.pace_divisor(self)
	if divisor > 0.0:
		posture_speed *= POSTURE_MOVEMENT[Posture.SUPINE].move / POSTURE_MOVEMENT[posture].move / divisor
		penalty = 0
	elif not walking and posture == Posture.STANDING:
		posture_speed *= HOP_SPEED_FACTOR
	return (1.0-Terms.factor("weight")*mini(4,body.leg_pieces)) * (1.0-Terms.factor("legs") if spell_cooldowns.has("terms_fatigue") else 1.0) * travel_factor * posture_speed * SPEED_FACTORS[penalty] * (0.5 if pleasure.after_left > 0.0 else 1.0)

func tethered_motion(delta: float) -> Vector2:
	if k9_prone: return Vector2.ZERO
	if restraint_controls or pleasure.lock_left > 0.0 or vibration_pause_left > 0.0:
		return Vector2.ZERO
	var keys := movement_keys()
	var stick := movement_stick()
	var pace: float = travel_factor * base_move_speed() * POSTURE_MOVEMENT[posture].move * SPEED_FACTORS[body.movement_penalty(false)]
	return _requested_velocity(pace, delta, keys, stick) * delta

func fall_baseline() -> float:
	return 0.0 if build.points.y >= 10 else pleasure.value

func fall_limit() -> float:
	return FallBalance.limit(pleasure.maximum, current_dexterity, build.points.y >= 10)

func in_jump() -> bool:
	return posture == Posture.STANDING and (step.active or (_hop_chain_started and step.cooldown > 0.0) or windup_elapsed > 0.0)

func answer_balance(key: int) -> void:
	if qte_input_left > 0.0: return
	match balance.press(key):
		FallBalance.Result.SAVED:
			action_resolved.emit(true)
			physical_reaction.emit(PhysicalCue.STEADIED)
		FallBalance.Result.FALLEN:
			action_resolved.emit(false)
			_lose_balance()

func _lose_balance(hook_broke := false) -> void:
	_land_fall(Posture.SUPINE if posture != Posture.STANDING or body.leg_grade() >= 2 else Posture.SITTING, true, hook_broke)

func _physics_process(delta: float) -> void:
	var game: Talents.Progress.Session = Talents.Progress.Session.current
	if game and not get_tree().paused: game.play_seconds += delta
	if seat: sync_seat()
	sync_skill_room()
	advance_condition(delta, true)
	posture_just_changed = false

# Paused panels tick conditions and casts without polling world controls.
func advance_condition(delta: float, with_controls := false) -> bool:
	# The inspector can tick recovery while it owns a pause. The collar uses game time.
	var run_collar := not menu_paused and not get_tree().paused
	if run_collar: hypnosis.advance(self, delta)
	_advance_cooldowns(delta)
	var near_water: bool = surface_source != null and surface_source.has_water_nearby() and not in_jump()
	body.update_wet_ropes(delta, surface_source.water_contact if near_water else Callable())
	if invisible_left > 0.0:
		invisible_left -= delta
		if invisible_left <= 0.000001:
			_end_invisibility()
	elif invisible_cooldown > 0.0:
		invisible_cooldown = maxf(0.0, invisible_cooldown - delta)
		if is_zero_approx(invisible_cooldown):
			invisible_cooldown = 0.0
			sage_cooldowns.erase(Talents.INVISIBLE.id)
			cooldown_revision += 1
	_refill_mana(delta)
	if energy_left > 0.0:
		# A drink also restores stamina while moving or spending it on an action.
		stamina += ENERGY_RATE * minf(energy_left, delta)
		energy_left = maxf(0.0, energy_left - delta)
		if is_zero_approx(energy_left): energy_left = 0.0
	# Count down before motor events so the triggering tick cannot poll held movement.
	vibration_pause_left = maxf(0.0, vibration_pause_left - delta)
	if is_zero_approx(vibration_pause_left): vibration_pause_left = 0.0
	var was_locked := locked
	var could_move := not movement_locked
	if being_escorted and with_controls:
		recover_stamina(delta)
	var calm_before := pleasure.calm_left
	# Motor callbacks must see the protection in force when their pulse occurred.
	var protected_time := minf(calm_before, delta)
	if protected_time > 0.0:
		_advance_vibration(protected_time)
	pleasure.advance(delta, body.restraint_count, body.decay_factor())
	if hypnosis.pending_pleasure > 0.0:
		hypnosis.flush_pleasure(pleasure)
	if calm_before > 0.0 and pleasure.calm_left <= 0.0:
		# Only the unused part of this tick counts toward the cooldown.
		_start_cooldown(Talents.CALM.id, Talents.CALM.cooldown, delta - calm_before)
	if delta > protected_time:
		_advance_vibration(delta - protected_time)
	if bounce_left > 0.0:
		bounce_left = maxf(0.0, bounce_left - delta)
		marker.queue_redraw()
	if (balance.added > 0.0 or balance.extra_letters > 0 or balance.checking()) and has_back_support():
		balance.clear()
	elif balance.remaining > 0.0:
		balance.remaining = maxf(0.0, balance.remaining - delta)
		if balance.remaining <= 0.000001:
			action_resolved.emit(false)
			_lose_balance()
	elif not balance.checking():
		balance.rest(delta, in_jump() and windup_elapsed <= 0.0, fall_limit())
	body.stimulate(delta, 0.0, pleasure.gain)
	if with_controls:
		techniques.advance(delta, not was_locked and not restraint_controls)
		if not restraint_controls and transfer_destination >= 0:
			_advance_transfer(delta)
		if steering_decoy and not step.active and posture_target < 0 and not (bed and bed.transferring):
			velocity = Vector2.ZERO
			if could_move and not movement_locked: _rest(delta)
		elif could_move and not movement_locked:
			if not restraint_controls:
				_update_motion(delta)
			elif restraint_moving and recovering_scoot():
				_recover_scooting(delta)
			elif not escape.target and not restraint_moving:
				_rest(delta)
	# Finish the frame's actual movement before an independent shock can interrupt it.
	_advance_collar(delta, run_collar)
	# Resolve the shot after steering and any interruption caused by movement.
	if casting:
		_advance_cast(delta)
	elif bolt_pending:
		_advance_bolt_press(with_controls)
	return not was_locked and not locked

# Charge actions only. Restoring a save or shrinking the mana pool is not a payment.
func spend_mana(amount: float) -> void:
	var cost := clampf(amount, 0.0, mana)
	mana -= cost
	if hypnosis.has_effect(&"mana_strong"): pleasure.gain(cost)
	elif hypnosis.has_effect(&"mana"): pleasure.gain(cost * 0.5)

func set_mana_refill_limit(value: float) -> void:
	var next := clampf(roundf(value), 0.0, mana_limit)
	if next != mana_refill_limit:
		mana_refill_limit = next
		mana_storage_changed.emit()

func mana_gain_factor() -> float:
	return 1.2 if build.skill(&"affinity") >= 3 else 1.0

func recover_mana(amount: float, fixed := false) -> float:
	var accepted := clampf(amount if fixed else amount * mana_gain_factor(), 0.0, mana_room)
	var direct := minf(accepted, mana_limit - mana)
	var overflow := accepted - direct
	mana += direct
	if overflow > 0.0:
		mana_stored += overflow
		mana_storage_changed.emit()
	return accepted

func noise_volume(cue: NoiseCue) -> int:
	return _emitted_volume if _emitted_volume >= 0 else _resolve_volume(cue, true)

func _resolve_volume(cue: NoiseCue, personal: bool) -> int:
	var volume := int(Bells.Volume.MEDIUM)
	match cue:
		NoiseCue.BELL_SMALL, NoiseCue.CONTAINER_SMALL:
			volume = Bells.Volume.SMALL
		NoiseCue.FALL, NoiseCue.VENT, NoiseCue.ALARM, NoiseCue.BELL_LARGE, NoiseCue.BRACE_LARGE, NoiseCue.POCKET_LARGE:
			volume = Bells.Volume.LARGE
		NoiseCue.CLIMAX:
			if pleasure.voice == Pleasure.Voice.QUIET:
				volume = Bells.Volume.SMALL
			elif body.effective_gag() == null or not body.breathless:
				volume = Bells.Volume.LARGE
	if personal and cue not in [NoiseCue.ALARM, NoiseCue.MONITOR] and inventory.carries_relic(Item.Relic.SILENCE):
		volume -= 1
	return volume

func emit_noise(cue: NoiseCue, origin: Vector2, personal := true) -> int:
	# Preserve the original cue for audio. All synchronous listeners share the same level.
	var volume := _resolve_volume(cue, personal)
	if volume < 0: return volume
	var previous := _emitted_volume
	_emitted_volume = volume
	noise_made.emit(cue, origin)
	_emitted_volume = previous
	return volume

func _collar_notice(slot: StringName, item: Body.Binding, event: StringName) -> void:
	if slot == &"neck":
		_monitor_stride = 0.0
		if item.charm == Charm.ALARM and event in [&"removed", &"severed"]:
			bells.voices[Bells.Volume.MEDIUM].play()
			emit_noise(NoiseCue.BELL_MEDIUM, global_position, false)
	elif body.collar_charm == Charm.SENSE and event in [&"removed", &"unlocked_removed", &"untied", &"slipped", &"escaped", &"severed", &"unzipped"]:
		if body.binding_at(slot) != item: body.tighten_collar()

func _monitor_run(distance: float, sprinting: bool, delta: float) -> void:
	if not sprinting or posture != Posture.STANDING or distance <= 0.01: return
	_collar_activity(delta)
	if body.collar_charm != Charm.MOTION: return
	_monitor_stride -= stride_fraction(distance, delta)
	if _monitor_stride <= 0.0:
		_monitor_stride += 1.0
		emit_noise(NoiseCue.MONITOR, global_position, false)

func shock_collar() -> ShockCollar:
	var neck := body.effective_binding_at(&"neck")
	return neck.shock if neck else null

func record_escape_effort(seconds: float) -> void:
	if seconds > 0.0 and Terms.rank("shock_detection"):
		_collar_activity(seconds)

func _collar_activity(seconds: float) -> void:
	var collar := shock_collar()
	if collar: collar.add_activity(seconds, _collar_shock)

func _collar_shock(strength: int) -> void:
	# Direct loss must not pay the pressure surcharge or stimulate other equipment.
	stamina -= ShockCollar.STAMINA * strength
	pleasure.gain(float(strength))
	if not has_back_support():
		var limit := fall_limit()
		if balance.accumulate(fall_baseline(), limit, 1.0, limit * ShockCollar.FALL_RATIO * strength):
			_interrupt_movement()
	report_action("电击项圈放电", &"info", body.binding_at(&"neck"))
	var device_link := get_node_or_null("/root/DeviceLink")
	if device_link != null:
		device_link.trigger_shock(strength)

func _advance_collar(delta: float, run_shock := true) -> void:
	var neck := body.effective_binding_at(&"neck")
	if not neck: return
	if run_shock and neck.shock: neck.shock.advance(delta, _collar_shock)
	if neck.charm not in [Charm.TRACK,Charm.TIGHTEN]: return
	neck.charm_elapsed += delta
	while neck.charm_elapsed >= 60.0:
		neck.charm_elapsed -= 60.0
		if neck.charm == Charm.TRACK:
			collar_ping.emit(global_position)
		else:
			body.tighten_collar()

func _refill_mana(delta: float) -> void:
	mana_recovery_tick.emit(delta)
	mana_clock += delta
	if mana_clock >= 5.0:
		var per_tick := Talents.MANA_PER_TRAIT * (int(build.points.z >= 5) + int(build.points.z >= 10))
		if carries_orb: per_tick += 1.0
		if body.collar_charm == Charm.MANA: per_tick *= 0.85
		if per_tick > 0: recover_mana(floorf(mana_clock / 5.0) * per_tick)
		mana_clock = fmod(mana_clock, 5.0)
	var transfer := minf(minf(mana_stored, mana_refill_limit - mana), RESERVE_REFILL_RATE * delta)
	if transfer > 0.0:
		mana_stored -= transfer
		mana += transfer
		mana_storage_changed.emit()

func stamina_budget(available: float = stamina) -> float:
	return available / body.stamina_cost_factor

func spend_stamina(cost: float, ground_move := false, posture_or_hop := false) -> float:
	var paid := minf(stamina, maxf(0.0, cost) * body.stamina_cost_factor)
	if paid > 0.0:
		stamina -= paid
		body.stimulate(0.0, paid, pleasure.gain, ground_move, posture_or_hop)
	return paid

func has_motors() -> bool:
	return not _active_motors.is_empty()

func in_combat_drive() -> bool:
	for slot: StringName in _active_motors:
		if _active_motors[slot].combat_tier >= 0: return true
	return false

func end_combat_drive() -> void:
	for slot: StringName in _active_motors:
		var motor := _active_motors[slot]
		if motor.combat_tier >= 0:
			motor.end_combat()
			if not motor.overdrive: motor_channels[slot].stop()

func try_raise_motors(rng: RandomNumberGenerator) -> bool:
	var raised := false
	for slot: StringName in _active_motors:
		var motor := _active_motors[slot]
		if not motor.can_raise: continue
		# One roll per attack, regardless of the number of devices.
		if not raised and rng.randf() >= 0.25: return false
		motor.raise_in_combat()
		raised = true
	return raised

func recharge_equipment(restart := false, target_percent := 100, motors_only := false) -> PackedStringArray:
	var charged := false
	var started := false
	for motor: Body.Binding.Motor in _active_motors.values():
		var target := motor.capacity * target_percent / 100.0
		if motor.charge < target:
			motor.charge = target
			charged = true
		if restart and motor.switched_off:
			motor.switch_on()
			started = true
	var collar := null if motors_only else shock_collar()
	var collar_started := false
	if collar:
		var target := collar.capacity * target_percent / 100.0
		if collar.charge < target:
			collar.charge = target
			charged = true
		if restart and collar.switched_off:
			collar.switched_off = false
			collar_started = true
	var changes := PackedStringArray()
	if charged: changes.append(tr("已充满电") if target_percent == 100 else tr("电量已补至 %d%%") % target_percent)
	if started: changes.append(tr("震动已开启"))
	if collar_started: changes.append(tr("电击项圈已开启"))
	return changes

func recharge_motors(restart := false, target_percent := 100) -> PackedStringArray:
	return recharge_equipment(restart, target_percent, true)

func start_overdrive(seconds := OVERDRIVE_SECONDS) -> void:
	overdrive_left = maxf(overdrive_left, seconds)
	recharge_motors()
	for motor: Body.Binding.Motor in _active_motors.values():
		motor.set_overdrive(true)

func _advance_vibration(delta: float) -> void:
	# Lockpicking borrows this clock while the world is paused.
	qte_interrupt_left = maxf(0.0, qte_interrupt_left - delta)
	qte_input_left = maxf(0.0, qte_input_left - delta)
	if overdrive_left > 0.0:
		var boosted := minf(overdrive_left, delta)
		_advance_motors(boosted)
		overdrive_left -= boosted
		delta -= boosted
		if overdrive_left <= 0.000001:
			overdrive_left = 0.0
			for slot: StringName in _active_motors:
				_active_motors[slot].set_overdrive(false)
				motor_channels[slot].stop()
	if delta > 0: _advance_motors(delta)

static var _wand_clips: Dictionary[int, AudioStreamWAV] = {}

static func wand_audio(clip: int) -> AudioStreamWAV:
	if _wand_clips.has(clip): return _wand_clips[clip]
	var spans: Array = Body.Binding.Motor.Library.CLIPS[clip][1]
	if spans.size() == 1 and spans[0][0] == 0 and spans[0][1] == Body.Binding.Motor.LENGTH:
		return WAND_AUDIO[spans[0][2] - 1]
	# Cut the original mono PCM tones on the same millisecond boundaries as the motor.
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = WAND_AUDIO[0].mix_rate
	var frames_per_ms := sound.mix_rate / 1000
	var pcm := PackedByteArray()
	for span in spans:
		var first := int(span[0]) * frames_per_ms
		var last := int(span[1]) * frames_per_ms
		var tone: AudioStreamWAV = WAND_AUDIO[span[2] - 1]
		var segment := tone.data.slice(first * 2, last * 2)
		# A short ramp prevents clicks at abrupt stops and pitch changes.
		var ramp := mini(3 * frames_per_ms, (last - first) / 2)
		for i in ramp:
			var gain := float(i) / ramp
			var tail := segment.size() - 2 - i * 2
			segment.encode_s16(i * 2, roundi(segment.decode_s16(i * 2) * gain))
			segment.encode_s16(tail, roundi(segment.decode_s16(tail) * gain))
		pcm.resize(first * 2)
		pcm.append_array(segment)
	pcm.resize(roundi(Body.Binding.Motor.LENGTH * frames_per_ms) * 2)
	sound.data = pcm
	_wand_clips[clip] = sound
	return sound

func _advance_motors(delta: float) -> void:
	var reserve := Terms.factor("spare_cell") if not _active_motors.is_empty() else 0.0
	for slot: StringName in _active_motors:
		var motor := _active_motors[slot]
		var channel := motor_channels[slot]
		var previous := motor.clip
		var charge_before := motor.charge
		var refilled := motor.advance(delta, _vibration_pulse.bind(slot), _motor_started.bind(motor), reserve)
		var spent := charge_before + refilled - motor.charge
		if spent > 0.0 and build.skill(&"current"):
			recover_mana(spent * Talents.Skills.CONVERSION[build.skill(&"current")])
		if refilled > 0.0:
			var worn := body.binding_at(slot)
			report_action(tr("%s启用了备用电池") % tr(worn.display_name), &"info", worn)
		if motor.clip < 0:
			if channel.playing: channel.stop()
		elif previous != motor.clip or motor.clip_time < delta * 1000.0 or not channel.playing:
			channel.stream = wand_audio(motor.clip) if motor.wand else motor.Library.CLIPS[motor.clip][0]
			channel.play(motor.clip_time / 1000.0)
	_sync_empathy_device(delta)

func _sync_empathy_device(delta: float, force := false) -> void:
	var device_link := get_node_or_null("/root/DeviceLink")
	if device_link == null or device_link.phase != device_link.PAIRED:
		return
	_empathy_sync_cd -= delta
	var bands := {}
	for slot: StringName in _active_motors:
		var motor := _active_motors[slot]
		if motor.overdrive or (motor.running and motor.charge > 0.0):
			bands[String(slot)] = motor.band
	if force or bands != _last_toy_bands or _empathy_sync_cd <= 0.0:
		_last_toy_bands = bands
		_empathy_sync_cd = 0.25
		device_link.sync_vibration(bands)

func raise_field_motor(slot: StringName) -> bool:
	var motor: Body.Binding.Motor = _active_motors.get(slot)
	if not motor or not motor.can_raise or motor.continuous: return false
	var before := motor.drive_tier
	motor.respond_to_remote(false)
	if motor.clip < 0: motor_channels[slot].stop()
	return motor.drive_tier > before

func apply_remote(rare: bool, rng: RandomNumberGenerator) -> bool:
	if overdrive_left > 0.0 and has_motors():
		report_action("无限火力期间无法遥控", &"blocked", preload("res://items/remote.svg"))
		return false
	var targets := _active_motors.keys().filter(func(slot): return _active_motors[slot].charge > 0.0)
	var collar := shock_collar()
	var powered := collar != null and collar.charge > 0.0
	if targets.is_empty() and not powered:
		var reason := "震动装备电量耗尽" if has_motors() else "没有可控制的装备"
		if collar: reason = "装备电量耗尽" if has_motors() else "电击项圈电量耗尽"
		report_action(reason, &"blocked", preload("res://items/remote.svg"))
		return false
	# A single press sends one command. Standby still counts as powered on.
	var restart := (not powered or collar.switched_off) and targets.all(func(slot): return _active_motors[slot].switched_off)
	var shutdown := not restart and (rare or rng.randi_range(0, 99) < 10)
	var raised := false
	for slot: StringName in targets:
		var motor := _active_motors[slot]
		if motor.switched_off and not restart: continue
		var before := motor.drive_tier
		motor.respond_to_remote(shutdown)
		if motor.clip < 0: motor_channels[slot].stop()
		raised = raised or motor.drive_tier > before
	var message := "震动频率已提高" if raised else "已是最高档"
	var device := "震动"
	if powered and (restart or not collar.switched_off):
		device = "电击项圈" if targets.is_empty() else "装备"
		var before := collar.tier
		collar.respond_to_remote(shutdown)
		if collar.tier > before:
			message = "震动频率和电击强度已提高" if raised else "电击强度已提高"
	if restart: message = tr("%s已开启") % tr(device)
	elif shutdown: message = tr("%s已关闭") % tr(device)
	report_action(message, &"info", preload("res://items/remote.svg"))
	return true

func ignores_pleasure_interrupts() -> bool:
	return pleasure.calm_left > 0.0 or body.miracle_rank > 0

func clear_pleasure_interrupts() -> void:
	vibration_pause_left = 0.0
	qte_input_left = 0.0
	qte_interrupt_left = 0.0

func _motor_started(motor: Body.Binding.Motor) -> void:
	if ignores_pleasure_interrupts(): return
	vibration_started.emit()
	if pleasure.lock_left > 0: return
	if _in_qte():
		interrupt_qte(true)
		return
	if motor.start_interrupt_cd > 0: return
	motor.start_interrupt_cd = motor.START_CD
	_pause_for_vibration()

func _vibration_pulse(band: int, slot: StringName) -> void:
	if ignores_pleasure_interrupts(): return
	var item := body.effective_binding_at(slot)
	if not item or not item.motor: return
	var motor := item.motor
	var base := item.vibration_base()
	pleasure.gain(body.vibration_gain(band * base, slot) + body.vibration_pull(item,band))
	if band != 3 or pleasure.lock_left > 0: return
	var in_qte := _in_qte()
	if (qte_interrupt_left if in_qte else motor.pulse_interrupt_cd) > 0.0: return
	var chance := motor.interruption_chance(pleasure.value)
	if chance > 0 and motor.rng.randf() < chance:
		if in_qte:
			interrupt_qte(true)
			return
		motor.pulse_interrupt_cd = motor.HIGH_CD
		_pause_for_vibration()

func _in_qte() -> bool:
	return escape.balance != null or escape.slip_round != null or balance.checking() or external_qte_release.is_valid()

func interrupt_qte(by_motor := false) -> void:
	if qte_interrupt_left > 0.0 or pleasure.lock_left > 0.0 or ignores_pleasure_interrupts(): return
	if escape.balance or escape.slip_round:
		if not escape.release_qte_input(): return
	elif balance.checking():
		if balance.remaining <= 0.0: return
		qte_input_left = VIBRATION_PAUSE_SECONDS
	elif external_qte_release.is_valid():
		if not external_qte_release.call(): return
	else:
		return
	qte_interrupt_left = pleasure.qte_interrupt_cooldown()
	disrupted.emit(Disruption.MOTOR_RELEASE if by_motor else Disruption.RELEASE)

func _pause_for_vibration() -> void:
	var already_paused := vibration_pause_left > 0.0
	vibration_pause_left = VIBRATION_PAUSE_SECONDS
	if not already_paused:
		_interrupt_movement(true)

func _interrupt_movement(pause_motion := false) -> void:
	# Pause an in-flight step without discarding its remaining travel or stamina cost.
	if not pause_motion:
		_travel_reported = false
		techniques.cancel_input()
		step.active = false
		step.cooldown = 0.0
		pointer_steering = false
		_clear_hop_keys()
	cancel_current_action(true,false,pause_motion)

func cancel_current_action(release_grip := false, manual := false, by_motor := false) -> void:
	# Snapshot the actual action before its progress and interaction target disappear.
	var cause := Disruption.MOTOR if by_motor else Disruption.ACTION
	disrupted.emit(Disruption.CANCEL if manual else cause)
	cancel_transfer()
	_clear_cast(manual)
	escape.cancel()
	if release_grip: grip_invalidated.emit()
	if bed:
		bed.cancel_transfer(self)
	_pending_posture = -1
	posture_target = -1
	posture_progress = 0.0
	velocity = Vector2.ZERO
	_cancel_windup()
	actions_interrupted.emit()

func pin_to_arm(arm: Node2D) -> void:
	capture_arm=arm
	step.active=false
	step.cooldown=0.0
	posture_target=-1
	posture_progress=0
	_pending_posture=-1
	pointer_steering=false
	velocity=Vector2.ZERO
	_clear_hop_keys()
	_cancel_windup()
	grip_invalidated.emit()

func interrupt_for_defeat() -> void:
	if capture_arm:capture_arm.release()
	end_combat_drive()
	if zipper_hook: zipper_hook.release()
	balance.clear()
	_interrupt_movement()

var _resolving_impact := false

static func impact_delay(origin: Posture) -> float:
	return .16 if origin == Posture.STANDING else .11

func _land_fall(landing: Posture, trigger_equipment: bool, hook_broke := false) -> void:
	var origin := posture
	balance.clear()
	# A fall that triggers a climax has already emitted its one loud impact.
	if not _resolving_impact:
		for hook in hook_sources:
			if hook.attached_to(self) and hook.spend(self,20.0,true): hook_broke = true
		if hook_broke:
			emit_noise(NoiseCue.HOOK_BREAK,global_position)
		elif trigger_equipment:
			bells.ring(Bells.Volume.LARGE, true)
			emit_noise(NoiseCue.FALL, global_position)
		elif bells.ring(Bells.Volume.LARGE):
			pleasure.voice_masked = true
	if not trigger_equipment and (hook_broke or _resolving_impact):
		pleasure.voice_masked = true
	if trigger_equipment:
		physical_reaction.emit(PhysicalCue.FELL)
		_resolving_impact = true
		pleasure.gain(body.fall_stimulus())
		_resolving_impact = false
		if pleasure.lock_left > 0.0:
			return # The synchronous climax already resolved this landing.
	_interrupt_movement()
	for slot: Inventory.Slot in Inventory.Slot.values():
		var dropped := inventory.remove_at(slot)
		if dropped:
			fall_item_dropped.emit(dropped)
	var prone := Body.K9.active(body)
	if prone: landing = Posture.SUPINE
	if posture != landing:
		_fit_landing(landing)
	if prone and posture == Posture.SUPINE:
		k9_prone = true
		posture_changed.emit(posture)
	bounce_left = BOUNCE_SECONDS
	if origin != posture:
		toppled.emit(origin, trigger_equipment or hook_broke or _resolving_impact)
	marker.queue_redraw()

func _on_climax(scale: float) -> void:
	pleasure.prepare_voice(stamina / stamina_limit, scale, body.gag_pressure())
	var landing := posture if has_back_support() else Posture.SUPINE
	var rank := build.skill(&"ecstasy")
	mana = maxf(0.0, mana - mana_limit * (0.1 if rank >= 2 else 0.2) * scale)
	stamina = maxf(0.0, stamina - _last_stamina_limit * 0.2 * scale - 5*Terms.rank("drain"))
	if Terms.rank("arms") or Terms.rank("legs"): spell_cooldowns["terms_fatigue"]=10.0+pleasure.lock_left
	if Terms.rank("retighten"): body.retighten_one()
	_land_fall(landing, false)
	if rank >= 3: sage_ready = true

func _advance_step(delta: float) -> void:
	var airborne := posture == Posture.STANDING
	var fast_hop := airborne and _hop_sprinting
	var cost := step.advance(self, delta)
	if airborne and not step.active: jump_landing_frame = Engine.get_physics_frames()
	_settle_step(airborne, cost)
	if fast_hop: _collar_activity(step.moving_seconds)

func _hop_cost(sprinting: bool) -> float:
	var surcharge := (HOP_SPRINT_COST - HOP_COST) * sprint_cost_factor() if sprinting else 0.0
	return (HOP_COST + surcharge + EXTRA_HOP_COST[body.arm_grade]) * move_cost_factor

func sprint_cost_factor() -> float:
	return Talents.Skills.SPRINT_COST[build.skill(&"stride")]

# In-place jumps keep the map contact fixed but use the same landing rules.
func land_in_place() -> void:
	_hop_supported = has_back_support()
	_hop_sprinting = false
	_settle_step(true, _hop_cost(false))

func _settle_step(airborne: bool, landed_cost: float) -> void:
	if airborne and landed_cost > 0.0:
		hop_landed.emit(_hop_sprinting)
		var chimed := bells.ring(Bells.Volume.LARGE if _hop_sprinting else Bells.Volume.MEDIUM)
		if body.wearing_heels and not chimed:
			emit_noise(NoiseCue.HEELS, global_position)
	elif not airborne and (landed_cost > 0.0 or (not step.active and not velocity.is_zero_approx())):
		bells.ring(Bells.Volume.SMALL)
	if not airborne and not _travel_reported and not velocity.is_zero_approx():
		_travel_reported = true
		voluntary_action.emit()
		action_reported.emit("你挪动了身体", &"scoot")
	spend_stamina(landed_cost, not airborne, airborne)
	if airborne and landed_cost > 0.0:
		pleasure.gain(body.landing_stimulus())
	if movement_locked:
		return
	if airborne:
		var supported := has_back_support()
		_hop_supported = _hop_supported or supported
		if supported:
			balance.clear()
		marker.queue_redraw()
		var steady := _hop_sprinting and build.skill(&"stride") >= 3
		if stamina <= 0.0 and not supported and not steady and landed_cost > 0.0:
			_lose_balance()
			return
		if not steady and not step.active and landed_cost > 0.0 and not _hop_supported and not (bed and bed.transferring):
			if _add_fall_gain(true):
				_interrupt_movement()
				return
	if not step.active:
		if _pending_posture >= 0:
			set_posture(_pending_posture as Posture)
			_pending_posture = -1
		if airborne:
			gait_changed.emit()

func take_dive_impact() -> void:
	if balance.checking() or has_back_support(): return
	if balance.accumulate(fall_baseline(),fall_limit(),1.0,fall_limit()*0.2):
		_interrupt_movement()

func _add_fall_gain(moving := false) -> bool:
	var fall_dex := dexterity if build.points.y >= 10 else current_dexterity
	var leg := body.leg_grade()
	var raw := FallBalance.raw_load(body.arm_grade, leg, body.impairment_sources, body.forefoot_binding_count, body.fall_factor)
	var gain := FallBalance.BASE_GAIN * (1.0+Terms.factor("floor") if moving else 1.0) * (2.0 if body.wearing_heels else 1.0)
	if prayer_bound:
		gain *= Body.Upper.PRAYER_FALL_FACTOR
	return balance.accumulate(fall_baseline(), fall_limit(), raw, gain * (1.0 - 0.2 * build.skill(&"balance")), leg, fall_dex)

func _can_rest() -> bool:
	return not casting and not posture_just_changed and not techniques.spent_this_tick

func recover_stamina(delta: float) -> void:
	if focus_active:
		if stamina_lock_left > 0.0: return
		delta *= Talents.Skills.FOCUS_RECOVERY[build.skill(&"focus")]
	if on_stool: delta *= SEATED_RECOVERY
	elif bed and bed.on_surface and posture == Posture.SUPINE: delta *= Bed.SUPINE_RECOVERY
	if body.breathless: delta *= 0.6
	if body.collar_charm == Charm.BREATH: delta *= 0.9
	stamina += (BASE_REST_RECOVERY + strength * RECOVERY_PER_STRENGTH) * delta * (1.0 + breathing_bonus()) * (1.0-Terms.factor("rest"))

func _rest(delta: float) -> void:
	_travel_reported = false
	if _can_rest():
		recover_stamina(delta)

func recovering_scoot() -> bool:
	return exhausted and posture in [Posture.SITTING, Posture.SUPINE] and recovery_stage() >= Recovery.CRAWL

func _recover_scooting(delta: float) -> void:
	if _can_rest(): recover_stamina(delta * SCOOT_RECOVERY)

func can_travel() -> bool:
	if hypnosis.still_left > 0.0: return false
	if posture in [Posture.SITTING, Posture.SUPINE]:
		return recovery_stage() >= (Recovery.ACTION if _gripped_move.is_valid() else Recovery.CRAWL)
	return recovery_stage() >= Recovery.ACTIVE

func hop_windup_duration() -> float:
	return HOP_WINDUP * action_time_factor()

func approach_delay() -> float:
	# Only the current gap or windup can extend an empty reach.
	if step.active or not can_travel() or zipper_hook: return 0.0
	if uses_scoot(): return maxf(0.0, step.cooldown)
	if not uses_standing_hop(): return 0.0
	if not (_keyboard_hop_requested(movement_keys()) or _pointer_moves_player() or not movement_stick().is_zero_approx()):
		return 0.0
	var wait := maxf(0.0, step.cooldown)
	if not _hop_chain_started:
		wait += maxf(0.0, hop_windup_duration() - windup_elapsed)
	return wait

func steady_interaction(active: bool) -> void:
	_interaction_axis = Vector2.ZERO
	if not active or zipper_hook or _gripped_move.is_valid(): return
	if not (body.feet_bound or body.arm_grade > 0 or body.leg_impairment > 0 or uses_scoot() or uses_standing_hop()): return
	# Finish any committed step. Suppress only the direction held on approach.
	_cancel_windup()
	pointer_steering = false
	suppress_held_direction()

func suppress_held_direction() -> void:
	var keys := movement_keys()
	_interaction_axis = (movement_stick(true) if keys.is_zero_approx() else keys).normalized()

func _release_interaction_axis() -> void:
	# A release and a fresh push can arrive before the next physics tick.
	if not _interaction_axis.is_zero_approx() and movement_keys().is_zero_approx() and movement_stick(true).is_zero_approx():
		_interaction_axis = Vector2.ZERO

func _prepare_hop(distance: float, move_speed: float, sprinting: bool, alignment: float, delta: float) -> void:
	var cost := _hop_cost(sprinting)
	if recovery_stage() < Recovery.ACTIVE or stamina <= 0.0:
		_cancel_windup()
		return
	if not _hop_chain_started:
		var duration := hop_windup_duration()
		if windup_elapsed == 0.0:
			voluntary_action.emit()
		windup_elapsed = minf(windup_elapsed + delta, duration)
		marker.queue_redraw()
		if not is_equal_approx(windup_elapsed, duration):
			return
	if alignment < 0.985:
		return
	_hop_supported = has_back_support()
	_hop_sprinting = sprinting
	_hop_chain_started = true
	action_reported.emit("你跳了起来", &"hop")
	windup_elapsed = 0.0
	step.begin(Vector2.UP.rotated(_travel_rotation()), distance, HOP_DURATION, hop_distance() / move_speed, cost, false)
	_advance_step(delta)

func _start_scoot(direction: Vector2, distance: float, move_speed: float, cost_per_unit: float, delta: float) -> void:
	if cost_per_unit > 0.0:
		distance = minf(distance, stamina_budget() / cost_per_unit)
	step.begin(direction, distance, SCOOT_DURATION, SCOOT_DISTANCE * travel_factor / move_speed, distance * cost_per_unit, true)
	_advance_step(delta)

func _travel_rotation() -> float:
	return _grip_aim_rotation if _gripped_move.is_valid() else marker.rotation

func _update_motion(delta: float) -> void:
	if _gripped_move.is_valid(): _sample_grip(delta)
	if is_instance_valid(tow_source):
		velocity = Vector2.ZERO
		return
	if capture_arm:
		if not capture_arm.controls.game: _rest(delta)
		return
	velocity = Vector2.ZERO
	if hypnosis.still_left > 0.0:
		_cancel_windup()
		return
	if k9_prone:
		_rest(delta)
		return
	if posture_target >= 0:
		_advance_posture(delta)
		return
	if bed and bed.transferring:
		var intent := movement_keys()
		if reverse_mode and not uses_standing_hop() and intent.y > 0.0:
			intent = Vector2.DOWN.rotated(marker.rotation)
		elif intent.is_zero_approx():
			intent = movement_stick()
		if _pointer_moves_player():
			intent = global_position.direction_to(_pointer_destination())
		bed.advance(self, delta, intent)
		return
	if step.active:
		if recovering_scoot(): _recover_scooting(delta)
		_advance_step(delta)
		return
	var between_steps := step.cooldown > 0.00001
	if between_steps:
		step.advance(self, delta)
	var movement: Dictionary = POSTURE_MOVEMENT[posture]
	var keys := movement_keys()
	var sprinting := not exhausted and not hypnosis.has_effect(&"etiquette") and (Input.is_action_pressed("sprint") or (_touch_sprint and keys.is_zero_approx()))
	var travel_allowed := can_travel()
	var hopping := uses_standing_hop()
	var walking := not hopping and not uses_scoot()
	var posture_speed: float = base_move_speed() * movement.move * (SPRINT_MULTIPLIER if sprinting else 1.0)
	var move_speed := movement_speed(walking, posture_speed)
	if exhausted and not hopping: move_speed *= RECOVERY_PACE
	var turn_limit := deg_to_rad(turn_speed_degrees) * float(movement.turn) * travel_factor * delta
	var stick := movement_stick()
	var steering := movement_stick(true) if hopping and jump_preparation and stick.is_zero_approx() and not zipper_hook else stick
	if not _interaction_axis.is_zero_approx():
		var axis := steering if keys.is_zero_approx() else keys
		if not _pointer_moves_player() and axis.normalized().dot(_interaction_axis) > 0.90:
			_rest(delta)
			return
		_interaction_axis = Vector2.ZERO
	if _drag_goal.is_valid() and (not steering.is_zero_approx() or not keys.is_zero_approx()):
		pointer_steering = false
		_drag_needs_origin = true
		_pending_swivel = 0.0
	elif _pointer_moves_player() and _mouse_swivel.is_valid() and travel_allowed and not is_zero_approx(_pending_swivel):
		var arc := clampf(_pending_swivel, -turn_limit, turn_limit)
		_pivot_grip(arc)
		_pending_swivel -= arc
	var backing := reverse_mode and not hopping and (stick.y > 0.5 if keys.is_zero_approx() else keys.y > 0.0)
	var free_steering := not _gripped_move.is_valid() and not zipper_hook and not casting
	if free_steering and not steering.is_zero_approx():
		steering = _straighten(steering)
	var backward := _grip_reverse_axis
	if backing and backward.is_zero_approx(): backward = Vector2.DOWN.rotated(marker.rotation)
	var input_speed := move_speed * cast_move_factor if walking else move_speed
	if backing and keys.is_zero_approx():
		input_speed *= stick.length()
	var requested := backward * input_speed if backing else _requested_velocity(input_speed, delta, keys, steering)
	if walking and free_steering and travel_allowed:
		var direction := hypnosis.direction(global_position)
		if not direction.is_zero_approx():
			backing = false
			requested = direction * move_speed
	var aiming := not requested.is_zero_approx()
	var alignment := 1.0
	var free_walk := walking and free_steering
	var turn_axis := requested
	# A held mouse aim can turn the caster in place without requesting a step or a hop.
	if not aiming and casting == BOLT and not _gripped_move.is_valid() and not zipper_hook and _bolt_touch_axis.is_zero_approx():
		turn_axis = _bolt_pointer_axis(_bolt_source)
	if not turn_axis.is_zero_approx() and not backing and (travel_allowed or not _gripped_move.is_valid()):
		var target_angle := turn_axis.angle() + PI / 2.0
		var facing := _travel_rotation()
		var turn_step := turn_limit
		if free_walk:
			# Double only the part of the turn that would otherwise leave walking speed at zero.
			var behind := maxf(0.0, absf(angle_difference(facing, target_angle)) - PI * 0.5)
			turn_step += minf(turn_step, behind * 0.5)
		var heading := rotate_toward(facing, target_angle, turn_step)
		if _gripped_move.is_valid():
			_grip_aim_rotation = heading
			if not (_pointer_moves_player() and _drag_goal.is_valid()):
				var turn := rotate_toward(marker.rotation, target_angle, turn_limit)
				_pivot_grip(angle_difference(marker.rotation, turn))
		else:
			var at := marker.turn_center(posture, global_rotation + heading, aiming and travel_allowed and not zipper_hook)
			if at != Vector2.INF and support_allows_pose(at, global_rotation + heading, posture):
				if travel_allowed and not is_zero_approx(angle_difference(marker.rotation, heading)):
					voluntary_action.emit()
				global_position = at
				marker.rotation = heading
				marker.force_update_transform()
				if not aiming:
					bolt_front = Vector2.UP.rotated(marker.global_rotation)
			heading = marker.rotation
		alignment = cos(angle_difference(heading, target_angle))

	# Turning to look around cannot move a handle or end defeat protection.
	if not travel_allowed and not (zipper_hook and recovery_stage() >= Recovery.CRAWL):
		_cancel_windup()
		_rest(delta)
		return
	# A caught zipper keeps steering and posture live, but owns all travel.
	if zipper_hook:
		_cancel_windup()
		if not aiming:
			_rest(delta)
		else:
			zipper_hook.pull(requested / move_speed, delta)
		return
	var pointer_active := not backing and _pointer_moves_player()
	var input_amount := requested.length() / move_speed
	if hopping:
		var keyboard_hop := _keyboard_hop_requested(keys)
		if not stick.is_zero_approx() and not keyboard_hop and not pointer_active:
			_stick_grace_left = 0.15
		elif not keyboard_hop and not pointer_active and _stick_grace_left > 0.0 and (windup_elapsed > 0.0 or _hop_chain_started):
			# Preserve aim while the stick passes through neutral.
			_stick_grace_left = maxf(0.0, _stick_grace_left - delta)
			return
		else:
			_stick_grace_left = 0.0
		var wants_jump := aiming and (keyboard_hop or pointer_active or not stick.is_zero_approx())
		if not wants_jump:
			_cancel_windup()
			if not between_steps:
				_rest(delta)
		elif not between_steps:
			var distance := hop_distance() * input_amount
			if pointer_active:
				distance = minf(distance, global_position.distance_to(_pointer_destination()))
			_prepare_hop(distance, move_speed, sprinting, alignment, delta)
		return

	_cancel_windup()
	if not aiming:
		_rest(delta)
		return
	# Pay per step, recover per tick (including the interval between scoots).
	var assisted := recovering_scoot()
	if assisted: _recover_scooting(delta)
	if between_steps and not walking:
		return
	var drain: float = (movement.drain + (SPRINT_EXTRA_DRAIN * sprint_cost_factor() if sprinting else 0.0)) * move_cost_factor
	if not walking:
		if alignment >= 0.985:
			# Normalize full input after the Vector2 round trip so two full steps
			# reach an exact stamina threshold even with a fractional move speed.
			var distance := SCOOT_DISTANCE * travel_factor * (1.0 if is_equal_approx(input_amount, 1.0) else input_amount)
			if pointer_active:
				distance = minf(distance, global_position.distance_to(_pointer_destination()))
			var direction := backward if backing else Vector2.UP.rotated(_travel_rotation())
			# Slowing the next scoot must not bill its cooldown as movement.
			_start_scoot(direction, distance, move_speed, 0.0 if assisted else drain / (posture_speed * travel_factor), delta)
		return

	var forward := clampf(alignment, 0.0, 1.0)
	# Bring up the first few strides of a corner without changing facing or top speed.
	velocity = requested * (forward * (2.0 - forward) if free_walk else forward)
	var cost_per_unit := drain / move_speed
	if cost_per_unit > 0.0:
		velocity = velocity.limit_length(stamina_budget() / (cost_per_unit * delta))
	velocity *= door_motion_factor(velocity * delta)
	var start := global_position
	var planned_distance := velocity.length() * delta
	perform_motion(velocity * delta, true)
	var actual := global_position - start
	if not _travel_reported and not actual.is_zero_approx():
		_travel_reported = true
		voluntary_action.emit()
		action_reported.emit("你迈开了步子", &"walk")
	# Collision recovery at a stationary wall can move the body by a few thousandths.
	var walked_distance := actual.length()
	if walked_distance > 0.01:
		walked.emit(walked_distance, delta)
		bells.walk(walked_distance, sprinting, delta)
		_monitor_run(walked_distance, sprinting, delta)
	if _gripped_move.is_valid():
		velocity = actual / delta
	if cost_per_unit > 0.0:
		spend_stamina(minf(planned_distance, walked_distance) * cost_per_unit, true)
	elif posture == Posture.STANDING and not sprinting and _can_rest():
		recover_stamina(delta * maxf(0.0, 1.0 - 0.1 * body.worn_restraints))
