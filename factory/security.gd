extends RefCounted

const Terms := preload("res://factory/terms.gd")

const Patrol := preload("res://factory/patrol.gd")
const CAPS := [9,10,12,13,14,16]
const REPAIR := [[300,240,180,120,90,60],[360,300,240,180,150,120]]
const REPEAT_REPAIR_SECONDS := 180.0
const WARNING_RANGE := 96.0
enum Command { MAINTENANCE, INSPECTION, RECORDS, TRACKING }
const ACTIONS := ["暂停维修","干扰巡逻","伪造记录","查询部署"]
const DURATIONS := [180,120,0,60]
const SAVE_FIELDS := ["command","remaining"]
var command := -1
var remaining := 0.0
var encounter: Node

func _init(owner: Node) -> void:
	encounter = owner

func active(id: Command) -> bool:
	return command == id and remaining > 0.0

func reduction() -> int:
	if encounter.has_method("mod_option") and encounter.mod_option("lock_alert"): return 0
	var value: int = encounter.alert.value
	return mini(15,value)

func execute(id: int) -> bool:
	if command >= 0 or id < 0 or id >= ACTIONS.size(): return false
	if id == Command.RECORDS and reduction() == 0: return false
	command = id
	remaining = DURATIONS[id]
	var message := "%s · %d秒" % [ACTIONS[id],remaining]
	if id == Command.RECORDS:
		message = "警戒 −%d" % reduction()
		encounter.change_alert(-15,true)
	elif id == Command.INSPECTION:
		if encounter._visitor:
			encounter._visitor.disengage()
			encounter._cancel_visit()
			encounter._visit_phase(encounter.Visit.ARRIVING)
		encounter.alert_changed.emit()
	encounter.actor.action_reported.emit(message,&"info")
	return true

func limit() -> int:
	return CAPS[encounter.alert.security_stage]+Terms.rank("drones")

func live_count() -> int:
	var count := 0
	for unit: Patrol in encounter.units:
		if not unit.iron and unit.health > 0 and not unit.is_queued_for_deletion(): count += 1
	return count

static func repair_seconds(kind: int, stage: int, completed: int) -> float:
	return REPAIR[kind][stage] + completed * REPEAT_REPAIR_SECONDS

func disabled(unit: Patrol) -> void:
	unit.repair_left = repair_seconds(unit.kind, encounter.alert.security_stage, unit.repair_count)
	unit.repair_left -= REPAIR[unit.kind][encounter.alert.security_stage]*Terms.factor("elite" if unit.elite else "repair")
	unit.boot_left = 0.0

func alarm(at: Vector2) -> String:
	if encounter.has_method("mod_option") and encounter.mod_option("no_backup"): return "已关闭增援"
	var drone: Patrol
	var zone: int = encounter.support_zone(at)
	if live_count() < limit():
		drone = encounter._spawn(Patrol.Kind.DRONE, -1, zone)
		if drone:
			drone.reinforcement = true
			drone.investigate(at)
			return "无人机增援"
	if encounter.has_method("mod_option") and (encounter.mod_option("freeze") or encounter.mod_option("ignore")): return "警报响起"
	for unit: Patrol in encounter.units:
		if unit.kind != Patrol.Kind.DRONE or unit.health <= 0 or unit.down_left > 0.0 or unit.is_queued_for_deletion(): continue
		if unit.mode not in [Patrol.Mode.PATROL, Patrol.Mode.RETURN] or encounter.on_assignment(unit): continue
		if not encounter.can_support(unit, zone): continue
		if not drone or unit.global_position.distance_squared_to(at) < drone.global_position.distance_squared_to(at):
			drone = unit
	if not drone: return "警报响起"
	drone.investigate(at)
	return "附近无人机前往调查"

func retire(unit: Patrol) -> void:
	if unit.defeated_hidden(): return
	# Preserve confiscated items even if their temporary carrier leaves the map.
	if not unit.cargo.is_empty():
		for other: Patrol in encounter.units:
			if other == unit or other.reinforcement or other.is_queued_for_deletion(): continue
			if other.kind != Patrol.Kind.BOX or other in encounter._reserve or other.health <= 0 or other.down_left > 0.0: continue
			other.cargo.append_array(unit.cargo)
			unit.cargo.clear()
			break
		if not unit.cargo.is_empty(): encounter.cargo_released.emit(unit)
	encounter.actor.remove_collision_exception_with(unit)
	if encounter._carrier and encounter._carrier != unit:
		encounter._carrier.remove_collision_exception_with(unit)
	encounter._former_combatants.erase(unit)
	encounter._pending_defeat.erase(unit)
	unit.queue_free()

