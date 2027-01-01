extends AudioStreamPlayer

signal event_spoken(family: StringName, take: int, seconds: float)
signal chant_stopped
signal balance_spoken(family: StringName, tone: int, seconds: float)

const Actor := preload("res://player/player.gd")
const TrialVoice := preload("res://factory/qte_voice.gd")
const ROOT := "res://factory/audio/albion/"
const NORMAL_DB := -5.0
const RESTRAINED_ROOT := "res://factory/audio/albion_restrained/"
const DELIVERY_ROOT := "res://factory/audio/albion_delivery/"
enum Priority { RECOVERY, AMBIENT, EFFORT, FIELD, WAVE, EQUIP, TRIAL, RESULT, MOMENT, CHANT, CAST, INTERRUPTION, IMPACT, MOUTH, CONDITION, FALL, CLIMAX, EXIT }
# Recording indices are zero-based. Each muffled cue rotates independently of the portrait.
const MuffledSpellTakes := {
	&"chant_muffled": [2],
	&"sense_muffled": [2],
	&"cast_unlock_muffled": [2, 3],
	&"remote_muffled": [2, 3],
	&"bolt_muffled": [3],
	&"muscle_muffled": [3],
	&"decoy_muffled": [3],
	&"invisible_muffled": [2, 3],
	&"calm_muffled": [2, 3],
	&"burst_muffled": [3],
	&"blade_muffled": [3],
	&"dazzle_muffled": [0, 1],
	&"blink_muffled": [0, 1],
}
# Time of the last syllable, excluding the silent tail of each native recording.
const ChantEnds := {
	&"chant": [0.76, 1.12, 1.09, 1.99],
	&"chant_muffled": [1.59, 1.18, 1.75],
}
const PhysicalLines := {
	Actor.PhysicalCue.EXHAUSTED: "exhausted", Actor.PhysicalCue.UNSTEADY: "unsteady",
	Actor.PhysicalCue.STEADIED: "steadied", Actor.PhysicalCue.FELL: "fell",
}

const FAILURE_COOLDOWN_MS := 15000
const HOP_COOLDOWN_MS := 2000
var next_failure_ms := 0
var next_hop_ms := 0
var pickup_lines := {}
var actor: Actor
var was_muffled := false
var paused_gag: Actor.Body.Binding
var paused_transformed := false
var bolt_delay := Timer.new()
var chant_end := Timer.new()
var delayed_spell: StringName
var chant_seconds := 0.0
var pending_physical := -1
var previous_stamina := 0.0
var recovery_started_ms := -1
var last_recovery_ms := -1
var next_breath_ms := 0
var breaths := preload("res://factory/climax_breaths.gd").new()
var _breath_until := -1.0
var _breath_level := NORMAL_DB
var active_priority := -1
var last_voice_tier := 0
var next_play_ms := 0
var muted_by_menu := false
var pending_line := Callable()
var pending_muffled := false
var pending_bound := false
var pending_expression := -1
var restrained_paths := {}
var variants := {}
var reactions := {}
var remaining := {}
var last_pick := {}
var next_spell_take: Dictionary[StringName, int] = {}
var rng := RandomNumberGenerator.new()

