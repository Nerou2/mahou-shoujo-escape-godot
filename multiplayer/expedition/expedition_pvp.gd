extends Node
# Friendly damage is confined to a running expedition. A native strike or
# projectile is the only local trigger. Never create a second attack control.
const Bolt = preload("res://factory/magic_bolt.gd")
const Moves = preload("res://player/techniques.gd")
const Patrol = preload("res://factory/patrol.gd")
const OP = "ff24"
const HARM = [20., 30., 25., 20.]
const COOL = [310, 620, 360, 620]
const REACH = [45., 54., 235., Moves.WAVE_REACH]
const LABEL = ["拳击", "飞踢", "魔法弹", "拳风"]
const BLOCK_PUNCH = [
	"wrist", "wrist_rope", "palm", "fingers", "armbinder", "suit", "mid_forearm", "below_elbow", "tape_together"
]
const BLOCK_KICK = ["ankle", "sole", "toes", "mid_calf", "below_knee", "suit"]
const MAGIC = 2
const WAVE = 3
var team
var room
var actor
var seed
var seq = 0
var received = {}
var cooldown = {}
var flights = {}
var shots = []
var serial = 0
var applied = 0
var pending = {}
var sweep = 0


func setup(expedition):
	team = expedition
	room = team.room
	actor = team.player
	seed = team.stage.coop_seed
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_physics_priority = 5
	set_physics_process(false)
	if room.net.rules[1]:
		actor.techniques.strike.connect(_melee)
		actor.bolt_fired.connect(_bolt)


func _enabled():
	return room.net.rules[1] and room.dungeon and not room.loading and not team.settled and not team.returning


func _live(id):
	return room.states.has(id) and not room.states[id][8] and room.states[id][6] > 0.


func _can_fire():
	return (
		_enabled()
		and room.states.size() > 1
		and not team.stage.coop_at_exit
		and not room.typing
		and not actor.being_escorted
		and not actor.exhausted
		and not actor.chat_active
	)


func _melee(move, dir, reach, heights, damage):
	if not _can_fire() or damage <= 0:
		return
	if move == Moves.Move.PUNCH and actor.techniques.swing_ranged:
		_watch(WAVE, dir)
		return
	# Native melee can auto-aim at a nearby patrol or device. It already
	# resolved that strike before this signal handler ran.
	if absf(angle_difference(actor.techniques.swing_angle, Vector2.UP.angle_to(dir))) > .01:
		return
	var origin = actor.marker.global_position
	for unit in get_tree().get_nodes_in_group("melee_targets"):
		if unit.is_queued_for_deletion() or (unit.heights & heights) == 0:
			continue
		if unit.health <= 0 and not (unit is Patrol and unit._flash_left > 0.):
			continue
		var offset = unit.global_position - origin
		var entry = maxf(0., offset.length() - unit.hull_radius)
		if entry > reach:
			continue
		var toward = dir if offset.is_zero_approx() else offset.normalized()
		if move == Moves.Move.KICK and toward.dot(dir) < -.00001:
			continue
		if (
			move == Moves.Move.PUNCH
			and actor.body.arm_grade > 0
			and not actor.environment_contact(&"hand", origin + toward * entry, unit.heights & heights)
		):
			continue
		var query = PhysicsRayQueryParameters2D.create(
			origin, origin + toward * maxf(.01, entry), 1, [actor.get_rid(), unit.get_rid()]
		)
		query.hit_from_inside = true
		if actor.get_world_2d().direct_space_state.intersect_ray(query).is_empty():
			return
	_begin(int(move), dir)


func _bolt(dir, _target, _charge, _damage):
	if _can_fire():
		_watch(MAGIC, dir)


func _watch(kind, dir):
	# The factory connects its launch handlers before expedition setup.
	# Track its actual moving shot, skipping a bolt locked to a patrol.
	var projectile = team.stage.get_child(-1)
	if not projectile is Bolt or projectile._source != actor or projectile.target or projectile._impact_left > 0.:
		return
	var origin = actor.marker.global_position
	_begin(kind, dir)
	shots.append([projectile, seq, origin, origin, kind])
	set_physics_process(true)


