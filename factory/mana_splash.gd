extends Control

const Options := preload("res://factory/display_options.gd")
const Full := preload("res://factory/mana_splash.gdshader")
const Lite := preload("res://factory/mana_splash_lite.gdshader")

const GUARD_LIMIT := 16
enum Shape { DROP, JET, RUN, FILM, GROOVE, JET_RIM, FILM_RIM, RING }

var _rng := RandomNumberGenerator.new()
var _film := ShaderMaterial.new()
var _kick := ColorRect.new()
var _refresh := BackBufferCopy.new()
var _guards := PackedVector4Array()
var _guard_count := 0
var _indices := PackedInt32Array()
var _points := PackedVector2Array()
var _uvs := PackedVector2Array()
var _colors := PackedColorArray()

const RUN_LIMIT := 16
const BEAD_LIMIT := 32
const FINAL_DISTANCE := 0.55
const MARK_LIMIT := 120

class Jet:
	var origin: Vector2
	var tip: Vector2
	var speed: float
	var angle: float
	var width: float
	var seed: float
	var stamped := false
	var torn := false

# A wet path stays in window coordinates even after the moving head disappears.
class Mark:
	var kind: int
	var head: Vector2
	var tail: Vector2
	var radius: float
	var seed: float
	var hold: float
	var users := 0
	var dry := 0.0

class Pulse:
	var age := 0.0
	var split := 0.0
	var level: float
	var reach: float
	var hold: float
	var power: float
	var flight: float
	var jets: Array[Jet] = []
	var spray: Array[Vector4] = []

# Positions and travel are in window units. Only the initial flight uses wall time.
class Trace:
	var origin: Vector2
	var pos: Vector2
	var radius: float
	var seed: float
	var hold: float
	var power: float
	var flight: float
	var age := 0.0
	var travel := 0.0
	var life: float
	var feed := 0.0
	var attached := true
	var stretch := 0.0
	var final_drop := false
	var track: Mark

var _impacts: Array[Pulse] = []
var _runs: Array[Trace] = []
var _beads: Array[Trace] = []
var _marks: Array[Mark] = []
var _last_x := -1.0
var _mode := -1
var _pressure := 0.0
var _rate := 0.0
var _echoes := 0
var _gap := 0.0
var _strength := 1.0
var _hold := 0.0
var _flow := Vector2.ONE
var _from := Vector2.ONE
var _target := Vector2.ONE
var _blend := 1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material = _film
	_rng.randomize()
	_guards.resize(GUARD_LIMIT)
	# This pass sits below the HUD. No camera or input transform is changed.
	_kick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kick.z_index = -1
	_kick.material = ShaderMaterial.new()
	_kick.material.shader = Full
	_kick.material.set_shader_parameter("impact_pass", true)
	_kick.hide()
	add_child(_kick)
	_refresh.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_refresh.show_behind_parent = true
	_refresh.hide()
	add_child(_refresh)
	hide()

func set_flow(target: Vector2) -> void:
	if target == _target: return
	_from = _flow
	_target = target
	_blend = 0.0

func charge(fraction: float) -> void:
	# Integrate positive increments, not the number of physics frames.
	var amount := clampf(fraction, 0.0, 1.0)
	_rate = minf(1.0, _rate + 0.35 * amount)
	_pressure = minf(5.0, _pressure + 0.25 * amount)

func burst(strength: float, tension: float) -> void:
	_strength = strength
	_hold = clampf(tension, 0.0, 1.0)
	var level := 1.0 - exp(-0.8 * maxf(0.0, _pressure + _rate - 0.48))
	_pressure = minf(5.0, _pressure + 1.34)
	_echoes = int(level > 0.25) + int(level > 0.55) + int(level > 0.78)
	_pulse(level)