func make_space_for_box() -> bool:
	if live_count() < limit(): return true
	# A full alarm wave must not block a required escort indefinitely.
	for unit: Patrol in encounter.units:
		if unit.reinforcement and unit.kind == Patrol.Kind.DRONE and unit.health > 0 and not unit.is_queued_for_deletion():
			retire(unit)
			return unit.is_queued_for_deletion()
	return false

func advance(delta: float) -> void:
	var repair_delta := delta
	if remaining > 0.0:
		if active(Command.MAINTENANCE): repair_delta = maxf(0.0,delta-remaining)
		remaining = maxf(0.0,remaining-delta)
		if remaining == 0.0: encounter.actor.action_reported.emit(ACTIONS[command]+"已结束",&"info")
	var count := live_count()
	# Re-evaluate the cap when a terminal or a clean inspection lowers the alert.
	if count > limit():
		for unit: Patrol in encounter.units:
			if count <= limit(): break
			if not unit.reinforcement or unit.health <= 0 or unit.is_queued_for_deletion(): continue
			if encounter.on_assignment(unit) or unit == encounter._carrier: continue
			retire(unit)
			if unit.is_queued_for_deletion(): count -= 1
	for unit: Patrol in encounter.units:
		if unit.is_queued_for_deletion() or unit.defeated_hidden(): continue
		if unit.reinforcement and unit.kind == Patrol.Kind.DRONE:
			if unit.mode == Patrol.Mode.CHASE or encounter.on_assignment(unit):
				unit.retire_left = 120.0
			elif unit.mode not in [Patrol.Mode.INVESTIGATE,Patrol.Mode.SEARCH]:
				unit.retire_left -= delta
				if unit.retire_left <= 0.0:
					retire(unit)
					if unit.is_queued_for_deletion() and unit.health > 0: count -= 1
					continue
		if unit.iron or unit.health > 0 or repair_delta <= 0.0: continue
		if unit.boot_left > 0.0:
			unit.boot_left = maxf(0.0,unit.boot_left-repair_delta)
			if unit.boot_left > 0.0: continue
		else:
			unit.repair_left = maxf(0.0,unit.repair_left-repair_delta)
			if unit.repair_left > 0.0 or count >= limit(): continue
			if unit.global_position.distance_to(encounter.actor.global_position) <= WARNING_RANGE:
				unit.boot_left = 3.0
				encounter.actor.report_action(unit.title + "将在 3 秒后重启", &"enemy", unit.unit_portrait(), "即将重启 · 3 秒")
				unit.status_changed.emit()
				continue
		if count >= limit(): continue
		# Only a completed restart counts. Waiting for a slot or redeploying does not.
		unit.repair_count += 1
		unit.restore_service()
		count += 1

func redeploy() -> void:
	command = -1
	remaining = 0.0
	encounter._summon_left = 0.0
	encounter._former_combatants.clear()
	# Rotate assignments within each type. Never move the escort mid-transfer.
	for kind in [Patrol.Kind.DRONE,Patrol.Kind.BOX]:
		var regular: Array[Patrol] = []
		var routes := []
		for unit: Patrol in encounter.units:
			if unit.iron or unit.kind != kind or unit.is_queued_for_deletion() or unit.defeated_hidden(): continue
			unit.repair_count = 0
			if unit.reinforcement:
				if unit != encounter._carrier: retire(unit)
				continue
			unit.bonus_claimed = false
			if unit == encounter._carrier:
				unit.health = unit.max_health
				unit.sight_cooldown = 0.0
				continue
			regular.append(unit)
			routes.append(unit.circuit)
		for i in regular.size():
			var unit := regular[i]
			unit.restore_service()
			if unit.mod_stationary(): continue
			unit.assign_circuit(routes[(i+1)%routes.size()],0)
			unit.mode = Patrol.Mode.PATROL
