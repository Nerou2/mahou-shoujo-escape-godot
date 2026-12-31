extends Resource

const Binding := preload("res://player/restraint.gd")
enum Rarity { COMMON = 1, UNCOMMON, RARE }
const RECORDING_LIMIT := 3
const SHARD_LIMIT := 3
const KEY_LIMIT := 6
const CARD_LIMIT := 4
@export_storage var is_shard := false
enum Category { DOCUMENT, RECORDING, TOOL, KEY }
const RARITY_NAMES := ["", "普通", "罕见", "稀有"]
const CATEGORY_NAMES := ["资料", "音像", "道具", "钥匙"]
enum Height { LOW = 1, MEDIUM = 2, HIGH = 4 }
const HEIGHT_NAMES := {Height.HIGH: "高", Height.MEDIUM: "中", Height.LOW: "低"}

@export var is_needle := false
@export var is_garter := false
enum Relic { NONE, ORB, DAGGER, SILENCE, WATCH, STONE }
var relic := Relic.NONE
var stored_mana := 0.0
var opened := false:
	set(value):
		opened = value
		if supply_id == &"energy_pouch":
			display_name = "能量饮料袋（已开封）" if opened else "能量饮料袋"
@export var display_name: String
@export var icon: Texture2D
@export var inspect_model: PackedScene
@export var inspection_note: String
var note_arguments: Array = []
@export var display_upright := false
@export var pixel_inspection := false
@export var exposed_blade_length := 0.0
@export var installable := true
@export var use_time_factor := 1.0
@export var maximum_uses := 1
@export var reusable := false
var residence_only := false
var enchanted := false
@export var key_for: StringName = &""
@export var use_method := Binding.Method.CUT
@export var effect_fraction := 0.0
# Recording stacks share a rarity. Each member keeps its own skill.
@export var rarity := Rarity.COMMON
@export var tier := 1
@export var recording_id: StringName
var stock_rooms: Array = []
var supply_id: StringName
@export var document_id: StringName
var handover_room := ""
@export var quantity := 1
# Preserve source identities when custody restocks the original containers.
var stack_members: Array[Resource] = []

func category() -> Category:
	if document_id: return Category.DOCUMENT
	if recording_id: return Category.RECORDING
	if use_method == Binding.Method.KEY: return Category.KEY
	return Category.TOOL

func category_label() -> String:
	return CATEGORY_NAMES[category()]

func rarity_label() -> String:
	return RARITY_NAMES[rarity]

func key_group() -> StringName:
	if use_method != Binding.Method.KEY: return &""
	if is_vault_card() or String(key_for).begins_with("access_") or key_for == &"exit_access": return &"card"
	if key_for == &"restraint": return &"restraint"
	if key_for == &"" and not reusable: return &"master"
	if String(key_for).begins_with("room_"): return &"room"
	if String(key_for).begins_with("safe_"): return &"safe"
	return &""

func key_limit() -> int:
	return CARD_LIMIT if key_group() == &"card" else KEY_LIMIT

func stackable() -> bool:
	return is_shard or document_id != &"" or recording_id != &"" or key_group() != &""

func stack_items() -> Array:
	return [self] + stack_members

func documents() -> Array:
	return stack_items() if document_id else []

func mixed_stack() -> bool:
	for file in stack_members:
		if file.document_id != document_id or file.recording_id != recording_id or file.key_for != key_for:
			return true
	return false

func localized_name() -> String:
	if String(key_for).begins_with("safe_"):
		var parts := String(key_for).trim_prefix("safe_").rsplit("_",false,1)
		if parts.size() == 2 and parts[1].is_valid_int():
			return tr("%s%d号保险柜钥匙") % [tr(parts[0]),int(parts[1])]
	return tr(display_name)

func stack_name() -> String:
	if not mixed_stack(): return localized_name()
	if use_method == Binding.Method.KEY:
		if key_group() == &"card": return "卡片"
		return "房间钥匙" if key_group() == &"room" else "保险柜钥匙"
	return "录像带" if recording_id else "资料"

func inventory_label() -> String:
	if quantity == 1 and use_method == Binding.Method.KEY: return localized_name()
	return "%s ×%d" % [tr(stack_name()), quantity] if stackable() else tr(display_name)

func localized_note() -> String:
	if not note_arguments.is_empty(): return tr(inspection_note) % note_arguments
	if not is_vault_card(): return tr(inspection_note)
	var parts := inspection_note.rsplit("　",true,1)
	return tr(parts[0]) + ("　" + parts[1] if parts.size() == 2 else "")

