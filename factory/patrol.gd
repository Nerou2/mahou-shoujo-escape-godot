extends CharacterBody2D

const Terms := preload("res://factory/terms.gd")

const Item := preload("res://items/item.gd")
const GroundPickup := preload("res://factory/ground_pickup.gd")
const Style := preload("res://factory/interface_finish.gd")
const Geometry := preload("res://factory/sight_geometry.gd")
const Sight := preload("res://factory/sight.gd")
const Stool := preload("res://pixel_top/stool.gd")
const Paths := preload("res://factory/patrol_paths.gd")
const Actor := preload("res://player/player.gd")
const DroneArt := preload("res://factory/art/patrol_drone.png")
const BoxArt := preload("res://factory/art/patrol_box.png")
enum Kind { DRONE, BOX, TURRET }
enum HitSource { DIRECT, AREA, DAZZLE, FIXED_DIRECT }
# Mode indices are persisted in saves.
enum Mode { PATROL, CHASE, RETURN, ESCORT, INVESTIGATE, LEGACY_COLLECT, SEARCH }
signal status_changed
const AIRBORNE_LAYER := 1 << 3
const DOWN_SECONDS := 2.5
const HIT_FLASH := 0.16
const SHUTDOWN_FLASH := 0.36
const SPOT_SECONDS := 0.8
const PICKUP_SECONDS := 2.0
const LOST_SECONDS := 2.0
const INVESTIGATION_DISTANCE := 20.0
const LOOK_SECONDS := 1.2
const BLOCKED_SECONDS := 3.0
const REPATH_SECONDS := 0.8
const DRONE_INTERVAL := 2.5
const DRONE_HIT_DAMAGE := 14.0
const DRONE_BIND_BELOW := 0.5
const BOX_INTERVAL := 0.75
const BOX_DAMAGE_PER_SECOND := 4.05 / BOX_INTERVAL

@export var kind := Kind.DRONE
@export_enum("中:2", "高:4") var flight_height: int = Item.Height.HIGH:
	set(value):
		flight_height = Item.Height.MEDIUM if value == Item.Height.MEDIUM else Item.Height.HIGH
		if is_node_ready():
			_sync_collision()
			status_changed.emit()
const DRONE_HEALTH := 30
const BOX_HEALTH := 34
const RECOVERY_DELAY := 8.0
const PATROL_RECOVERY_PER_SECOND := 1.0
@export_range(1, 999) var max_health := DRONE_HEALTH
@export_range(1, 300) var speed := 48.0
@export_range(1, 179) var view_degrees := 120.0
@export_range(1, 500) var view_distance := 104.0
@export var straight_length := 254.0
@export var turn_radius := 17.0

var base_health: int
var elite := false
var iron := false
var attack_interval: float:
	get: return (DRONE_INTERVAL if kind == Kind.DRONE else BOX_INTERVAL) * (0.75 if elite else 1.0)
var repair_count := 0
var repair_left := 0.0
var boot_left := 0.0
var bonus_claimed := false
var reinforcement := false
var retire_left := 120.0
var stock := 4
var stock_limit := 4
var reload_left := 0.0
var sight_cooldown := 0.0
var retaliate_left := 0.0
var decoy_checked := false
var reported_sighting := false
var health: int
var peace := 0.0
var recovery := 0.0
var mode := Mode.PATROL
var cargo: Array[Item] = []
var pickup_target: GroundPickup
var pickup_elapsed := 0.0
# Cargo is append-only until defeat. A scan reveals only the current prefix.
var sensed_cargo := 0
var spotted_for := 0.0
var memory_left := 0.0
var last_seen := Vector2.ZERO
var sound_origin := Vector2.ZERO
var noise_epoch := -1
# Presentation only. Enemy cues never enter the player's noise or investigation logic.
var echo_previous := Vector2.INF
var echo_wait := 0.0
var echo_action := false
var _look_time := 0.0
var _blocked_time := 0.0
var attack_wait := 0.0
var _box_remote := false
const UNITS_PER_METRE := 40.0
const BOX_REACH := 20.0
var base_reach: float:
	get:
		if kind == Kind.TURRET: return view_distance
		return 90.0 if iron else 32.0 if kind == Kind.DRONE else BOX_REACH
var attack_radius: float:
	get:
		if kind == Kind.BOX and not iron and not pursuing_decoy and actor and actor.under_table():
			return table_reach()
		return base_reach

func _reach_under(desk: Rect2) -> float:
	return hull_radius + 3.0 + desk.size.length() * 0.5

func table_reach() -> float:
	# The chassis stops at the edge. Only extend its reach into this desk.
	var desk: Rect2 = actor.marker.table_bounds[actor.marker.overhead_table()]
	var edge := global_position.clamp(desk.position, desk.end)
	if global_position.distance_to(edge) > hull_radius + 3.0: return BOX_REACH
	return _reach_under(desk)

var paths := Paths.new()
# Local steering is transient, like the path cache. Only consecutive movement
# requests count, so a scan or a paused assignment never ages into a jam.
var _travel_frame := -2
var _travel_mode := -1
var _travel_origin := Vector2.ZERO
var _stall := 0.0
var _detour := Vector2.INF
var _detour_left := 0.0
var _pursuit_goal := Vector2.INF
var _best_gap := INF
var _flank_side := 1
var _pass_frame := -2
var _pass_reverse_after := 0
var _pass_axis := Vector2.ZERO
var encounter: Node
@onready var actor: Actor = $"../../Player"
var special := preload("res://factory/patrol_move.gd").new()
var recoil := Vector2.ZERO
# Area hits still draw attention, but only a direct hit can bypass Iron's limit.
var direct_chase := false
var provoked_chase := false:
	set(value):
		provoked_chase = value
		if not value: direct_chase = false
const DAZZLE_FIELDS := ["dazzle_rank", "dazzle_left", "dazzle_stun"]
var dazzle_rank := 0
var dazzle_left := 0.0
# Legacy save key for the stun indicator on short disables. Only dazzle changes resistance.
var dazzle_stun := false
var down_left := 0.0
var down_duration := DOWN_SECONDS
var _tilt := 0.0
var _flash_left := 0.0
const BOX_RADIUS := 7.8
var hull_radius: float:
	get: return 9.0 if kind == Kind.DRONE else BOX_RADIUS
var heights: int:
	get: return flight_height if kind == Kind.DRONE else Item.Height.MEDIUM | Item.Height.LOW
var eye_height: int:
	get: return flight_height if kind == Kind.DRONE else Item.Height.MEDIUM
var title: String:
	get:
		if iron: return "铁男"
		if kind == Kind.TURRET: return "拘束具炮台"
		if elite: return "精英无人机" if kind == Kind.DRONE else "精英拘束盒"
		return "巡逻无人机" if kind == Kind.DRONE else "拘束盒"
var circuit := PackedVector2Array()
var hunt_route := -1
var hunt_stop := 0
var hunt_lap := 0
var hunt_anchor := Vector2.ZERO
var _route := Curve2D.new()
var _hall_circuit := false
var _start: Vector2
var _distance := 0.0
const STRIKE_FX := 0.32
var _anim := 0.0
var _drive_phase := 0.0
var _drive := 0.0
var _strike_left := 0.0
var _binding_fx := false
var _strike_axis := Vector2.ZERO
var _impact_axis := Vector2.ZERO
var _wreck_tilt := 0.0
var _sector := PackedVector2Array()
var _visible_sector: Array[PackedVector2Array] = []
var _beam := Node2D.new()
var _beam_pose: Transform2D
var _beam_height := 0
var _beam_revision := -1
var _beam_chasing := false
@onready var sight: Sight = $"../../Sight"

func _ready() -> void:
	if kind!=Kind.TURRET: view_distance *= 1.0+Terms.factor("sight")
	add_to_group(&"melee_targets")
	base_health = max_health
	health = max_health
	_sync_collision()
	motion_mode = MOTION_MODE_FLOATING
	var hull := CircleShape2D.new()
	hull.radius = hull_radius
	var hitbox := CollisionShape2D.new()
	hitbox.shape = hull
	add_child(hitbox)
	_start = position
	if kind != Kind.TURRET:
		_build_route()
		_sector.append(Vector2.ZERO)
		for i in 49:
			var angle := deg_to_rad(view_degrees) * (i / 48.0 - 0.5)
			_sector.append(Vector2.from_angle(angle) * view_distance)
	_beam.z_as_relative = false
	_beam.z_index = 0
	_beam.show_behind_parent = true
	add_child(_beam)
	_beam.draw.connect(_draw_beam)
	visible = false
	process_physics_priority = 3

