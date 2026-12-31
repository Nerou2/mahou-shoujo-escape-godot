extends "res://factory/patrol.gd"

const Art := preload("res://factory/art/restraint_turret.svg")
const HEALTH := 35
const IRON_HEALTH := roundi(HEALTH * 0.5)
const BASE_COUNT := 4
const MAX_COUNT := 6
const IRON_LIMIT := 3
const SITE_COUNT := 10
const MIN_RANGE := 120.0
const MAX_RANGE := 180.0
const TRACK := [0.45, 0.36, 0.28, 0.20]
const CAPACITY := [4, 5, 6, 8, 9, 10]
const RELOAD := [8.0, 8.0, 7.0, 7.0, 6.0, 6.0]
const INTERVAL := 0.45
const WARNING := 0.55
const SPEED := 320.0
const SHOT_COLORS := {2:Color("#ff3948"), 3:Color("#101018"), 4:Color("#2575ff")}
const FOLLOW_RATE := 6.0
const COMMON_FIELDS := ["health", "down_left", "down_duration", "attack_wait", "spotted_for",
	"pursuing_decoy", "last_seen", "warning_left", "stock", "reload_left", "reload_duration"]
const SAVE_FIELDS := COMMON_FIELDS + DAZZLE_FIELDS + ["firing", "rounds", "barrage_left", "barrage_used"]

var reload_duration := 0.0
var warning_left := 0.0
var firing := false
var barrage_left := 0
var barrage_used := false
var _fixed := true
var rounds: Array = []
# Impact sparks are visual only. Do not persist them or sample the encounter RNG.
var _sparks: Array[Dictionary] = []
var _recoil_time := 0.0
var _launch_dir := Vector2.RIGHT
var _launch_grade := 2
const RECOIL_TIME := 0.18
const SPARK_TIME := 0.22

static func valid_snapshot(row: Variant, stage: int) -> bool:
	if not row is Dictionary or not row.has_all(COMMON_FIELDS) or not valid_dazzle(row): return false
	if not row.health is int or row.health < 0 or row.health > HEALTH: return false
	if not row.stock is int or row.stock < 0 or row.stock > CAPACITY[stage]: return false
	if not row.last_seen is Vector2 or not row.last_seen.is_finite() or not row.pursuing_decoy is bool: return false
	for field in ["reload_left","reload_duration","warning_left","down_left","down_duration","attack_wait","spotted_for"]:
		if not row[field] is float or not is_finite(row[field]) or row[field] < 0.0: return false
	if row.reload_left > row.reload_duration or row.reload_duration > RELOAD.max() or (row.stock == 0) != (row.reload_left > 0.0): return false
	if row.warning_left > WARNING or row.down_left > row.down_duration: return false
	if not row.has("rounds"):
		return not row.has("firing") and _valid_flight(row, true)
	if not row.get("firing") is bool or not row.rounds is Array: return false
	var remaining = row.get("barrage_left", 0)
	if not remaining is int or remaining < 0 or remaining > 6 or not row.get("barrage_used",false) is bool: return false
	if remaining and (not row.get("barrage_used", false) or row.health == 0 or row.down_left > 0 or row.firing or row.warning_left > 0): return false
	if row.firing and (row.health == 0 or row.down_left > 0.0 or row.stock == 0 or row.warning_left > 0.0 or row.spotted_for == 0.0): return false
	if row.rounds.size() > ceili(MAX_RANGE / (SPEED * INTERVAL)): return false
	for shot in row.rounds:
		if not shot is Dictionary or not _valid_flight(shot): return false
		if not shot.get("dir") is Vector2 or not shot.dir.is_normalized(): return false
	return true

static func _valid_flight(shot: Dictionary, legacy := false) -> bool:
	if not shot.get("reach") is float or not is_finite(shot.reach) or shot.reach < 0.0 or shot.reach > MAX_RANGE: return false
	if not shot.get("travel") is float: return false
	if shot.has("grade") and (not shot.grade is int or shot.grade not in [2,3,4]): return false
	return (legacy and shot.travel == -1.0) or (shot.travel >= 0.0 and shot.travel < shot.reach)

