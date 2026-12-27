extends Node2D

const Terms := preload("res://factory/terms.gd")
const ToolMode := preload("res://factory/build_mode.gd")
const Access := preload("res://modpanel/access.gd")
const CombatRates := preload("res://modpanel/combat_rates.gd")
# 面板只在白盒中写入临时规则。读档只恢复敌人配置，不恢复作弊开关。
var mod_roster := false
var mod_options := {}

func mod_option(key: String, fallback: Variant = false) -> Variant:
	if mod_options.is_empty() or not ToolMode.allows_panel(): return fallback
	return mod_options.get(key, fallback)

func mod_stationary() -> bool:
	return mod_option("freeze")

func mod_ignoring() -> bool:
	return mod_option("ignore")

func mod_set_behavior(choice: String) -> void:
	if not ToolMode.allows_panel() or choice not in ["normal","freeze","ignore"]: return
	mod_options.erase("freeze")
	mod_options.erase("ignore")
	if choice == "normal": return
	mod_options[choice] = true
	field.pending = null
	if field.unit: field._end(field.Finish.REASSIGNED)
	# 两种模式下都不能让查房或押送任务接管巡卫的移动。
	_pending_defeat.clear()
	_former_combatants.clear()
	_summon_left = 0.0
	_dispatch_origin = null
	if _dispatch: interrupt_custody(_dispatch)
	if _carrier: interrupt_custody(_carrier)
	if _visitor:
		_visitor.disengage()
		_cancel_visit()
		_visit_phase(Visit.ARRIVING)
		visit_changed.emit()
	_on_voluntary_action()
	for unit: Patrol in enemies:
		if unit.is_queued_for_deletion() or unit.defeated_hidden(): continue
		if choice == "ignore":
			unit.disengage()
			if unit is Turret: unit.rounds.clear()
			elif unit.iron: unit.shield_left = 0.0
		else:
			# 只中断会使机体位移的动作，保留近战、牵引和炮击。
			unit.recoil = Vector2.ZERO
			if unit.kind == Patrol.Kind.DRONE and unit.special.phase in [unit.special.Phase.AIM,unit.special.Phase.DASH]:
				unit.special.cancel(unit)
			if unit.iron and unit.act in [unit.Act.WINDUP,unit.Act.CHARGE,unit.Act.BREACH]:
				unit.release()
			if unit.mode in [Patrol.Mode.SEARCH,Patrol.Mode.INVESTIGATE]: unit.disengage()
		unit.queue_redraw()
	if choice == "ignore":
		actor.sync_focus(false)
		if actor.in_combat_drive(): actor.end_combat_drive()
		support.refresh()
		enemy_cues.advance(enemies,actor.global_position,$"../Sight".view(),0.0)
	queue_redraw()

const GroundPickup := preload("res://factory/ground_pickup.gd")
const Patrol := preload("res://factory/patrol.gd")
const Actor := preload("res://player/player.gd")
const FloorPlan := preload("res://factory/floor.gd")
const SoundZones := preload("res://factory/sound_zones.gd")
const SoundWave := preload("res://factory/sound_wave.gd")
const LOUD_INSPECTION_ADVANCE := 20.0
const DOOR_ADVANCE := 15.0
const OPEN_VENT_FACTOR := 0.8
const HUNT_INTERVALS := [Vector2i(180,240), Vector2i(150,210), Vector2i(90,150), Vector2i(60,100), Vector2i(40,70)]
const WallVent := preload("res://factory/wall_vent.gd")
const SlideDoor := preload("res://factory/door.gd")
const HingedDoor := preload("res://factory/hinged_door.gd")
const ESCORT_SPEED := 72.0
const IRON_ESCORT_ALERT := 90
const IRON_ESCORT_INSET := 0.10
const DOOR_STANDOFF := 35.0
const Turret := preload("res://factory/restraint_turret.gd")
const Routes := preload("res://factory/patrol_routes.gd")
var _posts := []
const IronReader := preload("res://factory/access_door.gd")
var iron_unit
var destroyed := 0

func _awaken() -> void:
	if iron_unit or _recovering or not _pending_defeat.is_empty(): return
	var entry := _entry_point(Patrol.Kind.BOX,-1,$"../Sight".view().grow(24))
	if entry.x<0: return
	var boss := _create_unit(Patrol.Kind.BOX,true)
	boss.assign_circuit(_posts[entry.x].points,entry.y)
	boss.investigate(actor.global_position)

func _check_iron() -> void:
	if iron_unit or mod_option("no_backup") or mod_option("iron_removed"): return
	var cargo = get_parent().mission.cargo
	if destroyed>=5 or (cargo and (cargo.held_card or cargo.stored_card or cargo.thigh_card)):
		_awaken()
	elif alert.value>=100 and not actor.being_escorted and _room_door(actor.global_position)!=cell:
		_awaken()

var hunt_routes := Routes.new()
var search_origin := Vector2.INF
var field := preload("res://factory/field_inspection.gd").new(self)
var _grids: Dictionary[Vector2, Patrol.Paths.Grid] = {}
var _path_exclusions: Array[RID] = []
var _building: Array[Patrol.Paths.Grid] = []
enum Transfer { COLLECT, RETURN_PLAYER, FITTING, LEAVE_CELL }
const FIT_INTERVAL := 0.55
var _fitting_slots: Array = []
const Alert := preload("res://factory/alert_rules.gd")
signal alert_changed
signal enemy_disabled(unit: Patrol)
signal mod_defeated_changed
signal cargo_released(unit: Patrol)
var alert := Alert.new()
const Security := preload("res://factory/security.gd")
var security := Security.new(self)
var support := preload("res://factory/iron_support.gd").new(self)
var _factory_shift := false
var _scheduled_patrols := false
var _return_point: Vector2
const Vaults := preload("res://factory/vaults.gd")
var _cards_issued := false
# An elite may have withdrawn before the custody alert increase brings it back.
var _returned_cards := {}
var _reserve: Array[Patrol] = []
var _dispatch: Patrol
var _dispatch_origin: Variant
var _summon_left := 0.0
var _summon_for_custody := false
var _inspection_left := 0.0
var _quiet_seconds := 0.0
var _noise_cooldown := 0.0
var _noise_epoch := 0
var _passed_last_check := false
var _missing_reported := false
var _hunt_active := false:
	set(value):
		if _hunt_active == value: return
		for unit: Patrol in units: unit.finish_hunt()
		_hunt_active = value
		visit_changed.emit()
var _tool_vents: Array[WallVent] = []
var _visitor: Patrol
# Zero means the visit is due but no box is available yet.
const INSPECTION_ACTIVE := -1
const HUNT_ACTIVE := -2
const FITTING_ACTIVE := -3
var inspection_seconds: int:
	get:
		if _carrier and _stage == Transfer.FITTING: return FITTING_ACTIVE
		if _hunt_active: return HUNT_ACTIVE
		if security.active(Security.Command.INSPECTION): return ceili(security.remaining)
		return INSPECTION_ACTIVE if _visitor else ceili(_inspection_left)
enum Visit { ARRIVING, SEARCHING, APPROACH, SCANNING, REPORT, LEAVING }
const VisitLabels := ["巡逻途中", "搜查房间", "靠近目标", "检查中", "检查结束", "正在离开"]
signal visit_changed
const SCAN_SECONDS := 2.2
const SEARCH_SECONDS := 2.8
const ROOM_ENTRY_SECONDS := 1.6
const CHECK_DISTANCE := 27.0
var _visit := Visit.ARRIVING
var _visit_time := 0.0
var _scan_decoy := false
var _handover_left := 0.0
const Transmission := preload("res://factory/box_transmission.gd")
var _radio: Transmission
var _last_count := 0
var _last_locks: Dictionary[StringName, bool] = {}
var _last_loadout: Dictionary[StringName, Actor.Body.Binding] = {}
var _opened_safes := {}
var _branch_area := Rect2()
var _branch_entry: Node2D
var _branch_exit: Node2D
var _outer_door := {}
var _door_routes := {}
const SAME_ROOM := []
var _doors_by_room: Dictionary[String, Array] = {}


@onready var actor: Actor = $"../Player"
@onready var _floor_plan: FloorPlan = $"../Floor"
@onready var _sound_zones := SoundZones.new(_floor_plan, $"../Doors".get_children())
# Dispatch, repair and pathfinding only operate on mobile patrols.
var units: Array[Node] = []
var turrets: Array[Turret] = []
var iron_mounts: Array[Turret] = []
var mount_indices: Array[int] = []
var _mount_sites := PackedVector2Array()
var enemies: Array = []
@onready var enemy_cues := preload("res://factory/enemy_cues.gd").new()
@onready var patrols := $"../Patrols"
@onready var cell: SlideDoor = $"../Doors/CellOne"
@onready var storage := $"../Doors/Storage"
@onready var exit_gate := $"../Doors/Exit"
@onready var bed: Actor.Bed = $"../Equipment/CellOneBed"
const DecoyProjection := preload("res://factory/decoy_projection.gd")
var decoy: DecoyProjection
var decoy_left := 0.0
var _decoy_count := 0
var _decoy_locks: Dictionary[StringName, bool] = {}
var rng := RandomNumberGenerator.new()
var _pending_defeat: Array[Patrol] = []
var _former_combatants: Array[Patrol] = []
var _carrier: Patrol
var _recovering := false
const Speaker := preload("res://factory/skill_speaker.gd")
var speaker: Speaker
var destination_door:Node2D
var _stage := Transfer.COLLECT
var _route: Array[Dictionary] = []
var _trail := PackedVector2Array()
# Each request holds a passage through the current physics step.
var _passages: Dictionary[Node2D, bool] = {}
var _escort_passages: Array[Node2D] = []

func _ready() -> void:
	destination_door = cell
	_return_point = bed.global_position
	process_physics_priority = 4
	z_index = 3
	add_child(enemy_cues)
	# The factory installs cabinet doors after its children enter the scene.
	get_parent().ready.connect(_watch_panels, CONNECT_ONE_SHOT)
	patrols.child_order_changed.connect(_sync_patrols)
	_sync_patrols()
	for unit: Patrol in units:
		_register_unit(unit)
	actor.decoy_allowed = decoy_allowed
	actor.decoy_cast.connect(_place_decoy)
	actor.visibility_spell_changed.connect(_visibility_changed)
	actor.stamina_depleted.connect(_on_stamina_depleted)
	actor.voluntary_action.connect(_on_voluntary_action)
	actor.noise_made.connect(_on_noise_made)
	actor.collar_ping.connect(_on_collar_ping)
	field.bind(actor)

func _inspection_waiting() -> bool:
	if mod_stationary() or mod_ignoring(): return false
	return _factory_shift and not _visitor and not security.active(Security.Command.INSPECTION) and not mod_option("interval")

func _cell_opened() -> void:
	if _hunt_active and _inspection_waiting():
		_inspection_left = maxf(0.0, _inspection_left - DOOR_ADVANCE)