func _sync_collision() -> void:
	var overhead := kind == Kind.DRONE and flight_height == Item.Height.HIGH
	collision_layer = AIRBORNE_LAYER if overhead else 1
	if health <= 0:
		collision_layer = 0
	collision_mask = Item.Height.HIGH if overhead else 1
	z_index = 2 if overhead else 0

static var _portraits: Dictionary[int, AtlasTexture] = {}

func unit_portrait() -> Texture2D:
	return portrait(kind)

static func portrait(unit_kind: Kind) -> Texture2D:
	if unit_kind == Kind.TURRET: return preload("res://factory/art/restraint_turret.svg")
	if not _portraits.has(unit_kind):
		var image := AtlasTexture.new()
		image.atlas = DroneArt if unit_kind == Kind.DRONE else BoxArt
		image.region = Rect2(0, 0, image.atlas.get_height(), image.atlas.get_height())
		image.filter_clip = true
		_portraits[unit_kind] = image
	return _portraits[unit_kind]

static func valid_dazzle(row: Dictionary) -> bool:
	var rank = row.get("dazzle_rank", 0)
	var left = row.get("dazzle_left", 0.0)
	return rank is int and rank >= 0 and rank < Actor.Talents.DAZZLE.stun_seconds.size() and left is float and left >= 0.0 and left <= Actor.Talents.DAZZLE.resist_seconds and (rank == 0) == (left == 0.0) and row.get("dazzle_stun", false) is bool

func dazzle() -> bool:
	if health <= 0: return false
	var seconds: float = Actor.Talents.DAZZLE.stun_seconds[dazzle_rank]
	dazzle_left = Actor.Talents.DAZZLE.resist_seconds
	dazzle_rank = mini(dazzle_rank + 1, Actor.Talents.DAZZLE.stun_seconds.size() - 1)
	if seconds == 0.0:
		status_changed.emit()
		return false
	take_hit(0, true, seconds, HitSource.DAZZLE)
	return true

func resistance_text() -> String:
	if health <= 0 or dazzle_left <= 0.0: return ""
	var effect := tr("眩晕 %.1f 秒") % Actor.Talents.DAZZLE.stun_seconds[dazzle_rank] if Actor.Talents.DAZZLE.stun_seconds[dazzle_rank] else tr("免疫")
	return tr(" · 耀光%s") % effect

func take_hit(damage: int, knock_down: bool, duration := DOWN_SECONDS, source := HitSource.DIRECT) -> void:
	if health <= 0 or damage < 0 or (damage == 0 and not knock_down):
		return
	_reset_recovery()
	if encounter: encounter.field.provoked(self)
	if damage > 0:
		var loss := mini(health, damage)
		health = maxi(0, health - damage)
		if actor: actor.reveal_on_damage(loss)
		if actor and (health > 0 or not encounter):
			var outcome := tr("已停机") if health == 0 else tr("生命 −%d") % loss
			actor.report_action("%s · %s" % [tr(title), outcome], &"info", unit_portrait())
		_impact_axis = actor.global_position.direction_to(global_position) if actor else -global_transform.x
		_wreck_tilt = _tilt
		_flash_left = SHUTDOWN_FLASH if health == 0 else HIT_FLASH
	if health == 0 or knock_down: special.cancel(self)
	if health == 0:
		down_left = 0.0
		_sync_collision()
		if encounter: encounter.disabled_enemy(self)
	elif knock_down:
		_apply_stun(duration,source==HitSource.DAZZLE)
	var provoked := health > 0 and encounter != null and kind != Kind.TURRET
	if provoked:
		encounter.interrupt_custody(self)
	if provoked and encounter.can_engage():
		var direct := damage>0 and source in [HitSource.DIRECT,HitSource.FIXED_DIRECT]
		# Check room for retaliation before dropping an existing decoy target.
		if direct or not encounter.support.waiting(self,true):
			_target_decoy(false)
			provoked_chase = actor_exposed()
			if direct and provoked_chase: direct_chase = true
			begin_chase()
	elif knock_down or health == 0:
		disengage()
	if down_left > 0.0 or health == 0:
		_sync_beam()
	queue_redraw()
	status_changed.emit()

func _build_route() -> void:
	# Each half-turn uses two tangent quarter-circles, continuous across the loop seam.
	var r := turn_radius
	var h := r * 0.55228475
	var end := straight_length
	_route.bake_interval = 1.0
	_route.add_point(Vector2.ZERO)
	_route.add_point(Vector2(end, 0), Vector2.ZERO, Vector2(h, 0))
	_route.add_point(Vector2(end+r, r), Vector2(0,-h), Vector2(0,h))
	_route.add_point(Vector2(end, 2*r), Vector2(h,0))
	_route.add_point(Vector2(0, 2*r), Vector2.ZERO, Vector2(-h,0))
	_route.add_point(Vector2(-r,r), Vector2(0,h), Vector2(0,-h))
	_route.add_point(Vector2.ZERO, Vector2(-h,0))

static func corner_radius(points: PackedVector2Array, index: int) -> float:
	var corner := points[index]
	var shorter := minf(corner.distance_to(points[index-1]), corner.distance_to(points[(index+1)%points.size()]))
	return minf(11.0, shorter * 0.4)

func assign_circuit(points: PackedVector2Array, start_index: int) -> void:
	paths.invalidate()
	_hall_circuit = true
	circuit = points.slice(start_index) + points.slice(0,start_index)
	_route.clear_points()
	_start = points[start_index]
	_distance = 0.0
	# Turn inside each corner, keeping both tangents on the authored segments.
	for i in points.size():
		var index := (start_index + i) % points.size()
		var corner := points[index]
		if _hall_circuit and encounter._room_door(corner):
			_hall_circuit = false
		var before := corner - points[index - 1]
		var after := points[(index + 1) % points.size()] - corner
		var radius := corner_radius(points, index)
		var entry := before.normalized() * radius
		var exit := after.normalized() * radius
		_route.add_point(corner - _start - entry, Vector2.ZERO, entry * 0.55)
		_route.add_point(corner - _start + exit, -exit * 0.55)
	_route.add_point(_route.get_point_position(0))
	position = _start + _route.sample_baked(0.0)
	rotation = _route.sample_baked_with_rotation(0.0).get_rotation()

func make_elite(tier: int) -> void:
	if elite: return
	elite = true
	speed *= 1.25
	base_health = roundi(base_health * 1.5)
	apply_alert(tier)
	queue_redraw()

func apply_alert(tier: int) -> void:
	if iron: return
	var next_health := roundi(base_health * (1.0 + 0.25 * tier))
	if health > 0:
		health = clampi(health + maxi(0,next_health-max_health),1,next_health)
	max_health = next_health
	var limit := 4 + tier
	if reload_left <= 0.0:
		stock = clampi(stock + maxi(0,limit-stock_limit),0,limit)
	stock_limit = limit
	status_changed.emit()

func _apply_stun(duration: float, show_stun: bool) -> void:
	if duration<down_left: return
	_reset_recovery()
	dazzle_stun = show_stun
	down_duration = duration
	down_left = duration

# A collision with a wall or another machine is not a player attack.
func stagger(duration: float, shove := Vector2.ZERO) -> void:
	if health<=0 or iron or kind==Kind.TURRET: return
	special.cancel(self)
	_apply_stun(duration,false)
	if not shove.is_zero_approx(): push_back(shove)
	_sync_beam()
	queue_redraw()
	status_changed.emit()

func _advance_recoil(delta: float) -> void:
	var motion := recoil * minf(1.0,delta*22.0)
	recoil = Vector2.ZERO if move_and_collide(motion) else recoil-motion

func push_back(motion: Vector2) -> void:
	if health <= 0 or kind == Kind.TURRET: return
	if kind == Kind.DRONE or special.phase == special.Phase.MELEE: special.cancel(self)
	recoil = motion
	_leave_route()

