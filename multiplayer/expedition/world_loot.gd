extends RefCounted

const FieldItems = preload("res://multiplayer/expedition/field_items.gd")
const Codec = preload("res://multiplayer/expedition/loot_codec.gd")
const Vaults = preload("res://factory/vaults.gd")
const Ground = preload("res://factory/ground_pickup.gd")
const Manipulation = preload("res://multiplayer/expedition/shared_control.gd")
const LEASE_MS = 7000
var room
var stage
var boxes = []
var vault_stock = {}
var entries = {}  # uid -> [box index (-1 for ground), source, native item]
var keys = {}
var claims = {}
var holders = {}
var next_uid = 0
var serial = 0
var current = []
var live = false
var pending_drops = {}
var immediate_move
var local_drop = 0
var last_drop = {}
var mission_keys = {}
var field_rights = {}  # guest -> {last pickup uid: host copy of held supply}
var field_pending = {}  # transfers delayed until a pending use has settled
var field_local = {}  # local in-flight items keep their original object and ID
var keys_dirty = false
var last_keys = []
var signed_in = {}

var next_pulse = 0
var pending_at = 0


func setup(source):
	room = source
	stage = room.stage
	boxes = stage.containers.duplicate()
	boxes.sort_custom(
		func(a, b):
			if a.global_position.x != b.global_position.x:
				return a.global_position.x < b.global_position.x
			if a.global_position.y != b.global_position.y:
				return a.global_position.y < b.global_position.y
			return str(a.kind) < str(b.kind)
	)
	var move = Manipulation.new(stage.perception)
	move.stock = self
	stage.player.escape.telekinesis = move
	live = room.host
	if not live:
		stage.player.inventory.changed.connect(_inventory_changed)
	var extras = RandomNumberGenerator.new()
	extras.seed = stage.coop_seed ^ 0x4669656c64
	# Give one ordinary drawer in each block of four an extra cloth.
	# Preserve the original seed sequence for rewards and existing supplies.
	var ordinary = boxes.filter(FieldItems.drawer) if live else []
	var cloth_drawers = {}
	for start in range(0, ordinary.size(), 4):
		var span = mini(4, ordinary.size() - start)
		cloth_drawers[ordinary[start + posmod(hash([stage.coop_seed, start, "cloth36"]), span)]] = true
	for i in boxes.size():
		var box = boxes[i]
		if live:
			if FieldItems.drawer(box):
				FieldItems.supplement(box, extras)
				if cloth_drawers.has(box):
					box.loot.append(FieldItems.make(FieldItems.CLOTH))
				if box.searched:
					stage.total = maxi(0, stage.total - 1)
				_refresh(box)
			if not box.passcode.is_empty():
				vault_stock[i] = box.loot.duplicate()
			for item in box.loot:
				_register(i, box, item)
		else:
			box.loot.clear()
			box.searched = true
			stage._initial_stock[box] = []
	if live:
		stage.perception.contents_changed()
		stage._refresh_counter()
	for ground in stage.get_node("GroundItems").get_children():
		if not ground is Ground or ground.is_queued_for_deletion():
			continue
		if live:
			if ground.item and ground.settled:
				_register(-1, ground, ground.item)
			else:
				watch(ground)
		else:
			ground.hide()
			ground.set_physics_process(false)
			ground.queue_free()


func _inventory_changed():
	keys_dirty = true


func _mission_item(item):
	return item and (item.is_room_key() or String(item.key_for).begins_with("safe_"))


func _keys_changed():
	keys_dirty = false
	var bag = stage.player.inventory
	var held = []
	for list in [bag._contents, bag.pockets, bag.thighs]:
		for item in list:
			if _mission_item(item):
				held.append(String(item.key_for))
	held.sort()
	if held != last_keys:
		_send(1, "held", held)
		last_keys = held


