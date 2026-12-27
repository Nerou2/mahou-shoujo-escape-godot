extends RefCounted

const Binding := preload("res://player/restraint.gd")
const Assist := preload("res://modpanel/struggle.gd")
enum Grade { CLEAN, GRAZE, TIGHTEN }
enum Phase { READY, PUSH, RECOIL, LIFT, RESET }
signal stroke_resolved(grade: Grade)

const DRIVE_SPEED := 1.8
const RETURN_SPEED := 2.4
const STAMINA_RATE := 4.0
const STROKE_SCALE := 1.0 / 3.0

var binding: Binding
var dexterity: int
var drive_speed: float
var return_speed: float
var lead := 0
var held := [false, false]
var phase := Phase.READY
var pose := 0.0
var origin := 0.0
var return_to := 0.0
var released_in_margin := false
var reset_required := false
var feedback := 0.0
var last_grade := Grade.GRAZE
var displayed_durability := 0.0
var exhausted := false
var _zone_stage: Binding.State
var _assisted := false
var green := Vector2.ZERO
var safe := Vector2.ZERO
var dwell := 0.0
var hold_factor := 1.0
var _base_hold := 0.0
var hold_seconds: float:
	get: return _base_hold * hold_factor * Assist.hold_scale(true)
var _rng := RandomNumberGenerator.new()

func _init(item: Binding, dex: int, layout_seed: int = randi()) -> void:
	_rng.seed = layout_seed
	binding = item
	displayed_durability = binding.slip_durability
	set_dexterity(dex)

func set_dexterity(dex: int) -> void:
	dexterity = maxi(0, dex)
	var sensitivity := 1.0 / (1.0 + 0.15 * dexterity)
	drive_speed = DRIVE_SPEED * sensitivity
	return_speed = RETURN_SPEED * sensitivity
	_assisted = binding.hook_assisted
	if _assisted:
		drive_speed *= 0.65
		return_speed *= 0.65
	_choose_zone(green != Vector2.ZERO)

func _choose_zone(keep_target := false) -> void:
	_zone_stage = binding.state(Binding.Method.SLIP)
	var tight := _zone_stage == Binding.State.TIGHT
	var base := 0.12 if tight else 0.155
	var half_width := clampf(base - 0.012 * (binding.difficulty - 2), 0.065, 0.16) + 0.0025 * dexterity
	if _assisted:
		half_width = minf(0.275, half_width * 1.6)
	var margin := (0.014 if tight else 0.038) + 0.004 * dexterity
	var farthest := 0.98-half_width-margin
	var clearance := 3.0*half_width+margin+0.015
	if not keep_target and travel() + clearance > farthest:
		lead = 1-lead
	var start := (origin if lead == 0 else -origin) if keep_target else travel()
	var nearest := minf(farthest, maxf(half_width+0.04, start+clearance))
	var center := clampf((green.x+green.y)*0.5, nearest, farthest) if keep_target else _rng.randf_range(nearest, farthest)
	green = Vector2(center-half_width, center+half_width)
	safe = green + Vector2(-margin, margin)
	_base_hold = clampf(0.62 + 0.035*(binding.difficulty-2) - 0.02*(dexterity-6), 0.42, 0.9)
	if _assisted:
		_base_hold *= 0.5

func refresh_stage() -> void:
	if _assisted != binding.hook_assisted:
		set_dexterity(dexterity)
	if binding.state(Binding.Method.SLIP) != _zone_stage:
		_choose_zone(true)

func finished() -> bool:
	return exhausted or not binding.allows(Binding.Method.SLIP, dexterity) or binding.state(Binding.Method.SLIP) >= Binding.State.LOOSE

static func damage_for(grade: Grade, target: Binding, dex: int, divisor := 1) -> float:
	var damage := target.slip_stroke_effort(dex) * STROKE_SCALE / divisor
	match grade:
		Grade.CLEAN: return damage * target.slip_damage_factor() * Assist.damage(true)
		Grade.TIGHTEN: return -0.5 * damage
	return 0.0

