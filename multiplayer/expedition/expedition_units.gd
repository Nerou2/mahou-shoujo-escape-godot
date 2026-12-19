extends RefCounted

# The host owns health, knockdowns, generations, patrol and inspection.
# Only the actor being chased or escorted simulates that encounter locally.
# Every other copy renders a track without running a second patrol AI.
const Patrol = preload("res://factory/patrol.gd")
const Routes = preload("res://factory/patrol_routes.gd")
const Contact = preload("res://factory/patrol_contact.gd")
const Furnishing = preload("res://pixel_top/furnishing.gd")
const Vaults = preload("res://factory/vaults.gd")
const STEP = 115
const LEASE = 700
const Frames = preload("res://multiplayer/expedition/unit_frames.gd")
var frames = Frames.new()
const WIDTH = Frames.WIDTH
const UP = 15
const MAX_UNITS = Frames.LIMIT
const ROLE_FREE = 0
const ROLE_CHASE = 1
const ROLE_DISPATCH = 2
const ROLE_CARRY = 3
const ROLE_VISIT = 4
const ROLE_SEARCH = 5
const BONUS_CLAIMED = 1
const ELITE = 2
const FIRST_CARD = 4
const CARD_BITS = 12
var room
var shift
var next_send = 0
var last_tick = 0
var roster = {}
var reverse = {}
var samples = {}
var damage = {}
var hit_sent = {}
var claimed = {}
var previous_role = {}
var targets = {}
var leases = {}
var generation = {}
var next_generation = 0
var sequence = 0
var accepted = {}
var visitor = null
var seen_roster = []
var dirty = false
var processed_custody = {}
var sightings = {}
var artillery = preload("res://multiplayer/expedition/expedition_turrets.gd").new()


func setup(source):
	room = source
	shift = room.stage.get_node("PatrolEncounter")
	shift.setup_security()
	_index()
	artillery.setup(room, shift)


func left(id):
	artillery.left(id)
	accepted.erase(id)
	frames.streams.erase(id)
	for k in leases.keys():
		if leases[k][0] == id:
			_release(k, roster.get(k))
	dirty = true


func security_request(action, key, serial):
	room.send(1, ["d14units", action, room.stage.coop_seed, key, serial])


func remote_escort(unit):
	var claim = leases.get(reverse.get(unit, -1))
	return claim != null and claim[7] in [ROLE_DISPATCH, ROLE_CARRY]


func redeployed():
	# Drop hits and driving claims sent before the rotation. Retain the
	# generation of a box currently towing someone until the handoff ends.
	_index()
	for k in roster:
		var unit = roster[k]
		if unit == shift._carrier or remote_escort(unit):
			continue
		if leases.has(k):
			_release(k, unit)
		next_generation += 1
		generation[k] = next_generation
		_wake(unit)
		unit.set_physics_process(true)
	dirty = true


func _near_terminal(id):
	var pos = room.position_of(id)
	for prop in room.stage.scenery:
		if not prop is Furnishing or prop.kind != "monitor-console":
			continue
		var bounds = prop.survey_bounds()
		var point = pos.clamp(bounds.position, bounds.end)
		if (
			pos.distance_to(point) <= room.stage.INFO_RANGE + .2
			and room.stage.get_node("RoomSight").clear_between(pos, point)
		):
			return true
	return false


func _security(id, msg):
	if (
		not room.host
		or msg.size() != 5
		or msg[2] != room.stage.coop_seed
		or not room.states.has(id)
		or room.states[id][8]
	):
		return
	if not msg[3] is int or not msg[4] is int:
		return
	var key = msg[3]
	if msg[1] == "command":
		if msg[4] == shift.security.cycle and shift.security.command < 0 and _near_terminal(id):
			if shift.security.execute(key):
				var terminal = room.stage.ui.get_node_or_null("SecurityTerminal")
				if terminal and terminal.visible:
					terminal._close()
				return
		room.send(id, ["note", "安保终端不可用，请重新查看终端。"])
		return
	var unit = unit_for(key)
	var pilot = leases.get(key)
	if not unit or not pilot or pilot[0] != id or pilot[7] != ROLE_CARRY or generation.get(key) != msg[4]:
		return
	if msg[1] == "custody" and not processed_custody.has(key):
		if not room.stage.cell_bounds.grow(64.).has_point(pilot[3]):
			return
		processed_custody[key] = true
		shift._opened_safes.clear()
		room.expedition.stools.custody()
		room.expedition.doors.secure_vaults()
		shift.security.redeploy()
	elif msg[1] == "retire" and unit.reinforcement and processed_custody.has(key):
		_release(key, unit)
		shift.security.retire(unit)
		dirty = true


