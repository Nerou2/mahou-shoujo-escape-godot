extends "res://factory/patrol.gd"

enum Act { FREE, CLAW, SWEEP, PULSE, WINDUP, CHARGE, HOLD, BREACH, JAB, LEAD, HAMMER, ANCHOR, DEPLOY, RETRACT }
const Openable := preload("res://factory/openable.gd")
const Lanes := preload("res://factory/iron_lanes.gd")
const MAX_HP := 432
const WALL_STUN := 2.0
const HAMMER_RADIUS := 60.0
const CORE_RADIUS := 25.0
const SWEEP_HALF := PI * 105 / 180
# Windup, cooldown, heat. Anchor timing belongs to the shared tether.
const MOVES := {
	Act.CLAW: Vector3(.9,4,20), Act.JAB: Vector3(.45,2.6,10),
	Act.LEAD: Vector3(.9,5,20), Act.SWEEP: Vector3(.72,4,20),
	Act.HAMMER: Vector3(1.2,9,30), Act.WINDUP: Vector3(.9,8,30),
	Act.PULSE: Vector3(.72,12,25), Act.ANCHOR: Vector3(.8,16,15)
}
const PEEK_LIMIT := 3
const DECOY_GRACE := .25
const GRABS := [Act.CLAW,Act.JAB,Act.LEAD]
const Tactics := preload("res://factory/iron_tactics.gd")
const PEEK_WINDOW := Tactics.MEMORY
var tactics := Tactics.new()
var tactical_state: Dictionary:
	get: return tactics.snapshot()
	set(value): tactics.restore(value)
var shield_source := Vector2.ZERO
const SHIELD_DURATION := 5.0
const SHIELD_COOLDOWN := 10.0
const DEPLOY_WINDUP := 2.0
const DEPLOY_RECOVERY := 1.25
# Leave room for the gun and its ammo strip above the shield bearer.
const DEPLOY_RANGE := 62.0
const SHIELD_HALF := PI/3
const SHIELD_RADIUS := 23.0
const TIMERS := ["shield_left","shield_cooldown","peek_left","overheat","interrupt_guard","rest","idle_heat","lane_wait","withdraw","lure_time","peace"]
var lanes := Lanes.new()
var phase := 1
var heat := 0.0
var overheat := 0.0
var interrupt_guard := 0.0
var rest := 0.0
var idle_heat := 0.0
var shield_road := Vector2.ZERO
var shield_left := 0.0
var shield_cooldown := 0.0
var deploy_pending := false
var peek_left := 0.0
var peek_road := Vector2.ZERO
var peek_out := false
var peek_count := 0
var watch_point := Vector2.ZERO
var lane_wait := 0.0
var withdraw := 0.0
var lure_time := 0.0
var decoy_lost := 0.0
var recognized_decoy := false
var last_move := Act.FREE
var prior_move := Act.FREE
var fooled := 0
var cooldowns := {}
var misses := 0
var follow := false
var _track := Vector2.ZERO
var _last_point := Vector2.INF
const IronArt := preload("res://factory/iron_art.gd")
const GraspUI := preload("res://factory/capture_arm_controls.gd")
const REQUIRED_FIELDS := ["act","left","aim","cycle","upgrade","capture","hp","turn","fault","introduced","distant"]
const FIELDS := REQUIRED_FIELDS + TIMERS + ["tactical_state","shield_source","shield_road","deploy_pending","peek_road","peek_out","peek_count","watch_point","recovery","phase","heat","cooldowns","misses","follow","fooled","last_move","prior_move","decoy_lost","recognized_decoy"]
const CHARGE_SPEED := 210.0
const WINDUP_TIME := .9
const STRIKE_TIME := .72
const CLAW_RADIUS := 12.0
const SWEEP_RADIUS := 47.0
const PULSE_RADIUS := 96.0
const RECOVERY_PER_SECOND := 6.0
const HP := [24.0,24.0]
const INTERVAL := [4.0,3.0]
var tier: int:
	get: return int(upgrade >= 4)
var act := Act.FREE
var left := 0.0
var aim := Vector2.ZERO
var cycle := 0
var upgrade := 0
var capture := 0
var hp := 24.0
var turn := 0
var fault := 0.0
var introduced := false
var distant := 0.0
var panel
var controls
var world
var _art := IronArt.new()

