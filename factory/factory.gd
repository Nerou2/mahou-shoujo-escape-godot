extends Node2D

signal hold_notice_changed(message: String)
signal mana_absorption_started
signal spell_aim_changed(previous, current)

const Playfield := preload("res://factory/playfield.gd")
const Pickup := preload("res://factory/item_pickup.gd")
const GroundPickup := preload("res://factory/ground_pickup.gd")
const WallVent := preload("res://factory/wall_vent.gd")
const FieldSupplies := preload("res://factory/field_supplies.gd")
const WallCrevice := preload("res://factory/wall_crevice.gd")
const Openable := preload("res://factory/openable.gd")
const AccessDoor := preload("res://factory/access_door.gd")
const HingedDoor := preload("res://factory/hinged_door.gd")
const FloorPlan := preload("res://factory/floor.gd")
const Patrol := preload("res://factory/patrol.gd")
const ManaSpring := preload("res://factory/mana_spring.gd")
const MagicBolt := preload("res://factory/magic_bolt.gd")
const CaptureArm := preload("res://factory/capture_arm.gd")
var capture_arms: Array[CaptureArm] = []
var arm_memory := {}
const LineTraps := preload("res://factory/line_traps.gd")
var lines: LineTraps
var line_memory := {}
const ShockCapsule := preload("res://items/shock_capsule.gd")
const Catalog := preload("res://items/catalog.gd")
@onready var area_aim := preload("res://factory/area_aim.gd").new()
@onready var throw_button: Button = $Overlay/Location/InventoryBar.throw_button
var _aim_screen := Vector2.INF
var _aim_finger := -1
const INFO_RANGE := 20.0
enum Detail { BED, WALL, DOOR, OPEN_DOOR, LOCKER, OPEN_LOCKER, KNOB, CREVICE, READER, DRONE, BOX, RACK, CRATE }
const BED_INFO := ["单人床", "仰躺时体力恢复 +75%\n床上挣扎、滑脱体力消耗 −30%", Detail.BED]
const WALL_INFO := ["牢房墙壁", "", Detail.WALL]
const DOOR_DETAILS := [
	"双面把手",
	"已打开",
]
const LOCKER_INFO := ["储物柜", "左上把手", Detail.LOCKER, "转门"]
const OPEN_LOCKER_INFO := ["储物柜", "已打开 · 空", Detail.OPEN_LOCKER, "转门"]
const Actor := preload("res://player/player.gd")

@onready var camera: Camera2D = $Player/Camera
@onready var player: Actor = $Player
@onready var spell_fx := preload("res://factory/spell_fx.gd").new()
@onready var exit_gate: AccessDoor = $Doors/Exit
@onready var cell_gate: Openable = $Doors/CellOne
@onready var locker = get_node_or_null("Equipment/CellOneLocker")
@onready var bed: Actor.Bed = $Equipment/CellOneBed
var ducts: Array[WallVent] = []
var crevices: Array[WallCrevice] = []
@onready var perception = $Perception
var openables: Array[Openable] = []
var pickups: Array[Pickup] = []
var _item_area := Rect2()
var _near_pickups: Array[Pickup] = []
var pickup_choices: Array[Pickup] = []
var _chosen_pickup: Pickup
var _near_springs: Array[ManaSpring] = []
const DOOR_SPEED_FACTOR := 0.50
const DIFFICULT_GRIP_SPEED := 0.25
const HOLD_BASE := 3.0
const HOLD_PER_BINDING := 1.0
const INTERACT_WINDOW := 0.14
var _approach_left := 0.0
var aimed_spell: Actor.Spell:
	set(next):
		if aimed_spell == next: return
		var previous := aimed_spell
		aimed_spell = next
		if next:
			player.clear_bolt_press()
			throw_button.button_pressed = false
		_reset_preview()
		spell_aim_changed.emit(previous, next)
var channel: ManaSpring:
	set(next):
		channel = next
		spell_fx.set_spring(next)
var run_seconds := 0.0
@onready var mana_springs := $ManaSprings.get_children()
var hold_target: Node2D:
	set(next):
		hold_target = next
		player.steady_interaction(next != null)
# A list click starts a timed interaction without a physical button to hold.
var _hold_source: StringName = &""
var _hold_requires_press := false
var _hold_finger := -1
var _hold_slot := -1
var _hold_relocates := false
var _nudging := false
var _hold_item: Actor.Item
var _held_seconds := 0.0
var _mouse_drag := Vector2.ZERO
const POINTER_HOLD_TIME := 0.18
const POINTER_DRAG_PIXELS := 6.0
const TouchSticks := preload("res://factory/touch_sticks.gd")
@onready var walk_stick := TouchSticks.new(TouchSticks.Mode.MOVE)
var _tap_detail := -1
var _tap_screen := Vector2.ZERO
var _tap_time := 0.0
var _camera_follow_started := false
var _shot_kick: Tween
const PickTrial = preload("res://factory/lockpick_trial.gd")
var door_names: Dictionary
var cell_bounds := Rect2(FloorPlan.START_CELL.position * FloorPlan.CELL, FloorPlan.START_CELL.size * FloorPlan.CELL)
var cell_walls: Array[Rect2] = []

func _ready() -> void:
	$Overlay.add_child(walk_stick)
	add_child(area_aim)
	throw_button.toggled.connect(_on_throw_toggled)
	$InputDevice.changed.connect(_sync_throw_button)
	player.inventory.changed.connect(_sync_throw_button)
	# Inventory shortcuts can consume the key before field input sees it.
	player.inventory.changed.connect(func(): _approach_left = 0.0)
	_sync_throw_button()
	walk_stick.changed.connect(func(axis: Vector2): player.set_touch_axis(axis, walk_stick.sprinting))
	player.actions_interrupted.connect(_interrupt_actions)
	player.vibration_started.connect(_flash_vibration)
	player.techniques.strike.connect(_melee_strike)
	if player.techniques.gun_rank == Actor.Techniques.Firearm.SNIPER:
		add_child(preload("res://factory/sniper_sight.gd").new())
	player.bolt_fired.connect(_launch_bolt)
	player.scene_aim_point = _area_point
	player.scene_bolt_selection = _selected_bolt_target
	for unit: Patrol in $Patrols.get_children():
		unit.status_changed.connect(_patrol_changed.bind(unit))
	player.bed = bed
	player.escape.find_installation = nearby_crevice
	player.escape.telekinesis = preload("res://factory/telekinesis.gd").new(perception)
	openables.assign($Doors.get_children())
	if locker:
		openables.append(locker)
		locker.open_changed.connect(_container_changed.bind(locker))
	player.corner_sources.append(bed)
	_register_contact_sources()
	player.scene_lock_in_reach = spell_lock_in_reach
	player.scene_lock_metres = _visible_lock_metres
	player.dazzle_cast.connect(_dazzle)
	player.burst_at.connect(_burst)
	add_child(spell_fx)
	spell_fx.bind(player)
	if locker: pickups.append(locker.shelf)
	for fixture in $Equipment.get_children():
		if fixture is WallCrevice:
			_register_crevice(fixture)
	for ground: GroundPickup in $GroundItems.get_children():
		ground.stock(ground.initial_item, player.support_height_at)
		_register_ground(ground)
	player.item_to_ground.connect(_drop_item)
	player.knife_conjured.connect(_drop_item.bind(true, Vector2.INF, Vector2.ZERO, true))
	player.fall_item_dropped.connect(_drop_item.bind(false, Vector2.INF, Vector2.ZERO, true))
	player.posture_changed.connect(_cancel_hold.unbind(1))
	process_physics_priority = 2
	door_names = {cell_gate: "牢门", $Doors/Storage: "储物室门", $Doors/Exit: "出口大门"}
	player.spell_cast.connect(perception.on_spell_cast)
	player.spell_cast.connect(func(_spell, result, _method):
		if result == Actor.Spell.Result.STARTED:
			_cancel_aim()
			_cancel_hold()
	)
	player.door_resistance = _motion_factor
	player.motion_requested.connect(_push_doors)
	for fixture in openables:
		fixture.lock_changed.connect(perception.survey_changed.emit)
		if fixture != exit_gate:
			fixture.open_changed.connect(_report_open.bind(fixture))
			fixture.panel_moved.connect(_report_closed.bind(fixture))
	for wall: Rect2 in $Floor.walls:
		if wall.intersects(cell_bounds):
			cell_walls.append(wall)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()

