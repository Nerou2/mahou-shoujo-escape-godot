extends RefCounted
# Local gestures and animation only. An accepted stage follows the same
# server acknowledgement path as the other repair activities.
var deck = []
var first = -1
var second = -1
var hide_at = 0.
var tuning = 3
var waves = []
var flow = []
var lane = -1
var start = 0.
var stage = -1
var accent
var base
var sink
const NAVY = Color("233e5a")
const SKY = Color("8fbed6")
const INDIGO = Color("7799c9")
const COOL = Color("152c42")


func setup(v, site):
	accent = v.ui.style("204942", "76cfba", 12)
	base = v.ui.style("1e334e", "567193", 12)
	sink = v.ui.style("101d30", "3e5672", 12)
	var pool = [0, 0, 1, 1, 2, 2]
	var seed_ = site * 17 + v.seq[0] * 41 + v.seq[1] * 7 + v.seq[2]
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_
	while pool:
		deck.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	var order = [0, 1, 2]
	while order:
		flow.append(order.pop_at(rng.randi_range(0, order.size() - 1)))
	for i in 3:
		var n = (v.seq[i] + site + i * 3) % 7
		if n == (3 if not waves else waves.back()):
			n = (n + 2) % 7
		waves.append(n)


func tick(v):
	if v.waiting >= 0:
		return
	var step = v.completed.size()
	if step >= 3:
		return
	if stage != step:
		stage = step
		start = v.time
		first = -1
		second = -1
		lane = -1
	if second >= 0 and v.time >= hide_at:
		first = -1
		second = -1
	if v.kind == v.SORT and v.time - start >= 2.65:
		if lane == flow[step]:
			v._submit(step)
		else:
			v._miss("分流方向不对，再试一次")
		lane = -1
		start = v.time


func card(i):
	return Vector2(162 + 168 * (i % 3), 126 + 112 * floori(i / 3.))


func gate(i):
	return Vector2(136 + i * 194, 270)


func track(i):
	return Vector2(108 + i * 58, 258)


func tune(p):
	tuning = clampi(roundi((p.x - 108.) / 58.), 0, 6)


func down(v, id, p):
	var step = v.completed.size()
	if step >= 3:
		return
	if v.kind == v.PAIRS:
		if second >= 0:
			return
		for i in deck.size():
			if not Rect2(card(i) - Vector2(71, 46), Vector2(142, 92)).has_point(p):
				continue
			if i == first or deck[i] in v.completed:
				return
			if first < 0:
				first = i
			else:
				second = i
				hide_at = v.time + .58
				if deck[first] == deck[i]:
					v._submit(deck[i])
				else:
					v._miss("图形不同，记住它们的位置")
			return
	elif v.kind == v.WAVE:
		if Rect2(507, 226, 103, 62).has_point(p):
			if tuning == waves[step]:
				v._submit(step)
			else:
				v._miss("波形还未重合")
		elif Rect2(65, 218, 417, 76).has_point(p):
			v.pointer = id
			v.selected = step
			tune(p)
	else:
		for i in 3:
			if p.distance_to(gate(i)) <= 53.:
				lane = i


func draw(v):
	var step = mini(v.completed.size(), 2)
	if v.kind == v.PAIRS:
		for i in deck.size():
			var at = card(i)
			var done = deck[i] in v.completed
			var front = done or i == first or i == second
			var color = v.COLORS[deck[i]]
			v.draw_style_box(
				accent if done else (base if front else sink), Rect2(at - Vector2(71, 46), Vector2(142, 92))
			)
			if front:
				v._arc(at, 28, Color(color, .3), 2.)
				v.draw_set_transform(at, 0, Vector2.ONE * 1.6)
				v._shape(Vector2.ZERO, deck[i], color)
				v.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
				if done:
					v._tick(at + Vector2(47, -26), v.MINT)
			else:
				for j in 2:
					var rot = v.time * .25 + j * PI * .25
					v.draw_set_transform(at, rot, Vector2.ONE)
					v.draw_rect(Rect2(-13, -13, 26, 26), INDIGO, false, 1.8, true)
				v.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
				v._dot(at, 3., SKY)
	elif v.kind == v.WAVE:
		v.draw_style_box(sink, Rect2(54, 72, 552, 140))
		for i in 17:
			v._line(Vector2(74 + i * 32, 85), Vector2(74 + i * 32, 199), NAVY, 1.)
		for i in 5:
			v._line(Vector2(72, 86 + i * 28), Vector2(588, 86 + i * 28), NAVY, 1.)
		var ok = tuning == waves[step]
		for channel in 2:
			var points = PackedVector2Array()
			var f = waves[step] if channel == 0 else tuning
			for j in 161:
				var phase = j / 160. * TAU * (1.25 + f * .5) + v.time * 1.5
				points.append(Vector2(74. + j * 3.2, 142. + sin(phase) * 41.))
			v.draw_polyline(points, v.GOLD if channel == 0 else v.MINT, 7. if channel == 0 and ok else 3., true)
		v._strip(track(0), track(6), NAVY, 8.)
		for i in 7:
			v._dot(track(i), 5., SKY)
		v._dot(track(tuning), 19., v.MINT)
		v._line(track(tuning) - Vector2(0, 9), track(tuning) + Vector2(0, 9), COOL, 4.)
		v.draw_style_box(accent if ok else base, Rect2(507, 226, 103, 62))
		v._tick(Vector2(558, 257), v.MINT if ok else SKY)
	else:
		var hub = Vector2(330, 158)
		var progress = clampf((v.time - start) / 2.65, 0., 1.)
		var source = Vector2(330, 85)
		v._strip(source, hub, NAVY, 14.)
		for i in 3:
			var pt = gate(i)
			var bend = Vector2(pt.x, 202)
			var lit = lane == i
			var color = v.COLORS[i]
			v._strip(hub, bend, NAVY, 15.)
			v._strip(bend, pt, NAVY, 15.)
			if lit:
				v._strip(hub, bend, color, 4.)
				v._strip(bend, pt, color, 4.)
			v.draw_style_box(accent if lit else base, Rect2(pt - Vector2(61, 30), Vector2(122, 60)))
			v._shape(pt, i, color)
			if lit:
				v._tick(pt + Vector2(38, 0), v.MINT)
		var place = source.lerp(hub, minf(progress / .68, 1.))
		if lane >= 0 and progress > .68:
			var bend = Vector2(gate(lane).x, 202)
			place = (
				hub.lerp(bend, (progress - .68) / .18)
				if progress < .86
				else bend.lerp(gate(lane), (progress - .86) / .14)
			)
		var tint = v.COLORS[flow[step]]
		v._dot(place, 25., v.INK)
		v._arc(place, 24., tint, 3.)
		v._shape(place, flow[step], tint)
		v._strip(Vector2(68, 94), Vector2(245, 94), NAVY, 6.)
		v._strip(Vector2(68, 94), Vector2(68 + 177 * (1. - progress), 94), v.GOLD, 6.)
