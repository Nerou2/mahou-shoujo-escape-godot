extends RefCounted

# Factory-only transport for the host's complete roster. The TCP connection
# and seed identify the session. A positive serial replaces the baseline.
# A negative serial carries absolute fields from the next version. Never
# accumulate rounded differences into health, timers, ownership or position.
const WIDTH = 24
const LIMIT = 96
const REFRESH_MS = 5500
const Stream = preload("res://multiplayer/network/wire.gd")
var revision = 0
var previous = PackedInt32Array()
var streams = {}
var refresh = 0
var request_at = 0


static func changes(frame, old):
	var result = PackedInt32Array()
	if old.size() != frame.size() or frame.is_empty():
		return result
	for i in range(0, frame.size(), WIDTH):
		# Roster changes and patrol rotations get an independent full frame.
		if old[i] != frame[i] or old[i + 1] != frame[i + 1] or old[i + 12] != frame[i + 12]:
			return PackedInt32Array()
		var anchor = result.size()
		result.append(0)
		var mask = 0
		for j in WIDTH:
			if frame[i + j] == old[i + j]:
				continue
			mask |= 1 << j
			result.append(frame[i + j])
		result[anchor] = mask
	return result if result.size() * 2 < frame.size() else PackedInt32Array()


static func expand(old, patch):
	if old.is_empty() or old.size() % WIDTH or old.size() > LIMIT * WIDTH or patch.size() > old.size():
		return null
	var result = old.duplicate()
	var cursor = 0
	for i in range(0, result.size(), WIDTH):
		if cursor >= patch.size():
			return null
		var mask = patch[cursor]
		cursor += 1
		if mask < 0 or mask >= (1 << WIDTH) or mask & ((1 << 12) | 3):
			return null
		var j = 0
		while mask:
			if mask & 1:
				if cursor >= patch.size():
					return null
				result[i + j] = patch[cursor]
				cursor += 1
			mask >>= 1
			j += 1
	return result if cursor == patch.size() else null


func publish(room, accepted, security, frame, now):
	var patch = PackedInt32Array()
	if now >= refresh:
		refresh = now + REFRESH_MS
	elif not room.net.updated36.is_empty():
		patch = changes(frame, previous)
	revision += 1
	var cache = {}
	var left = ceili(security.remaining * 1000.)
	for peer in room.peers:
		var stream = room.peers[peer]
		var current = room.net.updated36.has(peer)
		var small = current and not patch.is_empty() and streams.get(peer) == stream.get_instance_id()
		var serial = (-revision if small else revision) if current else 0
		var ack = accepted.get(peer, 0)
		var compress = room.net.efficient.has(peer)
		# Acknowledgements belong to the driver. Never reuse a different peer's
		# acknowledgement, even when all the rest of the simulation is identical.
		var key = [serial, ack, compress]
		if not cache.has(key):
			var packet = [
				"d14units",
				patch if small else frame,
				ack,
				room.stage.coop_seed,
				security.cycle,
				security.command,
				left
			]
			if current:
				packet.append(serial)
			var buf = var_to_bytes(packet)
			cache[key] = Stream.pack(buf) if compress else buf
		if room.net.write(stream, cache[key]) and current:
			streams[peer] = stream.get_instance_id()
		else:
			streams.erase(peer)
	previous = frame


func receive(room, msg):
	var serial = msg[7]
	if not serial is int or not serial or not room.net.updated36.has(1):
		return null
	var data = msg[1]
	if data.size() > WIDTH * LIMIT:
		return null
	if serial < 0:
		if serial != -revision - 1:
			return _recover(room)
		data = expand(previous, data)
		if data == null:
			return _recover(room)
	elif data.size() % WIDTH:
		return null
	previous = data
	revision = absi(serial)
	return data


func _recover(room):
	var now = Time.get_ticks_msec()
	if now >= request_at:
		request_at = now + 1100
		room.send(1, ["d14units", "baseline36", room.stage.coop_seed])
	return null
