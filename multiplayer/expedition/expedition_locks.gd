extends Node2D
# Equipment is owned by its wearer. Send changes separately from movement so
# joining a 0.3.2 dungeon never changes the existing frame format.
const OP = "lock27"
const ORDINARY = "restraint"
const SPECIAL = "special_restraint"
const KEY = 1
const MASTER = 2
const MAGIC = 3
const KEEP = 1
const REMOVED = 2
const ERRORS = [
	"",
	"已开锁，再点一次即可解除",
	"已开锁，铐具已脱落",
	"请靠近队友，确保中间没有障碍。",
	"锁已变化，请重新选择。",
	"队友正在操作该装备或被押送。",
	"开锁需要空闲双手和可用的口部。",
	"请先解除外层装备。",
	"这把钥匙不匹配。",
	"未收到开锁确认，请查看队友状态。"
]
var aide
var room
var actor
var seed
var instances = {}
var stamp = 0
var pending = {}
var routes = {}
var seen = {}
var seq = 0
var last_ticket = 0
var ticket = 0
var dirty = false
var check_at = 0
var casting = false
var spell_mode = false
var buttons = []


func setup(source):
	aide = source
	room = aide.room
	actor = room.stage.player
	seed = room.stage.coop_seed
	room.stage.add_child(self)
	actor.rescue_target = self
	actor.body.equipment_changed.connect(_queue)
	actor.spell_cast.connect(_cast_result)
	_sync(true)


func _queue():
	if dirty:
		return
	dirty = true
	_sync.call_deferred()


func _sync(force = false):
	dirty = false
	if (
		not is_instance_valid(actor)
		or not is_inside_tree()
		or not is_instance_valid(room.stage)
		or room.stage.player != actor
	):
		return
	var body = actor.body
	var local = aide.locks.get(room.me, {})
	var current = {}
	var objects = {}
	for slot in aide.parts(body):
		var item = body.binding_at(slot)
		if not item or not item.has_lock:
			continue
		# Either zipper opens a suit. Only offer the two locks until one is open.
		if slot == "suit" and item.suit_locks != 3:
			continue
		for pt in ["suit", "suit_back"] if slot == "suit" else [slot]:
			if not item.locked_at(pt):
				continue
			objects[pt] = item
			if instances.get(pt) == item and local.has(pt):
				current[pt] = local[pt]
			else:
				stamp += 1
				current[pt] = [stamp, String(item.lock_kind)]
	instances = objects
	if not force and local == current:
		return
	_store(room.me, current)
	if room.host:
		_broadcast(room.me, current)
	else:
		room.send(1, [OP, seed, "state", room.me, current])


func _store(id, data):
	aide.locks[id] = data
	if aide.opened and aide.selected == id and aide._present(id):
		# Don't reinterpret a second helper's tap as removal just because the
		# first helper opened a lock during the click.
		if pending.is_empty():
			aide.next_click = Time.get_ticks_msec() + 400
			aide.notice.text = "队友的锁已变化，请确认后再操作。"
		aide._refresh(true)


func _broadcast(id, data):
	for peer in room.peers:
		if peer != id:
			room.send(peer, [OP, seed, "state", id, data])


func joined(id):
	for owner in aide.locks:
		if owner != id:
			room.send(id, [OP, seed, "state", owner, aide.locks[owner]])


func left(id):
	aide.locks.erase(id)
	routes.erase(id)
	seen.erase(id)
	for src in routes.keys():
		if routes[src].dst == id:
			_answer(src, 3)
	if not pending.is_empty() and pending.dst == id:
		_finish(pending.seq, 3)


func _allowed(slot):
	return slot is String and (slot in aide.NAMES or slot == "suit_back")


func _valid(data):
	if not data is Dictionary or data.size() > aide.NAMES.size() + 1:
		return false
	for point in data:
		var row = data[point]
		if (
			not _allowed(point)
			or not row is Array
			or row.size() != 2
			or not row[0] is int
			or row[0] < 1
			or row[1] not in [ORDINARY, SPECIAL]
		):
			return false
	return true


func _hand(kind = ORDINARY):
	var bag = actor.inventory
	var spare = 0
	for hand in [1, 2]:
		if not bag.slot_enabled(hand) or hand == bag.handle_slot:
			continue
		var key = bag.item_at(hand)
		if not key or key.use_method != actor.body.Binding.Method.KEY or not key.opens_lock(kind):
			continue
		if key.key_for != &"":
			return hand
		spare = hand
	return spare