func _fit_camera() -> void:
	var viewport_size := get_viewport_rect().size
	var field := Playfield.rect(viewport_size)
	camera.zoom = Vector2.ONE * (field.size.y / Playfield.ROOM_VIEW_HEIGHT)
	var bounds: Rect2i = $Floor.view_bounds()
	camera.limit_left = bounds.position.x
	camera.limit_top = bounds.position.y
	camera.limit_right = ceili(bounds.end.x + (viewport_size.x - field.end.x) / camera.zoom.x)
	camera.limit_bottom = ceili(bounds.end.y + Playfield.DOCK / camera.zoom.y)
	camera.position = Playfield.camera_bias(viewport_size, camera.zoom)
	if _camera_follow_started:
		camera.force_update_scroll()
		return
	# Frame the starting room before following the player.
	camera.offset = Vector2.ZERO
	var cell_center := cell_bounds.get_center()
	camera.align()
	camera.reset_smoothing()
	camera.force_update_scroll()
	camera.offset = (get_canvas_transform() * cell_center - field.get_center()) / camera.zoom
	camera.force_update_scroll()

func _selected_bolt_target() -> Patrol:
	return perception.enemy_at(perception.selected) if player.body.trait_of("blinded") == 0 else null

func _launch_bolt(direction: Vector2, subject: Node2D, charge: float, damage: int) -> void:
	var bolt := MagicBolt.new()
	bolt.direction = direction
	if player.body.trait_of("blinded") == 0 and player.bolt_aim.is_zero_approx():
		# Resolve the current selection on release, including casts from the HUD.
		bolt.target = _selected_bolt_target()
		if not bolt.target and subject is Patrol and subject.health > 0 and not subject.is_queued_for_deletion():
			bolt.target = subject
	bolt.charge = charge
	bolt.damage = damage
	add_child(bolt)
	var tip := Actor.Footprint.arrow_base(Actor.BODY_PROPORTIONS[player.posture]) + Actor.Footprint.ARROW_SHAPE[0]
	var muzzle := player.marker.to_global(tip)
	if not player.bolt_aim.is_zero_approx():
		muzzle = player.marker.global_position + direction*tip.length()
	if player.capture_arm:
		bolt.target = null
		var start := player.marker.global_position
		bolt.direction = start.direction_to(player.capture_arm.global_position)
		muzzle = start + bolt.direction*tip.length()
	bolt.launch(player, $Sight, muzzle)

func _patrol_changed(unit: Patrol) -> void:
	if perception.selected >= 0 and perception.findings[perception.selected].key == unit:
		perception.survey_changed.emit()

func firearm_direction(origin: Vector2, facing: Vector2) -> Vector2:
	var unit = perception.enemy_at(perception.selected)
	if unit and player.body.trait_of("blinded") == 0 and $Sight.can_see(unit.global_position,false,true) and not origin.is_equal_approx(unit.global_position):
		return origin.direction_to(unit.global_position)
	return facing

func _melee_strike(move: Actor.Techniques.Move, direction: Vector2, reach: float, heights: int, damage: int) -> void:
	var origin := player.marker.global_position
	var moves := player.techniques
	if move == Actor.Techniques.Move.PUNCH and moves.gun_rank:
		var shot := MagicBolt.new()
		shot.gun_rank = moves.gun_rank
		shot.direction = firearm_direction(origin,direction)
		shot.damage = damage
		if moves.gun_rank == moves.Firearm.RIFLE:
			shot.direction = shot.direction.rotated(deg_to_rad(moves.Firearm.SPRAY[moves.burst_index]))
		moves.swing_angle = Vector2.UP.angle_to(shot.direction)
		if _camera_follow_started:
			if _shot_kick: _shot_kick.kill()
			camera.offset = -shot.direction * moves.Firearm.RECOIL[moves.gun_rank]
			_shot_kick = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if moves.gun_rank == moves.Firearm.SNIPER:
				_shot_kick.tween_property(camera,"offset",shot.direction * 0.8,0.14).set_trans(Tween.TRANS_QUAD)
				_shot_kick.tween_property(camera,"offset",Vector2.ZERO,0.19).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			else:
				_shot_kick.tween_property(camera,"offset",Vector2.ZERO,0.1 + moves.Firearm.RECOIL[moves.gun_rank] * 0.04)
		add_child(shot)
		shot.launch(player,$Sight,origin + shot.direction * 12.0)
		return
	if move == Actor.Techniques.Move.PUNCH and moves.swing_ranged:
		var wave := MagicBolt.new()
		wave.direction = direction
		wave.damage = damage
		add_child(wave)
		wave.launch_wave(player,$Sight,moves.swing_strong)
		return
	if strike_nearest(player,move,direction,reach,heights,damage): return
	if move == Actor.Techniques.Move.KICK and not ducts.is_empty():
		var ray := PhysicsRayQueryParameters2D.create(origin, origin + direction * reach, 1, [player.get_rid()])
		ray.hit_from_inside = true
		var hit := player.get_world_2d().direct_space_state.intersect_ray(ray)
		if hit.get("collider") != $Floor:
			return
		for vent in ducts:
			if vent.kick(hit.position, direction):
				moves.confirm_hit(hit.position)
				if vent.opened:
					player.emit_noise(Actor.NoiseCue.VENT, vent.global_position)
				perception.survey_changed.emit()
				var message := "你踢掉了通风口格栅" if vent.opened else "通风口 · 飞踢 %d/%d" % [vent.hits, vent.REQUIRED_KICKS]
				player.action_reported.emit(message, &"open")
				break

static func strike_nearest(attacker: Actor, move: Actor.Techniques.Move, direction: Vector2, reach: float, heights: int, damage: int) -> bool:
	var origin := attacker.marker.global_position
	var moves := attacker.techniques
	# Reacquire on each swing, including held punches. Measure reach to the near rim.
	var nearest: PhysicsBody2D
	var best := INF
	var aim := direction
	for unit: PhysicsBody2D in attacker.get_tree().get_nodes_in_group(&"melee_targets"):
		if unit.is_queued_for_deletion() or unit.health <= 0 or (unit.heights & heights) == 0:
			continue
		var offset := unit.global_position - origin
		var entry := maxf(0.0, offset.length() - unit.hull_radius)
		if entry > reach or entry > best:
			continue
		var toward := direction if offset.is_zero_approx() else offset.normalized()
		if move == Actor.Techniques.Move.KICK:
			if toward.dot(direction) < -0.00001:
				continue
		elif attacker.body.trait_of("arm_bound") > 0 and not attacker.environment_contact(&"hand", origin + toward * entry, unit.heights & heights):
			continue
		if entry == best and toward.dot(direction) <= aim.dot(direction):
			continue
		var ray := PhysicsRayQueryParameters2D.create(origin, origin + toward * maxf(0.01, entry), 1, [attacker.get_rid(), unit.get_rid()])
		ray.hit_from_inside = true
		if attacker.get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			best = entry
			aim = toward
			nearest = unit
	if nearest:
		# Keep the movement heading and posture footprint independent from the attack.
		attacker.techniques.swing_angle = Vector2.UP.angle_to(aim)
		var kick := move == Actor.Techniques.Move.KICK
		if kick and nearest is Patrol and attacker.posture == Actor.Posture.STANDING:
			nearest.take_hit(damage, true, moves.STANDING_KICK_STUN)
		elif kick and nearest is Patrol and attacker.posture == Actor.Posture.SITTING:
			nearest.take_hit(damage, true, Patrol.DOWN_SECONDS, Patrol.HitSource.FIXED_DIRECT)
		else:
			nearest.take_hit(damage, kick)
		moves.confirm_hit(origin + aim * best)
		if nearest is Patrol and move == Actor.Techniques.Move.PUNCH and moves.wave_rank >= 2:
			nearest.push_back(aim * moves.PUSH_DISTANCE * (2.0 if moves.swing_strong else 1.0))
	return nearest != null

func lock_visible(target: Node2D) -> bool:
	return target is Openable and not target is AccessDoor and target in openables and target.is_visible_in_tree() \
			and not target.is_queued_for_deletion() and target.allows_magic and target.has_lock \
			and player.body.trait_of("blinded") == 0 and $Sight.can_see(target.handle_toward(player.global_position), false, true)

func _visible_lock_metres(target: Node2D) -> float:
	if not lock_visible(target): return -1.0
	return player.global_position.distance_to(target.handle_toward(player.global_position)) / Patrol.UNITS_PER_METRE