func _pulse(level: float) -> void:
	var wave := Pulse.new()
	wave.level = level
	wave.hold = _hold
	wave.power = minf(1.0, 0.65 + _strength * 0.35)
	wave.flight = lerpf(0.15, 0.24, _hold)
	wave.reach = minf(0.5, lerpf(0.225, 0.5, level) * minf(_strength, 1.04))
	_gap = lerpf(1.22, 0.38, level)
	for i in 1 + int(level > 0.28) + int(level > 0.60):
		var jet := Jet.new()
		jet.origin = Vector2(_entry(wave.jets), 1.022)
		jet.angle = _rng.randf_range(-12.0, 12.0)
		jet.speed = _rng.randf_range(0.85, 1.15)
		jet.width = _rng.randf_range(0.85, 1.15) * (1.0 if i == 0 else 0.68)
		jet.seed = _rng.randf()
		var rise := wave.reach * (1.0 if i == 0 else _rng.randf_range(0.55, 0.75))
		var slope := tan(deg_to_rad(jet.angle)) * size.y / maxf(1.0, size.x)
		jet.tip = Vector2(jet.origin.x + slope * (rise + 0.022), 1.0 - rise)
		wave.jets.append(jet)
	_last_x = wave.jets[0].origin.x
	for i in roundi(lerpf(22.0, 14.0, _hold)):
		var jet := wave.jets[i % wave.jets.size()]
		var scatter := pow(_rng.randf(), 1.65)
		var radius := lerpf(0.014, 0.004, scatter) * (1.0 + 0.4 * _hold)
		var velocity := _launch(jet, wave, 0.9 + scatter * 1.1)
		wave.spray.append(Vector4(velocity.x, velocity.y, radius, _rng.randf()))
	if not _impacts.is_empty() and _impacts.back().split == 0.0:
		_impacts.back().split = 0.001
	_impacts.append(wave)
	var branches := 4 - roundi(2.0 * _hold)
	for i in branches:
		var jet := wave.jets[i % wave.jets.size()]
		var lane := (float(i) + _rng.randf_range(0.18, 0.82)) / branches
		var dest := jet.origin.lerp(jet.tip, _rng.randf_range(0.58, 0.96))
		dest.x += lerpf(-0.13, 0.13, lane)
		var incoming := _trace(wave, jet, dest, false)
		if _runs.size() < RUN_LIMIT:
			_runs.append(incoming)
		elif _on_glass(dest):
			_feed_run(incoming, _runs.size())
	for i in 4 + roundi(4.0 * _hold):
		if _beads.size() >= BEAD_LIMIT: break
		var jet := wave.jets[i % wave.jets.size()]
		var tr := _trace(wave, jet, jet.origin, true)
		tr.pos = _project(jet.origin, _launch(jet, wave, 1.0), tr.flight)
		_beads.append(tr)
	_sync_mode()

func _entry(jets: Array[Jet]) -> float:
	for attempt in 20:
		var x := _rng.randf_range(0.08, 0.92)
		if _rng.randf() < 0.45:
			x = _rng.randf_range(0.08, 0.25)
			if _rng.randf() < 0.5: x = 1.0 - x
		x += _rng.randf_range(-0.045, 0.045)
		if x < 0.08 or x > 0.92: continue
		if jets.is_empty() and absf(x - _last_x) < 0.12: continue
		var clear := true
		for other in jets:
			if absf(x - other.origin.x) < 0.12: clear = false
		if clear: return x
	# A deterministic fallback also keeps the distance rule under unlucky draws.
	for x in [0.08, 0.29, 0.50, 0.71, 0.92]:
		if jets.is_empty() and absf(x - _last_x) < 0.12: continue
		var clear := true
		for other in jets:
			if absf(x - other.origin.x) < 0.12: clear = false
		if clear: return x
	return 0.5

func _launch(jet: Jet, wave: Pulse, scatter: float) -> Vector2:
	var speed := _rng.randf_range(1.42, 3.38) * jet.speed * (0.95 + wave.level * 0.36)
	speed *= minf(1.05, _strength) * lerpf(1.0, 0.89, wave.hold)
	var angle := deg_to_rad(jet.angle + _rng.randf_range(-36.0, 36.0) * scatter)
	return Vector2(sin(angle) * size.y / maxf(1.0, size.x), -cos(angle)) * speed

func _project(origin: Vector2, velocity: Vector2, seconds: float) -> Vector2:
	return origin + velocity * seconds + Vector2.DOWN * 1.65 * seconds * seconds

func _on_glass(point: Vector2) -> bool:
	return Rect2(0.0, 0.0, 1.0, 1.0).has_point(point)