static func damage_steps(grade: Grade, target: Binding, dex: int, divisor := 1) -> Dictionary:
	var lines := PackedStringArray()
	var effective := target.action_dexterity(dex)
	var tight := target.state(Binding.Method.SLIP) == Binding.State.TIGHT
	var factor := 1.0 + 0.35 * (target.difficulty - 1)
	var base := target.slip_stroke_effort(dex) * STROKE_SCALE / divisor
	var amount := damage_for(grade, target, dex, divisor)
	var factors := {
		"base":"%s（含邻接除数 %d）" % [Assist.amount_text(base), divisor],
		"attribute":"灵巧 %d 已计入基础" % effective,
		"talent":"不适用", "rule":"不适用", "restraint":"不适用"
	}
	if effective != dex: lines.append("加固带将灵巧降至 0")
	lines.append("4 + 2 × 有效灵巧 %d = %d" % [effective, 4 + 2 * effective])
	lines.append("难度 %d，除以 %s 得 %s" % [target.difficulty, Assist.amount_text(factor), Assist.amount_text(target.base_effort(effective))])
	lines.append("紧绷 ×0.35" if tight else "贴身 ×0.65")
	lines.append("%s ÷ 3 ÷ 邻接除数 %d = %s（单次基础伤害）" % [Assist.amount_text(target.slip_stroke_effort(dex)), divisor, Assist.amount_text(base)])
	match grade:
		Grade.CLEAN:
			factors.attribute = "灵巧 %d，进度 ×%s" % [effective, Assist.amount_text(target.slip_damage_factor())]
			lines.append("滑脱进度 ×%s" % Assist.amount_text(target.slip_damage_factor()))
			lines.append("MOD ×%s，伤害 %s" % [Assist.amount_text(Assist.damage(true)), Assist.amount_text(amount)])
		Grade.TIGHTEN:
			lines.append("失败回紧 ×0.5 = %s" % Assist.amount_text(-amount))
			lines.append("回紧不乘 MOD 伤害倍率")
		Grade.GRAZE:
			lines.append("擦边，耐久不变")
	return {"lines": lines, "amount": amount, "factors": factors}

func travel() -> float:
	return pose if lead == 0 else -pose

func green_zone() -> Vector2:
	return Assist.widen(green, (green.y - green.x) * 0.5 * Assist.extra_width(true), 1.0)

func safe_zone() -> Vector2:
	return Assist.widen(safe, (green.y - green.x) * 0.5 * Assist.extra_width(true), 1.0)

func position_grade() -> Grade:
	var position := travel()
	var band := green_zone()
	if position >= band.x and position <= band.y:
		return Grade.CLEAN
	var margin := safe_zone()
	if position >= margin.x and position <= margin.y:
		return Grade.GRAZE
	return Grade.TIGHTEN

func _resolve(grade: Grade) -> void:
	last_grade = grade
	feedback = 1.0
	dwell = 0.0
	if grade == Grade.CLEAN:
		# Commit the winning position before notifying the body or selecting another target.
		origin = pose
		return_to = pose
		phase = Phase.READY
	else:
		if phase != Phase.RECOIL:
			return_to = lerpf(origin, pose, 0.5)
		phase = Phase.LIFT if held[lead] and phase == Phase.PUSH else Phase.RESET
	stroke_resolved.emit(grade)
	if not finished() and grade != Grade.CLEAN:
		refresh_stage()
	if grade == Grade.CLEAN and not finished():
		lead = 1-lead
		_choose_zone()

func clear_input() -> void:
	held.assign([false, false])
	reset_required = false
	dwell = 0.0
	if phase == Phase.PUSH:
		return_to = lerpf(origin, pose, 0.5)
	if phase != Phase.READY:
		phase = Phase.RESET

func press(side: int, down: bool) -> void:
	if held[side] == down:
		return
	held[side] = down
	if phase == Phase.LIFT:
		if not held[lead]:
			phase = Phase.RESET
		return
	if finished() or phase == Phase.RESET:
		return
	if phase == Phase.RECOIL:
		if side == lead and down:
			phase = Phase.PUSH
		return
	if reset_required:
		reset_required = held[0] or held[1]
		return
	if phase == Phase.READY and down:
		origin = pose
		if side == lead:
			phase = Phase.PUSH
		else:
			_resolve(Grade.TIGHTEN)
	elif phase == Phase.PUSH and side == lead and not down:
		return_to = lerpf(origin, pose, 0.5)
		released_in_margin = position_grade() == Grade.GRAZE
		phase = Phase.RECOIL