func spell_reach(spell: Actor.Spell) -> float:
	return spell.reach * Patrol.UNITS_PER_METRE

func _dazzle() -> void:
	var origin := player.global_position
	var reach := spell_reach(Actor.Talents.DAZZLE)
	var hits := 0
	var immune := 0
	for unit: Patrol in $PatrolEncounter.enemies:
		if unit.health <= 0 or unit.is_queued_for_deletion(): continue
		if unit.global_position.distance_to(origin) > reach: continue
		if not $RoomSight.clear_between(origin, unit.global_position): continue
		if unit.dazzle(): hits += 1
		else: immune += 1
	spell_fx.flash(Actor.Spell.Effect.DAZZLE, origin, reach)
	var result := "击晕 %d 个目标" % hits if hits else ""
	if immune: result += (" · " if hits else "") + "%d 个目标免疫" % immune
	player.report_action("耀光 · " + (result if result else "未命中"), &"info", Actor.Talents.DAZZLE)

func _burst_reaches(point: Vector2, target: Vector2) -> bool:
	return point.distance_to(target) <= spell_reach(Actor.Talents.BURST) and $RoomSight.clear_between(point,target)

func _burst(point: Vector2) -> void:
	for arm in capture_arms:
		if _burst_reaches(point,arm.global_position): arm.take_hit(Actor.Talents.BURST.damage)
	for unit: Patrol in $PatrolEncounter.enemies:
		if _burst_reaches(point,unit.global_position):
			unit.take_hit(Actor.Talents.BURST.damage, false, 0.0, Patrol.HitSource.AREA)
	spell_fx.flash(Actor.Spell.Effect.BURST, point, spell_reach(Actor.Talents.BURST))

func _held_capsule() -> ShockCapsule:
	var bag := player.inventory
	var slot := bag.selected
	if not Actor.Inventory.is_hand(slot) or not bag.slot_enabled(slot) or bag.handle_slot == slot:
		return null
	return bag.item_at(slot) as ShockCapsule

func _throw_allowed(at: Vector2) -> bool:
	if player.busy_for_action() or player.restraint_controls or player.transfer_destination >= 0 or hold_target or aimed_spell:
		return false
	return player.global_position.distance_to(at) <= ShockCapsule.THROW_REACH[player.body.trait_of("arm_bound")] and $Sight.can_see(at,false,true) and $RoomSight.clear_between(player.global_position,at)

func _sync_throw_button() -> void:
	throw_button.visible = $InputDevice.using_touch and _held_capsule() != null
	throw_button.button_pressed = false

func _on_throw_toggled(active: bool) -> void:
	if active and aimed_spell:
		aimed_spell = null
	_reset_preview()

func _reset_preview() -> void:
	_aim_screen = Vector2.INF
	_aim_finger = -1
	area_aim.hide()

func _cancel_aim() -> void:
	aimed_spell = null
	throw_button.button_pressed = false

func _area_point(screen: Vector2) -> Vector2:
	if not Playfield.rect(get_viewport_rect().size).has_point(screen) or (_aim_finger < 0 and get_viewport().gui_get_hovered_control()):
		return Vector2.INF
	return get_canvas_transform().affine_inverse() * screen

func _pointed_lock(at: Vector2) -> Openable:
	if not at.is_finite(): return null
	for door in openables:
		if not door.has_lock or not door.allows_magic: continue
		if (door.contains_pointer(at) or door.points_at_handle(at)) and (spell_lock_in_reach(door) or lock_visible(door)):
			return door
	return null

func _update_area_preview() -> void:
	if player.casting == Actor.Talents.BURST:
		area_aim.present(player.global_position, player.casting_location(), 0.0, spell_reach(player.casting), true, player.cast_progress)
		return
	var burst := aimed_spell == Actor.Talents.BURST
	var blink := aimed_spell == Actor.Talents.BLINK
	var projection := aimed_spell == Actor.Talents.DECOY
	var unlocking := aimed_spell == Actor.Talents.REMOTE
	var touch: bool = $InputDevice.using_touch
	var capsule := not aimed_spell and (not touch or throw_button.button_pressed) and _held_capsule() != null
	if not (burst or blink or projection or capsule or unlocking) or not is_processing_unhandled_input() or player.restraint_controls:
		area_aim.hide()
		return
	var at := _area_point(_aim_screen if touch else get_viewport().get_mouse_position())
	if unlocking:
		var door := _pointed_lock(at)
		if not door:
			area_aim.hide()
			return
		var cost := player.unlock_cost(aimed_spell,&"",door)
		area_aim.present(player.global_position,door.handle_toward(player.global_position),0.0,8.0,player.mana >= cost,-1.0,cost)
	elif projection:
		area_aim.present(player.global_position,at,$PatrolEncounter.PLACE_RANGE,9.0,$PatrolEncounter.decoy_allowed(at))
	elif blink:
		area_aim.present(player.global_position, at, spell_reach(aimed_spell), 9.0, player.blink_allowed.is_valid() and player.blink_allowed.call(at))
	elif burst:
		area_aim.present(player.global_position, at, 0.0, spell_reach(aimed_spell), at.is_finite() and $Sight.view().has_point(at))
	else:
		var reach: float = ShockCapsule.THROW_REACH[player.body.trait_of("arm_bound")]
		area_aim.present(player.global_position, at, reach, ShockCapsule.RADIUS, at.is_finite() and _throw_allowed(at))

func _finish_area_drag(event: InputEvent) -> void:
	var point := _area_point(event.position)
	_reset_preview()
	if event.canceled or not point.is_finite():
		_cancel_aim()
	elif throw_button.button_pressed:
		_throw_capsule(point)
	elif aimed_spell in [Actor.Talents.BURST, Actor.Talents.BLINK, Actor.Talents.DECOY, Actor.Talents.REMOTE]:
		_cast_at(point)

func _cast_at(at: Vector2) -> void:
	if aimed_spell == Actor.Talents.REMOTE:
		var door := _pointed_lock(at)
		if not door:
			_blocked(player.unlock_reason(Actor.LockBlock.BLINDFOLD) if player.body.trait_of("blinded") > 0 else "请选择视野内的锁")
			return
		if player.cast_spell(aimed_spell, &"", door) == Actor.Spell.Result.STARTED:
			aimed_spell = null
	elif aimed_spell in [Actor.Talents.BLINK,Actor.Talents.DECOY] or $Sight.view().has_point(at):
		player.cast_spell(aimed_spell, &"", null, &"", at)
		aimed_spell = null
	else:
		_blocked("目标不在视野内")

func _throw_capsule(at: Vector2) -> bool:
	var item := _held_capsule()
	if player.recovery_stage() < Actor.Recovery.ACTION:
		return _blocked(player.recovery_block(Actor.Recovery.ACTION))
	if not item or not _throw_allowed(at):
		var far: bool = player.global_position.distance_to(at) > ShockCapsule.THROW_REACH[player.body.trait_of("arm_bound")]
		player.report_action("超出投掷范围" if far else "无法向这里投掷", &"blocked", item)
		return false
	player.inventory.remove_at(player.inventory.selected)
	player.voluntary_action.emit()
	_launch_capsule(player.global_position, at)
	return true

func _launch_capsule(start: Vector2, at: Vector2, progress := 0.0) -> void:
	var flight := preload("res://factory/capsule_flight.gd").new()
	add_child(flight)
	flight.launch(Catalog.make(&"capsule").icon, start, at, _resolve_capsule.bind(at), progress)

func _resolve_capsule(at: Vector2) -> void:
	var count := 0
	for unit: Patrol in $PatrolEncounter.enemies:
		if unit.global_position.distance_to(at) <= ShockCapsule.RADIUS and $RoomSight.clear_between(at,unit.global_position):
			if unit.health > 0: count += 1
			unit.take_hit(0,true,ShockCapsule.SECONDS,Patrol.HitSource.AREA)
	var result := "击晕 %d 个目标" % count if count else "未命中"
	player.report_action("震荡弹 · " + result, &"info", Catalog.make(&"capsule"), result)

func spell_lock_in_reach(target: Node2D) -> bool:
	if not lock_in_reach(target) or target is AccessDoor or not target.allows_magic or not target.is_visible_in_tree() or not player.can_touch_lock():
		return false
	var side: int = target.handle_side_toward(player.global_position)
	var at: Vector2 = target.interaction_point(side)
	return (player.global_position - at).dot(target.face_normal()) * side > 0.0 \
			and player.reaches_height(Actor.Inventory.Slot.LEFT_HAND, Actor.Item.Height.MEDIUM, at)

