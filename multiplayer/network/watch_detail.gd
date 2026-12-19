extends RefCounted
# Read-only detail channel. Existing movement packets remain unchanged.
# The host coalesces identical subscriptions. Only watched dungeon participants
# send detailed clothes, and only while a teammate is watching after extraction.
const OP = "lens43"
const LEASE = 5600
const RENEW = 3600
var room
var target = 0
var detail = []
var lease = 0
var renew_at = 0
var next_tick = 0
var requests = {}
var demand = {}
var cached = {}
var last_local = []
var last_request = {}
var last_update = {}
var token = 0
var waiting_since = 0


func setup(source):
	room = source
	if room.dungeon:
		token = room.stage.coop_seed


func _eligible(observer, id):
	if not room.states.has(observer) or not room.states.has(id) or id == observer:
		return false
	if room.dungeon:
		return (
			not room.expedition.settled
			and not room.expedition.returning
			and room.states[observer][8]
			and not room.states[id][8]
		)
	if not room.in_shadow():
		return true
	var game = room.shadow
	if not game.server.phase in ["play", "end"]:
		return false
	if game.data.has("arena"):
		return not game.arena.team(observer) and game.arena.team(id) > 0
	if game.server.concealed == id or game.server.arriving.has(id):
		return false
	if (
		game.server.phase == "play"
		and not game.server.watching(observer)
		and not game.server.bound.has(id)
		and not game.server.spectators.has(id)
		and not room.states[id][3]
	):
		return false
	return (room.net.scope.view(room, observer) & (1 << (id - 1))) != 0


func select(id):
	if id == target:
		return
	detail = []
	target = id
	waiting_since = Time.get_ticks_msec()
	renew_at = 0
	next_tick = 0
	if not id:
		if room.host:
			requests.erase(room.me)
		elif room.me and not room.loading and room.peers.has(1):
			room.send(1, [OP, token, "watch", 0])


func _watch(src, id, now):
	if not id or not _eligible(src, id):
		requests.erase(src)
		return
	if not requests.has(src) or requests[src][0] != id:
		requests[src] = [id, 0, []]
	requests[src][1] = now + LEASE
	next_tick = 0


func _levels():
	var p = room.stage.player
	return [roundi(p.mana), roundi(p.pleasure.value)]


func _snapshot():
	var worn = []
	var wear = {}
	room.gear.snapshot(room.body, worn, wear)
	var rows = []
	var stats = {}
	for row in worn:
		if not room.valid_item(row) or stats.has(row[0]):
			continue
		rows.append(row)
		stats[row[0]] = wear[row[0]]
	var out = _levels()
	out.append_array([rows, stats, room.activity(), bool(room.body.hands_bound or room.body.is_worn(&"wrist"))])
	return out


func _valid(data):
	if not data is Array or data.size() != (6 if room.dungeon else 2):
		return false
	for i in 2:
		if not data[i] is int or data[i] < 0 or data[i] > 100000:
			return false
	if not room.dungeon:
		return true
	if not data[5] is bool:
		return false
	return room.valid_state([0, 0, 0, 0, data[2], 0, 1, 1, false, data[4], data[3]])


func receive(src, msg, now):
	if msg.size() != 4 or not msg[1] is int or msg[1] != token or not msg[2] is String:
		return
	var payload = msg[3]
	if room.host:
		if not room.peers.has(src) or not room.states.has(src):
			return
		if msg[2] == "watch" and payload is int and payload >= 0 and payload <= 16:
			if payload and now - last_request.get(src, -100) < 70:
				return
			last_request[src] = now
			_watch(src, payload, now)
		elif msg[2] == "gear" and room.dungeon and demand.has(src) and now - last_update.get(src, -300) >= 120:
			last_update[src] = now
			if _valid(payload):
				cached[src] = payload
	elif src == 1:
		if msg[2] == "read" and room.dungeon and payload is bool:
			lease = now + LEASE if payload else 0
			if not payload:
				last_local = []
			next_tick = 0
		elif (
			msg[2] == "display"
			and target
			and payload is Array
			and payload.size() == 2
			and payload[0] == target
			and _valid(payload[1])
		):
			detail = payload[1]


func _for(id):
	if room.dungeon:
		return cached.get(id, [])
	if id == room.me:
		return _levels()
	var raw = room.net.extras.get(id)
	if not raw is Array or raw.size() < 2:
		return []
	for i in 2:
		if not raw[i] is float or not is_finite(raw[i]) or raw[i] < 0 or raw[i] > 100000:
			return []
	return [roundi(raw[0]), roundi(raw[1])]


func _route(now):
	var wanted = {}
	for observer in requests.keys():
		var entry = requests[observer]
		var who = entry[0]
		if now >= entry[1] or not _eligible(observer, who):
			requests.erase(observer)
			continue
		wanted[who] = true
		if room.dungeon and now >= demand.get(who, 0):
			if who != room.me:
				room.send(who, [OP, token, "read", true])
			demand[who] = now + RENEW
		var state = _for(who)
		if not state or entry[2] == state:
			continue
		entry[2] = state
		if observer == room.me:
			if who == target:
				detail = state
		else:
			room.send(observer, [OP, token, "display", [who, state]])
	if not room.dungeon:
		return
	for who in demand.keys():
		if wanted.has(who):
			continue
		demand.erase(who)
		cached.erase(who)
		if who != room.me and room.peers.has(who):
			room.send(who, [OP, token, "read", false])


func tick(now):
	if now < next_tick:
		return
	next_tick = now + 240
	if target and target != room.me and now >= renew_at:
		if room.host:
			_watch(room.me, target, now)
		else:
			room.send(1, [OP, token, "watch", target])
		renew_at = now + (RENEW if detail else 850)
	if room.host and (requests or demand):
		if room.dungeon and demand.has(room.me):
			cached[room.me] = _snapshot()
		_route(now)
	elif not room.host and room.dungeon and lease:
		if lease <= now or room.stage.coop_at_exit:
			lease = 0
			last_local = []
			return
		var data = _snapshot()
		if data != last_local:
			room.send(1, [OP, token, "gear", data])
			last_local = data


func forget(id):
	if target == id:
		select(0)
	requests.erase(id)
	for src in requests.keys():
		if requests[src][0] == id:
			requests.erase(src)
	demand.erase(id)
	last_update.erase(id)
	last_request.erase(id)
	cached.erase(id)
