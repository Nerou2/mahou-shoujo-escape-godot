extends RefCounted

const Item := preload("res://items/item.gd")
enum Slot { MOUTH, LEFT_HAND, RIGHT_HAND, FEET }
enum FootMode { FREE, SOLE_BOUND, TOES_BOUND, DISABLED }
enum Part { MOUTH, HANDS, FEET }
const PART_BY_SLOT := [Part.MOUTH, Part.HANDS, Part.HANDS, Part.FEET]
const LABELS := ["口部", "左手", "右手", "足部"]
const DEFAULT_SLOT := Slot.LEFT_HAND

signal received(item: Item, slot: int)
signal pocket_used
signal changed
signal swapped(source: Slot, destination: Slot)
signal feet_occupancy_changed
signal foot_overflow(item: Item)
var selected := DEFAULT_SLOT
var foot_mode := FootMode.FREE
var feet_enabled: bool:
	get: return foot_mode != FootMode.DISABLED
var mouth_enabled := true
var hand_capacity := 2
var handle_slot := -1
var _contents: Array[Item] = []
const BASE_POCKETS := 2
const MAX_POCKETS := BASE_POCKETS + 2
# Thigh indices stay fixed even when the active pocket row is shorter.
const THIGH_START := Slot.FEET + 1 + MAX_POCKETS
var pockets: Array[Item] = []
var thighs: Array[Item] = [null, null]
var garter: Item
signal thigh_load_changed(count: int)
var can_access_pocket: Callable

static func pocket_capacity(magic: int) -> int:
	return BASE_POCKETS + int(magic >= 5) + int(magic >= 10)

static func is_thigh(slot: int) -> bool:
	return slot == THIGH_START or slot == THIGH_START + 1

func find_supply(id: StringName) -> int:
	for slot in THIGH_START + thighs.size():
		var held := drag_item(slot)
		if held and held.supply_id == id: return slot
	return -1

func consume_supply(id: StringName) -> bool:
	var slot := find_supply(id)
	if slot < 0: return false
	if slot < Slot.size():
		remove_at(slot)
		return true
	if is_thigh(slot):
		thighs[slot - THIGH_START] = null
		thigh_load_changed.emit(thigh_count())
	else:
		pockets[slot - Slot.size()] = null
	changed.emit()
	return true

func carries_relic(kind: Item.Relic) -> bool:
	return carried_relic(kind) != null

func carried_relic(kind: int) -> Item:
	for item in _contents:
		if item and item.relic == kind: return item
	for item in thighs:
		if item and item.relic == kind: return item
	return null

func thigh_count() -> int:
	return thighs.size() - thighs.count(null)

func move_thigh_item(hand: int, slot: int, storing: bool, height_at: int) -> void:
	var index := slot - THIGH_START
	var source := _contents if storing else thighs
	var target := thighs if storing else _contents
	var src := hand if storing else index
	var dst := index if storing else hand
	var item := source[src]
	source[src] = null
	if target[dst]:
		_merge_stack(target[dst], item)
	else:
		target[dst] = item
		item.height = height_at
	thigh_load_changed.emit(thigh_count())
	changed.emit()

func empty_thighs() -> Array[Item]:
	var dropped: Array[Item] = []
	for item in thighs:
		if item: dropped.append(item)
	if not dropped.is_empty():
		thighs.fill(null)
		thigh_load_changed.emit(0)
		changed.emit()
	return dropped

func drag_item(slot: int) -> Item:
	if is_thigh(slot): return thighs[slot - THIGH_START]
	if slot < Slot.size(): return item_at(slot)
	var index := slot - Slot.size()
	return pockets[index] if index < pockets.size() else null

func can_move_pocket_item(source: int, destination: int, allow_swap := true) -> bool:
	var held := mini(source,destination)
	var pocket := maxi(source,destination) - Slot.size()
	if held < 0 or held >= Slot.size() or pocket < 0 or pocket >= pockets.size(): return false
	if not slot_enabled(held) or held == handle_slot: return false
	var item := drag_item(source)
	var target := drag_item(destination)
	if not item: return false
	if can_stack(target,item): return _fits_slot(destination,item,true)
	return (not target or allow_swap) and _fits_slot(destination,item) and _fits_slot(source,target)

func pocket_action(source: int, destination: int) -> String:
	var target := drag_item(destination)
	if target: return "合并" if can_stack(target,drag_item(source)) else "交换"
	return "存入背包" if destination >= Slot.size() else tr("取到%s") % tr(slot_label(destination))