func lock_in_reach(target: Node2D) -> bool:
	if not target is Openable or not target.has_lock or target.is_queued_for_deletion() or target not in openables:
		return false
	var point: Vector2 = target.handle_toward(player.global_position)
	return player.global_position.distance_to(point) <= Openable.HAND_REACH and $RoomSight.sees(point)

func _gripped_fixture() -> Openable:
	return player.grip_owner() as Openable

func _spring_in_reach(spring: ManaSpring) -> bool:
	return spring.reachable(player) and $RoomSight.sees(spring.global_position)

func _register_contact_sources() -> void:
	for fixture in openables:
		if fixture.has_handle and not fixture.round_knob:
			player.corner_sources.append(fixture)

func _local_openables() -> Array[Openable]:
	return openables

# Filter by position only. Preserve registration order for ties and check sight and reach live.
func _sync_nearby_items() -> void:
	if _item_area.has_point(player.global_position):
		return
	var area := Rect2(player.global_position, Vector2.ZERO).grow(96.0)
	var reach := area.grow(Actor.Footprint.CONTACT_REACH)
	_near_pickups.clear()
	for pickup in pickups:
		# Shelf reach is measured from the cabinet front, not the item's center.
		if (locker and pickup == locker.shelf) or reach.has_point(pickup.global_position):
			_near_pickups.append(pickup)
	var spring_area := area.grow(ManaSpring.REACH)
	_near_springs.clear()
	for spring: ManaSpring in mana_springs:
		if spring_area.has_point(spring.global_position):
			_near_springs.append(spring)
	# Derived stages finish placing springs after the base scene is ready.
	if is_node_ready():
		_item_area = area

func cycle_pickup_wheel(event: InputEventMouseButton, scope: Node2D = null) -> bool:
	if not event.pressed or event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return false
	return cycle_pickup(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1, scope)

func cycle_pickup(step := 1, scope: Node2D = null) -> bool:
	if hold_target or player.restraint_controls or player.movement_locked or aimed_spell or not is_processing_unhandled_input():
		return false
	var current := interaction_target()
	return _cycle_target(current, step, scope)

func _cycle_target(current: Node2D, step: int, scope: Node2D) -> bool:
	if scope and scope not in pickup_choices: return false
	if pickup_choices.size() < 2 or current not in pickup_choices:
		return false
	_chosen_pickup = pickup_choices[posmod(pickup_choices.find(current) + step, pickup_choices.size())]
	return true

func select_pickup(pickup: Pickup) -> void:
	interaction_target()
	if pickup in pickup_choices:
		_chosen_pickup = pickup

func interaction_target(pointer_world := Vector2.INF, precise := false) -> Node2D:
	if pointer_world == Vector2.INF:
		pickup_choices.clear()
	if player.locked or bed.transferring or player.posture_target >= 0:
		return null
	if pointer_world != Vector2.INF and not $RoomSight.sees(pointer_world):
		return null
	if is_instance_valid(hold_target):
		# Inventory actions have a progress strip, but no world interaction prompt.
		if hold_target is FieldSupplies: return null
		return hold_target if pointer_world == Vector2.INF or hold_target.contains_pointer(pointer_world) else null
	var gripped := _gripped_fixture()
	if gripped:
		return gripped
	# The action key stops absorption. A direct hit can switch to another action.
	if channel and pointer_world == Vector2.INF:
		return channel
	var nearest := _nearest_interaction(pointer_world, precise)
	if pointer_world == Vector2.INF:
		if _chosen_pickup not in pickup_choices:
			_chosen_pickup = null
		elif _chosen_pickup:
			return _chosen_pickup
	return nearest

func nearest_pickup(pointer_world: Vector2, precise: bool, remote := false) -> Pickup:
	var nearest: Pickup
	var distance := INF
	var pointing := pointer_world != Vector2.INF
	var origin := pointer_world if pointing else player.global_position
	for pickup: Pickup in (pickups if remote else _near_pickups):
		if pickup is WallCrevice and pointing and not remote:
			continue
		if pointing and not pickup.contains_pointer(pointer_world):
			continue
		if precise and locker and pickup == locker.shelf and not Rect2(pickup.global_position - Vector2(9,9), Vector2(18,18)).has_point(pointer_world):
			continue
		var d := origin.distance_squared_to(pickup.global_position)
		if remote:
			if not pickup.item or pickup.concealed() or (pickup is GroundPickup and not pickup.settled):
				continue
			if pickup.is_queued_for_deletion() or not $Sight.can_see(pickup.interaction_point(), false, true):
				continue
		else:
			if pickup is GroundPickup:
				var reach := player.global_position.distance_squared_to(pickup.global_position) if pointing else d
				if reach > GroundPickup.REACH ** 2 or not pickup.is_visible_in_tree() or pickup.is_queued_for_deletion():
					continue
			elif not pickup.item and d >= distance:
				continue
			if not pickup.reachable(player) or not $RoomSight.sees(pickup.interaction_point()):
				continue
		if pickup.item and not pointing:
			pickup_choices.append(pickup)
		# At the same pixel, respect the row selected in the pile.
		if d < distance or (pointing and d == distance and pickup == _chosen_pickup):
			nearest = pickup
			distance = d
	return nearest

# Stage-specific candidates share input, visibility and active interaction priority.
func _nearest_interaction(pointer_world: Vector2, precise: bool) -> Node2D:
	_sync_nearby_items()
	var stage := player.recovery_stage()
	var nearest: Node2D = nearest_pickup(pointer_world, precise) if stage >= Actor.Recovery.ACTION else null
	var origin := player.global_position if pointer_world == Vector2.INF else pointer_world
	var distance := origin.distance_squared_to(nearest.global_position) if nearest else INF
	# Keep a reachable pile selectable next to an empty socket or a mana spring.
	if pointer_world == Vector2.INF and pickup_choices.size() > 1:
		if nearest not in pickup_choices:
			return pickup_choices[0]
		return nearest
	# Resolve the smaller hit area first. Keep the exposed rim of the spring usable.
	if pointer_world != Vector2.INF and nearest is GroundPickup:
		return nearest
	if stage < Actor.Recovery.CRAWL: return null
	for spring in _near_springs:
		var reach := origin.distance_squared_to(spring.global_position)
		if reach >= distance:
			continue
		if pointer_world != Vector2.INF and not spring.contains_pointer(pointer_world):
			continue
		if nearest is GroundPickup and spring.contains_pointer(nearest.global_position):
			continue
		if _spring_in_reach(spring):
			nearest = spring
			distance = reach
	if nearest:
		return nearest
	return _nearest_openable(pointer_world, precise) if stage >= Actor.Recovery.ACTION else null

func _nearest_openable(pointer_world: Vector2, precise: bool) -> Openable:
	var nearest: Openable
	var distance := INF
	for fixture in _local_openables():
		if pointer_world != Vector2.INF and not fixture.contains_pointer(pointer_world):
			continue
		if precise and not fixture.points_at_handle(pointer_world):
			continue
		var reach: float
		if fixture.has_lock:
			if not lock_in_reach(fixture):
				continue
			reach = player.global_position.distance_to(fixture.handle_toward(player.global_position))
		else:
			reach = fixture.reach_distance(player)
			if not is_finite(reach) or (pointer_world == Vector2.INF and reach >= distance) or not $RoomSight.sees(fixture.handle_toward(player.global_position)):
				continue
		if pointer_world != Vector2.INF:
			reach = pointer_world.distance_to(fixture.handle_toward(pointer_world))
		if reach < distance:
			nearest = fixture
			distance = reach
	return nearest

func _door_info(door: Openable) -> Array:
	if door is AccessDoor:
		if door.automatic_at(player.global_position):
			return [door_names[door], "靠近门口，门会自动打开。", Detail.OPEN_DOOR if door.opened else Detail.DOOR, "自动门"]
		var hint := "进门刷卡 · 出门自动开启" if door.room_side else "需基地大门钥匙卡"
		return [door_names[door], hint, Detail.OPEN_DOOR if door.opened else Detail.DOOR, "刷卡门"]
	var status := "已上锁 · " if door.has_lock else ""
	if door is HingedDoor:
		if door.breached: return [door_names[door], "门板已损坏", Detail.OPEN_DOOR, "转门"]
		var state := "已打开" if door.opened else "向走廊开 · 右侧铰链"
		return [door_names[door], status + state, Detail.KNOB, "转门"]
	var i := int(door.opened)
	return [door_names[door], status + DOOR_DETAILS[i], Detail.OPEN_DOOR if door.opened else Detail.DOOR, "推拉门"]