func _forget(k):
	for table in [
		samples, targets, leases, damage, hit_sent, claimed, previous_role, generation, processed_custody, sightings
	]:
		table.erase(k)


# A reserve can withdraw and later be replaced in the same numbered post.
# Its new generation must not inherit the corpse, hits or pilot of the old one.
func _index():
	var prior = roster
	roster = {}
	reverse.clear()
	var extra = 32
	for i in shift.units.size():
		var u = shift.units[i]
		if not is_instance_valid(u) or u.is_queued_for_deletion():
			continue
		var k = i
		if i >= Routes.BASE.size():
			var reserve = shift._reserve.find(u)
			if reserve >= 0:
				k = Routes.BASE.size() + reserve
			else:
				# An alarm drone may withdraw before a later reinforcement. Never
				# renumber surviving units or redirect a pending hit to a new drone.
				k = u.get_meta("coop_post", -1)
				if k < 32:
					while roster.has(extra) or prior.has(extra):
						extra += 1
					k = extra
					u.set_meta("coop_post", k)
		if k >= MAX_UNITS:
			continue
		roster[k] = u
		reverse[u] = k
		if prior.get(k) == u:
			continue
		_forget(k)
		if room.host:
			next_generation += 1
			generation[k] = next_generation
			dirty = true
		else:
			u.set_physics_process(false)
			_remember(k, u)
	for k in prior:
		if not roster.has(k):
			_forget(k)
	seen_roster = shift.units.duplicate()


func key_for(u):
	if not is_instance_valid(u):
		return -1
	if not reverse.has(u) or seen_roster != shift.units:
		_index()
	return reverse.get(u, -1)


func unit_for(key):
	if seen_roster != shift.units:
		_index()
	var u = roster.get(key)
	return u if is_instance_valid(u) and not u.is_queued_for_deletion() else null


func _role(u):
	if u.health <= 0 or u.down_left > 0.:
		return ROLE_FREE
	if u == shift._carrier:
		return ROLE_CARRY
	if u == shift._dispatch:
		return ROLE_DISPATCH
	if room.host and u == shift._visitor:
		return ROLE_VISIT
	if u.mode == Patrol.Mode.SEARCH and u.is_physics_processing():
		return ROLE_SEARCH
	if u.mode == Patrol.Mode.CHASE and (u.is_physics_processing() or not u.pursuing_decoy):
		return ROLE_CHASE
	return ROLE_FREE


func _remember(k, u):
	samples[k] = [u.health, u.max_health, u.down_left]


# The cards can change hands when the carrier is defeated or another
# patrol picks one up. Mirror the contents for inspection, never for loot.
func _cards(u):
	var bits = 0
	for item in u.cargo:
		if not item or not String(item.key_for).begins_with("pin_"):
			continue
		var index = Vaults.ROOMS.find(String(item.key_for).trim_prefix("pin_"))
		if index >= 0:
			bits |= FIRST_CARD << index
	return bits


func _mirror_cards(u, bits):
	var code_seed = room.stage.vault_seed
	if _cards(u) == bits and (not bits or u.get_meta("coop_card_seed", -1) == code_seed):
		return
	for i in range(u.cargo.size() - 1, -1, -1):
		if u.cargo[i] and u.cargo[i].is_vault_card():
			u.remove_cargo_at(i)
	for index in Vaults.ROOMS.size():
		if bits & (FIRST_CARD << index):
			u.cargo.append(Vaults.card(Vaults.ROOMS[index], code_seed))
	u.set_meta("coop_card_seed", code_seed)
	u.status_changed.emit()


func _promotion(u, elite):
	if u.elite == elite:
		return
	if elite:
		u.make_elite(shift.alert.tier)
	else:
		# The same post can be reused after withdrawal at a lower alert.
		u.elite = false
		u.speed = roundi(u.speed / 1.25)
		u.base_health = roundi(u.base_health / 1.5)
		u.apply_alert(shift.alert.tier)
		u.queue_redraw()


# Called before reconciling any host frame, also between network sends.
# A tier change can clamp the health cap without any actual hit.
func _observe(k, u):
	var prev = samples.get(k)
	if prev:
		var loss = maxi(0, mini(prev[0], u.max_health) - u.health)
		var knock = roundi(u.down_left * 1000.) if u.down_left > prev[2] + .01 else 0
		if loss or knock:
			var pair = damage.get(k, [0, 0])
			damage[k] = [mini(1024, pair[0] + loss), maxi(pair[1], knock)]
			dirty = true
	_remember(k, u)