# The native inventory is local. Guests can only spend a specific supply
# that the host removed from the shared world after a successful claim.
func field_available(id, kind, token) -> bool:
	if not room.host or not token is int or token <= 0 or not kind is int or kind < 0:
		return false
	if id == room.me:
		var bag = stage.player.inventory
		for slot in [1, 2]:
			var item = bag.item_at(slot)
			if (
				bag.slot_enabled(slot)
				and FieldItems.token(item) == token
				and FieldItems.kind(item) == kind
				and FieldItems.remaining(item) > 0
			):
				return true
		# A request validated with the item in hand may already have reached the
		# target before the inspector took it, or before it landed on the floor.
		if _field_busy(id, token):
			var pending = stage.coop_controller.field.local_pending.get("item")
			return (
				FieldItems.token(pending) == token
				and FieldItems.kind(pending) == kind
				and FieldItems.remaining(pending) > 0
			)
		return false
	var grant = field_rights.get(id, {}).get(token)
	return FieldItems.kind(grant) == kind and FieldItems.remaining(grant) > 0


func field_spend(id, kind, token) -> bool:
	if not field_available(id, kind, token):
		return false
	# Local use is applied by the same client-side success callback as on a
	# guest. Only the guest's separate authoritative mirror is decremented here.
	if id != room.me:
		var item = field_rights[id][token]
		item.uses_spent += 1
		if not FieldItems.remaining(item):
			field_rights[id].erase(token)
	return true


func _transferred(id, item):
	if not item:
		return false
	var kind = FieldItems.kind(item)
	if kind >= 0:
		var uid = FieldItems.token(item)
		if not field_available(id, kind, uid):
			return false
		# A drop may have crossed an acknowledgement. Preserve the host's count
		# even if the guest still saw the previous value when releasing the item.
		item.uses_spent = field_rights[id][uid].uses_spent
		field_rights[id].erase(uid)
		return true
	if not _mission_item(item):
		return true
	var code = String(item.key_for)
	if mission_keys.has(id) and mission_keys[id].erase(code):
		return true
	# Each PIN card is issued once by an elite. A peer may only return one
	# after a successful acquisition from the shared world.
	return not code.begins_with("pin_")


func _send(id, op, data):
	if (
		room.host
		and op == "add"
		and not room.net.updated36.has(id)
		and entries.has(data[0])
		and FieldItems.kind(entries[data[0]][2]) == FieldItems.CLOTH
	):
		return
	room.send(id, ["loot18", stage.coop_seed, op, data])


func _all(op, data):
	for id in room.peers:
		_send(id, op, data)


# A custody reset is committed by the host only, including a guest escort.
# Send it before any door or inventory updates that refer to the new PINs.
func renew_vaults():
	if not room.host or stage.layout_revision < Vaults.REVISION:
		return
	var next = Vaults.next_seed(stage.vault_seed)
	_all("vaults", next)
	_change_vaults(next)


func _change_vaults(next):
	if next == stage.vault_seed:
		return
	stage.vault_seed = next
	var cards = stage.player.inventory.recall_vault_cards()
	if not cards.is_empty():
		stage.player.cancel_transfer()
	for box in boxes:
		if box.passcode.is_empty():
			continue
		box.passcode = Vaults.code(next, box.room)
		box.door.passcode = box.passcode
	# Registered ground and cabinet items can have an outstanding reservation.
	# Retire both the physical item and its UID before reusing a native card.
	for uid in entries.keys():
		var item = entries[uid][2]
		if not item.is_vault_card():
			continue
		cards[item.key_for] = item
		if current and current[0] == uid:
			current = []
		_release(uid)
		_remove(uid)
	# A drop can still be in flight or waiting for the host to assign a UID.
	for drop in pending_drops.keys():
		var node = pending_drops[drop]
		if is_instance_valid(node) and node.item and node.item.is_vault_card():
			pending_drops.erase(drop)
	for node in stage.pickups:
		if not node.item or not node.item.is_vault_card():
			continue
		cards[node.item.key_for] = node.item
		node.set_physics_process(false)
		node.finish_remote_pickup()
	var shift = room.expedition.shift
	if room.host:
		for held in mission_keys.values():
			for code in held.keys():
				if not held[code].is_vault_card():
					continue
				cards[held[code].key_for] = held[code]
				held.erase(code)
		shift.renew_vault_cards(cards)
		room.expedition.units.dirty = true
	else:
		# Only the host issues new cards. Patrol snapshots restore the mirrors.
		for unit in shift.units:
			for i in range(unit.cargo.size() - 1, -1, -1):
				if unit.cargo[i].is_vault_card():
					unit.remove_cargo_at(i)
	stage.perception.contents_changed()
	room.expedition.doors.vaults_changed()


