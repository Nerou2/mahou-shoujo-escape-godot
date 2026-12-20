extends RefCounted

const Slide = preload("res://factory/door.gd")
const Hinge = preload("res://factory/hinged_door.gd")
const Reader = preload("res://factory/access_door.gd")
const Track = preload("res://cabinet_track.gd")
const Wave = preload("res://factory/sound_wave.gd")
const Actor = preload("res://player/player.gd")
const STEP_MS = 65
const SCALE = 10000.0
var room
var doors = []
var seen = []
var targets = {}
var drivers = {}
var leases = {}
var previous = -1
var next_sample = 0
var vaults = []
var next_pin = 0
var attempts = {}
var last_reply = 0
var alarm_number = 0


func setup(source):
	room = source
	doors.clear()
	seen.clear()
	targets.clear()
	drivers.clear()
	leases.clear()
	vaults.clear()
	attempts.clear()
	next_pin = 0
	last_reply = 0
	alarm_number = 0
	previous = -1
	next_sample = 0
	# Include fixtures in the same stable order used by the shared contents.
	for door in room.stage.get_node("Doors").get_children():
		if door is Slide or door is Hinge:
			doors.append(door)
			seen.append(_row(doors.size() - 1))
			if door is Reader:
				door.card_accepted.connect(_scanned.bind(doors.size() - 1))
	for box in room.expedition.stock.boxes:
		if box.door is Hinge or box.door is Track:
			doors.append(box.door)
			seen.append(_row(doors.size() - 1))
			if box.passcode:
				vaults.append(doors.size() - 1)
	if room.host:
		room.stage.player.noise_made.connect(_vault_alarm)


# Only physical state is shared. The reader's card, inventory slot, contact
# latch and scan progress stay with the person holding the card.
func _row(i):
	var d = doors[i]
	var offset = d.angle if d is Hinge else (d.progress if d is Track else d.slide)
	var phase = int(d.phase) if d is Reader else -1
	return [i, int(d.has_lock), roundi(offset * SCALE), phase, int(d._entry_side) if phase > 0 else 0]


func _valid(row):
	if not row is Array or row.size() != 5:
		return false
	for v in row:
		if not v is int:
			return false
	if row[0] < 0 or row[0] >= doors.size() or row[1] not in [0, 1]:
		return false
	var d = doors[row[0]]
	var limit = Hinge.MAX_ANGLE if d is Hinge else (d.travel() if d is Track else Slide.TRAVEL)
	if row[2] < 0 or row[2] > roundi(limit * SCALE):
		return false
	if d is Reader:
		if row[1] != 0 or row[3] < 0 or row[3] > 3 or row[4] not in [-1, 0, 1]:
			return false
		# The host's patrol moves the panel without running a card scan.
		# A peer may finish its own scan cycle only with the panel fully shut.
		return row[3] != Reader.Phase.SECURED or (row[4] == 0 and (row[2] == 0 or not room.host))
	return row[3] == -1 and row[4] == 0


func _forward(rows, except_id = 0):
	if rows.is_empty():
		return
	if room.host:
		for peer in room.peers:
			if peer != except_id:
				room.send(peer, ["d14door", rows, false])
	else:
		room.send(1, ["d14door", rows, false])


func joined(id):
	if not room.host:
		return
	_reclaim(id)
	attempts.erase(id)
	var rows = []
	for i in doors.size():
		rows.append(targets[i] if targets.has(i) else _row(i))
	room.send(id, ["d14door", rows, true])
	var cleared = []
	for i in doors.size():
		if doors[i] is Reader and doors[i].free_passage:
			cleared.append(i)
	if cleared:
		room.send(id, ["d18access", cleared])


# Only a completed native card scan can grant permanent team access.
# Opening from inside and an enemy moving the panel are temporary.
func _scanned(i):
	var d = doors[i]
	if d.free_passage:
		return
	if room.host:
		_grant(i)
	else:
		room.send(1, ["d14frame", room.expedition._snapshot()])
		room.send(1, ["d18access", room.stage.coop_seed, i, d._entry_side])