func _leave_route() -> void:
	paths.invalidate()
	if mode == Mode.PATROL:
		mode = Mode.RETURN
		status_changed.emit()

func restore_service() -> void:
	special.cooldown = 0.0
	disengage()
	_reset_recovery()
	health = max_health
	stock = stock_limit
	repair_left = 0.0
	boot_left = 0.0
	reload_left = 0.0
	down_left = 0.0
	dazzle_rank = 0
	dazzle_left = 0.0
	dazzle_stun = false
	_tilt = 0.0
	_flash_left = 0.0
	_strike_left = 0.0
	_drive = 0.0
	_wreck_tilt = 0.0
	attack_wait = 0.0
	_box_remote = false
	sight_cooldown = 0.0
	_look_time = 0.0
	_blocked_time = 0.0
	mode = Mode.RETURN
	_distance = _route.get_closest_offset(position - _start)
	_sync_collision()
	status_changed.emit()
	queue_redraw()

func _exit_tree() -> void:
	special.cancel(self)

func _reset_recovery() -> void:
	peace = 0.0
	recovery = 0.0

func _advance_recovery(delta: float, rate: float) -> void:
	if rate <= 0.0 or health <= 0 or health >= max_health or down_left > 0.0 or mode not in [Mode.PATROL, Mode.RETURN, Mode.INVESTIGATE]:
		_reset_recovery()
		return
	# Only the portion of this tick past the delay contributes to healing.
	var wait := maxf(0.0, RECOVERY_DELAY - peace)
	peace = minf(RECOVERY_DELAY, peace + delta)
	recovery += maxf(0.0, delta - wait) * rate
	var gain := floori(recovery + 0.000001)
	if gain == 0: return
	health = mini(max_health, health + gain)
	recovery = maxf(0.0, recovery - gain)
	if health == max_health: _reset_recovery()
	status_changed.emit()

func _recover(delta: float) -> void:
	if kind == Kind.TURRET or special.phase != special.Phase.IDLE or (encounter and encounter.on_assignment(self)):
		_reset_recovery()
		return
	_advance_recovery(delta, PATROL_RECOVERY_PER_SECOND)

func _physics_process(delta: float) -> void:
	# Iron settles recovery after its overheat check.
	if not iron and health > 0 and health < max_health: _recover(delta)
	special.cooldown = maxf(0.0,special.cooldown-delta)
	if dazzle_left > 0.0:
		dazzle_left = maxf(0.0, dazzle_left - delta)
		if dazzle_left <= 0.00001:
			dazzle_left = 0.0
			dazzle_rank = 0
			status_changed.emit()
	sight_cooldown = maxf(0.0,sight_cooldown-delta)
	retaliate_left = maxf(0.0,retaliate_left-delta)
	if reload_left > 0.0 and health > 0:
		reload_left = maxf(0.0,reload_left-delta)
		if reload_left == 0.0:
			stock = stock_limit
			status_changed.emit()
	_flash_left = maxf(0.0, _flash_left - delta)
	if kind != Kind.TURRET:
		_strike_left = maxf(0.0, _strike_left - delta) if health > 0 and down_left <= 0.0 else 0.0
		_drive = move_toward(_drive, 0.0, delta * 6.0)
		if health > 0 and down_left <= 0.0:
			_drive_phase = fposmod(_drive_phase + delta * (4.0 + _drive * 2.0), TAU * 5.0)
	if not pursuing_decoy and (mode == Mode.CHASE or spotted_for > 0.0) and _hidden_by_table():
		lose_actor()
	if down_left > 0.0:
		if recoil.length_squared()>0.01: _advance_recoil(delta)
		down_left = maxf(0.0, down_left - delta)
		_tilt = minf(move_toward(_tilt, 1.0, delta / 0.12), minf(1.0, down_left / 0.18))
		if down_left == 0.0:
			status_changed.emit()
	elif health > 0:
		if recoil.length_squared() > 0.01:
			_advance_recoil(delta)
		else:
			if special.phase != special.Phase.IDLE:
				special.advance(self,delta)
			else:
				_update_behavior(delta)
	visible = sight.can_see(global_position, false, true)
	if visible:
		_sync_beam()
		if kind != Kind.TURRET: queue_redraw()

var pursuing_decoy := false

func _hidden_by_table() -> bool:
	return (heights & Item.Height.LOW) == 0 and actor.under_table()

func actor_exposed() -> bool:
	return actor.invisible_left <= 0.0 and not _hidden_by_table()

func sees_actor() -> bool:
	return actor_exposed() and _sees(actor.global_position)

func actor_closer_than(lure: Node2D) -> bool:
	# Overlapping projections still work. A hidden caster cannot win by proximity.
	return global_position.distance_squared_to(actor.global_position) < global_position.distance_squared_to(lure.global_position) and sees_actor()

func _patrol_lure() -> Node2D:
	if not encounter or provoked_chase or decoy_checked: return null
	var lure: Node2D = encounter.decoy
	if not lure: return null
	if not iron and kind != Kind.TURRET and encounter._factory_shift and encounter._room_door(lure.global_position) == encounter.cell:
		return null
	return lure

func sees_preferred_decoy() -> bool:
	var lure := _patrol_lure()
	return lure != null and _sees(lure.global_position) and not actor_closer_than(lure)

func investigate(origin: Vector2, epoch := -1) -> void:
	if encounter and encounter.field.unit == self: return
	if health <= 0 or down_left > 0.0 or is_queued_for_deletion():
		return
	if mode in [Mode.CHASE, Mode.ESCORT]:
		return
	noise_epoch = epoch
	sound_origin = origin
	_look_time = 0.0
	_blocked_time = 0.0
	mode = Mode.INVESTIGATE
	status_changed.emit()

func advance_investigation(delta: float) -> void:
	var target: Vector2 = encounter.investigation_point(self, sound_origin)
	if encounter.clear_passage(self, target, delta):
		_blocked_time = 0.0
		return
	var offset := target - global_position
	# Leave clearance for the player, the vent wall or an open cabinet door.
	if offset.length() <= INVESTIGATION_DISTANCE and sight.room.clear_between(global_position, target):
		if not offset.is_zero_approx():
			rotation = offset.angle()
		_look_time += delta
		if _look_time >= LOOK_SECONDS:
			if noise_epoch >= 0: encounter.checked_noise(noise_epoch)
			disengage()
		return
	var start := global_position
	move_toward_point(encounter.door_waypoint(self, target), delta)
	_blocked_time = _blocked_time + delta if start.distance_squared_to(global_position) < 0.0001 else 0.0
	if _blocked_time >= BLOCKED_SECONDS:
		disengage()

func has_line_to(point: Vector2) -> bool:
	if (heights & Item.Height.LOW) != 0 and actor and actor.under_table():
		var roof := actor.marker.overhead_table()
		if actor.marker.table_bounds[roof].has_point(point):
			return sight.room.clear_between(global_position, point, eye_height, roof)
	return sight.room.clear_between(global_position, point, eye_height)

func _sees(point: Vector2) -> bool:
	var offset := point - global_position
	return (offset.length_squared() <= view_distance * view_distance
			and (offset.is_zero_approx() or absf(angle_difference(global_rotation, offset.angle())) <= deg_to_rad(view_degrees * 0.5))
			and has_line_to(point))

func remove_cargo_at(index: int) -> void:
	cargo.remove_at(index)
	if index < sensed_cargo: sensed_cargo -= 1

func collecting() -> bool:
	return is_instance_valid(pickup_target) and pickup_target.item != null and not pickup_target.is_queued_for_deletion()

const PICKUP_REACH := 32.0

func can_collect(ground: GroundPickup) -> bool:
	var reach := minf(PICKUP_REACH, base_reach)
	return health > 0 and down_left <= 0.0 and not is_queued_for_deletion() \
			and global_position.distance_squared_to(ground.global_position) <= reach * reach and has_line_to(ground.global_position)

func begin_pickup(ground: GroundPickup, elapsed := 0.0) -> void:
	pickup_target = ground
	pickup_elapsed = elapsed