func needs_frame() -> bool:
	return phase in [Phase.PUSH, Phase.RECOIL, Phase.RESET] or feedback > 0.0 or displayed_durability != binding.slip_durability

func advance(delta: float, stamina: float) -> float:
	feedback = move_toward(feedback, 0.0, delta*2.8)
	displayed_durability = move_toward(displayed_durability, binding.slip_durability, delta*1.65*maxf(binding.slip_max_durability, 1.0))
	if phase == Phase.RESET:
		pose = move_toward(pose, return_to, delta*return_speed)
		if pose == return_to:
			phase = Phase.READY
			reset_required = held[0] or held[1]
			if not finished():
				_choose_zone()
		return 0.0
	if phase == Phase.RECOIL and not finished():
		_recoil(delta)
		return 0.0
	if phase != Phase.PUSH or finished():
		return 0.0
	var used := _push(minf(delta, stamina/STAMINA_RATE))
	if used >= stamina / STAMINA_RATE:
		exhausted = true
		if phase == Phase.PUSH:
			return_to = lerpf(origin, pose, 0.5)
			phase = Phase.LIFT
			dwell = 0.0
		return stamina
	return used * STAMINA_RATE

func _push(budget: float) -> float:
	if budget <= 0.0: return 0.0
	var start := travel()
	var edge := safe_zone().y
	var to_edge := maxf(0.0, (edge-start)/drive_speed)
	var duration := minf(budget, to_edge)
	var end := edge if duration == to_edge else start + duration*drive_speed
	var used := _track_segment(end, duration)
	if phase == Phase.PUSH and budget > to_edge:
		_resolve(Grade.TIGHTEN)
	return used

func _recoil(delta: float) -> void:
	var rest := return_to if lead == 0 else -return_to
	var start := travel()
	var duration := minf(delta, absf(rest-start)/return_speed)
	var end := move_toward(start, rest, duration*return_speed)
	_track_segment(end, duration)
	if phase != Phase.RECOIL or not is_equal_approx(end, rest):
		return
	pose = return_to
	_resolve(Grade.GRAZE if released_in_margin or position_grade() == Grade.GRAZE else Grade.TIGHTEN)

# Count only the portion of the movement that was inside the band in either direction.
func _track_segment(end: float, duration: float) -> float:
	var start := travel()
	var distance := end-start
	var band := green_zone()
	var direction := 1.0 if lead == 0 else -1.0
	# 零保持时间也必须实际碰到判定区。往返移动都停在第一个交点，只扣到达交点的体力。
	if hold_seconds <= 0.0 and minf(start, end) <= band.y and maxf(start, end) >= band.x:
		var hit := clampf(start, band.x, band.y)
		var used := duration * (hit - start) / distance if distance != 0.0 else 0.0
		pose = hit * direction
		_resolve(Grade.CLEAN)
		return used
	if duration <= 0.0:
		return 0.0
	var enter := 0.0
	var leave := duration
	if distance != 0.0:
		var a := (band.x-start)/distance
		var b := (band.y-start)/distance
		enter = clampf(minf(a,b), 0.0, 1.0) * duration
		leave = clampf(maxf(a,b), 0.0, 1.0) * duration
	elif position_grade() != Grade.CLEAN:
		leave = 0.0
	if enter > 0.0:
		dwell = 0.0
	var inside := leave-enter
	var remaining := maxf(0.0, hold_seconds - dwell)
	if inside > 0.0 and inside >= remaining:
		var used := enter+remaining
		pose = lerpf(start, end, used/duration)*direction
		_resolve(Grade.CLEAN)
		return used
	pose = end*direction
	dwell = dwell+inside if end >= band.x and end <= band.y else 0.0
	return duration
