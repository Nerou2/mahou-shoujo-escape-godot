extends Node2D

const Moves := preload("res://player/techniques.gd")
const CombatHit := preload("res://modpanel/combat_hit.gd")
const Patrol := preload("res://factory/patrol.gd")
const Sight := preload("res://factory/sight.gd")
const SPEED := 180.0
const TURN_RATE := 8.0
const MAX_TRAVEL := 288.0
const IMPACT_SECONDS := 0.18

var gun_rank := 0
var wave := false
var interceptions := 0
var windup := 0.0
var direction := Vector2.UP
var target: Patrol
var charge := 0.0
var damage := 3
var _remaining := MAX_TRAVEL
var _impact_left := 0.0
var _hit_patrol := false
var _normal := Vector2.ZERO
var _trail := PackedVector2Array()
var _encounter
var _source: CharacterBody2D
var _sight: Sight
var _ray: PhysicsRayQueryParameters2D

static func make_ray(source: CharacterBody2D) -> PhysicsRayQueryParameters2D:
	var ray := PhysicsRayQueryParameters2D.new()
	ray.collision_mask = 1 | Patrol.AIRBORNE_LAYER
	ray.exclude = [source.get_rid()]
	ray.hit_from_inside = true
	return ray

func _setup(source: CharacterBody2D, sight: Sight) -> void:
	_encounter = get_parent().get_node_or_null("PatrolEncounter")
	_source = source
	_sight = sight
	_ray = make_ray(source)
	z_index = 3
	process_physics_priority = 4

func launch_wave(source: CharacterBody2D, sight: Sight, strong: bool) -> void:
	_setup(source,sight)
	wave = true
	add_to_group(&"wave_shots")
	charge = 1.0 if strong else 0.0
	windup = Moves.WAVE_WINDUP
	_remaining = Moves.WAVE_REACH
	global_position = source.marker.global_position + direction * 6.0
	_update_visibility()

func launch(source: CharacterBody2D, sight: Sight, tip: Vector2) -> void:
	_setup(source, sight)
	if gun_rank: _remaining = Moves.Firearm.RANGE[gun_rank] - source.marker.global_position.distance_to(tip)
	# The arrow may extend through a thin door while the body is flush against it.
	global_position = source.marker.global_position
	_travel_to(tip)
	_update_visibility()

func resume_flight(source: CharacterBody2D, sight: Sight) -> void:
	if wave: add_to_group(&"wave_shots")
	# The muzzle segment was already tested before saving.
	_setup(source, sight)
	_update_visibility()

# Turrets advance before bolts. Sweep relative motion up to the first obstruction.
func intercept_fraction(start: Vector2, end: Vector2, delta: float) -> float:
	if not wave or is_queued_for_deletion() or _impact_left > 0 or windup > 0: return INF
	var motion := direction * minf(SPEED * delta, _remaining)
	var radius := 10.0 + 2.4 * charge
	var offset := start - global_position
	var t := 0.0 if offset.length_squared() <= radius * radius else Geometry2D.segment_intersects_circle(offset, end - global_position - motion, Vector2.ZERO, radius)
	if t < 0.0: return INF
	_ray.from = global_position
	_ray.to = global_position + motion * t
	var space := get_world_2d().direct_space_state
	if t > 0.0 and not space.intersect_ray(_ray).is_empty(): return INF
	_ray.from = _ray.to
	_ray.to = start.lerp(end,t)
	if not space.intersect_ray(_ray).is_empty(): return INF
	return t

func intercept_round(point: Vector2) -> void:
	interceptions += 1
	if charge > 0.0 and interceptions == 1:
		damage = maxi(1, roundi(damage * 0.5))
		return
	global_position = point
	_impact_left = IMPACT_SECONDS
	_update_visibility()

# The preview only queries the segment. A flying bolt alone applies the hit.
static func trace(stage: Node2D, ray: PhysicsRayQueryParameters2D, start: Vector2, end: Vector2, is_wave := false) -> Dictionary:
	ray.from = start
	ray.to = end
	var hit := stage.get_world_2d().direct_space_state.intersect_ray(ray)
	if is_wave or (not stage.lines and stage.capture_arms.is_empty()): return hit
	var stop: Vector2 = hit.get("position",end)
	var closest := 2.0
	var target_arm
	for arm in stage.capture_arms:
		if not arm.bolt_target(): continue
		var pivot: Vector2 = arm.global_position + arm.pivot_offset()
		var fraction := 0.0 if start.distance_squared_to(pivot) <= arm.HIT_RADIUS*arm.HIT_RADIUS else Geometry2D.segment_intersects_circle(start,stop,pivot,arm.HIT_RADIUS)
		if fraction >= 0 and fraction < closest:
			closest = fraction
			target_arm = arm
	var sensor: Array = stage.lines.bolt_hit(start,stop,closest) if stage.lines else []
	if not sensor.is_empty():
		return {"position":start.lerp(stop,sensor[1]), "sensor":sensor[0]}
	if target_arm:
		return {"position":start.lerp(stop,closest), "arm":target_arm}
	return hit

