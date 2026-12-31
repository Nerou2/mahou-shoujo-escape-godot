extends RefCounted

const Terms := preload("res://factory/terms.gd")

const Height := preload("res://items/item.gd").Height
const Firearm := preload("res://player/magic_firearm.gd")
enum Move { PUNCH, KICK }

signal strike(move: Move, direction: Vector2, reach: float, heights: int, damage: int)
signal contact(move: Move)
signal reloaded
const PUNCH_DAMAGE := 6
const KICK_DAMAGE := 8
const STRENGTH_PER_DAMAGE := 4
const PUNCH_DRAIN := 8.0
const KICK_COST := 10.0
const PUNCH_INTERVAL := 0.4
const KICK_INTERVAL := 1.8
const STANDING_KICK_STUN := 1.0
const PRESS_WINDOW := 0.14
const AFTERGLOW_INTERVAL_FACTOR := 1.5
const WAVE_COOLDOWN := 1.5
const WAVE_MANA := 10.0
const WAVE_REACH := 150.0
const WAVE_WINDUP := 0.12
const PUSH_DISTANCE := 12.0
const PUNCH_REACH := 20.0
const KICK_REACH := 26.0
const REACH_BY_GRADE := [1.0, 0.85, 0.70, 0.55]

var actor: CharacterBody2D
var gun_rank: int:
	get: return actor.build.skill(&"firearms")
var rounds := 0
var reloading := false
var burst_index := 0
var reset_left := 0.0
# The scope and the projectile use the same sample, even after a save/load.
var _spread_rng := RandomNumberGenerator.new()
var _spread_roll := 0.0
var spread_state: int:
	set(value):
		spread_state = value
		_spread_rng.state = value
		_spread_roll = _spread_rng.randf() - _spread_rng.randf()
var _wait_release := false
var punch_held := false:
	set(value):
		if value and not punch_held:
			kick_requested = false
			_punch_requested = true
			# Remember an explicit empty-mag tap through the last shot's recovery.
			_press_left = PRESS_WINDOW + (punch_left if gun_rank and not rounds else 0.0)
		punch_held = value
		if not value: _wait_release = false
var _punch_requested := false
var _press_left := 0.0
var kick_requested := false:
	set(value):
		if value:
			_punch_requested = false
			_press_left = PRESS_WINDOW
		kick_requested = value
var ranged := false
var empowered := false
var wave_left := 0.0
var wave_rank: int:
	get: return 0 if gun_rank else actor.build.skill(&"wave")
var ranged_wave: bool:
	get: return wave_rank > 0 and ranged
var strong_wave: bool:
	get: return wave_rank >= 3 and empowered
var swing_ranged := false
var swing_strong := false
var punch_left := 0.0
var kick_left := 0.0
var kick_duration := 0.0
var spent_this_tick := false
var swing := Move.PUNCH
var swing_left := 0.0
var swing_angle := 0.0
var swing_reach := 0.0
var contact_point := Vector2.INF
var hand_side := 1.0

func _init(player: CharacterBody2D) -> void:
	actor = player
	rounds = actor.build.magazine_capacity()
	spread_state = _spread_rng.state

func allowed(move: Move) -> bool:
	if move == Move.KICK and actor.body.K9.no_feet(actor.body): return false
	if actor.posture == actor.Posture.SUPINE:
		return false
	if move == Move.PUNCH:
		return actor.posture == actor.Posture.STANDING and actor.body.trait_of("arm_bound") <= 1
	return actor.posture == actor.Posture.SITTING or (actor.body.trait_of("leg_bound") <= 1 and actor.body.trait_of("feet_bound") == 0)

func ready_for(move: Move, early_by := 0.0) -> bool:
	if not allowed(move) or actor.locked or actor.recovery_stage() < actor.Recovery.ACTIVE or actor.posture_target >= 0:
		return false
	if actor.step.active and early_by <= 0.0:
		return false
	if actor.windup_elapsed > 0.0 or actor.escape.target or actor.transfer_destination >= 0:
		return false
	if actor.inventory.handle_slot >= 0 or (actor.bed and actor.bed.transferring):
		return false
	if move == Move.PUNCH and gun_rank:
		return rounds > 0 or actor.mana >= Firearm.MANA[gun_rank]
	if move == Move.PUNCH and ((ranged_wave and wave_left > early_by) or (strong_wave and actor.mana < WAVE_MANA)):
		return false
	return actor.stamina_budget() >= PUNCH_DRAIN * punch_interval() if move == Move.PUNCH else (kick_left <= early_by and actor.stamina_budget() >= KICK_COST)

func accepts_press(move: Move) -> bool:
	return ready_for(move, PRESS_WINDOW)

