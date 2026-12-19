extends RefCounted

# Stools are native collision bodies. Send only changed positions and let
# the host sweep each guest push through its own floor and doors.
var room
var seats = []
var dirty = {}
var last_sent = {}
var unconfirmed = {}
var epoch = 0
var due = 0
var applying = false
var ready = false
var sequence = 0


func setup(source):
	room = source
	seats = room.stage.stools
	ready = room.host
	for i in seats.size():
		seats[i].shifted.connect(_moved.bind(i))
		last_sent[i] = seats[i].position


func _moved(_old, i):
	if not applying and ready:
		dirty[i] = true


func joined(id):
	var positions = PackedVector2Array()
	for seat in seats:
		positions.append(seat.position)
	room.send(id, ["stool20", epoch, positions])


func custody():
	if not room.host:
		return
	epoch += 1
	applying = true
	for seat in seats:
		seat.relocate(seat.home)
	applying = false
	dirty.clear()
	for id in room.peers:
		joined(id)


func receive(id, m):
	if m.size() < 3 or not m[1] is int:
		return
	if not room.host and m.size() == 3:
		if m[1] < epoch or not m[2] is PackedVector2Array or m[2].size() != seats.size():
			return
		for pos in m[2]:
			if not pos.is_finite():
				return
		epoch = m[1]
		dirty.clear()
		unconfirmed.clear()
		applying = true
		for i in seats.size():
			seats[i].relocate(m[2][i])
			last_sent[i] = m[2][i]
		applying = false
		ready = true
		return
	if not ready or m[1] != epoch or m.size() != 6 or not m[2] is int or m[2] not in range(seats.size()):
		return
	var i = m[2]
	if not m[3] is Vector2 or not m[3].is_finite() or not m[4] is int or not m[5] is int:
		return
	var seat = seats[i]
	if room.host:
		if (
			room.states.has(id)
			and not room.states[id][8]
			and room.position_of(id).distance_to(seat.global_position) < 112.
			and m[3].length() <= 48.
		):
			seat.push(m[3])
		# Confirm rejected movement too so a client never keeps a local offset.
		room.send(id, ["stool20", epoch, i, seat.position, id, m[5]])
	else:
		if unconfirmed.has(i):
			if m[4] != room.me or unconfirmed[i] != m[5]:
				return
			unconfirmed.erase(i)
		var pending = seat.position - last_sent[i] if dirty.has(i) else Vector2.ZERO
		applying = true
		seat.relocate(m[3])
		last_sent[i] = m[3]
		if not pending.is_zero_approx():
			seat.push(pending)
		applying = false


func tick(now):
	if now < due or dirty.is_empty():
		return
	due = now + 95
	for i in dirty:
		var pos = seats[i].position
		if room.host:
			for id in room.peers:
				room.send(id, ["stool20", epoch, i, pos, 1, 0])
		else:
			var motion = pos - last_sent[i]
			if motion.is_zero_approx():
				continue
			sequence += 1
			unconfirmed[i] = sequence
			room.send(1, ["stool20", epoch, i, motion.limit_length(48.), room.me, sequence])
			last_sent[i] = pos
	dirty.clear()
