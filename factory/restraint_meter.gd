extends BoxContainer

const Binding := preload("res://player/restraint.gd")
const StageColors := [Color("#d48e83"), Color("#e5b576"), Color("#83bdca"), Color("#a4cf9b")]
const OilColor := Color("#89d5ce")

var show_in_qte: bool
var method: Binding.Method
var caption := Label.new()
var details := Label.new()
var drops := Control.new()
var rail := Control.new()
var fraction := 0.0
var capacity_fraction := 1.0
var stage := Binding.State.TIGHT
var oil_count := 0

func _init(way: Binding.Method, in_qte := false) -> void:
	method = way
	show_in_qte = in_qte
	vertical = in_qte
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_constant_override("separation", 3)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(heading)
	caption.text = "耐久" if way == Binding.Method.STRUGGLE else "滑脱进度"
	caption.add_theme_font_size_override("font_size", 20 if in_qte else 14)
	heading.add_child(caption)
	caption.visible = in_qte
	if not in_qte:
		var symbol := Control.new()
		symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		symbol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		symbol.custom_minimum_size = Vector2(23,20)
		symbol.draw.connect(_symbol.bind(symbol))
		heading.add_child(symbol)
	drops.custom_minimum_size = Vector2(30, 14)
	drops.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drops.draw.connect(_draw_drops)
	heading.add_child(drops)
	details.add_theme_font_size_override("font_size", 18 if in_qte else 12)
	details.add_theme_color_override("font_color", Color("#c8cfe4"))
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.clip_text = true
	rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rail.custom_minimum_size.y = 14 if in_qte else 33
	rail.draw.connect(_draw_rail)
	add_child(rail)
	if in_qte:
		heading.add_child(details)
	else:
		rail.add_child(details)
		details.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		details.visibility_changed.connect(rail.queue_redraw)
	for control: Control in [caption, details, drops, rail]:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.hide()
	mouse_entered.connect(_update_details)
	mouse_exited.connect(_update_details)
	focus_entered.connect(_update_details)
	focus_exited.connect(_update_details)
	visibility_changed.connect(_update_details)

func _symbol(icon: Control) -> void:
	var ink := Color("#c8d2e7")
	if method == Binding.Method.STRUGGLE:
		var outline := PackedVector2Array([Vector2(3,4),Vector2(11,1),Vector2(19,4),Vector2(18,12),Vector2(15,16),Vector2(11,19),Vector2(7,16),Vector2(4,12),Vector2(3,4)])
		icon.draw_polyline(outline,ink,1.8,true)
		icon.draw_line(Vector2(11,5),Vector2(11,14),ink,2,true)
	else:
		icon.draw_polyline(PackedVector2Array([Vector2(12,3),Vector2(3,3),Vector2(3,17),Vector2(12,17)]),ink,1.8,true)
		icon.draw_line(Vector2(7,10),Vector2(21,10),ink,1.8,true)
		icon.draw_polyline(PackedVector2Array([Vector2(16,5),Vector2(21,10),Vector2(16,15)]),ink,1.8,true)

