extends RefCounted

const Gear = preload("res://mods/k9/equipment.gd")
const B = Gear.B
const C = Gear.C
const Terms = Gear.Terms
const K = Gear.K
const A = preload("res://mods/k9/actions.gd")
const ARMS := [&"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm"]
const FRONT := &"armbinder"
const HIND := &"thigh_root"
const ENTRY := &"k9.set"

# The title preview passes the draft, before RunState installs it. Scope the
# draft modifiers to this synchronous call and keep the live counters intact.
static func opening(rules, body, rng: RandomNumberGenerator) -> void:
	var selection: Dictionary = rules.order
	var mode: int = selection[K.KEY]
	var previous := Terms.active
	var counters := Terms.counters
	var modifiers := Terms.modifiers
	var danger := Terms.danger
	if selection != previous:
		Terms.modifiers = {}
		Terms.install(selection)
	Gear.add_paw(body,C.FRONT,rules.value)
	Gear.add_paw(body,C.HIND,rules.value)
	var gag := B.new(B.Kind.HARNESS_GAG)
	gag.dildo_gag = mode == 3 and rng.randi_range(0,1) == 1
	body._commit_binding(&"mouth",gag)
	_accessories(body,rules.tier,rng,true)
	rules.finish_order(body,rng,false,true)
	# The base game gives each device its own random stream. Seed those too,
	# after the outfit rolls so their internal choices never affect the gag.
	for slot in body.egg_slots():
		var motor = body.binding_at(slot).motor
		motor.rng.seed = rng.randi()
		motor.configure(rules.tier)
	if selection != previous:
		Terms.active = previous
		Terms.counters = counters
		Terms.modifiers = modifiers
		Terms.danger = danger

static func _accessories(body, tier: int, rng: RandomNumberGenerator, start: bool) -> void:
	if not body.is_worn(&"eyes"):
		var mask := B.new(B.Kind.BLINDFOLD)
		mask.has_lock = rng.randi_range(0,1) == 1 if start else tier == 3
		body._commit_binding(&"eyes",mask)
	Gear.add_tail(body,tier)
	if body.egg_slots(&"vagina_inner").is_empty() and not body.is_worn(&"vagina_inner"):
		body.equip_egg(&"vagina_inner",tier)

static func has_paw(body) -> bool:
	return A.front(body) or A.hind(body)

static func eligible(body, alert: int) -> bool:
	if not Terms.rank(K.KEY) or alert < 50 or alert >= 100: return false
	if body.miracle_rank >= 2 or has_paw(body) or body.is_worn(B.SUIT_FRONT): return false
	return (not ARMS.any(body.is_worn) or not A.LEGS.any(body.is_worn)
		or (ARMS.all(body.is_worn) and A.LEGS.all(body.is_worn)))

static func _clear_front(body, full: bool) -> void:
	# A prayer sleeve can carry a liner. Remove the whole conflicting stack.
	body._erase_upper_rope(true)
	body._erase_equipment(FRONT)
	for slot in B.Upper.SHOULDERS + B.Upper.INNER_SHOULDERS.values() + B.SLEEVE_BANDS.keys() + A.HAND:
		body._erase_equipment(slot)
	if full:
		for slot in ARMS: body._erase_equipment(slot)

static func _fit_paw(body, front: bool, alert: int, full: bool, plus: bool) -> StringName:
	var slot := FRONT if front else HIND
	var existing = body.binding_at(slot)
	var locked := alert >= 70 and not plus
	if existing and not existing.k9_spec.is_empty():
		if not plus or existing.k9_spec == C.PLUS: return &""
		locked = existing.has_lock
	if front:
		_clear_front(body,full)
	else:
		for point in A.LEGS: body._erase_equipment(point)
	body._refresh_equipment()
	return slot if Gear.add_paw(body,C.FRONT if front else C.HIND,alert,plus,locked) else &""

# A single remaining paw keeps the set eligible for repair even below 50.
# A tail alone never bypasses the draw. On a hit it starts with the front.
static func fit(body, rules, rng: RandomNumberGenerator, custody := false, plus := false) -> StringName:
	if not Terms.rank(K.KEY) or body.miracle_rank >= 2 or body.is_worn(B.SUIT_FRONT): return &""
	if rules.value < 50 and not has_paw(body): return &""
	if rules.value >= 100 and not (custody and plus and Terms.rank(K.KEY) == 3): return &""
	if not custody and not has_paw(body) and not eligible(body,rules.value): return &""
	var first := not A.present(body)
	var full := first or custody
	var front := not A.front(body)
	var added := &""
	if front or plus: added = _fit_paw(body,true,rules.value,not has_paw(body),plus)
	if full or not front:
		var other := _fit_paw(body,false,rules.value,full,plus)
		if added == &"": added = other
	if first:
		var current = body.binding_at(&"mouth")
		if not (current and current.dildo_gag and current.trait_of("ball")):
			body._erase_equipment(&"mouth")
			var gag := B.new(B.Kind.BALL_GAG if rng.randi_range(0,1) == 0 else B.Kind.BIT_GAG)
			gag.has_lock = rules.tier == 3
			body._commit_binding(&"mouth",gag)
	_accessories(body,rules.tier,rng,false)
	return added

static func _remove_k9(body) -> void:
	for slot in [FRONT,HIND] + B.EGG_SLOTS:
		var item = body.binding_at(slot)
		if item and item.trait_of("k9"): body._erase_equipment(slot)
	body._refresh_equipment()

# Called after the custody alert increase, before constructing the fitting queue.
static func prepare_custody(body, rules, rng: RandomNumberGenerator, iron: bool) -> void:
	var mode := Terms.rank(K.KEY)
	if body.miracle_rank >= 2: return
	if mode and rules.value == 100 and not (iron and mode == 3):
		if A.present(body): _remove_k9(body)
		if not iron and not body.is_worn(B.SUIT_FRONT):
			if body.wearing_stocks: body._remove_binding(&"ankle")
			if not body.can_wear_suit() and body.upper_rope:
				body.upper_rope.back = B.Upper.Back.STRAIGHT
				body._refresh_equipment()
	elif mode == 3 and rules.value >= 50:
		if body.is_worn(B.SUIT_FRONT): body._remove_binding(B.SUIT_FRONT)
		fit(body,rules,rng,true,iron)
		return
	elif mode and A.front(body) != A.hind(body):
		fit(body,rules,rng)
	if iron: body.fit_iron_suit()

static func custody_slots(body, rules, rng: RandomNumberGenerator, iron: bool) -> Array:
	prepare_custody(body,rules,rng,iron)
	var slots: Array = rules.uniform_slots(body,rng,true)
	if A.present(body):
		slots = slots.filter(func(point): return not A.blocks(body,point))
	return slots