func move_pocket_item(source: int, destination: int, height_at: int) -> void:
	if not can_move_pocket_item(source, destination): return
	var old_feet := feet_occupied()
	var item := drag_item(source)
	var target := drag_item(destination)
	var held := mini(source,destination)
	var index := maxi(source,destination) - Slot.size()
	if can_stack(target,item):
		_merge_stack(target, item)
		if source == held: _contents[held] = null
		else: pockets[index] = null
	else:
		# Commit both sides before charging once or notifying gear and inventory listeners.
		var incoming := pockets[index]
		pockets[index] = _contents[held]
		_contents[held] = incoming
		if incoming: incoming.height = height_at
	pocket_used.emit()
	if old_feet != feet_occupied():
		feet_occupancy_changed.emit()
	changed.emit()

func _init() -> void:
	_contents.resize(Slot.size())
	pockets.resize(BASE_POCKETS)

func select(slot: Slot) -> void:
	if slot != selected and slot_enabled(slot):
		selected = slot
		changed.emit()

func slot_enabled(slot: Slot) -> bool:
	match slot:
		Slot.LEFT_HAND: return hand_capacity > 0
		Slot.RIGHT_HAND: return hand_capacity == 2
		Slot.FEET: return feet_enabled
	return slot == Slot.MOUTH and mouth_enabled

func can_use_slot(slot: Slot, toes_suffice := false) -> bool:
	if slot != Slot.FEET: return slot_enabled(slot)
	return foot_mode == FootMode.FREE or (toes_suffice and foot_mode == FootMode.SOLE_BOUND)

func can_install(slot: Slot) -> bool:
	if not can_use_slot(slot, true): return false
	var item := item_at(slot)
	return item != null and item.installable

static func _rare_consumable(item: Item) -> bool:
	return item.rarity == Item.Rarity.RARE and not item.reusable and item.category() in [Item.Category.TOOL, Item.Category.KEY]

func _fits_slot(slot: int, item: Item, merging := false) -> bool:
	if slot >= Slot.size() and item and item.residence_only: return false
	if slot != Slot.FEET or foot_mode == FootMode.FREE or not item: return true
	return feet_enabled and not merging and item.quantity == 1 and not _rare_consumable(item)

func slot_label(slot: Slot) -> String:
	return "双手" if is_hand(slot) and hand_capacity < 2 else LABELS[slot]

static func is_hand(slot: int) -> bool:
	return slot == Slot.LEFT_HAND or slot == Slot.RIGHT_HAND

func select_next(direction := 1) -> void:
	for offset in range(1, Slot.size()):
		var next := posmod(selected + offset * direction, Slot.size()) as Slot
		if slot_enabled(next):
			select(next)
			return

func set_limits(hands: int, feet: FootMode, mouth: bool) -> Array[Item]:
	var dropped: Array[Item] = []
	if hand_capacity == hands and foot_mode == feet and mouth_enabled == mouth:
		return dropped
	var had_foot_item := feet_occupied()
	hand_capacity = hands
	foot_mode = feet
	mouth_enabled = mouth
	if hands == 1:
		# When hands merge, keep the gripping hand's item before the selected one.
		var preferred := handle_slot if is_hand(handle_slot) else selected
		if handle_slot == Slot.RIGHT_HAND:
			handle_slot = Slot.LEFT_HAND
		if _contents[Slot.RIGHT_HAND] and (not _contents[Slot.LEFT_HAND] or preferred == Slot.RIGHT_HAND):
			var previous := _contents[Slot.LEFT_HAND]
			_contents[Slot.LEFT_HAND] = _contents[Slot.RIGHT_HAND]
			_contents[Slot.RIGHT_HAND] = previous
		if selected == Slot.RIGHT_HAND:
			selected = Slot.LEFT_HAND
	for slot: Slot in Slot.values():
		if _contents[slot] and not slot_enabled(slot):
			dropped.append(_contents[slot])
			_contents[slot] = null
	var foot_item := _contents[Slot.FEET]
	if foot_item and not _fits_slot(Slot.FEET, foot_item):
		if _rare_consumable(foot_item):
			_contents[Slot.FEET] = null
			foot_overflow.emit(foot_item)
		else:
			# detach_key keeps the original item and returns the remaining stack.
			foot_overflow.emit(foot_item.detach_key(foot_item))
	if not slot_enabled(selected):
		for slot in [Slot.LEFT_HAND, Slot.MOUTH, Slot.FEET]:
			if slot_enabled(slot):
				selected = slot
				break
	changed.emit()
	if had_foot_item != feet_occupied():
		feet_occupancy_changed.emit()
	return dropped

