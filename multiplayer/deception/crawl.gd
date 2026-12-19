extends RefCounted

const DURABILITY = 9999.
const ROPE_SLOTS = [
	&"upper_rope",
	&"mouth",
	&"palm",
	&"fingers",
	&"mid_thigh",
	&"above_knee",
	&"below_knee",
	&"ankle",
	&"sole",
	&"toes"
]
const CONDITION = [
	"value",
	"_decay_wait",
	"calm_left",
	"calm_rate",
	"mark_left",
	"lock_left",
	"lock_duration",
	"after_left",
	"_next_after"
]
const TRAITS = [
	"mana",
	"mana_stored",
	"mana_clock",
	"invisible_left",
	"invisible_cooldown",
	"vibration_pause_left",
	"overdrive_left",
	"bounce_left",
	"reverse_mode"
]
const BALANCE = ["added", "idle", "extra_letters", "sequence", "cursor", "remaining"]
var room
var active = false
var restricted = false
var saved = {}
var imposed = {}
var editable = false


# Upper rope is one item in the menu and several physical pieces on the body.
# Keep those pieces and the actual ball gag, even if a packet names a sub-slot.
func fixed_slot(slot):
	return slot in [&"mouth", &"upper_rope"] or slot in room.gear.ROPE_PARTS


func fixed_index(index):
	return index is int and index >= 0 and index < room.slots.size() and fixed_slot(room.slots[index])


func fixed_action(kind, value):
	if kind == "outfit":
		return false
	if not value is Array or value.is_empty():
		return false
	var row = value[0] if kind == "swap" else value
	if not row is Array or row.is_empty():
		return true
	return fixed_index(row[0]) or (kind != "tune" and row.size() > 1 and row[1] == 24)


func has_core(state):
	if not state[3] or state[5] != 2:
		return false
	var arms = false
	var mouth = false
	for row in state[4]:
		var point = room.slots[row[0]]
		if point == &"upper_rope" and row[1] == 24:
			arms = true
		if point == &"mouth" and row[1] == 2:
			mouth = true
	return arms and mouth


func _pin_core(b):
	imposed.clear()
	for slot in b._worn:
		if slot == &"mouth" or b._worn[slot].kind == 24:
			imposed[slot] = b._worn[slot]


func allow_equipment(restored = []):
	if not restricted or editable:
		return
	var p = room.stage.player
	var b = p.body
	editable = true
	_pin_core(b)
	if restored is Array and restored.size() == 3 and restored[0] is Array and restored[1] is Dictionary:
		# Recreate only the removable layer. The original two fixed items stay put.
		b._worn.assign(imposed)
		b.active_gear.clear()
		b._timed_gear.clear()
		b._refresh_equipment()
		for row in restored[0]:
			if not room.gear.valid(row, true) or fixed_index(row[0]) or row[1] == 24:
				continue
			if room.gear.install(b, row) and restored[1].has(row[0]):
				var it = room.gear.item_at(b, room.slots[row[0]])
				var wear = restored[1][row[0]]
				if it and wear is Array and wear.size() == 2:
					it.max_durability = clampf(float(wear[1]), 1., DURABILITY)
					it.durability = clampf(float(wear[0]), 1., it.max_durability)
		p.stamina = clampf(float(restored[2]), 0., p.stamina_limit)
		b._refresh_equipment()
		b.durability_changed.emit()
		room.refresh_material()
		_publish()


func setup(source):
	room = source


func _take(obj, fields):
	var data = {}
	for key in fields:
		var v = obj.get(key)
		data[key] = v.duplicate() if v is Dictionary or v is Array or v is PackedInt32Array else v
	return data


func _put(obj, data):
	for key in data:
		obj.set(key, data[key])


func _publish():
	room.states[room.me] = room.snapshot()
	room.sent = -1000


func begin():
	if active:
		return
	var p = room.stage.player
	var b = p.body
	var bag = p.inventory
	# Keep the original object identities, including multi-slot restraints,
	# hidden layers, partially used gear, motors and their native timers.
	saved = {
		"at": p.position,
		"angle": p.marker.rotation,
		"pose": p.posture,
		"body": _take(b, ["_worn", "active_gear", "_timed_gear", "primary_family"]),
		"bag": _take(bag, ["_contents", "pockets", "thighs", "garter", "selected"]),
		"actor": _take(p, TRAITS + ["spell_cooldowns"]),
		"balance": _take(p.balance, BALANCE),
		"condition": _take(p.pleasure, CONDITION),
		"stamina": p.stamina,
		"exhausted": p.exhausted,
		"down": room.was_down,
		"spent": room.spent_struggling,
		"empty": room.exhausted_now
	}
	active = true
	editable = false
	restricted = false
	p.shadow_play = true
	p.shadow_crawling = false
	p._interrupt_movement()
	p.balance.clear()
	p.room_down = false
	room.was_down = false
	room.down.erase(room.me)
	room.anchor.erase(room.me)
	room.spent_struggling = false
	room.exhausted_now = false
	for cells in [bag._contents, bag.pockets, bag.thighs]:
		cells.fill(null)
	bag.garter = null
	for key in CONDITION:
		p.pleasure.set(key, 0.)
	for key in ["invisible_left", "vibration_pause_left", "overdrive_left", "bounce_left"]:
		p.set(key, 0.)
	p.reverse_mode = false
	b._worn.clear()
	b.active_gear.clear()
	b._timed_gear.clear()
	b._refresh_equipment()
	room.refresh_material()
	p.pleasure.changed.emit()
	p.stamina = p.stamina_limit
	p.apply_fitted_posture(p.Posture.STANDING, p.global_position)
	_publish()


