extends RefCounted

# Only the display copy moves here. Interactions keep using the latest room state.
const MAX_DELAY = 145.0
const MAX_SAMPLES = 8


class Sample:
	var stamp: float
	var point: Vector2
	var angle: float

	func _init(at: float, pos: Vector2, facing: float):
		stamp = at
		point = pos
		angle = facing


class Track:
	var owner_id: int
	var received: int
	var frame: int
	var cadence: float
	var jitter = 0.0
	var moving = false
	var delay: float
	var cursor: float
	var samples: Array[Sample] = []


var nominal: float
var tracks = {}


func _init(interval_ms: float = 75.0):
	nominal = clampf(interval_ms, 45.0, 105.0)


func erase(id):
	tracks.erase(id)


func clear():
	tracks.clear()


func _snap(id, actor, point: Vector2, angle: float, now: int):
	var track = Track.new()
	track.owner_id = actor.get_instance_id()
	track.received = now
	track.frame = now
	track.cadence = nominal
	track.delay = nominal + 12.0
	track.cursor = now - track.delay
	track.samples.append(Sample.new(now, point, angle))
	tracks[id] = track
	actor.position = point
	actor.marker.rotation = angle


func present(id, actor, point: Vector2, angle: float, now: int):
	var track: Track = tracks.get(id)
	if track == null or track.owner_id != actor.get_instance_id() or now - track.frame > 200 or now < track.frame:
		_snap(id, actor, point, angle, now)
		return
	var elapsed = now - track.frame
	var prior_cursor = track.cursor
	track.frame = now
	var samples = track.samples
	var last: Sample = samples.back()
	var distance_sq = last.point.distance_squared_to(point)
	# The network can resend the same position when stamina or equipment changes.
	if distance_sq > 0.0 or absf(angle_difference(last.angle, angle)) > 0.001:
		var gap = now - track.received
		track.received = now
		# A short stall during motion need not be a teleport. Keep the stricter
		# snap threshold on first movement and after longer interruptions.
		var delayed = gap >= 210 and gap <= 420 and track.moving and distance_sq > 1.0
		track.moving = distance_sq > 1.0
		var idle = gap > 250 and not delayed
		var jump = 32.0 if idle else clampf(14.0 + 0.23 * gap, 32.0, 66.0)
		if distance_sq > jump * jump:
			_snap(id, actor, point, angle, now)
			return
		var stamp = float(now)
		if idle:
			track.cadence = nominal
			track.jitter = 0.0
		else:
			# Filter arrival jitter without mistaking a burst for a faster server.
			var error_ms = minf(absf(gap - track.cadence), nominal)
			track.jitter = lerpf(track.jitter, error_ms, 0.18)
			var measured = clampf(gap, nominal * 0.70, nominal * 1.65)
			track.cadence = lerpf(track.cadence, measured, 0.12)
			var predicted = last.stamp + track.cadence
			stamp = clampf(lerpf(predicted, stamp, 0.28), now - 18.0, now + 18.0)
		# If the buffer ran dry, restart exactly where the previous frame stopped.
		if samples.size() == 1:
			if delayed:
				# Rebuild a short interpolation window only once the buffer is dry.
				track.delay = maxf(track.delay, minf(174.0, gap * 0.55))
				last.stamp = now - track.delay - elapsed
				prior_cursor = last.stamp
			else:
				last.stamp = maxf(last.stamp, prior_cursor)
		samples.append(Sample.new(maxf(last.stamp + 1.0, stamp), point, angle))
		if samples.size() > MAX_SAMPLES:
			samples.pop_front()
	elif samples.size() == 1:
		track.cursor = now - track.delay
		return
	var desired = clampf(track.cadence + 10.0 + 1.25 * track.jitter, nominal, MAX_DELAY)
	track.delay = move_toward(track.delay, desired, elapsed * 0.13)
	var cursor = now - track.delay
	# Save a short tail of the last confirmed segment for late arrivals.
	# Never extrapolate through walls. Limit catch-up when a burst arrives.
	var finish = samples.back().stamp
	var tail = clampf((track.jitter - 11.) * 1.55, 0., 45.)
	if tail > 5. and cursor > finish - tail and cursor < finish + tail * 3.:
		cursor = finish - tail * exp(-(cursor - finish + tail) / tail)
	if prior_cursor >= samples.front().stamp:
		cursor = minf(cursor, prior_cursor + elapsed * 1.45)
	track.cursor = maxf(prior_cursor, cursor)
	cursor = track.cursor
	while samples.size() > 1 and samples[1].stamp <= cursor:
		samples.pop_front()
	var left: Sample = samples[0]
	if samples.size() == 1:
		actor.position = left.point
		actor.marker.rotation = left.angle
		return
	# Walk the received segments in order. Never predict past a turn or a stop.
	var right: Sample = samples[1]
	var weight = clampf((cursor - left.stamp) / (right.stamp - left.stamp), 0.0, 1.0)
	actor.position = left.point.lerp(right.point, weight)
	actor.marker.rotation = lerp_angle(left.angle, right.angle, weight)