func _register(index, node, item, uid = 0):
	if not uid:
		next_uid += 1
		uid = next_uid
	if FieldItems.kind(item) >= 0:
		item.set_meta(&"field_uid", uid)
	entries[uid] = [index, node, item]
	keys[item] = uid
	if index < 0 and room.host:
		node.tree_exiting.connect(_ground_gone.bind(uid), CONNECT_ONE_SHOT)
	return uid


func _exists(uid):
	if not entries.has(uid):
		return false
	var e = entries[uid]
	if not is_instance_valid(e[1]) or e[1].is_queued_for_deletion():
		return false
	if e[0] < 0:
		return e[1].item == e[2] and e[1].settled
	return e[1].loot.has(e[2])


func _forget(uid):
	if not entries.has(uid):
		return
	var item = entries[uid][2]
	if keys.get(item) == uid:
		keys.erase(item)
	entries.erase(uid)


func _ground_gone(uid):
	if room.loading or not room.dungeon or not entries.has(uid):
		return
	# Patrol.collect_drop only recognizes the host's summoned items by
	# identity. A peer's blade must disappear on collection as well.
	var item = entries[uid][2]
	if Codec.is_summoned(item):
		for unit in room.expedition.shift.units:
			if is_instance_valid(unit):
				unit.cargo.erase(item)
	_release(uid)
	_forget(uid)
	_all("gone", uid)


func _row(uid, who = 0, token = 0):
	var v = entries[uid]
	return [
		uid,
		v[0],
		v[1].global_position if v[0] < 0 else Vector2.ZERO,
		Codec.encode(v[2], stage.run_seconds),
		who,
		token
	]


func joined(id):
	if not room.host or not room.peers.has(id) or signed_in.has(id):
		return
	signed_in[id] = true
	_send(id, "vaults", stage.vault_seed)
	var page = []
	var size = 0
	for uid in entries:
		if not _exists(uid):
			continue
		if not room.net.updated36.has(id) and FieldItems.kind(entries[uid][2]) == FieldItems.CLOTH:
			continue
		var row = _row(uid)
		var n = var_to_bytes(row).size()
		if size + n > 12000 and page:
			_send(id, "page", page)
			page = []
			size = 0
		page.append(row)
		size += n
	if page:
		_send(id, "page", page)
	_send(id, "live", boxes.size())


func _refresh(box):
	box.searched = box.loot.is_empty()
	box.queue_redraw()
	box.restocked.emit()
	stage.perception.restocked(box)


func _finish_load():
	stage.total = 0
	for box in boxes:
		stage._initial_stock[box] = box.loot.filter(func(item): return FieldItems.kind(item) < 0)
		_refresh(box)
		if box.searched:
			stage.total += 1
	stage._chosen_loot = null
	stage.perception.contents_changed()
	stage._refresh_counter()
	stage.mission._update_goal()
	live = true


func _spawn(item, at):
	var ground = Ground.new()
	ground.set_meta("shared", true)
	stage.get_node("GroundItems").add_child(ground)
	ground.global_position = at
	ground.item = item
	ground._support_height = stage.player.support_height_at
	ground._settle()
	ground.patrol_delay = 2.
	stage._register_ground(ground)
	return ground


func _valid_pos(at):
	return at is Vector2 and at.is_finite() and absf(at.x) < 40000. and absf(at.y) < 40000.


func _install(row):
	if not row is Array or row.size() != 6 or not row[0] is int or not row[1] is int:
		return
	var uid = row[0]
	var index = row[1]
	if uid <= 0 or entries.has(uid) or index < -1 or index >= boxes.size() or not _valid_pos(row[2]):
		return
	var node
	var item
	if index < 0 and row[4] == room.me and row[5] is int and pending_drops.has(row[5]):
		node = pending_drops[row[5]]
		pending_drops.erase(row[5])
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			node.global_position = row[2]
			item = node.item
			if FieldItems.kind(item) >= 0:
				var returned = Codec.decode(row[3], stage.run_seconds, stage.vault_seed)
				if not returned or FieldItems.kind(returned) != FieldItems.kind(item):
					return
				item.uses_spent = returned.uses_spent
	if not item:
		item = Codec.decode(row[3], stage.run_seconds, stage.vault_seed)
	if not item:
		return
	if index < 0:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			node = _spawn(item, row[2])
	else:
		node = boxes[index]
		node.loot.append(item)
		if live:
			if node.searched:
				stage.total = maxi(0, stage.total - 1)
			_refresh(node)
			stage.perception.contents_changed(node)
			stage._refresh_counter()
	_register(index, node, item, uid)


