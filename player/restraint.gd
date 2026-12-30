extends RefCounted

const Terms := preload("res://factory/terms.gd")

const SensitiveEquipment := preload("res://player/sensitive_equipment.gd")
const Upper := preload("res://player/upper_rope_set.gd")
enum Kind { BELT, FINE_BELT, BALL_GAG, BLINDFOLD, CROTCH_BELT, HANDCUFFS, HARNESS_GAG, COLLAR, LEATHER_ANKLE_CUFFS, TOE_CUFFS, HIGH_HEELS, ARMBINDER, SHOULDER_STRAP, REINFORCED_ARMBINDER, REINFORCEMENT_BELT, LATEX_SUIT, BIT_GAG, VIBRATION_RING, ROPE, FINE_ROPE, VIBRATION_EGG, FINGER_CUFFS, SHORT_ANKLE_SHACKLES, ANKLE_SHACKLES, UPPER_ROPE, TENSION_RING, TAPE_SEPARATE, TAPE_TOGETHER, CROTCH_ROPE, GARTER, CLOTH_GAG, CHASTITY_BELT, WAND, BEADS, X_GAG, OPENER, MUZZLE, CLOTH_WAD, MOUTH_PLUG, PLUG_CORE, BELL_RING, LATEX_SUIT_II, INSERT_WAND, JACKET, JACKET_BAND, BELL_COLLAR, ANAL_HOOK, PRAYER_ARMBINDER, ANKLE_STOCKS, PRAYER_BAG, K9_FRONT, K9_HIND, K9_TAIL, SHOCK_COLLAR }
const K9Plus = preload("res://mods/k9/plus.gd")
const K9Catalog = preload("res://mods/k9/catalog.gd")
const K9_IDS := {Kind.K9_FRONT: K9Catalog.FRONT, Kind.K9_HIND: K9Catalog.HIND, Kind.K9_TAIL: K9Catalog.TAIL}
var k9_spec := ""
# Neutral points on the 1488 x 2208 raised-leg canvas, including its 28 px border.
const FOOT_HOOKS := {
	&"toes": {"profile": &"foot", "back": false, "anchor": Vector2(1232,125), "radius": 16.0},
	&"sole": {"profile": &"foot", "back": false, "anchor": Vector2(1166,272), "radius": 20.0},
}
const JACKET_WRIST := &"armbinder"
const PRAYER_BAGS := [Kind.PRAYER_ARMBINDER, Kind.PRAYER_BAG]
const REINFORCED_SLEEVES := [Kind.REINFORCED_ARMBINDER] + PRAYER_BAGS
const SLEEVES := [Kind.ARMBINDER] + REINFORCED_SLEEVES
const JACKET_UPPER := &"armbinder_upper_band"
const JACKET_PARTS := [Kind.JACKET, Kind.JACKET_BAND]
const JACKET_PINS := [Vector2(217,485),Vector2(414,483),Vector2(185,613),Vector2(474,594)]
const SLEEVE_BANDS := {
	JACKET_UPPER: {"profile": &"upper_arm", "back": true, "anchor": Vector2(695,956), "radius": 20.0},
	&"armbinder_wrist_band": {"profile": &"forearm", "back": true, "anchor": Vector2(759,1581), "radius": 18.0},
}
const ARM_HOOKS := [&"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm", &"wrist", Upper.WRIST_SLOT]
# Source coordinates before the title artwork is flipped. Both wrist slots share one point.
const ARM_LEATHER := [Vector2(874,1040), Vector2(848,1210), Vector2(842,1375), Vector2(849,1572), Vector2(837,1680)]
const ARM_ROPE := [
	[Vector2(408,638), Vector2(433,743), Vector2.ZERO, Vector2(588,890), Vector2(565,823)],
	[Vector2(423,724), Vector2(429,888), Vector2(559,967), Vector2(551,1068), Vector2(546,1192)],
	[Vector2(340,743), Vector2(362,894), Vector2(616,936), Vector2(526,843), Vector2(548,772)],
]
const LEG_HOOKS := {
	&"thigh_root": Vector2(331,1255),
	&"mid_thigh": Vector2(331,1389),
	&"above_knee": Vector2(331,1532),
	&"below_knee": Vector2(331,1739),
	&"mid_calf": Vector2(331,1868),
}
const FACE_HOOKS := [&"mouth", &"muzzle", &"eyes"]
const FACE_PINS := {
	Kind.BALL_GAG: Vector2(274,372), Kind.HARNESS_GAG: Vector2(274,372),
	Kind.BIT_GAG: Vector2(277,376), Kind.CLOTH_GAG: Vector2(285,364),
	Kind.X_GAG: Vector2(307,357), Kind.OPENER: Vector2(274,371),
	Kind.MOUTH_PLUG: Vector2(337,381), Kind.MUZZLE: Vector2(274,374),
	Kind.BLINDFOLD: Vector2(433,314),
}
const HOOK_ASSISTS := [JACKET_WRIST, JACKET_UPPER, &"toes", &"sole"] + Upper.SHOULDERS + [&"armbinder_wrist_band", &"thigh_root", &"mid_thigh", &"above_knee", &"below_knee", &"mid_calf"] + ARM_HOOKS + FACE_HOOKS
const TAPE_HANDS := [&"tape_left", &"tape_right"]
const TAPE_OUTER := &"tape_together"
const TAPE_SLOTS := TAPE_HANDS + [TAPE_OUTER]
const TAPE_KINDS := [Kind.TAPE_SEPARATE, Kind.TAPE_TOGETHER]
const PALM_AND_FINGERS := [&"palm", &"fingers"]
const SUIT_HANDS := [&"wrist", Upper.WRIST_SLOT] + PALM_AND_FINGERS + TAPE_SLOTS
const CHEST_SLOTS := [&"nipples", &"nipples_outer"]
const PASSIVE_RINGS := [Kind.TENSION_RING, Kind.BELL_RING]
const RINGS := [Kind.TENSION_RING, Kind.VIBRATION_RING, Kind.BELL_RING]
const BELL_PULL := {3:0.3, 4:0.5}
enum Family { OTHER, LEATHER, CUFF, COLLAR, ROPE }
enum State { TIGHT, FITTED, LOOSE, FAILING }
enum Method { STRUGGLE, SLIP, UNTIE, CUT, OIL, KEY, PICK }
const TAPE_METHODS := [Method.STRUGGLE, Method.CUT]
const CHEST_ROPE_METHODS := [Method.CUT, Method.UNTIE]
const STATE_NAMES := ["紧勒", "贴身", "松脱", "即将失效"]
const LIGHT_GAGS := [Kind.BIT_GAG, Kind.CLOTH_GAG, Kind.X_GAG]
const MOUTH_KINDS := [Kind.BALL_GAG, Kind.HARNESS_GAG, Kind.OPENER, Kind.CLOTH_WAD, Kind.MOUTH_PLUG] + LIGHT_GAGS
const BIT_GAG_PENALTY_PERCENT := 20
const METAL_CUFF_DURABILITY := 999.0
const SHACKLES := [Kind.HANDCUFFS, Kind.FINGER_CUFFS, Kind.SHORT_ANKLE_SHACKLES, Kind.ANKLE_SHACKLES, Kind.ANKLE_STOCKS]
# For the metal detector. Unlike SHACKLES, includes toe cuffs and leaves out the wooden stocks.
const METAL_CUFFS := [Kind.HANDCUFFS, Kind.FINGER_CUFFS, Kind.SHORT_ANKLE_SHACKLES, Kind.ANKLE_SHACKLES, Kind.TOE_CUFFS]
const HEAVY_SHACKLES := [Kind.HANDCUFFS, Kind.SHORT_ANKLE_SHACKLES, Kind.ANKLE_SHACKLES]
const CUFFS_BY_SLOT := {
	&"wrist": [Kind.HANDCUFFS],
	&"fingers": [Kind.FINGER_CUFFS],
	&"ankle": [Kind.LEATHER_ANKLE_CUFFS, Kind.SHORT_ANKLE_SHACKLES, Kind.ANKLE_SHACKLES, Kind.ANKLE_STOCKS],
	&"toes": [Kind.TOE_CUFFS],
}
const BELT_GRADES := ["普通", "高级", "强化"]
const BELT_NAMES := {Kind.BELT: "拘束皮带", Kind.FINE_BELT: "细拘束皮带"}
const ACCESSORY_NAMES := {Kind.CROTCH_BELT: "股间皮带", Kind.COLLAR: "皮革项圈", Kind.BELL_COLLAR: "铃铛项圈", Kind.SHOCK_COLLAR: "电击项圈"}
const ROPE_NAMES := {Kind.ROPE: "拘束绳", Kind.FINE_ROPE: "细拘束绳", Kind.UPPER_ROPE: "上身绳缚", Kind.CROTCH_ROPE: "股绳"}
const CROTCH_KINDS := [Kind.CROTCH_BELT, Kind.CROTCH_ROPE]
const ChastityGear := preload("res://items/chastity_belt.tres")
const CHASTITY := &"chastity_front"
const CHASTITY_BACK := &"chastity_back"
const CrotchGear := preload("res://items/crotch_belt.tres")
const Motor := preload("res://player/vibration/motor.gd")
const ShockCollar := preload("res://player/shock_collar.gd")
const BEADS := &"anus_inner"
const PULL_KINDS := [Kind.BEADS, Kind.ANAL_HOOK]
const BEAD_SIZES := {
	2: {"label":"小型","strength":7,"gain":3,"pulse":1.0},
	3: {"label":"中型","strength":10,"gain":5,"pulse":1.5},
	4: {"label":"大型","strength":13,"gain":7,"pulse":2.0},
}
const PLUG_CORE := &"plug_core"
const MUZZLE := &"muzzle"
const MUZZLE_STRUGGLE := [0.0, 0.25, 0.5, 0.75]
const INSERT := &"vagina_inner"
const INSERT_PULL := [0.0, 0.50, 0.65, 0.80]
const WAND := &"wand"
const EGG_SLOTS := [&"egg_1", &"egg_2", &"egg_3"]
const EGG_SITES := {&"anus_inner":"后庭内", &"vagina_inner":"小穴内"}
var egg_site := &""
const RING_RELEASE_GAIN := {Kind.TENSION_RING: 2.0, Kind.BELL_RING: 2.0, Kind.VIBRATION_RING: Motor.RELEASE_GAIN}
var motor: Motor
var shock: ShockCollar
const ACCESSORIES:= RINGS + [Kind.VIBRATION_EGG, Kind.K9_TAIL, Kind.GARTER, Kind.WAND, Kind.INSERT_WAND] + PULL_KINDS
var is_accessory: bool:
	get: return kind in ACCESSORIES
