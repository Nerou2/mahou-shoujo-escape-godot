extends RefCounted

# Wire record: [kind, local catalog entry, uses spent, height mask, ...].
# Keep the resource graph local. A sender never supplies a path or a script.
const FieldItems = preload("res://multiplayer/expedition/field_items.gd")
const Loot = preload("res://factory_loot.gd")
const Item = preload("res://items/item.gd")
const Actor = preload("res://player/player.gd")
const Capsule = preload("res://items/shock_capsule.gd")
const BASE_ITEMS = [Loot.Wire, Loot.Saw, Loot.Knife, Loot.Oil, Loot.Card, Loot.Key, Loot.BindingKey]
const TAPES = Loot.Skills.COMMON + Loot.Skills.UNCOMMON + Loot.Skills.RARE + ["punch", "kick"]
const MAX_STACK = 256
enum Kind { TOOL, DOCUMENT, RECORDING, LOCK, MASTER, BINDING, REMOTE, GARTER, CAPSULE, SUMMONED, BASE, FIELD }


static func _file_index(code):
	for i in Loot.FILES.size():
		if Loot.FILES[i][0] == code:
			return i
	return -1


static func _skill_ok(code):
	return (
		code is String and code.length() <= 32 and (Loot.RECORDINGS.has(code) or Loot.LEGACY_RECORDINGS.has(code))
	)


static func is_summoned(item):
	return item is Item and item.display_name == "魔力小刀"


# The high five bits identify the individual document or tape. For tapes,
# zero still means another copy of the top recording. The low bits hold height.
static func _media(item):
	var members = PackedByteArray()
	if item.stack_members.size() >= MAX_STACK or item.quantity != 1 + item.stack_members.size():
		return []
	if item.recording_id and item.quantity > Item.RECORDING_LIMIT:
		return []
	for member in item.stack_members:
		if not member is Item or member.height < 1 or member.height > 7:
			return []
		if member.quantity != 1 or not member.stack_members.is_empty():
			return []
		var index = 0
		if item.document_id:
			index = _file_index(member.document_id)
			if index < 0 or index >= 32:
				return []
		else:
			if not member.recording_id or member.rarity != item.rarity or member.tier != item.tier:
				return []
			if member.recording_id != item.recording_id:
				index = TAPES.find(String(member.recording_id)) + 1
				if index <= 0 or index >= 32:
					return []
		members.append((index << 3) | member.height)
	if item.document_id:
		var doc = _file_index(item.document_id)
		if doc < 0:
			return []
		return [Kind.DOCUMENT, doc, item.uses_spent, item.height, members]
	var code = String(item.recording_id)
	if not _skill_ok(code):
		return []
	return [Kind.RECORDING, code, item.uses_spent, item.height, members, item.tier]


static func encode(item, run_seconds = 0.0) -> Array:
	if not item is Item:
		return []
	var spent = item.uses_spent
	var h = item.height
	if h < 1 or h > 7 or spent < 0 or spent > item.maximum_uses:
		return []
	var supply = FieldItems.kind(item)
	if supply >= 0:
		if not FieldItems.remaining(item):
			return []
		return [Kind.FIELD, supply, spent, h, FieldItems.token(item)]
	if item.stackable():
		return _media(item)
	if item is Loot.Remote:
		return [Kind.REMOTE, int(item.rarity), spent, h, maxf(0., item.ready_at - run_seconds)]
	if item is Capsule:
		return [Kind.CAPSULE, 0, spent, h]
	if item.is_garter:
		return [Kind.GARTER, 0, spent, h]
	if is_summoned(item):
		return [Kind.SUMMONED, item.maximum_uses, spent, h]
	for i in Loot.TOOLS.size():
		if item.display_name == Loot.TOOLS[i][1] and item.maximum_uses == Loot.TOOLS[i][2]:
			return [Kind.TOOL, i, spent, h]
	if item.category() == Item.Category.KEY:
		if item.key_for == &"":
			return [Kind.MASTER, 0, spent, h]
		if item.key_for == Loot.BindingKey.key_for:
			return [Kind.BINDING, 0, spent, h]
		var code = String(item.key_for)
		if _lock_ok(code):
			return [Kind.LOCK, code, spent, h]
	for i in BASE_ITEMS.size():
		var base = BASE_ITEMS[i]
		if item.display_name == base.display_name and item.key_for == base.key_for:
			return [Kind.BASE, i, spent, h]
	return []


