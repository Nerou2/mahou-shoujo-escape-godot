extends Node

# A fixed mount has its own position in the seeded floor, never a patrol
# post, repair timer or escort lease. The host owns the one shared magazine,
# target and flight path. Only the struck machine may roll its player's gear.
const Turret = preload("res://factory/restraint_turret.gd")
const Actor = preload("res://player/player.gd")
const OP = "turret26"
const STEP = 90
const WIDTH = 19
var room
var shift
var run
var mounts
var pilots = {}
var targets = {}
var candidates = {}
var last_status = []
var last_frame = {}
var next_update = 0
var urgent = false
var observed = {}
var pending = {}
var accepted = {}
var sequence = 0
var contact = 0
var last_contact = 0


func setup(source, encounter):
	room = source
	shift = encounter
	run = room.stage.coop_seed
	mounts = shift.turrets
	# Keep the native scene nodes, collision layers, aiming graphics and
	# projectile drawing. Running their solo AI as well would hit each peer.
	for k in mounts.size():
		var u = mounts[k]
		u.set_physics_process(false)
		_remember(k, u)
	process_physics_priority = 3
	shift.add_child(self)
	if not room.host:
		_status()


func left(id):
	pilots.erase(id)
	accepted.erase(id)
	for k in targets.keys():
		if absi(targets[k]) == id:
			targets.erase(k)
			mounts[k].disengage()
			urgent = true


func _eligible():
	return not room.stage.coop_at_exit and shift.can_engage() and not shift.is_towing()


func _lure():
	return shift.decoy.global_position if is_instance_valid(shift.decoy) else null


func _status():
	var state = [_eligible(), _lure()]
	if state == last_status:
		return
	last_status = state
	room.send(1, ["d14units", OP, run, "ready", state[0], state[1]])


func _collect():
	candidates.clear()
	if _eligible():
		if shift.actor.invisible_left <= 0.:
			candidates[1] = shift.actor.global_position
		if is_instance_valid(shift.decoy):
			candidates[-1] = shift.decoy.global_position
	for id in pilots:
		if not room.states.has(id) or room.states[id][8] or not pilots[id][0]:
			continue
		if not room.states[id][9]:
			candidates[id] = room.position_of(id)
		if pilots[id][1] != null:
			candidates[-id] = pilots[id][1]


func _choose(k, u):
	var prior = targets.get(k, 0)
	var target = 0
	var best = INF
	for id in candidates:
		if target < 0 and id > 0:
			continue
		var point = candidates[id]
		var distance = u.global_position.distance_squared_to(point)
		if distance > u.view_distance * u.view_distance:
			continue
		# Prefer a projection, then keep the current lock while it has sight.
		if id == prior:
			distance = -1.
		if target and (id < 0) == (target < 0) and distance >= best:
			continue
		if not u.has_line_to(point):
			continue
		target = id
		best = distance
	return target


func _aim(k, u, dt):
	u.attack_wait = maxf(0., u.attack_wait - dt)
	if u.reload_left > 0.:
		return
	var target = _choose(k, u)
	if targets.get(k, 0) != target:
		u.disengage()
		targets[k] = target
		urgent = true
	if not target:
		return
	var point = candidates[target]
	u.pursuing_decoy = target < 0
	var offset = point - u.global_position
	if u.spotted_for == 0.:
		u.last_seen = point
	elif not offset.is_zero_approx():
		var angle = lerp_angle(u._direction().angle(), offset.angle(), 1. - exp(-Turret.FOLLOW_RATE * dt))
		u.last_seen = u.global_position + Vector2.from_angle(angle) * offset.length()
	if not u.firing:
		if u.warning_left <= 0.:
			u.spotted_for += dt
			if u.spotted_for >= Turret.TRACK[shift.alert.tier]:
				u.warning_left = Turret.WARNING
				u.status_changed.emit()
				urgent = true
			return
		u.warning_left = maxf(0., u.warning_left - dt)
		if u.warning_left > 0.:
			return
		u.firing = true
	if u.attack_wait < .000001:
		u._fire()
		urgent = true


func _impact(k):
	var player = shift.actor
	if not _eligible() or player.invisible_left > 0. or player.dodge_attack():
		return
	var slot = shift.alert.add_random(player.body, shift.rng, false, false, true)
	if slot == &"":
		return
	mounts[k].show_contact(true)
	player.action_reported.emit("炮台命中 · " + player.body.binding_at(slot).display_name, &"enemy")


