extends Control

const Keys := preload("res://factory/key_bindings.gd")

enum Result { CANCEL, OPEN, BROKEN }
const Binding := preload("res://player/restraint.gd")
const Terms := preload("res://factory/terms.gd")
const Pleasure := preload("res://player/pleasure.gd")
const Face := preload("res://factory/lockpick_face.gd")
const Backdrop := preload("res://factory/lockpick_backdrop.gdshader")
const FontFace := preload("res://factory/art/fonts/body.otf")
const LENGTHS := [0.21, 0.15, 0.11, 0.08, 0.055]
const MARGIN := 0.036
const GAP := 0.038
const RAIL := 464.0
const PAUSE_RECT := Rect2(32,28,140,60)
const WHITE := Color("#f4f8ff")
const PALE := Color("#b8d0e4")
const GOLD := Color("#ffe2a1")
const MINT := Color("#76f5d2")
const RED := Color("#ff8b83")

const FIELDS := ["level","zones","hits","cleared","misses","miss_limit","phase","ready_in","preparation","flash","last_hit","outcome","door_index","tool_slot"]
var door_index := -1
var tool_slot := -1
var level: int
var subject: String
var pleasure: Pleasure
var _actor: CharacterBody2D
var zones: Array[Vector2] = []
var hits := 0
var cleared := 0
var misses := 0
var miss_limit := 3
var phase := 0.0
var cursor: float:
	get: return 1.0 - absf(1.0 - phase)
var ready_in := 0.0
var preparation := 0.0
var flash := 0.0
var last_hit := false
var strike_at := -1.0
var outcome := -1
var pause_menu
var was_paused := false
var finished: Callable
var layer: CanvasLayer
var interruption := preload("res://factory/break_feedback.gd").new()
var event_log: Control
var face := Face.new()
var feedback := AudioStreamPlayer.new()
var keycap := StyleBoxFlat.new()
const TouchSticks := preload("res://factory/touch_sticks.gd")
var stick := TouchSticks.new(TouchSticks.Mode.STRIKE)
var touch_mode := OS.has_feature("mobile")
var pad_mode := false
var rng := RandomNumberGenerator.new()

static func begin(actor: CharacterBody2D, lock: Object, factor: float, callback: Callable, part: StringName = &"", saved := {}, required_hits := 0) -> Control:
	var trial := new()
	trial.name = "LockpickTrial"
	trial._actor = actor
	trial.pleasure = actor.pleasure
	trial.subject = lock.display_name if lock is Binding else lock.pick_label
	if saved.is_empty():
		var dex: int = actor.dexterity_at(part)
		if lock is Binding:
			trial.layout(lock.difficulty, lock.action_dexterity(dex), 0, Terms.rank("extra_pin"))
		else:
			trial.layout(lock.pick_difficulty, dex, required_hits)
		trial.preparation = 0.25 * maxf(1.0, factor)
		trial.ready_in = trial.preparation
	else:
		for field in FIELDS:
			trial.set(field, saved[field])
		trial.face.total = trial.zones.size()
		trial.face.hits = trial.hits
	trial.finished = callback
	trial.was_paused = actor.get_tree().paused
	trial.layer = CanvasLayer.new()
	trial.layer.layer = 120
	trial.layer.process_mode = Node.PROCESS_MODE_ALWAYS
	actor.get_parent().add_child(trial.layer)
	trial.layer.add_child(trial)
	trial.add_child(trial.interruption)
	actor.disrupted.connect(trial._on_disrupted)
	trial.add_to_group(&"active_lockpick")
	trial.pause_menu = actor.get_node_or_null("../Overlay/Location/PauseMenu")
	trial.event_log = actor.get_node_or_null("../Overlay/Location/EventLog")
	if trial.event_log: trial.event_log.show_over_trial(trial, PAUSE_RECT.end.y + 12.0)
	trial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	actor.external_qte_release = trial._release_controls
	actor.actions_interrupted.connect(trial._cancel)
	actor.get_tree().paused = true
	trial._motor_audio(true)
	return trial

