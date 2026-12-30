extends RefCounted

# Saves persist phase indices. Append new phases after PULL.
enum Phase { IDLE, AIM, DASH, HOOK, PULL, MELEE, RECOVER, TOW_AIM }
const DRONE_WINDUP := 0.32
const DRONE_RECOVERY := 0.24
# Box timing scales with its attack interval, including elite variants.
const BOX_WINDUP := 0.4
const BOX_CONTACT := 0.2
const BOX_RECOVERY := 1.0-BOX_WINDUP-BOX_CONTACT
const DIVE_RECOVERY := 0.30
const HOOK_RECOVERY := 0.32
const FIELDS := ["phase", "cooldown", "left", "duration", "axis", "travel"]
const RATE := [1.0,1.0,0.85,0.75]
const DRONE_COOLDOWN := 12.0
const DASH_RANGE := 100.0
const IRON_RANGE := 160.0
const IRON_PULL := 1.8
const HOOK_RANGE := 80.0
const PULL_RANGE := 48.0
const PULL_TIME := 0.8
const TOW_WINDUP := 0.6
const SIGHT_DELAY := 0.6
const TOW_CLEARANCE := 40.0
var phase := Phase.IDLE
var cooldown := 0.0
var left := 0.0
var duration := 0.0
var axis := Vector2.RIGHT
var travel := 0.0

static func valid(data: Variant, drone: bool, iron := false) -> bool:
	if not data is Dictionary or not data.has_all(FIELDS): return false
	if not data.phase is int or data.phase not in Phase.values(): return false
	if not data.axis is Vector2 or not data.axis.is_normalized(): return false
	for field in ["left","duration","travel","cooldown"]:
		if not data[field] is float or not is_finite(data[field]) or data[field] < 0: return false
	if data.cooldown > 18 or data.duration > 1 or data.left > (IRON_PULL if iron and data.phase == Phase.PULL else 1.0): return false
	if data.phase in [Phase.AIM,Phase.MELEE,Phase.RECOVER,Phase.TOW_AIM] and (data.duration <= 0 or data.left > data.duration): return false
	if data.phase == Phase.TOW_AIM: return drone and not iron and data.travel == 0.0 and data.duration == TOW_WINDUP
	if data.phase in [Phase.MELEE,Phase.RECOVER]: return not iron and data.travel == 0.0
	if iron: return data.phase != Phase.DASH and data.travel <= IRON_RANGE
	if data.phase == Phase.PULL: return data.left <= PULL_TIME and data.travel <= (HOOK_RANGE if drone else PULL_RANGE)
	if drone: return data.travel <= (HOOK_RANGE if data.phase==Phase.HOOK else DASH_RANGE)
	return data.phase != Phase.DASH and data.travel <= HOOK_RANGE

func cancel(unit) -> void:
	if phase == Phase.IDLE: return
	if phase == Phase.MELEE and unit.kind == unit.Kind.BOX: unit.attack_wait = 0.0
	if phase == Phase.PULL and is_instance_valid(unit.actor) and unit.actor.tow_source == unit:
		unit.actor.tow_source = null
	if unit.iron: unit.finish_anchor(phase == Phase.PULL)
	phase = Phase.IDLE
	left = 0.0
	travel = 0.0
	unit.queue_redraw()

func begin_melee(unit, delta: float) -> void:
	var drone: bool = unit.kind == unit.Kind.DRONE
	phase = Phase.MELEE
	duration = DRONE_WINDUP + DRONE_RECOVERY if drone else unit.attack_interval
	left = duration
	travel = 0.0
	if drone: unit.attack_wait = unit.attack_interval
	_melee(unit,delta)