func _grille_removed() -> void:
	if _hunt_active and _inspection_waiting() and _tool_vents.filter(func(v): return v.opened).size() == 1:
		_inspection_left *= OPEN_VENT_FACTOR

func _on_collar_ping(origin: Vector2) -> void:
	var fronts := _sound_zones.propagate(_floor_plan.location_at(origin), origin, Actor.Bells.SMALL_RADIUS * 2.0)
	_investigate_at(origin, fronts)

func _on_noise_made(cue: Actor.NoiseCue, origin: Vector2) -> void:
	# Handles can lie on a wall. Alarms, including those tripped by a decoy,
	# belong to the sensor regardless of the player's position or camera.
	var room := _floor_plan.location_at(origin if cue == Actor.NoiseCue.ALARM else actor.global_position)
	var loud := cue in [Actor.NoiseCue.FALL, Actor.NoiseCue.VENT, Actor.NoiseCue.ALARM, Actor.NoiseCue.BELL_LARGE]
	var quiet := cue == Actor.NoiseCue.CLIMAX and actor.pleasure.voice == Actor.Pleasure.Voice.QUIET
	if cue == Actor.NoiseCue.CLIMAX and not quiet:
		loud = actor.body.effective_gag() == null or not actor.body.breathless
	var radius := (7.0 if loud else 4.0) * Patrol.UNITS_PER_METRE
	if quiet or cue in [Actor.NoiseCue.BELL_SMALL, Actor.NoiseCue.CONTAINER_SMALL]: radius = Actor.Bells.SMALL_RADIUS
	if cue == Actor.NoiseCue.MONITOR: radius = Actor.Bells.MONITOR_RADIUS
	radius *= 1.0 + Terms.factor("echo")
	var fronts := _sound_zones.propagate(room, origin, radius)
	if loud and room == "旧工具间" and _inspection_waiting():
		_inspection_left = maxf(0.0, _inspection_left - LOUD_INSPECTION_ADVANCE)
	_investigate_at(origin, fronts, cue != Actor.NoiseCue.ALARM)
	var wave := SoundWave.new()
	add_child(wave)
	wave.play(cue, fronts, loud, actor.global_position)

func _investigate_at(origin: Vector2, fronts: Array[SoundZones.Front], ordinary := true) -> void:
	# Audible evidence crosses district lines. Only radio calls are local.
	for unit: Patrol in units:
		if unit == field.unit or unit == _dispatch or (unit == _visitor and _visit != Visit.SEARCHING):
			continue
		for front in fronts:
			if front.contains(unit.global_position):
				unit.investigate(origin, _noise_epoch if ordinary and _noise_cooldown <= 0.0 else -1)
				break

func _exit_tree() -> void:
	var device_link := get_node_or_null("/root/DeviceLink")
	if device_link != null:
		device_link.stop_output()
	if patrols and patrols.child_order_changed.is_connected(_sync_patrols):
		patrols.child_order_changed.disconnect(_sync_patrols)

func _sync_patrols() -> void:
	# Replace the snapshot so active loops keep their original traversal order.
	units = patrols.get_children()
	enemies = units + turrets
	var exclude: Array[RID] = [actor.get_rid()]
	for unit: Patrol in units:
		exclude.append(unit.get_rid())
	_path_exclusions = exclude
	for key in _grids:
		_grids[key].query.exclude = exclude

# Keep spell targets and survey indices in the same order as the saved roster.
func saved_enemies() -> Array:
	return enemies.filter(func(unit): return not unit.is_queued_for_deletion() and not unit.has_meta(&"scene_id"))

func saved_turrets() -> Array:
	return turrets.filter(func(unit): return not unit.has_meta(&"scene_id"))

func _register_unit(unit: Patrol) -> void:
	unit.encounter = self
	grid_for(unit)

func grid_for(unit: Patrol) -> Patrol.Paths.Grid:
	var radius := unit.hull_radius + unit.safe_margin
	var key := Vector2(radius, unit.collision_mask)
	if not _grids.has(key):
		var grid := Patrol.Paths.Grid.new(get_world_2d(), _floor_plan.view_bounds(), radius, unit.collision_mask)
		grid.query.exclude = _path_exclusions
		_grids[key] = grid
		_building.append(grid)
	return _grids[key]

func _watch_panels() -> void:
	for door in get_parent().openables:
		if door is SlideDoor or door is HingedDoor:
			door.panel_moved.connect(_panel_moved.bind(door.map_pointer_bounds(), door.collision_layer))

func _panel_moved(sweep: Rect2, layers: int) -> void:
	for key in _grids:
		_grids[key].door_moved(sweep, layers)

func start_shift(point: Vector2, initial_alert: int, debug_factory := false, restoring := false) -> void:
	_factory_shift = true
	_scheduled_patrols = not debug_factory
	cell.opened_by_player.connect(_cell_opened)
	for vent: WallVent in get_parent().ducts:
		if vent.room == "旧工具间":
			_tool_vents.append(vent)
			vent.grille_removed.connect(_grille_removed)
	_radio = Transmission.new()
	$"../Overlay/Location".event_log.add_child(_radio)
	_posts = Routes.posts($"../Floor")
	hunt_routes.prepare_hunts(_floor_plan, _doors_by_room, cell, get_parent().run_seed)
	_return_point = point
	# Old saves index mounts and airborne rounds by their original fixed order.
	var shift: Dictionary = get_parent().resume_data.shift if restoring else {}
	mod_roster = ToolMode.allows_panel() and shift.get("mod_roster",false) == true
	if mod_roster:
		# 删除过前两台预设巡卫后，必须依存档顺序逐台重建，包括空队列。
		for unit in patrols.get_children(): unit.free()
	if $"../Floor".active_plan.has("turret_candidates") and (not restoring or shift.has("mount_indices")):
		_mount_sites = _ambush_sites()
		mount_indices.assign(shift.get("mount_indices", range(Turret.BASE_COUNT)))
		for index in mount_indices:
			if index < _mount_sites.size(): _mount_turret(_mount_sites[index])
	else:
		var legacy := _legacy_sites()
		if mod_roster and shift.has("mount_indices"):
			_mount_sites = legacy
			mount_indices.assign(shift.mount_indices)
			for index in mount_indices:
				if index < legacy.size(): _mount_turret(legacy[index])
		else:
			for at in legacy: _mount_turret(at)
	for at in shift.get("iron_sites", []):
		_mount_turret(at, true)
	enemies = units + turrets
	# Alarm reinforcements still need factory routes and a return point in debug.
	if restoring:
		return
	var material := "绳索" if actor.body.primary_family == Actor.Body.Binding.Family.ROPE else "皮革"
	actor.action_reported.emit("本局主要拘束具 · " + material, &"info")
	if debug_factory:
		alert.change(initial_alert)
		_update_roster()
		return
	for i in 2:
		var post: Dictionary = _posts[i]
		var start := 0
		for index in post.entries:
			if not _room_door(post.points[index]):
				start = index
				break
		units[i].assign_circuit(post.points, start)
	for i in range(2, Routes.BASE.size()):
		_spawn(_posts[i].kind, i)
	for i in Terms.rank("drones"):
		_spawn(Patrol.Kind.DRONE)
	alert.change(initial_alert)
	_update_roster()
	# Starting gear is one snapshot, not a sequence of hits and floating labels.
	actor.body.set_block_signals(true)
	alert.opening(actor.body,Terms.active,get_parent().run_seed)
	_record_custody(false)
	if Terms.rank("early"): _inspection_left=60.0 if Terms.rank("early")==1 else 30.0
	actor.body.set_block_signals(false)
	actor.body.equipment_changed.emit()

func _ambush_sites() -> PackedVector2Array:
	var floor_map := $"../Floor"
	var plan: Dictionary = floor_map.active_plan
	var sites := PackedVector2Array()
	var start: Vector2 = _doors_by_room["旧工具间"][0].global_position
	var blocked: Array[Rect2] = []
	for wall in plan.walls:
		blocked.append(Rect2(Vector2(wall[0],wall[1]),Vector2(wall[2]-wall[0],wall[3]-wall[1])).abs().grow(13))
	for box in plan.cover:
		blocked.append(Rect2(box[0],box[1],box[2],box[3]).grow(12))
	# Prefer different approaches. A second pass can reuse a category on compact maps.
	for spacing in [265.0,210.0,180.0,150.0]:
		for group in plan.turret_candidates:
			for p: Vector2 in group:
				var at: Vector2 = floor_map.world(p.x,p.y)
				if at.distance_to(start) <= Turret.RANGE.back() or at.distance_to(_return_point) <= Turret.RANGE.back(): continue
				if _floor_plan.location_at(at) != "环廊": continue
				if blocked.any(func(area): return area.has_point(p)): continue
				if plan.doors.any(func(d): return Vector2(d[0],d[1]).distance_to(p) < 32): continue
				var crowded := false
				for other in sites:
					if at.distance_to(other) < spacing:
						crowded = true
						break
				if crowded: continue
				sites.append(at)
				if sites.size() == Turret.SITE_COUNT: return sites
				break
	return sites

func _legacy_sites() -> PackedVector2Array:
	var floor_map := $"../Floor"
	var sites := PackedVector2Array()
	for room in Vaults.ROOMS:
		if _doors_by_room.has(room):
			var door: Node2D = _doors_by_room[room][0]
			sites.append(door.to_global(Vector2(19, -42 * _inside_side(door))))
	# Branches use the generated layout's centre lines. Offset toward the outer corner.
	for path: Array in floor_map.active_plan.get("branches", {}).values():
		if sites.size() >= 4: break
		var bend: Vector2 = path[1]
		var incoming: Vector2 = path[0].direction_to(bend)
		var outgoing: Vector2 = bend.direction_to(path[2])
		if absf(incoming.dot(outgoing)) > 0.01: continue
		var at: Vector2 = floor_map.world(bend.x, bend.y) + (incoming - outgoing) * 9.0
		if at.distance_to(_return_point) > Turret.RANGE.back(): sites.append(at)
	return sites

func _mount_turret(at: Vector2, deployed := false, scene_id := 0) -> Turret:
	var mount := Turret.new(deployed)
	if scene_id: mount.set_meta(&"scene_id",scene_id)
	mount.encounter = self
	mount.position = to_local(at)
	add_child(mount)
	mount.status_changed.connect(get_parent()._patrol_changed.bind(mount))
	# Keep fixed sites first and Iron's mounts in deployment order for saved targets.
	if deployed:
		iron_mounts.append(mount)
		turrets.append(mount)
	else:
		# 先排原生固定炮台，再排自建炮台，最后保留铁男的部署顺序。
		var count: int = turrets.size() if scene_id else saved_turrets().size()
		turrets.insert(count - iron_mounts.size(), mount)
	return mount

func _retire_iron_turret(index: int) -> void:
	var mount: Turret = iron_mounts.pop_at(index)
	turrets.erase(mount)
	# No loot or alert. Ignore targets held by the current hit scan.
	mount.health = 0
	mount.collision_layer = 0
	mount.set_physics_process(false)
	mount.rounds.clear()
	mount.disengage()
	mount.queue_free()

