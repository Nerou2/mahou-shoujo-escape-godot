extends RefCounted

const Terms := preload("res://factory/terms.gd")
const Orders := preload("res://factory/patrol_orders.gd")
const Patrol := preload("res://factory/patrol.gd")
const Actor := preload("res://player/player.gd")
const Actions := preload("res://factory/field_actions.gd")
const Binding := Actor.Body.Binding
const BUDGET := [2,3,5,7,9,12]
const CLEAR_SECONDS := 5.0
const MEMORY_SECONDS := 60.0
const SEARCH_SECONDS := 30.0
const SCAN := 0.65
const INTERVAL := 1.05
const HANDS := 1
const LEGS := 2
const SLEEVE := 4
const SUIT := 8
enum Finish { INTERRUPTED, COMPLETED, REASSIGNED }

var e: Node
var actor: Actor
var unit: Patrol
var pending: Patrol
var points := 0
var remaining := 0
var spent := 0
var done := {}
var charged := false
var delay := 0.0
var lost := 0.0
var stalled := 0.0
var last_seen := Vector2.ZERO
var record_left := 0.0
var clearance_zone := -1
var recorded := 0
var latched := false
var unseen := 0.0
var search_left := 0.0
var fighting := false
var _seen := false
var _behavior := ""
var _sprint := false

func _init(owner: Node) -> void:
	e = owner

func bind(player: Actor) -> void:
	actor = player
	actor.spell_cast.connect(_on_spell)
	actor.techniques.strike.connect(_on_strike)
	actor.escape.manual_effort.connect(_on_effort)
	actor.escape.qte_started.connect(_on_effort)
	actor.walked.connect(_walked)
	actor.hop_landed.connect(_hopped)

func observe() -> void:
	_seen = true

func progress() -> float:
	return clampf(1.0 - delay / (INTERVAL if charged else SCAN),0.0,1.0)

static func interval(cost: int) -> float:
	return 60.0 + 30.0 * mini(3, cost / 3)

static func restrictions(body) -> int:
	if body.miracle_rank: return 0
	var flags := 0
	if body.trait_of("arm_bound") > 0 or body.hand_capacity < 2: flags |= HANDS
	if body.trait_of("leg_bound") > 0 or body.trait_of("feet_bound") > 0: flags |= LEGS
	if body.is_worn(&"armbinder") or body.wearing_jacket(): flags |= SLEEVE
	if body.is_worn(Binding.SUIT_FRONT): flags |= SUIT
	return flags

func sheltered() -> bool:
	return e._carrier != null or actor.being_escorted or e._room_door(actor.global_position) == e.cell

# Called by mobile patrols only, after identification. Resolve competing bids after all units tick.
func consider(guard: Patrol) -> bool:
	_seen = true
	if sheltered(): return true
	if guard.retaliate_left > 0.0: return false
	# Iron can attack on sight. His pursuit alone is not player resistance.
	for other in e.units:
		if e._chasing_actor(other) and (not other.iron or other.provoked_chase):
			return false
	if fighting or unit or pending == guard: return true
	if record_left > 0.0 or latched or e.awaiting_pickup(): return true
	if not pending or (guard.kind != pending.kind and guard.kind == Patrol.Kind.BOX) or (
			guard.kind == pending.kind and guard.global_position.distance_squared_to(actor.global_position) < pending.global_position.distance_squared_to(actor.global_position)):
		pending = guard
	return true

func _start(guard: Patrol) -> void:
	unit = guard
	points = e.alert.value
	remaining = BUDGET[e.alert.security_stage]
	spent = 0
	done.clear()
	charged = false
	delay = SCAN
	lost = 0.0
	stalled = 0.0
	last_seen = actor.global_position
	_behavior = _current_action()
	unit.disengage()
	unit.pickup_target = null
	if unit.kind == Patrol.Kind.DRONE: unit.flight_height = unit.Item.Height.MEDIUM
	unit.status_changed.emit()
	e.visit_changed.emit()
	e._interrupt_quiet()
	if unit.sight_cooldown <= 0.0:
		unit.sight_cooldown = 30.0
		var change: String = e.change_alert(1)
		actor.report_action(tr("%s发现了你 · ") % tr(unit.title) + change, &"enemy", unit.unit_portrait())
	e._radio.say(unit, tr("扫描目标。") if unit.kind == Patrol.Kind.DRONE else tr("核对随身物品。"), 1.0)

