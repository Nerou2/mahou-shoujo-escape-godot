extends BaseButton

const Field := preload("res://factory/playfield.gd")
const FontBody := preload("res://factory/art/fonts/body.otf")
const Keys := preload("res://factory/key_bindings.gd")
const Rules := preload("res://factory/gate_rules.gd")
const Colors := [Color("#ff9790"),Color("#81f0c2"),Color("#ffda80")]
const Width := 216.0
var gate
var _labels: Array[String] = []
var _states: Array[int] = []
var _cooling := false
var _wait := -1.0

func _init() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	accessibility_name = "安检门详情"
	tooltip_text = "通行要求"
	focus_mode = FOCUS_NONE
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func refresh() -> void:
	var field := Field.rect(get_viewport_rect().size)
	var world: Transform2D = gate.get_global_transform_with_canvas()
	var anchor := world.origin
	var actor: Vector2 = gate.actor.get_global_transform_with_canvas().origin
	var height: float = 44 + 29 * gate.count
	size = Vector2(Width,height)
	var pos := anchor + Vector2(22*world.x.length()+12, -size.y*0.5)
	# Keep floating stat changes beside the actor clear of the checklist.
	if absf(actor.y-anchor.y) < 150.0:
		pos.x = maxf(pos.x,actor.x+166)
	if pos.x < 8 or pos.x+Width > field.end.x-8:
		pos.x = anchor.x - Width*0.5
		pos.y = anchor.y + (68 if actor.y <= anchor.y else -size.y-68)
	global_position = pos.clamp(Vector2(8,Field.HEADER+6),field.end-size-Vector2(8,8)).round()
	_refresh_checks()

func _refresh_checks() -> void:
	var count: int = gate.count
	var changed := _labels.size() != count
	if changed:
		_labels.resize(count)
		_states.resize(count)
	var wait := -1.0
	for i in count:
		var rule: int = gate.condition(i)
		var label: String = gate.label(rule)
		var state: int = gate.rules.status(rule,gate.actor,gate.encounter,gate.door.access_code)
		if _labels[i] != label or _states[i] != state:
			_labels[i] = label
			_states[i] = state
			changed = true
		if rule == Rules.Rule.WAIT and not gate.rules.waited:
			wait = gate.rules.still
	if changed or gate.cooldown > 0 or _cooling or wait != _wait:
		_cooling = gate.cooldown > 0
		_wait = wait
		queue_redraw()

func _text(at: Vector2, words: String, color: Color, points := 18) -> void:
	var available := size.x - at.x - 9
	points = Keys.fit_key(FontBody,words,available,points)
	draw_string(FontBody,at,words,HORIZONTAL_ALIGNMENT_LEFT,available,points,color)

func _cross(y: float, ink: Color) -> void:
	for side in [-1,1]:
		draw_line(Vector2(15,y-side*5),Vector2(25,y+side*5),ink,2.5,true)

func _draw() -> void:
	var tint: Color = Color("#a2b4c6") if _cooling else gate.Cyan
	var w := size.x
	var h := size.y
	var panel := PackedVector2Array([Vector2(0,7),Vector2(7,0),Vector2(w,0),Vector2(w,h-7),Vector2(w-7,h),Vector2(0,h),Vector2(0,7)])
	draw_colored_polygon(panel,Color("#0c1925f5"))
	draw_polyline(panel,Color(tint,1.0 if is_hovered() else 0.64),1.0)
	draw_rect(Rect2(9,0,46,3),tint)
	draw_arc(Vector2(18,18),6,0,TAU,24,tint,2,true)
	draw_line(Vector2(22,22),Vector2(28,28),tint,2.5,true)
	_text(Vector2(36,27),tr("通行要求"),tint)
	draw_line(Vector2(12,35),Vector2(w-12,35),Color("#364b60"))
	if _cooling:
		draw_rect(Rect2(12,34,(w-24)*(1.0-gate.cooldown/gate.COOLDOWN),3),tint)
	for i in _labels.size():
		var state := _states[i]
		var ink: Color = tint if _cooling else Colors[state]
		var y: float = 51.0 + 29.0*i
		if state == Rules.Status.PASS:
			draw_polyline(PackedVector2Array([Vector2(13,y),Vector2(18,y+5),Vector2(27,y-5)]),ink,2.5,true)
		elif state == Rules.Status.FAIL:
			_cross(y,ink)
		else:
			draw_arc(Vector2(20,y),6,0,TAU,16,ink,1.6,true)
			draw_polyline(PackedVector2Array([Vector2(20,y-4),Vector2(20,y),Vector2(23,y+2)]),ink,1.5,true)
		_text(Vector2(36,y+7),_labels[i],ink)
		if gate.condition(i) == Rules.Rule.WAIT and _wait >= 0:
			draw_rect(Rect2(36,y+11,142,2),Color("#344454"))
			draw_rect(Rect2(36,y+11,142*minf(_wait/2.0,1.0),2),gate.Green)
