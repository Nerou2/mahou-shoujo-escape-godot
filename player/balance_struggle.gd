extends RefCounted

const Binding := preload("res://player/restraint.gd")
const Assist := preload("res://modpanel/struggle.gd")
signal zone_scored
signal hold_lost
enum Phase { READY, ACTIVE, FINISHED }
const SAVE_FIELDS := ["phase","strength","dexterity","other_region_levels","result_damage","total_pairs","completed",
	"active_side","second_side","zones","hold_factor","_base_hold","held","ends","dwell","extension","_strokes",
	"_final_starts","_single_near","_single_span","_single_width","_single_hold","_tension"]
const DRAIN := 4.0
const TIGHT_PAIRS := 3
const RAIL_LENGTH := 13.0
const MIN_DISTANCE := 0.65
const REST_LENGTH := [8.60, 7.76, 6.92, 6.08, 5.24]
const EXTENSION_PER_STRENGTH := 0.12
const DAMAGE_PER_STRENGTH := 0.05
const SIDE_SHIFT := 3.15
const ZONE_STOP_LEVEL := 5
const ZONE_SPEED_PER_LEVEL := 0.12
const FINAL_REFERENCE := [0.0, 2.6, 3.4, 7.2, 9.2]
# Distances are measured from the center to the inner edge of a zone.
const SINGLE_NEAR := [4.82, 5.37, 5.87, 6.26, 5.89]

var phase := Phase.READY
const DEX_MARGIN := 0.025
var strength: int
var dexterity: int
var level: int
var other_region_levels := 0
var zone_speed: float:
	get: return ZONE_SPEED_PER_LEVEL * maxi(0, ZONE_STOP_LEVEL - level - other_region_levels)
var result_damage := 0.0
var total_pairs: int
var _is_rope: bool
var tight_round: bool:
	# Saves restore the original layout even when a completed round changed the item's fit.
	get: return total_pairs == TIGHT_PAIRS
var full_round_only: bool:
	get: return _is_rope and tight_round
var ordinary_zones: int:
	get: return 2 * (total_pairs - 1)
var completed := 0
var active_side: int
var second_side := false
var zones: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
# 这里只记录调整距离后实际追赶的位移，不改变原版目标或随机布局。
var chase_offset := Vector2.ZERO
var hold_factor := 1.0
var _base_hold := 0.0
var hold_seconds: float:
	get: return _base_hold * hold_factor * Assist.hold_scale(false)
var held := [false, false]
var ends := Vector2.ZERO
var dwell := 0.0
var rest_half: float
var extension: float
var _strokes := Vector2.ZERO
var pull_fraction: Vector2:
	get: return _strokes
var _final_starts: Vector2
var _single_near: float
var _single_span: float
var _single_width: float
var _single_hold: float
var _tension: float
var _rng := RandomNumberGenerator.new()

func _init(binding: Binding, effective_strength: int, layout_seed: int = randi(), effective_dexterity := 0) -> void:
	_rng.seed = layout_seed
	# A mechanical grip uses the same rails without creating wearable equipment.
	level = binding.level if binding else 1
	_is_rope = binding != null and binding.family == Binding.Family.ROPE
	total_pairs = TIGHT_PAIRS if not binding or binding.state() == Binding.State.TIGHT else 2
	var tier := level - 1
	rest_half = 0.5 * REST_LENGTH[tier]
	ends = Vector2(rest_half, rest_half)
	var wear := binding.remaining_ratio(Binding.Method.STRUGGLE) if binding else 0.72
	var excess := maxf(0.0, wear - 1.0)
	var tension := wear + excess * (1.0 + 0.5 * excess)
	_tension = tension
	set_attributes(effective_strength, effective_dexterity)
	active_side = _rng.randi_range(0, 1)
	var reference := maxf(0.0, FINAL_REFERENCE[tier] + 5.0 * (tension - 1.0))
	var stagger := 0.18 + 0.025 * tier
	# At the reference force one stroke is full and the other trails by stagger.
	var center := rest_half + EXTENSION_PER_STRENGTH * reference * (1.0 - 0.5 * stagger)
	_final_starts = Vector2(center - SIDE_SHIFT * stagger, center + SIDE_SHIFT * stagger)
	if active_side == 1:
		_final_starts = Vector2(_final_starts.y, _final_starts.x)
	_single_near = maxf(SINGLE_NEAR[tier] + 0.24 * (tension - 0.5), maxf(_final_starts.x, _final_starts.y) + 0.12)
	_single_span = maxf(1.0, 2.45 - 0.43 * tier) + 0.55 * (tension - 0.5)
	_place_targets()