func _current_action() -> String:
	if actor.escape.target:
		if actor.escape.method in actor.escape.TOOL_METHODS: return "tool"
		return "struggle:" + str(actor.escape.slot)
	if actor.casting: return "spell"
	if actor.posture == Actor.Posture.STANDING: return "travel"
	return "rest"

func _end(outcome := Finish.INTERRUPTED) -> void:
	var guard := unit
	unit = null
	if outcome == Finish.INTERRUPTED:
		alarm(last_seen)
	elif outcome == Finish.COMPLETED:
		record_left = interval(spent)
		clearance_zone = e.support_zone(actor.global_position) if Terms.rank("zone_check") else -1
		recorded = restrictions(actor.body)
		latched = true
		unseen = 0.0
	charged = false
	done.clear()
	e.visit_changed.emit()
	if not is_instance_valid(guard) or guard.is_queued_for_deletion(): return
	if outcome == Finish.COMPLETED:
		e._radio.say(guard, "检查完毕。", 1.2)
		actor.report_action(tr("%s检查完毕 · %d 秒内免检") % [tr(guard.title),int(record_left)], &"machine", guard.unit_portrait())
	guard.disengage()
	guard.mode = Patrol.Mode.RETURN
	guard.status_changed.emit()

func invalidate() -> void:
	record_left = 0.0
	clearance_zone = -1
	recorded = 0
	latched = false
	unseen = 0.0

func reset() -> void:
	pending = null
	if unit: _end(Finish.REASSIGNED)
	invalidate()
	_seen = false
	_sprint = false
	fighting = false
	search_left = 0.0
	e._hunt_active = false
	e.search_origin = Vector2.INF
	for guard in e.units:
		guard.retaliate_left = 0.0
		guard.finish_hunt()

func alarm(at: Vector2) -> void:
	if not e._factory_shift: return
	invalidate()
	e.search_origin = at
	search_left = SEARCH_SECONDS
	e._hunt_active = true

func combat(guard: Patrol) -> void:
	if not e._factory_shift: return
	pending = null
	if unit: _end(Finish.REASSIGNED)
	fighting = true
	alarm(guard.last_seen)
	e.visit_changed.emit()

func provoked(guard: Patrol) -> void:
	if not e._factory_shift: return
	if unit == guard: _end(Finish.REASSIGNED)
	if not guard.iron and guard.kind != Patrol.Kind.TURRET: guard.retaliate_left = MEMORY_SECONDS
	alarm(guard.global_position)

func resist(attack := false) -> void:
	if not e._factory_shift: return
	if attack: invalidate()
	if not unit: return
	if actor.invisible_left > 0.0 or not unit.sees_actor(): return
	var guard := unit
	provoked(guard)
	guard.provoked_chase = true
	guard.begin_chase()

func _on_strike(_move, _direction, _reach, _heights, _damage) -> void:
	resist(true)

func _on_spell(spell, result, _method) -> void:
	e.orders.cast(result)
	if result != Actor.Spell.Result.SUCCESS: return
	match spell.effect:
		Actor.Spell.Effect.BOLT, Actor.Spell.Effect.BURST, Actor.Spell.Effect.DAZZLE: resist(true)
		Actor.Spell.Effect.UNLOCK: resist()
		Actor.Spell.Effect.BLINK, Actor.Spell.Effect.TELEPORT, Actor.Spell.Effect.INVISIBLE:
			evade()

func evade() -> void:
	if not unit: return
	var guard := unit
	var where := last_seen
	_end()
	guard.investigate(where)

func _on_effort() -> void:
	if actor.escape.method != Binding.Method.OIL: resist()

func _walked(_distance, _delta) -> void:
	_sprint = not actor.exhausted and (Input.is_action_pressed("sprint") or actor._touch_sprint)

func _hopped(sprinting: bool) -> void:
	_sprint = sprinting