const TYPES := {
	Kind.K9_FRONT: {"name": "K9 前爪套", "level": 4, "maximum": 350.0, "family": Family.LEATHER},
	Kind.K9_HIND: {"name": "K9 后爪套", "level": 4, "maximum": 350.0, "family": Family.LEATHER},
	Kind.K9_TAIL: {"name": "K9 尾巴", "level": 2, "maximum": 1.0, "ordinary_lock": false},
	Kind.ANAL_HOOK: {"name":"肛钩", "level":3, "maximum":100.0, "ordinary_lock":false},
	Kind.BEADS: {"name":"拉珠", "level":3, "maximum":100.0, "ordinary_lock":false},
	Kind.INSERT_WAND: {"name":"插入式震动棒", "level":4, "maximum":1.0, "ordinary_lock":false},
	Kind.WAND: {"name":"震动棒", "level":3, "maximum":1.0, "ordinary_lock":false},
	Kind.GARTER: {"name":"腿环", "level":2, "maximum":1.0, "ordinary_lock":false},
	Kind.TAPE_SEPARATE: {"name": "胶带·分别包裹", "level": 2, "maximum": 36.0, "ordinary_lock": false},
	Kind.TAPE_TOGETHER: {"name": "胶带·全部包裹", "level": 2, "maximum": 36.0, "ordinary_lock": false},
	Kind.VIBRATION_EGG: {"name":"跳蛋", "level":2, "maximum":1.0, "ordinary_lock":false},
	Kind.BELL_RING: {"name":"铃铛乳环", "level":3, "maximum":1.0, "ordinary_lock":false},
	Kind.TENSION_RING: {"name":"乳环", "level":2, "maximum":1.0, "ordinary_lock":false},
	Kind.VIBRATION_RING: {"name":"震动乳环", "level":2, "maximum":1.0, "ordinary_lock":false},
	Kind.LATEX_SUIT_II: {"name":"乳胶全身拘束衣Ⅱ型", "level":5, "maximum":999.0, "ordinary_lock":false},
	Kind.LATEX_SUIT: {"name": "乳胶全身拘束衣", "level": 5, "maximum": 999.0},
	Kind.BELT: {"name": BELT_GRADES[0] + BELT_NAMES[Kind.BELT], "family": Family.LEATHER, "level": 2, "maximum": 60.0},
	Kind.FINE_BELT: {"name": BELT_GRADES[0] + BELT_NAMES[Kind.FINE_BELT], "family": Family.LEATHER, "level": 2, "maximum": 36.0},
	Kind.ROPE: {"name": BELT_GRADES[0] + ROPE_NAMES[Kind.ROPE], "family": Family.ROPE, "level": 2, "maximum": 60.0},
	Kind.UPPER_ROPE: {"name": BELT_GRADES[0] + ROPE_NAMES[Kind.UPPER_ROPE], "family": Family.ROPE, "level": 2, "maximum": 60.0},
	Kind.FINE_ROPE: {"name": BELT_GRADES[0] + ROPE_NAMES[Kind.FINE_ROPE], "family": Family.ROPE, "level": 2, "maximum": 36.0},
	Kind.CLOTH_GAG: {"name": "白布口塞", "level": 1, "maximum": 30.0},
	Kind.MOUTH_PLUG: {"name": "口栓", "level": 3, "maximum": 60.0},
	Kind.PLUG_CORE: {"name": "口栓内件", "level": 3, "maximum": 24.0, "ordinary_lock": false},
	Kind.CLOTH_WAD: {"name": "布团", "level": 2, "maximum": 45.0},
	Kind.MUZZLE: {"name": "口套", "level": 3, "maximum": 60.0},
	Kind.X_GAG: {"name": "X形胶带堵嘴", "level": 1, "maximum": 30.0},
	Kind.OPENER: {"name": "开口器", "level": 3, "maximum": 45.0},
	Kind.BIT_GAG: {"name": "口衔", "level": 1, "maximum": 30.0},
	Kind.BALL_GAG: {"name": "普通口球", "dildo_name": "普通假阳具口球", "level": 2, "maximum": 45.0},
	Kind.BLINDFOLD: {"name": "皮革眼罩", "family": Family.LEATHER, "level": 2, "maximum": 60.0},
	Kind.CROTCH_ROPE: {"name": BELT_GRADES[0] + ROPE_NAMES[Kind.CROTCH_ROPE], "family": Family.ROPE, "level": 2, "maximum": 60.0, "gear": CrotchGear},
	Kind.CROTCH_BELT: {"name": BELT_GRADES[0] + ACCESSORY_NAMES[Kind.CROTCH_BELT], "family": Family.LEATHER, "ordinary_lock": true, "level": 2, "maximum": 60.0, "gear": CrotchGear},
	Kind.CHASTITY_BELT: {"name": "贞操带", "family": Family.CUFF, "ordinary_lock": true, "level": 2, "maximum": METAL_CUFF_DURABILITY, "gear": ChastityGear},
	Kind.FINGER_CUFFS: {"name": "手指铐", "family": Family.CUFF, "level": 0, "maximum": METAL_CUFF_DURABILITY},
	Kind.SHORT_ANKLE_SHACKLES: {"name": "踝短镣", "family": Family.CUFF, "level": 0, "maximum": METAL_CUFF_DURABILITY},
	Kind.ANKLE_STOCKS: {"name": "木枷", "family": Family.CUFF, "level": 0, "maximum": METAL_CUFF_DURABILITY},
	Kind.ANKLE_SHACKLES: {"name": "踝镣铐", "family": Family.CUFF, "level": 0, "maximum": METAL_CUFF_DURABILITY},
	Kind.HANDCUFFS: {"name": "手铐", "family": Family.CUFF, "level": 0, "maximum": METAL_CUFF_DURABILITY},
	Kind.JACKET: {"name": "拘束衣", "family": Family.LEATHER, "level": 4, "maximum": 240.0},
	Kind.JACKET_BAND: {"name": "加固皮带", "family": Family.LEATHER, "level": 4, "maximum": 180.0},
	Kind.ARMBINDER: {"name": "单手套", "family": Family.LEATHER, "level": 3, "maximum": 180.0},
	Kind.PRAYER_BAG: {"name": "背祷拘束袋", "family": Family.LEATHER, "level": 3, "maximum": 180.0},
	Kind.PRAYER_ARMBINDER: {"name": "背祷式单手套", "family": Family.LEATHER, "level": 3, "maximum": 180.0},
	Kind.REINFORCED_ARMBINDER: {"name": "加固单手套", "family": Family.LEATHER, "level": 3, "maximum": 180.0},
	Kind.REINFORCEMENT_BELT: {"name": "加固拘束皮带", "family": Family.LEATHER, "level": 3, "maximum": 60.0},
	Kind.SHOULDER_STRAP: {"name": "单手套肩带", "family": Family.LEATHER, "level": 2, "maximum": 45.0},
	Kind.HIGH_HEELS: {"name": "高跟鞋", "level": 2, "maximum": 60.0},
	Kind.TOE_CUFFS: {"name": "趾铐", "family": Family.CUFF, "level": 0, "maximum": METAL_CUFF_DURABILITY},
	Kind.HARNESS_GAG: {"name": "马具口球", "dildo_name": "马具假阳具口球", "level": 3, "maximum": 60.0},
	Kind.BELL_COLLAR: {"name": BELT_GRADES[0] + ACCESSORY_NAMES[Kind.BELL_COLLAR], "family": Family.COLLAR, "level": 2, "maximum": 60.0},
	Kind.SHOCK_COLLAR: {"name": BELT_GRADES[0] + ACCESSORY_NAMES[Kind.SHOCK_COLLAR], "family": Family.COLLAR, "level": 2, "maximum": 60.0},
	Kind.COLLAR: {"name": BELT_GRADES[0] + ACCESSORY_NAMES[Kind.COLLAR], "family": Family.COLLAR, "level": 2, "maximum": 60.0},
	Kind.LEATHER_ANKLE_CUFFS: {"name": "皮革踝铐", "family": Family.LEATHER, "level": 2, "maximum": 90.0},
}
const SLIP_BASE_THRESHOLD := 0.50
const SLIP_THRESHOLD_PER_DEX := 0.04
const SLIP_PROGRESS_BONUS := 1.0
const WET_SECONDS := 60.0
const WET_SLIP_PENALTY := 0.08
const WET_UNTIE_FACTOR := 1.25
enum Charm { NONE, TIGHTEN, MANA, BREATH, GUARD, TRACK, MOTION, COST, SENSE, ALARM }
const CHARM_TEXT := [
	"", "自动收紧 · 每 60 秒恢复 5 耐久，最多至贴身",
	"魔力抑制 · 自然回魔 −15%", "呼吸限制 · 体力恢复 −10%",
	"防拆术式 · 切割效果 −15%", "追踪定位 · 每 60 秒向附近巡逻员报告位置",
	"动作监测 · 奔跑时发出近距离声响", "魔力干扰 · 施法消耗 +10%",
	"拘束感应 · 每解除一件其他拘束具恢复 5 耐久，最多至贴身",
	"逃脱警报 · 取下或切断时发出中等响声",
]
const CHARM_CHANCE := {2:25, 3:50, 4:80}
var charm := Charm.NONE
var charm_elapsed := 0.0

