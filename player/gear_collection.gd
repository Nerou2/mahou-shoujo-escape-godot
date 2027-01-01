extends RefCounted

const B := preload("res://player/restraint.gd")
const Upper := B.Upper

# A pattern contains the variant, not a copy of wear, locks or battery state.
static func pattern(slot: StringName, item: B) -> Dictionary:
	if item.upper_rope: slot = Upper.WRIST_SLOT
	elif item.trait_of("full_suit"): slot = B.SUIT_FRONT
	elif item.trait_of("plain_tie") and not item.is_chest_rope:
		slot = &"palm" if B.kind_for(&"palm",item.family)==item.kind else &"wrist"
	elif slot in B.CHEST_SLOTS: slot = &"nipples"
	elif slot in B.TAPE_HANDS: slot = B.TAPE_HANDS[0]
	elif item.gear: slot = item.gear.covered[0]
	elif item.trait_of("egg_slot"): slot = B.EGG_SLOTS[0]
	var entry := {"kind":item.kind,"level":item.level,"slot":slot}
	if item.upper_rope:
		entry.front = item.upper_rope.front
		entry.back = item.upper_rope.back
	if item.dildo_gag: entry.deep = true
	if item.k9_spec: entry.spec = item.k9_spec
	if item.charm: entry.charm = item.charm
	return entry

static func iron_suit() -> Dictionary:
	return pattern(B.SUIT_FRONT,B.new(B.Kind.LATEX_SUIT_II))

static func _collectible(body, slot: StringName, item: B) -> bool:
	if item.kind==B.Kind.LATEX_SUIT_II: return false
	if slot in body.BAND_SITES or slot==B.PLUG_CORE: return false
	return slot not in Upper.SHOULDERS or item.upper_rope != null

# Capture physical gear before changing scenes, including layers hidden by transformation.
static func at_gate(body, defeated_iron: bool) -> Array:
	var entries := []
	for slot in body._worn:
		var item: B = body._worn[slot]
		if not _collectible(body,slot,item): continue
		var entry := pattern(slot,item)
		if entry not in entries: entries.append(entry)
		if item.liner:
			var inner := pattern(slot,item.liner)
			if inner not in entries: entries.append(inner)
	if defeated_iron: entries.append(iron_suit())
	return entries

static func released(body, slot: StringName, item: B, event: StringName) -> Dictionary:
	if event not in [&"escaped",&"slipped",&"removed",&"untied",&"unlocked_removed",&"detached",&"unzipped"]: return {}
	if item.was_cut or not _collectible(body,slot,item): return {}
	for remaining in body._worn.values():
		if remaining==item: return {}
		if item.upper_rope and remaining.upper_rope==item.upper_rope: return {}
		if slot in B.TAPE_HANDS and remaining.kind==item.kind: return {}
	return pattern(slot,item)

static func valid(entries: Variant) -> bool:
	if not entries is Array: return false
	for entry in entries:
		if not entry is Dictionary or not entry.get("kind") is int or B.Traits.row(entry.kind).is_empty(): return false
		if not entry.get("slot") is StringName or not entry.get("level") is int or entry.level<0 or entry.level>B.MAX_LEVEL: return false
		if entry.kind==B.Kind.UPPER_ROPE and (entry.get("front") not in Upper.Front.values() or entry.get("back") not in Upper.Back.values()): return false
		if B.Traits.of(entry.kind,"k9_paw") and not B.K9Catalog.PAWS.has(entry.get("spec")): return false
		if not entry.get("deep",false) is bool or entry.get("charm",0) not in B.Charm.values(): return false
	return true

static func make(entry: Dictionary) -> B:
	var graded := B.Traits.of(entry.kind,"upgradable")>0
	var base := 0 if graded or entry.level==B.Traits.row(entry.kind).grade else int(entry.level)
	if entry.slot==B.MUZZLE or entry.slot==B.WAND or B.Traits.of(entry.kind,"egg_slot"): base = entry.level
	var item := B.new(entry.kind,base,graded and entry.level==3,entry.get("spec",""))
	item.navy = graded and entry.level==4
	item.dildo_gag = entry.get("deep",false)
	item.charm = entry.get("charm",0)
	item.is_chest_rope = B.is_chest_rope_at(entry.slot,item.kind)
	if entry.kind==B.Kind.UPPER_ROPE:
		item.upper_rope = Upper.new(entry.front,entry.back,entry.level)
	return item