func _register_crevice(site: WallCrevice) -> void:
	crevices.append(site)
	pickups.append(site)
	site.dislodged.connect(_drop_from_crevice.bind(site))
	site.contents_changed.connect(perception.item_placed.bind(site))

func _drop_from_crevice(item: Actor.Item, source: WallCrevice) -> void:
	_drop_item(item, false, source.global_position, source.inward)

func nearby_crevice() -> WallCrevice:
	var closest: WallCrevice
	var best := INFO_RANGE
	for site in crevices:
		if site.in_range(player, best) and $RoomSight.sees(site.global_position):
			closest = site
			best = player.global_position.distance_to(site.global_position)
	return closest

func crevice_for(subject: Variant) -> WallCrevice:
	if subject is WallCrevice:
		return subject
	return null

func describe_fixture(subject: Variant, inspect_contents := true) -> Array:
	if subject is StringName:
		for area in perception.AREAS:
			if subject==area[0]:return [area[2],area[3],-1]
	if subject is WallVent:
		return subject.detail($Overlay/Location.input_device.using_gamepad)
	if subject is ManaSpring:
		return [subject.title(),"剩余魔力 %d" % ceili(subject.remaining),subject.Wisp,"","res://pixel_top/models/mana-wisp.tscn"]
	if subject is Rect2:
		return WALL_INFO if subject in cell_walls else ["混凝土墙", WALL_INFO[1], Detail.WALL]
	if subject is Patrol:
		var cargo: Dictionary = perception.sensed_cargo(subject)
		var art = subject.unit_portrait() if subject.iron else [Detail.DRONE, Detail.BOX, preload("res://factory/art/restraint_turret.svg")][subject.kind]
		return [subject.title, subject.description()+cargo.summary, art,"",{"height":subject.heights,"cargo":cargo.items}]
	if subject is AccessDoor.Reader:
		if subject.get_parent().automatic_at(subject.global_position):
			return ["门禁读卡器", "无需刷卡，靠近即可通行。", Detail.READER]
		return ["门禁读卡器", "通行凭证　%s" % subject.get_parent().get_meta(&"card_label","大门钥匙卡"), Detail.READER,"",{"height":Actor.Item.Height.HIGH,"height_label":"感应高度"}]
	if subject == bed:
		return BED_INFO + ["",{"height":bed.CORNER_HEIGHT,"height_label":"床角高度"}]
	if subject is WallCrevice:
		return ["墙面裂隙", subject.description(inspect_contents or not subject.item or perception.sensed.has(subject.item)), Detail.CREVICE,"",{"height":subject.height}]
	if locker and subject == locker:
		if locker.has_lock:
			return ["储物柜", "已上锁 · " + LOCKER_INFO[1], Detail.LOCKER, "转门"]
		if locker.opened and locker.shelf.item:
			var item = locker.shelf.item
			return ["储物柜", "%s层 · %s" % [item.height_label(), item.display_name], Detail.OPEN_LOCKER, "转门"]
		return OPEN_LOCKER_INFO if locker.opened else LOCKER_INFO
	if subject in door_names:
		return _door_info(subject)
	if subject and subject == get_node_or_null("Equipment/StorageRack"):
		return ["零件架", "分格货架上放着线圈和无人机零件。", Detail.RACK]
	if subject and subject == get_node_or_null("Equipment/StorageCrate"):
		return ["货箱", "两道绑带扣住了运输箱的箱盖。", Detail.CRATE]
	if subject is Node and subject.is_in_group(&"survey_fixtures"):
		return [str(subject.get_meta(&"survey_title", subject.name)), str(subject.get_meta(&"survey_description", "")), -1]
	return []

func fixture_info(action_target: Node2D, with_install_hint := false) -> Array:
	var subject: Variant = _nearby_fixture(action_target)
	if action_target is Pickup and action_target.item:
		perception.observe(action_target.item)
	if subject == null:
		return []
	var bounds: Rect2 = subject if subject is Rect2 else subject.survey_bounds()
	if perception.target_anchor(subject, bounds, null, true) == Vector2.INF:
		return []
	perception.observe(subject)
	if subject is Node and subject == locker and locker.opened and locker.shelf.item:
		perception.observe(locker.shelf.item)
	var site := crevice_for(subject)
	var nearby := site != null and site == nearby_crevice()
	var info := describe_fixture(subject, nearby)
	if with_install_hint and nearby and not site.item:
		info[1] += "\n" + WallCrevice.install_hint(player.inventory)
	return info

func _nearby_fixture(action_target: Node2D) -> Variant:
	var point := player.position
	if action_target is ManaSpring:return action_target
	if action_target is WallCrevice:return action_target
	var site := nearby_crevice()
	if site:return site
	if locker and (action_target == locker or action_target == locker.shelf):
		return locker
	for reader: AccessDoor.Reader in [exit_gate.front, exit_gate.back]:
		if reader.in_front(player):
			return reader
	if action_target in door_names:
		return action_target
	for door in _local_openables():
		if not door_names.has(door):
			continue
		if door is HingedDoor:
			if door.panel_distance(point) <= INFO_RANGE:
				return door
			continue
		var local := door.to_local(player.global_position)
		var edge := Vector2(clampf(local.x, -FloorPlan.CELL * 0.5, FloorPlan.CELL * 0.5), 0)
		if minf(local.distance_to(edge), player.global_position.distance_to(door.handle_toward(player.global_position))) <= INFO_RANGE:
			return door
	if bed.survey_bounds().grow(INFO_RANGE).has_point(point): return bed
	if not cell_bounds.has_point(point):
		for fixture in [get_node_or_null("Equipment/StorageRack"), get_node_or_null("Equipment/StorageCrate")]:
			if not fixture: continue
			var half: Vector2 = fixture.footprint * 0.5
			var local: Vector2 = fixture.to_local(point)
			if local.distance_to(local.clamp(-half, half)) <= INFO_RANGE:
				return fixture
		return null
	var subject: Variant = null
	var nearest := INFO_RANGE
	for wall in cell_walls:
		var dist := point.distance_to(point.clamp(wall.position, wall.end))
		if dist <= nearest:
			nearest = dist
			subject = wall
	var bed_half: Vector2 = bed.footprint * 0.5
	var bed_local: Vector2 = bed.to_local(player.global_position)
	var bed_dist := bed_local.distance_to(bed_local.clamp(-bed_half, bed_half))
	if bed_dist <= nearest:
		nearest = bed_dist
		subject = bed
	if not locker: return subject
	var locker_half: Vector2 = locker.FOOTPRINT * 0.5
	var locker_local: Vector2 = locker.to_local(player.global_position)
	var locker_dist := minf(locker.panel_distance(player.global_position), locker_local.distance_to(locker_local.clamp(-locker_half, locker_half)))
	if locker_dist <= nearest:
		nearest = locker_dist
		subject = locker
	return subject

func interaction_slot(target: Node2D, nudge := false) -> int:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return -1
	if target is Pickup:
		return target.nudge_slot(player) if nudge else target.pickup_slot(player)
	if target is Openable:
		if target.has_lock:
			if not lock_in_reach(target): return -1
			if not target.passcode.is_empty(): return target.keypad_slot(player)
			return target.lock_tool_slot(player)
		return target.reachable_grip_slot(player)
	return -1

func _interaction_item(target: Node2D, slot: int) -> Actor.Item:
	if slot < 0:
		return null
	if target is Openable and target.has_lock:
		return player.inventory.item_at(slot)
	return target.transfer_item(player, slot) if target is Pickup else null

func _relocates(target: Node2D, slot: int) -> bool:
	return target is Pickup and target.relocates(player, slot)