func pending(move: Move) -> bool:
	return kick_requested if move == Move.KICK else _punch_requested

func punch_recovery() -> float:
	var remaining := maxf(punch_left, swing_left if swing == Move.KICK else 0.0)
	return maxf(remaining, wave_left) if ranged_wave else remaining

func punch_interval() -> float:
	if gun_rank: return Firearm.INTERVAL[gun_rank]
	return PUNCH_INTERVAL * _interval_factor() * (1.5 if actor.body.trait_of("arm_bound") == 1 else 1.0)

func kick_interval() -> float:
	var base: float = actor.skill_cooldown(KICK_INTERVAL) * _interval_factor()
	if actor.posture == actor.Posture.SITTING:
		var grade: int = actor.body.movement_penalty(false)
		return base * (1.5 + 0.5 * grade)
	return base * (1.5 if actor.body.trait_of("leg_bound") == 1 else 1.0)

func _interval_factor() -> float:
	return (1.0+Terms.factor("slow")) * (AFTERGLOW_INTERVAL_FACTOR if actor.pleasure.after_left > 0.0 else 1.0)

func cancel_input() -> void:
	punch_held = false
	_punch_requested = false
	kick_requested = false
	_press_left = 0.0

func advance(delta: float, can_act: bool) -> void:
	if reset_left > 0.0:
		reset_left = maxf(0.0,reset_left-delta)
		if reset_left == 0.0: burst_index = 0
	wave_left = maxf(0.0, wave_left - delta)
	punch_left = maxf(0.0, punch_left - delta)
	if punch_left <= 0.000001: reloading = false
	spent_this_tick = not gun_rank and punch_left > 0.000001
	kick_left = maxf(0.0, kick_left - delta)
	if swing_left > 0.0:
		swing_left = maxf(0.0, swing_left - delta)
		actor.marker.queue_redraw()
	if not can_act:
		_punch_requested = false
		kick_requested = false
		return
	# A tap can span a landing and recovery, but the two waits share a single window.
	if kick_requested or _punch_requested:
		var move := Move.KICK if kick_requested else Move.PUNCH
		if _press_left <= 0.0 or not ready_for(move, _press_left) or (move == Move.PUNCH and punch_recovery() > _press_left):
			kick_requested = false
			_punch_requested = false
		_press_left -= delta
	if actor.step.active:
		return
	if kick_requested and kick_left <= 0.0:
		kick_requested = false
		var falls: bool = actor.posture == actor.Posture.SITTING and actor.body.trait_of("leg_bound") == 3
		var landing := Transform2D.IDENTITY
		if falls:
			landing = actor.landing_pose(actor.Posture.SUPINE)
			if landing.origin == Vector2.INF:
				return
		actor.voluntary_action.emit()
		kick_duration = kick_interval()
		kick_left = kick_duration
		actor.spend_stamina(KICK_COST)
		spent_this_tick = true
		if not actor.locked:
			_strike(Move.KICK)
			if falls:
				actor.marker.global_rotation = landing.get_rotation()
				actor.apply_fitted_posture(actor.Posture.SUPINE, landing.origin)
		return
	if not punch_held and not _punch_requested:
		return
	if punch_recovery() > 0.000001 or not ready_for(Move.PUNCH):
		return
	if gun_rank:
		if _wait_release or (not _punch_requested and (not rounds or gun_rank != Firearm.RIFLE)): return
		_punch_requested = false
		_fire_or_reload()
		return
	_punch_requested = false
	actor.voluntary_action.emit()
	punch_left = punch_interval()
	actor.spend_stamina(PUNCH_DRAIN * punch_left)
	spent_this_tick = true
	if not actor.locked:
		hand_side = -hand_side
		_strike(Move.PUNCH)

func firearm_deviation() -> float:
	return Firearm.deviation(gun_rank,burst_index,reset_left,_spread_roll,actor.pleasure.value)

func _fire_or_reload() -> void:
	var rank := gun_rank
	actor.voluntary_action.emit()
	if rounds == 0:
		var price: int = Firearm.MANA[rank]
		rounds = mini(actor.build.magazine_capacity(),floori(actor.mana / price))
		actor.mana -= rounds * price
		reloading = true
		punch_left = Firearm.RELOAD[rank]
		_wait_release = punch_held
		reloaded.emit()
		return
	rounds -= 1
	punch_left = punch_interval()
	swing = Move.PUNCH
	swing_ranged = false
	swing_strong = false
	swing_angle = actor.marker.global_rotation
	swing_reach = Firearm.RANGE[rank]
	swing_left = swing_seconds()
	contact_point = Vector2.INF
	strike.emit(swing,Vector2.UP.rotated(swing_angle),swing_reach,Height.LOW | Height.MEDIUM | Height.HIGH,Firearm.DAMAGE[rank])
	# Apply recoil only after the current bullet has left the muzzle.
	reset_left = Firearm.SETTLE[rank]
	spread_state = _spread_rng.state
	if rank == Firearm.RIFLE:
		burst_index += 1
		if burst_index == Firearm.SPRAY.size(): burst_index = Firearm.FULL_BURST
	actor.marker.queue_redraw()