func clear_iron_turrets() -> void:
	while not iron_mounts.is_empty():
		_retire_iron_turret(-1)
	enemies = units + turrets
	queue_redraw()

func deploy_iron_turret(at: Vector2) -> void:
	if iron_mounts.size() == Turret.IRON_LIMIT:
		var wreck := iron_mounts.find_custom(func(mount): return mount.health == 0)
		_retire_iron_turret(maxi(0, wreck))
	var mount := _mount_turret(at, true)
	enemies = units + turrets
	mount.apply_alert(alert.tier)

func _reinforce_turrets() -> void:
	# Keep destroyed mounts in the count; crossing a threshold twice grants no replacements.
	var target := mini(Turret.MAX_COUNT, Turret.BASE_COUNT + alert.tier)
	if _mount_sites.is_empty() or mount_indices.size() >= target: return
	for i in _mount_sites.size():
		if i in mount_indices or actor.global_position.distance_to(_mount_sites[i]) <= Turret.RANGE.back(): continue
		mount_indices.append(i)
		_mount_turret(_mount_sites[i])
		if mount_indices.size() >= target: break
	enemies = units + turrets

func _remember_loadout() -> void:
	_last_count = actor.body.restraint_total()
	_last_locks = actor.body.inspection_locks()
	_last_loadout = actor.body.inspection_snapshot()

func remember_field_changes() -> void:
	# A street check cannot pardon missing gear or an opened lock from the last room check.
	var locks := actor.body.inspection_locks()
	for slot in locks:
		if locks[slot] or not _last_locks.has(slot): _last_locks[slot] = locks[slot]
	_last_loadout.merge(actor.body.inspection_snapshot(),true)
	_last_count = Actor.Body.inspection_total(_last_loadout)

func _custody_rules() -> Alert:
	var custom: Variant = mod_option("uniform", null)
	if custom == null and not Terms.rank("repeat"): return alert
	var rules:=Alert.new()
	rules.value=alert.value
	rules.order=Terms.active if custom == null else custom
	return rules

func apply_custody() -> void:
	var rules := _custody_rules()
	if Terms.rank("k9_mode"): Alert.K9.prepare_custody(actor.body,rules,rng,false)
	rules.apply_uniform(actor.body, rng, true)
	_record_custody()

func _record_custody(reapply := true) -> void:
	_missing_reported = false
	if reapply and (Terms.rank("repeat") or mod_option("uniform", null) != null): _custody_rules().finish_order(actor.body,rng,&"footwear" in _fitting_slots)
	_passed_last_check = false
	_remember_loadout()
	_inspection_left = mod_option("interval", Alert.INSPECTION_SECONDS[alert.tier])

func support_zone(at: Vector2) -> int:
	return $"../Floor".support_zone(at) if _factory_shift else -1

func can_support(unit: Patrol, zone: int) -> bool:
	return zone < 0 or unit.iron or unit.elite or support_zone(unit.global_position) == zone

func dispatch_nearby(at: Vector2, radius: float) -> void:
	var zone := support_zone(at)
	for unit: Patrol in units:
		if on_assignment(unit) or unit.mode not in [Patrol.Mode.PATROL,Patrol.Mode.RETURN]: continue
		if unit.global_position.distance_squared_to(at) <= radius * radius and can_support(unit, zone):
			unit.investigate(at)

func trigger_alarm(at: Vector2, points := 10, cause := "", patrol_radius := 0.0) -> void:
	field.alarm(at)
	_interrupt_quiet()
	var notice := change_alert(points)
	var response := security.alarm(at)
	actor.noise_made.emit(Actor.NoiseCue.ALARM,at)
	# A gate also radios patrols across walls, beyond the audible room.
	if patrol_radius > 0.0:
		dispatch_nearby(at,patrol_radius)
	var brief := notice + " · " + response if cause.is_empty() else cause + " · " + notice
	var detail := " · ".join(["警报" if cause.is_empty() else cause, notice, response])
	actor.report_action(detail, &"enemy", preload("res://factory/art/alert_dial.svg"), brief)

func safe_opened(box: Node) -> void:
	if box.door.opened and not _opened_safes.has(box):
		_opened_safes[box] = true
		var notice := change_alert(8)
		actor.report_action("保险柜开启 · " + notice, &"enemy", preload("res://factory/art/alert_dial.svg"))

func disabled_enemy(unit: Patrol) -> void:
	if unit.iron: clear_iron_turrets()
	support.disabled(unit)
	# Resolve existing cargo before the alert increase can issue elite cards.
	enemy_disabled.emit(unit)
	var notice := change_alert(3 if unit.kind == Patrol.Kind.DRONE else 5)
	actor.report_action(unit.title + "已停机 · " + notice, &"info", unit.unit_portrait(), unit.title + "停机 · " + notice)
	if unit.kind != Patrol.Kind.TURRET and not unit.iron:
		security.disabled(unit)
		destroyed += 1
	if unit.health == 0 and mod_option("vanish"):
		# 保留原版停机记录和巡卫顺序，关闭选项后接着维修。
		unit.set_meta(Patrol.DEFEATED_HIDDEN, true)
		unit.hide()
		unit.set_physics_process(false)
		unit.collision_layer = 0
		unit.collision_mask = 0
		unit.pickup_target = null
		if unit is Turret:
			unit.rounds.clear()
			unit._sparks.clear()
			queue_redraw()
		if unit == _carrier or on_assignment(unit): interrupt_custody(unit)
		if not unit.cargo.is_empty(): cargo_released.emit(unit)
		mod_defeated_changed.emit()

func mod_restore_defeated() -> void:
	if not ToolMode.allows_panel(): return
	mod_options.erase("vanish")
	for unit: Patrol in enemies:
		if not is_instance_valid(unit) or not unit.defeated_hidden(): continue
		unit.remove_meta(Patrol.DEFEATED_HIDDEN)
		unit._sync_collision()
		unit.set_physics_process(true)
		if unit.is_inside_tree() and unit.sight:
			unit.visible = unit.sight.can_see(unit.global_position, false, true)
		unit.queue_redraw()

func _interrupt_quiet() -> void:
	_quiet_seconds = 0.0
	_noise_epoch += 1

func _exposed() -> bool:
	if field.unit: return true
	if _carrier or _dispatch or _summon_left > 0.0 or units.any(_chasing_actor): return true
	for turret in turrets:
		if turret.is_locked() and not turret.pursuing_decoy: return true
	return false

func _calm(reason: String, points: int) -> void:
	if alert.value in [0,70]: return
	actor.action_reported.emit(reason + " · " + change_alert(-points), &"machine")

func checked_noise(epoch: int) -> void:
	if epoch != _noise_epoch or _noise_cooldown > 0.0 or _exposed(): return
	_noise_cooldown = 20.0
	_noise_epoch += 1
	_calm("虚惊一场",2)

func _advance_quiet(delta: float) -> void:
	_noise_cooldown = maxf(0.0,_noise_cooldown-delta)
	if _exposed():
		_interrupt_quiet()
		return
	_quiet_seconds += delta
	if _quiet_seconds >= 90.0 - 0.000001:
		_quiet_seconds = maxf(0.0,_quiet_seconds-90.0)
		_calm("风平浪静",2)

func change_alert(delta: int, forged := false) -> String:
	if mod_option("lock_alert"): return "警戒锁定 %d" % alert.value
	var before := alert.value
	var previous := alert.tier
	var previous_stage := alert.security_stage
	alert.change(delta,forged)
	if previous != alert.tier:
		if not _hunt_active and not mod_option("interval"):
			_inspection_left = maxf(0.0,_inspection_left + Alert.INSPECTION_SECONDS[alert.tier] - Alert.INSPECTION_SECONDS[previous])
	if previous_stage != alert.security_stage:
		_update_roster()
	if delta > 0 and previous_stage != alert.security_stage:
		var notice: String = alert.loadout.notice
		if alert.security_stage == 4 and actor.body.primary_family == Actor.Body.Binding.Family.ROPE:
			notice = "加固单手套或背祷拘束袋"
		actor.action_reported.emit("警戒 %d · 敌人可追加%s" % [alert.value,notice], &"enemy")
	alert_changed.emit()
	var applied := alert.value - before
	if applied > 0: return tr("警戒 +%d") % applied
	if applied < 0: return tr("警戒 −%d") % -applied
	return tr("警戒已满" if delta > 0 and alert.value == 100 else "警戒不变")

func _update_roster() -> void:
	var blocked: bool = mod_option("no_backup")
	if blocked: mod_options.roster_deferred = true
	else: _reinforce_turrets()
	for unit: Patrol in enemies:
		unit.apply_alert(alert.tier)
	if not _factory_shift or blocked: return
	var elites: bool = alert.tier >= 2 and get_parent().layout_revision >= Vaults.REVISION
	var count := alert.security_stage if _scheduled_patrols else (2 if elites else 0)
	while _reserve.size() < count:
		var index := Routes.BASE.size() + _reserve.size()
		_reserve.append(_spawn(_posts[index].kind, index))
	if elites:
		# The first two reinforcement posts are a box and a drone.
		for unit: Patrol in [_reserve[0], _reserve[1]]:
			unit.make_elite(alert.tier)
		if not _cards_issued: _issue_vault_cards()

func _issue_vault_cards() -> void:
	for unit: Patrol in [_reserve[0], _reserve[1]]:
		if _factory_shift and ToolMode.allows_panel() and get_parent().mod_keeps_pin(Vaults.ROOMS[unit.kind]): continue
		unit.cargo.append(Vaults.card(Vaults.ROOMS[unit.kind], get_parent().vault_seed, _returned_cards))
		# 收押换卡后，已消失的精英不能继续携带玩家无法取得的密码卡。
		if unit.defeated_hidden(): cargo_released.emit(unit)
	_returned_cards.clear()
	_cards_issued = true

func renew_vault_cards(cards: Dictionary) -> void:
	for unit: Patrol in units:
		for i in range(unit.cargo.size()-1,-1,-1):
			var item := unit.cargo[i]
			var kept := item.recall_pins(cards)
			if kept: unit.cargo[i] = kept
			else: unit.remove_cargo_at(i)
	_returned_cards.merge(cards, true)
	_cards_issued = false
	if _reserve.size() >= 2 and _reserve[0].elite and _reserve[1].elite:
		_issue_vault_cards()

func _withdraw_reserves() -> void:
	while _reserve.size() > alert.security_stage:
		var unit: Patrol = _reserve.back()
		if unit.defeated_hidden(): break
		if unit == _carrier or on_assignment(unit) or unit.mode == Patrol.Mode.CHASE: break
		# A carrier stays on its circuit until the player can recover its cargo.
		if not unit.cargo.is_empty(): break
		_reserve.pop_back()
		security.retire(unit)