func _hold_duration(target: Node2D, slot: int, nudge := false) -> float:
	if slot >= 0 and target is Openable and target.has_lock:
		if not target.passcode.is_empty(): return 0.0
		var tool := player.inventory.item_at(slot)
		if not tool:
			return 0.0
		if tool.use_method == Actor.Body.Binding.Method.PICK:return 0.25
		var grade := 0
		if Actor.Inventory.is_hand(slot):
			grade = player.body.trait_of("arm_bound")
		elif slot == Actor.Inventory.Slot.FEET:
			grade = player.body.trait_of("leg_bound")
		return Actor.EscapeActions.TOOL_SECONDS[grade] * player.tool_time_factor(tool) * player.action_time_factor()
	if slot == Actor.Inventory.Slot.MOUTH:
		return HOLD_BASE * player.action_time_factor() if nudge or target is Openable or _relocates(target, slot) else 0.0
	if slot < 0 or not (nudge or _relocates(target, slot) or player.difficult_interaction(slot)):
		return 0.0
	var extra := player.body.palm_finger_count if Actor.Inventory.is_hand(slot) else player.body.forefoot_binding_count
	return (HOLD_BASE + extra * HOLD_PER_BINDING) * player.action_time_factor()

func needs_hold(target: Node2D, slot: int = interaction_slot(target)) -> bool:
	return _hold_duration(target, slot) > 0.0

func hold_progress() -> float:
	if not is_instance_valid(hold_target):
		return 0.0
	var duration := _hold_duration(hold_target, _hold_slot, _nudging)
	return clampf(_held_seconds / duration, 0.0, 1.0) if duration > 0.0 else 1.0

func _stop_absorption(message := "停止吸收魔力") -> void:
	if channel:
		channel = null
		player.report_action(message, &"info", ManaSpring.Wisp)

func _blocked(reason: String) -> bool:
	player.action_reported.emit(reason, &"blocked")
	return false

func _interaction_recovery(target: Node2D) -> Actor.Recovery:
	if target is ManaSpring: return Actor.Recovery.REST if channel == target else Actor.Recovery.CRAWL
	return Actor.Recovery.ACTION

func try_interact(target: Node2D, source: StringName, nudge := false, finger := -1) -> bool:
	if player.locked or player.restraint_controls or bed.transferring or player.posture_target >= 0 or _hold_slot >= 0:
		if source == &"move_to_pointer": return false
		return _blocked("动作进行中")
	if not is_instance_valid(target):
		# A click on bare ground steers the player.
		if source == &"move_to_pointer": return false
		var stage := player.recovery_stage()
		if stage < Actor.Recovery.ACTION: return _blocked(player.recovery_block(Actor.Recovery.CRAWL if stage == Actor.Recovery.REST else Actor.Recovery.ACTION))
		return _blocked("附近没有交互目标")
	player.clear_bolt_press()
	if nudge and not target is Pickup:
		if player.inventory.handle_slot >= 0: return _blocked("先松开把手")
		if not lock_in_reach(target) or not target.allows_magic: return _blocked("没有可开的锁")
		return player.cast_spell(Actor.UNLOCK, &"", target) == Actor.Spell.Result.STARTED
	var gripped := _gripped_fixture()
	if gripped:
		if target != gripped:
			return false
		player.voluntary_action.emit()
		gripped.release_grip()
		player.action_resolved.emit(true)
		player.action_reported.emit("你松开了%s" % _handle_name(gripped), &"release")
		return true
	var required := _interaction_recovery(target)
	if player.recovery_stage() < required:
		if source == &"move_to_pointer": return false
		return _blocked(player.recovery_block(required))
	if target is ManaSpring:
		if not _spring_in_reach(target):
			return false
		if channel == target:
			_stop_absorption()
		elif player.mana_room > 0.000001:
			player.voluntary_action.emit()
			channel = target
			mana_absorption_started.emit()
			player.report_action("开始吸收魔力", &"info", ManaSpring.Wisp)
		else:
			return _blocked("魔力已满")
		player.action_resolved.emit(true)
		return true
	var slot := interaction_slot(target, nudge)
	if slot < 0:
		if target is Openable:
			if target.has_lock:
				if not target.passcode.is_empty(): return _blocked("需要自由的手指或脚趾")
				return _blocked("门已上锁" if target in door_names else "已上锁")
			return _blocked("够不到把手")
		if target is WallCrevice and not target.item:
			return _blocked("先选中能装进墙缝的工具")
		if not nudge and not player.inventory.has_empty_slot():
			return _blocked("无可用道具栏")
		return _blocked("够不到，换个位置或姿势")
	_stop_absorption()
	if _hold_duration(target, slot, nudge) == 0.0:
		var completed := _finish_interaction(target, slot, source, Vector2.ZERO, nudge)
		if completed:
			player.voluntary_action.emit()
		return completed
	player.voluntary_action.emit()
	hold_target = target
	_hold_source = source
	# A timed action can continue on release. Keep the input source for list navigation.
	_hold_requires_press = nudge or needs_hold(target, slot)
	_hold_finger = finger
	_hold_slot = slot
	_nudging = nudge
	_hold_item = _interaction_item(target, slot)
	_hold_relocates = _relocates(target, slot)
	hold_notice_changed.emit(_interaction_line(target, slot, _interaction_cue(target, slot, nudge), false))
	return true

func _cancel_hold(completed := false) -> void:
	_approach_left = 0.0
	_stop_absorption()
	if _hold_slot >= 0:
		hold_notice_changed.emit("")
		if not completed:
			player.action_reported.emit("操作中断", &"info")
	hold_target = null
	_hold_source = &""
	_hold_requires_press = false
	_hold_finger = -1
	_hold_slot = -1
	_nudging = false
	_hold_item = null
	_held_seconds = 0.0
	_mouse_drag = Vector2.ZERO

func _flash_vibration() -> void:
	var flash := ColorRect.new()
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1.0,0.26,0.57,0.25)
	$Overlay.add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := flash.create_tween()
	fade.tween_property(flash,"modulate:a",0.0,0.32)
	fade.tween_callback(flash.queue_free)

func _interrupt_actions() -> void:
	_cancel_aim()
	_tap_detail = -1
	_cancel_hold()
	var trial = $Overlay/Location/StruggleTrial
	var panel = $Overlay/Location/BodyInspector
	if trial.shade.visible:
		trial._close()
	if panel.backdrop.visible:
		panel._close()
	elif panel.field_read:
		panel._cancel_action()

func _advance_hold(delta: float) -> void:
	if (not is_instance_valid(hold_target) or bed.transferring or player.posture_target >= 0
			or player.recovery_stage() < _interaction_recovery(hold_target)
			or (_hold_requires_press and _hold_finger < 0 and _hold_source != &"" and not Input.is_action_pressed(_hold_source))
			or interaction_slot(hold_target, _nudging) != _hold_slot
			or (not _nudging and _relocates(hold_target, _hold_slot) != _hold_relocates)
			or _interaction_item(hold_target, _hold_slot) != _hold_item):
		_cancel_hold()
		return
	_held_seconds += delta
	if _held_seconds + 0.000001 < _hold_duration(hold_target, _hold_slot, _nudging):
		return
	var target := hold_target
	var slot := _hold_slot
	var source := _hold_source
	var displacement := _mouse_drag
	var nudge := _nudging
	_cancel_hold(true)
	if not _finish_interaction(target, slot, source, displacement, nudge):
		_blocked("操作失败")

func _handle_name(fixture: Openable) -> String:
	return "柜门把手" if fixture == locker else "门把手"

func _container_changed(fixture: Openable) -> void:
	if not fixture.opened: return
	var slow := fixture.is_gripped() and player.slow_pull()
	var cue := Actor.NoiseCue.CONTAINER_SMALL if slow else Actor.NoiseCue.CONTAINER
	player.emit_noise(cue, fixture.handle_toward(player.global_position), fixture.is_gripped())

func _report_open(fixture: Openable) -> void:
	if player.being_escorted or not fixture.opened:
		return
	# Patrols and automatic readers also open doors without the player holding them.
	var label: String = door_names.get(fixture, "柜门")
	player.action_reported.emit(("你打开了%s" if fixture.is_gripped() else "%s已打开") % label, &"open")

func _report_closed(door: Openable) -> void:
	# A wedged leaf can cross the passage threshold without reaching the frame.
	if door.is_gripped() and not player.being_escorted and door.is_closed():
		player.action_reported.emit("你关上了%s" % door_names.get(door, "柜门"), &"open")

func _interaction_cue(target: Node2D, slot: int, nudge: bool) -> StringName:
	if target is Openable:
		return &"unlock" if target.has_lock else &"grip"
	if target is WallCrevice and not target.item: return &"stow"
	if nudge or _relocates(target, slot):
		return &"dislodge" if target is WallCrevice else &"nudge"
	return &"retrieve" if target is WallCrevice else &"take"