func _travel_to(end: Vector2) -> void:
	var hit := trace(get_parent(),_ray,global_position,end,wave)
	var stop: Vector2 = hit.get("position",end)
	if _encounter and _encounter.iron_unit:
		var block: Vector2 = _encounter.iron_unit.shield_contact(global_position,stop)
		if block.is_finite():
			global_position = block
			_normal = -direction
			target = null
			_impact_left = IMPACT_SECONDS
			return
	global_position = stop
	if hit.is_empty(): return
	_normal = hit.get("normal", -direction)
	if _normal == Vector2.ZERO: _normal = -direction
	if hit.has("arm"):
		_hit_patrol = true
		hit.arm.take_hit(damage)
	elif hit.has("sensor"):
		_hit_patrol = true
		get_parent().lines.destroy(hit.sensor,global_position)
	else:
		_hit_patrol = hit.collider is Patrol or ((wave or gun_rank) and hit.collider.is_in_group(&"melee_targets"))
		if _hit_patrol:
			var inflicted := CombatHit.direct(hit.collider, damage, wave or gun_rank > 0)
			if inflicted > 0 and hit.collider is Patrol and hit.collider.iron:
				hit.collider.on_ranged_hit(direction)
			if wave and charge > 0.0 and hit.collider is Patrol:
				hit.collider.push_back(direction * Moves.PUSH_DISTANCE)
	target = null
	_impact_left = IMPACT_SECONDS

func _physics_process(delta: float) -> void:
	if windup > 0.0:
		windup = maxf(0.0,windup-delta)
		global_position = _source.marker.global_position
		if windup > 0.0:
			global_position += direction * lerpf(12.0,6.0,windup / Moves.WAVE_WINDUP)
		else:
			_travel_to(global_position + direction * 12.0)
			_remaining -= 12.0
		_update_visibility()
		return
	if _impact_left > 0.0:
		_impact_left = maxf(0.0, _impact_left - delta)
		if _impact_left <= 0.0:
			queue_free()
	else:
		if not is_instance_valid(target) or target.health == 0 or _source.body.blindfold_level > 0:
			target = null
		if target and _remaining < MAX_TRAVEL:
			var offset := target.global_position - global_position
			if not offset.is_zero_approx():
				var rate := maxf(TURN_RATE, 2.2 * SPEED / maxf(offset.length(), 1.0))
				direction = Vector2.from_angle(rotate_toward(direction.angle(), offset.angle(), rate * delta))
		var speed: float = Moves.Firearm.SPEED[gun_rank] if gun_rank else SPEED
		var step := minf(speed * delta, _remaining)
		_trail.append(global_position)
		if _trail.size() > 6:
			_trail.remove_at(0)
		_travel_to(global_position + direction * step)
		_remaining -= step
		if _remaining <= 0.0 and _impact_left == 0.0:
			queue_free()
	_update_visibility()

func _update_visibility() -> void:
	visible = _sight.can_see(global_position, false, true)
	if visible: queue_redraw()

