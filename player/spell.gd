extends Resource

enum Method { NONE = 0, MOUTH = 1, HANDS = 2, BOTH = 3, FREE = 4 }
enum Effect { PERCEPTION, UNLOCK, BOLT, MUSCLE, DECOY, INVISIBLE, CALM, BURST, BLADE, TELEPORT, DAZZLE, BLINK }
enum Result { SUCCESS, FAILED, NO_METHOD, NO_MANA, INTERRUPTED, STARTED, NO_TARGET }

# Each spell's .tres is the only place its data is written.
# Saves store this id. Never rename it after release. The file itself may move.
@export var id := ""
@export_flags("口部", "手部") var conditions := 0
@export var require_both := false
@export_range(0.0, 100.0, 0.5) var mana_cost := 0.0
# Zero keeps the usual mana-based chant time.
@export var base_cast_seconds := 0.0
@export_range(0, 10) var slot_cost := 0
@export var effect := Effect.PERCEPTION
@export_range(0.0, 240.0, 0.1) var cooldown := 0.0
# Filled only when the cooldown starts after the effect ends. It names that moment before "冷却".
@export var cooldown_after := ""
# Casts at once, with no chant.
@export var instant := false

@export_group("Text")
# Write numbers as {field}. text() fills them from the fields below.
@export_multiline var hint := ""
# Shorter form for the spell bar. Empty means the hint is short enough.
@export_multiline var brief := ""
# Shown in the status strip while the effect lasts. Empty means the spell leaves no status.
@export var status_text := ""
# Set for spells that wait for a point on the map.
@export var aim_prompt := ""

@export_group("Presentation")
# A name in command_face.gd Glyphs, or empty when the spell has its own artwork.
@export var symbol: StringName
@export var artwork: Texture2D
@export var sound: AudioStream
# Recording folder of the incantation. Empty keeps the common chant only.
@export var voice: StringName
@export var tint := Color.WHITE

@export_group("Numbers")
@export var duration := 0.0
# In metres.
@export var reach := 0.0
# Advanced unlock prices use the exposed lock's distance at cast start.
@export var remote_factor := 0.0
@export var remote_per_metre := 0.0
@export var uses := 0
@export var damage := 0
# Added to strength and dexterity.
@export var bonus := 0
# Fraction of pleasure left when the effect ends.
@export var cleanse_per_point := 0
@export var retain := 0.0
# One entry per consecutive hit. The last one is zero, which means immune.
@export var stun_seconds: Array[float] = []
@export var resist_seconds := 0.0
# A full charge lasts this many quick casts at the same casting speed.
@export var charge_casts := 0.0
@export var charge_multiplier := 1
# Chance to stray per blindfold level.
@export var blind_deviation := 0.0
const CHANT_MOVE_FACTOR := 0.6

# Older saves hold the file path, such as res://player/blink_spell.tres. Both forms give the same id.
static func id_of(saved: String) -> String:
	return saved.get_file().get_basename()

static func number_text(number: float) -> String:
	return String.num(number).trim_suffix(".0")

# Templates with fields may have their own translation. Finished sentences are left for the control to translate.
# Values replace or extend the spell's own numbers, for example when a skill changes them.
func text(template: String, values := {}) -> String:
	var stuns := stun_seconds.filter(func(seconds): return seconds > 0.0).map(func(seconds): return String(TranslationServer.translate("%s 秒")) % number_text(seconds))
	var filled := {"cleanse_per_point":cleanse_per_point, "duration": number_text(duration), "reach": number_text(reach), "uses": uses, "bonus": bonus, "retain": roundi(retain * 100),
		"mana_cost": number_text(mana_cost), "remote_factor": number_text(remote_factor), "remote_per_metre": number_text(remote_per_metre),
		"resist_seconds": number_text(resist_seconds), "stuns": String(TranslationServer.translate("、")).join(stuns)}
	filled.merge(values, true)
	return String(TranslationServer.translate(template)).format(filled) if "{" in template else template

func required_parts_text() -> String:
	if require_both: return "口部和手部"
	return ["不限", "口部", "手部", "口部或手部"][conditions]

func part_chance(method: Method, body: Node) -> float:
	if conditions == 0 and not require_both:
		return 1.0 if method == Method.FREE else 0.0
	if method not in [Method.MOUTH, Method.HANDS] or (conditions & method) == 0:
		return 0.0
	if method == Method.HANDS:
		return 0.0 if body.palm_finger_count != 0 and not body.can_cast_with_toes else 1.0
	var gag = body.effective_gag()
	return gag.gag_cast_chance() if gag else 1.0

static func pleasure_penalty(pleasure_fraction: float) -> float:
	return 2.0 * maxf(0.0, pleasure_fraction - 0.5)

func success_chance(method: Method, body: Node, pleasure_fraction := 0.0) -> float:
	var base: float
	if require_both:
		if method != Method.BOTH: return 0.0
		# One roll for both parts, including any shared equipment penalty.
		base = minf(part_chance(Method.HANDS, body), part_chance(Method.MOUTH, body))
	else:
		base = part_chance(method, body)
	return maxf(0.0, base - pleasure_penalty(pleasure_fraction))

func best_method(body: Node) -> Method:
	if require_both:
		return Method.BOTH if success_chance(Method.BOTH, body) > 0.0 else Method.NONE
	if conditions == 0: return Method.FREE
	var hands := part_chance(Method.HANDS, body)
	var mouth := part_chance(Method.MOUTH, body)
	if hands > 0.0 and hands >= mouth:
		return Method.HANDS
	return Method.MOUTH if mouth > 0.0 else Method.NONE