func bind(player: Actor, menu: Control) -> void:
	actor = player
	previous_stamina = actor.stamina
	actor.stamina_changed.connect(_track_recovery)
	actor.voluntary_action.connect(_interrupt_breath)
	last_voice_tier = actor.voice_tier()
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = preload("res://factory/audio_mix.gd").route(&"Voice")
	volume_db = NORMAL_DB
	# The same recordings can serve as either an indexed line or a wordless reaction.
	for family in ["gag_effort", "gag_murmur", "gag_tense", "impact", "impact_muffled"]:
		var keys := PackedStringArray()
		for file in ResourceLoader.list_directory(ROOT + "reaction/" + family):
			if file.ends_with(".wav"):
				keys.append("reaction/%s/%s" % [family, file.get_basename()])
		reactions[family] = keys
	var gagged: PackedStringArray = reactions["gag_effort"].duplicate()
	gagged.append_array(reactions["gag_murmur"])
	gagged.append_array(reactions["gag_tense"])
	reactions["gag_effort"] = gagged
	reactions["effort"] = PackedStringArray(["qte/tight/02_3", "qte/miss/02_3", "qte/tight/02_2"])
	reactions["edge"] = PackedStringArray(["qte/high/01", "qte/high/02", "qte/high/03"])
	finished.connect(_finish_line)
	player.physical_reaction.connect(_queue_physical)
	player.balance.threshold_reached.connect(_queue_physical.bind(Actor.PhysicalCue.UNSTEADY))
	player.pleasure.value_changed.connect(_pleasure_changed)
	player.pleasure.changed.connect(_follow_climax)
	player.body.equipment_changed.connect(_equipment_changed)
	was_muffled = actor.body.trait_of("mouth_bound") > 0
	player.body.binding_equipped.connect(_binding_equipped)
	player.spell_cast.connect(_spell_cast)
	player.noise_made.connect(func(cue, _at):
		if cue == Actor.NoiseCue.ALARM:
			get_tree().create_timer(0.24, false).timeout.connect(_alarm_reaction))
	bolt_delay.one_shot = true
	bolt_delay.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(bolt_delay)
	bolt_delay.timeout.connect(func():
		if actor.casting == Actor.BOLT:
			_begin_chant())
	# A successful spell can finish just as the equipment sheet pauses the map.
	# Keep this timer on the voice clock, including the menu pause below.
	chant_end.one_shot = true
	add_child(chant_end)
	chant_end.timeout.connect(func(): _event_line(delayed_spell, Priority.CAST))
	menu.visibility_changed.connect(func():
		muted_by_menu = menu.visible
		stream_paused = muted_by_menu
		chant_end.paused = muted_by_menu
		if muted_by_menu:
			clear_pending()
			paused_gag = actor.body.effective_gag()
			paused_transformed = actor.body.miracle_rank > 0
		else:
			_resume_equipment.call_deferred())

func _resume_equipment() -> void:
	if muted_by_menu or not is_inside_tree():
		return
	# Transformation has its own lines when it starts and ends.
	if paused_transformed == (actor.body.miracle_rank > 0) and paused_gag != actor.body.effective_gag():
		_mouth_changed()
	paused_gag = null

func _binding_equipped(item: Actor.Body.Binding) -> void:
	if item == actor.body.effective_gag():
		_mouth_changed()
	else:
		impact(Priority.EQUIP)

func bindings_returned() -> void:
	if actor.body.trait_of("mouth_bound") > 0:
		_event_line(&"gag_on", Priority.CONDITION)
	else:
		_react("impact", Priority.CONDITION)

func _mouth_changed() -> void:
	_event_line(&"gag_on" if actor.body.trait_of("mouth_bound") > 0 else &"gag_off", Priority.MOUTH)

func _spell_cast(spell: Actor.Spell, result: int, _method: int) -> void:
	if result == Actor.Spell.Result.STARTED:
		chant_end.stop()
		if spell == Actor.BOLT:
			# Taps finish before this timer. A held charge gets one chant.
			bolt_delay.start(0.35)
		elif actor.cast_windup_seconds(spell) > 0.0:
			_begin_chant()
		return
	if result not in [Actor.Spell.Result.SUCCESS, Actor.Spell.Result.INTERRUPTED, Actor.Spell.Result.FAILED, Actor.Spell.Result.NO_TARGET]:
		return
	if actor.casting != null:
		return
	bolt_delay.stop()
	if result != Actor.Spell.Result.SUCCESS:
		if playing and active_priority == Priority.CHANT:
			chant_end.stop()
			stop()
		chant_stopped.emit()
		if result == Actor.Spell.Result.FAILED and Time.get_ticks_msec() >= next_failure_ms:
			if moment(&"spell_failed"):
				next_failure_ms = Time.get_ticks_msec() + FAILURE_COOLDOWN_MS
		return
	# Spells without a recorded name still use the common chant and failure cues.
	if spell.voice.is_empty(): return
	var family: StringName = spell.voice
	var muffled: bool = actor.body.trait_of("mouth_bound") > 0
	if muffled:
		family = StringName("%s_muffled" % family)
	if playing and active_priority == Priority.MOUTH:
		_queue_line(_event_line.bind(family, Priority.CAST), not muffled)
		return
	if playing and active_priority == Priority.CHANT:
		var remaining_chant := chant_seconds - get_playback_position()
		if remaining_chant > 0.0:
			delayed_spell = family
			chant_end.start(remaining_chant)
			return
	_event_line(family, Priority.CAST)