func _advance(k, u, shot, dt):
	var start = u.global_position + shot.dir * shot.travel
	shot.travel = minf(shot.reach, shot.travel + Turret.SPEED * dt)
	var finish = u.global_position + shot.dir * shot.travel
	var hit = 0
	var best = INF
	# A round is consumed only once, by the first person or projection on
	# its path. A player stepping across another player's shot can intercept.
	for id in candidates:
		var at = candidates[id]
		var closest = Geometry2D.get_closest_point_to_segment(at, start, finish)
		var reach = Actor.RIM_RADIUS + (1.5 if id > 0 else 0.)
		if closest.distance_squared_to(at) > reach * reach:
			continue
		var distance = start.distance_squared_to(closest)
		if distance > best or (distance == best and id > 0):
			continue
		if not u.sight.room.clear_between(start, at, u.eye_height):
			continue
		best = distance
		hit = id
	if hit:
		if hit == 1:
			_impact(k)
		elif hit > 1:
			contact += 1
			room.send(hit, ["d14units", OP, run, "hit", k, contact])
		return true
	return shot.travel >= shot.reach or not u.sight.room.clear_between(start, finish, u.eye_height)


func _remember(k, u):
	observed[k] = [u.health, u.down_left]


func _observe(k, u):
	var prev = observed[k]
	var loss = maxi(0, prev[0] - u.health)
	var stun = roundi(u.down_left * 1000.) if u.down_left > prev[1] + .001 else 0
	if loss or stun:
		sequence += 1
		pending[k] = sequence
		room.send(1, ["d14units", OP, run, "damage", k, sequence, loss, stun])
	_remember(k, u)


func _step(k, u, dt):
	if not room.host:
		_observe(k, u)
	if not u.rounds.is_empty():
		for j in range(u.rounds.size() - 1, -1, -1):
			var shot = u.rounds[j]
			if room.host:
				if _advance(k, u, shot, dt):
					u.rounds.remove_at(j)
					urgent = true
			else:
				shot.travel += Turret.SPEED * dt
				if shot.travel >= shot.reach:
					u.rounds.remove_at(j)
		shift.queue_redraw()
	if u.reload_left > 0. and u.health > 0:
		u.reload_left = maxf(0., u.reload_left - dt)
		if u.reload_left == 0.:
			u.stock = u.stock_limit
			u.status_changed.emit()
	if u.down_left > 0.:
		u.down_left = maxf(0., u.down_left - dt)
		if u.down_left == 0.:
			u.status_changed.emit()
	elif u.health > 0 and room.host:
		_aim(k, u, dt)
	u._flash_left = maxf(0., u._flash_left - dt)
	u.visible = u.sight.can_see(u.global_position, false, true)
	if u.visible:
		u._sync_beam()
		u.queue_redraw()
	_remember(k, u)


func _physics_process(dt):
	if room.loading or not room.dungeon or mounts.is_empty():
		return
	if room.host:
		_collect()
	else:
		_status()
	for k in mounts.size():
		_step(k, mounts[k], dt)
	if not room.host or pilots.is_empty():
		return
	var now = Time.get_ticks_msec()
	if urgent or now >= next_update:
		next_update = now + STEP
		urgent = false
		_publish()


# Range and reload capacity follow the shared alert. Only changed mounts
# travel across the wire. At the native range/speed, two rounds can coexist.
func _pack(k, u):
	var flags = int(u.firing) | (int(u.pursuing_decoy) << 1)
	var row = PackedInt32Array(
		[
			k,
			u.health,
			roundi(u.down_left * 1000.),
			roundi(u.down_duration * 1000.),
			u.stock,
			roundi(u.reload_left * 1000.),
			roundi(u.reload_duration * 1000.),
			roundi(u.attack_wait * 1000.),
			roundi(u.spotted_for * 1000.),
			roundi(u.warning_left * 1000.),
			roundi(u.last_seen.x * 10.),
			roundi(u.last_seen.y * 10.),
			flags
		]
	)
	for shot in u.rounds:
		row.append(roundi(shot.reach * 10.))
		row.append(roundi(shot.dir.angle() * 10000.))
		row.append(roundi(shot.travel * 10.))
	row.resize(WIDTH)
	return row


