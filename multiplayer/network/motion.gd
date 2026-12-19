extends RefCounted
# Absolute fields, never accumulated deltas. TCP delivers the full baseline
# before the first change. Missing fields are left untouched.
const TAG = 248
const TEAM = 247
# Negotiated extension to TAG. A record with zero motion bits stores
# 1..6 absolute durability values for slots already in the full baseline.
const WEAR = 245
const WEAR_LIMIT = 6
const WEAR_BYTES = 9
const XY = 16
const ANGLE = 32
const STAMINA = 64
const ACTION = 128
const TEAM_SIZE = 17
const LIMIT = 16


static func size(mask):
	return (
		1
		+ (4 if mask & XY else 0)
		+ (2 if mask & ANGLE else 0)
		+ (2 if mask & STAMINA else 0)
		+ (2 if mask & ACTION else 0)
	)


static func append(buf, id, v, old):
	var mask = 0
	if v[0] != old[0] or v[1] != old[1]:
		mask |= XY
	if v[2] != old[2]:
		mask |= ANGLE
	if v[5] != old[5]:
		mask |= STAMINA
	if v[3] != old[3] or v[4] != old[4] or v[7] != old[7] or v[8] != old[8]:
		mask |= ACTION
	if not mask:
		return
	var b = buf.size()
	buf.resize(b + size(mask))
	buf[b] = (id - 1) | mask
	b += 1
	if mask & XY:
		buf.encode_s16(b, clampi(roundi(v[0] * 8.), -32768, 32767))
		buf.encode_s16(b + 2, clampi(roundi(v[1] * 8.), -32768, 32767))
		b += 4
	if mask & ANGLE:
		buf.encode_s16(b, roundi(wrapf(v[2], -PI, PI) * 8192.))
		b += 2
	if mask & STAMINA:
		# compact() already snaps stamina to 0.05. Values beyond the u16
		# range are sent through the original full-frame path.
		buf.encode_u16(b, roundi(v[5] * 20.))
		b += 2
	if mask & ACTION:
		buf[b] = int(v[3]) | (int(v[4]) << 1) | (int(v[7]) << 3)
		buf[b + 1] = int(v[8]) + 1


static func append_wear(buf, id, values, prev):
	if values.size() != prev.size():
		return false
	var dirty = []
	for idx in values:
		var old = prev.get(idx)
		var pair = values[idx]
		if not old or old[1] != pair[1]:
			return false
		if pair[0] != old[0]:
			if dirty.size() >= WEAR_LIMIT or idx < 0 or idx >= 64:
				return false
			dirty.append(idx)
	if dirty.is_empty():
		return false
	var offset = buf.size()
	buf.resize(offset + 2 + WEAR_BYTES * dirty.size())
	buf[0] = WEAR
	buf[offset] = id - 1
	buf[offset + 1] = dirty.size()
	offset += 2
	for idx in dirty:
		buf[offset] = idx
		buf.encode_double(offset + 1, values[idx][0])
		offset += WEAR_BYTES
	return true


static func read(room, src, buf):
	if buf.size() < 4:
		return
	var wear = buf[0] == WEAR
	var stride = 11 + (2 + WEAR_BYTES * WEAR_LIMIT if wear else 0)
	if buf.size() > 1 + stride * (1 if room.host else LIMIT):
		return
	var pos = 1
	var seen = 0
	var worn = 0
	var patch = {}
	while pos < buf.size():
		var key = buf[pos]
		var id = (key & 15) + 1
		var bit = 1 << (id - 1)
		var n = size(key)
		if room.host and src != id:
			return
		var k = pos + 1
		if n == 1:
			if not wear or worn & bit or k >= buf.size():
				return
			worn |= bit
			var count = buf[k]
			k += 1
			pos = k + WEAR_BYTES * count
			if count < 1 or count > WEAR_LIMIT or pos > buf.size():
				return
			if id == room.me or not room.states.has(id):
				continue
			var equipped = patch[id] if patch.has(id) else room.states[id].duplicate()
			var values = equipped[10].duplicate()
			var used = 0
			for i in count:
				var index = buf[k]
				var value = buf.decode_double(k + 1)
				k += WEAR_BYTES
				if (
					index >= 64
					or not values.has(index)
					or used & (1 << index)
					or not is_finite(value)
					or value < 0.
					or value > 100000.
				):
					return
				used |= 1 << index
				values[index] = [value, values[index][1]]
			equipped[10] = values
			patch[id] = equipped
			continue
		if pos + n > buf.size() or seen & bit:
			return
		seen |= bit
		pos += n
		if id == room.me or not room.states.has(id):
			continue
		var s = patch[id] if patch.has(id) else room.states[id].duplicate()
		if key & XY:
			s[0] = buf.decode_s16(k) / 8.
			s[1] = buf.decode_s16(k + 2) / 8.
			k += 4
		if key & ANGLE:
			s[2] = buf.decode_s16(k) / 8192.
			k += 2
		if key & STAMINA:
			var stam = buf.decode_u16(k) * .05
			if stam > s[7] + .051:
				return
			s[6] = minf(stam, s[7])
			k += 2
		if key & ACTION:
			var flags = buf[k]
			var index = int(buf[k + 1]) - 1
			if flags > 15 or index >= room.slots.size():
				return
			s[3] = flags & 1
			s[5] = (flags >> 1) & 3
			s[8] = bool(flags & 8)
			s[9] = index
		patch[id] = s
	for id in patch:
		if room.host:
			room.accept_pos(id, patch[id])
		else:
			room.states[id] = patch[id]
			room.down[id] = patch[id][8]


# Factory snapshots have different units and slot semantics. Only use a short
# record for motion when every gameplay field and the equipment list match.
static func same_gear(a, b):
	return (
		b
		and a[3] == b[3]
		and a[4] == b[4]
		and a[5] == b[5]
		and a[7] == b[7]
		and a[8] == b[8]
		and a[9] == b[9]
		and a[10] == b[10]
	)


static func append_team(buf, id, s):
	var pos = buf.size()
	buf.resize(pos + TEAM_SIZE)
	buf[pos] = id
	buf.encode_s32(pos + 1, roundi(s[0] * 10))
	buf.encode_s32(pos + 5, roundi(s[1] * 10))
	buf.encode_float(pos + 9, s[2])
	buf.encode_s32(pos + 13, roundi(s[6] * 10))


static func read_team(expedition, src, buf):
	var room = expedition.room
	if buf.size() < 1 + TEAM_SIZE or buf.size() > 1 + TEAM_SIZE * LIMIT or (buf.size() - 1) % TEAM_SIZE:
		return
	if room.host and (buf.size() != 1 + TEAM_SIZE or buf[1] != src):
		return
	var patch = {}
	for pos in range(1, buf.size(), TEAM_SIZE):
		var id = int(buf[pos])
		if id < 1 or id > LIMIT or patch.has(id):
			return
		if id == room.me or not room.states.has(id):
			continue
		var s = room.states[id].duplicate()
		s[0] = buf.decode_s32(pos + 1) * .1
		s[1] = buf.decode_s32(pos + 5) * .1
		s[2] = buf.decode_float(pos + 9)
		s[6] = buf.decode_s32(pos + 13) * .1
		if not expedition._valid(s) or (s[8] and not expedition._at_gate(Vector2(s[0], s[1]))):
			return
		patch[id] = s
	for id in patch:
		room.states[id] = patch[id]
		if room.host:
			expedition.changed[id] = patch[id]