func advance_pickup(delta: float) -> void:
	if not collecting() or not can_collect(pickup_target):
		pickup_target = null
		return
	pickup_elapsed += delta
	if pickup_elapsed < PICKUP_SECONDS - 0.00001: return
	var ground := pickup_target
	pickup_target = null
	echo_action = true
	if not actor.dispel_magic_knife(ground.item):
		cargo.append(ground.item)
	ground.finish_remote_pickup()

func tracking_seconds() -> float:
	return (8.0 if iron else LOST_SECONDS) + Terms.factor("search")

func _target_decoy(value: bool) -> void:
	if pursuing_decoy==value: return
	_look_time = 0.0
	spotted_for = 0.0
	pursuing_decoy = value
	if mode==Mode.CHASE: encounter.support.refresh()

func _prefer_decoy(lure: Node2D, seen: bool, _delta: float) -> bool:
	return seen or (pursuing_decoy and lure != null and not sees_actor())

func begin_chase(announce := true) -> void:
	if not pursuing_decoy and not actor_exposed():
		return
	if not iron and encounter.support.waiting(self): return
	last_seen = encounter.decoy.global_position if pursuing_decoy and encounter.decoy else actor.global_position
	memory_left = tracking_seconds()
	if not pursuing_decoy: actor.sync_focus(true)
	if mode == Mode.CHASE:
		return
	if not pursuing_decoy: encounter.field.combat(self)
	_reset_recovery()
	mode = Mode.CHASE
	if iron: encounter.support.refresh()
	else: encounter.support.join(self)
	if kind == Kind.DRONE: special.cooldown = maxf(special.cooldown,special.SIGHT_DELAY)
	attack_wait = 0.0
	if kind == Kind.DRONE:
		flight_height = Item.Height.MEDIUM
	if announce:
		actor.report_action(tr("%s发现了替身" if pursuing_decoy else "%s发现了你") % tr(title), &"enemy", unit_portrait())
	status_changed.emit()

func lose_actor() -> void:
	if pursuing_decoy: return
	spotted_for = 0.0
	reported_sighting = false
	if mode != Mode.CHASE: return
	special.cancel(self)
	# Keep only the last observation and its remaining lifetime.
	provoked_chase = false
	_look_time = 0.0
	mode = Mode.SEARCH
	status_changed.emit()

func _search_last_seen(delta: float) -> void:
	memory_left -= delta
	if memory_left <= 0.00001:
		disengage()
		return
	_approach_sighting(delta)

func _approach_sighting(delta: float) -> void:
	if encounter.clear_passage(self, last_seen, delta):
		_look_time = 0.0
		return
	var offset := last_seen - global_position
	var heading := rotation
	if offset.length() > INVESTIGATION_DISTANCE or not has_line_to(last_seen):
		var start := global_position
		move_toward_point(encounter.door_waypoint(self, last_seen), delta)
		if start.distance_squared_to(global_position) > 0.0001:
			_look_time = 0.0
			return
	_scan_sighting(offset,heading,delta)

func _scan_sighting(offset: Vector2, _heading: float, delta: float) -> void:
	# Sweep the cone at the search point, or from behind a blocked approach.
	var sweep := deg_to_rad(48.0)
	var facing := offset.angle() if not offset.is_zero_approx() else rotation - sin(_look_time * PI) * sweep
	_look_time += delta
	rotation = facing + sin(_look_time * PI) * sweep
	_animate_travel(delta, 0.0)

func _update_behavior(delta: float) -> void:
	if mode == Mode.ESCORT or (encounter and encounter.on_assignment(self)):
		return
	var lure := _patrol_lure()
	var lure_seen := lure != null and _sees(lure.global_position)
	# Only compare observed positions. Keep the last sighting during brief occlusion.
	if lure_seen and actor_closer_than(lure):
		lure = null
		lure_seen = false
	var prefer := _prefer_decoy(lure,lure_seen,delta)
	if pursuing_decoy and not prefer and mode == Mode.CHASE and not iron and encounter._factory_shift:
		# A projection disappearing does not identify its caster.
		disengage()
		investigate(last_seen)
	_target_decoy(prefer)
	var target: Vector2 = actor.global_position
	if pursuing_decoy: target = lure.global_position if lure_seen else last_seen
	var offset := target - global_position
	var available: bool = encounter != null and encounter.can_engage()
	var seen := available and (lure_seen if pursuing_decoy else sees_actor())
	if not iron and available and encounter.support.waiting(self):
		if mode==Mode.CHASE: disengage()
		spotted_for = 0.0
		if seen:
			rotation = offset.angle()
			var step := Vector2.ZERO
			var gap := minf(encounter.support.STANDOFF,view_distance-5.0)-offset.length()
			if gap>0:
				step = -offset.normalized()*minf(speed*delta,gap)
				_leave_route()
				move_and_collide(step)
			_animate_travel(delta,step.length())
			return
	if mode != Mode.CHASE:
		var field_check: bool = available and encounter._factory_shift and not iron and not pursuing_decoy
		if field_check and seen: encounter.field.observe()
		spotted_for = minf(SPOT_SECONDS, spotted_for + delta) if seen else 0.0
		if spotted_for >= SPOT_SECONDS - 0.00001:
			# A scored sighting reports the alert and detection in one row below.
			if not field_check or not encounter.field.consider(self):
				begin_chase(pursuing_decoy or sight_cooldown > 0.0 or reported_sighting)
			elif encounter.field.pending == self:
				return
		elif seen:
			# Watch the sighting before route steering can turn the cone away.
			encounter.hold_sight_passages(global_position, target)
			rotation = offset.angle()
			_animate_travel(delta, 0.0)
			return
	if not seen or pursuing_decoy:
		reported_sighting = false
	elif mode == Mode.CHASE and not reported_sighting:
		reported_sighting = true
		actor.hypnosis.spotted(actor)
		if sight_cooldown <= 0.0:
			sight_cooldown = 30.0
			var change: String = encounter.change_alert(1)
			actor.report_action(tr("%s发现了你 · ") % tr(title) + change, &"enemy", unit_portrait(), tr("被发现 · ") + change)
	if mode == Mode.CHASE:
		if seen:
			last_seen = target
			memory_left = tracking_seconds()
		else:
			memory_left -= delta
		if memory_left <= 0.00001 or not available:
			disengage()
		else:
			attack_wait = maxf(0.0, attack_wait - delta)
			if iron and not seen:
				_approach_sighting(delta)
				return
			var destination: Vector2 = encounter.door_waypoint(self, last_seen)
			if destination == Vector2.INF or encounter.clear_passage(self, last_seen, delta):
				return
			# Opening a hinged door can move the player before contact.
			if not pursuing_decoy:
				target = actor.global_position
				offset = target - global_position
			if seen and not pursuing_decoy:
				var seat: Stool
				if not iron and destination == target and offset.length_squared() <= special.DASH_RANGE * special.DASH_RANGE:
					seat = blocking_stool(offset)
				if seat:
					if _clear_blockade(seat,offset,delta): return
				elif plan_attack(offset,delta): return
			# A drone can descend between spotting a target and its first hit.
			# Iron can strike from across the doorway. Keep closing between attacks.
			var stop_range := BOX_REACH if iron and not pursuing_decoy else attack_radius
			if (pursuing_decoy or actor_exposed()) and offset.length_squared() <= stop_range * stop_range and has_line_to(target):
				rotation = offset.angle()
				if pursuing_decoy:
					_animate_travel(delta, 0.0)
					if encounter._factory_shift and not iron:
						if not lure_seen:
							_look_time = 0.0
							return
						_look_time += delta
						if _look_time >= encounter.SCAN_SECONDS:
							decoy_checked = true
							_look_time = 0.0
							actor.report_action(tr("%s检查了替身") % tr(title), &"machine", unit_portrait())
							disengage()
					return
				actor.sync_focus(true)
				if iron or attack_wait > 0.00001 or (kind == Kind.DRONE and not stock):
					_animate_travel(delta, 0.0)
				else:
					special.begin_melee(self,delta)
			elif destination == global_position:
				# Watch the last sighting while queued, even after backing up.
				rotation = global_position.angle_to_point(last_seen)
			else:
				move_toward_point(destination, delta)
			return
	if mode == Mode.SEARCH:
		_search_last_seen(delta)
	elif mode == Mode.INVESTIGATE:
		advance_investigation(delta)
	elif encounter and not iron and (encounter._hunt_active or encounter._factory_shift) and not encounter.hunt_routes.hunts.is_empty():
		_hunt(delta)
	elif mode == Mode.RETURN:
		var home := _start + _route.sample_baked(_distance)
		move_toward_point(encounter.door_waypoint(self, home), delta)
		if position.distance_to(home) <= 0.1:
			mode = Mode.PATROL
			status_changed.emit()
	else:
		_patrol(delta)