func _spawn(kind: Patrol.Kind, post := -1, zone := -1) -> Patrol:
	if not _factory_shift: return _create_unit(kind)
	var view: Rect2 = $"../Sight".view().grow(21)
	var entry := _entry_point(kind, post, view, zone)
	if entry.x == -1 and zone >= 0: return null
	var unit := _create_unit(kind)
	if entry.x == -1:
		# A short new circuit may fit entirely on screen. Arrive from the next aisle.
		var approach := _entry_point(kind, -1, view)
		unit.assign_circuit(_posts[post].points, 0)
		unit.position = _posts[approach.x].points[approach.y]
		unit.mode = Patrol.Mode.RETURN
	else:
		unit.assign_circuit(_posts[entry.x].points, entry.y)
	return unit

func _create_unit(kind: Patrol.Kind, boss := false) -> Patrol:
	var unit: Patrol = preload("res://factory/iron.gd").new() if boss else Patrol.new()
	if boss: iron_unit = unit
	unit.kind = kind
	unit.max_health = Patrol.BOX_HEALTH if kind == Patrol.Kind.BOX else Patrol.DRONE_HEALTH
	unit.speed = 32.0 if kind == Patrol.Kind.BOX else 48.0
	unit.view_degrees = 150.0 if kind == Patrol.Kind.BOX else 120.0
	unit.view_distance = 80.0 if kind == Patrol.Kind.BOX else 104.0
	if not _factory_shift:
		var view: Rect2 = $"../Sight".view().grow(21)
		unit.position = Vector2(485,338) if view.has_point(Vector2(205,338)) else Vector2(205,338)
		unit.straight_length = 40
		unit.turn_radius = 8
	patrols.add_child(unit)
	_register_unit(unit)
	unit.status_changed.connect(get_parent()._patrol_changed.bind(unit))
	unit.apply_alert(alert.tier)
	if actor.invisible_left > 0:
		unit.add_collision_exception_with(actor)
		actor.add_collision_exception_with(unit)
	return unit

# A summoned box takes a box circuit after completing its assignment.
func _entry_point(kind: Patrol.Kind, post: int, view: Rect2, zone := -1) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance := INF
	for i in _posts.size():
		if _posts[i].kind != kind or (post >= 0 and post != i): continue
		var points: PackedVector2Array = _posts[i].points
		for j in points.size():
			var at := points[j]
			if zone >= 0:
				# The patrol starts on the incoming tangent, short of the waypoint.
				at = at.move_toward(points[j-1], Patrol.corner_radius(points,j))
				if support_zone(at) != zone: continue
			if view.has_point(at) or _room_door(at): continue
			var score := actor.global_position.distance_squared_to(at)
			# Try another post before using the only off-screen approach.
			if j not in _posts[i].entries:
				if post >= 0: continue
				score += 100000000.0
			for unit: Patrol in units:
				if unit.health > 0 and unit.global_position.distance_to(at) < 42.0:
					score += 10000000.0
					break
			if score < distance:
				best = Vector2i(i, j)
				distance = score
	return best

func on_assignment(unit: Patrol) -> bool:
	return unit == _dispatch or unit == _visitor or unit == field.unit

func assignment_label(unit: Patrol = null) -> String:
	if unit and unit == field.unit: return "就地处置" if field.charged else "靠近检查"
	if unit and unit == _dispatch: return "前往收押"
	return VisitLabels[_visit]

func collect_in_passage(ground: GroundPickup) -> void:
	var nearest: Patrol
	var distance := INF
	var at := ground.global_position
	for unit: Patrol in units:
		if unit == field.unit: continue
		if unit.collecting():
			if unit.pickup_target == ground: return
			continue
		var d := unit.global_position.distance_squared_to(at)
		if d < distance and unit.can_collect(ground):
			distance = d
			nearest = unit
	if nearest:
		nearest.begin_pickup(ground)

func _nearest_box(point: Vector2, for_inspection := false, zone := -1) -> Patrol:
	var nearest: Patrol
	for unit: Patrol in units:
		if unit.iron or unit.kind != Patrol.Kind.BOX or unit.health <= 0 or unit.down_left > 0 or unit.is_queued_for_deletion(): continue
		if unit == field.unit: continue
		if for_inspection and unit.mode == Patrol.Mode.CHASE: continue
		if not can_support(unit, zone): continue
		if not nearest or unit.global_position.distance_squared_to(point) < nearest.global_position.distance_squared_to(point):
			nearest = unit
	return nearest

func call_box() -> void:
	if _carrier or mod_option("no_custody") or mod_stationary() or mod_ignoring(): return
	if mod_option("no_backup") and not _recovering: return
	# A voluntary action ends combat protection, not an outstanding pickup order.
	if _summon_left <= 0.0 or _recovering:
		_summon_for_custody = _recovering and actor.exhausted
	# A new defeat can supersede a drone's earlier request for backup.
	if _dispatch or _summon_left > 0.0:
		if actor.exhausted and actor.invisible_left <= 0.0:
			_dispatch_origin = actor.global_position
		return
	_dispatch_origin = actor.global_position if actor.invisible_left <= 0.0 else null
	if not _assign_box():
		_summon_left = 5.0
	actor.action_reported.emit("拘束盒正在赶来" if _dispatch else "呼叫拘束盒", &"enemy")

func _dispatch_zone() -> int:
	# A mandatory escort must still work when every local box is disabled.
	if _summon_for_custody and actor.exhausted and actor.invisible_left <= 0.0: return -1
	return support_zone(_dispatch_origin if _dispatch_origin != null else cell.global_position)

func _assign_box() -> bool:
	_dispatch = _nearest_box(_dispatch_origin if _dispatch_origin != null else cell.global_position, false, _dispatch_zone())
	if not _dispatch: return false
	if _visitor == _dispatch:
		_cancel_visit()
	_dispatch.disengage()
	_dispatch.mode = Patrol.Mode.RETURN
	return true

func _release_dispatch() -> void:
	var unit := _dispatch
	_dispatch = null
	# A radio report only reveals the position at the time of the call.
	if _dispatch_origin != null and can_support(unit, support_zone(_dispatch_origin)):
		unit.investigate(_dispatch_origin)
	else:
		unit.status_changed.emit()

func _advance_dispatch(delta: float) -> void:
	if _summon_left > 0.0:
		if not actor.exhausted or actor.invisible_left > 0.0:
			_summon_for_custody = false
		_summon_left = maxf(0.0,_summon_left-delta)
		if _summon_left > 0.0: return
		if not _assign_box():
			if mod_option("no_backup"):
				_on_voluntary_action()
				return
			var zone := _dispatch_zone()
			if zone >= 0:
				if security.live_count() >= security.limit(): return
			elif not security.make_space_for_box():
				_summon_left = 1.0
				return
			_dispatch = _spawn(Patrol.Kind.BOX, -1, zone)
			if not _dispatch: return
			_dispatch.reinforcement = true
			_dispatch.mode = Patrol.Mode.RETURN
		return
	if not _dispatch: return
	if _dispatch.health <= 0:
		_dispatch = null
		if _recovering: call_box()
		return
	if not actor.exhausted or actor.invisible_left > 0.0:
		_release_dispatch()
		return
	if _dispatch.down_left > 0: return
	var at := actor.global_position
	_dispatch.move_toward_point(door_waypoint(_dispatch,at),delta,ESCORT_SPEED)
	if _dispatch.global_position.distance_to(at) <= _dispatch.attack_radius and _dispatch.has_line_to(at):
		_start_escort(_dispatch)

func _say(unit: Patrol, words: String, seconds := 2.0, warning := false) -> void:
	if _hunt_active and unit == _visitor: return
	if unit and _radio:
		_radio.say(unit, words, seconds, warning)
	actor.action_reported.emit(unit.title + " · " + words, &"enemy" if warning else &"machine")

func _check_result(passed: bool) -> String:
	_missing_reported = false
	var points := (-8 if _passed_last_check else -5) if passed else 3
	_passed_last_check = passed
	return change_alert(points)

func _inspection_result(check_decoy := false) -> void:
	if not check_decoy and Terms.rank("k9_mode"):
		preload("res://mods/k9/equipment.gd").retire_snapshot(self)
	var count := _decoy_count if check_decoy else actor.body.restraint_total()
	var locks := _decoy_locks if check_decoy else actor.body.inspection_locks()
	var reasons := PackedStringArray()
	if count < _last_count:
		reasons.append(tr("拘束具减少"))
	for point in _last_locks:
		if not _last_locks[point] or locks.get(point, false):
			continue
		if locks.has(point):
			reasons.append(tr("锁被打开"))
			break
		if count >= _last_count:
			reasons.append(tr("锁具缺失"))
			break
	# A new item elsewhere cannot offset an unlocked item missing from the recorded loadout.
	if reasons.is_empty() and Actor.Body.missing_inspection_site(_last_loadout,locks):
		reasons.append(tr("拘束具缺失"))
	if check_decoy:
		var failed := not reasons.is_empty()
		if not failed and not units.any(_chasing_actor):
			_hunt_active = false
			field.search_left = 0.0
			search_origin = Vector2.INF
		var notice := _check_result(not failed)
		# The copy retains the equipment visible at cast time. Never modify the caster.
		actor.action_reported.emit("巡逻检查了替身，" + ("、".join(reasons) if failed else "一切正常") + " · " + notice, &"enemy" if failed else &"machine")
		if _visitor: _radio.say(_visitor, "检查异常，已上报。" if failed else "核对完毕。", 1.8, failed)
		return
	var protect := Access.enabled_for("inspect") and (not _visitor or (_visitor.kind == Patrol.Kind.BOX and not _visitor.iron))
	if protect:
		# 此时只核对了拘束具和锁。随身物品是否违规由后面的实际没收结果决定。
		reasons.clear()
		if _factory_shift and not Access.enabled_for("retain") and actor.inventory.thigh_count() > 0:
			# 没收物品会取空腿部收纳。清除对应的紧度回退记录，保留当前两种耐久。
			var band := actor.body.binding_at(&"thigh_root")
			if band: band.storage_gains.clear()
	if _factory_shift and ToolMode.allows_panel(): get_parent().mod_retain_begin()
	var seized: int = get_parent().confiscate_items(_visitor) if _factory_shift else 0
	if seized:
		reasons.append(tr("发现道具"))
	if not reasons.is_empty():
		if seized:
			actor.action_reported.emit(tr("没收了 %d 件道具") % seized, &"enemy")
		if not protect: actor.body.restore_missing(_last_loadout)
	var tightened := 0 if protect else actor.body.retighten_tension()
	if not reasons.is_empty():
		var change := _check_result(false)
		if protect:
			actor.action_reported.emit("、".join(reasons) + " · " + change, &"enemy")
			if _visitor and _radio: _radio.say(_visitor,"物品已没收。",2.2,true)
		else:
			actor.body.reinforce_all()
			alert.add_random(actor.body, rng, false, true)
			var updated := actor.body.inspection_locks()
			var added_lock := false
			for point in updated:
				if updated[point] and not locks.get(point, false):
					added_lock = true
					break
			actor.action_reported.emit("、".join(reasons) + tr("，已加固上锁" if added_lock else "，已加固拘束具") + " · " + change, &"enemy")
			if _visitor:
				var notice := tr("物品已没收。" if seized else "检查异常。")
				_radio.say(_visitor, notice + tr("重新上锁。" if added_lock else "加固完成。"), 2.2, true)
	else:
		var notice := _check_result(true)
		actor.report_action(tr("巡逻检查正常 · ") + notice, &"machine", Patrol.portrait(Patrol.Kind.BOX))
	if not protect: actor.body.refill_beads()
	var changes := PackedStringArray() if Access.enabled_for("no_charge") else actor.recharge_motors(true)
	var powered := not changes.is_empty()
	if tightened: changes.insert(0,"收紧 %d 件" % tightened)
	_remember_loadout()
	if not changes.is_empty():
		actor.report_action(" · ".join(changes), &"machine", Patrol.portrait(Patrol.Kind.BOX))
	if _visitor:
		var binding := not protect and (tightened > 0 or not reasons.is_empty())
		if binding or powered: _visitor.show_contact(binding,powered)
		if reasons.is_empty() and _radio:
			_radio.say(_visitor,"检查完毕。" if not changes.is_empty() else "检查完毕，一切正常。",2.2,false)
	if _factory_shift and ToolMode.allows_panel(): get_parent().mod_retain_end()