func attack_reach(move: Move) -> float:
	if move == Move.PUNCH:
		return PUNCH_REACH * REACH_BY_GRADE[actor.body.trait_of("arm_bound")]
	var grade: int = actor.body.movement_penalty(false)
	var posture_factor := 0.5 if actor.posture == actor.Posture.SITTING else 1.0
	return KICK_REACH * REACH_BY_GRADE[grade] * posture_factor

func seated_kick_damage() -> int:
	return 1 if actor.body.trait_of("leg_bound") > 0 else 0

func _strike(move: Move) -> void:
	swing = move
	contact_point = Vector2.INF
	swing_ranged = move == Move.PUNCH and ranged_wave
	swing_strong = move == Move.PUNCH and strong_wave
	if swing_ranged: wave_left = actor.skill_cooldown(WAVE_COOLDOWN)
	if swing_strong: actor.mana -= WAVE_MANA
	swing_left = swing_seconds()
	swing_angle = actor.marker.global_rotation
	swing_reach = attack_reach(move)
	var damage := PUNCH_DAMAGE if move == Move.PUNCH else KICK_DAMAGE
	if move == Move.KICK and actor.posture == actor.Posture.SITTING:
		damage = seated_kick_damage()
	else:
		damage += floori(float(actor.strength) / STRENGTH_PER_DAMAGE)
		if swing_strong: damage = roundi(damage * 1.5)
		if actor.pleasure.after_left > 0.0:
			damage = roundi(damage * 0.5)
	var heights: int = actor.supported_heights(Height.LOW | Height.MEDIUM)
	strike.emit(move, Vector2.UP.rotated(swing_angle), swing_reach, heights, damage)
	actor.marker.queue_redraw()

func swing_seconds() -> float:
	if swing == Move.PUNCH and gun_rank: return 0.12
	if swing_ranged: return 0.30
	return 0.18 if swing == Move.PUNCH else 0.26

func confirm_hit(at: Vector2) -> void:
	contact_point = at
	contact.emit(swing)

const FIST := Color("#ffbd61")
const HEEL := Color("#73ffdf")

func muzzle_offset() -> float:
	var extension := sin(PI * pow(1.-swing_left/swing_seconds(),.7))
	return [0.,12.,16.,20.][gun_rank]-extension*Firearm.RECOIL[gun_rank]

func contact_progress() -> float:
	return minf(1.,(swing_seconds()-swing_left)/(.16 if swing == Move.KICK else .12))

func draw_contact(marker: Node2D) -> void:
	if swing_left <= 0.0 or not contact_point.is_finite(): return
	var t := contact_progress()
	if t >= 1.0: return
	var radius := 9.0 if swing == Move.KICK else 6.5
	var tint := HEEL if swing == Move.KICK else FIST
	marker.draw_set_transform(marker.to_local(contact_point), swing_angle - marker.global_rotation)
	var fade := 1.-t
	var spread := 1.-fade*fade
	marker.draw_circle(Vector2.ZERO,radius*(.7+spread),Color(tint,.27*fade))
	marker.draw_arc(Vector2.ZERO,radius*(.4+spread),-PI-.4,.4,32,Color(tint,fade),1.25*fade,true)
	for i in range(-3,4):
		var dir := Vector2.UP.rotated(i*.58)
		var reach := radius*(2. if i%2 == 0 else 1.25)
		var tip := dir*reach*(.38+spread)
		marker.draw_line(tip-dir*reach*.62*fade,tip,Color(tint,fade),1.6*fade,true)
		marker.draw_circle(tip,.72*fade,Color.WHITE)
	const Style := preload("res://factory/interface_finish.gd")
	Style.spark(marker, Vector2.ZERO, radius * (1.0 - t), tint)
	Style.spark(marker, Vector2.ZERO, radius * 0.62 * (1.0 - t), Color.WHITE)