func _motor_audio(active: bool) -> void:
	for channel in _actor.motor_channels.values():
		channel.process_mode = Node.PROCESS_MODE_ALWAYS if active else Node.PROCESS_MODE_INHERIT

func _physics_process(delta: float) -> void:
	# Only the lockpick and motor clocks run while the world is suspended.
	if finished.is_valid() and outcome < 0 and _actor and get_tree().paused and not _actor.menu_paused:
		_actor._advance_vibration(delta)

func _on_disrupted(reason: int) -> void:
	# This trial owns a separate canvas while the main HUD is paused.
	if reason in [_actor.Disruption.RELEASE,_actor.Disruption.MOTOR_RELEASE]:
		interruption.disrupted(Vector2(size.x*.5,size.y*.19),reason)

func _release_controls() -> bool:
	if not finished.is_valid() or outcome >= 0 or ready_in > 0.0: return false
	stick.clear()
	_actor.qte_input_left = _actor.VIBRATION_PAUSE_SECONDS
	return true

func _cancel() -> void:
	end(Result.CANCEL)

func resume_from_menu() -> void:
	_motor_audio(true)
	layer.show()

func _ready() -> void:
	get_node("/root/KeyboardBindings").changed.connect(_keys_changed)
	keycap.bg_color = Color("#192b43ba")
	keycap.border_color = Color("#d5eeff99")
	keycap.set_border_width_all(1)
	keycap.border_width_bottom = 3
	keycap.set_corner_radius_all(7)
	var veil := ColorRect.new()
	veil.show_behind_parent = true
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := ShaderMaterial.new()
	shader.shader = Backdrop
	veil.material = shader
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(face)
	add_child(stick)
	stick.tapped.connect(strike.unbind(1))
	stick.changed.connect(func(axis: Vector2):
		if axis != Vector2.ZERO: strike())
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feedback.bus = preload("res://factory/audio_mix.gd").route(&"Effects")
	feedback.volume_db = -10.0
	add_child(feedback)
	resized.connect(_place_face)
	_place_face()
	accessibility_name = tr("撬锁 · ") + tr(subject)
	var device := _actor.get_node_or_null("../InputDevice") if _actor else null
	_input_hint(device.using_touch if device else touch_mode, device.using_gamepad if device else false)

func _keys_changed() -> void:
	accessibility_description = ""
	_input_hint(touch_mode,pad_mode)
	queue_redraw()

func _input_hint(touch: bool, pad: bool) -> void:
	if touch == touch_mode and pad == pad_mode and not accessibility_description.is_empty(): return
	touch_mode = touch
	pad_mode = pad
	if touch:
		accessibility_description = tr("钥匙移到蓝条上时点按或拨一下摇杆。")
	elif pad:
		accessibility_description = tr("钥匙移到蓝条上时按 A，每段按一次。Start 暂停，B 退出。")
	else:
		accessibility_description = tr("钥匙移到蓝条上时按 %s、回车或单击左键，每段按一次。%s 暂停，Esc 退出。") % [Keys.label(&"pick_hit"),Keys.label(&"trial_pause")]

func _place_face() -> void:
	face.position = (size * 0.5 + Vector2(-40, -9)).round()

func layout(difficulty: int, dexterity: int, required_hits := 0, extra_hits := 0) -> void:
	level = clampi(difficulty, 1, LENGTHS.size())
	var count := required_hits if required_hits > 0 else level + 1 + extra_hits
	var available := 1.0 - 2.0 * MARGIN - (count - 1) * GAP
	var length := minf(LENGTHS[level - 1] + 0.004 * maxi(dexterity, 0), available / count)
	# Sort the free offsets, then add the guaranteed width and gap for each slot.
	var slack := maxf(0.0, available - count * length)
	var offsets: Array[float] = []
	for i in count:
		offsets.append(rng.randf() * slack)
	offsets.sort()
	zones.clear()
	for i in count:
		var top := MARGIN + offsets[i] + i * (length + GAP)
		zones.append(Vector2(top, top + length))
	face.total = count

func speed() -> float:
	return lerpf(0.38, 0.80, clampf(pleasure.value / pleasure.maximum, 0.0, 1.0))