func _schedule_inspection() -> void:
	if mod_option("interval"):
		_inspection_left = mod_option("interval")
		return
	if not _hunt_active:
		_inspection_left = Alert.INSPECTION_SECONDS[alert.tier]
		return
	var interval: Vector2i = HUNT_INTERVALS[mini(alert.security_stage, HUNT_INTERVALS.size() - 1)]
	_inspection_left = rng.randi_range(interval.x, interval.y)
	if _tool_vents.any(func(v): return v.opened):
		_inspection_left *= OPEN_VENT_FACTOR

func _cancel_visit() -> void:
	# Retry interrupted searches, but never repeat a completed report.
	if _visit >= Visit.REPORT: _schedule_inspection()
	_visitor = null
	queue_redraw()

func _finish_inspection() -> void:
	_visitor.mode = Patrol.Mode.RETURN
	var unit := _visitor
	_visitor = null
	_schedule_inspection()
	unit.status_changed.emit()

func _visit_phase(phase: Visit) -> void:
	_visit = phase
	_visit_time = 0.0
	if _visitor:
		_visitor.status_changed.emit()
		visit_changed.emit()
	queue_redraw()

func _search_room(delta: float) -> void:
	if _visit != Visit.SEARCHING:
		_visit_phase(Visit.SEARCHING)
		_say(_visitor, "有人吗？请回应。", SEARCH_SECONDS)
	var focus := _return_point
	var sweep := _visit_time
	if _hunt_active:
		# The doorway is outside sight range of the far half of the room.
		# Bound the walk so moved furniture cannot stall a sweep.
		sweep -= ROOM_ENTRY_SECONDS
		if sweep < 0.0:
			if _visitor.global_position.distance_to(_return_point) > CHECK_DISTANCE:
				_visitor.move_toward_point(_return_point, delta, ESCORT_SPEED)
			return
		var opened := _tool_vents.find_custom(func(v): return v.opened)
		focus = _tool_vents[maxi(0, opened)].global_position
	_visitor.rotation = _visitor.global_position.angle_to_point(focus) + sin(sweep * TAU / SEARCH_SECONDS) * 1.2
	if sweep >= SEARCH_SECONDS:
		_passed_last_check = false
		if _hunt_active or field.unit or _missing_reported:
			_visit_phase(Visit.LEAVING)
			return
		_missing_reported = true
		var delta_text := change_alert(10)
		_radio.say(_visitor, "未发现目标，已上报。", 2.2, true)
		actor.action_reported.emit("未发现目标 · " + delta_text, &"enemy")
		_visit_phase(Visit.REPORT)

func _advance_inspection(delta: float) -> void:
	if mod_stationary() or mod_ignoring(): return
	if not _scheduled_patrols or security.active(Security.Command.INSPECTION): return
	if not _visitor:
		_inspection_left = maxf(0.0,_inspection_left-delta)
		if _inspection_left > 0.0 or field.unit: return
		_visitor = _nearest_box(decoy.global_position if decoy and not _hunt_active else cell.global_position, true)
		if not _visitor: return
		_visitor.disengage()
		_visitor.mode = Patrol.Mode.RETURN
		_visit_phase(Visit.ARRIVING)
		_say(_visitor, "前往旧工具间。")
	if _visitor.health <= 0 or _visitor.down_left > 0:
		_cancel_visit()
		return
	var copy := is_instance_valid(decoy) and (not _hunt_active or _room_door(decoy.global_position) == cell)
	var nearer_actor := copy and _visitor.actor_closer_than(decoy)
	if nearer_actor: copy = false
	# Let ordinary spotting handle the sighting, including its reaction time.
	var at_home := _room_door(actor.global_position) == cell
	if not at_home and can_engage() and (nearer_actor or (_hunt_active and not copy and _visitor.sees_actor())):
		_finish_inspection()
		return
	# The visitor owns its movement during a room search. Resume the search
	# clock after checking the sound, or approach a visible target immediately.
	if _visitor.mode == Patrol.Mode.INVESTIGATE:
		if not copy and (actor.invisible_left > 0.0 or _room_door(actor.global_position) != cell or not _visitor.has_line_to(actor.global_position)):
			_visitor.advance_investigation(delta)
			return
		_visitor.disengage()
	_visit_time += delta
	var side := _inside_side(cell)
	var inside := cell.to_global(Vector2(_passage_x(cell), side * 27.0))
	# A second pull during a threshold scan must not restart the visit.
	var local := cell.to_local(_visitor.global_position)
	var near_door := absf(local.x) <= SlideDoor.HALF and absf(local.y) <= DOOR_STANDOFF
	if near_door and cell.is_gripped():
		_open_passage(cell, _visitor)
	var present := copy or (at_home and actor.invisible_left <= 0.0)
	var target := decoy.global_position if copy else actor.global_position
	var distance := _visitor.global_position.distance_to(target)
	var can_break_off := _visit == Visit.LEAVING or (_visit == Visit.ARRIVING and not present)
	# Outside the room a blocked visitor returns to normal spotting, without
	# granting an attack or inspecting through the door.
	if near_door and not copy and can_break_off \
			and distance <= _visitor.attack_radius and actor.invisible_left <= 0.0 and _visitor.has_line_to(target):
		_visitor.rotation = _visitor.global_position.angle_to_point(target)
		_finish_inspection()
		return
	if _visit == Visit.REPORT:
		if _visit_time < 2.3: return
		if not near_door and _room_door(_visitor.global_position) != cell:
			_finish_inspection()
			return
		_visit_phase(Visit.LEAVING)
	if _visit == Visit.LEAVING:
		var outside := cell.to_global(Vector2(_passage_x(cell), -side * 40.0))
		_visitor.move_toward_point(door_waypoint(_visitor,outside),delta,ESCORT_SPEED)
		if _visitor.global_position.distance_to(outside) <= 10.0:
			# The passage manager retries closing after everyone clears the threshold.
			_passages[cell] = true
			_finish_inspection()
		return

	var in_room := _room_door(_visitor.global_position) == cell
	# A player just inside the door can physically block the inspection point.
	var reachable := present and distance <= CHECK_DISTANCE and _visitor.has_line_to(target)
	if not copy and not reachable and (not in_room or (_visit == Visit.ARRIVING and _visitor.global_position.distance_to(inside) > 10.0)):
		if _visit != Visit.ARRIVING: _visit_phase(Visit.ARRIVING)
		_visitor.move_toward_point(door_waypoint(_visitor,inside),delta,ESCORT_SPEED)
		return
	# A projected decoy in another room keeps its scripted approach through doors.
	if not present or (in_room and (not copy or _room_door(target) == cell) and not _visitor.has_line_to(target)):
		_search_room(delta)
		return
	if _visit in [Visit.ARRIVING, Visit.SEARCHING] or _scan_decoy != copy:
		_scan_decoy = copy
		_visit_phase(Visit.APPROACH)
		_say(_visitor, "例行检查，请勿移动。")
	if not reachable:
		if _visit == Visit.SCANNING: _visit_phase(Visit.APPROACH)
		_visitor.move_toward_point(door_waypoint(_visitor,target),delta,ESCORT_SPEED)
		return
	_visitor.rotation = _visitor.global_position.angle_to_point(target)
	if _visit == Visit.APPROACH:
		if _visit_time < 0.8: return
		_visit_phase(Visit.SCANNING)
		_say(_visitor, "核对拘束具、锁和随身物品。", SCAN_SECONDS)
	queue_redraw()
	if _visit_time >= SCAN_SECONDS:
		_inspection_result(copy)
		_visit_phase(Visit.REPORT)

const PLACE_RANGE := 1.5 * Patrol.UNITS_PER_METRE
const CONTROL_RANGE := 3.0 * Patrol.UNITS_PER_METRE

func decoy_duration() -> float:
	return DecoyProjection.DURATION + (30.0 if actor.build.skill(&"projection") else 0.0)

func decoy_allowed(at: Vector2) -> bool:
	if not at.is_finite() or actor.build.skill(&"projection") < 2: return false
	if actor.global_position.distance_to(at) > PLACE_RANGE: return false
	return _projection_path(actor.global_position,at)

func _projection_path(origin: Vector2, at: Vector2) -> bool:
	if _factory_shift and _floor_plan.location_at(at).is_empty(): return false
	return $"../RoomSight".clear_between(origin,at)

func select_decoy(at: Vector2) -> bool:
	if not decoy or actor.build.skill(&"projection") < 3: return false
	if at.distance_to(decoy.global_position+Vector2.UP*3) > 12.0:
		if not actor.steering_decoy or at.distance_to(actor.global_position)>12.0: return false
	if not actor.steering_decoy:
		if actor.global_position.distance_to(decoy.global_position)>CONTROL_RANGE:
			actor.action_reported.emit("替身太远了",&"blocked")
			return true
		if actor.being_escorted or actor.restraint_controls or actor.step.active or actor.inventory.handle_slot>=0: return true
	_steer_decoy(not actor.steering_decoy)
	return true

func _steer_decoy(enabled: bool) -> void:
	if actor.steering_decoy == enabled: return
	actor.switch_decoy_control(enabled)
	decoy.selected = enabled
	queue_redraw()

func _dismiss_decoy() -> void:
	_steer_decoy(false)
	decoy.queue_free()
	decoy = null
	decoy_left = 0.0