func _release(k, u):
	leases.erase(k)
	processed_custody.erase(k)
	if not is_instance_valid(u) or u.is_queued_for_deletion():
		return
	if not u.is_physics_processing():
		if (
			(u.mode == Patrol.Mode.CHASE and u.pursuing_decoy)
			or u.mode == Patrol.Mode.SEARCH
			or (u.mode == Patrol.Mode.ESCORT and u != shift._carrier)
		):
			u.disengage()
		if u.health > 0:
			u.set_physics_process(true)
	dirty = true


func _claim(k, u, now):
	var claim = leases.get(k)
	if (
		claim
		and (
			claim[1] < now
			or not room.peers.has(claim[0])
			or _role(u) != ROLE_FREE
			or u.health <= 0
			or u.down_left > 0.
		)
	):
		_release(k, u)
		return null
	return claim


func _halt(k, u):
	# Interrupt even if native take_hit has already set health to zero locally.
	# In particular the guest driver can still be towing its own player.
	if u == shift._carrier or u == shift._dispatch:
		shift.interrupt_custody(u)
	if not u.has_meta("coop_halted"):
		u.set_meta("coop_halted", true)
		u.disengage()
		u.paths = Patrol.Paths.new()
		u.velocity = Vector2.ZERO
		u.recoil = Vector2.ZERO
		u.attack_wait = 0.
		u._sync_beam()
		u._beam.hide()
		u._sync_collision()
		u.queue_redraw()
		dirty = true
	leases.erase(k)
	processed_custody.erase(k)
	claimed.erase(k)
	sightings.erase(k)
	if u.health <= 0:
		u.down_left = 0.
		u._tilt = 1.
		if u.collision_layer != 0:
			u._sync_collision()
		if not room.host:
			u.cargo.clear()
			u.sensed_cargo = 0
	u.set_physics_process(room.host and u.health > 0)


func _wake(u):
	if not u.has_meta("coop_halted"):
		return
	u.remove_meta("coop_halted")
	u._tilt = 0.
	u._beam.show()
	u._sync_collision()
	u.status_changed.emit()
	u.queue_redraw()
	if room.host:
		u.set_physics_process(true)
	dirty = true


# Do not replay take_hit: it would target the wrong player. Only the host
# calls disabled_enemy, exactly on a live -> stopped transition by a guest.
func _condition(k, u, hp, ms, duration):
	var old = u.health
	var before = u.down_left
	if old <= 0 and hp > 0:
		u.restore_service()
	u.health = clampi(hp, 0, u.max_health)
	u.down_left = ms * .001 if u.health > 0 else 0.
	if u.down_left > 0.:
		u.down_duration = maxf(u.down_left, duration * .001)
	var stopped = old > 0 and u.health <= 0
	var fallen = before <= 0. and u.down_left > 0.
	if u.health < old:
		u._flash_left = Patrol.SHUTDOWN_FLASH if stopped else Patrol.HIT_FLASH
		if u == shift._carrier or u == shift._dispatch:
			shift.interrupt_custody(u)
	if u.health <= 0 or u.down_left > 0.:
		_halt(k, u)
	else:
		_wake(u)
	if stopped:
		if room.host:
			shift.disabled_enemy(u)
		else:
			shift.enemy_disabled.emit(u)
	if old != u.health or fallen or (before > 0. and u.down_left <= 0.):
		u.status_changed.emit()
		u.queue_redraw()


func _track(u, driver, role, point, angle, mode, now):
	return [driver, now + LEASE, u.position, point, u.rotation, angle, now, role, mode]


func _drive(u, row, now, dt):
	var a = clampf(float(now - row[6]) / STEP, 0., 1.)
	var prev = u.position
	u.position = row[2].lerp(row[3], a) if row[2].distance_squared_to(row[3]) < 1600. else row[3]
	u.rotation = lerp_angle(row[4], row[5], a)
	u._animate_travel(dt, prev.distance_to(u.position))
	u.attack_wait = maxf(0., u.attack_wait - dt)
	u.reload_left = maxf(0., u.reload_left - dt)
	u.sight_cooldown = maxf(0., u.sight_cooldown - dt)