func _alarm_reaction() -> void:
	if active_priority != Priority.EXIT:
		moment(&"alarm_trap")

func moment(cue: StringName) -> bool:
	var priority := Priority.MOMENT
	match cue:
		&"escaped":
			priority = Priority.EXIT
			chant_end.stop()
			bolt_delay.stop()
			pending_physical = -1
		&"hadouken", &"hadouken_power": priority = Priority.WAVE
		&"alarm_trap": priority = Priority.INTERRUPTION
	if muted_by_menu or (actor.pleasure.lock_left > 0.0 and priority != Priority.EXIT):
		return false
	var muffled: bool = actor.body.trait_of("mouth_bound") > 0
	var group := String(cue)
	var keys: PackedStringArray
	if muffled:
		group = "gag_tense" if cue == &"alarm_trap" or actor.voice_tier() >= 2 else "gag_murmur"
		keys = reactions[group]
	else:
		var delivery := 2 if actor.voice_tier() >= 2 else 1
		keys = PackedStringArray(["field/%s/%d-01" % [cue, delivery]])
	if not _speak(group, keys, priority, 0):
		return false
	event_spoken.emit(cue, int(muffled), stream.get_length())
	return true

func first_pickup(cue: StringName) -> bool:
	if pickup_lines.has(cue): return false
	if not moment(cue):
		if not playing or active_priority not in [Priority.MOMENT, Priority.CAST] or pending_line.is_valid():
			return false
		_queue_line(moment.bind(cue), false)
	pickup_lines[cue] = true
	return true

func miracle(cue: String) -> bool:
	var priority := Priority.MOMENT if cue == "sight" else Priority.CONDITION
	var key := "miracle/" + cue
	if not ResourceLoader.exists(ROOT + key + ".wav"): return false
	if actor.body.trait_of("mouth_bound") > 0:
		var group := "gag_tense" if cue in ["caught", "break", "finale"] or actor.voice_tier() >= 2 else "gag_murmur"
		return _speak(group, reactions[group], priority, 0)
	return _speak(key, PackedStringArray([key]), priority, 0, 0)

func _begin_chant() -> void:
	_event_line(&"chant_muffled" if actor.body.trait_of("mouth_bound") > 0 else &"chant", Priority.CHANT)

func _event_line(family: StringName, priority: Priority) -> void:
	if muted_by_menu or actor.pleasure.lock_left > 0.0:
		return
	var takes: Array = MuffledSpellTakes.get(family, [])
	var cursor: int = next_spell_take.get(family, -1)
	if cursor < 0 and not takes.is_empty():
		cursor = rng.randi_range(0, takes.size() - 1) if takes.size() > 1 else 0
	var take: int = actor.voice_tier() if takes.is_empty() else takes[cursor]
	if not _line("reaction/%s/01" % family, priority, take):
		return
	# A rejected lower-priority request must not consume a recording.
	if takes.size() > 1:
		next_spell_take[family] = (cursor + 1) % takes.size()
	if priority == Priority.CHANT:
		chant_seconds = ChantEnds[family][take]
	event_spoken.emit(family, take, stream.get_length())

