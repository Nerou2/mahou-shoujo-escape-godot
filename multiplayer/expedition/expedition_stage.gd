extends "res://pixel_top/stage.gd"

const RoomAlert = preload("res://factory/alert_rules.gd")
var coop_seed = 0
var coop_rope = false
var coop_alert = 20
var coop_hardcore = false
var coop_controller
var coop_at_exit = false
var coop_settled = false
var prior_map = []


# The native keypad still handles touch, wrong codes and the reach check.
# Only the host may commit an unlock to the shared electronic cabinet.
class GuestPad:
	extends "res://factory/vault_keypad.gd"

	func _press(key: String) -> void:
		if key == "确认" and _digits.length() == 4 and door.has_lock and stage.interaction_slot(door) >= 0:
			stage.coop_controller.doors.submit_code(door, _digits)
			if _digits == door.passcode:
				_close()
				return
		super._press(key)


func _enter_tree() -> void:
	# RunState draws the level seed before generating the floor and loot.
	var prior = RoomAlert.initial
	var previous_mode = RoomAlert.hardcore_requested
	RoomAlert.hardcore_requested = coop_hardcore and coop_alert >= 40
	RoomAlert.initial = coop_alert
	seed(coop_seed)
	super._enter_tree()
	# The native scene has already used the common seed to build the map.
	# Override only the local family before start_shift applies initial gear.
	get_node("Player/BodyParts").primary_family = (
		Actor.Body.Binding.Family.ROPE if coop_rope else Actor.Body.Binding.Family.LEATHER
	)
	RoomAlert.initial = prior
	RoomAlert.hardcore_requested = previous_mode
	prior_map = prior_duct
	prior_duct = []
	get_node("PatrolEncounter").rng.seed = coop_seed ^ 172937


func _ready() -> void:
	super._ready()
	get_tree().set_meta("last_tool_duct", prior_map)


func _finish_escape() -> void:
	if escaped or coop_at_exit or not is_instance_valid(coop_controller):
		return
	if not coop_controller.started:
		return
	coop_at_exit = true
	_cancel_hold()
	player._release_controls()
	player.velocity = Vector2.ZERO
	player.invisible_left = 86400.
	player.room_down = true
	coop_controller.reached_exit()


func team_report():
	if coop_settled or not coop_at_exit:
		return
	coop_settled = true
	# Each device uses the original Cargo, bank, de-duplication, and retry window.
	super._finish_escape()


# The first click may only start the native crouch. Reserve at the actual
# transfer, so crouching, cancelling and inspecting never claim an item.
func _receive_from_box(target: Fixture, item: Actor.Item, slot: int) -> bool:
	if not is_instance_valid(coop_controller) or player.can_crouch_pickup(slot, target.contact_height()):
		return super._receive_from_box(target, item, slot)
	return coop_controller.stock.request(target, item, false, _receive_granted.bind(target, item, slot))


func _receive_granted(target: Fixture, item: Actor.Item, slot: int) -> bool:
	if (
		not target.loot.has(item)
		or player.locked
		or player.restraint_controls
		or target.door.has_lock
		or not target.door.opened
	):
		return false
	if player.can_crouch_pickup(slot, target.contact_height()):
		return false
	if accessible_slot(target, target.interaction_point(), item) != slot:
		var reachable = false
		var contacts = Fixture.CONTACTS[target.kind]
		for index in contacts.size():
			if accessible_slot(target, target.to_global(contacts[index]), item) == slot:
				target.selected_contact = index
				reachable = true
				break
		if not reachable:
			return false
	return super._receive_from_box(target, item, slot)