func _advance_decoy(delta: float) -> void:
	var origin := decoy.global_position
	var center := actor.global_position
	if actor.steering_decoy:
		if actor.being_escorted or actor.restraint_controls or actor.inventory.handle_slot>=0 or center.distance_to(origin)>CONTROL_RANGE+0.001:
			_steer_decoy(false)
		else:
			var motion := actor.decoy_motion(origin,delta)
			if not motion.is_zero_approx():
				for offset in [motion,Vector2(motion.x,0),Vector2(0,motion.y)]:
					if offset.is_zero_approx(): continue
					var at := center + (origin + Vector2(offset) - center).limit_length(CONTROL_RANGE)
					if _projection_path(origin,at):
						decoy.global_position = at
						break
			queue_redraw()
	if _factory_shift and actor.build.skill(&"projection") >= 3:
		var stage = get_parent()
		var at := decoy.global_position
		if (stage.lines and stage.lines.decoy_crossed(origin,at)) or stage.traps.decoy_trigger(at):
			_dismiss_decoy()
			return
	decoy.update_projection(decoy_left,center)

func _place_decoy(at := Vector2.INF) -> void:
	for guard in units: guard.decoy_checked = false
	if not decoy:
		decoy = DecoyProjection.new()
		add_child(decoy)
	decoy.global_position = at if at.is_finite() else actor.global_position
	_steer_decoy(false)
	decoy.duration = decoy_duration()
	_decoy_count = actor.body.restraint_total()
	_decoy_locks = actor.body.inspection_locks()
	decoy_left = decoy.duration
	decoy.update_projection(decoy_left, actor.global_position)

func _visibility_changed(active: bool) -> void:
	if active: field.evade()
	if active and _dispatch: _release_dispatch()
	actor.modulate.a = 0.35 if active else 1.0
	for unit: Patrol in units:
		if active:
			unit.add_collision_exception_with(actor)
			actor.add_collision_exception_with(unit)
			unit.lose_actor()
		elif unit != _carrier:
			unit.remove_collision_exception_with(actor)
			actor.remove_collision_exception_with(unit)

func can_engage() -> bool:
	# Only a combat defeat grants recovery protection. Exhaustion alone limits movement.
	return not mod_ignoring() and not _recovering and _pending_defeat.is_empty()

func awaiting_pickup() -> bool:
	return not _pending_defeat.is_empty() or _dispatch != null or _summon_left > 0.0

func interrupt_custody(unit: Patrol) -> void:
	# Release the assignment before switching modes, or it still owns the box's movement.
	if unit == _dispatch:
		_dispatch = null
	elif unit == _visitor:
		_finish_inspection()
		_visit_phase(Visit.ARRIVING)
		visit_changed.emit()
		return
	elif unit == _carrier:
		_finish_escort()
	else:
		return
	_on_voluntary_action()

func is_towing() -> bool:
	return is_instance_valid(_carrier) and _stage == Transfer.RETURN_PLAYER

func report_device_hit(damage: float) -> void:
	if not can_engage() or damage <= 0.0:
		return
	var device_link := get_node_or_null("/root/DeviceLink")
	if device_link != null:
		device_link.trigger_hit(damage)

func damage_player(damage: float) -> float:
	if not can_engage() or damage <= 0.0:
		return 0.0
	var before := actor.stamina
	var rate := CombatRates.rate("taken")
	if rate == 0.0:
		if before > 0.0: actor.impacted.emit()
		return 0.0
	actor.stamina -= damage * rate
	var loss := before - actor.stamina
	if loss > 0.0:
		actor.impacted.emit()
		actor.enemy_stamina_lost.emit(loss)
		report_device_hit(loss)
	return loss

# 零倍率只免除体力损失，命中时仍播放接触效果。
func contact_player(damage: float) -> bool:
	if damage_player(damage) > 0.0: return true
	return damage > 0.0 and CombatRates.rate("taken") == 0.0 and actor.stamina > 0.0 and can_engage()

func _chasing_actor(unit: Patrol) -> bool:
	return unit.mode == Patrol.Mode.CHASE and not unit.pursuing_decoy and unit.health > 0 and actor.invisible_left <= 0.0

func _on_stamina_depleted() -> void:
	if mod_option("no_custody") or mod_stationary() or mod_ignoring(): return
	if _recovering or not _pending_defeat.is_empty():
		return
	# Capture the combatants before recovery makes the patrols disengage.
	for unit: Patrol in units:
		if _chasing_actor(unit) and unit.down_left <= 0.0:
			_pending_defeat.append(unit)
	_former_combatants.assign(_pending_defeat)

func _on_voluntary_action() -> void:
	if not _recovering or _carrier or not _pending_defeat.is_empty():
		return
	_recovering = false
	for unit in _former_combatants:
		if is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.health > 0 and unit.down_left <= 0.0 and unit.sees_actor():
			unit.begin_chase()
	_former_combatants.clear()

var special_wait := 0.0

func intercept_wave(start: Vector2, end: Vector2, delta: float) -> Vector2:
	var first := INF
	var blocker
	for wave in get_tree().get_nodes_in_group(&"wave_shots"):
		if wave.get_parent() != get_parent(): continue
		var fraction: float = wave.intercept_fraction(start,end,delta)
		if fraction < first:
			first = fraction
			blocker = wave
	if not blocker: return Vector2.INF
	var point := start.lerp(end,first)
	blocker.intercept_round(point)
	return point

func _physics_process(delta: float) -> void:
	special_wait = maxf(0.0,special_wait-delta)
	support.advance(delta)
	field.advance(delta)
	if _reserve.size() > alert.security_stage: _withdraw_reserves()
	if _factory_shift:
		_check_iron()
		security.advance(delta)
		_advance_quiet(delta)
	# Spread the initial collision scan over frames. An early detour finishes it on demand.
	if not _building.is_empty() and not units.is_empty():
		if _building[0].build_rows(24):
			_building.pop_front()
	if decoy:
		decoy_left = maxf(0.0, decoy_left - delta)
		if decoy_left <= 0.0:
			_dismiss_decoy()
		else:
			_advance_decoy(delta)
	if not _pending_defeat.is_empty() and not try_iron_escort():
		_recovering = true
		for enemy: Patrol in units:
			enemy.disengage()
		actor.interrupt_for_defeat()
		_recharge_for_custody()
		_pending_defeat.clear()
		call_box()
	var rank := actor.build.skill(&"speaker")
	if rank and not speaker:
		speaker = Speaker.new()
		add_child(speaker)
		speaker.bind(actor)
	var chasing := units.any(_chasing_actor)
	actor.sync_focus(chasing)
	if not chasing and actor.in_combat_drive(): actor.end_combat_drive()
	if _carrier:
		_advance_escort(delta)
	elif _dispatch or _summon_left > 0.0:
		_advance_dispatch(delta)
	else:
		_advance_inspection(delta)
	if speaker:
		var defeated := (_stage != Transfer.LEAVE_CELL) if _carrier else (_recovering and (_dispatch != null or _summon_left > 0.0))
		speaker.advance(delta, defeated, chasing)
	if not _passages.is_empty(): _close_passages()
	enemy_cues.advance(enemies, actor.global_position, $"../Sight".view(), delta)

func _crosses_threshold(door: Node2D, start: Vector2, end: Vector2) -> bool:
	var half := Vector2.RIGHT * SlideDoor.HALF
	return Geometry2D.segment_intersects_segment(door.to_local(start), door.to_local(end), -half, half) != null

# A patrol pauses steering to confirm a sighting. Keep its line of sight open
# without taking a new door or overriding the player's grip.
func hold_sight_passages(start: Vector2, target: Vector2) -> void:
	for door: Node2D in _passages:
		if _crosses_threshold(door, start, target):
			_passages[door] = true

func _close_passages() -> void:
	for door in _passages.keys():
		if door.breached:
			_passages.erase(door)
			continue
		if door in _escort_passages:
			continue
		if _passages[door]:
			_passages[door] = false
		elif not _occupied_doorway(door) and not _player_crossing(door) and door.close_for_enemy(actor):
			_passages.erase(door)

# A locked leaf cannot be pushed back once it starts swinging across the player.
func _player_crossing(door: Node2D) -> bool:
	if not door.opened: return false
	var pos := door.to_local(actor.global_position)
	var proportions: Vector2 = Actor.BODY_PROPORTIONS[actor.posture]
	var radius := Actor.RIM_RADIUS * maxf(proportions.x,proportions.y)
	if absf(pos.x)<=SlideDoor.HALF and absf(pos.y)<=FloorPlan.WALL*0.5+radius:
		return true
	return door is HingedDoor and door.blocks_seat(actor.global_position,radius+actor.safe_margin)

func set_branch(area: Rect2, main: Node2D, side: Node2D, closet: Node2D, doors: Dictionary) -> void:
	_branch_area = area
	_branch_entry = main
	_branch_exit = side
	_outer_door = {closet: side, side: main} if main else {}
	_door_routes.clear()
	_doors_by_room.clear()
	for door: Node2D in doors:
		var room: String = door.get_meta(&"room")
		if not _doors_by_room.has(room):
			_doors_by_room[room] = []
		_doors_by_room[room].append(door)

func investigation_point(guard: Patrol, origin: Vector2) -> Vector2:
	# Keep the actual sound source for hearing and saves. Only the assigned visitor goes inside.
	if _factory_shift and guard != _visitor and _room_door(origin) == cell and _room_door(guard.global_position) != cell:
		return cell.to_global(Vector2(_passage_x(cell), -_inside_side(cell) * 40.0))
	return origin

func _room_door(point: Vector2, other := Vector2.INF, leaving := false) -> Node2D:
	if not _doors_by_room.is_empty():
		if _branch_area.has_point(point): return _branch_exit
		var room := _floor_plan.location_at(point)
		if _branch_entry and room == _branch_entry.get_meta(&"room"): return _branch_entry
		if not _doors_by_room.has(room): return null
		var doors := _doors_by_room[room]
		if doors.size() == 1: return doors[0]
		var nearest: Node2D
		var distance := INF
		var reach := DOOR_STANDOFF + FloorPlan.WALL
		for door: Node2D in doors:
			if leaving:
				# Follow the sighting through the doorway it crossed, even when
				# another exit is closer to the pursuer inside the room.
				if _crosses_threshold(door, point, other):
					return door
			elif other != Vector2.INF and door.global_position.distance_squared_to(other) <= reach * reach:
				# Finish entering through the door already in reach.
				return door
			var d := door.global_position.distance_to(point)
			# Compare both legs for exits as well as entrances.
			if other != Vector2.INF: d += door.global_position.distance_to(other)
			if d < distance:
				distance = d
				nearest = door
		return nearest
	var tile := Vector2i((point / FloorPlan.CELL).floor())
	if FloorPlan.START_CELL.has_point(tile): return cell
	if FloorPlan.STORAGE.has_point(tile): return storage
	if FloorPlan.EXIT_LANDING.has_point(tile): return exit_gate
	return null

func _occupied_doorway(door: Node2D) -> bool:
	for unit: Patrol in units:
		if unit.health <= 0:
			continue
		var pos := door.to_local(unit.global_position)
		if door is HingedDoor and pos.y > 0.0 and pos.distance_to(door.hinge) <= _swing_radius(door, unit):
			return true
		if absf(pos.x) <= SlideDoor.HALF + unit.hull_radius and absf(pos.y) <= unit.hull_radius + FloorPlan.WALL * 0.5:
			return true
	return false

