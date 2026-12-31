extends RefCounted

# A duty adds stops to the existing tour. Sight, combat, inspections and
# investigations still interrupt it through the normal patrol state machine.
const Patrol := preload("res://factory/patrol.gd")
const Terms := preload("res://factory/terms.gd")
const Rooms := preload("res://factory/rooms.gd")
const TRACE_WINDOW := 10.0
const TRACE_COOLDOWN := 20.0
const JUNCTION_SECONDS := [0,20,40]
var e: Node
var cast_origin := Vector2.INF
var previous := Vector2.INF
var trace_left := 0.0
var cooldown := 0.0
var gate_requested := false
var watcher: Patrol
var visit_gate := true
var runs := {}
var _crossings: Array[PackedVector2Array] = []

func _init(owner: Node) -> void:
	e = owner

func _nearest(at: Vector2, local: bool) -> Patrol:
	var zone: int = e.support_zone(at) if local else -1
	var best: Patrol
	var distance := INF
	for guard: Patrol in e.units:
		if guard.iron or guard.is_queued_for_deletion() or guard.health <= 0 or guard.down_left > 0 or guard.boot_left > 0: continue
		if guard.mode not in [Patrol.Mode.PATROL,Patrol.Mode.RETURN] or guard.collecting() or guard.spotted_for > 0: continue
		if e.on_assignment(guard) or e.field.pending == guard or e.support.waiting(guard): continue
		if guard == watcher or runs.has(guard): continue
		if local and e.support_zone(guard.global_position) != zone: continue
		var d := at.distance_squared_to(guard.global_position)
		if d < distance:
			best = guard
			distance = d
	return best

func investigate(at: Vector2) -> bool:
	var guard := _nearest(at,true)
	if not guard: return false
	guard.investigate(at)
	return true

func cast(result: int) -> void:
	if not Terms.rank("spell_trace") or not e._factory_shift: return
	if result == Patrol.Actor.Spell.Result.STARTED:
		cast_origin = e.actor.global_position
		return
	if result != Patrol.Actor.Spell.Result.SUCCESS or cooldown > 0 or not cast_origin.is_finite(): return
	if trace_left > 0 and previous.distance_to(cast_origin) <= Patrol.UNITS_PER_METRE and investigate(cast_origin):
		cooldown = TRACE_COOLDOWN
		trace_left = 0
		e.actor.action_reported.emit("巡卫发现了施法痕迹",&"enemy")
	else:
		trace_left = TRACE_WINDOW
		previous = cast_origin

func advance(delta: float) -> void:
	if trace_left > 0: trace_left = maxf(0, trace_left-delta)
	if cooldown > 0: cooldown = maxf(0, cooldown-delta)
	if not runs.is_empty(): _tick_junctions(delta)
	if gate_requested and not is_instance_valid(watcher):
		watcher = _nearest(e.exit_gate.global_position,false)
		if watcher:
			visit_gate = true
			watcher.finish_hunt()
			e.actor.action_reported.emit("巡卫正前往大门",&"enemy")

func _tick_junctions(delta: float) -> void:
	for guard in runs.keys():
		if not is_instance_valid(guard) or guard.is_queued_for_deletion() or guard.health <= 0:
			runs.erase(guard)
			continue
		var run: Dictionary = runs[guard]
		if run.started:
			run.left -= delta
			if run.left <= 0: runs.erase(guard)

# Pair intersecting hall patches on the generated floor. The patrol crosses
# the junction along the through lane, never holding the only exit of a room.
func _find_crossings() -> void:
	var aisles: Array[Rect2] = []
	for patch in e._floor_plan.patches:
		if patch.name == Rooms.HALL: aisles.append(patch.area)
	for lane in aisles:
		var axis := int(lane.size.y > lane.size.x)
		if lane.size[axis] < 130.0 or lane.size[1-axis] < 70.0: continue
		for branch in aisles:
			if branch.size[axis] >= branch.size[1-axis] or not branch.intersects(lane): continue
			var mid := lane.get_center()
			mid[axis] = branch.get_center()[axis]
			if not branch.has_point(mid) or mid[axis] < lane.position[axis]+61 or mid[axis] > lane.end[axis]-61: continue
			var span := Vector2.ZERO
			span[axis] = 36.0
			_crossings.append(PackedVector2Array([mid-span,mid+span]))