func _step(delta: float) -> void:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion() or unit.health <= 0 or unit.down_left > 0:
		_end()
		return
	if sheltered() or not e.can_engage() or e.awaiting_pickup() or e.support.waiting(unit):
		_end()
		return
	if unit.sees_preferred_decoy():
		if unit.sees_actor(): last_seen = actor.global_position
		_end()
		return
	if not unit.actor_exposed():
		evade()
		return
	var distance := unit.global_position.distance_to(actor.global_position)
	var retreating := distance > unit.global_position.distance_to(last_seen) + 0.01
	var visible := distance <= unit.view_distance and unit.has_line_to(actor.global_position)
	if visible:
		last_seen = actor.global_position
		lost = 0.0
	else:
		lost += delta
		if lost >= unit.tracking_seconds():
			evade()
			return
	if visible and _sprint and retreating and distance > unit.attack_radius:
		resist()
		return
	if not visible or distance > unit.attack_radius:
		var start := unit.global_position
		if not e.clear_passage(unit,last_seen,delta):
			var dest: Vector2 = e.door_waypoint(unit,last_seen)
			if dest.is_finite(): unit.move_toward_point(dest,delta)
		stalled = stalled + delta if visible and start.distance_squared_to(unit.global_position) < 0.0001 else 0.0
		if stalled >= Patrol.BLOCKED_SECONDS:
			evade()
			latched = true
		return
	stalled = 0.0
	unit.rotation = unit.global_position.angle_to_point(last_seen)
	unit._animate_travel(delta,0.0)
	delay -= delta
	if delay > 0.00001: return
	delay = INTERVAL
	if not charged:
		# Both baseline checks share the saved contact flag and run once per visit.
		charged = true
		var tightened := actor.body.retighten_tension()
		var changes := actor.recharge_equipment(true)
		var powered := not changes.is_empty()
		if tightened:
			changes.insert(0,tr("收紧 %d 件装备") % tightened)
			e.remember_field_changes()
		e.visit_changed.emit()
		unit.show_contact(tightened > 0, powered)
		if not changes.is_empty():
			e._radio.say(unit,"已收紧。" if tightened else "充电完成。", INTERVAL)
			actor.report_action(tr(unit.title) + " · " + tr("、").join(changes), &"machine", unit.unit_portrait())
		else:
			e._radio.say(unit,"检查拘束具。", INTERVAL)
		return
	# Allow a previously started action to be interrupted before treating it as resistance.
	if actor.escape.target and actor.escape.method != Binding.Method.OIL:
		resist()
		if not unit: return
	var action := _current_action()
	if action in ["rest","travel"]: action = _behavior
	var result: Dictionary = Actions.perform(e,unit,points,remaining,done,action) if remaining else {}
	if result.is_empty():
		_end(Finish.COMPLETED)
		return
	remaining -= result.cost
	spent += result.cost
	if result.get("consumes_stock", false):
		unit.stock -= 1
		if not unit.stock: unit.reload_left = 30.0
		unit.status_changed.emit()
	e.remember_field_changes()
	unit.show_contact(true)
	e._radio.say(unit,result.label,INTERVAL)
	actor.report_action(tr(unit.title) + " · " + tr(result.label), &"enemy",unit.unit_portrait())

func advance(delta: float) -> void:
	if not e._factory_shift: return
	var guard := pending
	pending = null
	if record_left > 0.0:
		record_left = maxf(0.0,record_left - delta)
		if recorded & ~restrictions(actor.body): invalidate()
		elif record_left > 0 and clearance_zone >= 0 and e.support_zone(actor.global_position) != clearance_zone:
			clearance_zone = -1
			record_left *= 0.5 if Terms.rank("zone_check") == 1 else 0.25
			actor.action_reported.emit(tr("跨区复查 · 免检剩余 %d 秒") % ceili(record_left), &"enemy")
			e.visit_changed.emit()
	if latched:
		unseen = 0.0 if _seen or unit else unseen + delta
		if unseen >= CLEAR_SECONDS - 0.00001:
			latched = false
			unseen = 0.0
	_seen = false
	var was_fighting := fighting
	fighting = e.units.any(e._chasing_actor)
	if was_fighting != fighting: e.visit_changed.emit()
	if fighting:
		for fighter in e.units:
			if e._chasing_actor(fighter):
				e.search_origin = fighter.last_seen
				break
		search_left = SEARCH_SECONDS
	elif e._hunt_active:
		search_left = maxf(0.0,search_left-delta)
		if search_left < 0.00001:
			e._hunt_active = false
			e.search_origin = Vector2.INF
	if fighting or not e.can_engage() or e._carrier:
		if unit: _end()
	elif not unit and is_instance_valid(guard) and not guard.is_queued_for_deletion() and guard.health > 0 and guard.down_left <= 0.0 and not e.on_assignment(guard) and guard.actor_exposed():
		_start(guard)
	if unit: _step(delta)
	_sprint = false

