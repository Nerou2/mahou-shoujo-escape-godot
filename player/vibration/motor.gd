extends RefCounted

const Library := preload("res://player/vibration/patterns.gd")
enum Mode { LOW, MEDIUM, HIGH, RANDOM }
const NAMES := ["低", "中", "高", "随机"]
const PERIOD := 90000.0
const WINDOW := [48000, 60000, 72000]
const LENGTH := 6000.0
const MELODY_PERCENT := 5
# Each tier starts with the regular clips. New melodies append to that tier.
const REGULAR_COUNT := 10
const POWER_SCALE := 0.75
const CAPACITY_PER_LEVEL := 120.0 * POWER_SCALE
const DRAIN := [0.25 * POWER_SCALE, POWER_SCALE, 1.5 * POWER_SCALE, 2.0 * POWER_SCALE]
const RING_BASE := 0.4
const WAND_BASE := 0.60
var wand := false
const EGG_BASE := 0.15
const START_CD := 30.0
const HIGH_CD := 4.0
const SAVED := [&"mode", &"tier", &"elapsed", &"offset", &"clip", &"tick", &"charge", &"band", &"startup"]
var rng := RandomNumberGenerator.new()
var special_only := false
var mode := Mode.LOW
var tier := 0
var elapsed := 0.0
var offset := 0.0
var clip := -1
var tick := 0
var charge := 0.0
var capacity := 0.0
var band := 0
var startup := true
var switched_off := false
var spare_used := false
var overdrive := false
var combat_tier := -1
var continuous: bool:
	get: return overdrive or combat_tier >= 0
var drive_tier: int:
	get: return Mode.HIGH if overdrive else maxi(combat_tier, tier)
var can_raise: bool:
	get: return not switched_off and charge > 0.0 and not overdrive and drive_tier < Mode.HIGH
var start_interrupt_cd := 0.0
var pulse_interrupt_cd := 0.0
var running: bool:
	get: return overdrive or (not switched_off and charge > 0 and (combat_tier >= 0 or (elapsed >= offset and elapsed < offset + WINDOW[tier])))
var light: float:
	get: return [0.0, 0.28, 0.62, 1.0][band]
var clip_time: float:
	get: return fposmod(elapsed - offset, LENGTH)

func _init(level: int, is_wand := false) -> void:
	wand = is_wand
	capacity = CAPACITY_PER_LEVEL * level * (2 if wand else 1)
	charge = capacity

static func starting_mode(alert: int, source: RandomNumberGenerator) -> Mode:
	match alert:
		0: return Mode.LOW
		1: return Mode.LOW if source.randi_range(0,1) == 0 else Mode.RANDOM
		2: return Mode.MEDIUM if source.randi_range(0,1) == 0 else Mode.RANDOM
		_: return Mode.HIGH

func configure(alert: int) -> void:
	switch_mode(starting_mode(alert, rng))

func set_overdrive(active: bool) -> void:
	if overdrive == active: return
	overdrive = active
	_restart()

func raise_in_combat() -> void:
	combat_tier = drive_tier + 1
	_restart()

func end_combat() -> void:
	if combat_tier < 0: return
	combat_tier = -1
	if not overdrive: _restart()

func _restart() -> void:
	if continuous:
		offset = 0.0
		_reset_clip()
	else:
		_cycle()

func switch_on() -> void:
	if not switched_off: return
	switched_off = false
	# Resume immediately without rerolling the current random phase.
	offset = 0.0
	_reset_clip()

func respond_to_remote(shutdown: bool) -> void:
	if overdrive or charge <= 0: return
	if switched_off:
		if shutdown: return
		switch_on()
	elif shutdown:
		combat_tier = -1
		switched_off = true
		clip = -1
		band = 0
		tick = 0
		startup = false
	elif combat_tier >= 0:
		if can_raise: raise_in_combat()
	elif tier < Mode.HIGH:
		switch_mode(tier + 1)
	else:
		# A random high phase becomes fixed without restarting its timer.
		mode = Mode.HIGH

func switch_mode(next: int) -> void:
	if continuous or switched_off or next < 0 or next > Mode.RANDOM: return
	mode = next
	_cycle()

func _cycle() -> void:
	tier = rng.randi_range(0,2) if mode == Mode.RANDOM else mode
	offset = rng.randi_range(0, int(PERIOD) - WINDOW[tier])
	_reset_clip()

func _reset_clip() -> void:
	elapsed = 0.0
	clip = -1
	band = 0
	tick = 0
	startup = true

static func clips_per_tier() -> int:
	return Library.CLIPS.size() / WINDOW.size()

func snapshot() -> Dictionary:
	var row := {"combat_tier":combat_tier, "overdrive":overdrive, "switched_off":switched_off, "capacity":capacity, "rng":rng.state, "interrupts":[start_interrupt_cd,pulse_interrupt_cd]}
	if spare_used: row.spare_used = true
	row["clips_per_tier"] = clips_per_tier()
	for key in SAVED: row[key] = get(key)
	return row