func restore_flight(row: Dictionary) -> void:
	# Older saves used the barrel direction for a single projectile.
	if not row.has("rounds") and row.travel >= 0.0:
		rounds.append({"dir":_direction(), "travel":row.travel, "reach":row.reach})
	_sync_collision()

func _init(deployed := false) -> void:
	_fixed = not deployed
	kind = Kind.TURRET
	max_health = IRON_HEALTH if deployed else HEALTH
	speed = 0.0

func _ready() -> void:
	super()
	status_changed.connect(queue_redraw)
	encounter.draw.connect(_draw_round)

func _sync_collision() -> void:
	# A recessed mount is targetable by bolts but never obstructs a doorway.
	collision_layer = AIRBORNE_LAYER if health > 0 else 0
	collision_mask = 0

static func range_at(alert_value: int) -> float:
	return lerpf(MIN_RANGE, MAX_RANGE, alert_value / 100.0)

func apply_alert(_tier: int) -> void:
	var capacity: int = CAPACITY[encounter.alert.security_stage]
	stock = capacity if stock == stock_limit else mini(stock, capacity)
	stock_limit = capacity
	view_distance = range_at(encounter.alert.value)
	_sector.clear()
	for i in 48:
		_sector.append(Vector2.from_angle(i * TAU / 48.0) * view_distance)
	if health > 0: _beam_revision = -1
	status_changed.emit()

func _sees(point: Vector2) -> bool:
	return global_position.distance_squared_to(point) <= view_distance * view_distance and has_line_to(point)

func disengage() -> void:
	var was_locked := is_locked()
	if spotted_for > 0.0: queue_redraw()
	warning_left = 0.0
	firing = false
	barrage_left = 0
	super()
	if was_locked: status_changed.emit()

func _physics_process(delta: float) -> void:
	# Include the final frame when a timer reaches zero and its effect disappears.
	var animating := _recoil_time > 0.0 or _flash_left > 0.0 or down_left > 0.0 or reload_left > 0.0
	if _recoil_time > 0.0:
		_recoil_time = maxf(0.0, _recoil_time - delta)
	if not _sparks.is_empty():
		for i in range(_sparks.size()-1,-1,-1):
			_sparks[i].age += delta
			if _sparks[i].age >= SPARK_TIME: _sparks.remove_at(i)
		encounter.queue_redraw()
	# Shots keep their launch direction even as the barrel turns or shuts down.
	if not rounds.is_empty():
		if not encounter.can_engage() or encounter.is_towing():
			rounds.clear()
		else:
			for i in range(rounds.size() - 1, -1, -1):
				if _advance_round(rounds[i], delta): rounds.remove_at(i)
		encounter.queue_redraw()
	var reloading := reload_left > 0.0
	super(delta)
	if reloading and reload_left == 0.0:
		barrage_used = false
	if visible and (animating or spotted_for > 0.0): queue_redraw()

func _update_behavior(delta: float) -> void:
	attack_wait = maxf(0.0, attack_wait - delta)
	if not encounter.can_engage() or encounter.is_towing():
		disengage()
		return
	if barrage_left > 0:
		if attack_wait < 0.000001:
			_launch()
			attack_wait = INTERVAL
			barrage_left -= 1
			if not barrage_left: disengage()
		return
	if reload_left > 0.0: return
	var lure: Node2D = encounter.decoy
	var use_lure := sees_preferred_decoy()
	if not use_lure and not sees_actor():
		if firing: _finish_volley()
		elif spotted_for > 0.0: disengage()
		return
	if pursuing_decoy != use_lure: disengage()
	pursuing_decoy = use_lure
	var target := lure.global_position if use_lure else actor.global_position
	var offset := target - global_position
	if spotted_for == 0.0:
		last_seen = target
	elif not offset.is_zero_approx():
		var angle := lerp_angle(_direction().angle(), offset.angle(), 1.0 - exp(-FOLLOW_RATE * delta))
		last_seen = global_position + Vector2.from_angle(angle) * offset.length()
	if not firing:
		if warning_left <= 0.0:
			spotted_for += delta
			if spotted_for >= TRACK[encounter.alert.tier]:
				warning_left = WARNING
				status_changed.emit()
			return
		warning_left = maxf(0.0, warning_left - delta)
		if warning_left > 0.0: return
		firing = true
	if attack_wait < 0.000001:
		_fire()