func face_last_sighting() -> void:
	if mode == Mode.CHASE and not global_position.is_equal_approx(last_seen):
		rotation = global_position.angle_to_point(last_seen)

# Only the first obstacle in the chase hull's sweep is within reach. A door,
# wall, or another guard in front of a stool must still stop the approach.
func blocking_stool(offset: Vector2) -> Stool:
	if offset.is_zero_approx(): return null
	var hit := move_and_collide(offset,true)
	if not hit or not hit.get_collider() is Stool: return null
	var seat := hit.get_collider() as Stool
	var along := (seat.global_position-global_position).dot(offset)
	if along <= 0 or along >= offset.length_squared() or seat == actor.seat: return null
	return seat

func _clear_blockade(seat: Stool, offset: Vector2, delta: float) -> bool:
	if is_instance_valid(actor.tow_source): return false
	if kind == Kind.DRONE:
		return offset.length_squared() <= special.HOOK_RANGE * special.HOOK_RANGE and special.begin_tow(self,offset)
	var axis := offset.normalized()
	rotation = axis.angle()
	# Leave room to draw the seat one diameter out of a narrow gap.
	var reach := hull_radius + 3.0*seat.radius
	var closing := (seat.global_position-global_position).dot(axis)-reach
	if closing <= 0.1 and seat.clear_lane(global_position,axis,hull_radius+safe_margin):
		paths.invalidate()
		_strike_left = STRIKE_FX
		_strike_axis = axis
		return true
	if absf(closing) <= 0.1: return false
	var start := global_position
	move_and_collide((axis*closing).limit_length(speed*delta*(1.0+Terms.factor("chase"))))
	_animate_travel(delta,start.distance_to(global_position))
	return start.distance_squared_to(global_position) > 0.0001

func plan_attack(offset: Vector2, _delta: float) -> bool:
	return special.begin(self,offset)

func _remote_attack() -> bool:
	if not actor.try_raise_motors(encounter.rng): return false
	show_contact(true)
	actor.action_reported.emit(tr("%s调高了震动档位") % tr(title), &"enemy")
	return true

func _box_action(delta: float) -> void:
	# A remote command replaces the entire contact interval, not just its first frame.
	var strike := attack_wait <= 0.00001
	if strike:
		attack_wait = attack_interval
		_box_remote = actor.dodge_attack() or _remote_attack()
	if _box_remote: return
	if encounter.damage_player(BOX_DAMAGE_PER_SECOND * delta) > 0.0 and strike:
		show_contact(false)

func _drone_action() -> void:
	if stock == 0 or actor.dodge_attack():
		return
	if actor.hypnosis.drone_attack(actor, elite):
		show_contact(false)
		actor.action_reported.emit(tr("%s发出催眠脉冲") % tr(title), &"enemy")
		return
	if _remote_attack():
		return
	# Decide once per action. A hit that crosses the threshold cannot also bind.
	if encounter.support.grace<=0 and actor.stamina < actor.stamina_limit * DRONE_BIND_BELOW:
		if encounter.alert.add_random(actor.body, encounter.rng, true) != &"":
			show_contact(true)
			encounter.report_device_hit(12.0)
			stock -= 1
			if stock == 0:
				reload_left = 30.0
				encounter.call_box()
			status_changed.emit()
			return
	if encounter.damage_player(DRONE_HIT_DAMAGE) > 0.0:
		show_contact(false)
		actor.action_reported.emit("无人机撞击命中", &"enemy")

func show_contact(binding: bool, powered := false) -> void:
	if kind != Kind.TURRET:
		echo_action = true
		_strike_axis = global_position.direction_to(actor.global_position)
		_strike_left = STRIKE_FX
		_binding_fx = binding
	var effect := preload("res://factory/patrol_contact.gd").new()
	effect.binding = binding
	effect.powered = powered
	encounter.add_child(effect)
	effect.global_position = actor.global_position
	if kind != Kind.TURRET and sight.can_see(global_position, false, true):
		effect.source = effect.to_local(global_position)

func disengage() -> void:
	special.cancel(self)
	provoked_chase = false
	recoil = Vector2.ZERO
	reported_sighting = false
	pursuing_decoy = false
	spotted_for = 0.0
	memory_left = 0.0
	if mode in [Mode.CHASE, Mode.ESCORT, Mode.INVESTIGATE, Mode.LEGACY_COLLECT, Mode.SEARCH]:
		mode = Mode.RETURN
		_distance = _return_offset(_route.get_closest_offset(position - _start))
		status_changed.emit()

# Choose a free point along the same circuit without moving the unit.
# The shared grid excludes moving actors. They yield to each other in transit.
func _return_offset(offset: float) -> float:
	var grid: Paths.Grid = encounter.grid_for(self)
	var length := _route.get_baked_length()
	var step := hull_radius
	for i in 10:
		if step * i >= length: break
		var candidate := fposmod(offset + step * i, length)
		if grid.can_stand(_start + _route.sample_baked(candidate)):
			return candidate
	return offset

func _rejoin_ahead(offset := -1.0) -> void:
	_distance = offset if offset >= 0.0 else _return_offset(fposmod(_distance + hull_radius * 3.0, _route.get_baked_length()))
	if mode != Mode.RETURN:
		mode = Mode.RETURN
		status_changed.emit()

func _pass_unit(hit: KinematicCollision2D, motion: Vector2, waypoint: Vector2, grid: Paths.Grid) -> Vector2:
	var other = hit.get_collider()
	var center: Vector2 = other.global_position
	var step := motion.length()
	var tangent := hit.get_normal().orthogonal()
	# Keep right on head-on contact, otherwise follow the natural slide.
	if motion.dot(tangent) < -0.05 * step:
		tangent = -tangent
	# Check clearance beside the other hull, not just this frame's short step.
	var ahead := center.direction_to(waypoint)
	if hit.get_normal().dot(ahead) < 0.0:
		var side := ahead.orthogonal()
		if side.dot(tangent) < 0.0:
			side = -side
		side *= hull_radius + other.hull_radius + safe_margin
		if not grid.clear_between(global_position, center + side) and grid.clear_between(global_position, center - side):
			tangent = -tangent
	# Adjacent hulls can suggest opposite slides on successive ticks. Stay on
	# the chosen side while rounding the group, unless the lane closes.
	var frame := Engine.get_physics_frames()
	# Oncoming traffic already slides past on the right. Forcing a previous
	# direction on that pair can send both units sideways together.
	if frame <= other._travel_frame + 1 and motion.dot(other.transform.x) < -0.5 * step:
		_pass_frame = -2
		return tangent * step
	var passing := frame <= _pass_frame + 1
	if passing and tangent.dot(_pass_axis) < 0.0:
		tangent = -tangent
	_pass_frame = frame
	_pass_axis = tangent
	# Wait in a narrow pocket instead of bouncing between its edges.
	var probe := 2.0 * step
	if test_move(global_transform, tangent * probe):
		if (passing and frame < _pass_reverse_after) or test_move(global_transform, -tangent * maxf(hull_radius, probe)):
			return Vector2.ZERO
		_pass_reverse_after = frame + ceili(0.5 * Engine.physics_ticks_per_second)
		_pass_axis = -tangent
	return _pass_axis * step

