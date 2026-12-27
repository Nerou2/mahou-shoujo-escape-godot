extends ScrollContainer

const Mode := preload("res://modpanel/availability.gd")
const PanelStyle := preload("res://modpanel/ui_skin.gd")
const Editor := preload("res://modpanel/map_edit.gd")
const TYPES := ["player", "enemy", "item", "door", "box", "vent", "interact"]
const LABELS := ["自己", "敌人", "物品", "房门", "箱柜", "管道", "交互物", "探索区"]
const EDIT_LABELS := {"door":"开合与门锁", "counted":"开启统计", "searched":"搜空状态", "safe":"保险柜首开"}
signal changed()
signal focus_requested(at: Vector2)
signal edited()

var filters := {"facility":"", "survey":true}
var selected := ""
var tool := "browse"
var _host
var _stage
var _by_id := {}
var _rows: Array = []
var _overlap: Array = []
var _facilities: Array = []
var _preview := {}
var _buttons := {}
var _tabs: Array[Button] = []
var _body := VBoxContainer.new()
var _nav := HBoxContainer.new()
var _find := VBoxContainer.new()
var _detail := VBoxContainer.new()
var _survey := VBoxContainer.new()
var _review := VBoxContainer.new()
var _layers := GridContainer.new()
var _layer_actions := HBoxContainer.new()
var _selector := HBoxContainer.new()
var _category := OptionButton.new()
var _facility := OptionButton.new()
var _search := LineEdit.new()
var _list := ItemList.new()
var _count := Label.new()
var _all: Button
var _name := Label.new()
var _location := Label.new()
var _state := Label.new()
var _description := Label.new()
var _actions := VBoxContainer.new()
var _hook_row := HBoxContainer.new()
var _wear := SpinBox.new()
var _hook_id := ""
var _choices := {}
var _other: Button
var _move: Button
var _summary := Label.new()
var _confirm: Button