static func valid_state(state: Variant, door_count: int) -> bool:
	if not state is Dictionary or not state.has_all(REQUIRED_FIELDS) or state.act not in Act.values() or state.act == Act.ANCHOR: return false
	if not state.aim is Vector2 or not state.aim.is_finite() or not state.introduced is bool: return false
	for key in ["left","hp","fault","distant"]:
		if not state[key] is float or not is_finite(state[key]) or state[key] < 0: return false
	for key in TIMERS + ["heat"]:
		if state.has(key) and (not state[key] is float or not is_finite(state[key]) or state[key]<0): return false
	if not state.get("peek_count",0) is int or state.get("peek_count",0) not in [0,1,2,PEEK_LIMIT]: return false
	if not state.get("peek_out",false) is bool or state.get("peek_left",0.0)>PEEK_WINDOW: return false
	if state.has("tactical_state") and not Tactics.valid(state.tactical_state,door_count): return false
	for key in ["last_move","prior_move"]:
		var previous = state.get(key,Act.FREE)
		if not previous is int or (previous!=Act.FREE and not MOVES.has(previous)): return false
	if not state.get("recognized_decoy",false) is bool: return false
	var lost = state.get("decoy_lost",0.0)
	if not lost is float or not (lost>=0 and lost<=DECOY_GRACE): return false
	for key in ["shield_source","shield_road","peek_road","watch_point"]:
		if state.has(key) and (not state[key] is Vector2 or not state[key].is_finite()): return false
	if state.get("peek_count",0)>0 or state.get("peek_out",false):
		if not state.has("peek_road") or state.get("peek_left",0.0)<=0: return false
	var shield = state.get("shield_left",0.0)
	var recharge = state.get("shield_cooldown",0.0)
	if shield>SHIELD_DURATION or recharge>SHIELD_COOLDOWN or shield>recharge: return false
	if shield>0 and not state.has("shield_road"): return false
	if not state.get("deploy_pending",false) is bool: return false
	if state.act in [Act.DEPLOY, Act.RETRACT]:
		if state.get("deploy_pending",false) or state.left>(DEPLOY_WINDUP if state.act==Act.DEPLOY else DEPLOY_RECOVERY): return false
	if state.get("heat",0.0)>100 or state.get("overheat",0.0)>5: return false
	if not state.get("phase",1) is int or state.get("phase",1) not in [1,2,3]: return false
	for key in ["misses","fooled"]:
		if not state.get(key,0) is int or state.get(key,0) not in [0,1,2]: return false
	if not state.get("follow",false) is bool or not state.get("cooldowns",{}) is Dictionary: return false
	for move in state.get("cooldowns",{}):
		var timer = state.cooldowns[move]
		if not move is int or not MOVES.has(move) or not timer is float or not is_finite(timer) or timer<0 or timer>MOVES[move].y: return false
	var fraction = state.get("recovery",0.0)
	if not fraction is float or not is_finite(fraction) or fraction < 0 or fraction >= 1: return false
	for key in ["cycle","turn","upgrade","capture"]:
		if not state[key] is int or state[key]<0: return false
	if state.cycle>4 or state.turn>3 or state.upgrade>4 or state.capture>100: return false
	if state.has("grasp") != (state.act==Act.HOLD): return false
	if state.act==Act.BREACH and not state.has("panel_index"): return false
	if state.has("panel_index") and (not state.panel_index is int or state.panel_index<0 or state.panel_index>=door_count): return false
	return true

func _ready() -> void:
	iron = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	max_health = MAX_HP
	speed = 28.8
	view_degrees = 210
	view_distance = 156
	world = get_parent().get_parent()
	lanes.bind(world)
	tree_exiting.connect(lanes.barrier.queue_free)
	super()
	actor.decoy_cast.connect(_new_projection)
	if world.capture_arms.size():
		controls = world.capture_arms[0].controls
	else:
		controls = GraspUI.new()
		world.get_node("Overlay/Location").add_child(controls)

func _sync_collision() -> void:
	super()
	collision_mask |= Lanes.LAYER

func restore_ai() -> void:
	phase = maxi(phase,phase_for_health())
	global_position = lanes.redirect(global_position)
	_art.deploy_site = _deployment_site() if act==Act.DEPLOY else Vector2.INF
	if not lanes.edges.has(peek_road): _forget_peeks()
	if shield_road!=Vector2.ZERO and not lanes.edges.has(shield_road): shield_left = 0

func phase_for_health() -> int:
	return 3 if health * 3 <= max_health else 2 if health * 3 <= max_health*2 else 1

func push_back(motion: Vector2) -> void:
	# A heavy chassis slides a short distance. Repeated hits cannot freeze a windup.
	if act != Act.FREE or special.phase != special.Phase.IDLE or down_left>0:
		move_and_collide(motion.limit_length(3))
	else:
		super(motion.limit_length(5))

func take_hit(damage: int, knock_down: bool, duration := DOWN_SECONDS, source := HitSource.DIRECT) -> void:
	if health <= 0: return
	peace = 0
	if damage>0 and down_left<=0 and not pursuing_decoy: tactics.hit_left = Tactics.STALL
	if knock_down and source!=HitSource.DAZZLE:
		knock_down = interrupt_guard <= 0 and down_left <= 0
		if knock_down:
			duration = minf(duration,.6)
			interrupt_guard = 3
	if source != HitSource.FIXED_DIRECT and (fault > 0 or overheat > 0): damage = roundi(damage*1.5)
	if health <= damage or knock_down:
		if health <= damage or act not in [Act.DEPLOY,Act.RETRACT]: shield_left = 0
		deploy_pending = false
		release()
	super(damage,knock_down,duration,source)
	if health > 0 and phase_for_health() > phase:
		phase = phase_for_health()
		status_changed.emit()
	grip_damage(damage)

