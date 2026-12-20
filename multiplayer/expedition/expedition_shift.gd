extends "res://factory/patrol_encounter.gd"

# Host dispatches one inspection. Other devices apply the original check
# locally, against their own last custody record, locks, and carried items.
var squad
var checking = []
var phase_extra = false
var pass_started = false
var member_time = 0.
var no_contact = 0.
var target_id = 0
var serial = 0
var handled = 0


# Keep the native terminal, map markers and timers. A guest forwards the
# choice without executing it locally (in particular, no second alert delta).
class TeamSecurity:
	extends "res://factory/security.gd"

	var cycle = 0

	func _init(owner: Node) -> void:
		super(owner)

	func execute(id: int) -> bool:
		if command >= 0 or id < 0 or id >= ACTIONS.size():
			return false
		var team = encounter.squad
		if not team.room.host:
			team.room.send(1, ["d14frame", team._snapshot()])
			team.units.security_request("command", id, cycle)
			return true
		if not super.execute(id):
			return false
		team.units.dirty = true
		return true

	func adopt(epoch: int, id: int, ms: int) -> void:
		if epoch < cycle or id < -1 or id >= ACTIONS.size() or ms < 0 or ms > 180000:
			return
		var changed = command != id or cycle != epoch
		var ended = not changed and remaining > 0. and ms == 0
		cycle = epoch
		command = id
		remaining = ms * .001
		if changed:
			var terminal = encounter.get_parent().ui.get_node_or_null("SecurityTerminal")
			if terminal and terminal.visible:
				terminal._close()
			if id >= 0:
				var duration = " · %d秒" % ceili(remaining) if remaining > 0. else ""
				encounter.actor.action_reported.emit(ACTIONS[id] + duration, &"info")
			encounter.alert_changed.emit()
		elif ended and id >= 0:
			encounter.actor.action_reported.emit(ACTIONS[id] + "已结束", &"info")

	func advance(delta: float) -> void:
		var team = encounter.squad
		if not team.room.host:
			return
		# The original checks proximity to the local actor. A guest standing
		# next to a repaired patrol must also get the three-second boot warning.
		var step = maxf(0., delta - remaining) if active(Command.MAINTENANCE) else delta
		if step > 0. and not team.room.peers.is_empty():
			for unit in encounter.units:
				if (
					unit.health > 0
					or unit.boot_left > 0.
					or unit.repair_left > step
					or unit.is_queued_for_deletion()
				):
					continue
				if live_count() >= limit():
					break
				for peer in team.room.peers:
					if not team.room.states.has(peer) or team.room.states[peer][8]:
						continue
					if (
						unit.global_position.distance_squared_to(team.room.position_of(peer))
						> WARNING_RANGE * WARNING_RANGE
					):
						continue
					unit.repair_left = 0.
					unit.boot_left = 3. + step
					unit.status_changed.emit()
					team.units.dirty = true
					break
		super.advance(delta)

	func make_space_for_box() -> bool:
		# A guest's emergency dispatch is rechecked by the host before it
		# allocates a post. Never delete a local replica to make room for it.
		if not encounter.squad.room.host:
			return true
		return super.make_space_for_box()

	func retire(unit: Patrol) -> void:
		var team = encounter.squad
		if not team.room.host:
			if unit == encounter._carrier:
				var key = team.units.key_for(unit)
				team.units.security_request("retire", key, team.units.generation.get(key, 0))
			return
		if team.units.remote_escort(unit):
			return
		super.retire(unit)

	func redeploy() -> void:
		var team = encounter.squad
		if not team.room.host:
			var key = team.units.key_for(encounter._carrier)
			team.units.security_request("custody", key, team.units.generation.get(key, 0))
			encounter._former_combatants.clear()
			return
		cycle += 1
		# Keep active guest carriers out of the native route rotation, just
		# like the host carrier. A reset must not strand another participant.
		var all_units = encounter.units
		var rotating = all_units.duplicate()
		for unit in all_units:
			if not team.units.remote_escort(unit):
				continue
			rotating.erase(unit)
			unit.health = unit.max_health
			unit.sight_cooldown = 0.
			unit.repair_count = 0
			unit.bonus_claimed = false
		encounter.units = rotating
		super.redeploy()
		encounter.units = all_units
		team.units.redeployed()


func setup_security():
	security = TeamSecurity.new(self)
	get_parent().minimap.security = security
	get_parent().overview.security = security


func _update_roster() -> void:
	# While loading, the parent creates the initial posts. After linking, a
	# client may see a provisional alert before the host processes it. Only
	# the host may promote reserves or issue the two one-off vault cards.
	if not is_instance_valid(squad) or squad.room.host:
		super._update_roster()
		return
	# Fixed turrets are not patrol posts. Their range and magazine still
	# change with the same alert as the mobile units.
	for unit in enemies:
		unit.apply_alert(alert.tier)


func disabled_enemy(unit: Patrol) -> void:
	if is_instance_valid(squad) and not squad.room.host:
		enemy_disabled.emit(unit)
	else:
		super.disabled_enemy(unit)