func field_action(cue: StringName, tone: int, index: int, muffled: bool) -> void:
	if muffled and cue in [&"hop", &"hop_bound", &"hop_ankle"]:
		cue = &"hop_muffled"
	if muffled and cue in [&"hop_muffled", &"punch_muffled", &"kick_muffled"]:
		_line("field/%s/%d-%02d" % [cue, tone + 1, index + 1], Priority.FIELD)
		return
	var climax := cue in [&"climax", &"climax_muffled"]
	if muffled and not climax and cue != &"strained_muffled":
		_react("gag_murmur" if tone < 2 else "gag_tense", Priority.FIELD)
		return
	var key := "field/%s/%d-%02d" % [cue, tone + 1, index + 1]
	if not climax:
		_line(key, Priority.FIELD)
	elif actor.pleasure.lock_left > 0.0 and _line(key, Priority.CLIMAX):
		# Keep the authored result in sync with its caption. Skip its silent tail.
		_breath_until = actor.pleasure.voice_elapsed + stream.get_length() - .68
		_breath_level = volume_db

func _stop_climax() -> void:
	if _breath_until < 0.0: return
	_breath_until = -1.0
	if active_priority == Priority.CLIMAX:
		stop()
		volume_db = NORMAL_DB
		active_priority = -1
	process_mode = Node.PROCESS_MODE_ALWAYS

func _follow_climax() -> void:
	var meter := actor.pleasure
	if meter.lock_left <= 0.0:
		_stop_climax()
		return
	if muted_by_menu or (playing and active_priority == Priority.EXIT): return
	# Advance on the same clock as the cutin, including extended and restored locks.
	# Only the actual result may emit a caption, a world noise or a burst.
	if meter.voice_elapsed >= _breath_until or not playing:
		var available := meter.lock_left
		if meter.voice == Actor.Pleasure.Voice.WAITING:
			available = minf(available, meter.VOICE_TIMEOUT - meter.voice_elapsed)
		if available < .33:
			_stop_climax()
			return
		var clip := breaths.pick(actor.body.trait_of("mouth_bound") > 0, available)
		var key: String = clip[0]
		if not _speak(key, PackedStringArray([key]), Priority.CLIMAX, 0, Actor.Pleasure.ExpressionStage.BREATHLESS, clip[1]): return
		_breath_until = meter.voice_elapsed + clip[2] - clip[1] + breaths.rng.randf_range(.01,.09)
		_breath_level = volume_db + clip[3]
		if meter.voice == Actor.Pleasure.Voice.WAITING: _breath_level -= 4.0
	if active_priority == Priority.CLIMAX:
		volume_db = _breath_level + linear_to_db(maxf(.001, smoothstep(.0,.20,meter.lock_left)))

func trial_action(group: StringName, index: int, beat: TrialVoice.Beat) -> void:
	var priority := Priority.TRIAL
	if beat == TrialVoice.Beat.INTERRUPTED:
		priority = Priority.INTERRUPTION
	elif beat in [TrialVoice.Beat.FREED, TrialVoice.Beat.REST]:
		priority = Priority.RESULT
	if actor.body.trait_of("mouth_bound") > 0:
		if beat in [TrialVoice.Beat.BEGIN, TrialVoice.Beat.PROGRESS, TrialVoice.Beat.MISS]:
			effort()
		else:
			_react("gag_tense" if beat == TrialVoice.Beat.INTERRUPTED else "gag_murmur", priority)
		return
	_line("qte/%s/%02d" % [group, index + 1], priority)

func effort() -> void:
	_react("gag_effort" if actor.body.trait_of("mouth_bound") > 0 else "effort", Priority.EFFORT, 1800)

func impact(priority := Priority.IMPACT) -> void:
	_react("impact_muffled" if actor.body.trait_of("mouth_bound") > 0 else "impact", priority, 1800)

func _interrupt_breath() -> void:
	recovery_started_ms = -1
	if playing and active_priority == Priority.RECOVERY:
		stop()