static func charm_limit(grade: int) -> int:
	return Charm.GUARD if grade == 2 else Charm.ALARM

func roll_charm(rng: RandomNumberGenerator) -> void:
	if rng.randi_range(0,99) < CHARM_CHANCE.get(level,0):
		charm = rng.randi_range(1,charm_limit(level)) as Charm

func set_belt_grade(black: bool, blue: bool) -> void:
	advanced = black
	navy = blue
	if charm > charm_limit(level):
		charm = Charm.NONE
		charm_elapsed = 0.0

const COLLAR_STAMINA_FACTORS := [1.25, 1.10, 1.0, 1.0]
const STRUGGLE_SCALE := 2.0
const LOCK_BREAK_STRENGTH := 10
const MAX_TIGHTEN_RATIO := 2.0
const FITTED_RATIO := 0.75
const LOOSE_RATIO := 0.50
const MAX_LEVEL := 5
const ADVANCED_BELT_LEVEL := 3

var kind: Kind
var is_tape: bool:
	get: return kind in TAPE_KINDS
var is_chest_rope := false:
	set(value):
		is_chest_rope = value and kind == Kind.ROPE
		if is_chest_rope:
			slip_max_durability = 0.0
			slip_durability = 0.0
			oiled_slips = 0
static func sleeve_back(sleeve_kind: int) -> int:
	return Upper.Back.PRAYER if sleeve_kind == Kind.PRAYER_BAG else Upper.Back.STRAIGHT

