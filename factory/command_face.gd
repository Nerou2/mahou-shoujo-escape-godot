extends Control

const Symbols := preload("res://factory/art/commands/field_symbols.svg")
const Glyphs := [&"punch",&"kick",&"perception",&"bolt",&"unlock",&"stand",&"sit",&"lie",&"gait",&"reverse",&"muscle",&"decoy",&"invisible",&"calm",&"burst",&"blade",&"remote_unlock",
	&"mouth",&"hands",&"eyes",&"mouth_blocked",&"hands_blocked",&"eyes_blocked",&"telekinesis",&"crouch",&"teleport",&"struggle",&"slip",&"untie",&"dazzle"]
const Spell := preload("res://player/spell.gd")
static var icons: Dictionary[StringName, AtlasTexture] = {}
const Style := preload("res://factory/interface_finish.gd")
const CommandHeight := preload("res://factory/playfield.gd").COMMAND_HEIGHT
const BodyFont := preload("res://factory/art/fonts/body.otf")
const Night := preload("res://factory/night_ui.gd")
const Surface := Color("#202940")
const Hover := Color("#344463")
const Selected := Color("#44374a")
const Blocked := Color("#171e31")
const Muted := Color("#ccd4eb")
const Disabled := Color("#a0aac4")
const Track := Color("#3d4867")
const Paper := Style.Paper
var button: Button
var glyph_cell := Rect2()
var weapon_icon: Texture2D
var ammunition := ""
var ammo_tint := Color.WHITE
var posture := false
var movement := false
var _lift := 0.0
var _hover: Tween
var recovery_left := 0.0
var recovery_fraction := 0.0
var _ready_light := 0.0
var _impact := 0.0
var _swing := 0.0

func strike() -> void:
	_swing = 1.0
	set_process(true)
	queue_redraw()

func hit() -> void:
	_impact = 1.0
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_swing = move_toward(_swing,0,delta/.16)
	_impact = move_toward(_impact,0,delta/.24)
	_ready_light = move_toward(_ready_light,0,delta/.35) if not button.disabled else 0.0
	set_process(_swing > 0 or _impact > 0 or _ready_light > 0)
	queue_redraw()

static func ready_glow(canvas: Control, light: float) -> void:
	var fade := light * light
	var area := Rect2(Vector2.ZERO,canvas.size).grow(-3)
	Night.wash(canvas,area,Color(Style.Mint,.25 * fade),Color(Style.Mint,0),true)
	canvas.draw_rect(area,Color(Style.Mint,.88 * fade),false,1.5,true)
	Style.spark(canvas,Vector2(canvas.size.x*.5,4),5*light,Color(Paper,light))

func show_recovery(left: float, duration: float) -> void:
	var fraction := clampf(left / duration, 0, 1) if left > 0 else 0.0
	if recovery_left == left and recovery_fraction == fraction: return
	if left > 0:
		_ready_light = 0.0
	elif recovery_left > 0 and duration > 0 and not button.disabled:
		_ready_light = 1.0
		set_process(true)
	recovery_left = left
	recovery_fraction = fraction
	queue_redraw()

# One underline follows each row's confirmed selection. Only its paint moves.
class SelectionLine extends Control:
	var _slide: Tween
	var _shift := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func follow(target: Button) -> void:
		var previous := get_parent() as Button
		if previous == target: return
		if _slide: _slide.kill()
		_shift = 0.0
		if previous:
			if is_visible_in_tree() and target.is_visible_in_tree():
				var delta := previous.position - target.position
				_shift = signf(delta.x if delta.x != 0 else delta.y)
			reparent(target, false)
		else:
			target.add_child(self)
		set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		offset_top = -6
		queue_redraw()
		if not is_zero_approx(_shift):
			_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_slide.tween_method(_move, _shift, 0.0, 0.17)

	func _move(shift: float) -> void:
		_shift = shift
		queue_redraw()

	func _draw() -> void:
		if _shift != 0.0:
			var h: float = get_parent().size.y
			Night.wash(self,Rect2(3,9-h,size.x-6,h-6),Color(Style.Gold,0),Color(Style.Gold,.34*absf(_shift)),true)
		var center := roundf(size.x * (0.5 + 0.24 * _shift))
		var reach := roundf(size.x * (0.40 - 0.22 * absf(_shift)))
		var peak := Color("#fff2c6")
		Style.spark(self,Vector2(center,2),5,peak)
		var end := Color(Style.Gold, 0.24)
		for side in [-1.0, 1.0]:
			var x: float = center + side * reach
			draw_polygon(PackedVector2Array([Vector2(center, 3), Vector2(x, 5), Vector2(x, 6), Vector2(center, 6)]),
				PackedColorArray([peak, end, end, Style.Gold]))