func controlling() -> bool:
	return act in [Act.CLAW,Act.JAB,Act.LEAD,Act.HOLD,Act.SWEEP,Act.HAMMER,Act.WINDUP,Act.CHARGE] or special.phase!=special.Phase.IDLE

func release() -> void:
	if actor.capture_arm == self:
		if encounter.can_engage() and not actor.being_escorted:
			encounter.support.grace = encounter.support.GRACE
		_art.resolve(self,actor.global_position,false)
		actor.capture_arm = null
		controls.detach()
	act = Act.FREE
	panel = null
	attack_wait = 1.2 if phase < 3 else .7
	follow = false
	capture = 0

func break_free() -> void:
	release()
	upgrade = maxi(0,upgrade-1)
	fault = 6
	down_left = 6
	down_duration = 6
	world.miracle.say("break")

func grip_damage(amount: float) -> void:
	if act != Act.HOLD: return
	var before := hp
	hp = maxf(0,hp-ceili(amount))
	actor.reveal_on_damage(before - hp)
	if hp <= 0: break_free()

func _can_grab() -> bool:
	return not actor.capture_arm and not actor.being_escorted and actor.invisible_left<=0 and not actor.body.miracle_rank

func grab() -> void:
	if not _can_grab(): return
	act = Act.HOLD
	hp = HP[tier]
	capture = 30+upgrade*5
	left = INTERVAL[tier]
	cycle = 0
	actor.pin_to_arm(self)
	controls.attach(self)
	world.miracle.say("caught")

func _fit(allow_k9 := true) -> bool:
	var body := actor.body
	var rng: RandomNumberGenerator = encounter.rng
	var grade := clampi(2+int(upgrade>=2)+int(upgrade>=4),2,4)
	var point: StringName = encounter.alert.add_random(body, rng, false, upgrade >= 3, grade, allow_k9)
	var piece = body.binding_at(point)
	if piece and not piece.k9_spec.is_empty(): return true
	if piece and upgrade:
		body.fit_site(point,minf(piece.MAX_TIGHTEN_RATIO,encounter.alert.fit+.2))
	return false

func _cycle() -> void:
	actor.preserve_arm_cast()
	capture = mini(100,capture+[15,10,15,10,10][cycle])
	match cycle:
		1:
			var fitted_paw := _fit()
			_fit(not fitted_paw)
		2:
			if encounter.alert.value < 100 and Actor.Body.K9.hind(actor.body) and not Actor.Body.K9.front(actor.body):
				_fit()
			elif actor.body.can_wear_armbinder():
				var kind := Actor.Body.Binding.Kind.REINFORCED_ARMBINDER if upgrade>=2 else Actor.Body.Binding.Kind.ARMBINDER
				if actor.body.primary_family == Actor.Body.Binding.Family.ROPE:
					kind = encounter.alert.choose_sleeve(actor.body,kind,encounter.rng,3)
				actor.body.equip_binding(&"armbinder",kind,false,upgrade>=3,true)
			else: _fit()
		3:
			actor.body.refill_beads()
			actor.recharge_equipment(true)
		4: upgrade = mini(upgrade+1,4)
	cycle = (cycle+1)%5
	left = 3.0 if capture>=100 else INTERVAL[tier]

func _can_reach_panel(door: Openable) -> bool:
	if door == encounter.exit_gate or global_position.distance_squared_to(door.global_position) > 85.0 * 85.0: return false
	return sight.room.clear_between(global_position,door.global_position,0,door)

func breach(door) -> void:
	if act != Act.FREE or not _can_reach_panel(door): return
	panel = door
	act = Act.BREACH
	rotation = global_position.angle_to_point(door.global_position)
	left = 4.0

func _clear_prediction() -> void:
	_last_point = Vector2.INF
	_track = Vector2.ZERO
	distant = 0
	follow = false

func age_sighting(delta: float) -> bool:
	memory_left = maxf(0,memory_left-delta)
	return memory_left<=.00001

func _end_pursuit() -> void:
	_clear_prediction()
	tactics.end_pursuit()
	lane_wait = 0
	lure_time = 0
	decoy_lost = 0

func lose_actor() -> void:
	if pursuing_decoy: return
	# A launched charge keeps its trajectory. Only uncommitted strikes lose aim.
	if MOVES.has(act): _finish(false)
	if mode==Mode.CHASE: _end_pursuit()
	super()

func disengage() -> void:
	deploy_pending = false
	if act!=Act.FREE: release()
	_end_pursuit()
	super()