func _trace(wave: Pulse, jet: Jet, dest: Vector2, bead: bool) -> Trace:
	var tr := Trace.new()
	tr.origin = jet.origin
	tr.pos = dest
	tr.seed = _rng.randf()
	tr.hold = wave.hold
	tr.power = wave.power
	tr.radius = lerpf(0.013, 0.023, tr.hold) * _rng.randf_range(0.81, 1.18)
	tr.flight = wave.flight * (0.94 + tr.seed * 0.24) / jet.speed
	tr.life = 6.4 + 1.1 * tr.seed + 2.4 * tr.hold
	if bead:
		tr.radius *= 0.62
		tr.flight += 0.13 + 0.07 * tr.seed
		tr.life = 0.14 + 0.29 * tr.seed
	tr.age = -tr.flight - 0.036 - 0.05 * tr.seed
	return tr

func _sync_mode() -> void:
	var value := Options.imbalance_fx
	if value != _mode:
		_mode = value
		_film.shader = Full if _mode == 2 else Lite
	visible = _mode != 0 and _active()

func _active() -> bool:
	return not (_impacts.is_empty() and _runs.is_empty() and _beads.is_empty() and _marks.is_empty())

func begin_guards(stage: Rect2) -> void:
	_guard_count = 0
	_kick.position = stage.position
	_kick.size = stage.size

func protect(rect: Rect2) -> void:
	if _guard_count >= GUARD_LIMIT or not rect.has_area(): return
	if not Rect2(Vector2.ZERO, size).intersects(rect): return
	_guards[_guard_count] = Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y)
	_guard_count += 1

func advance(dt: float, locked: bool) -> void:
	# Long frames must cover several slip phases, not just the final instant.
	while dt > 0.05 and _active():
		_step(0.05, locked)
		dt -= 0.05
	_step(dt, locked)

func _step(dt: float, locked: bool) -> void:
	_pressure *= exp(-dt / 16.0)
	_rate *= exp(-dt / 3.0)
	_blend = minf(1.0, _blend + dt / 0.4)
	_flow = _from.lerp(_target, smoothstep(0.0, 1.0, _blend))
	if not locked: _echoes = 0
	if not _active(): return
	_dry_marks(dt)
	var kick := 0.0
	for i in range(_impacts.size()-1, -1, -1):
		var wave := _impacts[i]
		wave.age += dt
		if not locked or wave.split > 0.0:
			wave.split = minf(1.0, wave.split + dt * _flow.x / lerpf(0.30, 0.60, wave.hold))
		_stamp_impact(wave)
		if wave.split >= 1.0 and wave.age >= 0.60:
			_impacts.remove_at(i)
		elif wave.age < 0.14:
			var u := wave.age / 0.14
			kick += sin(u * TAU) * (1.0 - smoothstep(0.16, 1.0, u)) * wave.power
	_advance_traces(_runs, dt, false, locked)
	_advance_traces(_beads, dt, true, locked)
	if _echoes > 0:
		_gap -= dt
		if _gap <= 0.0:
			_echoes -= 1
			_pulse(_impacts.back().level * 0.96)
	_sync_mode()
	_kick.visible = _mode == 2 and absf(kick) > 0.001
	# Haze samples the room before the portrait. Refract the completed cutin instead.
	_refresh.visible = _kick.visible or (_mode == 2 and locked and Options.scene_quality == Options.Quality.HIGH)
	if _kick.visible:
		_kick.material.set_shader_parameter("kick", Vector2(0.0, 3.25 * clampf(kick, -1.0, 1.0)))
	if visible: queue_redraw()