func watch(node):
	if node.has_meta("shared"):
		return
	node.set_meta("shared", true)
	if node.settled:
		_landed(node)
	else:
		node.landed.connect(_landed.bind(node), CONNECT_ONE_SHOT)


func _landed(node):
	if not is_instance_valid(node) or not node.item or room.loading:
		return
	# Moving to the player's side can land synchronously inside take().
	# Commit the previous location and card ownership before adding it back.
	if current and entries.has(current[0]) and entries[current[0]][2] == node.item:
		immediate_move = node
		return
	if FieldItems.kind(node.item) >= 0:
		if not FieldItems.remaining(node.item):
			node.finish_remote_pickup()
			return
		if room.host and _field_busy(room.me, FieldItems.token(node.item)):
			node.patrol_delay = 10.
			field_local[FieldItems.token(node.item)] = [node.item, node, node.global_position, -1]
			return
	if room.host:
		var uid = _register(-1, node, node.item)
		_all("add", _row(uid))
	else:
		local_drop += 1
		pending_drops[local_drop] = node
		_send(1, "drop", [local_drop, node.global_position, Codec.encode(node.item, stage.run_seconds)])


func _drop(id, data):
	if (
		not data is Array
		or data.size() != 3
		or not data[0] is int
		or data[0] <= last_drop.get(id, 0)
		or not _valid_pos(data[1])
	):
		return
	if not room.states.has(id):
		return
	var item = Codec.decode(data[2], stage.run_seconds, stage.vault_seed)
	if FieldItems.kind(item) >= 0:
		last_drop[id] = data[0]
		_return_supply(id, item, data[0], data[1], -1)
		return
	if not _transferred(id, item):
		_send(id, "expired" if item and item.is_vault_card() else "failed", data[0])
		return
	last_drop[id] = data[0]
	var at = data[1] if data[1].distance_to(room.position_of(id)) <= 220. else room.position_of(id)
	var node = _spawn(item, at)
	var uid = _register(-1, node, item)
	_all("add", _row(uid, id, data[0]))


func _field_busy(id, uid):
	var field = stage.coop_controller.get("field")
	return is_instance_valid(field) and field.is_pending(id, uid)


func _return_supply(id, item, drop, at, key):
	var token = FieldItems.token(item)
	if (
		field_available(id, FieldItems.kind(item), token)
		and _field_busy(id, token)
		and not field_pending.has(token)
	):
		field_pending[token] = [id, item, drop, at, key]
		return
	if field_pending.has(token) or not _transferred(id, item):
		if drop:
			_send(id, "spent", drop)
		return
	if not drop:
		_store(item, key)
		return
	var pos = room.position_of(id)
	var node = _spawn(item, at if at.distance_to(pos) <= 220. else pos)
	_all("add", _row(_register(-1, node, item), id, drop))


func confiscated(item, key):
	if FieldItems.kind(item) >= 0:
		if not FieldItems.remaining(item):
			return
		if room.host and _field_busy(room.me, FieldItems.token(item)):
			field_local[FieldItems.token(item)] = [item, null, null, key]
			return
	if room.host:
		_store(item, key)
	else:
		_send(1, "cargo", [key, Codec.encode(item, stage.run_seconds)])


func _prize_slot(item):
	if item.rarity != Codec.Item.Rarity.RARE or _mission_item(item):
		return -1
	# Return a confiscated prize to its vault when possible. Only a real
	# rare item may substitute for a prize still held by another player.
	var fallback = -1
	for i in vault_stock:
		if boxes[i].loot.size() >= vault_stock[i].size():
			continue
		for original in vault_stock[i]:
			if item == original or item.display_name == original.display_name:
				return i
		if fallback < 0:
			fallback = i
	return fallback


func _base_count(box):
	var count = 0
	for item in box.loot:
		if FieldItems.kind(item) < 0:
			count += 1
	return count