func _begin(kind, dir):
	seq += 1
	var frame = team._snapshot()
	room.states[room.me] = frame
	if room.host:
		_attack(room.me, seq, kind, dir, Time.get_ticks_msec())
	else:
		# Avoid resolving a fast turn against the previous 90 ms team snapshot.
		if frame != team.frame_cache:
			team.frame_cache = frame
			room.send(1, ["d14frame", frame])
		room.send(1, [OP, seed, "attack", seq, kind, dir])


func _clear(origin, end, magic):
	if origin.is_equal_approx(end):
		return true
	var mask = 1 | Patrol.AIRBORNE_LAYER if magic else 1
	var ray = PhysicsRayQueryParameters2D.create(origin, end, mask, [actor.get_rid()])
	ray.hit_from_inside = true
	return actor.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _attack(src, number, kind, dir, now):
	if number <= received.get(src, 0):
		return
	received[src] = number
	if not _live(src) or now < cooldown.get(src, 0):
		return
	if kind < 0 or kind >= HARM.size() or not dir.is_finite() or absf(dir.length_squared() - 1.) > .03:
		return
	var state = room.states[src]
	if Vector2.UP.rotated(state[2]).dot(dir) < (.8 if kind == MAGIC else .95):
		return
	if kind != MAGIC:
		if state[5] != 0 and not (kind == Moves.Move.KICK and state[5] == actor.Posture.CROUCHING):
			return
		for slot in BLOCK_KICK if kind == Moves.Move.KICK else BLOCK_PUNCH:
			if slot in state[4]:
				return
	cooldown[src] = now + COOL[kind]
	var origin = room.position_of(src)
	if kind >= MAGIC:
		flights[Vector2i(src, number)] = [now, origin, dir, kind]
		return
	if src != room.me:
		room.states[room.me] = team._snapshot()
	var dst = 0
	var reach = REACH[kind]
	for peer in room.states:
		if peer == src or not _live(peer):
			continue
		var offset = room.position_of(peer) - origin
		var d = offset.length()
		if d > reach or (d > 8. and offset.dot(dir) < .6 * d):
			continue
		if not _clear(origin, origin + offset, false):
			continue
		dst = peer
		reach = d
	if dst:
		_hit(src, dst, kind, now)


func _physics_process(_dt):
	if not _enabled() or team.stage.coop_at_exit:
		shots.clear()
	for i in range(shots.size() - 1, -1, -1):
		var shot = shots[i]
		var bolt = shot[0]
		if not is_instance_valid(bolt) or bolt._impact_left > 0. or bolt.is_queued_for_deletion() or bolt.target:
			shots.remove_at(i)
			continue
		if bolt.windup > 0.:
			continue
		var a = shot[2]
		var b = bolt.global_position
		if b.distance_to(shot[3]) > REACH[shot[4]]:
			shots.remove_at(i)
			continue
		var best = INF
		var target = 0
		for id in room.states:
			if id == room.me or not _live(id):
				continue
			var pos = room.position_of(id)
			var point = Geometry2D.get_closest_point_to_segment(pos, a, b)
			if pos.distance_to(point) > 8. or point.distance_squared_to(a) >= best:
				continue
			if not _clear(shot[3], pos, true):
				continue
			best = point.distance_squared_to(a)
			target = id
		if not target:
			shot[2] = b
			continue
		# Consume this projectile exactly once, using its own impact animation.
		bolt._normal = -bolt.direction
		bolt._impact_left = bolt.IMPACT_SECONDS
		bolt.queue_redraw()
		shots.remove_at(i)
		if room.host:
			_contact(room.me, shot[1], target, Time.get_ticks_msec())
		else:
			room.send(1, [OP, seed, "contact", shot[1], target])
	if shots.is_empty():
		set_physics_process(false)


func _contact(src, number, dst, now):
	var key = Vector2i(src, number)
	if not flights.has(key):
		return
	var shot = flights[key]
	flights.erase(key)
	if dst == room.me:
		room.states[room.me] = team._snapshot()
	if not room.states.has(src) or room.states[src][8] or src == dst or not _live(dst):
		return
	var age = now - shot[0]
	if age < 0 or age > 2500:
		return
	var pos = room.position_of(dst)
	var gap = pos - shot[1]
	var ahead = gap.dot(shot[2])
	if ahead < -8. or ahead > REACH[shot[3]] + 12. or absf(gap.cross(shot[2])) > 19.:
		return
	if ahead > Bolt.SPEED * age * .001 + 32. or not _clear(shot[1], pos, true):
		return
	_hit(src, dst, shot[3], now)