func _finish_interaction(
	target: Node2D, slot: int, source: StringName, displacement := Vector2.ZERO, nudge := false
) -> bool:
	if (
		is_instance_valid(coop_controller)
		and not coop_controller.room.host
		and target is Openable
		and not target.passcode.is_empty()
	):
		if get_tree().paused or nudge or slot < 0 or interaction_slot(target) != slot:
			return false
		var pad = GuestPad.new()
		pad.stage = self
		pad.door = target
		ui.add_child(pad)
		return true
	if not is_instance_valid(coop_controller) or not target is GroundPickup or not target.item:
		return super._finish_interaction(target, slot, source, displacement, nudge)
	if not nudge and player.can_crouch_pickup(slot, target.item.height):
		return super._finish_interaction(target, slot, source, displacement, nudge)
	return coop_controller.stock.request(
		target, target.item, false, _ground_granted.bind(target, slot, source, displacement, nudge)
	)


func _ground_granted(
	target: GroundPickup, slot: int, source: StringName, displacement: Vector2, nudge: bool
) -> bool:
	if player.locked or player.restraint_controls or not target.item or interaction_slot(target, nudge) != slot:
		return false
	if not nudge and player.can_crouch_pickup(slot, target.item.height):
		return false
	return super._finish_interaction(target, slot, source, displacement, nudge)


func _register_ground(ground: GroundPickup) -> void:
	super._register_ground(ground)
	if is_instance_valid(coop_controller):
		coop_controller.stock.watch(ground)


func _scan_drops(delta: float) -> void:
	if is_instance_valid(coop_controller) and coop_controller.room.host:
		super._scan_drops(delta)


func _drop_enemy_loot(unit: Patrol) -> void:
	if not is_instance_valid(coop_controller) or coop_controller.room.host:
		super._drop_enemy_loot(unit)


# Confiscation must not replenish items already taken by another participant.
# Preserve the original jail, protected slots, traps and door reset. Route only
# the confiscated player's loose items back through the shared inventory.
func _seize(entire_map: bool, keep: Array[int] = []) -> Array[Actor.Item]:
	if not is_instance_valid(coop_controller):
		return super._seize(entire_map, keep)
	var stock = coop_controller.stock
	if not entire_map and coop_controller.room.host:
		var before = pickups
		pickups = before.duplicate()
		for uid in stock.claims:
			if stock.entries.has(uid) and stock.entries[uid][0] < 0:
				pickups.erase(stock.entries[uid][1])
		for pending in stock.field_local.values():
			pickups.erase(pending[1])
		var taken = super._seize(false, keep)
		pickups = before
		return taken
	var loose = player.inventory.confiscate(false, keep)
	if not loose.is_empty():
		player.cancel_transfer()
		_cancel_hold()
		perception.contents_changed()
	if entire_map:
		for item in loose:
			if (
				player.dispel_magic_knife(item)
				or preload("res://multiplayer/expedition/loot_codec.gd").is_summoned(item)
			):
				continue
			if item.is_room_key():
				_drop_item(item, true)
			else:
				stock.confiscated(item, -1)
		loose.clear()
	return loose


func confiscate_items(inspector: Patrol) -> int:
	if not is_instance_valid(coop_controller):
		return super.confiscate_items(inspector)
	var count = 0
	for item in _seize(false):
		count += item.quantity
		if (
			player.dispel_magic_knife(item)
			or preload("res://multiplayer/expedition/loot_codec.gd").is_summoned(item)
		):
			continue
		if (
			inspector
			and coop_controller.room.host
			and preload("res://multiplayer/expedition/field_items.gd").kind(item) < 0
		):
			inspector.cargo.append(item)
		elif inspector:
			coop_controller.stock.confiscated(item, coop_controller.units.key_for(inspector))
		else:
			_drop_item(item, true)
	return count


func _renew_vaults() -> void:
	if not is_instance_valid(coop_controller):
		super._renew_vaults()
	elif coop_controller.room.host:
		coop_controller.stock.renew_vaults()


func reset_after_custody() -> void:
	if not is_instance_valid(coop_controller):
		super.reset_after_custody()
		return
	var old = _initial_stock
	var kept_traps = traps
	var kept_stools = stools
	if not coop_controller.room.host:
		stools = []
	_initial_stock = {}
	traps = null
	super.reset_after_custody()
	stools = kept_stools
	coop_controller.stools.custody()
	traps = kept_traps
	_initial_stock = old