var bag_strap := false
# Only a refitted leather bag needs to remember wear on an already exposed sleeve.
var liner: RefCounted
var upper_rope: Upper
var is_sleeve: bool:
	get: return kind in SLEEVES
var reinforcements: Array = []
var navy := false:
	set(value):
		navy = value and supports_advanced_belt(kind)
		if shock: shock.set_level(level)
var advanced := false:
	set(value):
		advanced = value and supports_advanced_belt(kind)
		if shock: shock.set_level(level)
var dildo_gag := false
# Reconstructed from the independently saved core when the equipment set is refreshed.
var plug_open := false
var deep_gag: bool:
	get: return kind == Kind.LATEX_SUIT_II or dildo_gag or (kind == Kind.MOUTH_PLUG and not plug_open)
var leaking := false

func puncture() -> bool:
	if kind != Kind.LATEX_SUIT_II or leaking: return false
	leaking = true
	durability = original_durability * FITTED_RATIO
	return true

var display_name: String:
	get:
		if not k9_spec.is_empty(): return TYPES[kind].name + K9Catalog.PAWS[k9_spec].suffix
		if bag_strap: return "背祷拘束袋肩带"
		if leaking: return "漏气的拘束衣"
		if kind == Kind.BEADS: return BEAD_SIZES[level].label + TYPES[kind].name
		if upper_rope:
			return BELT_GRADES[level - 2] + Upper.FRONT_LABELS[upper_rope.front] + "＋" + Upper.BACK_LABELS[upper_rope.back]
		if BELT_NAMES.has(kind) or ROPE_NAMES.has(kind) or ACCESSORY_NAMES.has(kind):
			return belt_name(kind, level == ADVANCED_BELT_LEVEL, level == 4, CHEST_SLOTS[0] if is_chest_rope else &"")
		if navy or advanced: return belt_name(kind, advanced, navy)
		return TYPES[kind].dildo_name if dildo_gag else TYPES[kind].name
var gear: SensitiveEquipment
# The contact profile is independent of the sleeve's normal tool reach.
const SLEEVE_ZIP := {"profile": &"sleeve_zip", "back": true, "anchor": Vector2(762, 1067), "radius": 20.0, "blocker": &"armbinder_upper_band"}
const SUIT_FRONT := &"suit"
const SUIT_BACK := &"suit_back"
const SUIT_ZIPS := {
	SUIT_FRONT: {"profile": &"neck_front", "back": false, "anchor": Vector2(331, 463), "radius": 32.0},
	SUIT_BACK: {"profile": &"neck_back", "back": true, "anchor": Vector2(784, 879), "radius": 40.0},
}
const ZIPPERS := {Kind.LATEX_SUIT: SUIT_ZIPS, Kind.ARMBINDER: SLEEVE_ZIP, Kind.REINFORCED_ARMBINDER: SLEEVE_ZIP}
const STRAP_ANCHORS := {&"shoulder_left": Vector2(615, 655), &"shoulder_right": Vector2(886, 649)}
# Source pixels, in anatomical left/right order. The front view reverses screen sides.
const FRONT_STRAPS := [Vector2(456, 500), Vector2(207, 500)]
const FRONT_ROPES := [
	[Vector2(420, 497), Vector2(238, 500)],
	[Vector2(391, 499), Vector2(263, 504)],
]
const REAR_ROPES := [
	[Vector2(520, 505), Vector2(659, 550)],
	[Vector2(540, 520), Vector2(688, 553)],
	[Vector2(443, 550), Vector2(663, 582)],
]
var zipper_open := false
var upper_band := false
var assist_hook: Node2D
var hook_assisted: bool:
	get: return is_instance_valid(assist_hook)

