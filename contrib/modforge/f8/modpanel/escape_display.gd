extends PanelContainer

const Mode := preload("res://modpanel/availability.gd")
const PanelStyle := preload("res://modpanel/ui_skin.gd")
const FIELDS := {"damage":"MOD 伤害", "width":"判定区宽度", "hold":"保持时间"}
const FACTORS := {"base":"基础伤害", "attribute":"属性影响", "talent":"天赋", "rule":"受压条例", "restraint":"其他拘束"}
var _area := Rect2()
var _expanded := false
var _values := {}
var _factors := {}
var _breakdown: VBoxContainer
var _summary: BoxContainer
var _metrics_box: VBoxContainer
var _results: VBoxContainer
var _horizontal := false
var _summary_sizes: Dictionary[Label, int] = {}
var _short := false
var _toggle: Button
var _scroll: ScrollContainer
var _details: VBoxContainer
var _words := ""

func _init() -> void:
	if not Mode.allows_panel():
		hide()
		return
	theme = PanelStyle.theme()
	mouse_force_pass_scroll_events = false
	add_theme_stylebox_override("panel", PanelStyle.box(Color("#111d2af5"), PanelStyle.EDGE, 10, 10, 9))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	add_child(stack)
	_summary = BoxContainer.new()
	_summary.vertical = true
	_summary.add_theme_constant_override("separation", 5)
	stack.add_child(_summary)
	_metrics_box = VBoxContainer.new()
	_metrics_box.add_theme_constant_override("separation", 8)
	_summary.add_child(_metrics_box)
	var metrics := HBoxContainer.new()
	metrics.add_theme_constant_override("separation", 2)
	_metrics_box.add_child(metrics)
	for key: String in FIELDS:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 0)
		metrics.add_child(column)
		_label(column, FIELDS[key], PanelStyle.QUIET, 15, true)
		_values[key] = _label(column, "", PanelStyle.MINT, 19, true)
	_breakdown = VBoxContainer.new()
	_breakdown.add_theme_constant_override("separation", 1)
	_summary.add_child(_breakdown)
	for key: String in FACTORS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		_breakdown.add_child(line)
		var title := _label(line, FACTORS[key], PanelStyle.QUIET, 16)
		title.custom_minimum_size.x = 68
		var value := _label(line, "", PanelStyle.MINT if key == "base" else PanelStyle.PAPER, 16)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_factors[key] = value
	_results = VBoxContainer.new()
	_results.add_theme_constant_override("separation", 1)
	_summary.add_child(_results)
	_values.prediction = _label(_results, "", PanelStyle.PAPER, 17)
	_values.reason = _label(_results, "", Color("#ffac93"), 16)
	_values.actual = _label(_results, "", PanelStyle.GOLD, 17)
	for item: Label in stack.find_children("*", "Label", true, false):
		_summary_sizes[item] = item.get_theme_font_size("font_size")
	_toggle = Button.new()
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_toggle.pressed.connect(_toggle_details)
	_toggle.text = "展开计算过程"
	_toggle.custom_minimum_size.y = 35
	_summary.add_child(_toggle)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.mouse_force_pass_scroll_events = false
	_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_NONE
	_scroll.hide()
	stack.add_child(_scroll)
	_details = VBoxContainer.new()
	_scroll.add_child(_details)
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 9)
	minimum_size_changed.connect(_fit_size)

func _label(parent: Control, text: String, color: Color, points: int, center := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if center: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PanelStyle.tint(label, color, points)
	parent.add_child(label)
	return label

func fit(area: Rect2, horizontal := false) -> void:
	if not Mode.allows_panel(): return
	_area = area
	position = area.position
	if _horizontal != horizontal:
		_horizontal = horizontal
		_summary.vertical = not horizontal
		_summary.add_theme_constant_override("separation", 14 if horizontal else 5)
		# 横栏将三项参数、伤害来源与结算结果并排显示，只有详细算式参与滚动。
		_toggle.reparent(_metrics_box if horizontal else _summary, false)
		_metrics_box.size_flags_stretch_ratio = 30
		_breakdown.size_flags_stretch_ratio = 33
		_results.size_flags_stretch_ratio = 37
		for block in [_metrics_box, _breakdown, _results]:
			block.size_flags_horizontal = Control.SIZE_EXPAND_FILL if horizontal else Control.SIZE_FILL
			block.size_flags_vertical = Control.SIZE_SHRINK_CENTER if horizontal else Control.SIZE_FILL
	var short := area.size.y < (248 if horizontal else 500)
	if _short != short:
		_short = short
		for field: Label in _summary_sizes:
			var points := _summary_sizes[field]
			field.add_theme_font_size_override("font_size", maxi(14, points - 2) if short else points)
			field.add_theme_constant_override("line_spacing", 0 if short else 2)
		for key in ["width", "hold"]: _fit_metric(_values[key])
	_fit_size()

func _fit_metric(field: Label) -> void:
	var points := (14 if _short else 15) if field.text.length() > 8 else (17 if _short else 19)
	if field.get_theme_font_size("font_size") != points:
		field.add_theme_font_size_override("font_size", points)

func _fit_size() -> void:
	if not _area.has_area(): return
	size = Vector2(_area.size.x, _area.size.y if _expanded else get_combined_minimum_size().y)

func present(data: Dictionary) -> void:
	if not Mode.allows_panel(): return
	var factors: Dictionary = data.get("factors", {})
	_breakdown.visible = not factors.is_empty()
	for key: String in _factors:
		var factor: Label = _factors[key]
		var value: String = factors.get(key, "")
		if factor.text != value: factor.text = value
		factor.get_parent().visible = not value.is_empty()
	for key: String in _values:
		var field: Label = _values[key]
		var value: String = data.get(key, "")
		if key == "prediction" and value.begins_with("预计"): value = "下次" + value
		if key == "actual" and not value.is_empty(): value = "上次" + value
		if key == "width" and value.contains("/"):
			var widths := value.trim_suffix("%").split("/")
			value = "左 %s%%\n右 %s%%" % [widths[0], widths[1]]
		if field.text != value: field.text = value
		if key == "width" or key == "hold": _fit_metric(field)
		field.visible = not value.is_empty()
	var words := "\n".join(data.get("lines", PackedStringArray()))
	if words == _words: return
	_words = words
	# 每段第一行是标题。复用标签以便实时刷新时保留滚动位置。
	var groups := words.strip_edges().split("\n\n", false)
	for i in groups.size():
		if i == _details.get_child_count():
			var group := VBoxContainer.new()
			group.mouse_filter = Control.MOUSE_FILTER_IGNORE
			group.add_theme_constant_override("separation", 3)
			_details.add_child(group)
			_label(group, "", PanelStyle.MINT, 17)
			_label(group, "", PanelStyle.PAPER, 16).add_theme_constant_override("line_spacing", 4)
		var block := _details.get_child(i)
		block.show()
		var parts := groups[i].split("\n", true, 1)
		var heading: Label = block.get_child(0)
		var body: Label = block.get_child(1)
		heading.text = parts[0]
		body.visible = parts.size() > 1
		if body.visible: body.text = parts[1]
	for i in range(groups.size(), _details.get_child_count()): _details.get_child(i).hide()

func _toggle_details() -> void:
	_expanded = not _expanded
	_scroll.visible = _expanded
	_toggle.text = "收起计算过程" if _expanded else "展开计算过程"
	_fit_size()

func contains_point(global_point: Vector2) -> bool:
	return Mode.allows_panel() and is_visible_in_tree() and get_global_rect().has_point(global_point)