const STATE := ["record_left","recorded","latched","unseen","search_left"]
const VISIT := ["points","remaining","spent","charged","delay","lost","stalled","last_seen","_behavior"]

func snapshot(units: Array) -> Dictionary:
	var data := {"inspector":units.find(unit),"origin":e.search_origin}
	for key in STATE: data[key] = get(key)
	if clearance_zone >= 0: data.clearance_zone = clearance_zone
	if Terms.rank("gate_watch") or Terms.rank("spell_trace") or Terms.rank("junction"):
		data.orders = e.orders.snapshot(units)
	if data.inspector >= 0:
		for key in VISIT: data[key] = get(key)
		data.done = done.duplicate()
	return data

static func _seconds(data: Dictionary, key: String, limit: float) -> bool:
	return data.get(key) is float and is_finite(data[key]) and data[key] >= 0.0 and data[key] <= limit

static func valid(shift: Dictionary) -> bool:
	if not shift.has("field"): return true
	var data = shift.field
	if not data is Dictionary or not data.get("inspector") is int or data.inspector < -1 or data.inspector >= shift.units.size(): return false
	if not data.get("origin") is Vector2 or (data.origin != Vector2.INF and not data.origin.is_finite()): return false
	if not _seconds(data,"record_left",150) or not _seconds(data,"search_left",SEARCH_SECONDS) or not _seconds(data,"unseen",CLEAR_SECONDS): return false
	if not data.get("recorded") is int or data.recorded < 0 or data.recorded > 15 or not data.get("latched") is bool: return false
	if data.has("clearance_zone") and (not data.clearance_zone is int or data.clearance_zone < 0 or data.clearance_zone > 3): return false
	if data.has("orders") and not Orders.valid(data.orders,shift.units): return false
	if data.inspector < 0: return true
	if data.inspector in [shift.get("dispatch"),shift.get("visitor")] or shift.has("escort"): return false
	var row = shift.units[data.inspector]
	if not row is Dictionary or row.has("iron") or row.get("kind") not in [Patrol.Kind.DRONE,Patrol.Kind.BOX]: return false
	if row.get("mode") not in [Patrol.Mode.PATROL,Patrol.Mode.RETURN] or row.has("pending"): return false
	if not data.get("points") is int or data.points < 0 or data.points > 100: return false
	var rules := preload("res://factory/alert_rules.gd").new()
	rules.value = data.points
	if not data.get("remaining") is int or not data.get("spent") is int or data.remaining < 0 or data.spent < 0 or data.spent + data.remaining != BUDGET[rules.security_stage]: return false
	if not data.get("charged") is bool or not data.get("done") is Dictionary or not data.get("_behavior") is String: return false
	for key in data.done:
		if not key is String or not data.done[key] is bool: return false
	if not data.charged and (data.spent or not data.done.is_empty()): return false
	if not _seconds(data,"stalled",Patrol.BLOCKED_SECONDS): return false
	return _seconds(data,"delay",INTERVAL) and _seconds(data,"lost",60.0) and data.get("last_seen") is Vector2 and data.last_seen.is_finite()

func restore(data: Dictionary, units: Array) -> void:
	if data.is_empty():
		if e._hunt_active: search_left = SEARCH_SECONDS
		return
	e.search_origin = data.origin
	for key in STATE: set(key,data[key])
	clearance_zone = data.get("clearance_zone",-1)
	if data.has("orders"): e.orders.restore(data.orders,units)
	if data.inspector >= 0:
		unit = units[data.inspector]
		for key in VISIT: set(key,data[key])
		done = data.done.duplicate()
	fighting = e.units.any(e._chasing_actor)