func _restock_box(item):
	if FieldItems.kind(item) >= 0:
		# Recovered supplies also have their own slots. They never enter safes or
		# change the factory random stream when the inspector returns inventory.
		var best = -1
		var minimum = 2147483647
		for i in boxes.size():
			if not FieldItems.drawer(boxes[i]):
				continue
			var count = boxes[i].loot.size() - _base_count(boxes[i])
			if count < minimum:
				minimum = count
				best = i
		return best
	# Use the factory's room weights on the confiscated item only. Running
	# redistribute() over the initial stock would duplicate teammates' loot.
	var chosen = -1
	var total_weight = 0.0
	var key = _mission_item(item)
	for i in boxes.size():
		var box = boxes[i]
		if not box.passcode.is_empty():
			continue
		if key and box.kind == "safe":
			continue
		if (
			item.document_id
			and box.room == "档案室"
			and not box.loot.any(func(entry): return entry.document_id != &"")
		):
			return i
		if (
			item.recording_id
			and box.room == "监控室"
			and box.kind == "safe"
			and not box.loot.any(func(entry): return entry.recording_id != &"")
		):
			return i
		var affinity = [8., 2., 1.][absi(box.tier - item.rarity)]
		var weight = Codec.Loot._restock_weight(item, box.room) * affinity / pow(1 + _base_count(box), 2)
		total_weight += weight
		if stage.drop_rng.randf() * total_weight < weight:
			chosen = i
	return chosen


func _store(item, key):
	if not item or Codec.is_summoned(item):
		return
	if key >= 0:
		var unit = room.expedition.units.unit_for(key)
		if is_instance_valid(unit) and unit.health > 0:
			unit.cargo.append(item)
			return
	# Mixed media can contain a vault prize below the top item. Keep the
	# remaining documents or tapes together in one network row.
	var ordinary = []
	for member in [item] + item.stack_members:
		var vault = _prize_slot(member)
		if vault < 0:
			ordinary.append(member)
		else:
			member.stack_members.clear()
			member.quantity = 1
			_put_back(member, vault)
	if ordinary.is_empty():
		return
	item = ordinary.pop_front()
	item.stack_members.assign(ordinary)
	item.quantity = 1 + ordinary.size()
	_put_back(item, _restock_box(item))


func _put_back(item, best):
	if best < 0:
		stage._drop_item(item, true)
		return
	var box = boxes[best]
	if box.searched:
		stage.total = maxi(0, stage.total - 1)
	item.height = Codec.Item.Height.LOW
	box.loot.append(item)
	_refresh(box)
	stage.perception.contents_changed(box)
	stage._refresh_counter()
	_all("add", _row(_register(best, box, item)))


# All acquisition paths use the same per-item reservation. Nobody else can
# take or use it between the native reach check and the inventory result.
func _reserve(id, uid, nonce, magic):
	if not _exists(uid) or claims.has(uid) or holders.has(id):
		return false
	var e = entries[uid]
	if id != room.me:
		if FieldItems.kind(e[2]) == FieldItems.CLOTH and not room.net.updated36.has(id):
			return false
		if not room.states.has(id) or room.states[id][8]:
			return false
		if room.position_of(id).distance_to(e[1].global_position) > (4096. if magic else 140.):
			return false
	if e[0] < 0:
		# collect_in_passage() only runs once patrol_delay has elapsed.
		# Keep the item out of the scan for the entire reservation.
		e[1].patrol_delay = 10.
	elif not e[1].passcode.is_empty():
		if e[1].door.has_lock or not e[1].door.opened:
			return false
	claims[uid] = [id, nonce, Time.get_ticks_msec() + LEASE_MS]
	holders[id] = uid
	return true


func _release(uid):
	if not claims.has(uid):
		return
	holders.erase(claims[uid][0])
	claims.erase(uid)
	if _exists(uid) and entries[uid][0] < 0:
		entries[uid][1].patrol_delay = .5


func left(id):
	signed_in.erase(id)
	if room.host and field_rights.has(id):
		for item in field_rights[id].values():
			field_pending.erase(FieldItems.token(item))
			if room.states.has(id) and not room.expedition.settled and FieldItems.remaining(item) > 0:
				var drop = _spawn(item, room.position_of(id))
				_all("add", _row(_register(-1, drop, item)))
		field_rights.erase(id)
	if room.host and mission_keys.has(id):
		if room.states.has(id) and not room.expedition.settled:
			for item in mission_keys[id].values():
				var ground = _spawn(item, room.position_of(id))
				_all("add", _row(_register(-1, ground, item)))
		mission_keys.erase(id)
	last_drop.erase(id)
	if holders.has(id):
		_release(holders[id])