func feet_occupied() -> bool:
	return _contents[Slot.FEET] != null

var bell_hand := -1

func has_room(slot: Slot) -> bool:
	return slot != bell_hand and _accepts(slot, -1)

func has_empty_slot() -> bool:
	for slot in _contents.size():
		if has_room(slot):
			return true
	return false

func moves_to_side(slot: Slot) -> bool:
	if is_hand(slot):
		return not has_room(Slot.LEFT_HAND) and not has_room(Slot.RIGHT_HAND)
	if slot == Slot.MOUTH:
		return mouth_enabled and item_at(slot) != null
	return slot == Slot.FEET and not feet_enabled

func can_hold_handle(slot: int) -> bool:
	return handle_slot < 0 and can_use_slot(slot) and (is_hand(slot) or item_at(slot) == null)

func hold_handle(slot: int) -> bool:
	if not can_hold_handle(slot):
		return false
	handle_slot = slot
	changed.emit()
	return true

func release_handle() -> void:
	handle_slot = -1
	changed.emit()

func use_held(slot: int, toes_suffice := false) -> void:
	if slot < Slot.size() and not can_use_slot(slot, toes_suffice): return
	var item := drag_item(slot)
	item.use_once()
	if item.remaining_uses <= 0 and slot >= Slot.size():
		pockets[slot - Slot.size()] = null
		changed.emit()
	elif item.remaining_uses <= 0:
		remove_at(slot)
	elif not item.reusable:
		changed.emit()

# Return cards before drawing protected slots, including cards in magic pockets.
func recall_vault_cards() -> Dictionary:
	var had_feet := feet_occupied()
	var load_before := thigh_count()
	var cards := {}
	for slots in [_contents, pockets, thighs]:
		for i in slots.size():
			if slots[i]: slots[i] = slots[i].recall_pins(cards)
	if had_feet != feet_occupied(): feet_occupancy_changed.emit()
	if load_before != thigh_count(): thigh_load_changed.emit(thigh_count())
	if not cards.is_empty(): changed.emit()
	return cards

func custody_protection(rank: int, rng: RandomNumberGenerator) -> Array[int]:
	var keep: Array[int] = []
	if rank <= 0: return keep
	for slot in Slot.values():
		if slot_enabled(slot) and item_at(slot): keep.append(slot)
	if rank < 3:
		while keep.size() > rank: keep.remove_at(rng.randi_range(0,keep.size()-1))
	return keep

func confiscate_one(include_thighs: bool) -> Item:
	# A field search takes one physical item, never an entire stack or a pocket.
	for thigh in [false, true]:
		if thigh and not include_thighs: break
		var slots := thighs if thigh else _contents
		for i in slots.size():
			var item := slots[i]
			if not item: continue
			slots[i] = item.detach_key(item)
			if not slots[i]:
				if thigh: thigh_load_changed.emit(thigh_count())
				elif i == Slot.FEET: feet_occupancy_changed.emit()
			changed.emit()
			return item
	return null

func confiscate(include_pockets := true, keep: Array[int] = []) -> Array[Item]:
	var seized := empty_thighs()
	var had_feet := feet_occupied()
	for slot in Slot.values():
		if slot in keep or not _contents[slot]: continue
		seized.append(_contents[slot])
		_contents[slot] = null
	if include_pockets:
		for item in pockets:
			if item: seized.append(item)
		pockets.fill(null)
	if not seized.is_empty():
		if had_feet != feet_occupied(): feet_occupancy_changed.emit()
		changed.emit()
	return seized

func remove_at(slot: Slot, member: Item = null) -> Item:
	var item := item_at(slot)
	if item:
		if member and (not item.key_group() or (member != item and member not in item.stack_members)):
			return null
		_contents[slot] = item.detach_key(member) if member else null
		if slot == Slot.FEET and not _contents[slot]:
			feet_occupancy_changed.emit()
		changed.emit()
	return member if item and member else item

func item_at(slot: Slot) -> Item:
	return _contents[slot]

func can_swap_held(source: Slot, destination: Slot) -> bool:
	if source == destination or destination == handle_slot or not slot_enabled(destination): return false
	var moving := item_at(source)
	var returning := item_at(destination)
	if can_stack(returning, moving):
		return _fits_slot(destination, moving, true)
	return _fits_slot(destination, moving) and _fits_slot(source, returning)