func _grant(i):
	doors[i].free_passage = true
	room.expedition._all(["d18access", [i]])


func restore_access(id, msg):
	if room.host:
		if msg.size() != 4 or msg[1] != room.stage.coop_seed or not msg[2] is int or not msg[3] is int:
			return
		var i = msg[2]
		if i < 0 or i >= doors.size() or not doors[i] is Reader or msg[3] not in [-1, 1]:
			return
		if not room.states.has(id) or room.states[id][8]:
			return
		var d = doors[i]
		if d._automatic_side(msg[3]):
			return
		var reader = d.front if msg[3] > 0 else d.back
		var at = reader.to_local(room.position_of(id))
		if at.y < -.1 or at.length() > d.HAND_REACH + .2:
			return
		if not room.expedition.stock.mission_keys.get(id, {}).has(String(d.access_code)):
			return
		_grant(i)
		return
	if id != 1 or msg.size() != 2 or not msg[1] is Array or msg[1].size() > doors.size():
		return
	for i in msg[1]:
		if i is int and i >= 0 and i < doors.size() and doors[i] is Reader:
			doors[i].free_passage = true


func _reclaim(reused = 0):
	for i in drivers.keys():
		var driver = drivers[i]
		if driver == room.me or (driver != reused and room.peers.has(driver)):
			continue
		drivers.erase(i)
		leases.erase(i)
		var d = doors[i]
		if d is Reader:
			targets.erase(i)
			d.enemy_access = false
			d.phase = Reader.Phase.CLOSING
			seen[i] = []


func _accept(id, row, now):
	var i = row[0]
	var d = doors[i]
	if not d.passcode.is_empty():
		return false
	# First active sensor or authorized reader drives the native cycle.
	if d is Reader:
		if drivers.has(i):
			return drivers[i] == id
		if d.phase != Reader.Phase.SECURED or row[3] not in [Reader.Phase.OPENING, Reader.Phase.WAITING]:
			return false
		if not room.states.has(id) or room.states[id][8] or not d._automatic_side(row[4]):
			return false
		var local = d.to_local(room.position_of(id))
		# The source can move during a 65 ms sample. The first sensor report
		# includes a fresh frame so the hallway cannot fake an inside opening.
		if not d.free_passage and local.y * d.room_side < -4.:
			return false
		return absf(local.x) <= d.HALF + d.HAND_REACH + 8. and absf(local.y) <= d.HAND_REACH + d.THICKNESS + 8.
	if row[1] != 0 or d.is_gripped():
		return false
	return leases.get(i, 0) <= now or drivers.get(i, 0) == id


func _record(i, id, row, now):
	if row[3] == 0:
		drivers.erase(i)
	elif row[3] > 0:
		if not room.host and id == room.me and not drivers.has(i):
			room.send(1, ["d14frame", room.expedition._snapshot()])
		drivers[i] = id
	elif room.host:
		drivers[i] = id
		leases[i] = now + STEP_MS * 3


func receive(id, msg):
	if msg.size() != 3 or not msg[1] is Array or msg[1].size() > doors.size() or not msg[2] is bool:
		return
	if not room.peers.has(id) or (room.host and msg[2]) or (not room.host and id != 1):
		return
	var now = Time.get_ticks_msec()
	var accepted = []
	var corrected = []
	var included = {}
	for row in msg[1]:
		if not _valid(row):
			continue
		var i = row[0]
		if included.has(i):
			continue
		included[i] = true
		var current = targets[i] if targets.has(i) else _row(i)
		if room.host and not _accept(id, row, now):
			if current != row:
				corrected.append(current)
			continue
		if current == row:
			continue
		_record(i, id, row, now)
		_follow(i, row)
		if room.host:
			accepted.append(row)
	if room.host:
		_forward(accepted, id)
		if not corrected.is_empty():
			room.send(id, ["d14door", corrected, false])