static func symbol_region(symbol: StringName) -> Rect2:
	var index := Glyphs.find(symbol)
	var edge := Symbols.get_width() / 5.0
	return Rect2((index % 5)*edge, floorf(index / 5.0)*edge, edge, edge)

static func symbol_texture(symbol: StringName) -> AtlasTexture:
	if not icons.has(symbol):
		var icon := AtlasTexture.new()
		icon.atlas = Symbols
		icon.region = symbol_region(symbol)
		icon.filter_clip = true
		icons[symbol] = icon
	return icons[symbol]

static func spell_texture(spell: Spell) -> AtlasTexture:
	if not spell.artwork: return symbol_texture(spell.symbol)
	var key := StringName(spell.id)
	if not icons.has(key):
		var icon := AtlasTexture.new()
		icon.atlas = spell.artwork
		icon.region = Rect2(Vector2.ZERO, icon.atlas.get_size())
		icons[key] = icon
	return icons[key]

static func footprints(canvas: CanvasItem, ink: Color) -> void:
	for side in [-1,1]:
		var offset := Vector2(side*9,-side*4)
		canvas.draw_circle(offset+Vector2(0,-5),6,ink,true,-1,true)
		canvas.draw_line(offset+Vector2(side,-4),offset+Vector2(0,7),ink,7.0,true)
		canvas.draw_circle(offset+Vector2(0,7),4.5,ink,true,-1,true)
		for i in 4:
			canvas.draw_circle(offset+Vector2(side*(i*4-5),-14+i*i*.45),2.2-i*.22,ink,true,-1,true)

static func pending_border(target: Button) -> ReferenceRect:
	var edge := ReferenceRect.new()
	edge.editor_only = false
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.border_color = Style.Mint
	edge.border_width = 2.0
	edge.hide()
	target.add_child(edge)
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return edge

# Shared dimensions keep a changing state from moving adjacent hit targets.
static func skin(target: Button, padding := 5, bottom := 0, base := Surface) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var selected: bool = state.contains("pressed")
		var over: bool = state.begins_with("hover")
		var fill := Selected if selected else (Hover if over else base)
		var rim := Style.Gold if selected else (Night.Violet if over else base.lightened(.14))
		var box := Style.box(Blocked if state == "disabled" else fill, rim, padding, 0, 6)
		if state == "disabled": box.border_color = Color("#292e48")
		box.content_margin_bottom = bottom
		if selected: box.border_width_bottom = 2
		target.add_theme_stylebox_override(state, box)
	target.add_theme_color_override("font_color", Paper)
	target.add_theme_color_override("font_pressed_color", Style.Gold)
	target.add_theme_color_override("font_hover_pressed_color", Style.Gold)
	target.add_theme_color_override("font_disabled_color", Disabled)
	target.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func keycap(c: CanvasItem, area: Rect2, ink: Color) -> void:
	var a := area.position
	var b := area.end
	c.draw_colored_polygon(PackedVector2Array([a,Vector2(b.x,a.y),b-Vector2(0,6),b-Vector2(6,0),Vector2(a.x,b.y)]),Color("#0b102898"))
	c.draw_polyline(PackedVector2Array([Vector2(a.x+2,b.y),b-Vector2(6,0),b-Vector2(0,6)]),Color(ink,.44),1,true)