var suit_locks := 0

# Both zipper contacts address the same garment. A lock only blocks its own slider.
static func zipper_label(slot: StringName) -> String:
	if slot == SUIT_FRONT: return "前颈拉链"
	if slot == SUIT_BACK: return "后颈拉链"
	return "单手套拉链"

# Individual results describe just the affected piece, not its entire set.
func target_name(slot: StringName, site: String) -> String:
	if upper_rope and slot != &"":
		if slot in Upper.SHOULDERS: return site + "绳"
		if slot == Upper.WRIST_SLOT: return "腕绳"
		return site + "的绳索"
	if kind == Kind.TAPE_SEPARATE: return site + "的胶带"
	if kind == Kind.TAPE_TOGETHER: return "缠住双手的胶带"
	if kind == Kind.SHOULDER_STRAP: return site + "带"
	if kind == Kind.REINFORCEMENT_BELT: return site
	return display_name

func locked_at(slot: StringName) -> bool:
	if kind != Kind.LATEX_SUIT: return has_lock
	return (suit_locks & (2 if slot == SUIT_BACK else 1)) != 0

func set_locked_at(slot: StringName, locked: bool) -> void:
	if kind != Kind.LATEX_SUIT:
		has_lock = locked
		return
	var bit := 2 if slot == SUIT_BACK else 1
	suit_locks = (suit_locks | bit) if locked else (suit_locks & ~bit)

func can_unzip(slot: StringName = SUIT_FRONT) -> bool:
	if kind == Kind.LATEX_SUIT:
		return SUIT_ZIPS.has(slot) and not locked_at(slot)
	return ZIPPERS.has(kind) and not has_lock and not zipper_open

func hook_target(slot: StringName, rear := true) -> Dictionary:
	if k9_spec == K9Catalog.PLUS: return K9Plus.target(slot)
	if kind == Kind.JACKET_BAND:
		return {"profile": &"upper_arm", "back": false, "anchor": JACKET_PINS[0], "anchors": JACKET_PINS, "radius": 16.0}
	if kind == Kind.JACKET:
		return {"profile": &"forearm", "back": false, "anchor": Vector2(348, 841), "radius": 18.0}
	if kind == Kind.LATEX_SUIT: return SUIT_ZIPS.get(slot, {})
	if ZIPPERS.has(kind):
		return ZIPPERS[kind]
	if kind in PRAYER_BAGS:
		return {"profile": &"forearm", "back": true, "anchor": Vector2(847,1496), "radius": 20.0}
	if kind == Kind.REINFORCEMENT_BELT: return SLEEVE_BANDS.get(slot, {})
	if slot in FACE_HOOKS and FACE_PINS.has(kind):
		return {"profile": &"head", "back": false, "anchor": FACE_PINS[kind], "radius": 13.0}
	if slot in ARM_HOOKS and kind in [Kind.BELT, Kind.FINE_BELT, Kind.ROPE, Kind.FINE_ROPE, Kind.UPPER_ROPE]:
		var index := mini(ARM_HOOKS.find(slot), ARM_LEATHER.size() - 1)
		var anchor: Vector2 = ARM_LEATHER[index]
		if upper_rope or family == Family.ROPE:
			anchor = ARM_ROPE[upper_rope.back if upper_rope else Upper.Back.STRAIGHT][index]
		if anchor == Vector2.ZERO: return {}
		return {"profile": [&"upper_arm", &"upper_arm", &"forearm", &"forearm", &"hand"][index], "back": true, "anchor": anchor, "radius": 17.0}
	if LEG_HOOKS.has(slot) and kind in [Kind.BELT, Kind.FINE_BELT, Kind.ROPE, Kind.FINE_ROPE]:
		var profile := &"calf" if slot in [&"below_knee", &"mid_calf"] else &"thigh"
		return {"profile": profile, "back": false, "anchor": LEG_HOOKS[slot] + (Vector2(48,0) if family == Family.ROPE else Vector2.ZERO), "radius": 14.0}
	if FOOT_HOOKS.has(slot): return FOOT_HOOKS[slot]
	var side := Upper.SHOULDERS.find(slot)
	if side >= 0:
		var anchor: Vector2 = STRAP_ANCHORS[slot] if rear else FRONT_STRAPS[side]
		if upper_rope:
			anchor = REAR_ROPES[upper_rope.back][side] if rear else FRONT_ROPES[upper_rope.front][side]
		return {"profile": slot, "back": rear, "anchor": anchor, "radius": 21.0 if rear and not upper_rope else 12.0}
	return {}

var is_shackle: bool:
	get: return kind in SHACKLES or kind == Kind.CHASTITY_BELT
var has_lock := false:
	get: return suit_locks != 0 if kind == Kind.LATEX_SUIT else has_lock
	set(value):
		if kind == Kind.LATEX_SUIT: suit_locks = 3 if value else 0
		else: has_lock = value and kind not in [Kind.LATEX_SUIT_II, Kind.K9_TAIL] and family != Family.ROPE and not is_tape
var lock_kind: StringName:
	get:
		if not has_lock:
			return &""
		return &"restraint" if TYPES[kind].get("ordinary_lock", gear == null) else &"special_restraint"
var family: Family:
	get: return TYPES[kind].get("family", Family.OTHER)
var lockable: bool:
	get: return family != Family.ROPE and TYPES[kind].get("ordinary_lock", gear == null)
var has_hand_fastening: bool:
	get: return kind not in JACKET_PARTS and not is_tape and kind not in [Kind.PLUG_CORE, Kind.SHOULDER_STRAP, Kind.LATEX_SUIT, Kind.LATEX_SUIT_II] and (family != Family.CUFF or kind == Kind.CHASTITY_BELT) and (not gear or (gear.escape_methods & (1 << Method.UNTIE)) != 0)