func _draw_wave() -> void:
	draw_set_transform(Vector2.ZERO,direction.angle())
	var size := 6.0 + 2.4 * charge
	var t := 1.0 - _impact_left / IMPACT_SECONDS
	if _impact_left > 0.0:
		draw_circle(Vector2.ZERO,size*(1.0+t),Color("#44dfff",0.32*(1.0-t)))
		draw_arc(Vector2.ZERO,size*(1.0+t),0,TAU,24,Color(0.4,0.85,1.0,1.0-t),1.3,true)
		for i in 12:
			var ray := Vector2.from_angle(i*TAU/12)*size
			draw_line(ray*t,ray*(t+1.0)*(1.0 if i%2 else 1.5),Color(0.8,1,1,1-t),1.2,true)
		for side in [-1,1]:
			var a: float = side*PI*.5
			draw_arc(Vector2.ZERO,size*(1.+1.75*t),a-.94,a+.94,18,Color("#81faff",1.-t),1.5*(1.-t),true)
		size *= 1.0 - t
	elif windup > 0.0:
		var progress := 1.0 - windup/Moves.WAVE_WINDUP
		for i in 6:
			var d := Vector2.from_angle(i*TAU/6.+progress*.75)
			draw_line(d*size*(1.6-progress),d*size*(2.3-progress),Color("#90ffff",progress),1.,true)
		draw_arc(Vector2.ZERO,size*(2.0-progress),-progress*PI,PI-progress*PI,18,Color("#99eaff"),0.85,true)
		size *= 0.22 + 0.65 * progress
	else:
		var phase := _remaining * 0.14
		# Two counter-rotating wakes frame the core without obscuring the target.
		for side in [-1,1]:
			var wake := PackedVector2Array()
			for i in 13:
				var u := i / 12.0
				wake.append(Vector2(0.5-3.5*u,side*(0.84+0.34*sin(phase+u*PI))*(1.0-u*0.64))*size)
			draw_polyline(wake,Color("#327cfa69"),2.6,true)
			draw_polyline(wake,Color("#bcfeff"),0.6,true)
		if charge > 0:
			draw_arc(Vector2.ZERO,size*1.5,-1.32,1.32,22,Color("#fff3a6"),0.88,true)
		var outline := PackedVector2Array()
		for i in 22:
			var angle := -PI + TAU*i/22.0
			var edge := Vector2.from_angle(angle)
			var ripple := 1.0 + 0.09*sin(angle*6.0+phase) + 0.06*sin(angle*11.0-phase)
			outline.append(edge*size*ripple*1.25)
		draw_colored_polygon(outline, Color("#2175f8a0"))
		for i in 7:
			var side := (i-3)*0.29
			var curl := 0.23*sin(phase+i*1.7)
			var tail := Vector2(-2.9+absf(side)*1.1+0.48*sin(phase+i),side+curl)
			var bend := Vector2(-1.2,side*0.94-curl)
			var edge := Vector2(-0.28,side)
			var points := PackedVector2Array()
			for point: Vector2 in [edge-Vector2(0,0.27),bend-Vector2(0,0.14),tail,bend+Vector2(0,0.14),edge+Vector2(0,0.27)]:
				points.append(point*size)
			draw_colored_polygon(points,Color("#249affbe"))
			draw_polyline(PackedVector2Array([edge*size,bend*size,tail*size]),Color("#96faffcb"),0.65,true)
	draw_circle(Vector2.ZERO,size*1.48,Color("#368cff35"))
	draw_circle(Vector2.ZERO,size,Color("#1c88fa"))
	draw_arc(Vector2.ZERO,size*1.06,-2.2,2.2,24,Color("#83faff"),1.4,true)
	for i in 3:
		var angle := i*TAU/3.0+_remaining*0.09
		draw_arc(Vector2.ZERO,size*(1.27+0.07*sin(angle*3.0)),angle,angle+0.96,9,Color("#b5faff"),0.55,true)
	draw_circle(Vector2.ZERO,size*0.78,Color("#81eeff"))
	draw_circle(Vector2(size*0.16,0),size*0.57,Color.WHITE)

func _draw_round() -> void:
	var tint: Color = Moves.Firearm.TINT[gun_rank]
	var sniper := gun_rank == Moves.Firearm.SNIPER
	var t := 1.-_impact_left/IMPACT_SECONDS if _impact_left > 0. else 0.
	var fade := 1.-t
	# Use the swept path so a hit never extends its tracer beyond the wall.
	var span := global_position.distance_to(_trail[0]) if not _trail.is_empty() else 0.
	var length := minf(span,82. if sniper else 24. if gun_rank == Moves.Firearm.RIFLE else 18.)
	var tail := -direction*length*fade
	if length > .1:
		var wing := direction.orthogonal()*(2.6 if sniper else 1.5)
		draw_colored_polygon(PackedVector2Array([tail,wing,-wing]),Color(tint,.64*fade))
		draw_line(tail,Vector2.ZERO,Color(tint,.25*fade),5. if sniper else 3.,true)
		draw_line(tail*.84,Vector2.ZERO,Color(Color.WHITE,fade),1.1,true)
		if sniper:
			for signum in [-1,1]:
				var edge: Vector2 = wing*signum
				draw_line(tail*.94+edge*.65,tail*.36+edge,Color(tint,.85*fade),.68,true)
	if _impact_left <= 0.:
		draw_circle(Vector2.ZERO,3.8,Color(tint,.2))
		draw_line(-direction*4.,Vector2.ZERO,Color.WHITE,2.,true)
		return
	var spread := PI if _hit_patrol else 1.34
	var radius := 17. if sniper else 9.
	var angle := _normal.angle()
	var reach := radius*(1.-fade*fade)
	draw_circle(Vector2.ZERO,radius*.56*fade,Color(tint,.5*fade))
	draw_arc(Vector2.ZERO,2.+reach,angle-spread,angle+spread,32,Color(tint,fade),1.4*fade,true)
	for i in (14 if sniper else 8):
		var ray := Vector2.from_angle(angle+spread*(fmod(.618*i,1.)*2.-1.))
		var point := ray*reach*(.62+(i*7%5)*.26)
		draw_line(point,point+ray*radius*.52*fade,Color(tint,fade),1.35*fade,true)
		draw_circle(point,.74*fade,Color.WHITE)
	if sniper:
		var streak := direction.orthogonal()*radius*fade
		draw_line(-streak,streak,Color(Color.WHITE,fade),1.25,true)