func swap_held(source: Slot, destination: Slot, source_height: int, destination_height: int) -> void:
	if not can_swap_held(source, destination): return
	# Publish only after both contents, their heights and the active slot agree.
	var had_foot_item := feet_occupied()
	var moving := _contents[source]
	var returning := _contents[destination]
	if can_stack(returning, moving):
		_merge_stack(returning, moving)
		_contents[source] = null
	else:
		_contents[source] = returning
		_contents[destination] = moving
		moving.height = destination_height
		if returning:
			returning.height = source_height
	selected = destination
	if feet_occupied() != had_foot_item:
		feet_occupancy_changed.emit()
	changed.emit()
	swapped.emit(source, destination)

static func same_stack_type(target: Item, item: Item) -> bool:
	if not target or not item or target == item: return false
	if item.use_method == Item.Binding.Method.KEY:
		var group := item.key_group()
		return group != &"" and target.key_group() == group
	if item.is_shard or target.is_shard:
		return item.is_shard and target.is_shard and target.rarity == item.rarity
	if item.document_id: return target.document_id != &""
	return item.recording_id != &"" and target.recording_id != &"" and target.rarity == item.rarity

static func can_stack(target: Item, item: Item) -> bool:
	if not same_stack_type(target, item): return false
	var total := target.quantity + item.quantity
	if item.use_method == Item.Binding.Method.KEY: return total <= item.key_limit()
	if item.is_shard: return total <= Item.SHARD_LIMIT
	return item.document_id != &"" or total <= Item.RECORDING_LIMIT

func _merge_stack(stack: Item, incoming: Item) -> void:
	# Custody and save/load need the identity of every original item.
	stack.quantity += incoming.quantity
	stack.stack_members.append(incoming)
	stack.stack_members.append_array(incoming.stack_members)
	incoming.stack_members.clear()
	incoming.quantity = 1

func stack_slot(item: Item, reserved_mana := 0, hand_first := false) -> int:
	if not item or not item.stackable():
		return -1
	if not item.residence_only and can_access_pocket.is_valid() and can_access_pocket.call(reserved_mana):
		for i in pockets.size():
			if can_stack(pockets[i], item):
				return Slot.size() + i
	if hand_first:
		for hand in [Slot.LEFT_HAND, Slot.RIGHT_HAND]:
			if hand != handle_slot and can_stack(_contents[hand], item):
				return hand
		if has_room(Slot.LEFT_HAND) or has_room(Slot.RIGHT_HAND):
			return -1
	for i in _contents.size():
		if can_use_slot(i) and can_stack(_contents[i], item):
			return i
	return -1

func _accepts(slot: Slot, stack: int) -> bool:
	# A pocket is the destination, never the body part used to reach the item.
	return slot_enabled(slot) and handle_slot != slot and (_contents[slot] == null or slot == stack or stack >= Slot.size())

func can_receive(slot: Slot, item: Item, reserved_mana := 0) -> bool:
	return can_receive_stack(slot, item, stack_slot(item, reserved_mana))

func can_receive_stack(slot: Slot, item: Item, stack: int) -> bool:
	return _fits_slot(slot, item) and _accepts(slot, stack)

# A container or spell can supply a different contact height without changing the item.
func receive(item: Item, slot: Slot, held_height: int, source_height := -1, reserved_mana := 0, hand_first := false) -> bool:
	if not item or _contents.has(item) or pockets.has(item) or thighs.has(item) or item == garter:
		return false
	var existing := stack_slot(item, reserved_mana, hand_first)
	var height := item.height if source_height < 0 else source_height
	if not _fits_slot(slot, item) or not _accepts(slot, existing) or (height & held_height) == 0:
		return false
	if existing >= 0:
		_merge_stack(drag_item(existing), item)
		if existing >= Slot.size():
			pocket_used.emit()
	else:
		item.height = held_height
		_contents[slot] = item
		if slot == Slot.FEET:
			feet_occupancy_changed.emit()
	changed.emit()
	received.emit(item, existing if existing >= 0 else slot)
	return true

func apply_posture(heights_by_part: Array) -> void:
	var updated := false
	for slot in _contents.size():
		var item := _contents[slot]
		var height: int = heights_by_part[PART_BY_SLOT[slot]]
		if item and item.height != height:
			item.height = height
			updated = true
	if updated:
		changed.emit()
