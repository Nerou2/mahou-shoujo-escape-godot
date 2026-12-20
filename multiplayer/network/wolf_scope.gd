extends RefCounted
# Only the host has all player positions. Send the visible subset to new
# clients. A full baseline is mandatory on entry, even for a stationary actor.
var masks = {}
var marks = {}
var allowed = 0
var walls = []
var factor = 0.
var cache = {}


func clear():
	masks.clear()
	marks.clear()
	cache.clear()
	walls.clear()
	factor = 0.
	allowed = 0


func forget(id):
	masks.erase(id)
	marks.erase(id)
	var bit = 1 << (id - 1)
	for owner in masks:
		masks[owner] &= ~bit
	allowed &= ~bit
	cache.erase(id)


func filtering(room):
	return room.in_shadow() and not room.shadow.data.has("arena") and room.shadow.data.phase != "ready"


func permits(room, id):
	return room.host or not room.net.modern.has(1) or not filtering(room) or (allowed & (1 << (id - 1))) != 0


# Reliable angle snapshots are quantized to .01 rad. Restore the exact
# eight keyboard headings at the tangent so the left and right edges agree.
static func forward(heading: float) -> Vector2:
	var straight = snappedf(heading, PI * .25)
	return Vector2.UP.rotated(straight if absf(heading - straight) <= .0051 else heading)


static func facing(direction: Vector2, offset: Vector2) -> bool:
	return direction.dot(offset) >= -.0001


func in_front(room, id, other):
	if not room.states.has(id) or not room.states.has(other):
		return false
	return facing(forward(room.states[id][2]), room.position_of(other) - room.position_of(id))


func radius(game, id):
	var c = game.server
	return game.SIGHT_OUTAGE if c.fault == 1 and id not in c.impostors else game.SIGHT_NORMAL


func view(room, id):
	if not room.states.has(id):
		return 0
	var game = room.shadow
	var mask = 0
	var council = game.server
	if council.phase != "end" and council.watching(id) and room.net.updated39.has(id):
		# Global observers do not need the wall cache or sight intersections.
		for other in room.states:
			if other != id and other != council.concealed and not council.arriving.has(other):
				mask |= 1 << (other - 1)
		return mask
	var map = game.map
	if factor != map.layout.factor:
		walls.clear()
		cache.clear()
		factor = map.layout.factor
		for raw in map.layout.partitions:
			var wall = map.layout._resize(raw)
			walls.append([wall, map._volume(wall)])
	var at = room.position_of(id)
	var reach = radius(game, id)
	var entry = cache.get(id)
	if not entry or not entry[0].has_point(at):
		var cell = Rect2(at, Vector2.ZERO).grow(32.)
		var bounds = cell.grow(game.SIGHT_NORMAL)
		var nearby = []
		for row in walls:
			if bounds.intersects(row[0], true):
				nearby.append(row[1])
		entry = [cell, nearby]
		cache[id] = entry
	var looking = forward(room.states[id][2])
	for other in room.states:
		if other == id or other == game.server.concealed or game.server.arriving.has(other):
			continue
		var there = room.position_of(other)
		if game.server.phase == "play" and not facing(looking, there - at):
			continue
		if (
			game.server.phase == "play"
			and game.server.watching(other)
			and at.distance_squared_to(there) > game.DISCOVERY * game.DISCOVERY
		):
			continue
		if at.distance_squared_to(there) <= reach * reach and map._clear(at, there, entry[1]):
			mask |= 1 << (other - 1)
	return mask


func reports(room, id, mask):
	var game = room.shadow
	var c = game.server
	var result = {}
	if not c.reports or c.phase != "play" or c.watching(id) or not room.states.has(id):
		return result
	for victim in c.reports:
		if not (mask & (1 << (victim - 1))) or victim == c.concealed:
			continue
		if c.close_to(id, victim):
			result[victim] = room.position_of(victim)
	return result


func send_view(net, id, changes, parts):
	var room = net.r
	var mask = view(room, id)
	var before = masks.get(id, 0)
	var signals = reports(room, id, mask)
	if masks.get(id, -1) != mask or marks.get(id, {}).keys() != signals.keys():
		if not net.send(id, ["scope31", room.shadow.epoch, mask, signals]):
			net.first[id] = true
			return
		masks[id] = mask
		marks[id] = signals
	var batch = {}
	var buf = PackedByteArray([preload("res://multiplayer/network/motion.gd").TAG])
	for j in room.states:
		var bit = 1 << (j - 1)
		if not (mask & bit):
			continue
		if not (before & bit) or net.first.has(id):
			batch[j] = net.last_frame[j]
		elif changes.has(j):
			batch[j] = changes[j]
		elif parts.has(j):
			buf.append_array(parts[j])
	if (batch and not net.send(id, ["batch", batch])) or (buf.size() > 1 and not net.write(room.peers[id], buf)):
		net.first[id] = true
	else:
		net.first.erase(id)


func receive(room, msg):
	if (
		not filtering(room)
		or msg.size() != 4
		or msg[1] != room.shadow.epoch
		or not msg[2] is int
		or msg[2] < 0
		or msg[2] > 65535
		or not msg[3] is Dictionary
	):
		return
	for j in msg[3]:
		if not j is int or j < 1 or j > 16 or not msg[3][j] is Vector2 or not msg[3][j].is_finite():
			return
	var changed = allowed ^ msg[2]
	allowed = msg[2]
	room.shadow.data.marks = msg[3]
	for j in room.actors:
		if changed & (1 << (j - 1)):
			room.movement.erase(j)
			room.bubbles.erase(j)
			room.actors[j].hide()
	room.shadow.next_update = 0