func _process(delta: float) -> void:
	if not finished.is_valid(): return
	flash = maxf(0.0, flash - delta)
	if outcome >= 0:
		if flash <= 0.0:
			end(outcome)
			return
	elif ready_in > 0:
		ready_in = maxf(0.0, ready_in - delta)
	else:
		phase = fposmod(phase + delta * speed(), 2.0)
	face.animate(flash, last_hit, outcome == Result.OPEN)
	queue_redraw()

func _close_center() -> Vector2:
	return Vector2(size.x - 62.0, 58.0)

func _input(event: InputEvent) -> void:
	if not finished.is_valid(): return
	get_viewport().set_input_as_handled()
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION: return
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var press: bool = click or (event is InputEventScreenTouch and event.pressed)
	var pad: bool = event is InputEventJoypadButton and event.pressed
	if touch:
		_input_hint(true, false)
	elif pad or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.25):
		_input_hint(false, true)
	elif click or (event is InputEventKey and event.pressed):
		_input_hint(false, false)
	if pause_menu and ((event is InputEventKey and event.pressed and not event.echo and Keys.matches(event,&"trial_pause")) or (pad and event.button_index == JOY_BUTTON_START) or (press and PAUSE_RECT.has_point(event.position))):
		stick.clear()
		_motor_audio(false)
		layer.hide()
		pause_menu.pause_trial(self)
		return
	if outcome >= 0: return
	if event.is_action_pressed("ui_cancel") or (pad and event.button_index == JOY_BUTTON_B) or (press and event.position.distance_to(_close_center()) <= 30.0):
		end(Result.CANCEL)
		return
	if touch:
		if ready_in <= 0.0 and (not _actor or _actor.qte_input_left <= 0.0): stick.touch(event)
		return
	var key: bool = event is InputEventKey and event.pressed and not event.echo and (Keys.matches(event,&"pick_hit") or Keys.code_of(event) in [KEY_ENTER,KEY_KP_ENTER])
	if click or key or (pad and event.button_index == JOY_BUTTON_A):
		strike()

func strike() -> void:
	if ready_in > 0 or outcome >= 0 or (_actor and _actor.qte_input_left > 0.0): return
	strike_at = cursor
	last_hit = false
	for i in zones.size():
		if cleared & (1 << i): continue
		if cursor >= zones[i].x and cursor <= zones[i].y:
			cleared |= 1 << i
			last_hit = true
			hits += 1
			face.hits = hits
			break
	if not last_hit:
		misses += 1
	flash = 0.26
	if hits == zones.size():
		outcome = Result.OPEN
	elif misses >= miss_limit:
		outcome = Result.BROKEN
	if outcome >= 0:
		flash = 0.56
	else:
		feedback.stream = preload("res://factory/audio/field/pin.wav") if last_hit else preload("res://factory/audio/field/scrape.wav")
		feedback.play()
	queue_redraw()

func end(result: Result) -> void:
	if not finished.is_valid(): return
	var callback := finished
	finished = Callable()
	_actor.external_qte_release = Callable()
	_actor.actions_interrupted.disconnect(_cancel)
	_actor.disrupted.disconnect(_on_disrupted)
	_motor_audio(false)
	remove_from_group(&"active_lockpick")
	get_tree().paused = was_paused
	if event_log: event_log.restore_from_trial(self)
	layer.queue_free()
	callback.call(result)

func _text(pos: Vector2, words: String, px: int, ink: Color, width := 400.0) -> void:
	draw_string(FontFace, pos - Vector2(width * 0.5, 0), words, HORIZONTAL_ALIGNMENT_CENTER, width, px, ink)

func _diamond(pos: Vector2, radius: float, ink: Color) -> void:
	draw_colored_polygon(PackedVector2Array([pos + Vector2.UP * radius, pos + Vector2.RIGHT * radius, pos + Vector2.DOWN * radius, pos + Vector2.LEFT * radius]), ink)

func _pill(pos: Vector2, height: float, width: float, ink: Color) -> void:
	var half := width * 0.5
	draw_line(pos + Vector2.DOWN * half, pos + Vector2.DOWN * (height - half), ink, width, true)
	for y in [half, height - half]:
		draw_circle(pos + Vector2(0, y), half, ink, true, -1, true)