# An extra magazine fires down the last line of aim, never tracking through cover.
func _finish_volley() -> void:
	var extra := 3 * Terms.rank("barrage") if _fixed and not barrage_used else 0
	disengage()
	if extra > 0:
		barrage_used = true
		barrage_left = extra
		status_changed.emit()
		queue_redraw()

func _launch() -> void:
	echo_action = true
	var grade: int = encounter.alert.turret_grade(encounter.rng.randi_range(0,99))
	_recoil_time = RECOIL_TIME
	_launch_dir = _direction()
	_launch_grade = grade
	queue_redraw()
	encounter.queue_redraw()
	rounds.append({"dir":_launch_dir, "travel":0.0, "reach":view_distance, "grade":grade})

func _fire() -> void:
	_launch()
	stock -= 1
	if stock == 0:
		reload_duration = RELOAD[encounter.alert.security_stage]
		reload_left = reload_duration
		_finish_volley()
		if barrage_left: attack_wait = INTERVAL
	else:
		attack_wait = INTERVAL
		status_changed.emit()

func _direction() -> Vector2:
	var dir := global_position.direction_to(last_seen) if last_seen != Vector2.ZERO else Vector2.RIGHT
	return Vector2.RIGHT if dir == Vector2.ZERO else dir

func _before_target(start: Vector2, end: Vector2, center: Vector2, radius: float) -> Vector2:
	if start == end or start.distance_squared_to(center) <= radius*radius: return start
	var t := Geometry2D.segment_intersects_circle(start,end,center,radius)
	return start.lerp(end,t) if t >= 0 else end

# Return true when the round has hit something or exhausted its range.
func _advance_round(shot: Dictionary, delta: float) -> bool:
	var dir: Vector2 = shot.dir
	var start: Vector2 = global_position + dir * shot.travel
	shot.travel = minf(shot.reach, shot.travel + SPEED * delta)
	var end: Vector2 = global_position + dir * shot.travel
	var lure: Node2D = encounter.decoy
	if get_tree().has_group(&"wave_shots"):
		var stop := end
		if actor.invisible_left <= 0.0:
			stop = _before_target(start,stop,actor.global_position,Actor.RIM_RADIUS+1.5)
		if lure: stop = _before_target(start,stop,lure.global_position,Actor.RIM_RADIUS)
		if start != stop and sight.room.clear_between(start,stop,eye_height):
			var point: Vector2 = encounter.intercept_wave(start,stop,delta)
			if point.is_finite():
				_impact(shot,point,false)
				return true
	if lure and Geometry2D.get_closest_point_to_segment(lure.global_position, start, end).distance_squared_to(lure.global_position) <= Actor.RIM_RADIUS*Actor.RIM_RADIUS:
		return true
	if actor.invisible_left <= 0.0:
		var at := actor.global_position
		var closest := Geometry2D.get_closest_point_to_segment(at, start, end)
		if closest.distance_squared_to(at) <= (Actor.RIM_RADIUS + 1.5)**2:
			if sight.room.clear_between(start, at, eye_height) and not actor.dodge_attack():
				var grade := _shot_grade(shot)
				var slot: StringName = encounter.alert.add_random(actor.body, encounter.rng, false, false, grade)
				if slot != &"":
					_impact(shot, closest, true)
					show_contact(true)
					encounter.report_device_hit(12.0)
					actor.action_reported.emit(tr("炮台命中 · ") + tr(actor.body.binding_at(slot).display_name), &"enemy")
			return true
	if shot.travel >= shot.reach: return true
	if sight.room.clear_between(start, end, eye_height): return false
	_impact(shot, start, false)
	return true

func _impact(shot: Dictionary, point: Vector2, direct: bool) -> void:
	if sight.can_see(point, false, true):
		_sparks.append({"at":point, "dir":shot.dir, "grade":_shot_grade(shot), "direct":direct, "age":0.0})