func _pick_method(use_spell):
	if not pending.is_empty():
		return
	spell_mode = use_spell
	aide._refresh()


func build():
	buttons.append(aide._button(174, 12, 102, 40, "用钥匙", _pick_method.bind(false)))
	buttons.append(aide._button(284, 12, 139, 40, "开锁术", _pick_method.bind(true)))


func options():
	var enabled = not aide.locks.get(aide.selected, {}).is_empty() and aide.mode(actor) == aide.MANUAL
	for i in buttons.size():
		buttons[i].visible = enabled
		buttons[i].disabled = not pending.is_empty()
		room.paint_button(buttons[i], spell_mode == (i == 1))
	buttons[1].text = "开锁术 · %d魔力" % actor.unlock_spell().mana_cost


func begin(dst, point, row):
	if not pending.is_empty():
		return
	if aide.mode(actor) != aide.MANUAL:
		aide.notice.text = ERRORS[6]
		return
	if not aide._near(room.me, dst):
		return
	seq += 1
	var order = {
		"seq": seq,
		"dst": dst,
		"point": point,
		"stamp": row[0],
		"method": MAGIC,
		"expires": Time.get_ticks_msec() + 8000
	}
	if not spell_mode:
		var hand = _hand(row[1])
		if not hand:
			aide.notice.text = "请手持匹配的钥匙，或切换到开锁术。"
			return
		# Reserve the exact item while waiting. A transfer, swap or dropped key
		# cannot be used twice. The key is spent only after a positive receipt.
		order.hand = hand
		order.key = actor.inventory.remove_at(hand)
		order.method = MASTER if order.key.key_for == &"" else KEY
		pending = order
		_submit()
		return
	var spell = actor.unlock_spell()
	var blocked = actor.recast_block(spell)
	if blocked or actor.mana < spell.mana_cost:
		aide.notice.text = blocked if blocked else "魔力不足，可切换到钥匙开锁。"
		return
	pending = order
	casting = true
	var result = actor.cast_spell(spell, &"", self)
	if result != actor.Spell.Result.STARTED:
		pending = {}
		casting = false
		aide.notice.text = "当前无法施放开锁术。"
		return
	aide.notice.text = "正在施放开锁术…"


func valid_cast():
	if not casting or pending.is_empty() or not aide._near(room.me, pending.dst):
		return false
	var row = aide.locks.get(pending.dst, {}).get(pending.point, [])
	return (
		row.size() == 2
		and row[0] == pending.stamp
		and not actor.body.hands_bound
		and actor.body.hand_capacity == 2
		and not actor.body.is_worn(&"mouth")
		and not actor.being_escorted
	)


# The native spell calls this only after mana, cast time and success checks.
func unlock() -> bool:
	if not valid_cast():
		return false
	casting = false
	_submit.call_deferred()
	return true


func _cast_result(_spell, result, _method):
	if not casting or result == actor.Spell.Result.STARTED:
		return
	casting = false
	pending = {}
	var reason = "开锁术被打断。" if result == actor.Spell.Result.INTERRUPTED else "开锁术未成功，请稍后重试。"
	if aide.opened:
		aide.notice.text = reason
	room.message(reason)


func _submit():
	if (
		pending.is_empty()
		or not is_instance_valid(actor)
		or not is_instance_valid(room.stage)
		or room.stage.player != actor
	):
		return
	if aide.mode(actor) != aide.MANUAL:
		return _finish(pending.seq, 6)
	pending.expires = Time.get_ticks_msec() + 6000
	aide.notice.text = "正在确认开锁结果…"
	var args = [pending.seq, pending.dst, pending.point, pending.stamp, pending.method]
	if room.host:
		_request(room.me, args)
	else:
		room.send(1, ["d14frame", room.expedition._snapshot()])
		room.send(1, [OP, seed, "ask"] + args)


