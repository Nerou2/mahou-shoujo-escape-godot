extends Label

const Style := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")
const SpellReadout := preload("res://factory/spell_readout.gd")
const Water := Color("#79ddff")
const KeySize := 26.0

var lens: Button
var _panel := Style.box(Color("#101929f7"), Style.Edge, 12, 7, 6)
var _cap := Style.box(Style.Mint, Color.TRANSPARENT, 0, 0, 4)
var _key := ""
var _key_width := KeySize
var _icon: Texture2D
var _detail := ""
var _counter_width := 0.0
var _tint := Style.Mint
var _alternate: bool
var _hot := false
var _hold := false
var _pocket := false
var _unlock: SpellReadout
var _unlock_cost := 0
var _mana := 0
var progress := -1.0:
	set(next):
		if progress != next:
			var changed_state := (progress >= 0.0) != (next >= 0.0)
			progress = next
			if _hold and changed_state: _highlight(_hot)
			queue_redraw()

func _init(alternate := false) -> void:
	_alternate = alternate
	_panel.shadow_size = 3
	_panel.shadow_offset = Vector2(0, 2)
	_panel.shadow_color = Color("#05091280")
	add_theme_stylebox_override("normal", _panel)
	add_theme_font_size_override("font_size", 18)
	add_theme_color_override("font_color", Style.Paper)
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_highlight.bind(true))
	mouse_exited.connect(_highlight.bind(false))
	hide()

func _highlight(active: bool) -> void:
	_hot = active
	var holding := _hold and progress >= 0.0
	_panel.border_color = _tint if holding or (active and mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND) else Style.Edge

func present_unlock(device: Device, spell: SpellReadout.Spell, readout: SpellReadout, actor: SpellReadout.Actor, target: Node2D) -> void:
	_unlock_cost = actor.unlock_cost(spell, &"", target)
	_mana = floori(actor.mana)
	var left := actor.cooldown_left(spell)
	var reason := actor.unlock_reason(_unlock_cost)
	var status := readout.parts_hint(spell) + "\n" + readout.summary_for(_unlock_cost)
	if left > 0: status += tr("\n冷却 ") + SpellReadout.seconds_label(ceili(left * 10) * .1)
	elif _unlock_cost < 0: status += "\n" + tr(reason)
	elif _mana < _unlock_cost: status += tr("\n魔力 %d") % _mana
	tooltip_text = status
	var span := 174 if readout.has_state else 124
	var ready := left <= 0 and reason.is_empty() and readout.method != SpellReadout.Spell.Method.NONE and not actor.busy_for_spell()
	present(device,spell.resource_name,false,ready,SpellReadout.Face.spell_texture(spell),status,Style.Highlight,span,false,false,readout)

func present(device: Device, action: String, hold := false, enabled := true,
		icon: Texture2D = null, detail := "", tint := Style.Mint, counter_width := 0.0, inspectable := false,
		pocket := false, unlock: SpellReadout = null) -> void:
	var key := device.interaction_key(_alternate) if enabled else ""
	var height := 46.0 if device.using_touch else 40.0
	if (not lens or lens.visible == inspectable) and text == action and key == _key and _icon == icon and tint == _tint \
			and _hold == hold and _pocket == pocket and _unlock == unlock and _counter_width == counter_width \
			and custom_minimum_size.y == height and enabled == (mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND):
		if _detail == detail: return
		# Keep the hit region fixed during absorption and cooldown.
		if counter_width > 0:
			_detail = detail
			accessibility_description = detail
			queue_redraw()
			return
	_hold = hold
	_pocket = pocket
	_unlock = unlock
	_key = key
	_icon = icon
	_detail = detail
	_counter_width = counter_width
	_tint = tint
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	_highlight(_hot)
	_cap.bg_color = tint
	_cap.set_corner_radius_all(13 if device.using_gamepad else 4)
	_key_width = maxf(KeySize, ceilf(get_theme_font("font").get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x) + 8)
	_panel.content_margin_left = 12 if key.is_empty() else _key_width + 17
	if hold: _panel.content_margin_left += 25 if key.is_empty() else (36 if _key_width > KeySize else 5)
	if icon: _panel.content_margin_left += 25
	_panel.content_margin_right = 12
	if lens:
		lens.visible = inspectable
		if inspectable: _panel.content_margin_right += lens.custom_minimum_size.x
	if not detail.is_empty():
		var suffix := counter_width if counter_width > 0 else ceilf(get_theme_font("font").get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)
		_panel.content_margin_right += suffix + 20
		if pocket: _panel.content_margin_right += 20
	custom_minimum_size.y = height
	text = action
	accessibility_name = device.interaction_hint(action,hold,_alternate) if enabled else action
	accessibility_description = tr("魔力 ") + detail if pocket else detail
	reset_size()
	queue_redraw()