func _advance_traces(pool: Array[Trace], dt: float, bead: bool, locked: bool) -> void:
	for i in range(pool.size()-1, -1, -1):
		var tr := pool[i]
		var step := dt
		if tr.age < 0.0:
			tr.age += dt
			if tr.age < 0.0: continue
			step = tr.age
			tr.age = 0.0
			if not _on_glass(tr.pos):
				pool.remove_at(i)
				continue
			if not bead and _feed_run(tr, i):
				pool.remove_at(i)
				continue
			# Only a settled high droplet can leave a long final track.
			if bead and tr.pos.y < 0.42 and tr.seed > 0.24:
				tr.final_drop = true
				tr.life = FINAL_DISTANCE + 0.026 + 0.024 * tr.seed
			_wet_path(tr)
		tr.age += step / _flow.y
		var motion := step * _flow.x
		if bead:
			var slip := smoothstep(-0.92, 0.15, sin(tr.age * 4.1 + tr.seed * TAU))
			var speed := lerpf(0.085, 0.051, tr.hold) * (0.76 + 0.40 * tr.seed)
			var fall := motion * speed * (0.06 + 0.94 * slip)
			tr.pos.y += fall
			tr.travel += fall
			_stretch(tr, slip * _flow.x, step)
		else:
			# Keep the last few seconds independent of the film's release time.
			if not locked: tr.attached = false
			if tr.attached: tr.age = minf(tr.age, tr.life - 3.2 - 1.6 * tr.hold)
			var speed := lerpf(0.039, 0.021, tr.hold) * (1.0 + 4.0 * exp(-tr.age * 4.0))
			var room := maxf(0.0, 0.971 - tr.pos.y)
			var fall := room * (1.0 - exp(-speed * motion / maxf(room, 0.001)))
			tr.pos.y += fall
			tr.travel += fall
			tr.feed *= exp(-motion * 0.45)
			_stretch(tr, clampf(fall / maxf(0.00001, step * speed), 0.0, 1.0), step)
		_extend_path(tr)
		if tr.pos.y > 1.0 + tr.radius * 4.0 or (tr.travel >= tr.life if bead else tr.age >= tr.life):
			_release_path(tr)
			pool.remove_at(i)
	if bead and pool.size() > 1: _merge_beads()

func _stretch(tr: Trace, speed: float, dt: float) -> void:
	var response := 0.16 if speed > tr.stretch else 0.8 + 0.7 * tr.seed
	tr.stretch = lerpf(tr.stretch, speed, 1.0 - exp(-3.0 * dt / response))

func _feed_run(incoming: Trace, index: int) -> bool:
	for i in index:
		var tr := _runs[i]
		if tr.age < 0.0: continue
		var dx := absf(incoming.pos.x - tr.pos.x) * size.x
		if dx > (incoming.radius + tr.radius) * minf(size.x, size.y): continue
		if absf(incoming.pos.y - tr.pos.y) > 0.10 + tr.travel: continue
		tr.feed = minf(0.13, tr.feed + 0.065)
		tr.radius = minf(0.035, sqrt(tr.radius * tr.radius + incoming.radius * incoming.radius))
		tr.life = maxf(tr.life + 1.2, tr.age + 4.5)
		return true
	return false

func _merge_beads() -> void:
	var unit := minf(size.x, size.y)
	for i in range(_beads.size()-1, 0, -1):
		var a := _beads[i]
		if a.age < 0.0: continue
		for j in i:
			var b := _beads[j]
			if b.age < 0.0: continue
			var gap := (a.pos - b.pos) * size
			var radius := (a.radius + b.radius) * unit
			var extension := a.radius * a.stretch if gap.y > 0.0 else b.radius * b.stretch
			if absf(gap.x) > radius or absf(gap.y) > 1.55 * radius + extension * unit: continue
			b.radius = minf(0.024, sqrt(a.radius*a.radius + b.radius*b.radius))
			b.pos.y = maxf(a.pos.y, b.pos.y)
			b.stretch = maxf(a.stretch, b.stretch)
			b.final_drop = a.final_drop or b.final_drop
			b.travel = minf(a.travel, b.travel)
			b.life = maxf(a.life, b.life)
			if a.track != null and b.track != null: _join_paths(b.track, a.track)
			_release_path(a)
			_extend_path(b)
			_beads.remove_at(i)
			break

func _mark(kind: int, head: Vector2, tail: Vector2, radius: float, seed: float, hold: float) -> Mark:
	if _marks.size() >= MARK_LIMIT:
		for i in _marks.size():
			if _marks[i].users == 0:
				_marks.remove_at(i)
				break
	var mark := Mark.new()
	mark.kind = kind
	mark.head = head
	mark.tail = tail
	mark.radius = radius
	mark.seed = seed
	mark.hold = hold
	_marks.append(mark)
	return mark