var has_slip_track: bool:
	get: return kind not in JACKET_PARTS and not is_chest_rope and not is_tape and kind not in [Kind.PLUG_CORE, Kind.LATEX_SUIT, Kind.LATEX_SUIT_II] and not is_shackle and not upper_band and not is_accessory and not gear and family != Family.COLLAR and kind != Kind.LEATHER_ANKLE_CUFFS
var difficulty: int:
	get: return level if level > 0 else 2
var _practice_level: int
var level: int:
	get:
		if kind in MOUTH_KINDS or kind in JACKET_PARTS: return TYPES[kind].level
		if navy: return 4
		if _practice_level > 0: return _practice_level
		return ADVANCED_BELT_LEVEL if advanced else TYPES[kind].level
var worn_fit := Vector2.ZERO
var original_durability: float
var _struggle_durability: float
var max_durability: float
var durability: float
var slip_max_durability: float
var slip_durability: float
var oiled_slips := 0
var wet_left := 0.0

# Also converts absolute wear in pre-rebalance saves. X tape uses mouth rules.
static func durability_scale(type: Kind) -> float:
	if K9_IDS.has(type): return 1.0
	if type in TAPE_KINDS or type == Kind.X_GAG: return 0.8
	if type in ACCESSORIES or type in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II] or TYPES[type].get("family") == Family.CUFF:
		return 1.0
	return 0.9

func _init(type: Kind, practice_level:= 0, advanced_belt:= false, spec := "") -> void:
	kind = type
	var maximum: float = TYPES[kind].maximum
	if kind in [Kind.K9_FRONT, Kind.K9_HIND]:
		k9_spec = spec if not spec.is_empty() else K9Catalog.STANDARD
		maximum = K9Catalog.base_for(K9_IDS[kind], k9_spec)
		if practice_level == 0: practice_level = K9Catalog.PAWS[k9_spec].level
	# Round each base cap once, before fit and wear are applied.
	var base: float = maximum * durability_scale(kind) * (1.0 + Terms.factor("tough") if not is_accessory else 1.0)
	original_durability = roundf(base)
	_struggle_durability = roundf(base * STRUGGLE_SCALE)
	if kind == Kind.BELL_RING and practice_level not in BELL_PULL: practice_level = 3
	if kind in PULL_KINDS and practice_level not in BEAD_SIZES: practice_level = 3
	advanced = advanced_belt
	has_lock = family == Family.CUFF or type == Kind.LEATHER_ANKLE_CUFFS
	if TYPES[kind].has("gear"):
		gear = TYPES[kind].gear.duplicate()
	_practice_level = 0 if is_tape or is_shackle or kind in JACKET_PARTS or kind in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II, Kind.INSERT_WAND] else clampi(practice_level, 0, MAX_LEVEL)
	if kind in [Kind.VIBRATION_RING, Kind.VIBRATION_EGG, Kind.K9_TAIL, Kind.WAND, Kind.INSERT_WAND]: motor = Motor.new(level, kind in [Kind.WAND, Kind.INSERT_WAND])
	if kind == Kind.SHOCK_COLLAR: shock = ShockCollar.new(level)
	max_durability = initial_for(Method.STRUGGLE)
	durability = max_durability
	slip_max_durability = original_durability if has_slip_track else 0.0
	slip_durability = slip_max_durability

static func belt_name(type: Kind, high: bool, blue := false, slot := &"") -> String:
	var grade: String = BELT_GRADES[2 if blue else (1 if high else 0)]
	if is_chest_rope_at(slot, type): return grade + "胸绳"
	if ACCESSORY_NAMES.has(type): return grade + ACCESSORY_NAMES[type]
	if ROPE_NAMES.has(type):
		return grade + ROPE_NAMES[type]
	if BELT_NAMES.has(type):
		return grade + BELT_NAMES[type]
	return TYPES[type].name

static func is_ordinary(type: Kind) -> bool:
	return BELT_NAMES.has(type) or (type in [Kind.ROPE, Kind.FINE_ROPE])

static func supports_advanced_belt(type: Kind) -> bool:
	return is_ordinary(type) or type in CROTCH_KINDS or type in [Kind.CHASTITY_BELT, Kind.COLLAR, Kind.BELL_COLLAR, Kind.SHOCK_COLLAR, Kind.LEATHER_ANKLE_CUFFS]

static func is_chest_rope_at(slot: StringName, type: int) -> bool:
	return type == Kind.ROPE and slot in CHEST_SLOTS

static func chest_rope_supported(worn: Dictionary) -> bool:
	# Saved rows share the enclosing set. Live anchors must share the actual instance.
	var combo: Upper
	for point in Upper.CHEST_ANCHORS:
		var piece = worn.get(point)
		if piece is Dictionary:
			if piece.get("kind") != Kind.UPPER_ROPE: return false
		else:
			if not piece or piece.kind != Kind.UPPER_ROPE or not piece.upper_rope: return false
			if combo and piece.upper_rope != combo: return false
			combo = piece.upper_rope
	return true

static func has_separate_tape(worn: Dictionary) -> bool:
	return worn.has(TAPE_HANDS[0]) or worn.has(TAPE_HANDS[1])

static func covered_by_tape(worn: Dictionary, slot: StringName) -> bool:
	if slot in TAPE_HANDS: return worn.has(TAPE_OUTER)
	return slot in PALM_AND_FINGERS and (worn.has(TAPE_OUTER) or has_separate_tape(worn))

static func hand_capacity(worn: Dictionary) -> int:
	if worn.has(SUIT_FRONT) or worn.has(&"armbinder") or worn.has(TAPE_OUTER): return 0
	if worn.has(JACKET_UPPER) and worn[JACKET_UPPER].kind == Kind.JACKET_BAND: return 1
	if has_separate_tape(worn): return 1
	return 2 - int(worn.has(&"palm")) - int(worn.has(&"fingers"))