func request(node, item, magic, action):
	if not live or stage.coop_at_exit or current:
		if not live:
			room.message("正在同步物品，请稍候。")
		return false
	if node.has_meta("private_drop") and node.item == item:
		return action.call()
	var uid = keys.get(item, 0)
	if not _exists(uid) or entries[uid][1] != node:
		room.message("物品已被拿走或正在同步。")
		return false
	serial += 1
	if room.host and not _reserve(room.me, uid, serial, magic):
		room.message("队友正在拿取这件物品。")
		return false
	current = [uid, serial, action, item.uses_spent, false]
	pending_at = Time.get_ticks_msec()
	if room.host:
		return _apply()
	_send(1, "ask", [uid, serial, magic])
	return true


func _apply():
	var uid = current[0]
	var success = false
	if _exists(uid) and not stage.coop_at_exit and not stage.get_tree().paused and current[2].is_valid():
		success = current[2].call()
	if success and _exists(uid) and stage.player.escape._tool == entries[uid][2]:
		current[4] = true
		next_pulse = Time.get_ticks_msec() + 1800
		return true
	_complete()
	if not success:
		room.message("没能拿到物品，请检查距离和空位。")
	return success


func _complete():
	var uid = current[0]
	var nonce = current[1]
	var result = 0
	if not _exists(uid):
		result = 1
	elif entries[uid][2].uses_spent > current[3]:
		result = 2
	current = []
	if room.host:
		_resolve(room.me, uid, nonce, result)
	else:
		if result == 1:
			_forget(uid)
		_send(1, "done", [uid, nonce, result])
	if immediate_move:
		var moved = immediate_move
		immediate_move = null
		_landed(moved)


func _remove(uid):
	if not entries.has(uid):
		return
	var e = entries[uid]
	var present = _exists(uid)
	_forget(uid)
	if not present:
		return
	var node = e[1]
	if e[0] < 0:
		# On the acquiring device the local pickup already removed this entry.
		# Release the caster's slot if someone else took the shared blade.
		if Codec.is_summoned(e[2]):
			stage.player.dispel_magic_knife(e[2])
		node.finish_remote_pickup()
	else:
		node.loot.erase(e[2])
		if stage._chosen_loot == e[2]:
			stage._chosen_loot = null
		node.searched = node.loot.is_empty()
		node.item_taken.emit(e[2])
		if node.searched:
			stage.total += 1
		node.queue_redraw()
		stage._refresh_counter()
	stage.perception.contents_changed(node if e[0] >= 0 else null)


func _resolve(id, uid, nonce, result):
	if not claims.has(uid) or claims[uid][0] != id or claims[uid][1] != nonce:
		return
	_release(uid)
	if result == 1:
		if id != room.me and _exists(uid) and FieldItems.kind(entries[uid][2]) >= 0:
			if not field_rights.has(id):
				field_rights[id] = {}
			field_rights[id][uid] = entries[uid][2]
		if id != room.me and _exists(uid) and _mission_item(entries[uid][2]):
			var key_item = entries[uid][2]
			if not mission_keys.has(id):
				mission_keys[id] = {}
			mission_keys[id][String(key_item.key_for)] = key_item
		_remove(uid)
		_all("gone", uid)
	elif result == 2 and _exists(uid):
		var item = entries[uid][2]
		if item.maximum_uses == 0:
			return
		if id != room.me:
			item.use_once()
		if item.remaining_uses <= 0:
			_remove(uid)
			_all("gone", uid)
		else:
			_all("wear", [uid, item.uses_spent])