func junction(at: Vector2) -> void:
	var level := Terms.rank("junction")
	if not level or not e._factory_shift: return
	if _crossings.is_empty(): _find_crossings()
	var route := PackedVector2Array()
	var distance := INF
	for candidate in _crossings:
		var d := at.distance_squared_to(candidate[0].lerp(candidate[1],0.5))
		if d < distance:
			distance = d
			route = candidate
	if route.is_empty(): return
	for run in runs.values():
		if run.route == route:
			run.left = float(JUNCTION_SECONDS[level])
			return
	var guard := _nearest(route[0].lerp(route[1],0.5),false)
	if not guard: return
	var first := int(guard.global_position.distance_squared_to(route[0]) > guard.global_position.distance_squared_to(route[1]))
	runs[guard] = {"route":route,"next":first,"left":float(JUNCTION_SECONDS[level]),"started":false}
	guard.finish_hunt()
	e.actor.action_reported.emit("陷阱已通知巡卫",&"enemy")

func target(guard: Patrol, ordinary: Vector2) -> Vector2:
	if guard == watcher and visit_gate:
		return e.exit_gate.global_position - e._floor_plan.active_plan.exit_direction * 56.0
	if runs.has(guard):
		var run: Dictionary = runs[guard]
		return run.route[run.next]
	return ordinary

func visited(guard: Patrol, arrived: bool) -> bool:
	if guard == watcher:
		visit_gate = not visit_gate
		return not visit_gate
	if runs.has(guard):
		var run: Dictionary = runs[guard]
		if not arrived:
			runs.erase(guard)
		else:
			run.started = true
			run.next = 1-run.next
		return true
	return false

func snapshot(units: Array) -> Dictionary:
	var saved := {"origin":cast_origin,"previous":previous,"trace":trace_left,"cooldown":cooldown,
		"requested":gate_requested,"watcher":units.find(watcher),"gate":visit_gate,"runs":{}}
	for guard in runs:
		var id := units.find(guard)
		if id >= 0: saved.runs[id] = runs[guard].duplicate()
	return saved

static func valid(data: Variant, units: Array) -> bool:
	if not data is Dictionary or not data.get("runs") is Dictionary: return false
	for key in ["origin","previous"]:
		if not data.get(key) is Vector2 or not (data[key].is_finite() or data[key] == Vector2.INF): return false
	if not data.get("trace") is float or not (data.trace >= 0 and data.trace <= TRACE_WINDOW): return false
	if not data.get("cooldown") is float or not (data.cooldown >= 0 and data.cooldown <= TRACE_COOLDOWN): return false
	if not data.get("requested") is bool or not data.get("gate") is bool or not data.get("watcher") is int: return false
	if data.watcher < -1 or (data.watcher >= 0 and not data.requested) or data.runs.has(data.watcher): return false
	var ids: Array = data.runs.keys()
	if data.watcher >= 0: ids.append(data.watcher)
	for id in ids:
		if not id is int or id < 0 or id >= units.size() or not units[id] is Dictionary or units[id].has("iron"): return false
	for row in data.runs.values():
		if not row is Dictionary or not row.get("started") is bool or not row.get("next") is int or row.next not in [0,1]: return false
		if not row.get("left") is float or not (row.left > 0 and row.left <= JUNCTION_SECONDS[-1]): return false
		if not row.get("route") is PackedVector2Array or row.route.size() != 2: return false
		for point in row.route:
			if not point.is_finite(): return false
	return true

func restore(data: Dictionary, units: Array) -> void:
	cast_origin = data.origin
	previous = data.previous
	trace_left = data.trace
	cooldown = data.cooldown
	gate_requested = data.requested
	watcher = units[data.watcher] if data.watcher >= 0 else null
	visit_gate = data.gate
	runs.clear()
	for id in data.runs:
		runs[units[id]] = data.runs[id].duplicate()
