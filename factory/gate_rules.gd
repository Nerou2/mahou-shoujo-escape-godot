extends RefCounted

const Actor := preload("res://player/player.gd")
const Inventory := Actor.Inventory
const Item := Actor.Item
const Binding := Actor.Body.Binding
const Pose := Actor.Posture
const Slot := Inventory.Slot

# IDs persist in run saves. Only one condition from each group may be active.
enum Rule {
	WRISTS, LEGS, ANKLES, EYES, MOUTH, COLLAR, HEELS, UPPER_LOWER, SIX, LOCKED, CUSTODY,
	JUMP, CROUCH, SIT, LIE, LOW, BACK, FAST, QUIET, WAIT, CONTINUOUS,
	LOW_MANA, HIGH_MANA, LOW_STAMINA, HIGH_STAMINA, NO_SPELL, EMPTY_MANA,
	HANDS, EMPTY, NO_BLADE, NO_KEY, NO_METAL, NO_TAPE, CARD, TWO,
	FREE_HANDS, FREE_FEET, NO_CUFFS
}
const LABELS := [
	"手腕受缚","腿部受缚","脚踝受缚","戴眼罩","戴口球","戴项圈","穿高跟鞋","手臂、腿部受缚","拘束具 ≥ 6 件","至少 1 件上锁","拘束具 ≥ %d 件",
	"跳跃通过","蹲姿通过","坐姿通过","仰躺通过","禁止站立","倒退通过","1 秒内通过","静默通过","停留 2 秒","禁止停步",
	"魔力 < 30%","魔力 > 70%","体力 < 40%","体力 > 80%","无持续魔法","魔力与储存清空",
	"双手空置","禁止携带物品","禁止刀具","禁止钥匙","禁止金属工具","禁止录像带","携带本室门卡","携带 ≤ 2 件",
	"双手自由","双脚自由","禁止金属镣铐"
]
const GROUPS := [
	[Rule.WRISTS,Rule.LEGS,Rule.ANKLES,Rule.EYES,Rule.MOUTH,Rule.COLLAR,Rule.HEELS,Rule.UPPER_LOWER,Rule.SIX,Rule.LOCKED,Rule.CUSTODY,Rule.FREE_HANDS,Rule.FREE_FEET,Rule.NO_CUFFS],
	[Rule.JUMP,Rule.CROUCH,Rule.SIT,Rule.LIE,Rule.LOW,Rule.BACK,Rule.FAST,Rule.QUIET,Rule.WAIT,Rule.CONTINUOUS],
	[Rule.LOW_MANA,Rule.HIGH_MANA,Rule.LOW_STAMINA,Rule.HIGH_STAMINA,Rule.NO_SPELL,Rule.EMPTY_MANA],
	[Rule.HANDS,Rule.EMPTY,Rule.NO_BLADE,Rule.NO_KEY,Rule.NO_METAL,Rule.NO_TAPE,Rule.CARD,Rule.TWO],
]
enum Status { FAIL, PASS, PENDING }
const ZONE := 16.0
var conditions: Array[int] = []
var elapsed := 0.0
var still := 0.0
var stopped := false
var waited := false
var noisy := false