func _follow(i, row):
	var d = doors[i]
	if not d.passcode.is_empty():
		if row[1] == 0 and d.has_lock:
			d.unlock(d.passcode)
		elif row[1] == 1 and not d.has_lock:
			d.secure_after_escort(room.stage.player)
		var pad = room.stage.ui.get_node_or_null("VaultKeypad")
		if pad and pad.visible and pad.door == d and not d.has_lock:
			pad._close()
		targets.erase(i)
		seen[i] = _row(i)
		return
	if int(d.has_lock) != row[1]:
		d.has_lock = bool(row[1])
		d.lock_changed.emit()
		d.queue_redraw()
	if d is Reader:
		# Suspend the native local advance() on observers: the observer may
		# already stand on the far side and would immediately close this door.
		var lighting = d.phase == Reader.Phase.SECURED and row[3] > 0
		d.enemy_access = true
		if row[3] > 0:
			d.phase = row[3]
			d._entry_side = row[4]
		elif row[2] > 0:
			d.phase = Reader.Phase.SECURED
		else:
			d.phase = Reader.Phase.CLOSING
		if lighting:
			d._clear_scan()
			d.front.display(1.0, true)
			d.back.display(1.0, true)
	targets[i] = row
	seen[i] = _row(i)


func _animate(i, dt):
	var row = targets[i]
	var d = doors[i]
	if d.is_gripped():
		return
	var goal = row[2] / SCALE
	var actor = room.stage.player
	if d is Reader and goal < d.slide and d._in_doorway(actor):
		return
	# Native movement refreshes collision, visibility, opened and the artwork.
	# Respect local obstructions and resume the move once the doorway clears.
	if row[2] != seen[i][2]:
		if d is Hinge:
			# A patrol can move a locked panel. Keep native stool and body checks.
			d._turn_to(move_toward(d.angle, goal, dt * 5.8), null, row[1] != 0)
		elif d is Track:
			d.progress = move_toward(d.progress, clampf(goal, 0., d.travel()), dt * 85.)
			d.opened = d.progress >= d.travel() * .72
			d.panel_moved.emit()
			d.queue_redraw()
		else:
			var speed = Reader.PANEL_SPEED if d is Reader else 85.0
			d._slide_by(move_toward(d.slide, goal, dt * speed) - d.slide, actor, true)
		seen[i] = _row(i)
	if seen[i][2] != row[2]:
		return
	if d is Reader and row[3] == Reader.Phase.SECURED:
		d.phase = Reader.Phase.SECURED
		d.enemy_access = row[2] > 0
		d.front.display(0.0, false)
		d.back.display(0.0, false)
		if not d.enemy_access and d._scanning and d._progress > 0:
			d._scanning.display(d._progress, false)
	targets.erase(i)
	seen[i] = _row(i)


func tick(now):
	var dt = clampf((now - previous) * 0.001, 0.0, 0.08) if previous >= 0 else 0.016
	previous = now
	for i in targets.keys():
		# A local hand or body can take over a moving manual door.
		if not doors[i] is Reader and _row(i) != seen[i]:
			targets.erase(i)
		else:
			_animate(i, dt)
	if now < next_sample:
		return
	next_sample = now + STEP_MS
	if room.host:
		_reclaim()
	var changed = []
	for i in doors.size():
		if targets.has(i):
			continue
		var row = _row(i)
		if row == seen[i]:
			continue
		seen[i] = row
		_record(i, room.me, row, now)
		changed.append(row)
	_forward(changed)


func free_digits(body) -> bool:
	return (
		(not body.is_worn(&"fingers") and not body.covered_for_tools(&"fingers"))
		or (not body.wearing_heels and not body.is_worn(&"toes") and not body.covered_for_tools(&"toes"))
	)


func submit_code(door, pin):
	var i = doors.find(door)
	if room.host or i not in vaults or not door.has_lock:
		return
	next_pin += 1
	room.send(1, ["d14frame", room.expedition._snapshot()])
	room.send(1, ["vault21", room.stage.coop_seed, room.stage.vault_seed, i, pin, next_pin])