func _dry_marks(dt: float) -> void:
	var posture := minf(2.0, 1.0 + 0.55 * (_flow.y - 1.0))
	for i in range(_marks.size()-1, -1, -1):
		var mark := _marks[i]
		if mark.users > 0: continue
		mark.dry += dt / ((2.0 + mark.seed + mark.hold) * posture)
		if mark.dry >= 1.0: _marks.remove_at(i)

func _stamp_impact(wave: Pulse) -> void:
	for i in wave.jets.size():
		var jet := wave.jets[i]
		var width := (0.033 + 0.012 * wave.hold) * jet.width
		if not jet.stamped and wave.age >= i * 0.033 + wave.flight / jet.speed:
			jet.stamped = true
			_mark(Shape.JET_RIM, jet.tip, jet.origin, width, jet.seed, wave.hold)
		if not jet.torn and wave.split >= 0.53:
			jet.torn = true
			var base := jet.origin.lerp(jet.tip, 0.22)
			var radius := _film_width(wave, jet) * (1.0 - 0.24 * 0.53)
			_mark(Shape.FILM_RIM, base, jet.origin, radius, jet.seed, wave.hold)
			# A small retracting rim belongs to the pocket in this film.
			var center := jet.origin.lerp(base, 0.82)
			_mark(Shape.RING, center, center, radius * 0.41, jet.seed, wave.hold)

func _film_width(wave: Pulse, jet: Jet) -> float:
	return (0.087 + 0.035 * wave.hold + 0.0225 * (_flow.y - 1.0)) * jet.width

func _wet_path(tr: Trace) -> void:
	var width := tr.radius * (0.35 + 0.20 * tr.seed)
	for mark in _marks:
		if mark.kind != Shape.GROOVE: continue
		if tr.pos.y < mark.tail.y - 0.015 or tr.pos.y > mark.head.y + 0.015: continue
		if absf(tr.pos.x - mark.head.x) * size.x > (mark.radius + width) * minf(size.x, size.y): continue
		tr.track = mark
		tr.pos.x = mark.head.x
		mark.tail.y = minf(mark.tail.y, tr.pos.y)
		mark.radius = minf(0.016, maxf(width, mark.radius) + 0.18 * minf(width, mark.radius))
		mark.dry = 0.0
		break
	if tr.track == null:
		tr.track = _mark(Shape.GROOVE, tr.pos, tr.pos, width, tr.seed, tr.hold)
	tr.track.users += 1

func _release_path(tr: Trace) -> void:
	if tr.track == null: return
	tr.track.users -= 1
	tr.track = null

func _extend_path(tr: Trace) -> void:
	if tr.track == null: return
	var path := tr.track
	var old := path.head.y
	path.head.y = maxf(old, minf(1.0, tr.pos.y))
	# A vertical path can meet the start of an older path only once.
	for other in _marks:
		if other.kind != Shape.GROOVE or other == path: continue
		if other.tail.y <= old or other.tail.y > path.head.y: continue
		if absf(path.head.x - other.head.x) * size.x > (path.radius + other.radius) * minf(size.x, size.y): continue
		_join_paths(path, other)
		break

func _join_paths(path: Mark, other: Mark) -> void:
	if path == other: return
	path.tail.y = minf(path.tail.y, other.tail.y)
	path.head.y = maxf(path.head.y, other.head.y)
	path.radius = minf(0.016, sqrt(path.radius*path.radius + other.radius*other.radius))
	path.users += other.users
	for pool in [_beads, _runs]:
		for tr in pool:
			if tr.track == other:
				tr.track = path
				tr.pos.x = path.head.x
	_marks.erase(other)