func roll(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var previous := conditions.duplicate()
	var groups := GROUPS.duplicate()
	conditions.clear()
	for i in 3:
		var pool: Array = groups.pop_at(rng.randi_range(0, groups.size()-1)).duplicate()
		for rule in previous: pool.erase(rule)
		conditions.append(pool[rng.randi_range(0,pool.size()-1)])

func exit_rule() -> int:
	# Replace one active condition without introducing a conflicting group.
	var original := conditions[0]
	for group in GROUPS:
		if original in group:
			var choices: Array = group.duplicate()
			choices.erase(original)
			return choices[posmod(hash(conditions), choices.size())]
	return original

func reset_zone() -> void:
	elapsed = 0.0
	still = 0.0
	stopped = false
	waited = false
	noisy = false

func sample(delta: float, moving: bool) -> void:
	elapsed += delta
	still = 0.0 if moving else still + delta
	if still >= 0.35: stopped = true
	if still >= 2.0: waited = true

func label(rule: int, baseline: int) -> String:
	var text := tr(LABELS[rule])
	return text % maxi(1,baseline) if rule == Rule.CUSTODY else text

func _legs(body: Actor.Body) -> bool:
	for point in [&"thigh_root",&"mid_thigh",&"above_knee",&"below_knee",&"mid_calf"]:
		if body.covered_by_suit(point): return true
		var piece := body.binding_at(point)
		if piece and piece.kind != Binding.Kind.GARTER: return true
	return false

func _metal_cuffs(body: Actor.Body) -> bool:
	for point in Binding.CUFFS_BY_SLOT:
		var piece := body.binding_at(point)
		if piece and piece.trait_of("metal"): return true
	return false

func _cargo(rule: int, bag: Inventory, code: StringName) -> bool:
	if rule == Rule.HANDS:
		return not bag.item_at(Slot.LEFT_HAND) and not bag.item_at(Slot.RIGHT_HAND)
	var count := 0
	for slot in [Slot.MOUTH, Slot.LEFT_HAND, Slot.RIGHT_HAND, Slot.FEET, Inventory.THIGH_START, Inventory.THIGH_START+1]:
		var item := bag.drag_item(slot)
		if not item: continue
		count += item.quantity
		match rule:
			Rule.EMPTY: return false
			Rule.NO_BLADE:
				if item.exposed_blade_length > 0: return false
			Rule.NO_KEY:
				if item.category() == Item.Category.KEY: return false
			Rule.NO_METAL:
				if item.supply_id in [&"screwdriver", &"magnet_hook"]: return false
				if item.is_needle or item.exposed_blade_length > 0 or item.use_method == Binding.Method.PICK: return false
				if item.category() == Item.Category.KEY and item.key_group() != &"card": return false
			Rule.NO_TAPE:
				if item.recording_id: return false
			Rule.CARD:
				if item.has_key(code): return true
			Rule.TWO:
				if count > 2: return false
	return rule != Rule.CARD

func status(rule: int, p: Actor, encounter, code: StringName, crossing := false, backwards := false) -> Status:
	var body := p.body
	# The garter carries items, but cannot satisfy a restraint requirement.
	if body.miracle_rank and rule in GROUPS[0]:
		return Status.PASS if rule in [Rule.FREE_HANDS, Rule.FREE_FEET, Rule.NO_CUFFS] else Status.FAIL
	var ok := false
	match rule:
		Rule.WRISTS: ok = body.covered_by_suit(&"wrist") or body.is_worn(&"wrist") or body.is_worn(body.Upper.WRIST_SLOT) or body.jacket_wrist() or body.is_worn(&"armbinder")
		Rule.FREE_HANDS: ok = body.trait_of("hands_bound") == 0 and body.hand_capacity == 2
		Rule.FREE_FEET: ok = body.trait_of("feet_bound") == 0 and body.trait_of("ankles_together") == 0 and not Actor.Body.K9.no_feet(body)
		Rule.NO_CUFFS: ok = not _metal_cuffs(body)
		Rule.LEGS: ok = _legs(body)
		Rule.ANKLES: ok = body.covered_by_suit(&"ankle") or body.is_worn(&"ankle")
		Rule.EYES: ok = body.is_worn(&"eyes")
		Rule.MOUTH: ok = body.trait_of("mouth_bound") > 0
		Rule.COLLAR: ok = body.is_worn(&"neck")
		Rule.HEELS: ok = body.wearing_heels
		Rule.UPPER_LOWER: ok = body.trait_of("arm_bound") > 0 and _legs(body)
		Rule.SIX: ok = body.restraint_total() >= 6
		Rule.LOCKED: ok = true in body.inspection_locks().values()
		Rule.CUSTODY: ok = body.restraint_total() >= maxi(1,encounter._last_count)
		Rule.JUMP: ok = p.posture == Pose.STANDING and p.step.active
		Rule.CROUCH: ok = p.posture == Pose.CROUCHING
		Rule.SIT: ok = p.posture == Pose.SITTING
		Rule.LIE: ok = p.posture == Pose.SUPINE
		Rule.LOW: ok = p.posture != Pose.STANDING
		Rule.BACK: ok = backwards
		Rule.FAST: ok = elapsed <= 1.0
		Rule.QUIET: ok = not noisy
		Rule.WAIT: ok = waited
		Rule.CONTINUOUS: ok = not stopped
		Rule.LOW_MANA: ok = p.mana < p.mana_limit * 0.3
		Rule.HIGH_MANA: ok = p.mana > p.mana_limit * 0.7
		Rule.LOW_STAMINA: ok = p.stamina < p.stamina_limit * 0.4
		Rule.HIGH_STAMINA: ok = p.stamina > p.stamina_limit * 0.8
		Rule.NO_SPELL: ok = p.invisible_left <= 0 and p.muscle_uses == 0 and not p.muscle_active and p.pleasure.calm_left <= 0 and not encounter.decoy
		Rule.EMPTY_MANA: ok = p.mana <= 0 and p.mana_stored <= 0
		_: ok = _cargo(rule,p.inventory,code)
	if not crossing:
		if rule in [Rule.JUMP,Rule.BACK,Rule.WAIT] and not ok: return Status.PENDING
		if rule in [Rule.FAST,Rule.CONTINUOUS,Rule.QUIET] and ok: return Status.PENDING
	return Status.PASS if ok else Status.FAIL
