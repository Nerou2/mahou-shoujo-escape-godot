extends RefCounted

# Share the native map's *recorded* pixels, after doors, walls and the
# player's vision limits have already been applied. Never synthesize a view
# around a network position, change Sight.exposed, or enable reveal_all.
const Landmarks = preload("res://factory/map_landmarks.gd")
const PERIOD = 250
const LIMIT = 2048
var room
var stage
var run
var scope
var memory
var size
var pixel_to_world
var fixtures = []
var indices = {}
var ready = {}
var previous: Array[PackedInt32Array] = []
var known = {}
var pending = Batch.new()
var refresh = false
var next_sample = 0


class Batch:
	# One int64 encodes a run of equal [lo,hi) spans on consecutive rows.
	# Bound each packet by expanded work as well as by its wire size.
	var chunks = []
	var spans = PackedInt64Array()
	var last = {}
	var count = 0

	func add(y, lo, hi):
		if count >= LIMIT:
			chunks.append(spans)
			spans = PackedInt64Array()
			last.clear()
			count = 0
		count += 1
		var key = (lo << 16) | hi
		var at = last.get(key, -1)
		if at >= 0 and ((spans[at] >> 32) & 65535) == y:
			spans[at] += 1 << 32
		else:
			last[key] = spans.size()
			spans.append((y << 48) | ((y + 1) << 32) | key)

	# Native rows are sorted disjoint pairs. A new span may bridge several
	# previously explored islands. Only transmit the gaps between those.
	func row(y, current, old):
		var j = 0
		for i in range(0, current.size(), 2):
			var lo = current[i]
			var hi = current[i + 1]
			while j < old.size() and old[j] < hi:
				if old[j] > lo:
					add(y, lo, old[j])
				lo = maxi(lo, old[j + 1])
				j += 2
			if lo < hi:
				add(y, lo, hi)


func setup(expedition):
	room = expedition.room
	stage = expedition.stage
	run = stage.coop_seed
	scope = stage.get_node("RoomSight")
	memory = scope.memory
	size = memory.image.get_size()
	pixel_to_world = memory._world_to_pixel.affine_inverse()
	previous.resize(size.y)
	# Use the same stable fixture order as the native survey save format.
	# Never send local node names, hidden contents, traps or live patrols.
	fixtures = stage.get_tree().get_nodes_in_group("survey_fixtures")
	for i in fixtures.size():
		indices[fixtures[i]] = i


func _capture(y):
	var current = memory._rows[y]
	if previous[y] == current:
		return
	pending.row(y, current, previous[y])
	previous[y] = current.duplicate()


func _send(peers, full = false):
	if peers.is_empty():
		return
	var data = Batch.new() if full else pending
	if full:
		for y in size.y:
			data.row(y, memory._rows[y], [])
	elif previous != memory._rows:
		for y in size.y:
			_capture(y)
	var sites = PackedInt32Array()
	for site in stage.landmarks.sites:
		if not indices.has(site):
			continue
		var i = indices[site]
		if full or not known.has(i):
			sites.append(i)
		if not full:
			known[i] = true
	if data.spans.is_empty() and sites.is_empty():
		return
	data.chunks.append(data.spans)
	for chunk in data.chunks:
		var msg = ["map24", run, chunk, sites]
		for id in peers:
			room.send(id, msg)
		sites = PackedInt32Array()
	if not full:
		pending = Batch.new()


func joined(id):
	if not room.host or ready.has(id):
		return
	if ready.is_empty():
		pending = Batch.new()
		previous = memory._rows.duplicate(true)
		for site in stage.landmarks.sites:
			if indices.has(site):
				known[indices[site]] = true
	else:
		_send(ready)
	_send([id], true)
	ready[id] = true


func left(id):
	ready.erase(id)


func tick(now):
	if now < next_sample:
		return
	next_sample = now + PERIOD
	if refresh:
		refresh = false
		memory.upload()
		scope.refresh_known_walls()
		stage.perception._world_dirty = true
		stage.minimap._marks.queue_redraw()
		if stage.overview.visible:
			if stage.overview._zoom == 0:
				stage.overview._frame()
			stage.overview._marks.queue_redraw()
	_send(ready if room.host else [1])


func _valid(spans, sites):
	if not spans is PackedInt64Array or spans.size() > LIMIT:
		return false
	if not sites is PackedInt32Array or sites.size() > fixtures.size():
		return false
	var work = 0
	for span in spans:
		var y = span >> 48
		var end = (span >> 32) & 65535
		var lo = (span >> 16) & 65535
		var hi = span & 65535
		work += end - y
		if y < 0 or end <= y or end > size.y or hi <= lo or hi > size.x or work > LIMIT:
			return false
	for i in sites:
		if i < 0 or i >= fixtures.size():
			return false
	return true


func receive(id, msg) -> bool:
	if msg[0] != "map24":
		return false
	if msg.size() != 4 or not msg[1] is int or msg[1] != run:
		return true
	if (room.host and not ready.has(id)) or (not room.host and id != 1):
		return true
	if not _valid(msg[2], msg[3]):
		return true
	# In a two-person party the sender is the only other participant.
	# There is no need for the host to send their own work back to them.
	var relay = room.host and ready.size() > 1
	for span in msg[2]:
		var first = span >> 48
		var end = (span >> 32) & 65535
		var lo = (span >> 16) & 65535
		var hi = span & 65535
		if memory._covered(lo, hi, first, end):
			continue
		for y in range(first, end):
			# Save any unsent local discoveries on this row before folding in the
			# server's data. A receiving client never echoes the team's pixels.
			if not relay:
				_capture(y)
			memory._add(y, lo, hi)
			if not relay:
				previous[y] = memory._rows[y].duplicate()
		var area = pixel_to_world * Rect2(lo, first, hi - lo, end - first)
		memory.explored_bounds = memory.explored_bounds.merge(area) if memory.explored_bounds.has_area() else area
		refresh = true
	for i in msg[3]:
		var site = fixtures[i]
		if not is_instance_valid(site) or Landmarks.kind(site) == Landmarks.Kind.NONE:
			continue
		if not relay:
			known[i] = true
		if stage.landmarks.sites.has(site):
			continue
		stage.perception.observe(site)
		refresh = true
	return true