func _track_recovery() -> void:
	var amount := actor.stamina - previous_stamina
	previous_stamina = actor.stamina
	if amount < 0.0:
		_interrupt_breath()
		return
	if amount == 0.0 or actor.stamina >= actor.stamina_limit:
		recovery_started_ms = -1
		return
	var now := Time.get_ticks_msec()
	# Brief refills between adjacent movement steps should stay quiet.
	if recovery_started_ms < 0 or now - last_recovery_ms > 500:
		recovery_started_ms = now
	last_recovery_ms = now
	if now - recovery_started_ms < 320 or now < next_breath_ms or now < next_play_ms:
		return
	if playing or muted_by_menu or pending_physical >= 0 or actor.locked:
		return
	var family := "recovering_muffled" if actor.body.trait_of("mouth_bound") > 0 else "recovering"
	_line("reaction/%s/01" % family, Priority.RECOVERY, actor.voice_tier())
	next_breath_ms = now + ceili(stream.get_length() * 1000.0) + 1600

func _queue_physical(cue: Actor.PhysicalCue) -> void:
	if muted_by_menu or actor.pleasure.lock_left > 0.0:
		return
	# A landing can resolve exhaustion or loss of balance in the same movement step.
	if pending_physical < 0:
		_play_physical.call_deferred()
	pending_physical = maxi(pending_physical, cue)

func _play_physical() -> void:
	var cue := pending_physical
	pending_physical = -1
	if not PhysicalLines.has(cue) or not is_inside_tree():
		return
	if cue == Actor.PhysicalCue.UNSTEADY and not actor.balance.checking():
		return
	if muted_by_menu or actor.pleasure.lock_left > 0.0:
		return
	var family: String = PhysicalLines[cue]
	if actor.body.trait_of("mouth_bound") > 0:
		family += "_muffled"
	if cue == Actor.PhysicalCue.EXHAUSTED:
		_event_line(family, Priority.CONDITION)
		return
	var priority := Priority.FALL if cue == Actor.PhysicalCue.FELL else Priority.CONDITION
	if _line("reaction/%s/01" % family, priority):
		balance_spoken.emit(family, actor.voice_tier(), stream.get_length())

func _equipment_changed() -> void:
	# Installation has its own signal. Checking the slot here also catches wear and tool removal.
	var muffled: bool = actor.body.trait_of("mouth_bound") > 0
	var released := was_muffled and not muffled
	was_muffled = muffled
	if released and not actor.body.miracle_rank:
		_mouth_changed()
	_update_delivery(actor.voice_tier() > last_voice_tier)

func _pleasure_changed(amount: float) -> void:
	if amount == 0.0: _stop_climax()
	_update_delivery(amount > 0.0 and actor.pleasure.value < actor.pleasure.maximum)

func _update_delivery(rising: bool) -> void:
	var stage := actor.voice_tier()
	var entered_fourth := stage == Actor.Pleasure.ExpressionStage.BREATHLESS and last_voice_tier != stage
	last_voice_tier = stage
	if not rising or actor.pleasure.lock_left > 0.0 or stage < Actor.Pleasure.ExpressionStage.SOFT:
		return
	var family := "gag_tense" if actor.body.trait_of("mouth_bound") > 0 else "edge"
	if entered_fourth and not muted_by_menu:
		# Let an action finish, then play the first breath of this tier if it still applies.
		if playing and active_priority > Priority.AMBIENT:
			# Keep an instant spell queued behind the mouth equipment sound.
			if active_priority == Priority.MOUTH and pending_line.is_valid() and pending_muffled:
				return
			if active_priority < Priority.FALL:
				_queue_line(_react.bind(family, Priority.AMBIENT, 0))
			return
		if playing:
			stop()
		next_play_ms = 0
	_react(family, Priority.AMBIENT, 4500)

func _delivery_bank(tier: int) -> String:
	return ROOT if tier == 0 else DELIVERY_ROOT + "%d/" % (tier + 1)

func _line(key: String, priority: Priority, take := -1) -> bool:
	var group := (ROOT if take < 0 else _delivery_bank(take)) + key
	if not variants.has(group):
		var keys := PackedStringArray([key])
		var variant := 2
		while ResourceLoader.exists(group + "_%d.wav" % variant):
			keys.append(key + "_%d" % variant)
			variant += 1
		variants[group] = keys
	return _speak(group, variants[group], priority, 0, take)