# The outer band of the quad is transparent even at grazing angles and low resolution.
func _shape(kind: int, head: Vector2, tail: Vector2, radius: float, alpha: float, phase: float,
		split := 0.0, viscosity := 0.0) -> void:
	if radius < 0.45 or alpha < 0.006: return
	var axis := (head - tail).normalized()
	if axis == Vector2.ZERO: axis = Vector2.DOWN
	var dx := Vector2(-axis.y, axis.x) * radius * 1.35 * 1.32
	var pad := axis * (radius * 1.32 + head.distance_to(tail) * 0.16)
	var a := tail - pad
	var b := head + pad
	var uv := Vector2(kind * 2.0, floorf(phase * 20.0) * 2.0) + Vector2.ONE
	var start := _points.size()
	_points.append_array(PackedVector2Array([a-dx, a+dx, b+dx, b-dx]))
	_uvs.append_array(PackedVector2Array([uv-Vector2(0.66,0.66), uv+Vector2(0.66,-0.66),
		uv+Vector2(0.66,0.66), uv+Vector2(-0.66,0.66)]))
	var color := Color(clampf(split, 0.0, 1.0), viscosity, 1.0, alpha)
	for i in 4: _colors.append(color)
	_indices.append_array(PackedInt32Array([start, start+1, start+2, start, start+2, start+3]))

# All layers share a material. Submit once in painter's order, including overlaps.
func _flush() -> void:
	if _points.is_empty(): return
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, _colors, _uvs)
	_indices.clear()
	_points.clear()
	_colors.clear()
	_uvs.clear()

func _path(source: Vector2, dest: Vector2, t: float) -> Vector2:
	var u := clampf(t, 0.0, 1.0)
	return source.lerp(dest, 1.0 - (1.0-u)*(1.0-u))

func _draw() -> void:
	if size.x < 1 or size.y < 1: return
	var unit := minf(size.x, size.y)
	var power := 0.74 if _mode == 1 else 1.0
	_film.set_shader_parameter("guards", _guards)
	_film.set_shader_parameter("guard_count", _guard_count)
	_film.set_shader_parameter("field_size", size)
	if _kick.visible:
		_kick.material.set_shader_parameter("guards", _guards)
		_kick.material.set_shader_parameter("guard_count", _guard_count)
		_kick.material.set_shader_parameter("kick_origin", _kick.position)
	for mark in _marks:
		_draw_mark(mark, unit, power)
	for wave in _impacts:
		_draw_impact(wave, unit, power * wave.power)
	for tr in _runs:
		_draw_trace(tr, unit, power * tr.power, false)
	for tr in _beads:
		_draw_trace(tr, unit, power * tr.power, true)
	_flush()

# Reuse each drop's seed so its limit stays stable without changing the spray sequence.
func _trail_limit_px(seed: float) -> float:
	var u := fposmod(seed * 31.0, 1.0)
	return size.y * lerpf(0.04, 0.15, u * u)

func _draw_mark(mark: Mark, unit: float, power: float) -> void:
	var head := mark.head * size
	var tail := mark.tail * size
	var dry := mark.dry
	var r := mark.radius * unit
	var alpha := power * (1.0 - smoothstep(0.05, 1.0, dry))
	if mark.kind == Shape.GROOVE:
		if head.y - tail.y < 1.0: return
		tail.y = maxf(tail.y, head.y - _trail_limit_px(mark.seed))
		tail = tail.lerp(head, dry * dry)
		_shape(Shape.GROOVE, head, tail, r * (1.0 - 0.55 * dry), alpha * 0.23, mark.seed, dry, mark.hold)
		return
	if mark.kind == Shape.JET_RIM:
		head.y += r
	if mark.kind == Shape.RING:
		r *= 1.0 - 0.45 * smoothstep(0.0, 0.32, dry)
	_shape(mark.kind, head, tail, r, alpha * 0.17, mark.seed, dry, mark.hold)
	if mark.kind == Shape.FILM_RIM: return
	for i in 3:
		var phase := fposmod(mark.seed + i * 0.382, 1.0)
		var dot_pos := tail.lerp(head, 0.26 + 0.69 * phase)
		if mark.kind == Shape.RING:
			dot_pos += Vector2.from_angle(phase * TAU) * 0.77 * r
		var dot_r := unit * (0.0025 + 0.0036 * phase) * (1.0 - dry)
		_shape(Shape.DROP, dot_pos, dot_pos - Vector2.DOWN * dot_r, dot_r, alpha * 0.44, phase)