func _draw_rail(top: Vector2) -> void:
	_pill(top - Vector2(0, 23), RAIL + 46, 49, Color("#c1e3ff66"))
	_pill(top - Vector2(0, 21), RAIL + 42, 45, Color("#2f4457"))
	_pill(top - Vector2(0, 16), RAIL + 32, 33, Color("#0c1829"))
	for i in 41:
		var start := top + Vector2(30, RAIL * i / 40.0)
		draw_line(start, start + Vector2(10 if i % 5 == 0 else 4, 0), Color("#dfedff70"), 1, true)
	for i in zones.size():
		var done := (cleared & (1 << i)) != 0
		var pos := top + Vector2(0, RAIL * zones[i].x)
		var height := RAIL * (zones[i].y - zones[i].x)
		var ink := MINT if done else Color("#a6d9ff")
		draw_rect(Rect2(pos - Vector2(13,0), Vector2(26,height)), Color(ink, 0.23 if done else 0.95))
		for y in [0.0, height]:
			draw_line(pos + Vector2(-13,y), pos + Vector2(13,y), ink if done else WHITE, 2, true)
		if done:
			var mid := pos + Vector2(0, height * 0.5)
			draw_polyline(PackedVector2Array([mid+Vector2(-7,0),mid+Vector2(-2,5),mid+Vector2(7,-6)]),MINT,3,true)
	for y in [-36.0, RAIL + 36.0]:
		_diamond(top + Vector2(0, y), 5, PALE)
	if flash > 0.0 and strike_at >= 0.0:
		_draw_strike(top + Vector2(0, strike_at * RAIL))
	var p := top + Vector2(0, cursor * RAIL)
	var key_ink := WHITE if flash <= 0 else (MINT if last_hit else RED)
	if _actor and _actor.qte_input_left > 0.0: key_ink = Color("#ff96cf")
	for shade in [true,false]:
		var ink := Color("#0b1828bb") if shade else key_ink
		var thick := 11 if shade else 6
		draw_line(p - Vector2(47,0), p + Vector2(51,0), ink, thick, true)
		for x in [32,45]:
			draw_line(p + Vector2(x,1), p + Vector2(x,-11), ink, thick, true)
		draw_arc(p - Vector2(61,0), 15, 0, TAU, 48, ink, thick, true)
	_diamond(p - Vector2(61,0),6,key_ink)

func _draw_strike(at: Vector2) -> void:
	# Anchor the feedback at the input, not the moving key.
	var t := 1.0 - flash / (0.56 if outcome >= 0 else 0.26)
	var fade := 1.0 - smoothstep(0.32, 1.0, t)
	var ink := Color(MINT if last_hit else RED, fade)
	var reach := 32.0 + 27.0 * (1.0 - (1.0 - t) * (1.0 - t))
	for side in [-1, 1]:
		var p := at + Vector2(side * reach, 0)
		draw_line(at + Vector2(side * 14, 0), p, ink, 2.0, true)
		for dy in [-1, 1]:
			var d := Vector2(side, dy)
			if last_hit:
				draw_line(p + d * 3, p + d * (4.0 + 8.0 * fade), ink, 2.5, true)
			else:
				draw_line(p - d * 6, p + d * 6, ink, 2.5, true)

func _keycap(pos: Vector2, label: String, width: float) -> void:
	draw_style_box(keycap, Rect2(pos - Vector2(width * 0.5, 21), Vector2(width, 42)))
	var points := Keys.fit_key(FontFace,label,width - 8,19)
	_text(pos + Vector2(0,roundf(points * .33)), label, points, WHITE, width)