func set_attributes(value: int, dex: int) -> void:
	var old_margin := DEX_MARGIN * dexterity
	dexterity = maxi(0, dex)
	strength = value
	extension = EXTENSION_PER_STRENGTH * strength
	_single_width = (2.05 + 0.10 * strength - 0.20 * (level-1)) / (0.35 + 0.65 * _tension)
	_single_width *= 0.85 if tight_round else 1.0
	_single_hold = maxf(0.000001, (1.35 + 0.11 * (level-1) - 0.025 * strength) * (0.65 + 0.35 * _tension))
	var final := is_final_pair()
	_base_hold = _single_hold * (1.25 if final else 1.0)
	for side in 2:
		if zones[side].y > 0.0:
			zones[side] = _window(zones[side].x + old_margin, final)
	_move_ends(0.0)

func _window(inner: float, final: bool) -> Vector2:
	var margin := dexterity * DEX_MARGIN
	return Vector2(inner - margin, inner + _single_width * (0.80 if final else 1.0) + margin)

func is_final_pair() -> bool:
	return completed == total_pairs - 1

func _place_targets() -> void:
	dwell = 0.0
	chase_offset = Vector2.ZERO
	if is_final_pair():
		_base_hold = 1.25 * _single_hold
		for side in 2:
			var inner := _final_starts[side]
			zones[side] = _window(inner, true)
	else:
		_base_hold = _single_hold
		var inner := _single_near + _single_span * pow(_rng.randf(), 3.0)
		zones[active_side] = _window(inner, false)
		zones[1 - active_side] = Vector2.ZERO

func press(side: int, down: bool) -> void:
	if phase == Phase.FINISHED:
		return
	held[side] = down
	if down:
		phase = Phase.ACTIVE

func _base_zone(side: int) -> Vector2:
	var zone := zones[side]
	if zone.y <= 0.0 or not Assist.display_enabled(): return zone
	var band := Assist.widen(zone, (zone.y - zone.x) * 0.5 * Assist.extra_width(false), RAIL_LENGTH)
	var scale := Assist.distance_scale("pull_zone_distance")
	if scale == 1.0 and band.x >= 0.0 and band.y <= RAIL_LENGTH: return band
	var width := minf(band.y - band.x, RAIL_LENGTH)
	var edge := RAIL_LENGTH - width
	var inner := clampf(band.x * scale, 0.0, edge)
	return Vector2(inner, minf(inner + width, RAIL_LENGTH))

func target_zone(side: int) -> Vector2:
	var band := _base_zone(side)
	if chase_offset[side] == 0.0 or band.y <= 0.0 or not Assist.display_enabled(): return band
	var offset := clampf(chase_offset[side], -band.x, RAIL_LENGTH - band.y)
	return band + Vector2(offset, offset)

func rest_distance() -> float:
	return clampf(rest_half * Assist.distance_scale("pull_rest_distance"), MIN_DISTANCE, RAIL_LENGTH)

func _positions(rest: float) -> Vector2:
	var half_length := rest + extension * (_strokes.x + _strokes.y) * 0.5
	var shift_limit := maxf(0.0, half_length - MIN_DISTANCE)
	var shift := clampf(SIDE_SHIFT * (_strokes.y - _strokes.x), -shift_limit, shift_limit)
	return Vector2(half_length - shift, half_length + shift)

func slider_positions() -> Vector2:
	if not Assist.display_enabled(): return ends
	var rest := rest_distance()
	var sliders := ends if rest == rest_half else _positions(rest)
	return sliders.clampf(MIN_DISTANCE, RAIL_LENGTH)

func on_target(side: int) -> bool:
	var zone := target_zone(side)
	var grip := slider_positions()[side]
	return zone.y > 0.0 and grip >= zone.x and grip <= zone.y

func _move_ends(step: float) -> void:
	for side in 2:
		var rate := 0.98 if held[side] else 0.73
		_strokes[side] = move_toward(_strokes[side], float(held[side]), rate * step)
	# Unequal pulls shift the whole strap. Equal pulls stretch it about the center.
	ends = _positions(rest_half)

func _aligned() -> bool:
	return on_target(0) and on_target(1) if is_final_pair() else on_target(active_side)