# Trace the unready sector counterclockwise from twelve. Intersect the ray with
# the actual rectangle so the sweep keeps a constant angular speed on wide slots.
static func cooldown_sweep(canvas: CanvasItem, area: Rect2, remaining: float) -> void:
	if remaining <= 0: return
	var shade := Color("#05091cbf")
	if remaining >= 1:
		canvas.draw_rect(area, shade)
		return
	var center := area.get_center()
	var half := area.size * .5
	var angle := TAU * remaining
	var ray := Vector2.UP.rotated(-angle)
	var tip := center + ray / maxf(absf(ray.x) / half.x, absf(ray.y) / half.y)
	var start := center - Vector2(0,half.y)
	var corner := atan2(half.x,half.y)
	var stops := [corner, PI - corner, PI + corner, TAU - corner, TAU]
	var corners := [area.position, Vector2(area.position.x,area.end.y), area.end, Vector2(area.end.x,area.position.y), start]
	for i in stops.size():
		var last: bool = angle <= stops[i]
		var end: Vector2 = tip if last else corners[i]
		if start.distance_squared_to(end) > .0001:
			canvas.draw_colored_polygon(PackedVector2Array([center,start,end]),shade)
		if last: break
		start = end
	# Keep the lit edge inside the slot and out of the countdown's center.
	var trail := ray.rotated(-minf(.18,TAU-angle))
	var tail := center + trail / maxf(absf(trail.x) / half.x, absf(trail.y) / half.y)
	if tail.distance_squared_to(tip) > .01:
		var clear := Color(Style.Gold,0)
		canvas.draw_polygon(PackedVector2Array([center,tail,tip]),PackedColorArray([clear,clear,Color(Style.Gold,.46)]))
	canvas.draw_line(center.lerp(tip,.28),tip,Color("#fff2c899"),1.0,true)

static func countdown(canvas: Control, y: float, seconds: float) -> void:
	var digits := "%.1f" % (ceili(seconds * 10) * .1)
	var at := Vector2(0, y + 7)
	canvas.draw_string_outline(BodyFont,at,digits,HORIZONTAL_ALIGNMENT_CENTER,canvas.size.x,20,5,Color("#080b1e"))
	canvas.draw_string(BodyFont,at,digits,HORIZONTAL_ALIGNMENT_CENTER,canvas.size.x,20,Style.Gold)

# Keep the confirmed selection visible until the actor commits the change.
class ActionProgress extends Control:
	var value := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide()

	func mount(target: Button) -> void:
		target.add_child(self)
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func track(target: Button, fraction: float) -> void:
		if not target:
			hide()
			value = 0.0
			return
		if get_parent() != target:
			reparent(target,false)
			set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		show()
		if value != fraction:
			value = fraction
			queue_redraw()

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO,size).grow(-3)
		if not area.has_area(): return
		draw_rect(area,Color(Style.Mint,.58),false,1.4,true)
		var x := area.size.x * value
		if x <= 0: return
		Night.wash(self,Rect2(area.position,Vector2(x,area.size.y)),Color(Style.Mint,.05),Color(Style.Mint,.24))
		var end := Vector2(area.position.x+x,area.end.y-2)
		draw_line(Vector2(area.position.x,end.y),end,Style.Mint,4)
		draw_line(end,Vector2(end.x,area.position.y),Color(Style.Mint,.48),1,true)
		Style.spark(self,end,5,Paper)

static func mount_progress(target: Button, bar: ProgressBar) -> void:
	target.add_child(bar)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 3
	bar.offset_right = -3
	bar.offset_top = -5
	bar.offset_bottom = -2
	for part in ["background", "fill"]:
		var stripe := StyleBoxFlat.new()
		stripe.bg_color = Style.Mint if part == "fill" else Track
		bar.add_theme_stylebox_override(part, stripe)
	bar.hide()