static func kind_for(slot: StringName, primary := Family.LEATHER) -> Kind:
	if slot in TAPE_HANDS: return Kind.TAPE_SEPARATE
	if slot == TAPE_OUTER: return Kind.TAPE_TOGETHER
	if slot in [CHASTITY, CHASTITY_BACK]: return Kind.CHASTITY_BELT
	if slot == WAND: return Kind.WAND
	if slot in EGG_SLOTS or slot in EGG_SITES: return Kind.VIBRATION_EGG
	match slot:
		&"vagina_outer", &"anus": return Kind.CROTCH_ROPE if primary == Family.ROPE else Kind.CROTCH_BELT
		&"armbinder": return Kind.ARMBINDER
		Upper.WRIST_SLOT: return Kind.UPPER_ROPE
		&"armbinder_upper_band", &"armbinder_wrist_band": return Kind.REINFORCEMENT_BELT
		&"shoulder_left", &"shoulder_right": return Kind.SHOULDER_STRAP
		&"footwear": return Kind.HIGH_HEELS
		&"suit": return Kind.LATEX_SUIT
		&"eyes": return Kind.BLINDFOLD
		PLUG_CORE: return Kind.PLUG_CORE
		MUZZLE: return Kind.MUZZLE
		&"mouth": return Kind.BALL_GAG
		&"neck": return Kind.COLLAR
		&"palm", &"fingers", &"sole", &"toes": return Kind.FINE_ROPE if primary == Family.ROPE else Kind.FINE_BELT
	return Kind.ROPE if primary == Family.ROPE else Kind.BELT

func remaining_for(method: Method) -> float:
	return slip_durability if method == Method.SLIP else durability

func bead_strength() -> int:
	if kind == Kind.ANAL_HOOK: return ceili(durability * int(BEAD_SIZES[level].strength) / 100.0)
	return ceili(bead_count() * int(BEAD_SIZES[level].strength) / 10.)

func bead_count() -> int:
	if kind == Kind.ANAL_HOOK: return int(durability > 0.0)
	return clampi(ceili(durability / 10.0),0,10)

func initial_for(method: Method) -> float:
	if kind in PULL_KINDS: return 100.0
	if family == Family.CUFF or kind in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II]:
		return original_durability
	return original_durability if method in [Method.SLIP, Method.OIL] else _struggle_durability

func set_fit(ratio: float, keep_modifiers := false) -> void:
	if kind in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II]: return
	durability = initial_for(Method.STRUGGLE) * ratio
	max_durability = maxf(durability, max_durability if keep_modifiers else initial_for(Method.STRUGGLE))
	if has_slip_track:
		slip_durability = initial_for(Method.SLIP) * ratio
		slip_max_durability = maxf(slip_durability, slip_max_durability if keep_modifiers else initial_for(Method.SLIP))
	if not keep_modifiers: oiled_slips = 0
	K9Plus.protect(self)

# A finite limit also keeps the lock on if linked wear exhausts the slip track.
func struggle_damage_limit(strength: int) -> float:
	if K9Plus.ready(self): return 0.0
	if not has_lock or strength >= LOCK_BREAK_STRENGTH:
		return INF
	if strength <= 0:
		return 0.0
	var floor_amount := initial_for(Method.STRUGGLE) * (LOCK_BREAK_STRENGTH - strength) / LOCK_BREAK_STRENGTH
	return maxf(0.0, snappedf(durability - floor_amount, 0.000001))

func remaining_ratio(method: Method) -> float:
	return remaining_for(method) / initial_for(method)

func can_abrade() -> bool:
	return is_tape or family in [Family.LEATHER, Family.ROPE] or kind in MOUTH_KINDS or kind == Kind.MUZZLE

# A projecting buckle, knot or folded cuff can catch an overhanging lip.
func has_catch_edge() -> bool:
	return family in [Family.LEATHER, Family.ROPE] or has_lock or kind in [Kind.BALL_GAG, Kind.HARNESS_GAG, Kind.MUZZLE, Kind.HIGH_HEELS]

func action_dexterity(player_dexterity: int) -> int:
	return 0 if kind == Kind.REINFORCEMENT_BELT else player_dexterity

func slip_floor_ratio() -> float:
	var floor_ratio := 0.0
	for belt in reinforcements:
		floor_ratio = maxf(floor_ratio, belt.state_ratio(Method.STRUGGLE))
	return floor_ratio

func state_ratio(method: Method) -> float:
	var raw := remaining_ratio(method)
	return maxf(raw, slip_floor_ratio()) if method == Method.SLIP else raw

func slip_room() -> float:
	return maxf(0.0, slip_durability - slip_floor_ratio() * initial_for(Method.SLIP))

func slip_progress() -> float:
	return clampf(1.0 - state_ratio(Method.SLIP), 0.0, 1.0)

func slip_damage_factor() -> float:
	return 1.0 + SLIP_PROGRESS_BONUS * slip_progress()

func released_by(method: Method) -> bool:
	if k9_spec == K9Catalog.PLUS: return false
	if is_tape: return method in TAPE_METHODS and durability <= 0.0
	if is_chest_rope: return method == Method.CUT and durability <= 0.0
	if is_shackle:
		return false
	if method == Method.SLIP:
		return state_ratio(method) <= 0.0
	return durability <= 0.0 or (has_slip_track and slip_max_durability <= 0.0 and slip_floor_ratio() <= 0.0)

func state(method := Method.STRUGGLE) -> State:
	var ratio := state_ratio(method)
	if ratio > FITTED_RATIO: return State.TIGHT
	if ratio > LOOSE_RATIO: return State.FITTED
	if ratio > 0.25: return State.LOOSE
	return State.FAILING

# Mouth casting only. Gags never affect hand casting.
func gag_cast_chance() -> float:
	if kind in LIGHT_GAGS:
		return 1.0 - BIT_GAG_PENALTY_PERCENT / 100.0
	if kind == Kind.LATEX_SUIT_II: return 0.0
	if not deep_gag:
		return 0.5
	return 0.25 if state(Method.STRUGGLE) >= State.LOOSE or state(Method.SLIP) >= State.LOOSE else 0.0

# Record the actual gain on each track so the 200% cap cannot be used to
# loosen an already tight binding by repeatedly moving the same item.
var storage_gains: Array[Vector4] = []