func _reinforce(item):
	item.max_durability = DURABILITY
	item.durability = DURABILITY
	if item.has_slip_track:
		item.slip_max_durability = DURABILITY
		item.slip_durability = DURABILITY
	item.has_lock = false


func restrict_player():
	if not active or restricted:
		return
	var p = room.stage.player
	var b = p.body
	restricted = true
	editable = false
	p._interrupt_movement()
	p.balance.clear()
	# The light rope preset supplies a native upper set and ball gag. Leave
	# vision clear so the player can still find and operate task stations.
	var quiet = b.is_blocking_signals()
	b.set_block_signals(true)
	for row in room.outfits[3]:
		if room.slots[row[0]] in ROPE_SLOTS:
			room.gear.install(b, row)
	for item in b._worn.values():
		_reinforce(item)
	imposed = b._worn.duplicate()
	b.set_block_signals(quiet)
	b._refresh_equipment()
	b.durability_changed.emit()
	room.refresh_material()
	p.enter_crawl()
	_publish()


# Discard match-only 9999 items and create ordinary, replaceable room gear.
# The original lobby inventory and equipment remain parked in saved.
func settle(devices):
	var p = room.stage.player
	if not active or not restricted or p.after_controls:
		return
	var b = p.body
	imposed.clear()
	b._worn.clear()
	b.active_gear.clear()
	b._timed_gear.clear()
	b._refresh_equipment()
	for row in room.outfits[3]:
		if room.slots[row[0]] in ROPE_SLOTS:
			room.gear.install(b, row)
	if devices:
		var row = [room.slots.find(&"egg_1"), 20, 0, 0, 0]
		if room.gear.install(b, row):
			var it = room.gear.item_at(b, &"egg_1")
			if it and it.motor:
				it.motor.switched_off = true
	p.after_controls = true
	if room.shadow.data.has("panel_turn"):
		_pin_core(b)
	b._refresh_equipment()
	b.durability_changed.emit()
	room.refresh_material()
	_publish()


func tick(_delta):
	if not active:
		return
	var p = room.stage.player
	if p.escape.target:
		p.escape.cancel()
	if not restricted:
		return
	if p.posture != p.Posture.SUPINE:
		p.enter_crawl()
	var b = p.body
	var changed = false
	if not editable and not p.after_controls and b._worn != imposed:
		b._worn.assign(imposed)
		changed = true
	for slot in imposed:
		var item = imposed[slot]
		if b._worn.get(slot) != item:
			b._worn[slot] = item
			changed = true
		if p.after_controls:
			continue
		if (
			item.durability != DURABILITY
			or item.max_durability != DURABILITY
			or (item.has_slip_track and item.slip_durability != DURABILITY)
		):
			_reinforce(item)
			changed = true
	if changed:
		b._refresh_equipment()
		b.durability_changed.emit()
		_publish()


func free_in_round():
	if not active or not restricted:
		return
	restricted = false
	editable = false
	imposed.clear()
	var p = room.stage.player
	p.shadow_crawling = false
	p.after_controls = false
	p.body._worn.clear()
	p.body.active_gear.clear()
	p.body._timed_gear.clear()
	p.body._refresh_equipment()
	p.balance.clear()
	room.refresh_material()
	p.apply_fitted_posture(p.Posture.STANDING, p.global_position)
	_publish()


func finish():
	if not active:
		return
	active = false
	restricted = false
	editable = false
	imposed.clear()
	if not is_instance_valid(room.stage) or not room.me:
		saved.clear()
		return
	var p = room.stage.player
	p._interrupt_movement()
	p.shadow_play = false
	p.after_controls = false
	p.shadow_crawling = false
	_put(p, saved.actor)
	_put(p.pleasure, saved.condition)
	_put(p.body, saved.body)
	p.body._refresh_equipment()
	_put(p.inventory, saved.bag)
	p.inventory.changed.emit()
	p.pleasure.changed.emit()
	p.marker.rotation = saved.angle
	p.apply_fitted_posture(saved.pose, saved.at)
	_put(p.balance, saved.balance)
	p.stamina = saved.stamina
	p.exhausted = saved.exhausted
	p.room_down = saved.down
	room.was_down = saved.down
	room.spent_struggling = saved.spent
	room.exhausted_now = saved.empty
	if room.was_down:
		room.down[room.me] = true
		room.anchor[room.me] = p.position
	p.body.durability_changed.emit()
	room.stage.camera.reset_smoothing()
	saved.clear()
	_publish()