func _publish(to = 0):
	var data = PackedInt32Array()
	for k in mounts.size():
		var row = _pack(k, mounts[k])
		if not to and last_frame.get(k) == row:
			continue
		if not to:
			last_frame[k] = row
		data.append_array(row)
	if data.is_empty():
		return
	for id in pilots:
		if not to or to == id:
			room.send(id, ["d14units", OP, run, "frame", data, accepted.get(id, 0)])


func _read(data, ack):
	if not data is PackedInt32Array or data.size() % WIDTH or data.size() > WIDTH * mounts.size():
		return
	for i in range(0, data.size(), WIDTH):
		var k = data[i]
		if k < 0 or k >= mounts.size():
			continue
		var u = mounts[k]
		_observe(k, u)
		if pending.get(k, 0) <= ack:
			pending.erase(k)
		var hp = clampi(data[i + 1], 0, Turret.HEALTH)
		var stun = clampi(data[i + 2], 0, 60000) * .001
		if pending.has(k):
			hp = mini(hp, u.health)
			stun = maxf(stun, u.down_left)
		var changed = (
			hp != u.health
			or u.stock != data[i + 4]
			or (u.down_left > 0.) != (stun > 0.)
			or (u.warning_left > 0.) != (data[i + 9] > 0)
			or u.firing != bool(data[i + 12] & 1)
		)
		if hp < u.health:
			u._flash_left = Turret.HIT_FLASH if hp else Turret.SHUTDOWN_FLASH
		if hp != u.health:
			u.health = hp
			u._sync_collision()
			if hp == 0:
				shift.enemy_disabled.emit(u)
		u.down_left = stun if hp else 0.
		u.down_duration = clampi(data[i + 3], 0, 60000) * .001
		u.stock = clampi(data[i + 4], 0, Turret.CAPACITY.back())
		u.reload_duration = clampi(data[i + 6], 0, 8000) * .001
		u.reload_left = clampf(data[i + 5] * .001, 0., u.reload_duration)
		u.attack_wait = clampi(data[i + 7], 0, 450) * .001
		u.spotted_for = clampi(data[i + 8], 0, 1500) * .001
		u.warning_left = clampi(data[i + 9], 0, 550) * .001
		u.last_seen = Vector2(data[i + 10], data[i + 11]) * .1
		u.firing = bool(data[i + 12] & 1)
		u.pursuing_decoy = bool(data[i + 12] & 2)
		if not hp or u.down_left > 0.:
			u.disengage()
		var flying = not u.rounds.is_empty()
		u.rounds.clear()
		for j in [i + 13, i + 16]:
			if data[j] <= 0 or data[j] > 1800 or data[j + 2] < 0 or data[j + 2] >= data[j]:
				continue
			u.rounds.append(
				{"reach": data[j] * .1, "dir": Vector2.from_angle(data[j + 1] * .0001), "travel": data[j + 2] * .1}
			)
		if flying or not u.rounds.is_empty():
			shift.queue_redraw()
		_remember(k, u)
		if changed:
			u._sync_beam()
			u.status_changed.emit()
			u.queue_redraw()


func receive(id, msg):
	if msg.size() < 6 or not msg[2] is int or msg[2] != run or not msg[3] is String:
		return
	if not room.host:
		if id != 1 or msg.size() != 6 or not msg[5] is int:
			return
		if msg[3] == "frame":
			_read(msg[4], msg[5])
		elif msg[3] == "hit" and msg[4] is int and msg[4] >= 0 and msg[4] < mounts.size() and msg[5] > last_contact:
			last_contact = msg[5]
			_impact(msg[4])
		return
	if msg[3] == "ready" and msg.size() == 6 and msg[4] is bool:
		var lure = msg[5]
		if lure != null and (not lure is Vector2 or not lure.is_finite() or lure.length_squared() > 8192. * 8192.):
			return
		var initial = not pilots.has(id)
		pilots[id] = [msg[4], lure]
		if initial:
			_publish(id)
	elif msg[3] == "damage" and msg.size() == 8 and pilots.has(id) and room.states.has(id):
		for i in range(4, 8):
			if not msg[i] is int:
				return
		var k = msg[4]
		if k < 0 or k >= mounts.size() or msg[5] <= accepted.get(id, 0):
			return
		if msg[6] < 0 or msg[6] > Turret.HEALTH or msg[7] < 0 or msg[7] > 60000:
			return
		accepted[id] = msg[5]
		var u = mounts[k]
		if u.health > 0 and not room.states[id][8]:
			u.take_hit(msg[6], msg[7] > 0, msg[7] * .001)
		last_frame.erase(k)
		urgent = true