func _advance_targets(step: float, hit_at_start := false) -> void:
	var travel := zone_speed * step
	if travel > 0.0:
		for side in 2:
			var zone := zones[side]
			if not held[side] or _strokes[side] < 1.0 or zone.y == 0.0 or on_target(side):
				continue
			var grip := slider_positions()[side]
			if Assist.display_enabled() and (chase_offset[side] != 0.0 or Assist.distance_scale("pull_zone_distance") != 1.0 or Assist.distance_scale("pull_rest_distance") != 1.0):
				var band := target_zone(side)
				var nearest := clampf(grip, band.x, band.y)
				var original := _base_zone(side)
				var from := original.x if grip < band.x else original.y
				chase_offset[side] = move_toward(nearest, grip, travel) - from
				continue
			var width := zone.y - zone.x
			if grip < zone.x:
				var inner := move_toward(zone.x, grip, travel)
				zones[side] = Vector2(inner, inner + width)
			elif grip > zone.y:
				var outer := move_toward(zone.y, grip, travel)
				zones[side] = Vector2(outer - width, outer)
	if (not hit_at_start and not _aligned()) or (hold_seconds <= 0.0 and not held.has(true)):
		if dwell >= 0.2:
			hold_lost.emit()
		dwell = 0.0
		return
	dwell += step
	if dwell + 0.000001 < hold_seconds:
		return
	if is_final_pair():
		completed += 1
		phase = Phase.FINISHED
		zone_scored.emit()
		return
	active_side = 1 - active_side
	if second_side:
		completed += 1
	second_side = not second_side
	_place_targets()
	zone_scored.emit()

# Returns stamina spent over the portion of this tick actually played.
func advance(delta: float, stamina: float) -> float:
	if phase != Phase.ACTIVE:
		return 0.0
	var pulling: bool = held[0] or held[1]
	var allowed := delta
	if pulling:
		allowed = minf(allowed, stamina / DRAIN)
	var played := 0.0
	while played < allowed and phase == Phase.ACTIVE:
		var step := minf(1.0 / 60.0, allowed - played)
		# 新目标或刚扩大的判定区可能已覆盖当前位置，先检查本帧起点。
		var hit_at_start := hold_seconds <= 0.0 and _aligned()
		_move_ends(step)
		_advance_targets(step, hit_at_start)
		played += step
	var spent := minf(stamina, played * DRAIN) if pulling else 0.0
	if stamina - spent <= 0.00001:
		phase = Phase.FINISHED
	return spent

func quality_after(steps: int) -> float:
	if steps == ordinary_zones + 1:
		return 1.0
	return 0.5 * steps / ordinary_zones

func scored_steps() -> int:
	if completed == total_pairs:
		return ordinary_zones + 1
	return 2 * completed + int(second_side)

func quality() -> float:
	return quality_after(scored_steps())

static func strength_factor(force: int) -> float:
	return 1.0 + DAMAGE_PER_STRENGTH * force

func zone_damage(neighbor_divisor: int = 1) -> float:
	return _zone_amount(neighbor_divisor, completed == total_pairs)

func _zone_amount(neighbor_divisor: int, final: bool, lines := PackedStringArray(), factors := {}) -> float:
	@warning_ignore("integer_division")
	var bonus := strength / (4 * level * maxi(1, neighbor_divisor))
	var per_zone := 1 + bonus if tight_round else 3 + 2 * bonus
	var damage := per_zone * strength_factor(strength) * Assist.damage(false)
	if not lines.is_empty():
		# 邻接除数只影响力量取整后的加值，不再对总伤害做一次除法。
		factors.base = "%d（含邻接除数 %d）" % [per_zone, maxi(1, neighbor_divisor)]
		factors.attribute = "力量 %d（×%s）" % [strength, Assist.amount_text(strength_factor(strength))]
		lines.append("有效力量 %d ÷ (4 × 等级 %d × 邻接除数 %d)" % [strength, level, maxi(1, neighbor_divisor)])
		lines.append("向下取整得 %d" % bonus)
		lines.append("单区基础伤害 %s = %d" % ["1 + %d" % bonus if tight_round else "3 + 2 × %d" % bonus, per_zone])
		lines.append("力量加成 ×%s（每点 +5%%）" % Assist.amount_text(strength_factor(strength)))
		lines.append("MOD ×%s，单区 %s" % [Assist.amount_text(Assist.damage(false)), Assist.amount_text(damage)])
		if full_round_only:
			lines.append("整轮完成 ×%d" % (ordinary_zones * 2) if final else "绳索需完成整轮，本次不扣耐久")
		elif final:
			lines.append("最后一组 ×%d" % ordinary_zones)
	if full_round_only:
		# The final pair pays both halves. Exhaustion also finishes the round without completing it.
		return damage * ordinary_zones * 2 if final else 0.0
	return damage * (ordinary_zones if final else 1)

func damage_steps(neighbor_divisor := 1, preview := true) -> Dictionary:
	# 判定成功时先更新完成组数，再发信号。预览只看下一次命中，不修改当前进度。
	var final := is_final_pair() if preview else completed == total_pairs
	var lines := PackedStringArray(["紧绷判定" if tight_round else "普通判定"])
	var factors := {"talent":"不适用", "rule":"不适用", "restraint":"不适用"}
	var amount := _zone_amount(neighbor_divisor, final, lines, factors)
	lines.append("本次判定小计 %s" % Assist.amount_text(amount))
	return {"lines": lines, "amount": amount, "factors": factors}