func description() -> String:
	var state := "警戒中"
	if health <= 0: state = "停机"
	elif down_left > 0.0: state = "眩晕"
	elif firing or barrage_left: state = "连射中"
	elif warning_left > 0.0: state = "已锁定"
	elif reload_left > 0.0: state = "装填中"
	return tr("%s　生命 %d / %d\n射程 %s 米　余弹 %d / %d") % [
		tr(state) + resistance_text(), health, max_health, String.num(view_distance / UNITS_PER_METRE, 3), stock, stock_limit]

func _draw_beam() -> void:
	_beam.draw_set_transform_matrix(_beam.global_transform.affine_inverse())
	Geometry.paint_regions(_beam, _visible_sector, Color("#ffa65512"))

func is_locked() -> bool:
	return firing or barrage_left > 0 or warning_left > 0.0

func _draw() -> void:
	var red := Color("#ff544a")
	var gold := Color("#ffc65a")
	var tint := Color("#6d7782") if health <= 0 else Color.WHITE.lerp(Color("#ff8778"), _flash_left / HIT_FLASH)
	draw_texture_rect(Art, Rect2(-11,-11,22,22), false, tint)
	var dir := _direction()
	var locked := is_locked()
	if spotted_for > 0.0 and not locked:
		draw_dashed_line(Vector2.ZERO, to_local(last_seen), gold, 0.85, 4.0, true)
		draw_arc(Vector2.ZERO, 12, -PI/2, TAU * spotted_for / TRACK[encounter.alert.tier] - PI/2, 32, gold, 1.5, true)
	var recoil := _recoil_time / RECOIL_TIME
	if warning_left > 0.:
		var charge := 1.-warning_left/WARNING
		var nose := dir * 13.
		draw_circle(nose,3.+4.*charge,Color(red,.12+.22*charge))
		draw_circle(nose,1.+charge*1.7,Color("#fff1ae"))
		for i in 3:
			var a := dir.angle()+TAU*i/3.+charge*1.6
			draw_arc(nose,10.-6.*charge,a,a+.92,10,Color("#ffcd79"),.8,true)
	if recoil > 0.:
		_draw_blast(recoil)
	draw_set_transform(-dir * 3.2 * recoil * recoil, dir.angle())
	draw_rect(Rect2(0,-3.6,14,7.2), Color("#142534"))
	draw_rect(Rect2(1,-2.4,12,4.8), Color("#728d98") * tint)
	draw_rect(Rect2(9,-3.2,3,6.4), (red if locked else gold) * tint)
	draw_circle(Vector2.ZERO, 5.0, Color("#1b3041"))
	draw_circle(Vector2.ZERO, 3.3, (red if locked else gold) if health > 0 and down_left <= 0 else Color("#485460"))
	draw_set_transform(Vector2.ZERO, 0)
	_draw_status(13.0)
	if health <= 0: return
	draw_rect(Rect2(-10,16,20,3.5), Color("#152334"))
	if reload_left > 0.0:
		draw_rect(Rect2(-9.5,16.5,19 * (1.0 - reload_left / reload_duration),2.5), Color("#77d6e0"))
	else:
		var step := 19.0 / stock_limit
		for i in stock_limit:
			draw_rect(Rect2(-9.4 + step * i,16.5,step - 0.6,2.5), gold if i < stock else Color("#435461"))

# Grade 3 keeps a dark shell but throws a visible steel-blue glint.
func tracer_color(grade: int) -> Color:
	return Color("#96dcff") if grade == 3 else SHOT_COLORS[grade].lerp(Color.WHITE,.32)

func _draw_blast(recoil: float) -> void:
	var muzzle := _launch_dir*14.
	var angle := _launch_dir.angle()
	var side := _launch_dir.orthogonal()
	var glow := tracer_color(_launch_grade)
	var flash := recoil*recoil
	var tip := muzzle+_launch_dir*16.*flash
	draw_circle(muzzle,9.*recoil,Color(glow,.38*recoil))
	draw_arc(muzzle,4.+12.*(1.-flash),angle-1.12,angle+1.12,22,Color(glow,recoil),.9,true)
	draw_colored_polygon(PackedVector2Array([muzzle+side*3.,tip,muzzle-side*3.]),Color("#fff7d6",flash))
	for i in [-2,-1,1,2]:
		var ray := _launch_dir.rotated(i*.51)
		var at := muzzle+ray*(1.-flash)*(8. if absi(i)==1 else 12.)
		draw_line(at,at+ray*6.*recoil,Color("#ffde99",recoil),1.3,true)