func _melee(unit, delta: float) -> void:
	var drone: bool = unit.kind == unit.Kind.DRONE
	var elapsed := duration-left
	left = maxf(0.0,left-delta)
	var end := duration-left
	var start := DRONE_WINDUP if drone else duration*BOX_WINDUP
	var contact := minf(end,start+duration*BOX_CONTACT)-maxf(elapsed,start)
	unit._animate_travel(delta,0.0)
	var striking := elapsed < start and end >= start if drone else contact > 0.0
	if striking:
		var target: Vector2 = unit.actor.global_position
		if unit.global_position.distance_to(target) > unit.attack_radius or not unit.sees_actor() or unit.sees_preferred_decoy():
			# A missed swing cannot hit on a later frame of the same action.
			_recover(unit,left)
			return
		unit.last_seen = target
		unit.memory_left = unit.tracking_seconds()
		if drone: unit._drone_action()
		else:
			# Preserve damage per cycle while leaving both ends damage-free.
			unit._box_action(contact/BOX_CONTACT)
	if left <= 0.00001: cancel(unit)

func _recover(unit, seconds: float) -> void:
	cancel(unit)
	if unit.iron or seconds <= 0: return
	phase = Phase.RECOVER
	duration = seconds
	left = seconds

# Towing replaces the dive, including at low alert. Sharing the cooldown
# gives the drone time to go around the displaced stool after a pull.
func begin_tow(unit, offset: Vector2) -> bool:
	var e = unit.encounter
	if cooldown > SIGHT_DELAY or not unit.actor_exposed() or unit.actor.capture_arm or unit.actor.zipper_hook or e.support.hold_special(unit): return false
	unit.rotation = offset.angle()
	# Hold the sightline during the short first-sighting delay. A full
	# cooldown instead lets normal navigation seek an alternative approach.
	if cooldown > 0 or unit.attack_wait > 0 or e.special_wait > 0: return true
	axis = offset.normalized()
	duration = TOW_WINDUP
	left = duration
	travel = 0.0
	phase = Phase.TOW_AIM
	cooldown = DRONE_COOLDOWN * RATE[e.alert.tier]
	unit.attack_wait = unit.attack_interval
	e.special_wait = 2.0
	return true

func begin(unit, offset: Vector2) -> bool:
	if unit.iron:
		if cooldown > 0 or is_instance_valid(unit.actor.tow_source) or offset.length() > IRON_RANGE: return false
		axis = offset.normalized()
		unit.rotation = axis.angle()
		duration = .8
		left = duration
		travel = 0
		cooldown = 16
		phase = Phase.AIM
		return true
	var e = unit.encounter
	var tier: int = e.alert.tier
	if tier == 0 or cooldown > 0 or e.special_wait > 0 or unit.attack_wait > 0 or e.support.hold_special(unit): return false
	var drone: bool = unit.kind == unit.Kind.DRONE
	var distance := offset.length()
	if distance <= (48.0 if drone else unit.attack_radius) or distance > (DASH_RANGE if drone else HOOK_RANGE): return false
	if not drone and is_instance_valid(unit.actor.tow_source): return false
	axis = offset.normalized()
	unit.rotation = axis.angle()
	duration = (0.8 if drone else 1.0) - (0.15 if tier == 3 else 0.0)
	left = duration
	travel = 0.0
	cooldown = (DRONE_COOLDOWN if drone else 18.0) * RATE[tier]
	e.special_wait = 2.0
	phase = Phase.AIM
	return true

func advance(unit, delta: float) -> void:
	var p = unit.actor
	if unit.mode != unit.Mode.CHASE or not unit.encounter.can_engage() or unit.encounter.on_assignment(unit) or not unit.actor_exposed():
		cancel(unit)
		return
	if phase in [Phase.RECOVER,Phase.MELEE] and unit.kind == unit.Kind.DRONE:
		unit.attack_wait = maxf(0.0,unit.attack_wait-delta)
	if phase == Phase.RECOVER:
		left -= delta
		if left <= 0.00001:
			cancel(unit)
			unit.face_last_sighting()
		return
	if phase == Phase.MELEE:
		if unit.encounter.support.waiting(unit): unit.disengage()
		else: _melee(unit,delta)
		return
	if unit.encounter.support.hold_special(unit):
		if phase == Phase.AIM: cooldown = 0.0
		cancel(unit)
		return
	if unit.kind == unit.Kind.DRONE and phase in [Phase.TOW_AIM,Phase.HOOK,Phase.PULL]:
		var offset: Vector2 = p.global_position-unit.global_position
		if offset.length_squared()>HOOK_RANGE*HOOK_RANGE or not unit.has_line_to(p.global_position) \
				or (phase!=Phase.PULL and (unit.sees_preferred_decoy() or not unit.blocking_stool(offset))):
			finish_hook(unit)
			return
	# Iron tracks actual sightings throughout its attacks, including the anchor.
	if not unit.iron: unit.memory_left = unit.tracking_seconds()
	match phase:
		Phase.AIM,Phase.TOW_AIM:
			left = maxf(0.0,left-delta)
			if left <= 0.00001:
				phase = Phase.DASH if unit.kind == unit.Kind.DRONE and phase==Phase.AIM else Phase.HOOK
		Phase.DASH: _dash(unit,p,delta)
		Phase.HOOK: _hook(unit,p,delta)
		Phase.PULL: _pull(unit,p,delta)