func setup(host) -> void:
	_host = host
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size.x = 330
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 7)
	add_child(_body)
	for panel in [_nav, _find, _detail, _survey, _review]:
		_body.add_child(panel)
		panel.add_theme_constant_override("separation", 6)
	for title in ["查找", "详情", "探索"]:
		var tab := _btn(_nav, title, _switch.bind(_tabs.size()))
		tab.toggle_mode = true
		_tabs.append(tab)
	_find.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_find.add_child(_layers)
	_layers.columns = 4
	for i in LABELS.size():
		var key: String = TYPES[i] if i < TYPES.size() else "survey"
		filters[key] = true
		var layer := _btn(_layers, LABELS[i], _toggle.bind(key))
		layer.toggle_mode = true
		layer.set_pressed_no_signal(true)
		layer.tooltip_text = "在地图上显示或隐藏" + LABELS[i] + "，对象列表仍可检索全部类型"
		_buttons[key] = layer
	_find.add_child(_layer_actions)
	_btn(_layer_actions, "全部显示", _show_everything)
	_btn(_layer_actions, "仅看当前类别", _only_category).tooltip_text = "先选择对象类型或选中一个对象。探索区保持当前设置。"
	_find.add_child(_selector)
	for menu in [_category, _facility]:
		menu.fit_to_longest_item = false
		menu.clip_text = true
		menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		menu.add_theme_font_size_override("font_size", 15)
		_selector.add_child(menu)
	_category.add_item("全部类型")
	for i in TYPES.size(): _category.add_item(LABELS[i])
	_category.item_selected.connect(_query_changed.unbind(1))
	_facility.add_item("全部交互物")
	_facility.get_popup().max_size = Vector2i(400, 370)
	_facility.get_popup().wrap_controls = false
	_facility.get_popup().visibility_changed.connect(_fit_facility_menu, CONNECT_DEFERRED)
	_facility.item_selected.connect(_filter_facility)
	_search.placeholder_text = "搜索名称、编号、状态或房间"
	_search.clear_button_enabled = true
	_search.text_changed.connect(_query_changed.unbind(1))
	_search.text_submitted.connect(_first_result.unbind(1))
	_find.add_child(_search)
	var status := _line(_find)
	_label(status, _count, PanelStyle.QUIET, 15)
	_all = _btn(status, "全部对象", _clear_query)
	_all.size_flags_horizontal = Control.SIZE_SHRINK_END
	_find.add_child(_list)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.custom_minimum_size.y = 124
	_list.auto_height = false
	_list.max_columns = 1
	_list.allow_reselect = true
	_list.add_theme_font_size_override("font_size", 16)
	_list.add_theme_constant_override("v_separation", 6)
	_list.item_clicked.connect(_result_clicked)
	_list.item_activated.connect(_select_result)
	_label(_detail, _name, PanelStyle.MINT, 19)
	_label(_detail, _location, PanelStyle.QUIET, 15)
	_label(_detail, _state, PanelStyle.GOLD)
	_detail.add_child(_actions)
	_actions.add_theme_constant_override("separation", 6)
	_btn(_actions, "定位所选对象", _locate)
	_other = _btn(_actions, "定位管道另一端", _partner)
	_move = _btn(_actions, "移动地面物品", _begin.bind("move"))
	_actions.add_child(_hook_row)
	_wear.custom_minimum_size.x = 108
	_wear.step = 0.1
	_wear.accessibility_name = "挂钩剩余耐久"
	_hook_row.add_child(_wear)
	_btn(_hook_row, "应用耐久", _change_hook.bind(false))
	_btn(_hook_row, "修满", _change_hook.bind(true))
	_hook_row.hide()
	for key: String in EDIT_LABELS:
		var row := _line(_actions)
		var caption := Label.new()
		_label(row, caption, PanelStyle.QUIET, 15)
		caption.text = EDIT_LABELS[key]
		caption.custom_minimum_size.x = 92
		caption.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var menu := OptionButton.new()
		menu.fit_to_longest_item = false
		menu.clip_text = true
		menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		menu.add_theme_font_size_override("font_size", 15)
		menu.item_selected.connect(_edit_option.bind(key))
		row.add_child(menu)
		_choices[key] = menu
	_label(_detail, _description, PanelStyle.PAPER)
	_host.label(_survey, "调整探索范围").add_theme_color_override("font_color", PanelStyle.MINT)
	_host.label(_survey, "选择操作后，在地图上拖动鼠标框选范围。确认后才会修改本局的探索记录。")
	_btn(_survey, "框选点亮", _begin.bind("reveal"))
	_btn(_survey, "框选清除", _begin.bind("erase"))
	_host.label(_survey, "清除后，角色所在位置和视野内的区域可能会再次显示。")
	_host.label(_review, "核对变更").add_theme_color_override("font_color", PanelStyle.GOLD)
	_label(_review, _summary, PanelStyle.PAPER)
	var decision := _line(_review)
	_btn(decision, "取消", cancel)
	_confirm = _btn(decision, "确认修改", _commit)
	reset()

func _btn(parent: Control, text: String, action: Callable) -> Button:
	var b: Button = _host.button(parent, text, action)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 16)
	return b

func _line(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row

func _label(parent: Control, target: Label, color: Color, points := 16) -> void:
	target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent is VBoxContainer: target.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(PanelStyle.tint(target, color, points))

func _switch(tab: int) -> void:
	_nav.visible = tab != 3
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == tab)
	_find.visible = tab == 0
	_detail.visible = tab == 1
	_survey.visible = tab == 2
	_review.visible = tab == 3
	scroll_vertical = 0
	if tab == 0: _populate()

func reset() -> void:
	_stage = null
	_rows = []
	_by_id = {}
	selected = ""
	tool = "browse"
	_preview = {}
	_overlap = []
	_search.clear()
	_category.select(0)
	_facility.select(0)
	filters.facility = ""
	_list.clear()
	_details()
	_switch(0)