func stack_summary() -> String:
	if not mixed_stack():
		return ""
	if use_method == Binding.Method.KEY:
		var names := PackedStringArray()
		var cards := key_group() == &"card"
		for key in stack_items():
			names.append(key.localized_note() if key.is_vault_card() else key.localized_name())
		return ("\n" if cards else tr("、")).join(names)
	var counts := {}
	var types := {}
	for file in stack_items():
		var id: StringName = file.recording_id if recording_id else file.document_id
		types[id] = file
		counts[id] = counts.get(id, 0) + 1
	var lines := PackedStringArray()
	for id in types:
		var file = types[id]
		lines.append("%s ×%d　%s" % [tr(file.display_name), counts[id], tr(file.rarity_label())])
	return "\n".join(lines)

var _pick_bonus := 0
var last_pick_use: bool:
	get: return _pick_bonus == 1 and remaining_uses == 1
var uses_spent := 0
var remaining_uses: int:
	get: return maximum_uses - uses_spent
var height: int = Height.LOW

func usable() -> bool:
	return remaining_uses > 0 and (is_needle or effect_fraction > 0.0 or use_method in [Binding.Method.KEY, Binding.Method.PICK])

static func is_room_code(code: StringName) -> bool:
	return String(code).begins_with("room_") or String(code).begins_with("access_") or String(code).begins_with("pin_")

func is_vault_card() -> bool:
	return String(key_for).begins_with("pin_")

func is_room_key() -> bool:
	return is_room_code(key_for)

func matching_key(code: StringName) -> Resource:
	if not code or use_method != Binding.Method.KEY: return null
	if key_for == code: return self
	for key in stack_members:
		if key.key_for == code: return key
	return null

func has_key(code: StringName) -> bool:
	return matching_key(code) != null

# Keep every original resource intact, including the one representing the stack.
func detach_key(member: Resource) -> Resource:
	if member != self:
		stack_members.erase(member)
		quantity -= 1
		member.height = height
		return self
	if stack_members.is_empty(): return null
	var next: Resource = stack_members.pop_front()
	next.height = height
	next.stack_members.append_array(stack_members)
	next.quantity = quantity - 1
	stack_members.clear()
	quantity = 1
	return next

func recall_pins(cards: Dictionary) -> Resource:
	if key_group() != &"card": return self
	var remaining: Resource = self
	for member in stack_items():
		if member.is_vault_card():
			cards[member.key_for] = member
			remaining = remaining.detach_key(member)
	return remaining

func opens_lock(lock_kind: StringName) -> bool:
	if String(lock_kind).begins_with("pin_"): return false
	if String(lock_kind).begins_with("access_") or lock_kind == &"exit_access":
		var card := matching_key(lock_kind)
		return card != null and card.usable()
	if not usable() or not lock_kind or use_method not in [Binding.Method.KEY, Binding.Method.PICK]:
		return false
	return not key_for or has_key(lock_kind)

func can_use_on(binding: Binding, point: StringName = &"") -> bool:
	if binding and binding.kind == Binding.Kind.LATEX_SUIT_II:
		if point not in Binding.SUIT_HANDS or not usable(): return false
		if binding.leaking: return not is_needle and use_method == Binding.Method.CUT
		return is_needle or ((is_shard or enchanted) and rarity == Rarity.RARE)
	if is_needle: return false
	if use_method in [Binding.Method.KEY, Binding.Method.PICK]:
		return binding.locked_at(point) and opens_lock(binding.lock_kind)
	return usable() and binding.allows(use_method)

func apply_pick_limit(dexterity: int, last_use := false) -> void:
	if use_method != Binding.Method.PICK: return
	var base := maximum_uses - _pick_bonus
	# A tool extracted on its bonus use must survive a change of build.
	_pick_bonus = int(dexterity >= 5 or (last_use and uses_spent == base))
	maximum_uses = base + _pick_bonus

func use_once() -> float:
	if not usable():
		return 0.0
	if quantity > 1 and (is_shard or (use_method == Binding.Method.KEY and not reusable)):
		stack_members.pop_back()
		quantity -= 1
	elif not reusable:
		uses_spent += 1
	return effect_fraction

func wear_label() -> String:
	return "∞" if reusable else "%d/%d" % [remaining_uses, maximum_uses]

func height_label() -> String:
	return format_heights(height)

static func format_heights(heights: int) -> String:
	var labels := PackedStringArray()
	for level: int in HEIGHT_NAMES:
		if heights & level:
			labels.append(TranslationServer.translate(HEIGHT_NAMES[level]))
	return String(TranslationServer.translate("、")).join(labels)

func description() -> String:
	if relic or pixel_inspection and supply_id and not usable():
		return tr(display_name) + " · " + tr(rarity_label()) + "\n" + tr(inspection_note)
	if is_garter: return tr(display_name) + " · " + tr("罕见") + "\n" + tr(inspection_note)
	if stackable():
		var summary := stack_summary()
		return tr("%s　高度 %s") % [inventory_label(), height_label()] + ("\n" + summary if summary else "")
	return tr("%s　高度 %s　耐久 %s") % [tr(display_name), height_label(), wear_label()]