func mount(target: Button, symbol: StringName, is_pose := false) -> void:
	set_process(false)
	button = target
	glyph_cell = symbol_region(symbol)
	movement = symbol == &"gait" or symbol == &"reverse"
	posture = is_pose and not movement
	name = "CommandArt"
	skin(button, 0, 0, Surface if is_pose else Color("#252d4c"))
	if posture:
		for state in ["pressed", "hover_pressed"]:
			var selected := button.get_theme_stylebox(state) as StyleBoxFlat
			selected.border_width_bottom = 0
	for state in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	button.clip_text = true
	button.custom_minimum_size = Vector2(76, 52) if is_pose else Vector2(68, CommandHeight)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(self)
	button.move_child(self, 0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.draw.connect(queue_redraw)
	if not is_pose:
		button.mouse_entered.connect(_raise.bind(1.0))
		button.mouse_exited.connect(_raise.bind(0.0))

func _raise(target: float) -> void:
	if _hover: _hover.kill()
	_hover = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hover.tween_method(_shift_icon, _lift, target, .15 if target else .10)

func _shift_icon(value: float) -> void:
	_lift = value
	queue_redraw()

func _draw() -> void:
	var parts := button.text.split("  ", false, 1)
	if parts.is_empty(): return
	var title := tr(parts[-1])
	var key := parts[0] if parts.size() > 1 else ""
	var selected := button.toggle_mode and button.button_pressed
	var text_ink := Style.Gold if selected else (Disabled if button.disabled else Paper)
	var key_ink := Style.Gold if selected else (Disabled if button.disabled else Muted)
	var tint := text_ink if posture else (Disabled if button.disabled else Color.WHITE)
	var edge := 46.0 if posture else 58.0
	var center := (size * 0.5).round()
	var key_pos := Vector2(7, 21)
	if selected and posture:
		Night.wash(self,Rect2(2,3,size.x-4,size.y-6),Color("#eaa95728"),Color("#ebad5a00"))
		Style.spark(self,Vector2(size.x-13,12),5,Style.Gold)
	if not posture and not movement:
		if _swing > 0:
			center += Vector2(3,-3)*_swing
			edge += 5*_swing
		var lift := _lift if not button.disabled and not key.is_empty() else 0.0
		var accent := Color(Style.Highlight,.20 if button.disabled else .50 + lift * .40)
		if key.is_empty(): center.y -= 10
		elif button.button_pressed: center.y += 2
		else: center.y -= roundf(4 * lift)
		for offset in [0.0, PI]:
			draw_arc(center,28,offset-.68,offset+.68,24,accent,1.2,true)

	# Gait and reverse are switches. Their current mode stays visible even without focus.
	if movement:
		edge = 34 if size.x >= 120 else 0
		var width := BodyFont.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var key_space := 0.0 if key.is_empty() else BodyFont.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 7
		var font_size := 20
		while width + edge + key_space > size.x - 4 and font_size > 13:
			font_size -= 1
			width = BodyFont.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var left := roundf((size.x - edge - width - key_space) * 0.5)
		key_pos = Vector2(left, center.y + 6)
		center.x = left + key_space + edge * 0.5
		draw_string(BodyFont, Vector2(center.x + edge * 0.5, center.y + roundf(font_size * .35)), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_ink)
	elif posture:
		if key.is_empty():
			center.x -= 22
			draw_string(BodyFont, Vector2(center.x + 26, center.y + 7), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, text_ink)
	if weapon_icon:
		var width := minf(size.x - 8,edge * 1.55)
		var pos := Vector2(center.x,size.y*.44 - _swing*3)
		draw_texture_rect(weapon_icon,Rect2(pos - Vector2(width*.5,width*.25),Vector2(width,width*.5)),false,tint)
		draw_string(BodyFont,Vector2(0,size.y-9),ammunition,HORIZONTAL_ALIGNMENT_CENTER,size.x,17,ammo_tint)
	elif edge > 0:
		draw_texture_rect_region(Symbols, Rect2((center - Vector2.ONE * edge * 0.5).round(), Vector2.ONE * edge), glyph_cell, tint)
	if recovery_left > 0:
		cooldown_sweep(self, Rect2(Vector2.ZERO,size).grow(-2), recovery_fraction)
		countdown(self, center.y, recovery_left)
	elif _ready_light > 0:
		ready_glow(self,_ready_light)
	if _impact > 0:
		var ink := Color(Style.Gold,_impact)
		for side: float in [-1.0,1.0]:
			var start := Vector2(center.x+side*(size.x*.5-10),center.y+side*13)
			Style.spark(self,start,7*_impact,ink)
			draw_line(start, start+Vector2(-side*11,side*7)*_impact,ink,2,true)
		draw_rect(Rect2(Vector2.ZERO,size).grow(-3),ink,false,1.8,true)
	if not posture and not movement and key.is_empty() and not weapon_icon:
		draw_string(BodyFont, Vector2(0, size.y - 11), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, text_ink)
	if not key.is_empty():
		if not movement:
			var span := BodyFont.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
			keycap(self, Rect2(2,2,span+10,24), key_ink)
		draw_string(BodyFont, key_pos, key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, key_ink)