func _dash_remaining(unit) -> float:
	return clampf((unit.last_seen-unit.global_position).dot(axis)+8.0,0.0,DASH_RANGE-travel)

func _dash(unit,p,delta: float) -> void:
	var start: Vector2 = unit.global_position
	var hit: KinematicCollision2D = unit.move_and_collide(axis * minf(270.0*delta,_dash_remaining(unit)))
	var end: Vector2 = unit.global_position
	travel += start.distance_to(end)
	unit._animate_travel(delta,start.distance_to(end))
	var near := Geometry2D.get_closest_point_to_segment(p.global_position,start,end)
	if (hit and hit.get_collider()==p) or (near.distance_to(p.global_position) <= unit.hull_radius+p.RIM_RADIUS+0.3 and unit.has_line_to(p.global_position)):
		_recover(unit,DIVE_RECOVERY)
		unit.attack_wait = unit.attack_interval
		if not p.dodge_attack():
			unit.show_contact(false)
			unit.encounter.damage_player(12.0)
			p.take_dive_impact()
			p.action_reported.emit("俯冲命中 · 体力 −12", &"enemy")
	elif hit:
		_recover(unit,DIVE_RECOVERY)
		if hit.get_collider() is StaticBody2D or hit.get_collider() is AnimatableBody2D:
			unit.stagger(0.75)
	elif _dash_remaining(unit) <= 0.001:
		_recover(unit,DIVE_RECOVERY)

func finish_hook(unit) -> void:
	_recover(unit,HOOK_RECOVERY)

func _hook(unit,p,delta: float) -> void:
	var start: Vector2 = unit.global_position + axis*travel
	var limit := IRON_RANGE if unit.iron else HOOK_RANGE
	travel = minf(limit,travel+210.0*delta)
	var end: Vector2 = unit.global_position + axis*travel
	if not unit.has_line_to(end):
		finish_hook(unit)
		return
	var closest := Geometry2D.get_closest_point_to_segment(p.global_position,start,end)
	var contact: bool = closest.distance_to(p.global_position) <= 3.0+p.RIM_RADIUS
	var stop: Vector2 = closest if contact else end
	var point: Vector2 = unit.encounter.intercept_wave(start,stop,delta)
	if point.is_finite():
		finish_hook(unit)
		return
	if contact:
		if not unit.has_line_to(p.global_position) or p.capture_arm or p.zipper_hook or is_instance_valid(p.tow_source) or (unit.iron and p.step.active) or p.dodge_attack():
			finish_hook(unit)
			return
		phase = Phase.PULL
		left = IRON_PULL if unit.iron else PULL_TIME
		var gap: float = unit.global_position.distance_to(p.global_position)
		travel = gap if unit.kind==unit.Kind.DRONE else minf(IRON_RANGE if unit.iron else PULL_RANGE,maxf(0,gap-17.5))
		p.tow_source = unit
		p.velocity = Vector2.ZERO
		p.step.active = false
		p._cancel_windup()
		p.grip_invalidated.emit()
		p.action_reported.emit("牵引索命中",&"enemy")
	elif travel >= limit: finish_hook(unit)