func draw_swing(marker: Node2D) -> void:
	if swing_left <= 0.0:
		return
	var punch := swing == Move.PUNCH
	var phase := 1.0 - swing_left / swing_seconds()
	marker.draw_set_transform(Vector2.ZERO, swing_angle - marker.global_rotation)
	if punch and gun_rank:
		var tint: Color = Firearm.TINT[gun_rank]
		var recoil: float = Firearm.RECOIL[gun_rank]
		var muzzle := Vector2.UP*muzzle_offset()
		marker.draw_line(Vector2(0,-4),muzzle,Color("#19223b"),4.2,true)
		marker.draw_line(Vector2(0,-5),muzzle,tint,1.7,true)
		var flare := 1.0-phase
		var bore := 3.2 if gun_rank == Firearm.SNIPER else 2.35
		var heat := flare*flare
		marker.draw_line(muzzle-Vector2.RIGHT*bore,muzzle+Vector2.RIGHT*bore,tint,1.2,true)
		marker.draw_circle(muzzle,(5.+recoil)*flare,Color(tint,heat*.4))
		var flame := muzzle + Vector2.UP*(8.+recoil*2.)*flare
		marker.draw_colored_polygon(PackedVector2Array([muzzle-Vector2.RIGHT*bore,flame,muzzle+Vector2.RIGHT*bore]),Color("#fffff1",flare))
		for side in [-1,1]:
			var dir := Vector2(side*.85,-.53)
			var at := muzzle+dir*(1.-heat)*(5.+recoil)
			marker.draw_line(at,at+dir*4.*flare,Color(tint,flare),1.35*flare,true)
		if gun_rank == Firearm.SNIPER:
			marker.draw_arc(muzzle,4.+13.*(1.-heat),-2.9,-.24,28,Color(tint,flare),1.35*flare,true)
		var casing := Vector2(3+phase*11,-8+phase*9-sin(phase*PI)*4)
		marker.draw_line(casing,casing+Vector2.from_angle(phase*9)*2,Color("#ffcf76"),1.15,true)
		return
	if swing_ranged:
		var push := smoothstep(0.22,0.55,phase)
		for side in [-1,1]:
			var palm := Vector2(side * (4.0 - push),-6.0 - 6.0 * push)
			var arm := Vector2(5.0 * side,0.0)
			marker.draw_line(arm,palm,Color("#142544"),3.8,true)
			marker.draw_line(arm,palm,Color("#86ddff"),2.6,true)
			marker.draw_circle(palm,1.8,Color("#e0ffff"))
		return
	var base := Vector2(3.8 * hand_side if punch else 1.5, -4.2)
	# Contact resolves on the first frame. Lead with the strike, then retract.
	var reach := swing_reach
	if contact_point.is_finite():
		reach = minf(reach,marker.global_position.distance_to(contact_point))
	var extension := 1.-smoothstep(.24,1.,phase)
	var tip := Vector2(base.x * (1.0 - extension), -lerpf(5.,reach,extension))
	var ink := Color("#192632")
	var color := Color("#ffe1ac") if punch else Color("#9de1dc")
	var width := 2.5 if punch else 3.5
	if punch:
		for side in [-1,1]:
			var offset := Vector2(side*2.7,0)
			var tail := base+offset*(1.7+phase)
			marker.draw_line(tail,tip+offset,Color(FIST,extension*.45),2.,true)
			marker.draw_line(tail.lerp(tip+offset,.28),tip+offset,Color(color,extension),.75,true)
		marker.draw_arc(tip,3.+phase*4.,-2.75,-.39,16,Color(FIST,extension),.94,true)
	else:
		var follow := smoothstep(.04,.8,phase)
		var end := -PI*.5+1.03*follow
		var start := end-1.75*(1.-phase)
		tip = Vector2.from_angle(end)*tip.length()
		# Taper the wake into the heel instead of drawing a full attack sector.
		for i in 8:
			var u := (i+1.)/8.
			var a := lerpf(start,end,u)
			marker.draw_arc(Vector2.ZERO,reach,a-(end-start)/8.,a,4,Color(HEEL,extension*u*.42),1.+u*4.,true)
		marker.draw_arc(Vector2.ZERO,reach,start,end,26,Color(HEEL,extension),1.1,true)
		marker.draw_arc(Vector2.ZERO,reach*.82,lerpf(start,end,.28),end,18,Color(Color.WHITE,extension*.88),.64,true)
	marker.draw_line(base, tip, ink, width + 1.2, true)
	marker.draw_line(base, tip, color, width, true)
	if punch:
		if wave_rank:
			marker.draw_arc(tip, (8.0 if swing_strong else 5.0)*extension,-2.9,-0.24,16,Color("#8aefff"),1.2,true)
		marker.draw_circle(tip, 2.4, ink, true, -1, true)
		marker.draw_circle(tip, 1.8, color, true, -1, true)
	else:
		marker.draw_line(tip - Vector2(1,0), tip + Vector2(2.8,-0.8), color, 3.8, true)