func tick(now):
	if field_local:
		for uid in field_local.keys():
			var pending = field_local[uid]
			var node = pending[1]
			if _field_busy(room.me, uid):
				if is_instance_valid(node):
					node.patrol_delay = 10.
				continue
			field_local.erase(uid)
			if not FieldItems.remaining(pending[0]):
				if is_instance_valid(node):
					node.finish_remote_pickup()
			elif pending[2] == null:
				_store(pending[0], pending[3])
			else:
				if not is_instance_valid(node) or node.is_queued_for_deletion():
					node = _spawn(pending[0], pending[2])
				node.patrol_delay = 2.
				_landed(node)
	if field_pending:
		for uid in field_pending.keys():
			var request_ = field_pending[uid]
			if _field_busy(request_[0], uid):
				continue
			field_pending.erase(uid)
			_return_supply.callv(request_)
	if keys_dirty and not room.host:
		_keys_changed()
	if current:
		var uid = current[0]
		if current[4]:
			if not _exists(uid) or stage.player.escape._tool != entries[uid][2]:
				_complete()
			elif now >= next_pulse:
				next_pulse = now + 1800
				if room.host and claims.has(uid):
					claims[uid][2] = now + LEASE_MS
				elif not room.host:
					_send(1, "pulse", [uid, current[1]])
		elif now - pending_at > 3200:
			_send(1, "done", [uid, current[1], 0])
			current = []
			room.message("拿取超时，请重新尝试。")
	if room.host and claims:
		for uid in claims.keys():
			if now > claims[uid][2]:
				_release(uid)
			elif _exists(uid) and entries[uid][0] < 0:
				entries[uid][1].patrol_delay = 10.


func receive(id, msg):
	if msg.size() != 4 or msg[1] != stage.coop_seed or not msg[2] is String:
		return
	var op = msg[2]
	var data = msg[3]
	if room.host:
		if not room.peers.has(id) or not data is Array:
			return
		if op == "held":
			if data.size() <= 12 and mission_keys.has(id):
				for code in mission_keys[id].keys():
					# The inventory change can precede the landing. PIN cards cannot be
					# consumed, so transfer their ownership only on actual drop/seizure.
					if code not in data and not code.begins_with("pin_"):
						mission_keys[id].erase(code)
			return
		if data.size() < 2 or not data[0] is int:
			return
		if op == "drop":
			_drop(id, data)
		elif op == "cargo" and data.size() == 2 and data[0] in range(-1, 96):
			var captured = Codec.decode(data[1], stage.run_seconds, stage.vault_seed)
			if FieldItems.kind(captured) >= 0:
				_return_supply(id, captured, 0, Vector2.ZERO, data[0])
			elif _transferred(id, captured):
				_store(captured, data[0])
		elif data[1] is int:
			var uid = data[0]
			var nonce = data[1]
			if op == "ask" and data.size() == 3 and data[2] is bool:
				var grant = _reserve(id, uid, nonce, data[2])
				_send(id, "grant", [uid, nonce, grant])
			elif op == "done" and data.size() == 3 and data[2] in [0, 1, 2]:
				_resolve(id, uid, nonce, data[2])
			elif op == "pulse" and claims.has(uid) and claims[uid][0] == id and claims[uid][1] == nonce:
				claims[uid][2] = Time.get_ticks_msec() + LEASE_MS
		return
	if id != 1:
		return
	if op == "vaults" and data is int and data >= 0 and data <= 4294967295:
		_change_vaults(data)
	elif op == "page" and not live and data is Array:
		for row in data:
			_install(row)
	elif op == "live" and not live:
		if data == boxes.size():
			_finish_load()
		else:
			room.message("地图不一致，请使用相同的联机版本。")
	elif op == "add":
		_install(data)
	elif op in ["spent", "expired"] and data is int and pending_drops.has(data):
		var used = pending_drops[data]
		pending_drops.erase(data)
		if is_instance_valid(used) and not used.is_queued_for_deletion():
			used.finish_remote_pickup()
		room.message("旧密码卡已收回。" if op == "expired" else "该道具已用完或已移交。")
	elif op == "failed" and data is int and pending_drops.has(data):
		var dropped = pending_drops[data]
		pending_drops.erase(data)
		if is_instance_valid(dropped):
			dropped.set_meta("private_drop", true)
			room.message("此物品无法同步，仍可在原处捡回。")
	elif op == "gone" and data is int:
		_remove(data)
	elif (
		op == "wear"
		and data is Array
		and data.size() == 2
		and data[0] is int
		and data[1] is int
		and _exists(data[0])
	):
		entries[data[0]][2].uses_spent = clampi(data[1], 0, 100000)
	elif (
		op == "grant"
		and current
		and not current[4]
		and data is Array
		and data.size() == 3
		and data[0] == current[0]
		and data[1] == current[1]
	):
		if data[2] == true and Time.get_ticks_msec() - pending_at <= 3200:
			_apply()
		else:
			if data[2] == true:
				_send(1, "done", [current[0], current[1], 0])
			current = []
			room.message("这件物品已被队友拿走或正在使用。")