# Only the last leg of a normal chase may stop short. Door queues and
# assignments still require the exact waypoint supplied by the encounter.
func _pursuit_step(target: Vector2, delta: float, grid: Paths.Grid) -> Vector2:
	var here := global_position
	var gap := here.distance_to(target)
	if target.distance_squared_to(_pursuit_goal) > 12.0 * 12.0:
		_travel_origin = here
		_pursuit_goal = target
		_best_gap = gap
		_detour_left = 0.0
		_flank_side = 1
		_stall = 0.0
	if _detour_left > 0.0:
		_detour_left -= delta
		if _detour_left > 0.0 and here.distance_squared_to(_detour) > 1.0 and (not grid.clear_between(here,target) or test_move(global_transform,(target-here).limit_length(12.0))):
			return _detour
		_detour_left = 0.0
	# Sideways oscillation at a shelf is not progress. Allow a real route
	# to swing wide while the unit is still advancing along its waypoints.
	if gap < _best_gap - 6.0 or here.distance_squared_to(_travel_origin) > 48.0 * 48.0:
		_best_gap = gap
		_travel_origin = here
		_stall = 0.0
	_stall += delta
	if _stall < REPATH_SECONDS: return target
	_stall = 0.0
	var axis := target.direction_to(here)
	for angle in [0, 45, -45, 90, -90, 135, -135, 180]:
		var point := target + axis.rotated(deg_to_rad(angle * _flank_side)) * (attack_radius - 1.0)
		if not grid.can_stand(point) or not grid.clear_between(here,point): continue
		if not sight.room.clear_between(point,target,eye_height): continue
		if test_move(global_transform,point-here): continue
		_detour = point
		_detour_left = minf(1.5,here.distance_to(point)/speed + .12)
		_flank_side *= -1
		return point
	# If neither side has a clear attack, take the closest reachable
	# approach and watch the opening instead of stepping back and forth.
	return target

func _travel_target(target: Vector2, delta: float) -> Vector2:
	var frame := Engine.get_physics_frames()
	var task := -1 if encounter.on_assignment(self) else int(mode)
	if frame > _travel_frame + 1 or _travel_mode != task or target == Vector2.INF:
		_pursuit_goal = Vector2.INF
		_pass_frame = -2
		_travel_mode = task
		_travel_origin = global_position
		_stall = 0.0
		_detour_left = 0.0
	_travel_frame = frame
	if target == Vector2.INF: return target
	if task == Mode.CHASE and not iron and target == last_seen:
		return _pursuit_step(target,delta,encounter.grid_for(self))
	if _pursuit_goal.is_finite():
		_pursuit_goal = Vector2.INF
		_detour_left = 0.0
		_stall = 0.0
	if _detour_left > 0.0:
		_detour_left -= delta
		if _detour_left > 0.0 and global_position.distance_squared_to(_detour) > 1.0:
			return _detour
		_detour_left = 0.0
		_travel_origin = global_position
	if global_position.distance_squared_to(_travel_origin) >= 12.0 * 12.0 or global_position.distance_squared_to(target) < 0.25:
		_travel_origin = global_position
		_stall = 0.0
		return target
	if _stall < REPATH_SECONDS and _stall + delta >= REPATH_SECONDS: paths.invalidate()
	_stall += delta
	if _stall < 2.0 * REPATH_SECONDS: return target
	_stall = 0.0
	_travel_origin = global_position
	# A blocked circuit point can be skipped. Assigned units keep their job.
	if task == Mode.RETURN:
		_rejoin_ahead()
		if position.distance_to(_start + _route.sample_baked(_distance)) < 48.0: return Vector2.INF
	var back := global_position.direction_to(target) * -20.0
	var side := back.orthogonal()
	for offset: Vector2 in [side, -side, back, back + side, back - side]:
		if not test_move(global_transform, offset):
			_detour = global_position + offset
			_detour_left = REPATH_SECONDS
			paths.invalidate()
			return _detour
	return target

func _table_approach(target: Vector2) -> Vector2:
	# Grid destinations must be outside the solid. Only choose edges within
	# reach, so a player at the far end makes the box go around the desk.
	var desk: Rect2 = actor.marker.table_bounds[actor.marker.overhead_table()]
	var grid: Paths.Grid = encounter.grid_for(self)
	var best := target
	var cost := INF
	for axis: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		var span := desk.size.dot(axis.abs()) * 0.5
		var tangent := axis.orthogonal()
		var width := desk.size.dot(tangent.abs()) * 0.5
		var edge := desk.get_center() + axis * (span + hull_radius + 1.0)
		var along := (target - edge).dot(tangent)
		for shift: float in [along, -width, width]:
			var point := edge + tangent * shift
			var gap := point.distance_to(target)
			if gap > _reach_under(desk): continue
			var score := global_position.distance_to(point) + gap
			if score >= cost or not grid.can_stand(point): continue
			cost = score
			best = point
	return best

func move_toward_point(target: Vector2, delta: float, travel_speed := -1.0) -> void:
	var at_table := kind == Kind.BOX and not pursuing_decoy and actor and target == actor.global_position and actor.under_table()
	if at_table: target = _table_approach(target)
	# Investigation and last-sighting searches already have a short time limit.
	if mode not in [Mode.SEARCH, Mode.INVESTIGATE]:
		target = _travel_target(target, delta)
	if target == Vector2.INF:
		return
	var approach := mode == Mode.INVESTIGATE and target == sound_origin
	var grid: Paths.Grid = encounter.grid_for(self)
	var closing := mode == Mode.CHASE and _pursuit_goal.is_finite() and target == last_seen
	# Only defer to the encounter's grid builder while its physics loop is running.
	var background: bool = mode in [Mode.PATROL, Mode.INVESTIGATE] \
			and encounter.is_physics_processing() and not encounter.on_assignment(self)
	var waypoint := paths.waypoint(global_position, target, grid, delta, approach or closing or at_table, background)
	if waypoint == Vector2.INF:
		return
	if mode==Mode.CHASE: delta *= 1.0+Terms.factor("chase")
	var motion := (waypoint - global_position).limit_length((speed if travel_speed < 0.0 else travel_speed) * delta)
	if motion.length_squared() < 0.000001:
		if closing: face_last_sighting()
		# A blocked threshold may have no reachable path to the far side.
		var toward := target - global_position
		if collision_mask & Item.Height.LOW and toward.length_squared() > 0.25:
			var probe := move_and_collide(toward.limit_length(10.0), true)
			if probe and probe.get_collider() is Stool:
				if probe.get_travel().length() > 0.1:
					move_and_collide(probe.get_travel().limit_length(speed * delta))
				else:
					probe.get_collider().kick(toward)
		return
	rotation = motion.angle()
	# Both units can advance during the same tick. Reserve just one step each.
	var ahead := move_and_collide(motion * 2.0, true)
	if not ahead:
		global_position += motion
	elif ahead.get_collider() in encounter.units:
		# Sweep from behind a partner already watching the same sighting.
		var other = ahead.get_collider()
		if mode == Mode.SEARCH and other.mode == Mode.SEARCH and other._look_time > 0.0 \
				and other.last_seen.is_equal_approx(last_seen) and has_line_to(last_seen):
			return
		move_and_collide(_pass_unit(ahead, motion, waypoint, grid))
		if mode == Mode.RETURN and not encounter.on_assignment(self) \
				and position.distance_to(_start + _route.sample_baked(_distance)) < hull_radius * 2.5:
			_rejoin_ahead()
	else:
		var hit := move_and_collide(motion)
		if hit:
			if hit.get_collider() is Stool:
				hit.get_collider().kick(motion)
			var slide := hit.get_remainder().slide(hit.get_normal())
			if mode in [Mode.PATROL, Mode.RETURN, Mode.ESCORT]:
				# After passing another hull, spend the remaining step along the
				# wall up to the waypoint, even on a nearly head-on approach.
				slide = (waypoint - global_position).slide(hit.get_normal()).limit_length(hit.get_remainder().length())
			move_and_collide(slide)
	_animate_travel(delta, motion.length())

func finish_hunt() -> void:
	if hunt_route < 0: return
	hunt_route = -1
	hunt_stop = 0
	if mode == Mode.PATROL:
		# The unit may be in another room, far from its original circuit.
		_distance = _route.get_closest_offset(position - _start)
		mode = Mode.RETURN
		status_changed.emit()

