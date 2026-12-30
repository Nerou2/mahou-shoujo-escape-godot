extends RefCounted

const C = preload("res://mods/k9/catalog.gd")
const Terms = preload("res://factory/terms.gd")
const K = preload("res://mods/k9/k9_terms.gd")
const B = preload("res://player/restraint.gd")

# Only install into free slots. The caller owns decisions about replacing gear.
static func add_paw(body, id: String, alert: int, iron_custody := false, locked := false) -> bool:
	var spec := C.spec_for(alert, Terms.rank(K.KEY), iron_custody)
	if spec.is_empty() or id not in [C.FRONT, C.HIND]: return false
	var slot: StringName = &"armbinder" if id == C.FRONT else &"thigh_root"
	if body.is_worn(slot) or body.is_worn(B.SUIT_FRONT): return false
	if id == C.FRONT and (body.wearing_jacket() or body.upper_rope): return false
	var item := B.new(B.K9_IDS.find_key(id), 0, false, spec)
	item.has_lock = locked
	return body._commit_binding(slot, item)

static func add_tail(body, tier: int) -> StringName:
	if not Terms.rank(K.KEY) or body.is_worn(B.SUIT_FRONT): return &""
	var site := &"anus_inner"
	if body.blocked_by_chastity(site) or body.covered_by_suit(site): return &""
	for slot in B.EGG_SLOTS:
		if body.is_worn(slot): continue
		var tail := B.new(B.Kind.K9_TAIL, clampi(tier + 1, 2, 4))
		tail.egg_site = site
		tail.motor.configure(body._motor_tier(tier))
		return slot if body._commit_binding(slot, tail) else &""
	return &""

# Drop only the old K9 obligations. Leave unrelated missing items for inspection.
static func retire_snapshot(patrol) -> void:
	var body = patrol.actor.body
	for slot in [&"armbinder", &"thigh_root"]:
		var paw = body.binding_at(slot)
		if paw and paw.trait_of("k9_paw"): return
	var retired := {}
	for slot in patrol._last_loadout.keys():
		var saved = patrol._last_loadout[slot]
		if not saved.trait_of("k9"): continue
		var current = body.binding_at(slot)
		if current and current.kind == saved.kind: continue
		retired[slot] = saved
		patrol._last_loadout.erase(slot)
		patrol._last_locks.erase(slot)
	if not retired.is_empty():
		patrol._last_count = maxi(0, patrol._last_count - body.inspection_total(retired))