func _physics_process(delta: float) -> void:
	_art.advance(delta)
	if shield_left>0:
		shield_left = maxf(0,shield_left-delta)
		if not encounter.can_engage() or act==Act.HOLD or (shield_road!=Vector2.ZERO and sees_actor() and not _near_lane(shield_road)):
			shield_left = 0
	if shield_left<=0: deploy_pending = false
	shield_cooldown = maxf(0,shield_cooldown-delta)
	tactics.advance(self,delta)
	fault = maxf(0,fault-delta)
	overheat = maxf(0,overheat-delta)
	interrupt_guard = maxf(0,interrupt_guard-delta)
	rest = maxf(0,rest-delta)
	if withdraw > 0:
		withdraw = maxf(0,withdraw-delta)
		if withdraw<=0: _forget_peeks()
	elif peek_left > 0 and (peek_count < PEEK_LIMIT or peek_out):
		peek_left = maxf(0,peek_left-delta)
		if peek_left<=0: _forget_peeks()
	if peek_left>0 and (not encounter.can_engage() or act==Act.HOLD or (withdraw<=0 and (mode not in [Mode.CHASE,Mode.SEARCH] or pursuing_decoy))):
		_forget_peeks()
	for move in cooldowns:
		cooldowns[move] = maxf(0,cooldowns[move]-delta)
	var tracking := mode==Mode.CHASE and not pursuing_decoy
	var attacking := MOVES.has(act) or special.phase!=special.Phase.IDLE
	if tracking and sees_actor():
		var point := actor.global_position
		_look_time = 0.0
		if health>0 and encounter.can_engage():
			_observe_peek(point)
			# The final charge windup uses the locked sighting for its travel distance.
			if attacking:
				if act!=Act.WINDUP: last_seen = point
				memory_left = tracking_seconds()
		if _last_point.is_finite():
			_track = _track.lerp(((point-_last_point)/delta).limit_length(70),1-exp(-delta*4))
		_last_point = point
	else:
		_clear_prediction()
		if tracking and attacking: age_sighting(delta)
	if act == Act.FREE and special.phase == special.Phase.IDLE:
		idle_heat += delta
		if idle_heat > 3 and heat < 100: heat = maxf(0,heat-delta*(2.5 if phase==3 else 5.0))
	else: idle_heat = 0
	super(delta)
	if health > 0 and heat >= 100 and act in [Act.FREE,Act.HOLD] and special.phase == special.Phase.IDLE:
		release()
		heat = 0
		shield_left = 0
		overheat = 5
		down_duration = maxf(5,down_left)
		down_left = down_duration
		status_changed.emit()
	_recover(delta)
	if not introduced and health>0 and visible:
		introduced = true
		world.miracle.say("sight")

func _recover(delta: float) -> void:
	_advance_recovery(delta, RECOVERY_PER_SECOND if act == Act.FREE else 0.0)

func shield_axis() -> Vector2:
	return global_position.direction_to(shield_source if shield_road==Vector2.ZERO else lanes.edges[shield_road])

func _near_lane(road: Vector2) -> bool:
	return lanes.mouth(actor.global_position)==road or lanes.at_entrance(road,actor.global_position)

# Resolve the triggering hit first. A lane shield still watches its entrance.
func on_ranged_hit(travel: Vector2) -> void:
	if health<=0 or down_left>0 or act==Act.HOLD or not encounter.can_engage(): return
	var incoming := -travel.normalized()
	var road := Vector2.ZERO
	if peek_count>0 and _near_lane(peek_road):
		var axis := global_position.direction_to(lanes.edges[peek_road])
		if axis.dot(incoming)>=cos(SHIELD_HALF)-.00001: road = peek_road
	var source := global_position + incoming * maxf(SHIELD_RADIUS,global_position.distance_to(actor.global_position))
	if raise_shield(source,road):
		# The shield is immediate. Finish a committed strike before deploying.
		deploy_pending = true
		if act==Act.FREE and special.phase==special.Phase.IDLE: _begin_deployment()

func _begin_deployment() -> void:
	deploy_pending = false
	act = Act.DEPLOY
	left = DEPLOY_WINDUP
	aim = shield_axis()
	if aim.is_zero_approx(): aim = Vector2.from_angle(rotation)
	rotation = aim.angle()
	follow = false
	_art.deploy_site = _deployment_site()

func _deployment_site() -> Vector2:
	var grid: Paths.Grid = encounter.grid_for(self)
	var rear := -aim.normalized()
	# Check the entire path so a clear floor on the far side of a door never qualifies.
	for angle in [0,30,-30,50,-50,70,-70]:
		var direction := rear.rotated(deg_to_rad(angle))
		for distance: float in [DEPLOY_RANGE,46.0,34.0,26.0]:
			var site := global_position + direction*distance
			if not grid.can_stand(site) or not grid.clear_between(global_position,site): continue
			if site.distance_to(actor.global_position)<BOX_RADIUS+Actor.RIM_RADIUS: continue
			var occupied := false
			for unit in encounter.enemies:
				if unit.health>0 and site.distance_to(unit.global_position)<BOX_RADIUS+unit.hull_radius:
					occupied = true
					break
			if not occupied: return site
	return Vector2.INF

func raise_shield(source: Vector2, road := Vector2.ZERO) -> bool:
	if shield_cooldown>0 or source==global_position: return false
	shield_road = road
	shield_source = source
	shield_left = SHIELD_DURATION
	shield_cooldown = SHIELD_COOLDOWN
	return true