func _shot_grade(shot: Dictionary) -> int:
	# Legacy rounds did not record a grade. Match their contact rule when drawing.
	return shot.get("grade", maxi(2, encounter.alert.tier + 1))

func _draw_round() -> void:
	for spark in _sparks:
		if not sight.can_see(spark.at, false, true): continue
		var center: Vector2 = encounter.to_local(spark.at)
		var t: float = spark.age / SPARK_TIME
		var fade := 1.0 - t
		var hue: Color = SHOT_COLORS[spark.grade]
		var edge := tracer_color(spark.grade).lerp(Color.WHITE,.38)
		if t < .42:
			encounter.draw_circle(center,7.+11.*t,Color(edge,.35*(1.-t/.42)))
		var spread := PI if spark.direct else 1.15
		var axis: float = spark.dir.angle() + PI
		encounter.draw_arc(center, 2.0 + 8.0 * (1.0-fade*fade), axis-spread, axis+spread, 32, Color(edge, fade), 0.85, true)
		for i in 9:
			var ray := Vector2.from_angle(axis + (i / 9.0 * 2.0 - 1.0) * spread)
			var tip: Vector2 = center + ray * (2.0 + (9 + i % 3 * 3) * (1.0 - fade*fade)) + Vector2.DOWN * t*t*3.0
			encounter.draw_line(tip-ray*4.0*fade, tip, Color(hue, fade), 1.6, true)
			encounter.draw_circle(tip, 0.75*fade, Color(edge,fade))
	for shot in rounds:
		_draw_projectile(shot.dir, shot.travel, _shot_grade(shot))

func _draw_projectile(dir: Vector2, travel: float, grade: int) -> void:
	if travel < 14.: return
	var point := global_position + dir * travel
	if not sight.can_see(point, false, true): return
	var at: Vector2 = encounter.to_local(point)
	var tint: Color = SHOT_COLORS[grade]
	var length := minf(travel-14., 25.0)
	var tail := at - dir * length
	var side := dir.orthogonal()
	var glint := tracer_color(grade)
	var rim := Color("#dce4f2") if grade == 3 else Color("#172035")
	if length > 0.1:
		encounter.draw_colored_polygon(PackedVector2Array([tail,at-side*4.2,at+side*4.2]),Color(rim,0.56))
		encounter.draw_colored_polygon(PackedVector2Array([tail,at-side*3.3,at+side*3.3]),Color(tint,0.86))
		for signum in [-1,1]:
			var offset: Vector2 = side * signum * (3.4 + sin(travel*0.22)*0.6)
			encounter.draw_line(tail.lerp(at,0.33)+offset*0.5, at-dir*2.0+offset, Color(glint,0.8), 0.55, true)
	# A banded shell with a bright nose stays legible over its own tracer.
	encounter.draw_circle(at,7.,Color(glint,.16))
	var back := at-dir*5.
	var nose := at+dir*1.5
	encounter.draw_line(back,nose,rim,9.,true)
	encounter.draw_line(back+dir*.6,nose,tint,7.,true)
	encounter.draw_line(back+side*2.,nose+side*2.,glint,.85,true)
	encounter.draw_line(back+dir*1.8-side*4.,back+dir*1.8+side*4.,Color("#fff1ca"),1.15,true)
	encounter.draw_arc(nose,3.8,dir.angle()-PI*.5,dir.angle()+PI*.5,16,rim,1.4,true)
	encounter.draw_arc(nose,3.,dir.angle()-PI*.5,dir.angle()+PI*.5,16,tint,1.3,true)
	encounter.draw_arc(nose,3.,dir.angle()-.95,dir.angle()+.95,10,Color.WHITE,.95,true)