func _pull(unit,p,delta: float) -> void:
	if p.tow_source != unit or not unit.has_line_to(p.global_position) or p.capture_arm or p.zipper_hook:
		finish_hook(unit)
		return
	var offset: Vector2 = unit.global_position-p.global_position
	var step := travel*minf(delta,left)/(IRON_PULL if unit.iron else PULL_TIME)
	if unit.kind == unit.Kind.DRONE:
		# Reverse with the cable under tension. The normal player sweep pushes
		# the seat out along the same lane, without ignoring any colliders.
		var reverse := clampf(TOW_CLEARANCE+step-offset.length(),0,step)
		if reverse>0: unit.move_and_collide(offset.normalized()*reverse)
	step = minf(maxf(0,unit.global_position.distance_to(p.global_position)-17.5),step)
	if step > 0.0 and p.perform_motion(offset.normalized()*step):
		finish_hook(unit)
		return
	left -= delta
	if left <= 0.00001:
		finish_hook(unit)

func windup(drone: bool) -> float:
	if phase != Phase.MELEE: return 0.0
	var start := DRONE_WINDUP if drone else duration*BOX_WINDUP
	var elapsed := duration-left
	return smoothstep(0.0,start,elapsed) if elapsed < start else 0.0

func draw(unit) -> void:
	if phase == Phase.IDLE: return
	var drone: bool = unit.kind == unit.Kind.DRONE
	var tint := Color("#ff535e") if drone else Color("#ffbd54")
	var at := Vector2.RIGHT*10.0
	if drone and phase in [Phase.HOOK,Phase.PULL]:
		_draw_winch(unit,at,tint)
		return
	var charge := windup(drone)
	if not drone and not unit.iron:
		var open := 1.0-left/duration if phase == Phase.AIM else 1.0
		if phase == Phase.MELEE: open = charge if duration-left < duration*BOX_WINDUP else minf(1.0,left/(duration*BOX_RECOVERY))
		if phase == Phase.RECOVER: open = left/duration
		var thrust: float = unit._strike_left / unit.STRIKE_FX if phase == Phase.MELEE else 0.
		var extension := 0.0
		if phase == Phase.MELEE and unit.actor and unit.actor.under_table():
			var gap: float = unit.global_position.distance_to(unit.actor.global_position)
			extension = clampf(minf(gap,unit.attack_radius) - unit.BOX_REACH,0.0,20.0) * open
		for side in [-1,1]:
			var wrist := Vector2(10+4*open+3*thrust+extension,side*(5.-2.*thrust))
			var arm := PackedVector2Array([Vector2(4,side*6),Vector2(7,side*(6+4*open)),wrist])
			unit.draw_polyline(arm,Color("#222634"),4.2,true)
			unit.draw_polyline(arm,Color("#b3caca"),2.4,true)
			unit.draw_circle(arm[1],1.6,tint)
			unit.draw_circle(arm[2],1.4,Color("#ffe1ad"))
			if thrust > 0.:
				unit.draw_line(wrist,wrist+Vector2(-6,side*4),Color(tint,thrust),1.1,true)
		if phase == Phase.HOOK or phase == Phase.PULL:
			_draw_winch(unit,at,tint)
			return
		if phase == Phase.AIM:
			var wind := smoothstep(0.,1.,open)
			for side in [-1,1]:
				var center := at+Vector2(3.,side*(7.-wind*4.))
				unit.draw_line(center,center+Vector2(4.,-side*2.),Color("#ffe3a0"),1.3,true)
			unit.draw_circle(at,2.+wind*4.,Color(tint,.26))
			unit.draw_circle(at,1.+wind*1.2,Color("#fff8d6"))
	if phase == Phase.RECOVER: return
	if phase == Phase.MELEE:
		if charge > 0:
			var half := deg_to_rad(unit.view_degrees*0.5)
			var radius: float = unit.attack_radius
			unit.draw_arc(Vector2.ZERO,radius,-half,half,24,Color(tint,0.38),0.8,true)
			unit.draw_arc(Vector2.ZERO,radius,-half*charge,half*charge,24,tint,1.35,true)
			unit.draw_circle(at,2.0+charge*3.0,Color(tint,0.28))
			unit.draw_circle(at,1.0+charge*1.2,tint)
		return
	if phase in [Phase.AIM,Phase.TOW_AIM]:
		var dive := drone and phase == Phase.AIM
		var tip := Vector2.RIGHT*(_dash_remaining(unit) if dive else IRON_RANGE if unit.iron else HOOK_RANGE)
		var progress := 1.0-left/duration
		var w := 8.0 if dive else 4.0
		unit.draw_line(at,tip,Color(tint,0.12+0.14*progress),2*w)
		for side in [-1,1]:
			var shift := Vector2(0,side*w)
			unit.draw_line(at+shift,tip+shift,Color(tint,0.75),0.6,true)
			unit.draw_line(at+shift,at.lerp(tip,progress)+shift,tint,1.4,true)
		for i in 4:
			var v := at.lerp(tip,fposmod(i*0.25+progress*0.5,1.0))
			unit.draw_polyline(PackedVector2Array([v+Vector2(-3,-3),v,v+Vector2(-3,3)]),tint,1.1,true)
		unit.draw_arc(Vector2.ZERO,14,-PI/2,TAU*progress-PI/2,36,tint,1.6,true)
	elif phase == Phase.DASH:
		for i in [-1,0,1]:
			unit.draw_line(Vector2(-6,i*6),Vector2(-minf(travel,32-abs(i)*8),i*6),Color(tint,0.65),2,true)
	else:
		var tip: Vector2 = unit.to_local(unit.actor.global_position) if phase == Phase.PULL else Vector2.RIGHT*travel
		unit.draw_line(at,tip,Color("#24212d"),3.5,true)
		unit.draw_line(at,tip,Color("#d4ecff"),1.4,true)
		unit.draw_dashed_line(at,tip,tint,1.6,3,true)
		unit.draw_circle(tip,3.4,Color("#302433"))
		unit.draw_arc(tip,3.4,-2.4,2.4,14,tint,1.6,true)