static func _lock_ok(code):
	if not code is String or code.length() > 64:
		return false
	var parts = code.split("_")
	if parts.size() == 2 and parts[0] == "pin":
		return parts[1] in Loot.Vaults.ROOMS
	if parts.size() < 2 or parts[0] not in ["access", "safe", "room"]:
		return false
	if parts[0] == "safe":
		if parts.size() != 3 or parts[2].length() > 3 or not parts[2].is_valid_int() or parts[2].to_int() <= 0:
			return false
	elif parts.size() != 2:
		return false
	if parts[1].is_empty():
		return false
	for i in code.length():
		var c = code.unicode_at(i)
		if c < 32 or c in [47, 58, 60, 62, 92, 127, 8232, 8233, 8238]:
			return false
	return true


static func _lock(code, vault_seed):
	if not _lock_ok(code):
		return null
	var parts = code.split("_")
	var label = parts[1]
	# Use the host's current vault seed, never a PIN supplied by a peer.
	if parts[0] == "pin":
		return Loot.Vaults.card(label, vault_seed)
	if parts[0] == "access":
		return Loot.access_card(label, StringName(code))
	if parts[0] == "safe":
		label += parts[2] + "号保险柜"
	return Loot.key_for(label, StringName(code))


static func _decode_media(row):
	var doc = row[0] == Kind.DOCUMENT
	if row.size() != (5 if doc else 6) or not row[4] is PackedByteArray or row[4].size() >= MAX_STACK:
		return null
	var value = row[1]
	if doc:
		if not value is int or value < 0 or value >= Loot.FILES.size():
			return null
	else:
		if not _skill_ok(value) or not row[5] is int or row[5] < 1 or row[5] > 3:
			return null
		if row[4].size() >= Item.RECORDING_LIMIT:
			return null
	var result = Loot.document(value) if doc else Loot.recording(StringName(value), row[5])
	if not doc and result.tier != row[5]:
		return null
	for packed in row[4]:
		var index = packed >> 3
		if (packed & 7) == 0:
			return null
		var member
		if doc:
			if index >= Loot.FILES.size():
				return null
			member = Loot.document(index)
		else:
			if index > TAPES.size():
				return null
			var code = TAPES[index - 1] if index else value
			member = Loot.recording(StringName(code), row[5])
			if member.rarity != result.rarity:
				return null
		member.height = packed & 7
		result.stack_members.append(member)
	result.quantity = 1 + result.stack_members.size()
	return result


static func _make(row, run_seconds, vault_seed):
	var kind = row[0]
	var value = row[1]
	if kind == Kind.FIELD:
		if row.size() != 5 or not row[4] is int or row[4] < 0 or row[4] > 2147483647:
			return null
		var field = FieldItems.make(value)
		if not field or row[2] >= field.maximum_uses:
			return null
		field.set_meta(&"field_uid", row[4])
		return field
	if kind in [Kind.DOCUMENT, Kind.RECORDING]:
		return _decode_media(row)
	if kind == Kind.REMOTE:
		if row.size() != 5 or not value is int or value not in [Item.Rarity.COMMON, Item.Rarity.RARE]:
			return null
		var cooldown = row[4]
		if (
			typeof(cooldown) not in [TYPE_INT, TYPE_FLOAT]
			or not is_finite(cooldown)
			or cooldown < 0
			or cooldown > 10000000.
		):
			return null
		var device = Loot.Remote.new(value == Item.Rarity.RARE)
		device.ready_at = run_seconds + cooldown if cooldown > 0 else 0.
		return device
	if row.size() != 4:
		return null
	if kind == Kind.LOCK:
		return _lock(value, vault_seed)
	if not value is int or value < 0:
		return null
	if kind == Kind.TOOL:
		return Loot.tool(value) if value < Loot.TOOLS.size() else null
	if kind == Kind.BASE:
		return BASE_ITEMS[value].duplicate() if value < BASE_ITEMS.size() else null
	if kind == Kind.SUMMONED:
		if value < Actor.BLADE_USES or value > Actor.BLADE_USES + 2:
			return null
		return Actor.make_magic_knife(value)
	if value != 0:
		return null
	match kind:
		Kind.MASTER:
			return Loot.master_key()
		Kind.BINDING:
			return Loot.restraint_key()
		Kind.GARTER:
			return Loot.garter()
		Kind.CAPSULE:
			return Loot.Capsule.duplicate()
	return null


static func decode(data, run_seconds = 0.0, vault_seed = -1):
	if not data is Array or data.size() < 4 or data.size() > 6:
		return null
	if not data[0] is int or not data[2] is int or not data[3] is int:
		return null
	if data[2] < 0 or data[2] > 100 or data[3] < 1 or data[3] > 7:
		return null
	var item = _make(data, run_seconds, vault_seed)
	if not item is Item or data[2] > item.maximum_uses:
		return null
	item.uses_spent = data[2]
	item.height = data[3]
	return item