func set_storage_load(count: int) -> void:
	while storage_gains.size() < count:
		var before := Vector4(durability, max_durability, slip_durability, slip_max_durability)
		receive_escape_damage(-0.2 * initial_for(Method.STRUGGLE), Method.STRUGGLE, true)
		storage_gains.append(Vector4(durability, max_durability, slip_durability, slip_max_durability) - before)
	while storage_gains.size() > count:
		var gain: Vector4 = storage_gains.pop_back()
		max_durability = maxf(0.0, snappedf(max_durability - gain.y, 0.0001))
		durability = clampf(snappedf(durability - gain.x, 0.0001), 0.0, max_durability)
		slip_max_durability = maxf(0.0, snappedf(slip_max_durability - gain.w, 0.0001))
		slip_durability = clampf(snappedf(slip_durability - gain.z, 0.0001), 0.0, slip_max_durability)
	K9Plus.protect(self)

func receive_escape_damage(amount: float, method: Method, direct: bool) -> void:
	if leaking:
		if method == Method.STRUGGLE and amount > 0.0:
			durability = maxf(0.0,snappedf(durability - amount,0.000001))
		return
	if kind in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II] or (is_chest_rope and amount >= 0.0): return
	if method == Method.STRUGGLE:
		if amount < 0.0:
			if direct:
				var gain := -amount
				max_durability = minf(initial_for(method) * MAX_TIGHTEN_RATIO, snappedf(max_durability + gain, 0.000001))
				durability = minf(max_durability, snappedf(durability + gain, 0.000001))
				if has_slip_track:
					var slip_gain := gain / STRUGGLE_SCALE
					slip_max_durability = minf(original_durability * MAX_TIGHTEN_RATIO, snappedf(slip_max_durability + slip_gain, 0.000001))
					slip_durability = minf(slip_max_durability, snappedf(slip_durability + slip_gain, 0.000001))
			return
		_lower_struggle_limit(amount)
		if has_slip_track:
			_lower_slip_limit(amount / STRUGGLE_SCALE)
		K9Plus.protect(self)
		return
	if not has_slip_track:
		return
	if method == Method.SLIP and amount < 0.0:
		if direct:
			slip_durability = minf(slip_max_durability, slip_durability - amount)
		return
	var bonus := direct and oiled_slips > 0 and amount > 0.0 and slip_durability > 0.0
	slip_durability -= minf(slip_room(), amount * (2.0 if bonus else 1.0))
	K9Plus.protect(self)
	if bonus:
		oiled_slips -= 1

func apply_tool(method: Method, fraction: float) -> bool:
	if method not in [Method.CUT, Method.OIL] or not allows(method):
		return false
	var loss := initial_for(method) * (6 - difficulty) * fraction
	if charm == Charm.GUARD: loss *= 0.85
	if leaking:
		receive_escape_damage(loss,Method.STRUGGLE,true)
		return durability <= 0.0
	if method == Method.OIL:
		_lower_slip_limit(loss)
		oiled_slips = 3
		return slip_max_durability == 0.0 and not is_sleeve and kind not in [Kind.HIGH_HEELS, Kind.SHOULDER_STRAP]
	_lower_struggle_limit(loss * (2.0 if family == Family.ROPE else 1.0))
	return max_durability == 0.0

func _lower_struggle_limit(loss: float) -> void:
	max_durability = maxf(0.0, snappedf(max_durability - loss, 0.000001))
	durability = minf(durability, max_durability)

func _lower_slip_limit(loss: float) -> void:
	slip_max_durability = maxf(0.0, snappedf(slip_max_durability - loss, 0.000001))
	slip_durability = minf(slip_durability, slip_max_durability)

static func slip_threshold(dexterity: int) -> float:
	return SLIP_BASE_THRESHOLD + SLIP_THRESHOLD_PER_DEX * maxi(0, dexterity)

func effective_slip_threshold(dexterity: int) -> float:
	return slip_threshold(action_dexterity(dexterity)) - (WET_SLIP_PENALTY if wet_left > 0.0 else 0.0)

func untie_time_factor() -> float:
	return WET_UNTIE_FACTOR if wet_left > 0.0 else 1.0

func allows(method: Method, dexterity := 0, check_fit := true) -> bool:
	if k9_spec == K9Catalog.PLUS:
		if method in [Method.UNTIE, Method.CUT, Method.OIL]: return false
		if method in [Method.STRUGGLE, Method.SLIP] and K9Plus.ready(self): return false
	if is_tape: return method in TAPE_METHODS
	if kind == Kind.PLUG_CORE: return method == Method.STRUGGLE
	if is_chest_rope: return method in CHEST_ROPE_METHODS
	if kind in PULL_KINDS: return method in [Method.STRUGGLE, Method.UNTIE]
	if kind == Kind.WAND: return false
	if is_accessory: return method == Method.UNTIE
	if method in [Method.KEY, Method.PICK]:
		return has_lock
	if leaking: return method in [Method.STRUGGLE,Method.CUT]
	if kind in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II]: return false
	if method == Method.UNTIE:
		return has_hand_fastening and not has_lock
	if method in [Method.SLIP, Method.OIL] and not has_slip_track:
		return false
	if family == Family.COLLAR:
		return method == Method.CUT
	if family == Family.CUFF and method in [Method.CUT, Method.STRUGGLE]:
		return false
	if kind == Kind.HIGH_HEELS and method == Method.SLIP and has_lock:
		return false
	if kind in [Kind.BLINDFOLD, Kind.HIGH_HEELS, Kind.SHOULDER_STRAP] and method == Method.STRUGGLE:
		return false
	if gear and (gear.escape_methods & (1 << method)) == 0:
		return false
	if method in [Method.CUT, Method.OIL]:
		return true
	if method == Method.SLIP:
		if slip_floor_ratio() > 0.0 and slip_room() <= 0.000001:
			return false
		return not check_fit or minf(remaining_ratio(Method.STRUGGLE), state_ratio(Method.SLIP)) <= effective_slip_threshold(dexterity) + 0.000000001
	return method == Method.STRUGGLE

func base_effort(attribute: int) -> float:
	return (4.0 + 2.0 * attribute) / (1.0 + 0.35 * (difficulty - 1))

func slip_stroke_effort(dexterity: int) -> float:
	return base_effort(action_dexterity(dexterity)) * (0.35 if state(Method.SLIP) == State.TIGHT else 0.65)