func _hunt(delta: float) -> void:
	# Pickups pause the tour, but combat, assignments and investigations still take priority.
	if collecting():
		_animate_travel(delta, 0.0)
		return
	var routes = encounter.hunt_routes
	if mode == Mode.RETURN or hunt_route < 0:
		# A change of tour can begin and end in PATROL within one physics tick.
		_travel_frame = -2
		_look_time = 0.0
		_blocked_time = 0.0
		hunt_anchor = global_position
		if mode == Mode.RETURN:
			mode = Mode.PATROL
			status_changed.emit()
	if hunt_route < 0:
		hunt_route = routes.pick_hunt(self,encounter.units)
		hunt_lap += 1
	var route: PackedVector2Array = routes.hunts[hunt_route]
	var target: Vector2 = encounter.orders.target(self,route[hunt_stop])
	var distance := global_position.distance_squared_to(target)
	if distance <= 12.0 * 12.0:
		# Sweep from the direction of arrival, leaving sight checks active.
		var sweep := deg_to_rad(60.0)
		var facing := rotation - sweep * sin(TAU * _look_time / LOOK_SECONDS)
		_look_time += delta
		rotation = facing + sweep * sin(TAU * _look_time / LOOK_SECONDS)
		_animate_travel(delta,0.0)
		if _look_time < LOOK_SECONDS: return
	elif distance > 110.0 * 110.0 or not routes.being_searched(target,encounter.units):
		move_toward_point(encounter.door_waypoint(self,target),delta)
		# Small oscillations at a jammed doorway do not count as progress.
		if global_position.distance_squared_to(hunt_anchor) >= 12.0 * 12.0:
			hunt_anchor = global_position
			_blocked_time = 0.0
		_blocked_time += delta
		if _blocked_time < BLOCKED_SECONDS: return
	_look_time = 0.0
	_blocked_time = 0.0
	hunt_anchor = global_position
	if encounter.orders.visited(self,distance <= 12.0 * 12.0): return
	var next: int = routes.next_stop(self,encounter.units)
	if next < route.size():
		hunt_stop = next
	else:
		hunt_route = routes.pick_hunt(self,encounter.units)
		hunt_lap += 1
		hunt_stop = 0

func _patrol(delta: float) -> void:
	# Only idle patrols stop. Sight, pursuit and escort keep priority.
	if collecting():
		_animate_travel(delta, 0.0)
		return
	var next := fposmod(_distance + speed * delta, _route.get_baked_length())
	if not _hall_circuit:
		var ahead := fposmod(next + 36.0, _route.get_baked_length())
		var point := _start + _route.sample_baked(ahead)
		var waypoint: Vector2 = encounter.door_waypoint(self, point)
		if waypoint == Vector2.INF: return
		if waypoint != point and encounter._room_door(point):
			# Follow the entry lane or yield, then rejoin inside the room.
			_rejoin_ahead(ahead)
			move_toward_point(waypoint, delta)
			return
	var pose := _route.sample_baked_with_rotation(next)
	var motion := _start + pose.origin - position
	var hit := move_and_collide(motion, true)
	if hit:
		# Rejoin a little farther along the circuit via the normal return steering.
		_rejoin_ahead()
	else:
		position += motion
		rotation = pose.get_rotation()
		_distance = next
		_animate_travel(delta, motion.length())

func _animate_travel(delta: float, distance: float) -> void:
	if distance > 0.0:
		_drive = minf(1.0, _drive + delta * 14.0)
	_anim = fposmod(_anim + (delta * 20.0 if kind == Kind.DRONE else distance * 0.44), 4.0)

# The cone is world-space geometry. Player movement alone cannot change it.
func _sync_beam() -> void:
	if down_left > 0.0 or health <= 0:
		if _beam_revision != -1:
			_beam_revision = -1
			_visible_sector.clear()
			_beam.queue_redraw()
		return
	var chasing := mode == Mode.CHASE
	var revision: int = sight.room.cover_revision
	if _beam_pose != global_transform or _beam_height != eye_height or _beam_revision != revision:
		_beam_pose = global_transform
		_beam_height = eye_height
		_beam_revision = revision
		_visible_sector = field_of_view()
	elif chasing == _beam_chasing:
		return
	_beam_chasing = chasing
	_beam.queue_redraw()

func field_of_view() -> Array[PackedVector2Array]:
	if down_left > 0.0 or health <= 0:
		return []
	return sight.room.view_from(global_position, global_transform * _sector, eye_height, (heights & Item.Height.LOW) == 0)

func survey_bounds() -> Rect2:
	return Rect2(global_position - Vector2(10,10), Vector2(20,20))

func is_stunned() -> bool:
	return down_left > 0.0 and (dazzle_stun or down_duration > DOWN_SECONDS)

func description() -> String:
	var state: String = ["巡逻", "追踪", "返回巡逻路线", "押送", "调查声源", "返回巡逻路线", "搜寻目标"][mode]
	if encounter and encounter.on_assignment(self):
		state = encounter.assignment_label(self)
	if health <= 0 or down_left > 0.0:
		state = "停机" if health <= 0 else ("眩晕" if is_stunned() else "倒地")
		if boot_left > 0.0: state = "重启中"
		elif repair_left > 0.0: state = "维修中"
	state = tr(state)
	if kind == Kind.DRONE:
		state += tr(" · 装填中") if reload_left > 0.0 else tr(" · 余量 %d/%d") % [stock,stock_limit]
	return tr("%s\n生命 %d / %d\n视野　%d° · %s 米\n攻击半径　%s 米") % [state + resistance_text(), health, max_health, roundi(view_degrees), String.num(view_distance / UNITS_PER_METRE, 1), String.num(attack_radius / UNITS_PER_METRE, 1)]

func _draw_beam() -> void:
	var tint := Color("#73deec32") if kind == Kind.DRONE else Color("#f8bc6935")
	_beam.draw_set_transform_matrix(_beam.global_transform.affine_inverse())
	Geometry.paint_regions(_beam, _visible_sector, tint)
	if mode == Mode.CHASE and health > 0 and down_left <= 0.0:
		_beam.draw_arc(global_position, attack_radius, 0, TAU, 60, Color("#f6a2859c"), 0.7, true)

func _draw_stun() -> void:
	# Use the saved remaining time so the orbit also stops during pause.
	var elapsed := down_duration - down_left
	var fade := minf(1.0, down_left / 0.5)
	for i in 3:
		var dir := Vector2.from_angle(elapsed * 3.6 + i * TAU / 3)
		var point := Vector2(0, -7) + dir * Vector2(10, 2.6)
		var size := (2.25 + dir.y * 0.65) * fade
		Style.spark(self, point, size * 1.5, Color("#172435"))
		Style.spark(self, point, size, Color("#98fff2"))
		draw_circle(point, size * 0.24, Color.WHITE, true, -1, true)

func _draw_drive(flying: bool, pulse: float) -> void:
	var light := Color("#8eeaff") if flying else Color("#ffcd79")
	if pulse > 0.0:
		light = Color("#ffe18c") if _binding_fx else Color("#ff8964")
	var nose := Vector2(6.4 if flying else 8.4, 0)
	draw_circle(nose, 2.4 + pulse * 3.0, Color(light, 0.14 + pulse * 0.24), true, -1, true)
	draw_line(nose + Vector2.UP * 1.4, nose + Vector2.DOWN * 1.4, light, 1.0, true)
	if pulse > 0.0:
		var reach := 4.0 + 5.0 * (1.0 - pulse)
		draw_arc(nose, reach, -0.94, 0.94, 14, Color(light, pulse), 1.3, true)
	for side: float in [-1.0, 1.0]:
		if flying:
			for axle: float in [-1.0, 1.0]:
				var rotor := Vector2(axle, side) * 7.2
				var phase := _drive_phase * side * axle * 5.0
				draw_arc(rotor, 4.2, phase, phase + 1.35, 10, Color(light, 0.45 + 0.4 * _drive), 0.7, true)
		if _drive < 0.04: continue
		var tail := Vector2(-8.2, side * (7.2 if flying else 6.8))
		var cycle := fposmod(_drive_phase * 1.6 + side * 0.23, 1.0)
		if flying:
			draw_line(tail, tail + Vector2(-_drive * (5.0 + cycle * 4.0), side), Color(light, _drive * 0.46), 0.65, true)
		else:
			draw_circle(tail + Vector2(-cycle * 8.0, side * cycle * 2.0), 0.6 + cycle, Color(0.83,0.76,0.59,_drive * (1.0-cycle)*0.48), true, -1, true)