func refresh(stage, data: Dictionary) -> void:
	if not Mode.allows_tools() or not is_instance_valid(stage):
		reset()
		return
	if not is_same(_stage, stage): reset()
	_stage = stage
	_by_id = data.get("by_id", {})
	_rows = data.get("rows", [])
	if not selected.is_empty() and not _by_id.has(selected):
		selected = ""
		if _review.visible and tool in ["move", "browse"]: cancel()
		_host.note("所选对象已离开地图")
		changed.emit()
	if _find.visible:
		_sync_facilities()
		_populate()
	if _detail.visible: _details()

func _sync_facilities() -> void:
	var kinds := {}
	for row: Dictionary in _rows:
		if row.category == "interact" and row.facility: kinds[row.facility] = true
	var options := kinds.keys()
	options.sort()
	if _facilities == options or _facility.get_popup().visible: return
	_facilities = options
	_facility.clear()
	_facility.add_item("全部交互物")
	for name: String in options: _facility.add_item(name)
	_facility.select(options.find(filters.facility) + 1)
	if _facility.selected == 0 and filters.facility:
		filters.facility = ""
		changed.emit()

func _toggle(key: String) -> void:
	filters[key] = _buttons[key].button_pressed
	changed.emit()

func _show_everything() -> void:
	for key: String in _buttons:
		filters[key] = true
		_buttons[key].set_pressed_no_signal(true)
	_clear_query()

func _only_category() -> void:
	var kind: String = ""
	if _category.selected > 0:
		kind = TYPES[_category.selected - 1]
	elif _by_id.has(selected):
		kind = _by_id[selected].category
	else:
		_host.note("请先在“全部类型”中选择类别，或选中一个对象后返回查找。")
		return
	if kind != "interact":
		filters.facility = ""
		_facility.select(0)
	for key: String in TYPES:
		filters[key] = key == kind
		_buttons[key].set_pressed_no_signal(key == kind)
	_category.select(TYPES.find(kind) + 1)
	_query_changed()
	changed.emit()

func _fit_facility_menu() -> void:
	var popup := _facility.get_popup()
	if not popup.visible: return
	var anchor := _facility.get_global_rect()
	popup.size = Vector2i(maxi(popup.size.x, ceili(anchor.size.x)), mini(16 + _facility.item_count * 38, 370))
	popup.position = Vector2i(anchor.end.x - popup.size.x, minf(anchor.end.y, get_viewport_rect().end.y - popup.size.y))

func _filter_facility(index: int) -> void:
	filters.facility = "" if index == 0 else _facilities[index - 1]
	_buttons.interact.set_pressed_no_signal(true)
	filters.interact = true
	_category.select(TYPES.find("interact") + 1 if index else 0)
	_query_changed()
	changed.emit()

func _query_changed() -> void:
	_overlap = []
	_list.deselect_all()
	_list.get_v_scroll_bar().value = 0
	_populate()

func _clear_query() -> void:
	_category.select(0)
	_facility.select(0)
	filters.facility = ""
	_search.clear()
	_query_changed()
	changed.emit()

func _populate() -> void:
	var nearby := not _overlap.is_empty()
	_layers.visible = not nearby
	_layer_actions.visible = not nearby
	_selector.visible = not nearby
	_search.visible = not nearby
	var kind: String = TYPES[_category.selected - 1] if _category.selected > 0 else ""
	var terms := _search.text.strip_edges().to_lower().split(" ", false)
	var index := 0
	for entry in (_overlap if nearby else _rows):
		var row: Dictionary = _by_id.get(entry, {}) if nearby else entry
		if row.is_empty(): continue
		if not nearby:
			if kind and row.category != kind: continue
			if filters.facility and row.category == "interact" and row.facility != filters.facility: continue
			if not terms.is_empty():
				var haystack: String = row.search.to_lower()
				var match_all := true
				for term in terms:
					if not haystack.contains(term):
						match_all = false
						break
				if not match_all: continue
		var caption: String = row.name + (" · " + row.state if row.state else "")
		if index >= _list.item_count: _list.add_item(caption)
		if _list.get_item_text(index) != caption: _list.set_item_text(index, caption)
		if _list.get_item_metadata(index) != row.id:
			_list.set_item_metadata(index, row.id)
			_list.set_item_custom_fg_color(index, row.color)
		var tip: String = caption + "\n" + row.room
		if _list.get_item_tooltip(index) != tip: _list.set_item_tooltip(index, tip)
		index += 1
	if _list.item_count != index: _list.item_count = index
	_count.text = ("此处有 %d 个对象" if nearby else "找到 %d 个对象") % index
	_all.visible = nearby or not terms.is_empty() or kind != "" or filters.facility != ""

