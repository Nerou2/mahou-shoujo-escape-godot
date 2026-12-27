extends RefCounted

const Terms := preload("res://factory/terms.gd")
const Rates := preload("res://modpanel/actor_rates.gd")
const Effects := preload("res://modpanel/actor_effects.gd")
var panel_locked := false

signal changed
signal value_changed(amount: float)
signal climax(scale: float)
signal voice_resolved
enum Voice { IDLE, WAITING, QUIET, MISSED, OVERWHELMED }
const VOICE_LIMIT := 1.30
var climax_count := 0
const RESTED_WIDTH := 0.50
const STRAINED_WIDTH := 0.22
const VOICE_TIMEOUT := 1.75
const VOICE_MARGIN := VOICE_TIMEOUT * 0.20
var voice := Voice.IDLE
var voice_masked := false
var voice_window := Vector2.ZERO
var voice_stop := 0.0
var voice_elapsed: float:
	get: return lock_duration - lock_left
enum ExpressionStage { COOL, COMPOSED, SOFT, BREATHLESS, CLIMAX }
const MAXIMUM := 100.0
const DECAY_DELAY := 5.0
const BASE_DECAY_PER_SECOND := 2.0
const SLOWDOWN_PER_RESTRAINT := 0.20
var decay_paused := false
var _decay_wait := 0.0
var maximum := MAXIMUM
var value := 0.0:
	set(next):
		if Effects.on(&"never"): next = minf(maximum, next)
		var difference := next - value
		value = next
		if difference > 0.0:
			_decay_wait = DECAY_DELAY
		if difference != 0.0:
			value_changed.emit(difference)
const MARK_SECONDS := 600.0
const MARK_MULTIPLIER := 1.5
const AFTERGLOW_GAIN := 0.5
const TOLERANCE_REDUCTION := [0.0, 0.30, 0.50, 0.70]
const TOLERANCE_SECONDS := [0.0, 10.0, 12.0, 15.0]
var mark_left := 0.0
var permanent_mark: bool:
	get: return Terms.rank("permanent_mark") > 0
var marked: bool:
	get: return mark_left > 0.0 or permanent_mark
var gain_factor := 1.0
# 读档会直接写回这些计时器。在赋值时检查开关，避免加载后短暂恢复已取消的限制。
var lock_left := 0.0:
	set(next): lock_left = 0.0 if Effects.on(&"never") else next
var lock_duration := 0.0:
	set(next): lock_duration = 0.0 if Effects.on(&"never") else next
var after_left := 0.0:
	set(next): after_left = 0.0 if _skip_after() else next
var _next_after := 0.0:
	set(next): _next_after = 0.0 if _skip_after() else next
# Retain the chain between bursts until afterglow ends. Voice checks reset independently.
var _tolerance_rank := 0
var tolerance_left := 0.0
var tolerance_level: int:
	get: return _tolerance_rank if tolerance_left > 0.0 else 0
var rng := RandomNumberGenerator.new()

func _skip_after() -> bool:
	return Effects.on(&"never") or Effects.on(&"after")

func action_locked() -> bool:
	return lock_left > 0.0 and not Effects.on(&"move")

func show_cutin() -> bool:
	return lock_left > 0.0 and not Effects.on(&"hide")

func apply_effect_options() -> void:
	if Effects.on(&"never"):
		lock_left = 0.0
		lock_duration = 0.0
		value = minf(maximum, value)
	if _skip_after():
		after_left = 0.0
		_next_after = 0.0
	changed.emit()

func expression_stage() -> ExpressionStage:
	if lock_left > 0.0: return ExpressionStage.CLIMAX
	if value >= 90.0: return ExpressionStage.BREATHLESS
	if value >= 70.0: return ExpressionStage.SOFT
	if value >= 40.0: return ExpressionStage.COMPOSED
	return ExpressionStage.COOL

func voice_tier() -> int:
	return mini(expression_stage(), ExpressionStage.BREATHLESS)

func penalty() -> int:
	var fraction := value / maximum
	return 1 + floori((fraction - 0.5) * 10.0 + 0.0000001) if fraction > 0.5 else 0

func qte_interrupt_cooldown() -> float:
	return lerpf(3.0, 1.0, clampf(2.0 * value / maximum - 1.0, 0.0, 1.0))

func release_chance(spent: float) -> float:
	var exposure := maxf(0.0, 2.0 * value / maximum - 1.0)
	return 1.0 - exp(-0.35 * exposure * spent)

const CALM_SECONDS := 10.0
var calm_left := 0.0
var calm_rate := 0.0

func calm() -> void:
	calm_left = CALM_SECONDS
	calm_rate = value * 0.8 / calm_left

func apply_mark(seconds := MARK_SECONDS) -> void:
	if permanent_mark: return
	mark_left = maxf(mark_left, seconds)
	changed.emit()

func tolerance_snapshot() -> Dictionary:
	return {"rank":_tolerance_rank, "left":tolerance_left} if _tolerance_rank else {}