# Clip to the first solid obstacle before testing the exposed arc.
func shield_contact(start: Vector2, end: Vector2) -> Vector2:
	if shield_left<=0 or start==end or health<=0: return Vector2.INF
	# The chassis moves before projectiles and can sweep the rim over a shot.
	var from := start
	var inside := start.distance_squared_to(global_position)<SHIELD_RADIUS*SHIELD_RADIUS
	if inside:
		if (start-global_position).dot(end-start)>=0: return Vector2.INF
		# Test the entry point, so a flank shot cannot be caught inside the arc.
		from -= start.direction_to(end)*SHIELD_RADIUS*2
	var t := Geometry2D.segment_intersects_circle(from,end,global_position,SHIELD_RADIUS)
	if t<0: return Vector2.INF
	var contact := from.lerp(end,t)
	var axis := global_position.direction_to(contact)
	if axis.dot(end-start)>=0 or axis.dot(shield_axis())<cos(SHIELD_HALF)-.00001: return Vector2.INF
	_art.shield_hit(axis)
	return start if inside else contact

func _forget_peeks() -> void:
	peek_left = 0
	peek_road = Vector2.ZERO
	peek_count = 0
	peek_out = false
	watch_point = Vector2.ZERO

func _observe_peek(point: Vector2) -> void:
	if down_left > 0 or act == Act.HOLD or actor.tow_source == self: return
	var road := lanes.mouth(point)
	if road.is_finite():
		if road != peek_road:
			_forget_peeks()
			peek_road = road
		elif peek_out:
			peek_count = mini(PEEK_LIMIT,peek_count+1)
			peek_out = false
		peek_left = PEEK_WINDOW
	elif peek_left > 0:
		if peek_count < PEEK_LIMIT and lanes.depth_outside(peek_road,point) >= 2:
			peek_out = true

func _back_off() -> void:
	disengage()
	withdraw = 5
	if peek_count == PEEK_LIMIT:
		# Reuse the same lookout on a quick return so bait cannot push us farther away.
		if watch_point == Vector2.ZERO: watch_point = lanes.watch_position(self,peek_road)
		rotation = global_position.angle_to_point(lanes.edges[peek_road])
	else:
		_forget_peeks()
	# Move the return waypoint along the circuit, away from the entrance.
	_distance = _return_offset(fposmod(_distance+90,_route.get_baked_length()))

func _still_sheltered(point: Vector2) -> bool:
	return lanes.mouth(point).is_finite() or (peek_count==PEEK_LIMIT and lanes.at_entrance(peek_road,point))

func begin_chase(announce := true) -> void:
	if withdraw > 0:
		if peek_count==PEEK_LIMIT and not sees_actor(): return
		if _still_sheltered(actor.global_position): return
		withdraw = 0
		if peek_count==PEEK_LIMIT:
			peek_out = true
			peek_left = PEEK_WINDOW
	if mode!=Mode.CHASE: misses = 0
	super(announce)

func investigate(origin: Vector2, epoch := -1) -> void:
	if withdraw > 0 and (peek_count==PEEK_LIMIT or _still_sheltered(origin)): return
	super(origin,epoch)

func _guard_lane(delta: float) -> bool:
	if mode == Mode.ESCORT or encounter.on_assignment(self) or not encounter.can_engage(): return false
	if peek_count==PEEK_LIMIT and not peek_out and withdraw<=0:
		_back_off()
	if withdraw > 0:
		if peek_count==PEEK_LIMIT:
			if sees_actor() and not _still_sheltered(actor.global_position):
				begin_chase(false)
				return false
			if global_position.distance_to(watch_point)>1:
				move_toward_point(watch_point,delta)
			rotation = global_position.angle_to_point(lanes.edges[peek_road])
			return true
		if sees_actor() and not _still_sheltered(actor.global_position):
			withdraw = 0
			return false
		var home := _start + _route.sample_baked(_distance)
		move_toward_point(encounter.door_waypoint(self,home),delta)
		return true
	if mode not in [Mode.CHASE,Mode.SEARCH,Mode.INVESTIGATE]: return false
	var seen := not pursuing_decoy and sees_actor()
	# Let the usual spotting delay run when a live sighting supersedes a search.
	if mode!=Mode.CHASE and (seen or spotted_for>0):
		lane_wait = 0
		return false
	var target := sound_origin if mode==Mode.INVESTIGATE else last_seen
	if seen: target = actor.global_position
	var road := lanes.mouth(target)
	if not road.is_finite() or road.distance_to(global_position)>65:
		lane_wait = maxf(0,lane_wait-delta*.5)
		return false
	if not seen and mode!=Mode.INVESTIGATE and age_sighting(delta):
		disengage()
		return true
	lane_wait += delta
	if lane_wait >= 1.6:
		_back_off()
	elif seen:
		memory_left = tracking_seconds()
		attack_wait = maxf(0,attack_wait-delta)
		rotation = global_position.angle_to_point(target)
		last_seen = target
		plan_attack(target-global_position,delta)
	else:
		rotation = global_position.angle_to_point(target)+sin(lane_wait*4)*.5
	return true