func _draw_impact(wave: Pulse, unit: float, power: float) -> void:
	for i in wave.jets.size():
		var jet := wave.jets[i]
		var age := wave.age - i * 0.033
		if age <= 0.0: continue
		var source := jet.origin * size
		var lead := jet.tip * size
		var fan := smoothstep(0.025, 0.18, age)
		var settle := smoothstep(0.18, 0.58, age)
		var base := source.lerp(lead, fan * lerpf(0.52, 0.22, settle))
		var wet := unit * _film_width(wave, jet) * fan * (1.0 - 0.24 * wave.split)
		_shape(Shape.FILM, base, source, wet, (0.92 - 0.38 * settle) * power, jet.seed, wave.split, wave.hold)
		var flight := wave.flight / jet.speed
		if age >= flight + 0.115: continue
		var width := unit * (0.033 + 0.012 * wave.hold) * jet.width
		var dest := lead + Vector2.DOWN * width
		var tip := _path(source, dest, age / flight)
		var tail := _path(source, dest, (age - 0.115) / flight)
		var release := smoothstep(flight, flight + 0.115, age)
		_shape(Shape.JET, tip, tail, width * (1.0 - release), power, jet.seed, 0.0, wave.hold)
	if wave.age > 0.60: return
	var count := wave.spray.size() if _mode == 2 else ceili(wave.spray.size() * 0.55)
	for i in count:
		var p := wave.spray[i]
		var age := wave.age - 0.036 - 0.052 * p.w
		if age <= 0.0 or age >= 0.51: continue
		var origin := wave.jets[i % wave.jets.size()].origin
		var velocity := Vector2(p.x, p.y)
		var drop := _project(origin, velocity, age) * size
		var tail := _project(origin, velocity, maxf(0.0, age - 0.021)) * size
		var r := unit * p.z * (1.0 - smoothstep(0.25 + 0.1 * p.w, 0.51, age))
		_shape(Shape.DROP, drop, tail, r, power, p.w, 0.0, wave.hold)

func _draw_trace(tr: Trace, unit: float, power: float, bead: bool) -> void:
	var head := tr.pos * size
	var r := tr.radius * unit
	if tr.age < 0.0:
		var t := 1.0 + tr.age / tr.flight
		if t <= 0.0: return
		if bead:
			var velocity := (tr.pos - tr.origin) / tr.flight - Vector2.DOWN * 1.65 * tr.flight
			var tip := _project(tr.origin, velocity, t * tr.flight) * size
			var tail := _project(tr.origin, velocity, maxf(0.0, t * tr.flight - 0.024)) * size
			_shape(Shape.DROP, tip, tail, r, power, tr.seed, 0.0, tr.hold)
		else:
			var tip := _path(tr.origin * size, head, t)
			var tail := _path(tr.origin * size, head, t - 0.18)
			_shape(Shape.JET, tip, tail, r, power, tr.seed, 0.0, tr.hold)
		return
	if bead:
		var distance := tr.travel / tr.life
		var bead_length := r * (0.16 + tr.stretch * (1.15 + 1.65 * tr.seed))
		var tail := minf(bead_length, _trail_limit_px(tr.seed)) * (1.0 - smoothstep(0.68, 1.0, distance))
		var shrink := FINAL_DISTANCE if tr.final_drop else 0.83 * tr.life
		r *= 1.0 - smoothstep(shrink, tr.life, tr.travel)
		_shape(Shape.DROP, head, head - Vector2.DOWN * tail, r, power, tr.seed, distance, tr.hold)
		return
	var spread := (_flow.y - 1.0) * 0.5
	var progress := tr.age / tr.life
	var retract := smoothstep(0.68, 0.96, progress)
	var length := minf(0.085 + 0.07 * tr.seed + 0.10 * spread, tr.travel + 0.025) + tr.feed
	var extent := minf(size.y * length, _trail_limit_px(tr.seed))
	var tail := head - Vector2.DOWN * extent * (0.12 + 0.88 * tr.stretch) * (1.0 - retract)
	r *= (1.0 + 0.28 * spread) * (1.0 - 0.44 * retract) * (1.0 - smoothstep(0.91, 1.0, progress))
	_shape(Shape.RUN, head, tail, r, power, tr.seed, retract, tr.hold)