func display(binding: Binding, removed := false) -> void:
	var initial := binding.initial_for(method)
	var remaining := binding.remaining_for(method)
	var capacity := binding.max_durability if method == Binding.Method.STRUGGLE else binding.slip_max_durability
	fraction = binding.state_ratio(method)
	capacity_fraction = capacity / initial
	stage = binding.state(method)
	oil_count = binding.oiled_slips if method == Binding.Method.SLIP else 0
	if show_in_qte:
		caption.text = "滑脱耐久" if method == Binding.Method.SLIP else "挣扎耐久"
		var state_label: String = tr(Binding.STATE_NAMES[stage]) + (tr(" · 已锁") if binding.has_lock else "")
		if removed:
			state_label = "已取下"
		details.text = "%s　%s / %s" % [tr(state_label), format_amount(remaining), format_amount(capacity)]
		tooltip_text = tr("初始耐久　%s") % format_amount(initial)
	elif method == Binding.Method.SLIP:
		fraction = binding.slip_progress()
		capacity_fraction = 1.0
		details.text = "%s　%s%%" % [tr(Binding.STATE_NAMES[stage]), format_amount(fraction * 100.0)]
		tooltip_text = "%s　%s / %s" % [tr(caption.text), format_amount(fraction * initial), format_amount(initial)]
		if remaining > initial:
			tooltip_text += tr("　额外紧勒 %s") % format_amount(remaining - initial)
	else:
		details.text = "%s　%s/%s" % [tr(Binding.STATE_NAMES[stage]), format_amount(remaining), format_amount(initial)]
		if capacity < initial:
			details.text += tr("　上限 %s") % format_amount(capacity)
		elif capacity > initial:
			details.text = tr("%s　%s/%s　初始 %s") % [tr(Binding.STATE_NAMES[stage]), format_amount(remaining), format_amount(capacity), format_amount(initial)]
		tooltip_text = tr(caption.text) + "　" + details.text
	if method == Binding.Method.SLIP and binding.slip_floor_ratio() > 0.0:
		tooltip_text += tr("　滑脱耐久 %s%% · 受加固带限制，最低 %s%%") % [format_amount(binding.state_ratio(method) * 100), format_amount(binding.slip_floor_ratio() * 100)]
	accessibility_name = caption.text
	accessibility_description = details.text + (tr("　润滑 %d 次") % oil_count if oil_count else "")
	drops.visible = oil_count > 0
	drops.queue_redraw()
	rail.queue_redraw()
	_update_details()

func _update_details() -> void:
	details.visible = is_visible_in_tree() and (show_in_qte or has_focus() or get_viewport().gui_get_hovered_control() == self)

static func format_amount(value: float) -> String:
	return String.num(value, 1).trim_suffix(".0")

func _draw_rail() -> void:
	var width := roundi(rail.size.x)
	if width <= 0:
		return
	var top := 2.0 if show_in_qte else (20.0 if details.visible else 12.0)
	var height := 9.0
	var bottom := top + height
	var cap := clampi(roundi(width * capacity_fraction), 0, width)
	var fill := clampi(roundi(width * fraction), 0, cap)
	rail.draw_rect(Rect2(0, top, width, height), Color("#171b2d"))
	if cap > 0:
		rail.draw_rect(Rect2(0, top, cap, height), Color("#405268"))
	if fill > 0:
		rail.draw_rect(Rect2(0, top, fill, height), StageColors[stage])
	for start in range(cap - int(height), width, 6):
		var left := maxi(cap, start)
		var right := mini(width, start + int(height))
		if left < right:
			rail.draw_line(Vector2(left, bottom - (left - start)), Vector2(right, bottom - (right - start)), Color("#38475b"), 1.0, true)
	for quarter in range(1, 4):
		var x := roundf(width * quarter / 4.0)
		rail.draw_rect(Rect2(x - 1, top, 2, height), Color("#172337"))
	if cap < width:
		rail.draw_rect(Rect2(clampi(cap - 1, 0, width - 1), top - 2, 2, height + 4), Color("#e4eaf0"))
	if fill == 0 and (show_in_qte or method == Binding.Method.STRUGGLE):
		rail.draw_rect(Rect2(0, top, 2, height), StageColors[stage])
	if capacity_fraction > 1.0:
		var extra_cap := clampf(capacity_fraction - 1.0, 0.0, 1.0)
		var extra_fill := clampf(fraction - 1.0, 0.0, extra_cap)
		rail.draw_rect(Rect2(0, bottom + 1, width * extra_cap, 2), Color("#66515a"))
		rail.draw_rect(Rect2(0, bottom + 1, width * extra_fill, 2), Color("#ffa989"))

func _draw_drops() -> void:
	for i in oil_count:
		var x := 2.0 + 10.0 * i
		drops.draw_colored_polygon(PackedVector2Array([
			Vector2(x + 3, 1), Vector2(x + 6.5, 7), Vector2(x + 6.3, 9.4),
			Vector2(x + 4.8, 11), Vector2(x + 1.5, 11), Vector2(x, 9.4), Vector2(x - 0.2, 7)
		]), OilColor)