func _target_decoy(value: bool) -> void:
	# Partial sightings and missed attacks belong to one target only.
	if pursuing_decoy!=value:
		misses = 0
		if mode!=Mode.CHASE: spotted_for = 0
	super(value)

func _new_projection(_at: Vector2) -> void:
	# Casting again reuses the projection node, even at the same position.
	recognized_decoy = false
	if pursuing_decoy and mode!=Mode.CHASE: spotted_for = 0
	lure_time = 0
	decoy_lost = 0

func _prefer_decoy(lure: Node2D, seen: bool, delta: float) -> bool:
	if recognized_decoy: return false
	# A brief occlusion keeps the last sighting, never the hidden position.
	decoy_lost = minf(DECOY_GRACE,decoy_lost+delta) if pursuing_decoy and lure and not seen else 0.0
	if pursuing_decoy and seen and global_position.distance_to(lure.global_position)<=attack_radius:
		lure_time += delta
		if lure_time >= [1.2,.6,.3][fooled]:
			fooled = mini(2,fooled+1)
			recognized_decoy = true
			lure_time = 0
			memory_left = minf(memory_left,2)
			return false
	elif pursuing_decoy and lure and not seen and decoy_lost<DECOY_GRACE:
		return true
	else:
		lure_time = 0
	return super(lure,seen,delta)

func _scan_sighting(_offset: Vector2, heading: float, delta: float) -> void:
	if act!=Act.FREE: return
	# A blocked step may turn towards the wall. Sweep from the previous heading.
	var span := deg_to_rad(180.0-view_degrees*.5+15.0)
	var phase_step := PI*.5/LOOK_SECONDS
	var previous := sin(_look_time*phase_step)
	_look_time += delta
	rotation = heading+span*(sin(_look_time*phase_step)-previous)
	_animate_travel(delta,0.0)

func _update_behavior(delta: float) -> void:
	if deploy_pending and act==Act.FREE: _begin_deployment()
	if act == Act.FREE:
		if rest > 0 or _guard_lane(delta) or tactics.steer(self,delta): return
		super(delta)
		return
	if not encounter.can_engage() or actor.being_escorted:
		release()
		return
	var active_delta := minf(left,delta)
	left = maxf(0,left-delta)
	if act in [Act.DEPLOY, Act.RETRACT]:
		if left<=.000001:
			if act==Act.DEPLOY:
				act = Act.RETRACT
				left = DEPLOY_RECOVERY
				# A door can close or the chassis can be pushed during the windup.
				var site := _deployment_site()
				_art.deploy_site = site
				if site.is_finite(): encounter.deploy_iron_turret(site)
			else:
				act = Act.FREE
				left = 0.0
		return
	var offset := actor.global_position-global_position
	if act == Act.BREACH:
		if panel.opened: tactics.opened(self,panel)
		if panel.breached or (panel.opened and not tactics.forcing(self,panel)) or not _can_reach_panel(panel):
			act = Act.FREE
		elif left<=0:
			_art.resolve(self,panel.global_position,true)
			panel.break_panel()
			act = Act.FREE
		if act == Act.FREE: panel = null
		return
	if act == Act.HOLD:
		if actor.capture_arm!=self or offset.length()>125 or not has_line_to(actor.global_position):
			release()
			return
		if offset.length()>22: actor.move_and_collide(-offset.normalized()*delta*18)
		controls.advance(delta)
		if act == Act.HOLD and left<=0:
			if capture>=100:
				encounter.finish_iron_grip()
			else: _cycle()
		return
	if act == Act.CHARGE:
		_advance_charge(active_delta)
		return
	if actor.invisible_left>0:
		_finish(false)
		return
	# Keep the telegraph through a door flicker. Never track or hit through cover.
	if not has_line_to(actor.global_position):
		if left<=0: _finish(false)
		return
	if act == Act.WINDUP and left>.3 and sees_actor():
		aim = aim.rotated(clampf(aim.angle_to(offset),-delta*1.8,delta*1.8))
		rotation = aim.angle()
		last_seen = actor.global_position
	if left>0: return
	if act == Act.WINDUP:
		act = Act.CHARGE
		left = charge_duration()
		return
	_resolve_strike(offset)

func _clear_stool(seat: Stool, direction: Vector2) -> bool:
	var start := seat.global_position
	seat.kick(direction,start-global_position,hull_radius+safe_margin)
	return seat.global_position!=start

func _travel_target(target: Vector2, delta: float) -> Vector2:
	var goal := super(target,delta)
	if mode!=Mode.CHASE or goal!=target or not goal.is_finite() or tactics.move!=Tactics.Move.NONE: return goal
	# Approach the first movable obstacle before the grid routes around it.
	var toward := goal-global_position
	var hit := move_and_collide(toward,true)
	if hit and hit.get_collider() is Stool:
		var travel := hit.get_travel()
		if travel.length()>2.0: return global_position+travel.limit_length(travel.length()-1.0)
		_clear_stool(hit.get_collider(),toward)
	return goal