func _render(u, dt):
	# Drawing and local fog still run on a disabled replica. A stopped unit
	# must remain visible when a different player later walks into the room.
	u._flash_left = maxf(0., u._flash_left - dt)
	u.visible = u.sight.can_see(u.global_position, false, true)
	if not u.visible:
		return
	if u.health > 0 and u.down_left <= 0.:
		u._sync_beam()
	if u.health > 0 or u.boot_left > 0. or u._flash_left > 0. or u.has_meta("coop_flash"):
		u.queue_redraw()
		if u.health <= 0:
			if u._flash_left > 0.:
				u.set_meta("coop_flash", true)
			else:
				u.remove_meta("coop_flash")


func _proxy(u, role, mode):
	u.set_physics_process(false)
	# Remote pursuit is visual. The native encounter must never count it as
	# chasing this client's player when that player's stamina reaches zero.
	u.pursuing_decoy = role == ROLE_CHASE
	if u.mode != mode:
		u.mode = mode
		u.status_changed.emit()


func _sense(k, u, dt, now):
	if not shift.can_engage() or room.stage.coop_at_exit or not generation.has(k):
		u.spotted_for = 0.
		return
	var lure = shift.decoy if not u.provoked_chase else null
	var decoy = is_instance_valid(lure) and u._sees(lure.global_position)
	if not decoy and not u.sees_actor():
		u.spotted_for = 0.
		return
	u.spotted_for = minf(Patrol.SPOT_SECONDS, u.spotted_for + dt)
	if u.spotted_for < Patrol.SPOT_SECONDS - .00001:
		return
	if sightings.has(k) and now < sightings[k][1]:
		return
	# Wait for the host to select one target. Starting native AI here would
	# let two clients attack and report an alert for the very same patrol.
	var at = lure.global_position if decoy else shift.actor.global_position
	sightings[k] = [decoy, now + LEASE]
	room.send(1, ["d14units", "sight", room.stage.coop_seed, k, generation[k], at, decoy])


func _sighting(id, msg):
	if not room.host or msg.size() != 7 or msg[2] != room.stage.coop_seed:
		return
	if (
		not msg[3] is int
		or not msg[4] is int
		or not msg[5] is Vector2
		or not msg[5].is_finite()
		or not msg[6] is bool
	):
		return
	if not room.states.has(id) or room.states[id][8] or (room.states[id][9] and not msg[6]):
		return
	var k = msg[3]
	var u = unit_for(k)
	if not u or generation.get(k) != msg[4] or u.health <= 0 or u.down_left > 0.:
		return
	var now = Time.get_ticks_msec()
	var old = _claim(k, u, now)
	if (old and old[7] != ROLE_SEARCH) or _role(u) not in [ROLE_FREE, ROLE_SEARCH]:
		return
	var at = msg[5]
	if at.distance_to(room.position_of(id)) > (384. if msg[6] else 48.) or not u._sees(at):
		return
	# Chase the selected actor or projection, even when another player's
	# search was in progress. Never steal a live escort or inspection.
	u.disengage()
	u.rotation = u.global_position.angle_to_point(at)
	leases[k] = _track(u, id, ROLE_CHASE, u.position, u.rotation, Patrol.Mode.CHASE, now)
	_proxy(u, ROLE_CHASE, Patrol.Mode.CHASE)
	if not msg[6] and u.sight_cooldown <= 0.:
		u.sight_cooldown = 30.
		shift.change_alert(2)
	dirty = true


func _start_pursuit(k, u, pos, angle):
	var decoy = sightings[k][0]
	sightings.erase(k)
	previous_role[k] = ROLE_CHASE
	dirty = true
	if room.stage.coop_at_exit or not shift.can_engage():
		return
	if decoy and not is_instance_valid(shift.decoy):
		return
	if not decoy and shift.actor.invisible_left > 0.:
		return
	u.position = pos
	u.rotation = angle
	u.pursuing_decoy = decoy
	u.set_physics_process(true)
	u.begin_chase()
	u.reported_sighting = not decoy