func _strike_hint(at: Vector2) -> void:
	# The miniature key crosses the same blue band as the moving cursor.
	var cue := at - Vector2(100 if touch_mode else (58 if pad_mode else 84), 0)
	draw_rect(Rect2(cue - Vector2(8,17), Vector2(16,34)), Color("#a6d9ff"))
	for y in [-17,17]:
		draw_line(cue+Vector2(-8,y),cue+Vector2(8,y),WHITE,2)
	for shadow in [true,false]:
		var ink := Color("#172741") if shadow else WHITE
		var w := 7.0 if shadow else 3.5
		draw_arc(cue-Vector2(19,0),7,0,TAU,24,ink,w,true)
		draw_line(cue-Vector2(12,0),cue+Vector2(22,0),ink,w,true)
		draw_line(cue+Vector2(19,0),cue+Vector2(19,-7),ink,w,true)
	draw_polyline(PackedVector2Array([cue+Vector2(38,-6),cue+Vector2(44,0),cue+Vector2(38,6)]),GOLD,2.5,true)
	if touch_mode:
		_keycap(at+Vector2(42,0),"点按 / 拨动摇杆",166)
	elif pad_mode:
		var button := at + Vector2(31,0)
		draw_circle(button,21,Color("#192b43"),true,-1,true)
		draw_arc(button,21,0,TAU,40,MINT,2,true)
		_text(button+Vector2(0,7),"A",22,MINT,40)
	else:
		var mouse := at + Vector2(-10,0)
		_pill(mouse-Vector2(0,17),34,23,PALE)
		_pill(mouse-Vector2(0,15),30,19,Color("#192b43"))
		draw_arc(mouse+Vector2(0,-5),5,PI,PI*1.5,12,GOLD,9,true)
		draw_rect(Rect2(mouse+Vector2(-9,-5),Vector2(8,5)),GOLD)
		_text(at+Vector2(15,6),"/",18,PALE,15)
		_keycap(at+Vector2(69,0),Keys.label(&"pick_hit"),78)

func _counter(at: Vector2, success: bool, count: int, total: int) -> void:
	var ink := MINT if success else RED
	var strength := 1.0 if flash > 0.0 and last_hit == success else 0.6
	draw_circle(at,16,Color(ink,0.16*strength),true,-1,true)
	draw_arc(at,16,0,TAU,32,Color(ink,strength),1.5,true)
	if success:
		draw_polyline(PackedVector2Array([at+Vector2(-8,0),at+Vector2(-2,6),at+Vector2(9,-6)]),ink,3,true)
	else:
		for side in [-1,1]:
			var v := Vector2(6*side,6)
			draw_line(at-v,at+v,ink,3,true)
	_text(at+Vector2(42,9),str(count),27,ink if count else WHITE,30)
	_text(at+Vector2(75,8),"/ %d" % total,21,PALE,44)

func _draw() -> void:
	var c := (size * 0.5).round()
	if pause_menu:
		var pause := PAUSE_RECT.position + Vector2(30,30)
		draw_circle(pause, 24, Color("#18253588"),true,-1,true)
		for x in [-5,5]:
			draw_line(pause+Vector2(x,-9),pause+Vector2(x,9),WHITE,4.0,true)
		if not touch_mode:
			var pause_key := "Start" if pad_mode else Keys.label(&"trial_pause")
			_text(pause+Vector2(58,6),pause_key,Keys.fit_key(FontFace,pause_key,56,18),PALE,60)
	var close := _close_center()
	if not touch_mode:
		_text(close+Vector2(-53,6),"B" if pad_mode else "Esc",18,PALE,46)
	draw_circle(close, 24, Color("#18253588"),true,-1,true)
	for sign_x in [-1,1]:
		var v := Vector2(sign_x * 9,9)
		draw_line(close-v,close+v,WHITE,2.5,true)
	var hint := c + Vector2(-40,-310)
	_text(hint - Vector2(0,46),tr(subject),22,GOLD,480)
	_strike_hint(hint)
	if ready_in > 0:
		draw_rect(Rect2(hint+Vector2(-151,33),Vector2(302,3)),Color(PALE,0.22))
		draw_rect(Rect2(hint+Vector2(-151,33),Vector2(302*(1.0-ready_in/preparation),3)),GOLD)
	_draw_rail(c+Vector2(292,-RAIL*0.5))
	var progress := c + Vector2(-40,293)
	draw_line(progress-Vector2(0,15),progress+Vector2(0,15),Color(PALE,0.4),1)
	_counter(progress-Vector2(120,0),true,hits,zones.size())
	_counter(progress+Vector2(38,0),false,misses,miss_limit)