func _advance_charge(delta: float) -> void:
	var hit := move_and_collide(aim*delta*CHARGE_SPEED)
	# Each successful push clears that seat from the remaining sweep.
	while hit and hit.get_collider() is Stool and _clear_stool(hit.get_collider(),aim):
		hit = move_and_collide(hit.get_remainder())
	if not hit and left>0: return
	var obstacle = hit.get_collider() if hit else null
	if obstacle == lanes.barrier:
		release()
		_back_off()
		return
	_art.resolve(self,hit.get_position() if hit else global_position,hit!=null)
	var landed := false
	if obstacle == actor:
		landed = actor.invisible_left <= 0 and not _dodged()
		if landed:
			_hit_player(22,true,aim*14)
	elif obstacle in encounter.units:
		obstacle.stagger(2.0,aim*18.0)
	elif obstacle:
		var door = obstacle if obstacle is Openable else obstacle.get_parent()
		if door is Openable and door in world.openables and door!=encounter.exit_gate and door.has_method("break_panel"):
			door.break_panel()
		else:
			heat = minf(100,heat+30)
			_apply_stun(WALL_STUN,true)
	_finish(landed)
	face_last_sighting()

func pickup_point(target: Vector2) -> Vector2:
	var road := lanes.mouth(target)
	if not road.is_finite(): return target
	if global_position.distance_to(target) <= attack_radius and has_line_to(target):
		return global_position
	# The chassis stops outside the barrier. Test the tether from there, not through the wall.
	var entrance: Vector2 = lanes.edges[road].move_toward(road,hull_radius+1.0)
	if entrance.distance_to(target) > attack_radius or not sight.room.clear_between(entrance,target,eye_height):
		return Vector2.INF
	return entrance

func _hit_player(damage: float, knockdown: bool, shove := Vector2.ZERO) -> void:
	var depleted: bool = encounter.damage_player(damage)>0 and actor.stamina==0
	if not shove.is_zero_approx(): actor.perform_motion(shove)
	if knockdown: actor._land_fall(Actor.Posture.SUPINE,true)
	if depleted: encounter.try_iron_escort(true)

func _dodged() -> bool:
	return actor.step.active or actor.dodge_attack()

func _inside_strike(offset: Vector2) -> bool:
	if act==Act.HAMMER: return offset.length_squared()<=HAMMER_RADIUS*HAMMER_RADIUS
	return offset.length_squared()<=SWEEP_RADIUS*SWEEP_RADIUS and absf(aim.angle_to(offset))<=SWEEP_HALF

func _strike_patrols() -> void:
	for other in encounter.units:
		if other==self or other.health<=0 or other.is_queued_for_deletion(): continue
		var offset: Vector2 = other.global_position-global_position
		if not _inside_strike(offset) or not has_line_to(other.global_position): continue
		if act==Act.HAMMER: other.stagger(1.5)
		else: other.stagger(1.0,offset.normalized()*12.0)

func _resolve_strike(offset: Vector2) -> void:
	var distance := offset.length()
	var hit := false
	match act:
		Act.CLAW,Act.JAB,Act.LEAD:
			var near := Geometry2D.get_closest_point_to_segment(offset,Vector2.ZERO,aim)
			if near.distance_to(offset)<claw_width() and not lanes.mouth(actor.global_position).is_finite() and not _dodged():
				_art.resolve(self,actor.global_position,true)
				grab()
				if act == Act.HOLD:
					encounter.report_device_hit(12.0)
					misses = 0
					return
			_art.resolve(self,global_position+aim,false)
		Act.PULSE:
			hit = distance<=PULSE_RADIUS and not _dodged()
			_art.resolve(self,actor.global_position,hit)
			if hit:
				actor.cancel_cast()
				actor.mana = maxf(0,actor.mana-15)
				actor.delay_active_spells(2)
				encounter.report_device_hit(15.0)
		Act.SWEEP,Act.HAMMER:
			var slam := act==Act.HAMMER
			_strike_patrols()
			hit = _inside_strike(offset) and not _dodged()
			_art.resolve(self,actor.global_position,hit)
			if hit:
				var damage := (25 if distance<=CORE_RADIUS else 10) if slam else 16
				_hit_player(damage,not slam or actor.posture in [Actor.Posture.STANDING,Actor.Posture.CROUCHING])
	_finish(hit)

func _finish(hit: bool) -> void:
	var move := act
	release()
	misses = 0 if hit else mini(2,misses+1)
	if mode==Mode.ESCORT: return
	if move==Act.HAMMER or (move==Act.SWEEP and not hit):
		rest = 1.8 if move==Act.HAMMER else 1.2
		attack_wait = 0
	elif move==Act.SWEEP and hit and phase>=2:
		follow = true
		attack_wait = .45

