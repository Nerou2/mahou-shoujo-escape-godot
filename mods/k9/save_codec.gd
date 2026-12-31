extends RefCounted

const B = preload("res://player/restraint.gd")
const Actions = preload("res://mods/k9/actions.gd")
const C = preload("res://mods/k9/catalog.gd")
const K = preload("res://mods/k9/k9_terms.gd")
const VERSION := 1

static func tag(row: Dictionary, item) -> void:
	if not item.trait_of("k9"): return
	row.k9_id = B.K9_IDS[item.kind]
	if item.kind != B.Kind.K9_TAIL: row.k9_spec = item.k9_spec

# Read only equipment records. Never scan unrelated numeric fields for IDs.
static func _rows(rows, mode: int) -> bool:
	if not rows is Dictionary: return false
	var tail_seen := false
	for slot in rows:
		var row = rows[slot]
		if not slot is StringName and not slot is String: return false
		if not row is Dictionary or not row.get("kind") is int: return false
		if not row.has("k9_id"):
			if B.Traits.of(row.kind, "k9") or row.has("k9_spec"): return false
			if row.has("liner"):
				var inner = row.liner
				if not inner is Dictionary or inner.has("k9_id") or inner.has("k9_spec") or (inner.get("kind") is int and B.Traits.of(inner.kind, "k9")): return false
			continue
		if mode == 0 or row.has("liner") or rows.has(B.SUIT_FRONT): return false
		var id = row.k9_id
		if not id is String or not B.K9_IDS.values().has(id): return false
		if not row.get("has_lock") is bool or not row.get("level") is int: return false
		if row.get("advanced") != false or row.get("navy") != false or row.get("dildo_gag") != false: return false
		for key in ["durability", "max_durability", "slip_max_durability", "slip_durability"]:
			if not row.get(key) is float or not is_finite(row[key]) or row[key] < 0: return false
		if row.durability > row.max_durability or row.slip_durability > row.slip_max_durability: return false
		if id == C.TAIL:
			if tail_seen or row.has("k9_spec") or slot not in B.EGG_SLOTS: return false
			if row.get("egg_site") != &"anus_inner" or row.has_lock or row.level not in [2, 3, 4]: return false
			if not row.get("motor") is Dictionary or not row.motor.has_all(B.Motor.SAVED): return false
			if not row.motor.get("rng") is int or not row.motor.get("interrupts") is Array or row.motor.interrupts.size() != 2: return false
			if row.motor.mode not in B.Motor.Mode.values() or row.motor.tier not in [0, 1, 2, 3]: return false
			tail_seen = true
		else:
			if slot != (&"armbinder" if id == C.FRONT else &"thigh_root"): return false
			var spec = row.get("k9_spec")
			if not spec is String or not C.PAWS.has(spec) or (spec == C.PLUS and mode != 3): return false
			if row.has("motor") or row.level < 1 or row.level > B.MAX_LEVEL: return false
		row.kind = B.K9_IDS.find_key(id)
	for point in [&"armbinder", &"thigh_root"]:
		if rows.has(point) and B.Traits.of(rows[point].kind, "k9") and Actions.conflicts(rows[point].kind, rows): return false
	return true

static func decode(data: Dictionary) -> bool:
	var terms = data.get("terms", {})
	if not terms is Dictionary: return false
	var mode = terms.get(K.KEY, 0)
	if not mode is int or mode < 0 or mode > 3: return false
	if mode != 0 or data.has("k9"):
		var state = data.get("k9")
		if not state is Dictionary or not state.get("version") is int or state.version != VERSION or mode == 0: return false
		if not state.get("prone") is bool or not state.get("ack") is bool: return false
	if not data.get("actor") is Dictionary or not data.get("shift") is Dictionary: return false
	if not _rows(data.actor.get("wear"), mode) or not _rows(data.shift.get("loadout"), mode): return false
	var trial = data.get("trial", {})
	if not trial is Dictionary: return false
	if trial.has("removed") and (not trial.has("slot") or not _rows({trial.slot: trial.removed}, mode)): return false
	return true
