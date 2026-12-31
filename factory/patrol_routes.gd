extends RefCounted

const Patrol := preload("res://factory/patrol.gd")
const DRONE := Patrol.Kind.DRONE
const BOX := Patrol.Kind.BOX

# One post per regular patrol. The first two use the scene's existing units.
const BASE := [DRONE, BOX, BOX, DRONE, BOX, DRONE, DRONE]
# The final two posts open at 90 and 100.
const EXTRA := [BOX, DRONE, BOX, DRONE, BOX]

static func posts(floor_plan: Node2D) -> Array:
	var routes := []
	var mouths := PackedVector2Array()
	for path: Array in floor_plan.active_plan.branches.values():
		var mouth: Vector2 = path.back()
		mouths.append(floor_plan.world(mouth.x,mouth.y))
	var circuits: Array = floor_plan.active_plan.circuits
	for kind in BASE + EXTRA:
		var points := PackedVector2Array()
		var circuit: Array = circuits[routes.size() % circuits.size()]
		if routes.size() >= circuits.size():
			# Compact plans may have fewer aisles. Start at the opposite end.
			circuit = circuit.slice(2) + circuit.slice(0,2)
		for point: Vector2 in circuit:
			points.append(floor_plan.world(point.x, point.y))
		# Keep the circuit through the junction, but leave room for both hulls
		# and the rounded corner before its first waypoint.
		var entries := PackedInt32Array()
		for index in points.size():
			var clear := true
			for mouth in mouths:
				if points[index].distance_squared_to(mouth) < 30.0 * 30.0:
					clear = false
					break
			if clear: entries.append(index)
		routes.append({"kind": kind, "points": points, "entries": entries})
	return routes

# Regular patrols and searches share these stops. Home circuits still place
# the units and serve as a fallback on layouts without room tours.
const Layout := preload("res://factory/random_layout.gd")
const READER_DEPTH := 55.0
const VISIT_GAP := 6.0
var hunts: Array[PackedVector2Array] = []
var hunt_seed: int

func prepare_hunts(floor_plan, doors: Dictionary, cell: Node2D, run_seed: int) -> void:
	hunt_seed = run_seed ^ 0x48554e54
	var rng := RandomNumberGenerator.new()
	rng.seed = hunt_seed
	var stops: Array[Vector2] = []
	for room in doors:
		if room in Layout.CORNERS or not floor_plan.active_plan.wall_layouts.has(room): continue
		var entrances: Array = doors[room]
		if cell in entrances: continue
		var door: Node2D = entrances[rng.randi_range(0, entrances.size()-1)]
		# Reader rooms have a deeper clear lane. Other entrances can face machinery.
		var depth := READER_DEPTH if room in Layout.PATROL_ROOMS else 35.0
		var at := door.to_global(Vector2(-3, depth * floor_plan.room_side(door)))
		if floor_plan.location_at(at) == room: stops.append(at)
	hunts.clear()
	if stops.size() < 2: return
	for first in stops:
		var nearby := stops.duplicate()
		nearby.erase(first)
		nearby.sort_custom(func(a,b): return first.distance_squared_to(a) < first.distance_squared_to(b))
		# Two different departures per room, biased toward neighbouring rooms.
		for i in mini(2, nearby.size()):
			var next: Vector2 = nearby.pop_at(rng.randi_range(0,mini(2,nearby.size()-1)))
			var route := PackedVector2Array([first,next])
			var rest := stops.duplicate()
			rest.erase(first)
			rest.erase(next)
			var count := mini(stops.size(),rng.randi_range(3,4))
			while route.size() < count:
				var last := route[-1]
				rest.sort_custom(func(a,b): return last.distance_squared_to(a) < last.distance_squared_to(b))
				route.append(rest.pop_at(rng.randi_range(0,mini(2,rest.size()-1))))
			hunts.append(route)

# Two patrols can cover the same room at different times on a full shift.
# Reserve the doorway for approach, sweep and exit when their arrivals overlap.
func _traffic(unit: Patrol, units: Array, taken: Dictionary) -> Dictionary:
	var busy := {}
	for other: Patrol in units:
		if other == unit or other.health <= 0 or other.hunt_route < 0 or other.mode != Patrol.Mode.PATROL: continue
		taken[other.hunt_route] = true
		var target: Vector2 = other.encounter.orders.target(other,hunts[other.hunt_route][other.hunt_stop])
		var gap := absf(unit.global_position.distance_to(target) / unit.speed - other.global_position.distance_to(target) / other.speed)
		busy[target] = busy.get(target,0) + (2 if gap < VISIT_GAP else 1)
	return busy

# Detours can erase a planned time gap. A nearby sweep covers this stop.
func being_searched(target: Vector2, units: Array) -> bool:
	for other: Patrol in units:
		if other.hunt_route < 0 or other.mode != Patrol.Mode.PATROL or other._look_time <= 0.0: continue
		if other.health > 0 and other.down_left <= 0.0 and other.encounter.orders.target(other,hunts[other.hunt_route][other.hunt_stop]) == target:
			return true
	return false

func next_stop(unit: Patrol, units: Array) -> int:
	var route := hunts[unit.hunt_route]
	var step := unit.hunt_stop + 1
	if step < route.size():
		var busy := _traffic(unit,units,{})
		while step < route.size() and busy.get(route[step],0) >= 2: step += 1
	return step

func pick_hunt(unit: Patrol, units: Array) -> int:
	# Do not consume combat, inspection or loot rolls when a patrol finishes.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([hunt_seed,unit.get_index(),unit.hunt_lap])
	var taken := {}
	var busy := _traffic(unit,units,taken)
	var previous := Vector2.INF if unit.hunt_route < 0 else hunts[unit.hunt_route][unit.hunt_stop]
	# A report redirects the responding sector, without revealing the player's live position.
	var origin: Vector2 = unit.encounter.search_origin if unit.encounter._hunt_active else Vector2.INF
	if origin.is_finite() and not unit.encounter.can_support(unit, unit.encounter.support_zone(origin)):
		origin = Vector2.INF
	var best := -1
	var best_rank := INF
	var score := INF
	for i in hunts.size():
		if i == unit.hunt_route and hunts.size() > 1: continue
		var first := hunts[i][0]
		# A two-room layout may only have the reverse route left.
		var rank := 2 * int(busy.get(first,0)) + int(taken.has(i))
		if first == previous: rank += 4 * units.size()
		var cost := unit.global_position.distance_to(first) * rng.randf_range(0.65,1.35)
		if origin.is_finite(): cost += 2.0 * first.distance_to(origin)
		if rank < best_rank or (rank == best_rank and cost < score):
			best = i
			best_rank = rank
			score = cost
	return best