func _react(family: String, priority: Priority, cooldown := 0) -> void:
	_speak(family, reactions[family], priority, cooldown)

func clear_pending() -> void:
	pending_line = Callable()

func _queue_line(next: Callable, match_expression := true) -> void:
	pending_line = next
	pending_muffled = actor.body.trait_of("mouth_bound") > 0
	pending_bound = actor.body.has_bindings()
	pending_expression = actor.voice_tier() if match_expression else -1

func _finish_line() -> void:
	var next := pending_line
	pending_line = Callable()
	if next.is_valid() and not muted_by_menu and (actor.body.trait_of("mouth_bound") > 0) == pending_muffled and actor.body.has_bindings() == pending_bound and (pending_expression < 0 or actor.voice_tier() == pending_expression):
		next.call()

func _speak(group: String, keys: PackedStringArray, priority: Priority, cooldown: int, take := -1, start := 0.0) -> bool:
	var now := Time.get_ticks_msec()
	# A hop belongs to the takeoff frame. Never queue it behind the previous step.
	var hop := priority == Priority.FIELD and keys[0].begins_with("field/hop")
	if hop and now < next_hop_ms:
		return false
	if muted_by_menu or (not hop and pending_physical >= 0 and priority < Priority.CONDITION):
		return false
	# A new physical outcome can replace the previous outcome at the same priority.
	var replace_same := priority >= Priority.MOUTH
	if priority == Priority.CAST and stream != null:
		# Alternating takes of one spell still count as the same cast.
		var cue := StringName(keys[0].get_base_dir().get_file())
		if MuffledSpellTakes.has(cue):
			replace_same = not stream.resource_path.ends_with("/" + keys[0] + ".wav")
		else:
			replace_same = not stream.resource_path.begins_with(group + ".")
	if playing and not hop and (priority < active_priority or (priority == active_priority and not replace_same)):
		# Preserve the newest visible line when actions arrive closer together than speech.
		if cooldown == 0 and priority in [Priority.FIELD, Priority.TRIAL] and active_priority <= Priority.TRIAL:
			_queue_line(_speak.bind(group, keys, priority, cooldown, take))
		return false
	if cooldown > 0 and now < next_play_ms and priority <= active_priority:
		return false
	pending_line = Callable()
	var key := keys[0]
	if keys.size() > 1:
		var bag: Array = remaining.get(group, [])
		var count := bag.size()
		if count == 0:
			bag.assign(keys)
			remaining[group] = bag
			count = bag.size()
			if last_pick.has(group):
				bag.erase(last_pick[group])
				bag.append(last_pick[group])
				count -= 1
		key = bag.pop_at(rng.randi_range(0, count - 1))
		last_pick[group] = key
	var path := ROOT + key + ".wav"
	var tier := actor.voice_tier() if take < 0 else take
	if tier > 0 and (key.begins_with("reaction/") or key.begins_with("qte/")):
		path = _delivery_bank(tier) + key + ".wav"
	elif actor.body.has_bindings():
		if not restrained_paths.has(key):
			var alternate := RESTRAINED_ROOT + key + ".wav"
			restrained_paths[key] = alternate if ResourceLoader.exists(alternate) else path
		path = restrained_paths[key]
	chant_end.stop()
	if priority == Priority.CLIMAX:
		process_mode = Node.PROCESS_MODE_PAUSABLE
	elif _breath_until >= 0.0:
		_stop_climax()
	stream = load(path)
	active_priority = priority
	volume_db = -17.0 if priority == Priority.CLIMAX and actor.pleasure.voice == Actor.Pleasure.Voice.QUIET else NORMAL_DB
	next_play_ms = now + cooldown
	play(start)
	if hop and playing:
		next_hop_ms = Time.get_ticks_msec() + HOP_COOLDOWN_MS
	return playing

