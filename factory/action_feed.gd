extends Control

signal spoken_action(cue: StringName, tone: int, index: int, muffled: bool)
signal climax_line_selected(words: String)

const Actor := preload("res://player/player.gd")
const Portrait := preload("res://factory/portrait_panel.gd")
const Barks := preload("res://factory/action_barks.gd")
const Line := preload("res://factory/speech_card.gd")

const MOVEMENT_COOLDOWN_MS := 8000
var _next_movement_ms := 0
var pickup_voice_frame := -1
var gate_voice_frame := -1
var lines: Array[Line] = []
var actor: Actor
var portrait: Portrait
var commands: Control
var beside: Control
var play_corner := Vector2.ZERO:
	set(value):
		play_corner = value
		_arrange(0.0)
var windows: Array[Control] = []
var barks := Barks.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)

func configure(player: Actor, source: Portrait, anchor: Control, modals: Array[Control]) -> void:
	actor = player
	portrait = source
	commands = anchor
	commands.side.item_rect_changed.connect(_arrange.bind(0.0))
	windows = modals
	actor.pleasure.climax.connect(_on_climax)
	actor.pleasure.voice_resolved.connect(_voice_result)
	for window in windows:
		window.visibility_changed.connect(_sync_visibility)
	_sync_visibility()

func _sync_visibility() -> void:
	for window in windows:
		if window.visible:
			hide()
			clear_messages()
			return
	show()

func _on_climax(_scale: float) -> void:
	# Clear earlier speech on the same beat as the interruption.
	clear_messages()
	portrait.refresh_expression(actor.body)

func _voice_result() -> void:
	var muffled: bool = actor.body.trait_of("mouth_bound") > 0
	var pool := &"climax_muffled" if muffled else &"climax"
	climax_line_selected.emit(_pick_spoken(pool, Actor.Pleasure.ExpressionStage.BREATHLESS, muffled))

func report(words: String, cue: StringName) -> void:
	if not visible or cue in [&"enemy", &"open", &"machine", &"info", &"blocked"] or actor.pleasure.lock_left > 0.0:
		return
	# Receipts and reader confirmations precede their generic action in the same frame.
	if cue in [&"take", &"take_foot", &"retrieve"] and pickup_voice_frame == Engine.get_process_frames():
		return
	if cue == &"card" and gate_voice_frame == Engine.get_process_frames():
		return
	if cue in [&"walk", &"scoot"]:
		var now := Time.get_ticks_msec()
		if now < _next_movement_ms:
			return
		_next_movement_ms = now + MOVEMENT_COOLDOWN_MS
	var tone := actor.voice_tier()
	var voice_cue := Barks.context_for(cue, actor.body, tone)
	var muffled: bool = actor.body.trait_of("mouth_bound") > 0
	if not lines.is_empty() and lines[0].words == words:
		if cue != &"hop" and lines[0].tier == tone and lines[0].voice_cue == voice_cue and lines[0].muffled == muffled and lines[0].age < 1.35:
			return
		lines.pop_front().queue_free()
	var entry := Line.new()
	entry.words = words
	entry.voice_cue = voice_cue
	entry.muffled = muffled
	entry.tier = tone
	entry.speech = _pick_spoken(voice_cue, tone, muffled)
	if muffled:
		entry.speech = barks.with_thought(entry.speech, Barks.THOUGHTS.get(cue, []), actor.pleasure.expression_stage())
	_add_speech(entry, portrait.message_face())

func _pick_spoken(pool: StringName, tone: int, muffled: bool) -> String:
	var index := barks.pick_index(pool, tone)
	spoken_action.emit(pool, tone, index, muffled)
	return Barks.choices_for(pool, tone)[index]

func show_balance_line(family: StringName, tone: int, seconds: float) -> void:
	if visible:
		post_speech(Barks.BALANCE[family][tone], portrait, tone, seconds, &"balance")

func discard_chant() -> void:
	for entry in lines.duplicate():
		if entry.voice_cue in [&"chant", &"chant_muffled"]:
			lines.erase(entry)
			entry.queue_free()
	set_process(not lines.is_empty())

func post_speech(words: String, source: Portrait, tone: int, seconds := 0.0, cue: StringName = &"") -> void:
	var entry := Line.new()
	entry.voice_cue = cue
	entry.speech = words
	entry.tier = tone
	entry.lifetime = maxf(entry.lifetime, seconds + 0.55)
	_add_speech(entry, source.message_face())

func _add_speech(entry: Line, face: Array[Texture2D]) -> void:
	var compact := not commands
	if lines.size() >= (1 if compact else 2):
		lines.pop_back().queue_free()
	add_child(entry)
	var available := beside.global_position.x - global_position.x - 22.0 if beside else size.x - 8.0
	entry.compose(face, compact, clampf(available, 160.0, 246.0) if compact else 342.0)
	# A paused balance intro must already be legible on the first frame.
	entry.immediate = entry.voice_cue == &"balance" or (get_tree().paused and not can_process())
	if not lines.is_empty():
		var old := lines[0]
		if entry.immediate:
			old.rise = entry.size.y + 6.0
		else:
			entry.delay = 0.075
		old.lifetime = minf(old.lifetime,old.age + 1.55)
	lines.push_front(entry)
	_arrange(0.0)
	set_process(true)

func clear_messages() -> void:
	for entry in lines:
		entry.queue_free()
	lines.clear()
	set_process(false)

func _process(delta: float) -> void:
	for i in range(lines.size() - 1, -1, -1):
		var entry := lines[i]
		entry.age += delta
		if entry.age >= entry.lifetime:
			lines.remove_at(i)
			entry.queue_free()
	set_process(not lines.is_empty())
	_arrange(delta)

func _arrange(delta: float) -> void:
	if lines.is_empty(): return
	var corner := size
	if play_corner != Vector2.ZERO:
		corner = play_corner
	elif beside:
		var sheet := get_global_transform().affine_inverse() * beside.get_global_rect()
		corner = Vector2(sheet.position.x, sheet.end.y)
	elif commands:
		var anchor: Vector2 = commands.field_corner()
		var closeup = commands.bead_view
		if closeup.visible and closeup.opened:
			var window: Rect2 = closeup.detail
			window.position += closeup.global_position
			var stack := Vector2(lines[0].size.x,(lines[0].size.y+6)*lines.size())
			if window.intersects(Rect2(anchor-stack,stack)):
				if window.position.x >= stack.x + 24:
					anchor.x = window.position.x - 8
				elif window.position.y >= stack.y + 8:
					anchor.y = window.position.y - 8
		for overlay: Control in [commands.preview, commands.hud.action_strip]:
			if not overlay.visible: continue
			var popup := overlay.get_global_rect()
			if popup.end.x > anchor.x - lines[0].size.x and popup.position.x < anchor.x:
				anchor.y = minf(anchor.y, popup.position.y - 8)
		corner = get_global_transform().affine_inverse() * anchor
	for i in lines.size():
		var entry := lines[i]
		var target := (lines[0].size.y + 6.0) * i
		entry.rise = lerpf(entry.rise, target, 1.0 - exp(-26.0 * delta))
		entry.animate(corner,i > 0)