func finish_anchor(hit: bool) -> void:
	_finish(hit)
	attack_wait = .75 if hit else 1.2

func claw_width() -> float:
	return 7.0 if act == Act.JAB else CLAW_RADIUS

func windup_time() -> float:
	if act==Act.DEPLOY: return DEPLOY_WINDUP
	if act==Act.RETRACT: return DEPLOY_RECOVERY
	return MOVES[act].x if MOVES.has(act) else STRIKE_TIME

func charge_duration() -> float:
	return minf(.84,(global_position.distance_to(last_seen)+8.0)/CHARGE_SPEED)

func _offer(pool: Dictionary, move: Act, weight: float) -> void:
	if cooldowns.get(move,0.0)<=0: pool[move] = weight

func _pick_attack(pool: Dictionary) -> Act:
	if follow and pool.has(Act.CLAW): return Act.CLAW
	# Prefer a different family. With only grabs in range, vary the grab itself.
	if last_move in GRABS and pool.size()>1:
		var other := false
		for move in pool:
			if move not in GRABS:
				other = true
				break
		if other:
			for move in GRABS: pool.erase(move)
	# Break two-move loops only while a legal alternative remains.
	for recent in [last_move,prior_move]:
		if pool.size()==1: break
		if recent!=Act.PULSE or not actor.casting: pool.erase(recent)
	return pool.keys()[encounter.rng.rand_weighted(PackedFloat32Array(pool.values()))]

func plan_attack(offset: Vector2, delta: float) -> bool:
	if act != Act.FREE or special.phase != special.Phase.IDLE or rest>0: return true
	var d := offset.length()
	distant = distant+delta if d>attack_radius else 0.0
	if attack_wait>0: return false
	if d<.001: offset = Vector2.from_angle(rotation)
	var pool := {}
	var branch := lanes.mouth(actor.global_position).is_finite()
	var weak := actor.posture==Actor.Posture.SUPINE or actor.stamina<35
	var area := misses>=2
	if d<=PULSE_RADIUS and (actor.casting or actor.mana>=15):
		_offer(pool,Act.PULSE,14 if actor.casting else 1)
	if phase>=2 and d>44 and d<=special.IRON_RANGE and special.cooldown<=0 and not is_instance_valid(actor.tow_source):
		_offer(pool,Act.ANCHOR,6 if d>attack_radius or branch else 2)
	if not branch:
		if d<=attack_radius and _can_grab():
			_offer(pool,Act.CLAW,8 if weak else 3)
			_offer(pool,Act.JAB,2 if d<40 else 1)
			if phase>=2 and _track.length()>8: _offer(pool,Act.LEAD,7)
		if d<=SWEEP_RADIUS: _offer(pool,Act.SWEEP,15 if area else 5)
		if d<=HAMMER_RADIUS and phase>=2: _offer(pool,Act.HAMMER,14 if area else 4)
		# After two missed grabs, close a mid-range gap with the existing charge.
		var close_gap := area and last_move in GRABS and prior_move in GRABS and d>SWEEP_RADIUS and d<=attack_radius
		if (distant>=.8 or close_gap) and d<175 and cooldowns.get(Act.WINDUP,0.0)<=0:
			var obstacle := move_and_collide(offset,true)
			if not obstacle or obstacle.get_collider()==actor: _offer(pool,Act.WINDUP,6)
	if pool.is_empty(): return false
	return _start_attack(_pick_attack(pool),offset)

func _start_attack(move: Act, offset: Vector2) -> bool:
	if move==Act.ANCHOR:
		if not special.begin(self,offset): return false
	else:
		act = move
		cooldowns[move] = MOVES[move].y
		var target := offset + _track*.5 if move==Act.LEAD else offset
		rotation = target.angle()
		aim = Vector2.RIGHT.rotated(rotation)
		if act in GRABS: aim *= minf(98,target.length()+10)
		left = windup_time()
	prior_move = last_move
	last_move = move
	heat = minf(100,heat+MOVES[move].z)
	idle_heat = 0
	distant = 0
	follow = false
	echo_action = true
	return true

func description() -> String:
	return super()+tr("\n阶段 %d · 热量 %d / 100") % [phase,roundi(heat)]+tr("\n捕缚强化  %d / 4") % upgrade

func unit_portrait() -> Texture2D:
	return _art.portrait

func _draw() -> void:
	_art.paint(self)
	draw_set_transform(Vector2.ZERO)
	special.draw(self)
	var lift := 7 if down_left>0 else 0
	draw_set_transform(Vector2(0,-lift).rotated(-global_rotation),-global_rotation)
	var status_y := _art.status_y() + lift
	_draw_status(status_y)
	if health>0:
		var shade := Color("#ff5346") if overheat>0 or phase==3 else Color("#ff9044") if phase==2 else Color("#ffd064")
		draw_rect(Rect2(-9,status_y+3,18,1.6),Color("#161e29"))
		draw_rect(Rect2(-9,status_y+3,18*(overheat/5 if overheat>0 else heat/100),1.6),shade)