func _follow(k, u, now, dt):
	if u.health <= 0 or u.down_left > 0.:
		_halt(k, u)
		if not room.host and u.down_left > 0.:
			# The host decides when a unit may stand and resume navigation.
			u.down_left = maxf(.001, u.down_left - dt)
			u._tilt = minf(move_toward(u._tilt, 1., dt / .12), minf(1., u.down_left / .18))
		if not u.is_physics_processing():
			_render(u, dt)
		return
	_wake(u)
	var row = _claim(k, u, now) if room.host else targets.get(k)
	if room.host:
		if not row:
			return
	elif not row:
		return
	elif (damage.has(k) or hit_sent.has(k)) and u.provoked_chase and row[0] != room.me:
		# Let the host confirm a change of target caused by a hit before this
		# copy can deal damage. Preserve take_hit's original provocation state.
		u.set_physics_process(false)
		return
	elif _role(u) and (row[7] == ROLE_FREE or row[0] == room.me):
		u.set_physics_process(true)
		return
	elif row[0] == room.me:
		# The local pursuit has ended. Send an explicit release; don't restart
		# it from the host's last echo of the previous owner.
		u.set_physics_process(false)
		_render(u, dt)
		return
	if not room.host and (u == shift._carrier or u == shift._dispatch):
		shift.interrupt_custody(u)
	_proxy(u, row[7], row[8])
	_drive(u, row, now, dt)
	if not room.host:
		if row[7] in [ROLE_FREE, ROLE_SEARCH]:
			_sense(k, u, dt, now)
		else:
			u.spotted_for = 0.
	if not u.is_physics_processing():
		_render(u, dt)


func tick(now):
	if not is_instance_valid(shift):
		return
	if seen_roster != shift.units:
		_index()
	var dt = clampf((now - last_tick) * .001, 0., .1) if last_tick else 0.
	last_tick = now
	for k in roster:
		var u = roster[k]
		if not is_instance_valid(u) or u.is_queued_for_deletion():
			continue
		if not room.host:
			_observe(k, u)
		_follow(k, u, now, dt)
		if not room.host and _role(u) != previous_role.get(k, ROLE_FREE):
			dirty = true
	if now < next_send and not dirty:
		return
	dirty = false
	next_send = now + STEP
	if room.host:
		if not room.peers.is_empty():
			publish()
		return
	var report = PackedInt32Array()
	for k in roster:
		var u = roster[k]
		if not is_instance_valid(u) or u.is_queued_for_deletion():
			continue
		var role = _role(u)
		if (
			not generation.has(k)
			and not (k >= 32 and u.kind == Patrol.Kind.BOX and role in [ROLE_DISPATCH, ROLE_CARRY])
		):
			continue
		var prior = previous_role.get(k, ROLE_FREE)
		if not role and not prior and not damage.has(k):
			continue
		if role != prior:
			previous_role[k] = role
			if role:
				claimed[k] = sequence + 1
			else:
				claimed.erase(k)
		var hit = damage.get(k, [0, 0])
		if damage.has(k):
			hit_sent[k] = sequence + 1
		report.append_array(
			PackedInt32Array(
				[
					k,
					u.kind,
					hit[0],
					hit[1],
					role,
					roundi(u.position.x * 10.),
					roundi(u.position.y * 10.),
					roundi(u.rotation * 1000.),
					generation.get(k, 0),
					u.flight_height,
					roundi(u._anim * 1000.),
					roundi(u.attack_wait * 1000.),
					u.stock,
					roundi(u.reload_left * 1000.),
					roundi(u.sight_cooldown * 1000.)
				]
			)
		)
	damage.clear()
	if not report.is_empty():
		sequence += 1
		room.send(1, ["d14units", report, sequence])


func publish():
	if not room.host or not is_instance_valid(shift):
		return
	if seen_roster != shift.units:
		_index()
	var now = Time.get_ticks_msec()
	var frame = PackedInt32Array()
	for k in roster:
		var u = roster[k]
		if not is_instance_valid(u) or u.is_queued_for_deletion():
			continue
		var driver = _claim(k, u, now)
		var owner = driver[0] if driver else room.me
		var role = driver[7] if driver else _role(u)
		var pos = driver[3] if driver else u.position
		var angle = driver[5] if driver else u.rotation
		var flags = _cards(u) | (ELITE if u.elite else 0) | (BONUS_CLAIMED if u.bonus_claimed else 0)
		frame.append_array(
			PackedInt32Array(
				[
					k,
					u.kind,
					roundi(pos.x * 10.),
					roundi(pos.y * 10.),
					roundi(angle * 1000.),
					u.health,
					u.max_health,
					roundi(u.down_left * 1000.),
					role,
					owner,
					roundi(u._distance * 10.),
					u.flight_height,
					generation[k],
					u.mode,
					roundi(u.down_duration * 1000.),
					roundi(u._anim * 1000.),
					roundi(u.attack_wait * 1000.),
					u.stock,
					roundi(u.reload_left * 1000.),
					roundi(u.repair_left * 1000.),
					roundi(u.boot_left * 1000.),
					flags,
					u.repair_count,
					roundi(u.sight_cooldown * 1000.)
				]
			)
		)
	frames.publish(room, accepted, shift.security, frame, now)