func _result_clicked(index: int, _pos: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT: _select_result(index)

func _first_result() -> void:
	if _list.item_count: _select_result(0)

func _select_result(index: int) -> void:
	if _find.visible and index >= 0 and index < _list.item_count: _select(_list.get_item_metadata(index), true)

func inspect(ids: Array, _at: Vector2) -> void:
	if tool != "browse": return
	if _review.visible: cancel()
	_overlap = ids.filter(func(id): return _by_id.has(id))
	if _overlap.size() == 1:
		_select(_overlap.pop_front(), false)
		return
	selected = ""
	_details()
	_list.deselect_all()
	_list.get_v_scroll_bar().value = 0
	_switch(0)
	changed.emit()

func _select(id: String, locate: bool) -> void:
	if not _by_id.has(id): return
	selected = id
	var row: Dictionary = _by_id[id]
	filters[row.category] = true
	_buttons[row.category].set_pressed_no_signal(true)
	_details(true)
	_switch(1)
	changed.emit()
	if locate: _locate()

func _locate() -> void:
	if _by_id.has(selected): focus_requested.emit(_by_id[selected].pos)

func _partner() -> void:
	if _by_id.has(selected): _select(_by_id[selected].other_id, true)

func _details(fresh := false) -> void:
	var row: Dictionary = _by_id.get(selected, {})
	_actions.visible = not row.is_empty()
	if row.is_empty():
		_name.text = "尚未选择对象"
		_location.text = ""
		_state.text = ""
		_description.text = "点击地图上的标记，或从查找列表中选择对象。"
		return
	_name.text = row.name
	_name.add_theme_color_override("font_color", row.color)
	_location.text = "%s    X %.1f    Y %.1f" % [row.room, row.pos.x, row.pos.y]
	_state.text = row.state
	_description.text = row.detail
	_move.visible = row.ground
	_move.disabled = not row.settled
	_move.text = "移动地面物品" if row.settled else "物品落地后可移动"
	_other.visible = _by_id.has(row.other_id)
	if _other.visible: _other.text = "定位管道另一端" if row.category == "vent" else "定位另一端"
	var editable: bool = row.category in ["door", "box"] and _has_editor()
	_hook_row.visible = row.kind == "hook" and is_instance_valid(row.ref) and _has_editor()
	if _hook_row.visible and (fresh or _hook_id != selected):
		_hook_id = selected
		_wear.max_value = row.ref.CAPACITY[row.ref.quality]
		_wear.value = row.ref.remaining
	var options: Dictionary = Editor.options(_stage, row) if editable else {}
	var current: Dictionary = Editor.current(_stage, row) if editable else {}
	for key: String in _choices:
		var menu: OptionButton = _choices[key]
		if fresh or menu.item_count != options.get(key, []).size():
			if menu.get_popup().visible: menu.get_popup().hide()
			menu.clear()
			for value: String in options.get(key, []): menu.add_item(value)
		menu.get_parent().visible = menu.item_count > 0 and current.has(key)
		if menu.get_parent().visible and not menu.get_popup().visible: menu.select(current[key])

func _change_hook(full: bool) -> void:
	if not _has_editor() or selected != _hook_id: return
	var row: Dictionary = _by_id.get(selected, {})
	if row.get("kind") != "hook" or not is_instance_valid(row.ref) or not _stage.player.hook_sources.has(row.ref): return
	var hook = row.ref
	_wear.apply()
	var cap: float = hook.CAPACITY[hook.quality]
	var next := cap if full else clampf(_wear.value, 0.0, cap)
	if next == 0 and hook.remaining > 0:
		hook.release()
		if _stage.landmarks.tracked == hook: _stage.landmarks.toggle_tracking(hook)
		hook.remaining = 0.0
		hook.broken.emit()
	else:
		hook.remaining = next
	hook.queue_redraw()
	_stage.landmarks.changed.emit()
	_wear.value = next
	_host.note("挂钩耐久已调至 %.1f / %d。" % [next, cap])
	edited.emit()

func _has_editor() -> bool:
	return Mode.allows_tools() and is_instance_valid(_stage) and _stage.is_inside_tree() and get_tree().current_scene == _stage

func _begin(mode: String) -> void:
	if not _has_editor():
		_host.note("当前场景不能编辑")
		return
	tool = mode
	_preview = {}
	_confirm.disabled = true
	match mode:
		"move": _summary.text = "在地图上单击目标位置，预览「%s」的移动结果。" % _by_id[selected].name
		"reveal": _summary.text = "请在地图上拖出要点亮的区域。"
		"erase": _summary.text = "请在地图上拖出要清除探索记录的区域。"
	_switch(3)
	changed.emit()

func place(at: Vector2) -> void:
	if tool == "move": _review_change(tool, at)

func box(area: Rect2) -> void:
	if tool in ["reveal", "erase"]: _review_change(tool, area)

func _edit_option(index: int, mode: String) -> void:
	if _detail.visible and _by_id.has(selected):
		_review_change(mode, index if mode == "door" else bool(index))

func _review_change(mode: String, value: Variant) -> void:
	_preview = {}
	_confirm.disabled = true
	_switch(3)
	var row: Dictionary = {} if mode in ["reveal", "erase"] else _by_id.get(selected, {})
	if not _has_editor():
		_summary.text = "当前场景不能编辑。"
		return
	var info: Dictionary = Editor.preview(_stage, row, mode, value)
	if info.get("error", ""):
		_summary.text = info.error
		return
	_preview = {"mode":mode, "value":value, "summary":info.summary, "ref":row.get("ref"), "item":row.get("item"), "pos":row.get("pos")}
	if mode in EDIT_LABELS: _preview.before = Editor.current(_stage, row)
	_summary.text = info.summary
	_confirm.disabled = false

func _commit() -> void:
	if _preview.is_empty() or not _has_editor(): return
	var mode: String = _preview.mode
	var row: Dictionary = {}
	if mode not in ["reveal", "erase"]:
		row = _by_id.get(selected, {})
		if row.is_empty() or not is_instance_valid(_preview.ref) or not is_same(row.ref, _preview.ref):
			_abort("对象已变化，请重新选择")
			return
		if mode == "move" and (not _stage.pickups.has(row.ref) or not is_same(row.ref.item, _preview.item) or row.ref.global_position != _preview.pos):
			_abort("地面物品已变化，请重新选择")
			return
		if mode in EDIT_LABELS and Editor.current(_stage, row) != _preview.before:
			_abort("门或箱柜状态已变化，请返回详情重新选择")
			return
	var info: Dictionary = Editor.preview(_stage, row, mode, _preview.value)
	if info.get("error", ""):
		_abort(info.error)
		return
	if info.summary != _preview.summary:
		_review_change(mode, _preview.value)
		_host.note("内容已变化，请重新核对")
		return
	var result: String = Editor.commit(_stage, row, mode, _preview.value)
	if result:
		_abort(result)
		return
	cancel()
	edited.emit()
	_host.note("已应用地图修改")

func _abort(reason: String) -> void:
	_summary.text = reason
	_preview = {}
	_confirm.disabled = true

func cancel() -> void:
	if not _review.visible: return
	var survey := tool in ["reveal", "erase"]
	tool = "browse"
	_preview = {}
	_details()
	_switch(2 if survey else (1 if _by_id.has(selected) else 0))
	changed.emit()