static func valid_tolerance(effects: Dictionary) -> bool:
	if not effects.has("tolerance"): return true
	var saved: Variant = effects.tolerance
	if not saved is Dictionary or not saved.get("rank") is int or not saved.get("left") is float: return false
	if saved.rank < 1 or saved.rank >= TOLERANCE_SECONDS.size(): return false
	if not is_finite(saved.left) or saved.left < 0.0 or saved.left > TOLERANCE_SECONDS[saved.rank]: return false
	if not effects.get("after_left") is float or not is_finite(effects.after_left) or effects.after_left <= 0.0 or saved.left > effects.after_left: return false
	if not effects.get("lock_left") is float or not is_finite(effects.lock_left) or effects.lock_left < 0.0: return false
	return saved.left == 0.0 or effects.lock_left == 0.0

func restore_tolerance(saved: Dictionary) -> void:
	_tolerance_rank = saved.get("rank", 0)
	tolerance_left = saved.get("left", 0.0)

func gain(amount: float) -> void:
	if panel_locked or Rates.gain == 0.0: return
	amount *= Rates.gain
	# Several pieces can pulse on one payment. A reset ends that accumulation.
	if lock_left > 0.0 or calm_left > 0.0 or amount <= 0.0:
		return
	var multiplier := gain_factor * (MARK_MULTIPLIER if marked else 1.0)
	if after_left > 0.0:
		multiplier *= AFTERGLOW_GAIN * (1.0 - TOLERANCE_REDUCTION[tolerance_level])
	value += amount * (1.0+0.05*Terms.count("buildup")) * multiplier
	if value >= maximum and not Effects.on(&"never"):
		tolerance_left = 0.0
		var scale := value / maximum
		value = maximum*Terms.factor("retain")
		Terms.use("buildup")
		lock_duration = 5.0 * scale
		lock_left = lock_duration
		_next_after = 30.0 * scale
		voice = Voice.WAITING
		voice_masked = false
		climax.emit(scale)
		# Resolve only after the landing has decided whether impact noise takes precedence.
		if voice_window == Vector2.ZERO:
			climax_count = 0
			_resolve_voice(Voice.OVERWHELMED)
		else:
			climax_count += 1
	changed.emit()

# Snapshot the window before stamina is spent. Recovery must not move the target.
func prepare_voice(stamina_ratio: float, scale: float, gag: float) -> void:
	var fatigue := 1.0 - clampf(stamina_ratio / 0.75, 0.0, 1.0)
	var recent := minf(after_left / 30.0, 1.0)
	var excess := clampf((scale - 1.0) / 0.2, 0.0, 1.0)
	var prior := mini(climax_count, 10) * 0.03
	var pressure := 0.5 * fatigue + 0.3 * recent + 0.3 * excess + gag + prior
	if pressure >= VOICE_LIMIT - 0.000001:
		voice_window = Vector2.ZERO
		return
	var width := lerpf(RESTED_WIDTH, STRAINED_WIDTH, pressure)
	var start := rng.randf_range(VOICE_MARGIN, VOICE_TIMEOUT - VOICE_MARGIN - width)
	voice_window = Vector2(start, start + width)

func in_voice_window() -> bool:
	return voice == Voice.WAITING and voice_elapsed >= voice_window.x - 0.000001 and voice_elapsed <= voice_window.y + 0.000001

func try_quiet() -> void:
	if voice != Voice.WAITING or lock_left <= 0.0: return
	_resolve_voice(Voice.QUIET if in_voice_window() else Voice.MISSED)
	changed.emit()

func _resolve_voice(result: Voice) -> void:
	voice_stop = minf(voice_elapsed, VOICE_TIMEOUT)
	voice = result
	voice_resolved.emit()

func advance(delta: float, restraint_count := 0, decay_factor := 1.0) -> void:
	var was_marked := mark_left > 0.0
	mark_left = maxf(0.0,mark_left-delta)
	var before := value
	var calming := minf(calm_left, delta)
	calm_left -= calming
	var decay := 0.0 if panel_locked else Rates.decay
	value = maxf(0.0, value - calming * calm_rate * decay)
	var decay_time := delta - calming
	if not decay_paused:
		var waiting := minf(_decay_wait, decay_time)
		_decay_wait -= waiting
		if value > 0.0 and decay_time > waiting:
			var rate := BASE_DECAY_PER_SECOND / (1.0 + SLOWDOWN_PER_RESTRAINT * restraint_count)
			value = maxf(0.0, value - rate * decay_factor * (decay_time - waiting) * decay)
	var was_locked := lock_left > 0.0
	var was_after := after_left > 0.0
	var was_tolerant := tolerance_left > 0.0
	var locked_time := minf(delta, lock_left)
	lock_left = maxf(0.0, lock_left - locked_time)
	if was_locked and voice == Voice.WAITING and voice_elapsed >= VOICE_TIMEOUT:
		_resolve_voice(Voice.MISSED)
	if was_locked and lock_left < 0.000001:
		voice = Voice.IDLE
		lock_left = 0.0
		_tolerance_rank = mini(_tolerance_rank + 1, TOLERANCE_REDUCTION.size() - 1) if was_after else 0
		tolerance_left = TOLERANCE_SECONDS[_tolerance_rank]
		after_left = _next_after
	var active_time := delta - locked_time
	after_left -= active_time
	tolerance_left -= active_time
	if tolerance_left < 0.000001: tolerance_left = 0.0
	if after_left < 0.000001:
		after_left = 0.0
		tolerance_left = 0.0
		_tolerance_rank = 0
	if value != before or was_locked or was_after != (after_left > 0.0) or (was_tolerant and tolerance_left == 0.0) or (was_marked and mark_left == 0.0):
		changed.emit()