func joined(id):
	# Coalesce simultaneous arrivals instead of broadcasting the roster once
	# to the entire room per arriving player. Their first frame is complete.
	frames.streams.erase(id)
	dirty = true


func _action(u, driver, role, height, anim, wait, stock, reload_ms, can_show):
	if u.kind == Patrol.Kind.DRONE and height in [2, 4] and u.flight_height != height:
		u.flight_height = height
	u._anim = clampi(anim, 0, 3999) * .001
	if u.health <= 0 or u.down_left > 0.:
		return
	var previous_wait = u.attack_wait
	var previous_stock = u.stock
	u.attack_wait = clampi(wait, 0, 3000) * .001
	u.stock = clampi(stock, 0, u.stock_limit)
	u.reload_left = clampi(reload_ms, 0, 30000) * .001
	if previous_stock != u.stock:
		u.status_changed.emit()
	if not can_show or role != ROLE_CHASE or not u.visible or not room.states.has(driver):
		return
	if (
		u.attack_wait > previous_wait + .20
		and u.position.distance_to(room.position_of(driver)) < u.attack_radius + 14.
	):
		var effect = Contact.new()
		effect.binding = u.stock < previous_stock
		shift.add_child(effect)
		effect.global_position = room.position_of(driver)
		effect.source = effect.to_local(u.global_position)


func _accept(id, data, i, now):
	var k = data[i]
	var u = roster.get(k)
	var amount = data[i + 2]
	var down = data[i + 3]
	var role = data[i + 4]
	var at = Vector2(data[i + 5], data[i + 6]) * .1
	if (
		amount < 0
		or amount > 1024
		or down < 0
		or down > 60000
		or role not in [ROLE_FREE, ROLE_CHASE, ROLE_DISPATCH, ROLE_CARRY, ROLE_SEARCH]
	):
		return
	if at.length_squared() > 8192. * 8192.:
		return
	# Native custody summons a replacement when every box has shut down.
	# Allocate the same post on the host before granting that guest custody.
	if not is_instance_valid(u) and data[i + 8] == 0 and k >= 32 and k < MAX_UNITS:
		if data[i + 1] != Patrol.Kind.BOX or role not in [ROLE_DISPATCH, ROLE_CARRY] or room.states[id][8]:
			return
		if amount or down or shift._posts.is_empty():
			return
		for box in roster.values():
			if is_instance_valid(box) and box.kind == Patrol.Kind.BOX and box.health > 0 and box.down_left <= 0.:
				return
		if not shift.security.make_space_for_box():
			return
		u = _replica(k, Patrol.Kind.BOX)
		if not is_instance_valid(u):
			return
		u.position = at
	elif generation.get(k) != data[i + 8]:
		return
	if not is_instance_valid(u) or u.is_queued_for_deletion() or u.kind != data[i + 1] or u.health <= 0:
		return
	if u.position.distance_to(at) > 192.:
		return
	var old = _claim(k, u, now)
	var driving = old and old[0] == id
	if (amount or down) and not room.states[id][8]:
		if driving:
			u.position = at
			u.rotation = data[i + 7] * .001
		var longest = maxi(down, roundi(u.down_left * 1000.))
		var duration = down if down >= longest else roundi(u.down_duration * 1000.)
		_condition(k, u, u.health - amount, longest, duration)
		dirty = true
	if not role or room.states[id][8]:
		if driving and leases.has(k):
			_release(k, u)
		return
	if u.health <= 0 or u.down_left > 0.:
		return
	if role in [ROLE_CHASE, ROLE_SEARCH] and at.distance_to(room.position_of(id)) > 384.:
		return
	if role in [ROLE_DISPATCH, ROLE_CARRY] and u.kind != Patrol.Kind.BOX:
		return
	if role == ROLE_SEARCH and not driving:
		return
	if amount > 0 and role == ROLE_CHASE and not driving and not room.states[id][9]:
		if old and old[7] in [ROLE_CHASE, ROLE_SEARCH]:
			_release(k, u)
			old = null
		if _role(u) in [ROLE_CHASE, ROLE_SEARCH]:
			u.disengage()
	if _role(u) != ROLE_FREE:
		return
	if old and not driving and old[7] != ROLE_SEARCH and old[7] >= role:
		return
	var mode = (
		Patrol.Mode.CHASE
		if role == ROLE_CHASE
		else (Patrol.Mode.ESCORT if role == ROLE_CARRY else Patrol.Mode.RETURN)
	)
	if role == ROLE_SEARCH:
		mode = Patrol.Mode.SEARCH
	if not driving or old[7] != role:
		dirty = true
	leases[k] = _track(u, id, role, at, data[i + 7] * .001, mode, now)
	_proxy(u, role, mode)
	if driving:
		u.sight_cooldown = clampi(data[i + 14], 0, 30000) * .001
	_action(u, id, role, data[i + 9], data[i + 10], data[i + 11], data[i + 12], data[i + 13], true)