func _interaction_line(target: Node2D, slot: int, cue: StringName, done: bool) -> String:
	var verb: String
	var subject: String
	if cue == &"unlock" or cue == &"grip":
		if cue == &"unlock":
			verb = "解开"
			subject = ("储物柜" if target == locker else str(door_names[target])) + "的锁"
		else:
			verb = "握住"
			if slot == Actor.Inventory.Slot.FEET: verb = "勾住"
			elif slot == Actor.Inventory.Slot.MOUTH: verb = "咬住"
			subject = _handle_name(target)
	else:
		var item := _interaction_item(target, slot)
		subject = item.inventory_label()
		if cue == &"stow":
			return ("你把%s放进了墙缝" if done else "你正在把%s放进墙缝") % subject
		if cue == &"dislodge" or cue == &"nudge":
			if cue == &"dislodge":
				return ("你把%s拨落在地" if done else "你正在尝试拨落%s") % subject
			return ("你把%s拨到了身边" if done else "你正在把%s拨向身边") % subject
		verb = "取回" if cue == &"retrieve" else "拿起"
	return ("你%s了%s" if done else "你正在尝试%s%s") % [verb, subject]

func _finish_interaction(target: Node2D, slot: int, source: StringName, displacement := Vector2.ZERO, nudge := false) -> bool:
	# Taking an item or unlocking a fixture changes the target used for the sentence.
	var cue := _interaction_cue(target, slot, nudge)
	var message := _interaction_line(target, slot, cue, true)
	var item: Actor.Item
	if target is Pickup:
		item = target.transfer_item(player, slot)
		# Holding and crouching suspend the normal proximity query.
		var advance := cue == &"take" and target == _chosen_pickup
		if advance and pickup_choices.is_empty():
			interaction_target()
		if not target.take(player, nudge):
			return false
		if advance and pickup_choices.size() > 1:
			var row := pickup_choices.find(target)
			if row >= 0:
				_chosen_pickup = pickup_choices[row + 1 if row + 1 < pickup_choices.size() else row - 1]
		if cue == &"stow" and slot == Actor.Inventory.Slot.FEET:
			player.foot_item_placed.emit(item)
		perception.observe(item)
	elif target.has_lock:
		var tool:=player.inventory.item_at(slot)
		if tool and tool.use_method==Actor.Body.Binding.Method.PICK:
			begin_door_pick(target,slot)
			return true
		if not _unlock_fixture(target):
			return false
		player.inventory.use_held(slot)
	else:
		if not target.grab(player):
			return false
		if source == &"move_to_pointer":
			player.begin_handle_drag(target.pointer_destination, displacement, target.mouse_swivel)
	var voice_cue := &"take_foot" if cue == &"take" and slot == Actor.Inventory.Slot.FEET else cue
	player.report_action(message, voice_cue, item)
	player.action_resolved.emit(true)
	return true

func _unlock_fixture(target: Openable) -> bool:
	if not target.unlock():
		return false
	player.manual_unlock.emit()
	spell_fx.flash(Actor.Spell.Effect.UNLOCK, target.handle_toward(player.global_position))
	return true

func begin_door_pick(target: Openable, slot: int, saved := {}) -> void:
	if not target.passcode.is_empty(): return
	if saved.is_empty(): $PatrolEncounter.field.resist()
	var tool := player.inventory.item_at(slot)
	var message := _interaction_line(target,slot,_interaction_cue(target,slot,false),true)
	var part: StringName = Actor.INVENTORY_PROFILES[Actor.Inventory.PART_BY_SLOT[slot]]
	var trial = PickTrial.begin(player,target,player.tool_time_factor(tool),func(result:int):
		if not is_instance_valid(target) or player.inventory.item_at(slot)!=tool or interaction_slot(target)!=slot:return
		if result==PickTrial.Result.CANCEL:
			player.action_reported.emit("取消开锁", &"info")
			return
		if result==PickTrial.Result.OPEN and not _unlock_fixture(target):return
		player.inventory.use_held(slot)
		player.report_action(message if result==PickTrial.Result.OPEN else "开锁失败", &"unlock" if result==PickTrial.Result.OPEN else &"blocked", tool)
		player.action_resolved.emit(result==PickTrial.Result.OPEN), part, saved, 3 if target in door_names or target.is_mechanical_safe else 0)
	trial.door_index = openables.find(target)
	trial.tool_slot = slot

func _drop_item(item: Actor.Item, at_side: bool, wall_point := Vector2.INF, inward := Vector2.ZERO, scatter := false) -> void:
	var ground := GroundPickup.new()
	$GroundItems.add_child(ground)
	ground.drop_from(player, item, at_side, wall_point, inward, scatter)
	_register_ground(ground)

func _register_ground(ground: GroundPickup) -> void:
	pickups.append(ground)
	ground.tree_exiting.connect(_remove_ground.bind(ground), CONNECT_ONE_SHOT)
	# Append in registration order. Airborne drops already fail the live reach check.
	if _item_area.has_area() and _item_area.grow(GroundPickup.REACH).has_point(ground.global_position):
		_near_pickups.append(ground)
	# Telekinesis can move an already settled pickup without replacing it.
	ground.landed.connect(_ground_landed.bind(ground))
	perception.item_placed(ground)

func _ground_landed(ground: GroundPickup) -> void:
	# A throw from outside can enter the cached area ahead of a newer drop.
	if _item_area.grow(GroundPickup.REACH).has_point(ground.global_position) and ground not in _near_pickups:
		_item_area = Rect2()
	perception.item_placed(ground)

func _remove_ground(ground: GroundPickup) -> void:
	pickups.erase(ground)
	_near_pickups.erase(ground)
	pickup_choices.erase(ground)
	if ground == _chosen_pickup:
		_chosen_pickup = null

func _motion_fixtures(motion: Vector2) -> Array[Openable]:
	# A long displacement may cross the entire local contact band.
	return _local_openables() if motion.length_squared() <= Openable.HAND_REACH ** 2 else openables

func _push_doors(motion: Vector2) -> void:
	for fixture in _motion_fixtures(motion):
		# Searchable cabinets only move by their handles.
		if fixture == locker or door_names.has(fixture):
			fixture.push_if_contact(motion, player)

func _motion_factor(motion: Vector2) -> float:
	if _gripped_fixture():
		if Actor.Inventory.is_hand(player.inventory.handle_slot):
			return 1.0
		return DIFFICULT_GRIP_SPEED if player.difficult_interaction(player.inventory.handle_slot) else DOOR_SPEED_FACTOR
	for fixture in _motion_fixtures(motion):
		if not is_zero_approx(fixture.push_amount(motion, player)):
			return DOOR_SPEED_FACTOR
	return 1.0

func set_field_input_enabled(enabled: bool) -> void:
	set_process_input(enabled)
	set_process_unhandled_input(enabled)
	if not enabled:
		player.clear_bolt_press()
		walk_stick.clear()
		_cancel_aim()
		_tap_detail = -1
		_cancel_hold()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_approach_left = 0.0
		_tap_detail = -1
		if is_node_ready(): _cancel_aim()
		if _hold_finger >= 0 or not (player and player.menu_paused):
			_cancel_hold()