func _hit(src, dst, kind, now):
	serial += 1
	pending[serial] = [src, dst, kind, now + 3000]
	if dst == room.me:
		_apply(serial, kind)
	else:
		room.send(dst, [OP, seed, "hit", serial, kind])


func _apply(ticket, kind):
	if ticket <= applied:
		return
	applied = ticket
	if team.stage.coop_at_exit or actor.exhausted or actor.being_escorted or not team.shift.can_engage(true):
		return
	var loss = -1.
	if not actor.dodge_attack():
		loss = minf(HARM[kind], team.shift.damage_player(HARM[kind]))
		if loss <= 0.:
			return
		if actor.exhausted and team.shift._pending_defeat.is_empty():
			# Keep real pursuit/escort custody with the original encounter. In a
			# quiet area, land at a collision-safe point without spawning guards.
			actor.end_combat_drive()
			if actor.zipper_hook:
				actor.zipper_hook.release()
			actor.balance.clear()
			actor._interrupt_movement()
			actor._fit_landing(actor.Posture.SUPINE)
		team.last_send = 0
	if room.host:
		_ack(room.me, ticket, loss)
	else:
		room.send(1, [OP, seed, "result", ticket, loss])


func _ack(id, ticket, loss):
	if not pending.has(ticket):
		return
	var row = pending[ticket]
	if id != row[1] or not is_finite(loss) or loss > HARM[row[2]] or (loss <= 0 and loss != -1):
		return
	pending.erase(ticket)
	if Time.get_ticks_msec() > row[3]:
		return
	_fx(row[0], id, row[2], loss)
	team._all([OP, seed, "effect", row[0], id, row[2], loss])


func _fx(src, dst, kind, loss):
	if not room.states.has(src) or not room.states.has(dst):
		return
	if loss > 0:
		room.show_hit(src, dst, kind if kind != WAVE else MAGIC, maxi(1, roundi(loss)))
		if kind != WAVE:
			return
	if room.me == src or room.me == dst:
		var action = (
			LABEL[kind] + "命中 " + room.nickname(dst) + " 体力 −%d" % maxi(1, roundi(loss))
			if loss > 0.
			else LABEL[kind] + "被 " + room.nickname(dst) + " 闪避"
		)
		room.message("友伤 · " + room.nickname(src) + " " + action)


func receive(id, msg) -> bool:
	if msg[0] != OP:
		return false
	if (
		not _enabled()
		or msg.size() < 4
		or msg[1] != seed
		or not msg[3] is int
		or msg[3] <= 0
		or msg[3] > 2147483647
	):
		return true
	var now = Time.get_ticks_msec()
	if room.host:
		if not room.peers.has(id):
			return true
		match msg[2]:
			"attack":
				if msg.size() == 6 and msg[4] is int and msg[5] is Vector2:
					_attack(id, msg[3], msg[4], msg[5], now)
			"contact":
				if msg.size() == 5 and msg[4] is int:
					_contact(id, msg[3], msg[4], now)
			"result":
				if msg.size() == 5 and msg[4] is float:
					_ack(id, msg[3], msg[4])
	elif id == 1:
		if msg[2] == "hit" and msg.size() == 5 and msg[4] is int and msg[4] in range(HARM.size()):
			_apply(msg[3], msg[4])
		elif (
			msg[2] == "effect"
			and msg.size() == 7
			and msg[4] is int
			and msg[5] is int
			and msg[5] in range(HARM.size())
			and msg[6] is float
			and is_finite(msg[6])
			and msg[6] <= HARM[msg[5]]
		):
			_fx(msg[3], msg[4], msg[5], msg[6])
	return true


func tick(now):
	if not room.host or now < sweep or (pending.is_empty() and flights.is_empty()):
		return
	sweep = now + 500
	for key in flights.keys():
		if now - flights[key][0] > 2500:
			flights.erase(key)
	for key in pending.keys():
		if now > pending[key][3]:
			pending.erase(key)


func left(id):
	cooldown.erase(id)
	received.erase(id)
	for key in flights.keys():
		if key.x == id:
			flights.erase(key)
	for key in pending.keys():
		if id in [pending[key][0], pending[key][1]]:
			pending.erase(key)