func _retire_replica(u):
	# Match Security.retire's physical cleanup without transferring loot or
	# issuing another request to the host. Invisible players and the active
	# carrier may hold collision exceptions for this reinforcement's RID.
	shift.interrupt_custody(u)
	shift.actor.remove_collision_exception_with(u)
	if is_instance_valid(shift._carrier) and shift._carrier != u:
		shift._carrier.remove_collision_exception_with(u)
	shift._former_combatants.erase(u)
	shift._pending_defeat.erase(u)
	u.set_physics_process(false)
	u.queue_free()


func _replica(k, kind):
	var u = roster.get(k)
	if not room.host and k >= 32 and is_instance_valid(u) and u.kind != kind:
		_retire_replica(u)
		_index()
		u = null
	if not is_instance_valid(u) and not shift._posts.is_empty():
		if k >= 32 and k < MAX_UNITS:
			u = shift._spawn(kind)
			u.reinforcement = true
			u.set_meta("coop_post", k)
			_index()
		elif (
			k == Routes.BASE.size() + shift._reserve.size()
			and k < shift._posts.size()
			and shift._posts[k].kind == kind
		):
			u = shift._spawn(kind, k)
			shift._reserve.append(u)
			_index()
	if not is_instance_valid(u) or u.is_queued_for_deletion() or u.kind != kind:
		return null
	return u