func _input(event: InputEvent) -> void:
	if _approach_left > 0.0:
		if event.is_action_released("interact"):
			_approach_left = 0.0
		elif event.is_pressed() and not event.is_echo() and not event is InputEventJoypadMotion:
			if not event.is_action("sprint") and not Actor.MOVE_KEYS.any(event.is_action):
				_approach_left = 0.0
	if _tap_detail >= 0 and event is InputEventKey and event.pressed and not event.echo:
		for action in Actor.MOVE_KEYS:
			if event.is_action(action):
				_tap_detail = -1
				break
	if event is InputEventScreenDrag or (event is InputEventScreenTouch and not event.pressed):
		if event.index == _aim_finger:
			if event is InputEventScreenDrag:
				_aim_screen = event.position
			else:
				_finish_area_drag(event)
			get_viewport().set_input_as_handled()
			return
		if event.index == _hold_finger and event is InputEventScreenTouch and (_hold_requires_press or event.canceled):
			_cancel_hold()
		if walk_stick.contacts.has(event.index):
			walk_stick.touch(event)
	if _aim_finger < 0 and _aim_screen.is_finite() and event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion:
			_aim_screen = event.position
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_finish_area_drag(event)
			get_viewport().set_input_as_handled()
			return
	if event.device == InputEvent.DEVICE_ID_EMULATION and walk_stick.contacts.has(-1):
		if event is InputEventMouseMotion:
			walk_stick.drag(-1,event.position)
		elif event is InputEventMouseButton and not event.pressed:
			walk_stick.end(-1,event.canceled)
	if event.is_action_released("cast_bolt"):
		player.release_bolt(&"cast_bolt")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		player.release_bolt(&"bolt_pointer")
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.canceled:
		_tap_detail = -1
		if _hold_source == &"move_to_pointer": _cancel_hold()
		return
	if _tap_detail >= 0 and event is InputEventMouse:
		var distance: float = event.position.distance_to(_tap_screen)
		var dragged := distance >= TouchSticks.MOVE_ENGAGE if event.device == InputEvent.DEVICE_ID_EMULATION else distance >= POINTER_DRAG_PIXELS
		if event is InputEventMouseButton and event.is_action_released("move_to_pointer"):
			var released_at: Vector2 = get_canvas_transform().affine_inverse() * event.position
			var moving_target: bool = perception.findings[_tap_detail].key is Patrol
			if not dragged and (moving_target or perception.scene_at(released_at) == _tap_detail):
				perception.show_detail(_tap_detail)
			_tap_detail = -1
		elif event is InputEventMouseMotion and dragged:
			_tap_detail = -1
			player.pointer_steering = walk_stick.contacts.is_empty()
	if _hold_requires_press and _hold_finger < 0 and _hold_source != &"" and event.is_action_released(_hold_source):
		_cancel_hold()
	elif _hold_source == &"move_to_pointer" and hold_target is Openable and event is InputEventMouseMotion:
		var inverse := get_canvas_transform().affine_inverse()
		_mouse_drag += inverse * event.relative - inverse.origin

func _unhandled_input(event: InputEvent) -> void:
	var right_click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if aimed_spell and (event.is_action_pressed("ui_cancel") or right_click):
		player.action_reported.emit("取消施放%s" % aimed_spell.resource_name, &"info")
		aimed_spell = null
		get_viewport().set_input_as_handled()
		return
	var extra: bool = $InputDevice.extra_press(event)
	if (event is InputEventMouse or extra) and not Playfield.rect(get_viewport_rect().size).has_point(event.position):
		return
	if extra or (event is InputEventMouseButton and event.is_action_pressed("move_to_pointer")):
		var aiming := _aim_screen.is_finite()
		if not aiming and (extra or event.device == InputEvent.DEVICE_ID_EMULATION) and (throw_button.button_pressed or aimed_spell in [Actor.Talents.BURST, Actor.Talents.BLINK, Actor.Talents.DECOY, Actor.Talents.REMOTE]):
			_aim_finger = event.index if extra else -1
			_aim_screen = event.position
			get_viewport().set_input_as_handled()
			return
		if not aiming and aimed_spell:
			_cast_at(get_canvas_transform().affine_inverse() * event.position)
			get_viewport().set_input_as_handled()
			return
		if extra or aiming:
			if not player.movement_locked and not player.restraint_controls:
				_begin_steering(event)
				get_viewport().set_input_as_handled()
			return
	if $PatrolEncounter.is_towing() and event.is_action_pressed("move_to_pointer"):
		_begin_steering(event)
		get_viewport().set_input_as_handled()
		return
	if player.movement_locked:
		return
	if event.is_action_pressed("cycle_pickup") and cycle_pickup():
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and cycle_pickup_wheel(event):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cast_bolt"):
		player.press_bolt(&"cast_bolt")
		get_viewport().set_input_as_handled()
	elif right_click:
		if _held_capsule():
			_throw_capsule(get_canvas_transform().affine_inverse() * event.position)
			get_viewport().set_input_as_handled()
			return
		var target: Patrol
		if player.body.trait_of("blinded") == 0:
			var world: Vector2 = get_canvas_transform().affine_inverse() * event.position
			target = perception.enemy_at(perception.scene_at(world))
		player.press_bolt(&"bolt_pointer", target)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cast_perception"):
		player.cast_spell(Actor.PERCEPTION)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("mouth_nudge"):
		if try_interact(interaction_target(), &"mouth_nudge", true):
			get_viewport().set_input_as_handled()
		else:
			player.action_resolved.emit(false)
	elif event.is_action_pressed("interact"):
		var target := interaction_target()
		if not target and _can_approach() and _moving_to_interact():
			player.clear_bolt_press()
			_approach_left = INTERACT_WINDOW + player.approach_delay()
			get_viewport().set_input_as_handled()
		elif try_interact(target, &"interact"):
			get_viewport().set_input_as_handled()
		else:
			player.action_resolved.emit(false)
	elif event is InputEventMouseButton and event.is_action_pressed("move_to_pointer"):
		var held := _gripped_fixture()
		# A new finger starts a stick stroke. Only the HUD release button drops a touch grip.
		if held and event.device == InputEvent.DEVICE_ID_EMULATION:
			_begin_steering(event)
			get_viewport().set_input_as_handled()
			return
		if held and try_interact(held, &"move_to_pointer"):
			get_viewport().set_input_as_handled()
			return
		if $Overlay/Location/InventoryBar.drag_world_item(event.position):
			get_viewport().set_input_as_handled()
			return
		var tag: int = perception.tag_at(event.position)
		if tag >= 0:
			perception.show_detail(tag)
			get_viewport().set_input_as_handled()
			return
		var world_pos: Vector2 = get_canvas_transform().affine_inverse() * event.position
		var detail: int = perception.scene_at(world_pos)
		if try_interact(interaction_target(world_pos, detail >= 0), &"move_to_pointer"):
			_tap_detail = -1
		elif detail >= 0:
			_tap_detail = detail
			_tap_screen = event.position
			_tap_time = 0.0
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				walk_stick.begin(-1,event.position)
		else:
			_begin_steering(event)
		get_viewport().set_input_as_handled()

func _begin_steering(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		walk_stick.touch(event)
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		walk_stick.begin(-1,event.position)
	else:
		player.pointer_steering = true

func _physics_process(delta: float) -> void:
	run_seconds += delta
	_update_area_preview()
	exit_gate.advance(delta, player)
	if _approach_left > 0.0:
		_advance_approach(delta)
	if channel:
		if player.locked or player.restraint_controls or player.recovery_stage() < Actor.Recovery.CRAWL or not _spring_in_reach(channel):
			_stop_absorption()
		else:
			channel.absorb(player, delta)
			if channel.remaining == 0.0 or player.mana_room <= 0.000001:
				_stop_absorption("魔力已满" if player.mana_room <= 0.000001 else "已吸完这里的魔力")
	if _tap_detail >= 0:
		_tap_time += delta
		if _tap_time >= POINTER_HOLD_TIME and walk_stick.contacts.is_empty():
			_tap_detail = -1
			player.pointer_steering = true
	if _hold_slot >= 0:
		_advance_hold(delta)
	if _camera_follow_started or player.velocity == Vector2.ZERO:
		return
	_camera_follow_started = true
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(camera, "offset", Vector2.ZERO, 0.45)

func _moving_to_interact() -> bool:
	# Intent arrives before velocity on the first tick, and while turning in place.
	return player.step.active or not player.velocity.is_zero_approx() or player.pointer_steering \
			or not player.movement_keys().is_zero_approx() or not player.movement_stick(true).is_zero_approx()

func _can_approach() -> bool:
	return not (player.locked or player.restraint_controls or player.posture_target >= 0 or bed.transferring
			or hold_target or aimed_spell or player.transfer_destination >= 0)

func _advance_approach(delta: float) -> void:
	# Only the initial empty reach can wait. Never retry a failed interaction.
	if not Input.is_action_pressed("interact") or not _can_approach():
		_approach_left = 0.0
		return
	if _approach_left > INTERACT_WINDOW:
		if not _moving_to_interact() or not player.can_travel():
			_approach_left = 0.0
			return
		if player.step.active:
			_approach_left = INTERACT_WINDOW
	_approach_left -= delta
	var target := interaction_target()
	if not target and _approach_left > 0.0: return
	_approach_left = 0.0
	if not try_interact(target, &"interact"):
		player.action_resolved.emit(false)