# The room changes at the centre line, while the hull is still between the jambs.
func clear_passage(unit: Patrol, target: Vector2, delta: float) -> bool:
	if unit.iron: target = unit.lanes.redirect(target)
	for door: Node2D in _passages:
		var local := door.to_local(unit.global_position)
		var depth := unit.hull_radius + FloorPlan.WALL * 0.5 + unit.safe_margin
		if absf(local.y) >= depth or absf(local.x) > SlideDoor.HALF: continue
		var goal := door.to_local(target)
		# The hinge is past the room boundary. A closing leaf can still be in
		# front of the hull after the room route has dropped this doorway.
		if door is HingedDoor and not door.opened and not door.is_closed() and local.y >= 0.0 and goal.y > local.y:
			var normal: Vector2 = door.face_normal()
			var pivot := door.to_global(door.hinge)
			if normal.dot(unit.global_position - pivot) < 0.0 and normal.dot(target - pivot) > 0.0:
				_open_passage(door, unit)
		if absf(goal.y) < depth or not door.opened or door.is_gripped(): continue
		var exit := door.to_global(Vector2(local.x, signf(goal.y) * (depth + 0.5)))
		var start := unit.global_position
		if not grid_for(unit).clear_between(start, exit): return false
		unit.move_toward_point(exit, delta)
		return start.distance_squared_to(unit.global_position) > 0.0001
	return false

# Keep the entire hull outside the arc until the leaf has opened.
func _swing_radius(door: HingedDoor, unit: Patrol) -> float:
	return door.leaf_size.length() + unit.hull_radius + unit.safe_margin

func _door_approach(door: Node2D, unit: Patrol, side: float) -> Vector2:
	var y := DOOR_STANDOFF * side
	if door is HingedDoor and side > 0.0:
		y = door.hinge.y + _swing_radius(door, unit)
	return Vector2(_passage_x(door), y)

func _open_passage(door: Node2D, unit: Patrol, escorting := false) -> bool:
	if door.breached: return true
	var can_breach := unit.iron and not escorting and door!=exit_gate
	if can_breach and not door.opened:
		var force: bool = unit.tactics.obstructed(unit,door)
		if force or door.has_lock or door.is_gripped() or door is IronReader:
			if not door.is_closed(): _kick_wedge(door,unit)
			unit.breach(door)
			return false
	if door.is_gripped():
		if door.is_closed(): return false
		door.release_grip()
	_passages[door] = true
	if escorting and door not in _escort_passages:
		_escort_passages.append(door)
		if door == destination_door and not _factory_shift:
			door.unlock()
	var was_closed: bool = door.is_closed()
	# The leaf sweep determines whether the unit must back up.
	var opened: bool
	if door is HingedDoor:
		var pressing := _chasing_actor(unit)
		opened = door.open_for_enemy(actor, escorting, pressing)
	else:
		opened = door.open_for_enemy(actor, escorting)
	if was_closed and not door.is_closed():
		unit.echo_action = true
	if not opened and door is HingedDoor and door.blocked_by:
		# Retry the actual sweep after clearing a wedge before committing to a breach.
		door.blocked_by.kick(Vector2.DOWN.rotated(door.global_rotation - door.angle))
		if can_breach: opened = door.open_for_enemy(actor,false,_chasing_actor(unit))
	if not opened and can_breach:
		unit.breach(door)
		return false
	if opened and can_breach: unit.tactics.opened(unit,door)
	if opened: _kick_wedge(door,unit)
	return opened

func _kick_wedge(door: Node2D, unit: Patrol) -> void:
	if not _factory_shift: return
	var side := signf(door.to_local(unit.global_position).y)
	for stool in get_parent().stools:
		var at: Vector2 = door.to_local(stool.global_position)
		if absf(at.x) < SlideDoor.HALF and absf(at.y) < FloorPlan.WALL:
			var outward := Vector2.LEFT if at.x <= 0.0 else Vector2.RIGHT
			stool.kick(Vector2(0, -side).rotated(door.global_rotation), outward.rotated(door.global_rotation))

func _door_path(origin: Vector2, target: Vector2) -> Array:
	var from := _room_door(origin, target, true)
	var to := _room_door(target, origin)
	if from == to: return SAME_ROOM
	# Only the crossing chain is fixed until set_branch. Door choice, clearance
	# and yielding still depend on the current positions on every approach.
	if not _door_routes.has(from): _door_routes[from] = {}
	var destinations: Dictionary = _door_routes[from]
	if destinations.has(to): return destinations[to]
	var route := _crossings_between(from, to)
	destinations[to] = route
	return route

func _crossings_between(from: Node2D, to: Node2D) -> Array:
	if from and to and from != _branch_exit and to != _branch_exit and from.has_meta(&"room") and from.get_meta(&"room") == to.get_meta(&"room"):
		return []
	var outgoing := []
	var incoming := []
	while from:
		outgoing.append([from, -_inside_side(from)])
		from = _outer_door.get(from)
	while to:
		incoming.append([to, _inside_side(to)])
		to = _outer_door.get(to)
	while not outgoing.is_empty() and not incoming.is_empty() and outgoing.back()[0] == incoming.back()[0]:
		outgoing.pop_back()
		incoming.pop_back()
	incoming.reverse()
	return outgoing + incoming

func _aligned_for_entry(x: float, approach_x: float, lane: float) -> bool:
	return minf(absf(x - approach_x), absf(x - lane)) <= 12.0

# A doorway fits one hull. Keep the hall approach clear for a unit leaving
# the room, including the short stretch after it crosses the centre line.
func _yield_entry(door: Node2D, unit: Patrol, approach: Vector2, local: Vector2, lane: float) -> Vector2:
	var side := signf(approach.y)
	for other: Patrol in units:
		if other == unit or other.health <= 0 or other.down_left > 0.0: continue
		var pos := door.to_local(other.global_position)
		var depth := pos.y * side
		if depth < -Routes.READER_DEPTH: continue
		var spacing := unit.hull_radius + other.hull_radius
		var offset := spacing + 3.0
		# Queue before reaching the jamb. Break ties consistently when two
		# pursuers approach abreast, so only one moves into the narrow lane.
		if unit.mode == Patrol.Mode.CHASE and other.mode == Patrol.Mode.CHASE and door.to_local(other.last_seen).y * side < 0.0:
			if absf(pos.x - approach.x) > SlideDoor.HALF + other.hull_radius: continue
			# A flanker still needs the centre unit to move before it can line up.
			if _aligned_for_entry(local.x, approach.x, lane) and not _aligned_for_entry(pos.x, approach.x, lane): continue
			var gap := local.y * side - depth
			if gap < 0.0: continue
			if gap == 0.0:
				var lateral := absf(local.x - approach.x) - absf(pos.x - approach.x)
				if lateral < 0.0 or (lateral == 0.0 and unit.get_index() < other.get_index()): continue
			# Only a unit still inside the swing needs room to back out.
			if door is HingedDoor and side > 0.0 and depth > 0.0 and depth < approach.y and not door.opened:
				return door.to_global(approach + Vector2(0, offset))
			if gap < spacing + 0.5: return unit.global_position
			continue
		if side == _inside_side(door): continue
		if absf(pos.x - approach.x) > SlideDoor.HALF or depth > absf(approach.y): continue
		if depth > 0.0 and depth >= local.y * side: continue
		if local.x < approach.x: offset = -offset
		for dx in [offset, -offset]:
			var wait := door.to_global(approach + Vector2(dx,0))
			if grid_for(unit).clear_between(door.to_global(approach),wait): return wait
	return Vector2.INF

func door_waypoint(unit: Patrol, target: Vector2) -> Vector2:
	if unit.iron: target = unit.lanes.redirect(target)
	var route := _door_path(unit.global_position, target)
	if route.is_empty(): return target
	var door: Node2D = route[0][0]
	var side: float = -route[0][1]
	var local := door.to_local(unit.global_position)
	var approach := _door_approach(door, unit, side)
	# The tool room approach skirts a corner. A unit already in the clear
	# lane must not reverse into the queue to reach that offset waypoint.
	var lane := -3.0 if door == cell and _factory_shift else approach.x
	if (side != _inside_side(door) or unit.mode == Patrol.Mode.CHASE) and local.distance_squared_to(approach) <= 40.0 * 40.0:
		var wait := _yield_entry(door, unit, approach, local, lane)
		if wait != Vector2.INF: return wait
	if side * (local.y - approach.y) > 4.0 or not _aligned_for_entry(local.x, approach.x, lane):
		return door.to_global(approach)
	if not _open_passage(door, unit):
		return Vector2.INF if door.is_gripped() else door.to_global(approach)
	return door.to_global(Vector2(lane, -side * DOOR_STANDOFF))

func _route_to(target: Vector2) -> void:
	_route.clear()
	for crossing in _door_path(_carrier.global_position, target):
		_crossing(crossing[0], crossing[1])
	_route.append({"at": target})

# The corridor outside the tool room turns immediately past the door.
func _passage_x(door: Node2D) -> float:
	if _factory_shift and door == cell: return 6.0
	if _outer_door.has(door): return 0.0
	return -3.0

func _inside_side(door:Node2D)->float:
	if door == _branch_exit: return -1.0
	if not door.has_meta(&"room"):return -1.0
	return _floor_plan.room_side(door)

func _crossing(door: Node2D, direction: float) -> void:
	# Store the crossing direction. Resolve swing clearance when approaching, including saved routes.
	var x := _passage_x(door)
	_route.append({"at": door.to_global(Vector2(x, -DOOR_STANDOFF * direction)), "door": door})
	_route.append({"at": door.to_global(Vector2(x, DOOR_STANDOFF * direction))})

func _recharge_for_custody() -> void:
	# Arrival uses the new alert after capture. Earlier top-ups must not prefill it.
	actor.recharge_motors(false, maxi(50, alert.value))

func finish_iron_grip() -> void:
	if try_iron_escort(true): return
	# A completed grip is a capture even at full stamina. Skip the exhaustion-only dispatch.
	var box := _nearest_box(actor.global_position)
	if not box and security.make_space_for_box():
		box = _spawn(Patrol.Kind.BOX)
		box.reinforcement = true
	if box:
		_start_escort(box)
	else:
		iron_unit.release()

func try_iron_escort(direct_hit := false) -> bool:
	if mod_option("no_custody") or mod_stationary() or mod_ignoring(): return false
	if alert.value < IRON_ESCORT_ALERT: return false
	if not iron_unit or iron_unit.health <= 0 or iron_unit.down_left > 0 or iron_unit.is_queued_for_deletion():
		return false
	if not direct_hit:
		var view: Rect2 = $"../Sight".view()
		var margin := view.size * IRON_ESCORT_INSET
		if not Rect2(view.position + margin, view.size - 2.0 * margin).has_point(iron_unit.global_position):
			return false
	var pickup: Vector2 = iron_unit.pickup_point(actor.global_position)
	if not pickup.is_finite(): return false
	iron_unit.release()
	_start_escort(iron_unit, pickup)
	return true