func _request(src, args):
	var request = args[0]
	if request <= seen.get(src, 0) or routes.has(src):
		return
	seen[src] = request
	var dst = args[1]
	var pt = args[2]
	var method = args[4]
	ticket += 1
	routes[src] = {"dst": dst, "seq": request, "ticket": ticket, "expires": Time.get_ticks_msec() + 4500}
	if not aide._near(src, dst):
		return _answer(src, 3)
	if (aide.mode(actor) if src == room.me else aide._state_mode(room.states[src])) != aide.MANUAL:
		return _answer(src, 6)
	var record = aide.locks.get(dst, {}).get(pt, [])
	if record.is_empty() or record[0] != args[3]:
		return _answer(src, 4)
	if method == KEY and record[1] != ORDINARY:
		return _answer(src, 8)
	if dst == room.me:
		_answer(src, _apply(src, pt, args[3], method))
	else:
		room.send(dst, [OP, seed, "open", src, ticket, pt, args[3], method])


func _apply(src, pt, version, method):
	if not aide._near(src, room.me) or room.stage.coop_at_exit:
		return 3
	var b = actor.body
	var item = b.binding_at(pt)
	var row = aide.locks.get(room.me, {}).get(pt, [])
	if not item or instances.get(pt) != item or row.is_empty() or row[0] != version or not item.locked_at(pt):
		return 4
	if actor.being_escorted or actor.escape.target == item or (actor.casting and actor._cast_target == item):
		return 5
	if b.covered_for_tools(pt) or b.egg_blocked(pt):
		return 7
	if method == KEY and item.lock_kind != &"restraint":
		return 8
	if not b.unlock(pt):
		return 4
	_sync()
	room.states[room.me] = room.expedition._snapshot()
	room.expedition.last_send = 0
	room.message(room.nickname(src) + " 帮你打开了" + aide.part_name(pt) + "的锁")
	return KEEP if b.binding_at(pt) == item else REMOVED


func _answer(src, status):
	if not routes.has(src):
		return
	var rec = routes[src]
	routes.erase(src)
	if src == room.me:
		_finish(rec.seq, status)
	elif room.peers.has(src):
		room.send(src, [OP, seed, "done", rec.seq, status])


func _finish(n, status):
	if pending.is_empty() or n != pending.seq:
		return
	var order = pending
	pending = {}
	casting = false
	if order.has("key"):
		var key = order.key
		if status in [KEEP, REMOVED]:
			key.use_once()
		if key.remaining_uses > 0:
			for hand in [order.hand, 3 - order.hand]:
				var height = actor.held_height(hand)
				if actor.inventory.receive(key, hand, height, height):
					break
				if hand != order.hand:
					actor.item_to_ground.emit(key, false)
	var msg = ERRORS[status]
	if aide.opened and aide._present(aide.selected):
		aide._refresh(true)
		aide.notice.text = msg
	room.message(msg)


func receive(id, m):
	if m.size() < 5 or m[1] != seed or not m[3] is int:
		return
	if m[2] == "state" and m.size() == 5 and m[3] in range(1, 17) and _valid(m[4]):
		var owner = m[3]
		if owner == room.me or (room.host and owner != id):
			return
		if aide.locks.get(owner) == m[4]:
			return
		_store(owner, m[4])
		if room.host:
			_broadcast(owner, m[4])
		return
	if not m[4] is int:
		return
	if room.host:
		if (
			m[2] == "ask"
			and m.size() == 8
			and m[4] in range(1, 17)
			and _allowed(m[5])
			and m[6] is int
			and m[7] is int
			and m[7] in [KEY, MASTER, MAGIC]
		):
			_request(id, m.slice(3))
		elif m[2] == "ack" and m.size() == 6 and m[5] is int and m[5] in range(1, ERRORS.size()):
			if routes.has(m[3]) and routes[m[3]].dst == id and routes[m[3]].ticket == m[4]:
				_answer(m[3], m[5])
	elif id == 1:
		if (
			m[2] == "open"
			and m.size() == 8
			and m[3] in range(1, 17)
			and m[4] > last_ticket
			and _allowed(m[5])
			and m[6] is int
			and m[7] is int
			and m[7] in [KEY, MASTER, MAGIC]
		):
			last_ticket = m[4]
			var status = _apply(m[3], m[5], m[6], m[7])
			room.send(1, [OP, seed, "ack", m[3], m[4], status])
		elif m[2] == "done" and m.size() == 5 and m[4] in range(1, ERRORS.size()):
			_finish(m[3], m[4])


func tick(now):
	if now >= check_at:
		check_at = now + 950
		_sync()

	if room.host and not routes.is_empty():
		for src in routes.keys():
			if now > routes[src].expires:
				_answer(src, 9)
	if not pending.is_empty() and not casting and now > pending.expires:
		_finish(pending.seq, 9)