func _vault_alarm(cue, at):
	if cue != Actor.NoiseCue.ALARM:
		return
	for i in vaults:
		if not doors[i].interaction_point().is_equal_approx(at):
			continue
		alarm_number += 1
		room.expedition._all(["vault21", room.stage.coop_seed, room.stage.vault_seed, i, "alarm", alarm_number])
		return


func _show_alarm(d):
	# Repeat only the native wave and sound on guests. The host already
	# dispatched the drone, raised the alert and notified nearby units.
	var shift = room.expedition.shift
	var at = d.interaction_point()
	var view: Rect2 = room.stage.get_node("Sight").view()
	if not view.has_point(at):
		view.position = at - view.size * .5
	var areas = shift._sound_zones.reach(shift._floor_plan.location_at(at), true, view)
	var wave = Wave.new()
	shift.add_child(wave)
	wave.play(Actor.NoiseCue.ALARM, at, areas, true)
	room.message("密码错误 · 保险箱警报已触发")


func _can_reach(id, d):
	if not room.states[id][10] or room.states[id][8] or not d.has_lock:
		return false
	var pos = room.position_of(id)
	var at = d.interaction_point()
	if pos.distance_to(at) > d.HAND_REACH + .2 or (pos - at).dot(d.face_normal()) < -.1:
		return false
	# Match the native fixture reach test from the guest's reported position.
	var ray = PhysicsRayQueryParameters2D.create(
		pos, at, 1, [room.stage.player.get_rid(), d.get_parent().get_rid(), d.get_rid()]
	)
	return d.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func code_packet(id, msg):
	if msg.size() != 6 or msg[1] != room.stage.coop_seed or not msg[2] is int or not msg[3] is int:
		return
	var i = msg[3]
	if i not in vaults or not msg[5] is int or msg[5] <= 0 or msg[5] > 2147483647:
		return
	var d = doors[i]
	var n = msg[5]
	if not room.host:
		if id != 1 or msg[2] != room.stage.vault_seed:
			return
		if msg[4] is bool and msg[4] and n > last_reply and n <= next_pin:
			last_reply = n
			room.stage.player.action_resolved.emit(true)
		elif msg[4] is String and msg[4] == "alarm" and n > alarm_number:
			alarm_number = n
			_show_alarm(d)
		return
	if not room.states.has(id) or not msg[4] is String or msg[4].length() != 4 or n <= attempts.get(id, 0):
		return
	for digit in msg[4]:
		if digit not in "0123456789":
			return
	if msg[2] != room.stage.vault_seed:
		room.send(id, ["note", "保险箱密码已更换，请重新查看密码卡"])
		return
	attempts[id] = n
	if not _can_reach(id, d):
		room.send(id, ["d14door", [_row(i)], false])
		room.send(id, ["note", "保险箱已打开" if not d.has_lock else "请靠近密码键盘后重试"])
		return
	if d.unlock(msg[4]):
		var pad = room.stage.ui.get_node_or_null("VaultKeypad")
		if pad and pad.visible and pad.door == d:
			pad._close()
		room.send(id, ["vault21", room.stage.coop_seed, msg[2], i, true, n])
		# Commit the full open state before issuing any subsequent item grants.
		seen[i] = _row(i)
		_forward([seen[i]])
	else:
		room.expedition.shift.trigger_alarm(d.interaction_point())


func vaults_changed():
	# A keypad opened before custody must not submit a stale code for a
	# freshly issued card. Late joiners receive the host's lock snapshot.
	var pad = room.stage.ui.get_node_or_null("VaultKeypad")
	if pad and pad.visible:
		pad._close()
	if not room.host:
		return
	var locked = []
	for i in vaults:
		var d = doors[i]
		d.secure_after_escort(room.stage.player)
		targets.erase(i)
		seen[i] = _row(i)
		locked.append(seen[i])
	_forward(locked)


func secure_vaults():
	# An accepted guest escort uses the same renewal as native host custody.
	if room.host:
		room.expedition.stock.renew_vaults()
