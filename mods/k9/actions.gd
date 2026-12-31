extends RefCounted

const B = preload("res://player/restraint.gd")
const C = B.K9Catalog
const HAND := [&"wrist", B.Upper.WRIST_SLOT, &"palm", &"fingers"] + B.TAPE_SLOTS
const LEGS := [&"thigh_root", &"mid_thigh", &"above_knee", &"below_knee", &"mid_calf"]

# Physical occupancy remains in force even while transformed.
static func front(body) -> bool:
	var item = body.binding_at(&"armbinder")
	return item != null and item.kind == B.Kind.K9_FRONT

static func hind(body) -> bool:
	var item = body.binding_at(&"thigh_root")
	return item != null and item.kind == B.Kind.K9_HIND

static func present(body) -> bool:
	if front(body) or hind(body): return true
	for slot in B.EGG_SLOTS:
		var item = body.binding_at(slot)
		if item and item.kind == B.Kind.K9_TAIL: return true
	return false

static func covers_arm(slot: StringName) -> bool:
	return slot in HAND or slot in B.Upper.SHOULDERS or slot in B.Upper.INNER_SHOULDERS.values()

# Shared by live fitting and validation after stable save IDs have been mapped.
static func conflicts(kind: int, worn: Dictionary) -> bool:
	for point in worn:
		if kind == B.Kind.K9_FRONT and point != &"armbinder":
			if covers_arm(point) or point in B.SLEEVE_BANDS or worn[point].kind == B.Kind.UPPER_ROPE: return true
		if kind == B.Kind.K9_HIND and point != &"thigh_root" and point in LEGS: return true
	return false

static func blocks(body, slot: StringName, restoring := false) -> bool:
	if slot in [B.SUIT_FRONT, B.SUIT_BACK]: return present(body)
	if front(body) and (slot == &"armbinder" or slot in B.SLEEVE_BANDS or covers_arm(slot)): return true
	# Toe gear already worn before fitting survives a save round trip.
	return hind(body) and (slot in LEGS or (slot == &"toes" and not restoring))

static func accepts(body, slot: StringName, item: B, restoring: bool) -> bool:
	if blocks(body, slot, restoring): return false
	if item.kind == B.Kind.UPPER_ROPE and front(body): return false
	if item.trait_of("full_suit") and present(body): return false
	if not item.trait_of("k9"): return true
	if not body.allows_kind(item.kind) or body.is_worn(B.SUIT_FRONT) or body.is_worn(slot): return false
	match item.kind:
		B.Kind.K9_FRONT:
			return slot == &"armbinder" and not conflicts(item.kind, body._worn)
		B.Kind.K9_HIND:
			return slot == &"thigh_root" and not conflicts(item.kind, body._worn)
		B.Kind.K9_TAIL:
			if slot not in B.EGG_SLOTS or item.egg_site != &"anus_inner": return false
			for point in body.egg_slots():
				if body.binding_at(point).kind == B.Kind.K9_TAIL: return false
			return true
	return false

static func active(body) -> bool:
	return body.miracle_rank == 0 and present(body)

static func no_hands(body) -> bool:
	return body.miracle_rank == 0 and front(body)

static func no_feet(body) -> bool:
	return body.miracle_rank == 0 and hind(body)

static func contact_blocked(body, profile: StringName) -> bool:
	return (profile == &"hand" and no_hands(body)) or (profile == &"foot" and no_feet(body))

static func pace_divisor(actor) -> float:
	var body = actor.body
	if body.miracle_rank or actor.posture == actor.Posture.STANDING: return 0.0
	var paw = body.binding_at(&"thigh_root")
	if not hind(body):
		if actor.posture != actor.Posture.SUPINE or not present(body): return 0.0
		paw = body.binding_at(&"armbinder") if front(body) else null
	return 6.0 if paw and paw.k9_spec == C.LIGHT else 12.0

static func can_lie_down(actor) -> bool:
	return (active(actor.body) and not actor.k9_prone and not actor.locked and not actor.capture_arm
		and actor.posture_target < 0 and not actor.step.active and not actor.escape.target
		and not (actor.bed and actor.bed.transferring))

static func sync_posture(actor) -> void:
	if actor.k9_prone and not active(actor.body):
		actor.k9_prone = false
		actor.posture_changed.emit(actor.posture)
	if not no_feet(actor.body): return
	if actor._pending_posture == actor.Posture.STANDING: actor._pending_posture = -1
	if actor.posture == actor.Posture.STANDING or actor.posture_target == actor.Posture.STANDING:
		actor._interrupt_movement()
		if actor.posture == actor.Posture.STANDING:
			actor.apply_fitted_posture(actor.Posture.SITTING, actor.global_position)