func _start_escort(unit: Patrol, pickup := Vector2.INF) -> void:
	if mod_option("no_custody") or mod_stationary() or mod_ignoring():
		if unit.iron: unit.release()
		unit.disengage()
		return
	field.reset()
	# A direct escort supersedes the box request queued by stamina depletion.
	_pending_defeat.clear()
	_recovering = true
	actor.interrupt_for_defeat()
	_recharge_for_custody()
	_summon_left = 0.0
	_dispatch = null
	_visitor = null
	_visit_phase(Visit.ARRIVING)
	_handover_left = 0.0
	for enemy: Patrol in units:
		enemy.disengage()
	attach_carrier(unit)
	unit.mode = Patrol.Mode.ESCORT
	unit.status_changed.emit()
	_stage = Transfer.COLLECT
	_route_to(pickup if pickup.is_finite() else actor.global_position)
	_say(unit, "目标已确认，准备押送。", 1.8, true)

func attach_carrier(unit: Patrol) -> void:
	actor.being_escorted = true
	_carrier = unit
	unit.add_collision_exception_with(actor)
	actor.add_collision_exception_with(unit)
	for other: Patrol in units:
		if other != unit:
			unit.add_collision_exception_with(other)

# Legacy saves may have a passenger or waypoints on the far side of a new barrier.
func restore_iron_escort(saved_position: Vector2) -> void:
	if _stage not in [Transfer.COLLECT,Transfer.RETURN_PLAYER]: return
	var lanes = iron_unit.lanes
	# A new collection route can end at the mouth while the passenger is still inside.
	var diverted: bool = lanes.mouth(saved_position).is_finite() or (_stage == Transfer.RETURN_PLAYER and lanes.mouth(actor.global_position).is_finite())
	if not diverted and not _route.any(func(step): return lanes.mouth(step.at).is_finite()): return
	if diverted:
		actor.global_position = iron_unit.global_position
	_trail.clear()
	if _stage == Transfer.COLLECT:
		_route_to(actor.global_position)
	else:
		_trail = PackedVector2Array([actor.global_position,iron_unit.global_position])
		_route_to(_route.back().at)

func _advance_escort(delta: float) -> void:
	if _carrier.mode != Patrol.Mode.ESCORT:
		_finish_escort()
		return
	if _handover_left > 0.0:
		_handover_left = maxf(0.0, _handover_left - delta)
		if _handover_left > 0.00001:
			return
	if _stage == Transfer.FITTING:
		_advance_fitting()
		return
	var waypoint: Dictionary = _route[0]
	var at: Vector2 = waypoint.at
	var end := _route.size() == 1
	var pickup := end and _stage == Transfer.COLLECT
	var from_lane: bool = pickup and _carrier.iron and iron_unit.lanes.mouth(actor.global_position).is_finite()
	if pickup and not from_lane:
		at = actor.global_position
	var door: Node2D = waypoint.get("door")
	if door is HingedDoor:
		at = door.to_global(_door_approach(door, _carrier, signf(door.to_local(at).y)))
	_carrier.move_toward_point(at, delta, ESCORT_SPEED)
	if _stage == Transfer.RETURN_PLAYER:
		_tow_actor(delta)
	if pickup:
		var reach := _carrier.attack_radius if from_lane else Patrol.BOX_REACH
		if _carrier.global_position.distance_to(actor.global_position) > reach or not _carrier.has_line_to(actor.global_position):
			if from_lane and _carrier.global_position.distance_to(at) < 1.0:
				_finish_escort()
				call_box()
			return
	elif _carrier.global_position.distance_to(at) > (3.0 if end else 8.0):
		return
	if door:
		var before := actor.global_position
		var opened := _open_passage(door, _carrier, true)
		# The swinging leaf can move its passenger as it opens.
		if is_towing() and not actor.global_position.is_equal_approx(before):
			_tow_actor(0.0)
		if not opened:
			return
	if not end:
		_route.pop_front()
		return
	match _stage:
		Transfer.COLLECT:
			_stage = Transfer.RETURN_PLAYER
			_carrier.show_contact(true)
			var pose := actor.landing_pose(Actor.Posture.SUPINE)
			if pose.origin != Vector2.INF:
				actor.marker.global_rotation = pose.get_rotation()
				actor.apply_fitted_posture(Actor.Posture.SUPINE, pose.origin)
			_trail = PackedVector2Array([actor.global_position, _carrier.global_position])
			_tow_actor(0.0)
			actor.action_reported.emit(_carrier.title + ("正将你带回工具间" if _factory_shift else "正将你带回牢房"), &"enemy")
			# Stay beside the player so each fitting pulse is visible.
			var handover := _return_point.move_toward(destination_door.global_position, 17.0) if _factory_shift else _return_point
			_route_to(handover)
		Transfer.RETURN_PLAYER:
			_trail.clear()
			queue_redraw()
			actor.velocity = Vector2.ZERO
			actor.clear_bed_contact()
			bed.on_surface = not _factory_shift
			actor.apply_fitted_posture(Actor.Posture.SUPINE, _return_point)
			_carrier.rotation = _carrier.global_position.angle_to_point(_return_point)
			if _factory_shift:
				_opened_safes.clear()
				get_parent().reset_after_custody()
				if decoy:
					_dismiss_decoy()
			# Arrival commits the capture exactly once, before choosing the new tier's gear.
			_stage = Transfer.FITTING
			field.reset()
			var notice := change_alert(mod_option("custody_delta", 10), mod_option("custody_delta", 10) < 0)
			actor.action_reported.emit("已被捕获 · " + notice, &"enemy")
			actor.body.refill_beads()
			_recharge_for_custody()
			if Terms.rank("k9_mode"):
				_fitting_slots = Alert.K9.custody_slots(actor.body,_custody_rules(),rng,_carrier.iron)
			else:
				if _carrier.iron: actor.body.fit_iron_suit()
				_fitting_slots = _custody_rules().uniform_slots(actor.body, rng, true)
			_handover_left = FIT_INTERVAL

		Transfer.LEAVE_CELL:
			if destination_door.secure_after_escort(actor):
				if _factory_shift: _radio.say(_carrier, "房门已锁，返回巡逻。", 2.0)
				actor.action_reported.emit(_carrier.title + ("已锁上工具间的门" if _factory_shift else "已锁上牢门"), &"enemy")
				_finish_escort()

func _advance_fitting() -> void:
	if not _fitting_slots.is_empty():
		_custody_rules().fit_uniform_piece(actor.body, _fitting_slots.pop_front(), rng)
		_carrier.show_contact(true)
		_handover_left = FIT_INTERVAL
		return
	_record_custody()
	if _factory_shift and ToolMode.allows_panel(): get_parent().mod_retain_end()
	_stage = Transfer.LEAVE_CELL
	_route_to(destination_door.to_global(Vector2(_passage_x(destination_door), -_inside_side(destination_door)*36)))
	if _factory_shift:
		_handover_left = 1.0
		_say(_carrier, "收押完毕，准备封门。")

func _tow_actor(delta: float) -> void:
	var here := _carrier.global_position
	var start := actor.global_position
	var length_limit := Patrol.BOX_REACH
	if delta > 0.0:
		var motion := actor.tethered_motion(delta)
		if not motion.is_zero_approx():
			var destination := here + (start + motion - here).limit_length(length_limit)
			actor.move_and_collide(destination - start)
	_trail[0] = actor.global_position
	if not here.is_equal_approx(_trail[-1]):
		_trail.append(here)
	# In a clear passage slack runs straight. At a turn, pull along the box's path.
	if _trail.size() > 2 and not actor.test_move(actor.global_transform, here - actor.global_position):
		_trail = PackedVector2Array([actor.global_position, here])
	var left := length_limit
	for i in range(_trail.size() - 1, 0, -1):
		var length := _trail[i].distance_to(_trail[i - 1])
		if length >= left:
			actor.global_position = _trail[i].move_toward(_trail[i - 1], left)
			_trail = _trail.slice(i - 1)
			_trail[0] = actor.global_position
			break
		left -= length
	if delta > 0.0:
		actor.velocity = (actor.global_position - start) / delta
	actor.sync_bed_contact()
	queue_redraw()

func _draw() -> void:
	if actor.steering_decoy:
		draw_arc(to_local(actor.global_position),CONTROL_RANGE,0,TAU,112,Color("#9eeaff85"),0.6,true)
	if _visitor and _visitor.visible and _visit == Visit.SCANNING:
		var subject: Node2D = decoy if _scan_decoy else actor
		if is_instance_valid(subject):
			var at := to_local(subject.global_position)
			var progress := clampf(_visit_time / SCAN_SECONDS, 0.0, 1.0)
			var radius := 13.0
			var dy := (progress * 2.0 - 1.0) * radius
			var dx := sqrt(maxf(0.0, radius * radius - dy * dy))
			draw_circle(at, radius, Color("#43efdd24"))
			draw_arc(at, radius, -PI/2, -PI/2 + TAU * progress, 48, Color("#9afff0"), 0.7, true)
			draw_line(at+Vector2(-dx,dy),at+Vector2(dx,dy),Color("#c3fff5"),0.65,true)
	if not is_towing() or _trail.size() < 2:
		return
	var rope := PackedVector2Array()
	var collar := actor.global_position + Vector2.UP.rotated(actor.marker.global_rotation) * 3.0
	rope.append(to_local(collar))
	for i in range(1, _trail.size() - 1):
		rope.append(to_local(_trail[i]))
	var reel := _carrier.global_position.move_toward(_trail[-2], _carrier.hull_radius * 0.8)
	if rope.size() == 1:
		var span := reel - collar
		var slack := clampf(1.0 - actor.global_position.distance_to(_carrier.global_position) / Patrol.BOX_REACH, 0.0, 1.0)
		rope.append(to_local(collar.lerp(reel, 0.5) + span.orthogonal().normalized() * 2.8 * slack))
	rope.append(to_local(reel))
	draw_polyline(rope, Color("#302822"), 1.9, true)
	draw_polyline(rope, Color("#e5bc80"), 0.85, true)
	draw_circle(rope[0], 1.4, Color("#efe2ba"), false, 0.65, true)

func _finish_escort() -> void:
	if _stage == Transfer.FITTING:
		_record_custody()
		_fitting_slots.clear()
	if _factory_shift and ToolMode.allows_panel(): get_parent().mod_retain_end()
	if actor.invisible_left <= 0.0:
		_carrier.remove_collision_exception_with(actor)
		actor.remove_collision_exception_with(_carrier)
	for other: Patrol in units:
		if other != _carrier:
			_carrier.remove_collision_exception_with(other)
	_carrier.disengage()
	if _carrier.reinforcement and _stage in [Transfer.FITTING,Transfer.LEAVE_CELL]:
		security.retire(_carrier)
	_carrier = null
	_escort_passages.clear()
	_handover_left = 0.0
	actor.being_escorted = false
	actor.velocity = Vector2.ZERO
	_route.clear()
	_trail.clear()
	queue_redraw()