func restore(row: Dictionary) -> void:
	switched_off = row.get("switched_off", false)
	spare_used = row.get("spare_used", false)
	combat_tier = row.get("combat_tier", -1)
	overdrive = row.get("overdrive", false)
	for key in SAVED: set(key,row[key])
	# Preserve the playing file's own tier, even if the drive setting differs.
	var old_count: int = row.get("clips_per_tier", 14)
	var count := clips_per_tier()
	if clip >= 0 and old_count != count:
		if old_count <= 0 or clip >= WINDOW.size() * old_count or clip % old_count >= count:
			clip = -1
		else:
			clip = (clip / old_count) * count + clip % old_count
	# Old snapshots store charge in the original 120 units per level.
	var old_capacity: float = row.get("capacity", capacity / POWER_SCALE)
	if old_capacity != capacity and old_capacity > 0.0:
		charge = clampf(charge / old_capacity, 0.0, 1.0) * capacity
	rng.state = row.rng
	var cooldowns: Array = row.get("interrupts",[0.0,0.0])
	start_interrupt_cd = cooldowns[0]
	pulse_interrupt_cd = cooldowns[1]

static func interruption_chance(value: float) -> float:
	return 0.0 if value < 50.0 else lerpf(0.05,0.35,clampf((value - 50.0)/50.0,0.0,1.0))

# A short burst finishes at silence even if the next pulse is much later.
func pulse_phase() -> float:
	if not running or band == 0 or clip < 0 or tick <= 0: return -1.0
	var pattern: Array = Library.CLIPS[clip]
	var times: Array = pattern[2]
	var start := float(times[tick - 1])
	var end := float(times[tick]) if tick < times.size() else LENGTH
	for span in pattern[1]:
		if span[1] > start:
			end = minf(end, span[1])
			break
	return clampf((clip_time - start) / (end - start), 0.0, 1.0)

func _pick_clip() -> int:
	var count := clips_per_tier()
	var first := drive_tier * count
	if special_only or rng.randi_range(1, 100) <= MELODY_PERCENT:
		return first + rng.randi_range(REGULAR_COUNT, count - 1)
	return first + rng.randi_range(0, REGULAR_COUNT - 1)

# A sound, its LED and its pulses share the same game clock, including across saves.
func advance(seconds: float, pulse: Callable, start: Callable, spare_ratio := 0.0) -> float:
	if switched_off and not overdrive: return 0.0
	var refilled := 0.0
	start_interrupt_cd = maxf(0.0,start_interrupt_cd - seconds)
	pulse_interrupt_cd = maxf(0.0,pulse_interrupt_cd - seconds)
	var left := seconds * 1000.0
	while left > 0.000001 and charge > 0:
		if not running:
			var stop := offset if elapsed < offset else PERIOD
			var wait := minf(left, stop - elapsed)
			elapsed += wait
			left -= wait
			if elapsed >= PERIOD - 0.000001: _cycle()
			continue
		if startup:
			startup = false
			start.call()
		if clip < 0:
			clip = _pick_clip()
			tick = 0
		var data: Array = Library.CLIPS[clip]
		var t := clip_time
		var boundary := LENGTH
		band = 0
		for span in data[1]:
			if t < span[0]:
				boundary = span[0]
				break
			if t < span[1]:
				band = span[2]
				boundary = span[1]
				break
		var times: Array = data[2]
		if tick < times.size() and t >= times[tick]:
			tick += 1
			pulse.call(band)
		if tick < times.size(): boundary = minf(boundary,times[tick])
		var rate: float = 0.0 if overdrive else DRAIN[band] / 1000.0
		var step := minf(left,boundary - t)
		if rate > 0: step = minf(step,charge / rate)
		charge = maxf(0.0,charge - step * rate)
		elapsed += step
		left -= step
		# Switch to the reserve without restarting a clip or replaying prior pulses.
		if charge < 0.000001 and not switched_off and not spare_used and spare_ratio > 0.0:
			spare_used = true
			refilled = capacity * spare_ratio
			charge = refilled
		if charge < 0.000001:
			charge = 0
			band = 0
			clip = -1
		elif t + step >= LENGTH - 0.000001:
			elapsed = roundf(elapsed)
			clip = -1
			band = 0
			if elapsed == PERIOD:
				if continuous: elapsed = 0.0
				else: _cycle()
	return refilled

func readout() -> String:
	if overdrive: return tr("高档　无限火力")
	if combat_tier >= 0 and charge > 0:
		return tr("%s档　持续运行") % tr(NAMES[combat_tier])
	if switched_off: return tr("已关闭")
	var label: String = tr("%s档") % tr(NAMES[mode]) if mode != Mode.RANDOM else tr(NAMES[mode])
	if mode == Mode.RANDOM: label += "·" + NAMES[tier]
	var state := "电量耗尽"
	if charge > 0:
		if running: state = tr("运行 %d秒") % ceili((offset + WINDOW[tier] - elapsed)/1000.0)
		elif elapsed < offset: state = tr("等待 %d秒") % ceili((offset - elapsed)/1000.0)
		else: state = "待机"
	return tr("%s　%s") % [label,tr(state)]
