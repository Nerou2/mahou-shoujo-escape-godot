extends "res://player/body_parts.gd"
const RestraintNet = preload("res://player/restraint.gd")
const SlipNet = preload("res://player/slip_practice.gd")
var struggling = false


func add_lock(_slot: StringName) -> bool:
	return false


# Metal restraints arrive pre-locked in v0.02. Clear that flag before
# equipment listeners update the inspector and room snapshot.
func _install_binding(slot: StringName, item: RefCounted) -> bool:
	if item:
		item.has_lock = false
		if item.kind == RestraintNet.Kind.LATEX_SUIT:
			item.suit_locks = 0
	return super._install_binding(slot, item)


# Only the current native UNTIE action may finish outside a struggle.
# Bind permission to the actual item, so an interrupted action cannot
# take off a replacement in the same slot.
var untie_slot: StringName = &""
var untie_item


func track_untie(action, allowed):
	if allowed and action.target != null and action.method == RestraintNet.Method.UNTIE:
		untie_slot = action.slot
		untie_item = action.target
	elif untie_item != null or untie_slot != &"":
		untie_slot = &""
		untie_item = null


func take_off(slot: StringName) -> bool:
	if struggling:
		return super.take_off(slot)
	if slot != untie_slot or not untie_item or untie_item != binding_at(slot):
		return false
	untie_slot = &""
	untie_item = null
	struggling = true
	var result = super.take_off(slot)
	struggling = false
	return result


func open_zipper(slot: StringName) -> bool:
	# Native hooks call open_zipper after the player catches and pulls a tab.
	# Keep the game's own coverage, reinforced sleeve and zipper checks.
	var was_struggling = struggling
	struggling = true
	var opened = super.open_zipper(slot)
	struggling = was_struggling
	return opened


func _remove_binding(slot: StringName, event: StringName = &"removed") -> bool:
	return struggling and super._remove_binding(slot, event)


func _erase_equipment(slot: StringName, event: StringName = &"removed") -> bool:
	return struggling and super._erase_equipment(slot, event)


func apply_tool(
	_slot: StringName, _method: RestraintNet.Method, _fraction: float, _reach_anywhere: bool = false
) -> void:
	pass


func resolve_escape(
	slot: StringName,
	method: RestraintNet.Method,
	strength_at: Callable,
	dexterity_at: Callable,
	round_result: RefCounted,
	slip_grade: SlipNet.Grade
) -> bool:
	if method != 0:
		return false
	struggling = true
	var result = super.resolve_escape(slot, method, strength_at, dexterity_at, round_result, slip_grade)
	struggling = false
	return result


func advance_loose_escape(
	slot: StringName,
	method: RestraintNet.Method,
	strength_at: Callable,
	dexterity_at: Callable,
	seconds: float,
	oiled: bool,
	first_tick: bool
) -> float:
	if method != 0:
		return 0.
	struggling = true
	var result = super.advance_loose_escape(slot, method, strength_at, dexterity_at, seconds, oiled, first_tick)
	struggling = false
	return result


# The native choice weight can drop to zero for the weakest piece while
# another strap is taut. Keep each piece's own reinforcement penalty.
func arm_choice_factor(slot: StringName, choices: Dictionary[StringName,float]) -> float:
	var factor = super.arm_choice_factor(slot, choices)
	if (
		factor <= 0.
		and choices.has(slot)
		and _worn.has(slot)
		and _worn[slot].kind in [RestraintNet.Kind.REINFORCED_ARMBINDER, RestraintNet.Kind.REINFORCEMENT_BELT]
	):
		return 1.
	return factor


func can_release_self(slot: StringName) -> bool:
	var item = _worn.get(slot)
	if not item:
		return false
	# Equipment which intrinsically has no struggle action must still be
	# removable in rooms without keys, hooks or tools. Do not use allows_active
	# here: an outer layer can temporarily block a perfectly valid struggle.
	if not item.allows(RestraintNet.Method.STRUGGLE):
		return true
	return (
		slot == &"armbinder"
		and item.kind in [RestraintNet.Kind.ARMBINDER, RestraintNet.Kind.REINFORCED_ARMBINDER]
		and item.durability <= maxf(1., item.max_durability * .01)
	)


func release_self(slot: StringName) -> bool:
	if not can_release_self(slot):
		return false
	return _release_slot(slot)


# The room validates the helper's free hands, distance and uninterrupted action.
# The wearer may be unable to use their own hands. Removing through BodyParts
# keeps multi-slot equipment, status effects and the equipment signal in sync.
func release_by_ally(slot: StringName) -> bool:
	if slot == &"upper_rope":
		return release_upper_by_ally()
	return _release_slot(slot)


func release_upper_by_ally() -> bool:
	# A wrist cuff and a rope can share a body point, but use distinct slots.
	# Remove only rope segments. Native removal also drops unsupported chest rope.
	var removed = false
	for point in _worn.keys():
		var piece = _worn.get(point)
		if piece and piece.kind == RestraintNet.Kind.UPPER_ROPE:
			if _release_slot(point):
				removed = true
	return removed


func _release_slot(slot: StringName) -> bool:
	if not _worn.has(slot):
		return false
	var previous = struggling
	struggling = true
	var ok = super._remove_binding(slot)
	struggling = previous
	return ok


# Only actual struggle wear counts. Equipment edits, tightening, loosening
# and restoring a reconnect snapshot never pass through this path.
var net_skills
var pending_wear = {}


func _apply_escape_wear(
	slot: StringName,
	method: RestraintNet.Method,
	damage: float,
	linked_damage: float,
	limit: float,
	adjacent: Array[StringName],
	strength_at: Callable,
	dexterity_at: Callable,
	apply_oil: bool
) -> void:
	var item = binding_at(slot)
	if method != 0 or not item:
		super._apply_escape_wear(
			slot, method, damage, linked_damage, limit, adjacent, strength_at, dexterity_at, apply_oil
		)
		return
	var scaled = damage * net_skills.struggle_factor(item) if is_instance_valid(net_skills) else damage
	var previous = pending_wear
	pending_wear = {}
	# Include linked pieces and hidden sleeve straps. Multi-slot items can
	# have two entries pointing to one object and must only be charged once.
	for point in _worn:
		var piece = _worn[point]
		if piece and not pending_wear.has(piece):
			pending_wear[piece] = [
				point, piece.durability, piece.max_durability, piece.slip_durability, piece.slip_max_durability
			]
	super._apply_escape_wear(
		slot, method, scaled, linked_damage, limit, adjacent, strength_at, dexterity_at, apply_oil
	)
	pending_wear = previous


# Original struggle lowers the maximum and can also clamp the current value.
# Translate the native result to one current-only loss before HUD/replication.
func _finish_durability_change(removed: bool = false) -> void:
	var hits = pending_wear
	pending_wear = {}
	for piece in hits:
		var saved = hits[piece]
		var loss = maxf(saved[2] - piece.max_durability, saved[1] - piece.durability)
		piece.max_durability = saved[2]
		piece.slip_max_durability = saved[4]
		piece.slip_durability = saved[3]
		if loss <= 0.:
			continue
		piece.durability = maxf(0., snappedf(saved[1] - loss, .000001))
		if piece.durability <= 0. and _worn.get(saved[0]) == piece:
			if super._erase_equipment(saved[0]):
				removed = true
		if is_instance_valid(net_skills):
			net_skills.credit(piece, saved[1] - piece.durability)
	super._finish_durability_change(removed)