func _draw() -> void:
	special.draw(self)
	var flying := kind == Kind.DRONE
	var active := health > 0 and down_left == 0.0
	var wreck := 1.0 - _flash_left / SHUTDOWN_FLASH if health <= 0 else 0.0
	var tilt := lerpf(_wreck_tilt, 1.0, smoothstep(0.0, 0.72, wreck)) if health <= 0 else _tilt
	var hit := _flash_left / HIT_FLASH if health > 0 else maxf(0.0, 1.0 - wreck * 4.0)
	var strike_fx := _strike_left / STRIKE_FX if active else 0.0
	var thrust := sin((1.0 - strike_fx) * TAU) * strike_fx
	var offset := Vector2(1.8 * tilt, 0) + (_strike_axis * thrust * (5.5 if flying else 3.6) + _impact_axis * hit * 2.4).rotated(-global_rotation)
	var roll := tilt * 0.74 + hit * sin(hit * 9.0) * 0.23
	var scale_y := 1.0 - 0.52 * tilt
	var charge := special.windup(flying)
	offset.x -= charge * (4.0 if flying else 2.0)
	scale_y += charge * 0.12
	if special.phase == special.Phase.RECOVER:
		var brake := sin(PI*special.left/special.duration)
		offset.x -= brake * (3.0 if flying else 1.6)
		roll -= brake * 0.12
	var lift := Vector2(0.4, 0.6)
	if flying:
		var height := 1.0 if flight_height == Item.Height.HIGH else 0.56
		lift += Vector2(1.8, 3.2) * height * (1.0 - tilt)
		var hover := (sin(_drive_phase) * 0.86 - height + thrust * 2.0) * (1.0 - tilt)
		hover -= 2.6*charge
		if special.phase == special.Phase.AIM: hover -= 4.0*(1.0-special.left/special.duration)
		offset += Vector2.DOWN.rotated(-global_rotation) * hover
		scale_y -= _drive * 0.08
	else:
		roll += _drive * sin(_anim * PI) * 0.035
		scale_y -= thrust * 0.12
	if health <= 0:
		var bounce := sin(PI * smoothstep(0.55, 1.0, wreck))
		roll += bounce * 0.15
		offset += Vector2.UP.rotated(-global_rotation) * bounce
	draw_set_transform(lift.rotated(-global_rotation), -global_rotation, Vector2(1.0, 0.76))
	draw_circle(Vector2.ZERO, 8.5, Color("#17252946"), true, -1, true)
	draw_set_transform(offset, roll, Vector2(1.0 + thrust * 0.12, scale_y))
	var art := DroneArt if flying else BoxArt
	var size := Vector2.ONE * (28.0 if flying else 24.5)
	var frame := Rect2(int(_anim) * art.get_height(), 0, art.get_height(), art.get_height())
	var tint := Color.WHITE.lerp(Color("#687077"), tilt if health <= 0 else 0.0).lerp(Color("#ffac88"), hit)
	draw_texture_rect_region(art, Rect2(-size*0.5, size), frame, tint)
	if active: _draw_drive(flying, strike_fx)
	draw_set_transform(Vector2.ZERO, -global_rotation)
	if boot_left > 0.0:
		var elapsed := 3.0 - boot_left
		var pulse := fmod(elapsed * 2.0,1.0)
		draw_arc(Vector2.ZERO,13.0+5.0*pulse,0.0,TAU,36,Color(1.0,0.67,0.2,1.0-pulse),1.2,true)
		draw_arc(Vector2.ZERO,12.0,-PI*0.5,TAU*elapsed/3.0-PI*0.5,36,Color("#ffce76"),1.5,true)
		draw_circle(Vector2(0,-7),1.8,Color("#fff2b2"))
	if encounter and encounter.field.unit == self:
		var progress: float = encounter.field.progress()
		draw_arc(Vector2.ZERO,14.0,-PI/2,TAU-PI/2,36,Color("#102334"),2.6,true)
		draw_arc(Vector2.ZERO,14.0,-PI/2,TAU*progress-PI/2,36,Color("#ffda85") if encounter.field.charged else Color("#74eddc"),1.5,true)
	elif spotted_for > 0.0 and spotted_for < SPOT_SECONDS and mode != Mode.CHASE and health > 0 and down_left <= 0.0:
		draw_rect(Rect2(-8, -16, 16, 2), Color("#192430"))
		draw_rect(Rect2(-8, -16, 16 * spotted_for / SPOT_SECONDS, 2), Color("#ffca74"))
	_draw_status(size.y * 0.5 + 0.8)

func _draw_status(y: float) -> void:
	if health > 0 and down_left <= 0.0 and collecting():
		var top := y-4.0 if iron else -23.0
		var face := Style.stack_face(pickup_target.item)
		draw_circle(Vector2(-14,top+1.5), 5.6, Color("#152334"))
		face.icon.draw_rect(get_canvas_item(), Rect2(-18.5,top-3,9,9), false)
		draw_rect(Rect2(-9,top,20,3), Color("#152334"))
		draw_rect(Rect2(-8.5,top+0.5,19*pickup_elapsed/PICKUP_SECONDS,2), Color("#81edcf"))
	var hp_track := Rect2(-9, y, 18, 2.4)
	if elite:
		var badge := hp_track.position + Vector2(-3.6, 1.2)
		draw_circle(badge, 3.7, Color("#192430"))
		draw_colored_polygon(PackedVector2Array([badge+Vector2.UP*3, badge+Vector2.RIGHT*2.4,
			badge+Vector2.DOWN*3, badge+Vector2.LEFT*2.4]), Color("#ffcf65"))
	draw_rect(hp_track, Color("#192430"))
	if health > 0:
		var hp_fill := hp_track.grow(-0.45)
		hp_fill.size.x *= float(health) / max_health
		draw_rect(hp_fill, Color("#ffcf65") if elite else Color("#e88c78"))
	if down_left > 0.0:
		draw_rect(Rect2(-8, -14, 16, 2), Color("#152334"))
		if is_stunned(): _draw_stun()
		var fill := Color("#ffca74") if down_left < 0.5 else Color("#9fe1d4")
		draw_rect(Rect2(-7.6, -13.6, 15.2 * (1.0 - down_left / down_duration), 1.2), fill)
		if down_left < 0.5:
			var rise := 1.0 - down_left / 0.5
			for side in [-1, 1]:
				var p := Vector2(side * 11.0, -5.0 - 4.0 * rise)
				draw_polyline(PackedVector2Array([p + Vector2(-2.3,2), p, p + Vector2(2.3,2)]), Color(0.8,1.0,0.93,sin(rise * PI)), 1.0, true)
	if _flash_left > 0.0 and health == 0:
		var fade := _flash_left / SHUTDOWN_FLASH
		if kind != Kind.TURRET and fade < 0.55:
			var dust := fade / 0.55
			draw_set_transform(Vector2(0, 3), -global_rotation, Vector2(1, 0.43))
			draw_arc(Vector2.ZERO, 8.0 + (1.0 - dust) * 10.0, 0, TAU, 32, Color(0.88,0.78,0.6,dust * 0.65), 1.1, true)
			draw_set_transform(Vector2.ZERO, -global_rotation)
		var spread := 1.0 - fade * fade
		for i in 8:
			var ray := Vector2.from_angle(i * PI / 4.0 + 0.21)
			var tip := ray * (4.0 + spread * (8 + i % 3 * 3)) + Vector2.DOWN * 5.0 * spread * spread
			draw_line(tip - ray * fade * 4.0, tip, Color(1.0,0.72,0.31,fade), 1.0, true)
			draw_circle(tip, 0.9 * fade, Color(1.0,0.96,0.83,fade), true,-1,true)
	elif _flash_left > 0.0:
		if kind != Kind.TURRET:
			var fade := _flash_left / HIT_FLASH
			for i in 5:
				var ray := Vector2.from_angle((-_impact_axis).angle() + (i - 2) * 0.58)
				var point := ray * (8.0 + (1.0 - fade) * (6 + i % 2 * 3))
				draw_line(point, point + ray * 4.0 * fade, Color(1.0,0.88,0.63,fade), 1.25, true)
		draw_arc(Vector2.ZERO, hull_radius + 1.8, 0, TAU, 32, Color(1.0, 0.77, 0.53, _flash_left / HIT_FLASH), 0.7, true)
