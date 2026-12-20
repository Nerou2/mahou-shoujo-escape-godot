extends RefCounted

# Reliable ordered streams. New peers get a full view for each phase and
# after reconnect. Keep one private baseline per recipient, never per role.
const COMPRESSED = 246
const LIMIT = 45000
const TIMERS = [
	"invisible_left",
	"left",
	"strike",
	"sab",
	"bell",
	"fail",
	"repair_left",
	"skill_left",
	"vent_left",
	"mask_left",
	"cover_left",
	"cooldown",
	"wait_ms",
	"load_ms"
]
var last = {}


static func pack(raw):
	if raw.size() < 320 or raw.size() > LIMIT:
		return raw
	var zipped = raw.compress(FileAccess.COMPRESSION_FASTLZ)
	if zipped.size() + 12 >= raw.size() or zipped.is_empty():
		return raw
	var frame = PackedByteArray([COMPRESSED, 0, 0])
	frame.encode_u16(1, raw.size())
	frame.append_array(zipped)
	return frame


static func unpack(frame):
	if frame.size() < 4:
		return PackedByteArray()
	var n = frame.decode_u16(1)
	if n < 320 or n > LIMIT or frame.size() >= n:
		return PackedByteArray()
	var raw = frame.slice(3).decompress(n, FileAccess.COMPRESSION_FASTLZ)
	return raw if raw.size() == n else PackedByteArray()


static func age(key, value, ms):
	if key in TIMERS and value is int:
		return maxi(0, value - ms)
	return value


func transmit(room, id, epoch, view, now):
	if not room.peers.has(id):
		return
	var stream = room.peers[id].get_instance_id()
	var prev = last.get(id)
	var msg = []
	if not prev or stream != prev[0] or prev[1].phase != view.phase or epoch != prev[3]:
		msg = ["shadow21", epoch, "view", view]
	else:
		var ms = now - prev[2]
		var changed = {}
		var removed = []
		for key in view:
			if not prev[1].has(key) or age(key, prev[1][key], ms) != view[key]:
				changed[key] = view[key]
		for key in prev[1]:
			if not view.has(key):
				removed.append(key)
		if changed.is_empty() and removed.is_empty():
			return
		msg = ["shadow21", epoch, "patch34", [ms, changed, removed]]
	if room.net.send(id, msg):
		last[id] = [stream, view.duplicate(true), now, epoch]
	else:
		last.erase(id)


static func merge(data, packet):
	if not packet is Array or packet.size() != 3 or not packet[0] is int or packet[0] < 0:
		return {}
	if not packet[1] is Dictionary or not packet[2] is Array:
		return {}
	var state = data.duplicate()
	for key in TIMERS:
		if state.has(key):
			state[key] = age(key, state[key], packet[0])
	for key in packet[2]:
		state.erase(key)
	state.merge(packet[1], true)
	return state