# Reserve the key cap even when touch hides it, so the columns do not move.
func keyed_width() -> float:
	return get_combined_minimum_size().x + ((11.0 if _hold else KeySize + 5) if _key.is_empty() else 0.0)

func _draw() -> void:
	var face := get_theme_font("font")
	var mid := floorf(size.y * .5)
	if not _key.is_empty():
		var inset := 3 if _hold and _key_width == KeySize else 0
		var left := 7 if not _hold or inset else 43
		draw_style_box(_cap, Rect2(left,mid-13,_key_width,KeySize).grow(-inset))
		draw_string(face,Vector2(left,mid+6),_key,HORIZONTAL_ALIGNMENT_CENTER,_key_width,17,Style.Midnight)
	if _hold:
		var at := Vector2(20, mid)
		if _key.is_empty(): draw_circle(at,5,_tint,true,-1,true)
		draw_arc(at,16,-PI*.5,PI*1.5,36,Style.Rim,2.0,true)
		if progress<0:
			for i in 8:
				var start := TAU*i/8
				draw_arc(at,16,start,start+.48,6,Color(_tint,.72),2,true)
		else:
			var end_angle := TAU*clampf(progress,0,1)-PI*.5
			draw_arc(at,16,-PI*.5,end_angle,48,_tint,3,true)
			draw_circle(at+Vector2.from_angle(end_angle)*16,2.5,Color.WHITE,true,-1,true)
	if _icon:
		draw_texture_rect(_icon,Rect2(_panel.content_margin_left-26,mid-11,22,22),false)
	if not _detail.is_empty():
		var start := size.x - _panel.content_margin_right + 10
		draw_line(Vector2(start,mid-9),Vector2(start,mid+9),Style.Edge)
		var width := size.x - start - 22
		if lens and lens.visible: width -= lens.custom_minimum_size.x
		if _unlock:
			_unlock.draw_requirements(self,Vector2(start+42,mid),_mana,true,_unlock_cost)
		else:
			if _pocket:
				SpellReadout.Vital.mana_symbol(self,Vector2(start+19,mid),17,_tint)
			draw_string(face,Vector2(start+10,mid+6),_detail,HORIZONTAL_ALIGNMENT_RIGHT,width,16,_tint)
	if progress >= 0.0:
		var fraction := clampf(progress, 0, 1)
		var depth := 6 if _hold else 4
		var rail := Rect2(6, size.y - depth - 2, size.x - 12, depth)
		if _hold and fraction > 0:
			var end := 2 + (size.x-4)*fraction
			var faint := Color(_tint,.04)
			var glow := Color(_tint,.20)
			draw_polygon(PackedVector2Array([Vector2(2,2),Vector2(end,2),Vector2(end,size.y-2),Vector2(2,size.y-2)]),
				PackedColorArray([faint,glow,glow,faint]))
		draw_rect(rail, Style.Rim)
		rail.size.x *= fraction
		draw_rect(rail, _tint)
		if rail.size.x >= 2:
			draw_rect(Rect2(rail.end.x - 2, rail.position.y, 2, depth), Color.WHITE)
			if _hold:
				var at := Vector2(rail.end.x - 1, rail.get_center().y)
				draw_circle(at,7,Color(_tint,.22),true,-1,true)
				Style.spark(self,at,5,Color.WHITE)