func _on_noise_made(cue: Actor.NoiseCue, origin: Vector2) -> void:
	if cue != Actor.NoiseCue.ALARM or not is_instance_valid(squad) or not squad.room.host:
		super._on_noise_made(cue, origin)
		return
	# In co-op a remote vault or pressure plate can trip the alarm. For
	# open corridors, the native fallback view must follow that location.
	var location = _floor_plan.location_at(origin)
	var view: Rect2 = get_node("../Sight").view()
	if not view.has_point(origin):
		view.position = origin - view.size * .5
	var areas = _sound_zones.reach(location, true, view)
	if (
		location == "旧工具间"
		and _factory_shift
		and not _visitor
		and not _hunt_active
		and not security.active(Security.Command.INSPECTION)
	):
		_inspection_left = maxf(0., _inspection_left - LOUD_INSPECTION_ADVANCE)
	for unit in units:
		if unit == _dispatch or (unit == _visitor and _visit != Visit.SEARCHING) or squad.units.remote_escort(unit):
			continue
		for area in areas:
			if area.has_point(unit.global_position):
				unit.investigate(origin)
				break
	var wave = SoundWave.new()
	add_child(wave)
	wave.play(cue, origin, areas, true)


func _advance_inspection(delta: float) -> void:
	if not is_instance_valid(squad) or not squad.started:
		return
	if security.active(Security.Command.INSPECTION):
		return
	if not squad.room.host:
		if not _hunt_active:
			_inspection_left = maxf(0., _inspection_left - delta)
		return
	if not is_instance_valid(_visitor):
		phase_extra = false
		pass_started = false
		checking.clear()
		target_id = 0
	if phase_extra and is_instance_valid(_visitor):
		if _visitor.health <= 0 or _visitor.down_left > 0:
			phase_extra = false
			super._advance_inspection(delta)
			return
		_scan_member(delta)
		return
	var before = is_instance_valid(_visitor)
	super._advance_inspection(delta)
	if not is_instance_valid(_visitor):
		return
	if not before:
		serial += 1
		for id in squad.room.states:
			if id != 1 and not squad.room.states[id][8]:
				checking.append(id)
		checking.sort()
		if get_parent().coop_at_exit:
			pass_started = true
			phase_extra = not checking.is_empty()
			if not phase_extra:
				_visit_phase(Visit.LEAVING)
			return
	if _visit == Visit.REPORT and not pass_started and not checking.is_empty():
		pass_started = true
		phase_extra = true
		target_id = 0
		_visit_phase(Visit.APPROACH)


func _scan_member(delta):
	var room = squad.room
	while checking.size() > 0:
		var pending_id = checking[0]
		if room.states.has(pending_id) and room.peers.has(pending_id) and not room.states[pending_id][8]:
			break
		checking.pop_front()
	if checking.is_empty():
		phase_extra = false
		target_id = 0
		_visit_phase(Visit.REPORT)
		return
	var id = checking[0]
	if id != target_id:
		target_id = id
		member_time = 0.
		no_contact = 0.
		_visit_phase(Visit.APPROACH)
		squad.say_all("例行检查 · " + room.nickname(id))
	var pos = room.position_of(id)
	var inside = _room_door(pos) == cell and not room.states[id][9]
	if not inside:
		member_time = 0.
		no_contact += delta
		if no_contact < SEARCH_SECONDS:
			return
		change_alert(10)
		room.send(id, ["d14check", serial, -1])
		checking.pop_front()
		return
	var dist = _visitor.global_position.distance_to(pos)
	if dist > CHECK_DISTANCE or not _visitor.has_line_to(pos):
		member_time = 0.
		no_contact += delta
		if _visit != Visit.APPROACH:
			_visit_phase(Visit.APPROACH)
		_visitor.move_toward_point(door_waypoint(_visitor, pos), delta, ESCORT_SPEED)
		if no_contact < 18.:
			return
		change_alert(10)
		room.send(id, ["d14check", serial, -1])
		checking.pop_front()
		return
	no_contact = 0.
	if _visit != Visit.SCANNING:
		_visit_phase(Visit.SCANNING)
	_visitor.rotation = _visitor.global_position.angle_to_point(pos)
	member_time += delta
	if member_time < SCAN_SECONDS:
		return
	squad.units.publish()
	room.send(id, ["d14check", serial, squad.units.key_for(_visitor)])
	checking.pop_front()


func personal_check(ticket, index):
	if ticket <= handled:
		return
	handled = ticket
	if get_parent().coop_at_exit:
		return
	if index < 0:
		_hunt_active = true
		_inspection_left = 0.
		actor.action_reported.emit("未发现目标，巡逻已上报。", "enemy")
		return
	var previous = _visitor
	_visitor = squad.units.unit_for(index)
	_inspection_result(is_instance_valid(decoy))
	_visitor = previous


# Cabinet animation now reaches every device. Count each safe only once.
func safe_opened(box: Node) -> void:
	if is_instance_valid(squad) and not squad.room.host:
		return
	super.safe_opened(box)


func _withdraw_reserves() -> void:
	if not is_instance_valid(squad):
		super._withdraw_reserves()
		return
	if not squad.room.host:
		return
	while _reserve.size() > alert.security_stage:
		var unit = _reserve.back()
		if unit == _carrier or unit == _visitor or unit == _dispatch or unit.mode == Patrol.Mode.CHASE:
			return
		if not unit.cargo.is_empty() or squad.units.remote_escort(unit):
			return
		_reserve.pop_back()
		security.retire(unit)
