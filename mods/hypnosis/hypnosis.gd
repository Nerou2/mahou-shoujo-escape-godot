extends RefCounted

const Config := preload("res://mods/hypnosis/config.gd")
enum Result { RESISTED, GAIN, EFFECT, PLEASURE }

signal tier_changed
signal succeeded

var value := 0:
	set(amount):
		var previous := tier()
		value = clampi(amount, 0, Config.LIMIT)
		for id in Config.EFFECTS:
			if value < Config.EFFECTS[id].level: remove_effect(id)
		if tier() != previous: tier_changed.emit()

var _effects: Array[StringName] = []
var _rng := RandomNumberGenerator.new()
var pending_pleasure := 0.0
var elapsed := 0.0
var visor: RefCounted
var cooldowns: Dictionary[StringName, float] = {}
var still_left := 0.0
var _goal := Vector2.INF
var _plate := Vector2i.ZERO
var _line
var _remaining := 0.0

func tier() -> int:
	if value >= Config.FACE_LEVELS[2]: return 3
	if value >= Config.FACE_LEVELS[1]: return 2
	return int(value >= Config.FACE_LEVELS[0])

func sync_visor(item) -> void:
	var next: RefCounted = item if item and item.trait_of("hypnotic") else null
	if visor != next:
		visor = next
		elapsed = 0.0
		_clear_visor_effects()

func _clear_visor_effects() -> void:
	for id in Config.EFFECTS:
		if Config.requires_visor(id): remove_effect(id)

func blocked(item, point := &"") -> bool:
	if item and has_effect(&"toys") and point in [&"nipples", &"nipples_outer", &"anus", &"anus_inner", &"vagina", &"vagina_outer", &"vagina_inner", &"chastity_front", &"chastity_back", &"egg_1", &"egg_2", &"egg_3", &"wand"]:
		return true
	return item != null and item == visor and has_effect(&"seal")

func advance(actor, delta: float) -> void:
	if visor:
		elapsed += delta
		while elapsed + 0.000001 >= Config.PERIOD and visor:
			elapsed = maxf(0.0, elapsed - Config.PERIOD)
			expose(actor)
	for id in cooldowns:
		cooldowns[id] = maxf(0.0, cooldowns[id] - delta)
	still_left = maxf(0.0, still_left - delta)
	if has_effect(&"trap_walk"): _seek_trap(actor, delta)

func triggers(id: StringName) -> bool:
	return has_effect(id) and _rng.randi_range(0,99) < Config.EFFECTS[id].get("chance", 100)

func spotted(actor) -> void:
	if actor.being_escorted or (actor.bed and actor.bed.transferring): return
	for id in [&"bow", &"greet"]:
		if not has_effect(id) or cooldowns.get(id, 0.0) > 0.0: continue
		cooldowns[id] = Config.COOLDOWNS[id]
		stop_approach()
		if id == &"bow":
			actor._interrupt_movement()
			actor._fit_landing(actor.Posture.SUPINE)
			actor.emit_noise(actor.NoiseCue.BRACE_LARGE, actor.global_position)
		else:
			still_left = 1.0
			actor.emit_noise(actor.NoiseCue.BRACE, actor.global_position)
		succeeded.emit()
		return

func _seek_trap(actor, delta: float) -> void:
	if still_left > 0 or actor.steering_decoy or actor.being_escorted or actor.busy_for_action() or not actor.can_travel() or actor.uses_standing_hop() or actor.uses_scoot() or actor.zipper_hook or actor._gripped_move.is_valid():
		stop_approach()
		return
	var world = actor.get_parent()
	if not world or not world.get("traps"):
		stop_approach()
		return
	var traps = world.traps
	var lines = world.get("lines")
	var origin: Vector2 = actor.global_position
	if _goal != Vector2.INF:
		_remaining -= delta
		var live: bool = (lines != null and _line in lines.devices and lines.active(_line) and not _line.crossed and not lines._safe(_line.kind)) if _line != null else (traps.plates.has(_plate) and not traps.spent.has(_plate))
		if not live or _remaining <= 0.000001 or origin.distance_to(_goal) > Config.TRAP_RADIUS + 12.0: stop_approach()
		return
	if cooldowns.get(&"trap_walk", 0.0) > 0.0: return
	var sight = world.get_node_or_null("RoomSight")
	if not sight: return
	var best := Config.TRAP_RADIUS * Config.TRAP_RADIUS
	for key in traps.plates:
		if traps.spent.has(key): continue
		var point: Vector2 = Vector2(key) * traps.GRID
		var distance := origin.distance_squared_to(point)
		if distance <= best and not traps._inside(origin, point) and sight.clear_between(origin, point):
			best = distance
			_plate = key
			_goal = point
	if lines:
		for device in lines.devices:
			if device.crossed or not lines.active(device) or lines._safe(device.kind): continue
			var point: Vector2 = device.nearest(origin)
			var distance := origin.distance_squared_to(point)
			if distance <= best and distance > 0.25 and sight.clear_between(origin, point):
				best = distance
				_line = device
				_goal = point
	if _goal != Vector2.INF:
		_remaining = Config.TRAP_WALK_SECONDS
		cooldowns[&"trap_walk"] = Config.COOLDOWNS[&"trap_walk"]

func stop_approach() -> void:
	_goal = Vector2.INF
	_line = null
	_remaining = 0.0

func direction(origin: Vector2) -> Vector2:
	return origin.direction_to(_goal) if _goal != Vector2.INF else Vector2.ZERO