func _draw() -> void:
	if gun_rank:
		_draw_round()
		return
	if wave:
		_draw_wave()
		return
	var radius := lerpf(1.65, 3.6, charge)
	if _impact_left > 0.0:
		var t := 1.0 - _impact_left / IMPACT_SECONDS
		# A wall sheds fragments back into the room. A direct hit blooms in all directions.
		var ink := Color("#ffdc96") if _hit_patrol else Color("#ceb6ff")
		draw_circle(Vector2.ZERO,radius*(2.0+t),Color(ink,0.28*(1.0-t)))
		if charge > 0.:
			for i in 6:
				var a := i*PI/3.+.5*t
				var center := Vector2.from_angle(a)*radius*(1.5+3.8*t)
				var edge := Vector2.from_angle(a+.84)*radius*(1.-t)*charge
				draw_line(center-edge,center+edge,Color("#f2cdff",1.-t),1.2,true)
		var arc := PI if _hit_patrol else 1.23
		var start := _normal.angle() - arc
		for i in 9:
			var ray := Vector2.from_angle(start + arc * 2.0 * i / 9.0)
			var reach := radius * (5.0 if i % 2 == 0 else 3.2)
			draw_line(ray * reach * t, ray * reach * (0.55 + 0.45 * t), Color(ink, 1.0 - t), 0.85, true)
		draw_arc(Vector2.ZERO, radius + 4.0 * t, start, start + arc * 2.0, 32, Color(ink, 1.0 - t), 0.7, true)
		draw_circle(Vector2.ZERO, radius * (1.0 - t), Color("#f6edff"), true, -1, true)
		return
	var previous := Vector2.ZERO
	var last_offset := Vector2.ZERO
	for i in range(_trail.size() - 1, -1, -1):
		var point := to_local(_trail[i])
		var weight := (i + 1.0) / _trail.size()
		if previous.distance_squared_to(point) > 0.01:
			var lateral := (point-previous).normalized().orthogonal()
			var offset := lateral*radius*sin(i*1.2+_remaining*0.09)*(1.0-weight)*2.0
			for side in [-1,1]:
				draw_line(previous+last_offset*side,point+offset*side,Color("#dfcdff",weight*0.65),0.48,true)
			last_offset = offset
			draw_line(previous, point, Color(0.73, 0.61, 1.0, weight * 0.75), radius * weight * 1.5, true)
			draw_line(previous, point, Color(0.92, 0.89, 1.0, weight), radius * weight * 0.52, true)
		previous = point
	for side in [-1,1]:
		var angle: float = direction.angle()+side*PI*0.5
		draw_arc(Vector2.ZERO, radius*(2.3+charge*0.45), angle-0.65,angle+0.65,9,Color("#ebcaff"),0.5,true)
	draw_circle(Vector2.ZERO, radius * 1.9, Color("#ad83f352"), true, -1, true)
	draw_circle(Vector2.ZERO, radius * 1.2, Color("#c49bff"), true, -1, true)
	draw_circle(Vector2.ZERO, radius * 0.74, Color("#fff8ff"), true, -1, true)
	if charge > 0.0:
		for i in 3:
			var a := i*TAU/3.+_remaining*.032
			draw_arc(Vector2.ZERO,radius*2.2,a,a+.84,12,Color("#f6d6ff",charge),.86,true)
		var axis := direction.orthogonal() * radius * (1.0 + charge)
		draw_line(-axis, axis, Color(1, 1, 1, charge), 0.55, true)