# The winch marks move with the cable, including when a pull is interrupted.
func _draw_winch(unit, at: Vector2, tint: Color) -> void:
	var pulling := phase == Phase.PULL
	var tip: Vector2 = unit.to_local(unit.actor.global_position) if pulling else Vector2.RIGHT*travel
	if not pulling and travel <= at.x: return
	var dir := at.direction_to(tip)
	var side := dir.orthogonal()
	var span := at.distance_to(tip)
	var ink := Color("#171e2d")
	var hot := Color("#fff3bf")
	var time := PULL_TIME-left if pulling else 0.
	var latch := smoothstep(0.,.12,time)
	var head := tip-dir*minf(span,7.*latch)
	unit.draw_line(at,head,ink,3.8,true)
	unit.draw_line(at,head,Color("#98b8ce"),2.1,true)
	unit.draw_line(at+side*.65,head+side*.65,Color("#ecf7ff"),.45,true)
	var mark := fposmod(span,7.)
	while mark+3. < at.distance_to(head):
		var link := at+dir*mark
		unit.draw_line(link,link+dir*3.,ink,2.6,true)
		unit.draw_line(link+dir,link+dir*2.5,tint,2.,true)
		mark += 7.
	# The barbs fold around the contact point and leave the actor visible.
	for signum in [-1,1]:
		var wing: Vector2 = side*signum
		var bend := head+wing*(4.+2.*latch)+dir*(1.+3.*latch)
		var claw := PackedVector2Array([head-dir*3.,bend,bend+dir*4.-wing*(2.+latch)])
		unit.draw_polyline(claw,ink,3.4,true)
		unit.draw_polyline(claw,tint,1.8,true)
		unit.draw_circle(claw[2],.95,hot)
		if not pulling:
			unit.draw_line(bend,bend-dir*minf(13.,span),Color(tint,.65),.8,true)
	unit.draw_circle(head,3.,ink)
	unit.draw_circle(head,1.8,hot)
	if pulling and time < .26:
		var fade := 1.-time/.26
		unit.draw_arc(tip,8.+11.*(1.-fade*fade),0,TAU,32,Color(tint,fade),1.35*fade,true)
		for i in 8:
			var ray := Vector2.from_angle(TAU*i/8.+.2)
			var spark := tip+ray*(9.+(1.-fade)*(9.+(i%3)*3.))
			unit.draw_line(spark,spark+ray*5.*fade,Color(hot,fade),1.1,true)