func snapshot() -> Dictionary:
	return {"value":value, "effects":_effects.duplicate(), "elapsed":elapsed, "pending":pending_pleasure, "cooldowns":cooldowns.duplicate(), "still":still_left, "rng":_rng.state}

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["value","effects","elapsed","pending","rng"]): return false
	if not data.value is int or data.value < 0 or data.value > Config.LIMIT or not data.rng is int: return false
	if not data.effects is Array or data.effects.size() > Config.EFFECTS.size() + Config.RETIRED.size(): return false
	var seen := {}
	for id in data.effects:
		if not id is StringName or seen.has(id): return false
		if Config.RETIRED.has(id):
			if data.value < Config.RETIRED[id]: return false
		elif not Config.EFFECTS.has(id) or data.value < Config.EFFECTS[id].level: return false
		seen[id] = true
	if seen.has(&"mana") and seen.has(&"mana_strong"): return false
	var timers = data.get("cooldowns", {})
	if not timers is Dictionary: return false
	for id in timers:
		if not id is StringName or not Config.COOLDOWNS.has(id) or not seen.has(id): return false
		if not timers[id] is float or not is_finite(timers[id]) or timers[id] < 0 or timers[id] > Config.COOLDOWNS[id]: return false
	var still = data.get("still", 0.0)
	if not still is float or not is_finite(still) or still < 0 or still > 1 or (still > 0 and not seen.has(&"greet")): return false
	for key in ["elapsed","pending"]:
		if not data[key] is float or not is_finite(data[key]) or data[key] < 0: return false
	return data.elapsed < Config.PERIOD

func restore(data: Dictionary, item) -> void:
	reset()
	sync_visor(item)
	if data.is_empty(): return
	value = data.value
	for id in data.effects:
		if Config.EFFECTS.has(id): _effects.append(id)
	if not visor: _clear_visor_effects()
	elapsed = data.elapsed if visor else 0.0
	pending_pleasure = data.pending
	cooldowns.assign(data.get("cooldowns", {}))
	still_left = data.get("still", 0.0)
	_rng.state = data.rng

func has_effect(id: StringName) -> bool:
	return id in _effects

func remove_effect(id: StringName) -> void:
	_effects.erase(id)
	cooldowns.erase(id)
	if id == &"trap_walk": stop_approach()
	if id == &"greet": still_left = 0.0

func reset() -> void:
	value = 0
	_effects.clear()
	elapsed = 0.0
	pending_pleasure = 0.0

static func resistance(intelligence: int) -> int:
	return clampi(intelligence * Config.RESIST_PER_POINT, 0, 100)

# Conditional weights in basis points, after resistance. Missing effects
# transfer their share to pleasure, even at the cap.
func weights(eligible: bool) -> Vector3i:
	var gain := 10000 * (Config.LIMIT - value) / Config.LIMIT
	var effect := Config.EFFECT_CAP * value
	# Transfer before the empty-pool fallback, even when all available effects are active.
	if value > Config.LATE_START and value < Config.LIMIT:
		var transfer := mini(effect, (value - Config.LATE_START) * Config.LATE_TRANSFER_BP)
		gain += transfer
		effect -= transfer
	if not eligible: effect = 0
	return Vector3i(gain, effect, 10000 - gain - effect)

func drone_attack(actor, elite: bool) -> bool:
	if _rng.randi_range(0, 99) >= Config.DRONE_PERCENT: return false
	expose(actor, Config.ELITE_GAIN if elite else Config.DRONE_GAIN, &"elite" if elite else &"drone")
	return true

func expose(actor, amount := Config.DEFAULT_GAIN, source := &"visor") -> Result:
	var pool: Array[StringName] = []
	for id in Config.EFFECTS:
		if Config.accepts(Config.EFFECTS[id], source): pool.append(id)
	return apply_to(actor, pool, amount)

func _pick(eligible: Array[StringName]) -> StringName:
	var total := 0
	for id in eligible: total += int(Config.EFFECTS[id].weight)
	var ticket := _rng.randi_range(1, total)
	for id in eligible:
		ticket -= int(Config.EFFECTS[id].weight)
		if ticket <= 0: return id
	return &""

func apply_to(actor, candidates: Array[StringName] = [], amount := Config.DEFAULT_GAIN) -> Result:
	if _rng.randi_range(0, 99) < resistance(actor.magic_proficiency):
		return Result.RESISTED
	var result := _resolve(actor, candidates, amount)
	succeeded.emit()
	return result

func _resolve(actor, candidates: Array[StringName], amount: int) -> Result:
	var eligible: Array[StringName] = []
	for id in candidates:
		if not Config.EFFECTS.has(id) or value < Config.EFFECTS[id].level: continue
		if Config.EFFECTS[id].weight <= 0 or (Config.requires_visor(id) and not visor): continue
		if id == &"mana" and has_effect(&"mana_strong"): continue
		if not has_effect(id) and id not in eligible:
			eligible.append(id)
	var odds := weights(not eligible.is_empty())
	var roll := _rng.randi_range(0, 9999)
	if roll < odds.x:
		value += maxi(1, amount)
		return Result.GAIN
	if roll < odds.x + odds.y:
		var picked := _pick(eligible)
		if Config.EFFECTS[picked].has("replaces"): remove_effect(Config.EFFECTS[picked].replaces)
		_effects.append(picked)
		return Result.EFFECT
	pending_pleasure += Config.PLEASURE_GAIN
	flush_pleasure(actor.pleasure)
	return Result.PLEASURE

func flush_pleasure(state) -> void:
	if pending_pleasure <= 0.0 or state.lock_left > 0.0 or state.calm_left > 0.0:
		return
	var amount := pending_pleasure
	pending_pleasure = 0.0
	state.gain(amount)