func _read_frame(data, now, ack):
	var inspector = null
	var present = {}
	for i in range(0, data.size(), WIDTH):
		var k = data[i]
		var kind = data[i + 1]
		var pos = Vector2(data[i + 2], data[i + 3]) * .1
		var hp = data[i + 5]
		var cap = data[i + 6]
		var ms = data[i + 7]
		var role = data[i + 8]
		var driver = data[i + 9]
		var serial = data[i + 12]
		var mode = data[i + 13]
		if k < 0 or k >= MAX_UNITS or kind not in [0, 1] or pos.length_squared() > 8192. * 8192.:
			continue
		if (
			hp < 0
			or hp > cap
			or cap > 2000
			or cap < 1
			or ms < 0
			or ms > 60000
			or role < 0
			or role > ROLE_SEARCH
			or driver < 1
			or driver > 16
		):
			continue
		if serial < 1 or mode < 0 or mode > Patrol.Mode.SEARCH:
			continue
		var u = _replica(k, kind)
		if not u:
			continue
		present[k] = true
		var fresh = generation.get(k) != serial
		if fresh:
			if generation.has(k):
				shift.interrupt_custody(u)
				u.disengage()
			_forget(k)
			generation[k] = serial
			u._flash_left = 0.
		else:
			_observe(k, u)
		if hit_sent.get(k, 0) <= ack:
			hit_sent.erase(k)
		if claimed.get(k, 0) <= ack:
			claimed.erase(k)
		var pending = hit_sent.has(k) or damage.has(k)
		var prior_role = _role(u)
		var current = mini(hp, u.health) if pending else hp
		var left = maxi(ms, roundi(u.down_left * 1000.)) if pending else ms
		var duration = roundi(u.down_duration * 1000.) if pending and left > ms else clampi(data[i + 14], 1, 60000)
		var flags = data[i + 21]
		_promotion(u, bool(flags & ELITE))
		u.max_health = cap
		_condition(k, u, current, left, duration)
		var was_booting = u.boot_left > 0.
		var repairing = u.repair_left > 0.
		# Every completed repair adds three minutes to the next downtime.
		u.repair_left = maxi(data[i + 19], 0) * .001
		u.boot_left = clampi(data[i + 20], 0, 3000) * .001
		u.bonus_claimed = bool(flags & BONUS_CLAIMED)
		u.repair_count = maxi(data[i + 22], 0)
		if driver != room.me or fresh or sightings.has(k):
			u.sight_cooldown = clampi(data[i + 23], 0, 30000) * .001
		_mirror_cards(u, (flags & CARD_BITS) if u.health > 0 else 0)
		if was_booting != (u.boot_left > 0.) or repairing != (u.repair_left > 0.):
			u.status_changed.emit()
			u.queue_redraw()
		_remember(k, u)
		if fresh:
			u._flash_left = 0.
		var disabled = u.health <= 0 or u.down_left > 0.
		if not disabled and role == ROLE_VISIT:
			inspector = u
		var angle = data[i + 4] * .001
		if not disabled and sightings.has(k) and role == ROLE_CHASE:
			if driver == room.me:
				_start_pursuit(k, u, pos, angle)
				prior_role = _role(u)
			else:
				sightings.erase(k)
		if not disabled and pending and u.provoked_chase and prior_role == ROLE_CHASE and driver != room.me:
			u.set_physics_process(false)
			continue
		var self_driven = (
			not disabled
			and (
				driver == room.me
				or (role == ROLE_FREE and prior_role and (claimed.has(k) or not previous_role.get(k, 0)))
			)
		)
		if self_driven:
			targets[k] = _track(u, room.me, prior_role, u.position, u.rotation, u.mode, now)
			u.set_physics_process(prior_role != ROLE_FREE)
			continue
		if u == shift._carrier or u == shift._dispatch:
			shift.interrupt_custody(u)
		if prior_role and not disabled:
			u.disengage()
		if disabled or fresh or not targets.has(k):
			u.position = pos
			u.rotation = angle
		if role == ROLE_FREE and u._route.get_point_count() > 1:
			u._distance = clampf(data[i + 10] * .1, 0., u._route.get_baked_length())
		if not disabled:
			_proxy(u, role, mode)
		_action(u, driver, role, data[i + 11], data[i + 15], data[i + 16], data[i + 17], data[i + 18], not fresh)
		targets[k] = _track(u, driver, role, pos, angle, mode, now)
	if is_instance_valid(visitor) and visitor != inspector and shift._visitor == visitor:
		shift._visitor = null
		shift.queue_redraw()
	visitor = inspector
	if is_instance_valid(inspector):
		shift._visitor = inspector
	# Alarm drones and temporary boxes are not members of the reserve array.
	# The host may remove any one of these, including a non-tail post.
	for k in roster.keys():
		if k < 32 or present.has(k):
			continue
		var retired = roster[k]
		if not is_instance_valid(retired) or retired.is_queued_for_deletion():
			continue
		if not generation.has(k) and retired in [shift._dispatch, shift._carrier]:
			continue
		_retire_replica(retired)
		_forget(k)
	# A guest's local tier or assignment can keep a withdrawn reserve alive.
	# Remove only from the tail so lower post numbers cannot shift.
	while not shift._reserve.is_empty():
		var last_key = Routes.BASE.size() + shift._reserve.size() - 1
		if present.has(last_key):
			break
		var old = shift._reserve.pop_back()
		if is_instance_valid(old):
			_retire_replica(old)
		_forget(last_key)


func receive(id, msg):
	if not is_instance_valid(shift) or not room.peers.has(id):
		return
	if msg.size() < 3:
		return
	if msg[1] is String:
		if msg[1] == "baseline36":
			if room.host and room.net.updated36.has(id) and msg.size() == 3 and msg[2] == room.stage.coop_seed:
				frames.streams.erase(id)
		elif msg[1] == "sight":
			_sighting(id, msg)
		elif msg[1] == artillery.OP:
			artillery.receive(id, msg)
		else:
			_security(id, msg)
		return
	if not msg[1] is PackedInt32Array or not msg[2] is int or msg[2] < 0:
		return
	var data = msg[1]
	if room.host:
		if msg.size() != 3:
			return
	else:
		if id != 1 or msg.size() not in [7, 8] or msg[3] != room.stage.coop_seed:
			return
		if not msg[4] is int or not msg[5] is int or not msg[6] is int:
			return
		if msg.size() == 8:
			data = frames.receive(room, msg)
			if data == null:
				return
	var stride = UP if room.host else WIDTH
	if data.size() % stride != 0 or data.size() > MAX_UNITS * stride:
		return
	if not room.host:
		shift.security.adopt(msg[4], msg[5], msg[6])
	if seen_roster != shift.units:
		_index()
	var now = Time.get_ticks_msec()
	if room.host:
		if not room.states.has(id) or msg[2] <= accepted.get(id, 0):
			return
		accepted[id] = msg[2]
		var handled = {}
		for i in range(0, data.size(), UP):
			if handled.has(data[i]):
				continue
			handled[data[i]] = true
			_accept(id, data, i, now)
	elif id == 1:
		_read_frame(data, now, msg[2])
