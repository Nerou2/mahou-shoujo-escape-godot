extends Node

const Mode := preload("res://modpanel/availability.gd")
const Bridge := preload("res://modpanel/actor_bridge.gd")
const Gear := preload("res://player/restraint.gd")
const Kind := Gear.Kind
const Upper := Gear.Upper
const Parts := preload("res://player/body_parts.gd")

const Palette := preload("res://modpanel/ui_skin.gd")
const ZONES := ["全部部位", "已穿戴", "头颈", "上肢", "全身", "腿足", "其他"]
const TRACKS := {"durability":"挣扎耐久", "slip_durability":"滑脱耐久"}
const WIDTHS := [114, 100, 82, 78, 164, 164, 64]

var host
var _enabled := false
var _idle: Label
var _content: VBoxContainer
var _filters := {}
var _zone := "全部部位"
var _count: Label
var _scroll: ScrollContainer
var _lines: VBoxContainer
var _empty: Label
var _rows := {}
var _names := {}
var _slot := &"eyes"
var _parts: Parts
var _refreshing := false
var _timer := 0.0
var _summary: Label
var _hint: Label
var _refills := {}
var _bars := {}
var _front: OptionButton
var _back: OptionButton
var _rope_grade: OptionButton
var _rope_status: Label
var _rope_remove: Button

func _choice(parent: Control, title: String, width: int) -> OptionButton:
	var box := OptionButton.new()
	box.fit_to_longest_item = false
	box.clip_text = true
	box.custom_minimum_size.x = width
	box.accessibility_name = title
	box.get_popup().max_size = Vector2i(0, 460)
	parent.add_child(box)
	return box

func _add_choice(box: OptionButton, title: String, data: Variant) -> void:
	box.add_item(title)
	box.set_item_metadata(box.item_count - 1, data)

func setup(owner_panel, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	host = owner_panel
	_idle = host.label(body, "进入游戏后可穿脱和调整拘束具。")
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content = VBoxContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 7)
	body.add_child(_content)
	_content.hide()
	var filters: HBoxContainer = host.row(_content)
	var group := ButtonGroup.new()
	for zone in ZONES:
		var button: Button = host.button(filters, zone, _filter.bind(zone))
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = zone == _zone
		_filters[zone] = button
	_count = Palette.tint(host.label(filters, ""), Palette.QUIET, 17)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.clip_text = true
	var head: HBoxContainer = host.row(_content)
	for title in ["部位", "拘束具类型", "等级", "锁定状态", "挣扎耐久", "滑脱耐久", "操作"]:
		var label := Palette.tint(host.label(head, title), Palette.MINT, 17)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layout(head)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 164
	_scroll.follow_focus = true
	_content.add_child(_scroll)
	# 表头的末列预留滚动条宽度，窗口缩放后也与数据列对齐。
	head.get_child(-1).custom_minimum_size.x += _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 5)
	_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_lines)
	_empty = host.label(_lines, "当前未穿戴任何拘束具。")
	_empty.hide()
	_details()
	_rope_editor()
	set_enabled(true)

func _layout(line: HBoxContainer) -> void:
	line.add_theme_constant_override("separation", 6)
	for col in WIDTHS.size():
		line.get_child(col).custom_minimum_size.x = WIDTHS[col]
	line.get_child(1).size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _details() -> void:
	var card: VBoxContainer = host.section(_content, "")
	card.add_theme_constant_override("separation", 4)
	var line: HBoxContainer = host.row(card)
	_summary = Palette.tint(host.label(line, ""), Palette.GOLD, 17)
	_summary.clip_text = true
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for track in TRACKS:
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(76, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(bar)
		_bars[track] = bar
		_refills[track] = host.button(line, "补满" + TRACKS[track], _refill.bind(track))
	_hint = Palette.tint(host.label(card, ""), Palette.QUIET, 17)

func _rope_editor() -> void:
	var line: HBoxContainer = host.row(_content)
	Palette.tint(host.label(line, "上身绳缚"), Palette.MINT, 17)
	_front = _choice(line, "前侧方式", 148)
	_back = _choice(line, "后侧方式", 148)
	_front.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rope_grade = _choice(line, "整套等级", 90)
	for title in Upper.FRONT_NAMES: _front.add_item(title)
	for title in Upper.BACK_NAMES: _back.add_item(title)
	for level in range(2, 5): _rope_grade.add_item("%d 级" % level, level)
	host.button(line, "穿上或替换整套", _rope.bind(true))
	_rope_remove = host.button(line, "脱下整套", _rope.bind(false))
	_rope_status = Palette.tint(host.label(_content, ""), Palette.QUIET, 17)

func _list_points() -> void:
	for region in Parts.REGIONS:
		for group in region.groups:
			for part in group.parts:
				for leaf in (part[2] if part.size() > 2 else [part]):
					var slot: StringName = leaf[0]
					var title: String = leaf[1]
					if slot in Gear.EGG_SLOTS: title = "跳蛋 " + title
					if slot in Gear.TAPE_SLOTS: title += "胶带"
					if slot == Gear.JACKET_WRIST: title = "手臂外层"
					if slot == Gear.PLUG_CORE: title = "口栓内件"
					if slot == Gear.SUIT_FRONT: title = "全身衣"
					_names[slot] = title
	_names[Gear.SUIT_BACK] = "全身衣后锁"
	_names[Upper.INNER_SHOULDERS[&"shoulder_left"]] = "左肩内层"
	_names[Upper.INNER_SHOULDERS[&"shoulder_right"]] = "右肩内层"
	for slot in _names: _make_row(slot)

func _region(slot: StringName) -> String:
	if slot in [Gear.JACKET_WRIST, Gear.SUIT_FRONT, Gear.SUIT_BACK] or slot in Parts.BAND_SITES: return "全身"
	if slot in [&"eyes", &"mouth", Gear.PLUG_CORE, Gear.MUZZLE, &"neck"]: return "头颈"
	if slot in Parts.ARM_COVERAGE or slot in Upper.SHOULDERS or slot in Upper.INNER_SHOULDERS.values(): return "上肢"
	if slot in Parts.LIMBS[1] or slot == &"footwear": return "腿足"
	return "其他"

func _make_row(slot: StringName) -> void:
	var line: HBoxContainer = host.row(_lines)
	var title: String = _names[slot]
	var point: Button = host.button(line, title, _select.bind(slot))
	point.toggle_mode = true
	var choice := _choice(line, title + "拘束具类型", 0)
	choice.item_selected.connect(_wear.bind(slot))
	var grade := _choice(line, title + "等级", 0)
	grade.item_selected.connect(_change_grade.bind(slot))
	var lock: Button = host.button(line, "", _toggle_lock.bind(slot))
	var row := {"line":line, "zone":_region(slot), "point":point, "choice":choice, "grade":grade,
			"lock":lock, "item":null, "catalog":[], "tracks":{}, "block":""}
	for track in TRACKS:
		var cell: HBoxContainer = host.row(line)
		cell.add_theme_constant_override("separation", 3)
		var input := SpinBox.new()
		input.step = 0.1
		input.min_value = 0.1
		input.accessibility_name = title + TRACKS[track]
		input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var edit := input.get_line_edit()
		edit.focus_exited.connect(input.apply)
		edit.focus_entered.connect(_select.bind(slot))
		input.value_changed.connect(_set_wear.bind(slot, track))
		cell.add_child(input)
		var cap := Palette.tint(host.label(cell, ""), Palette.QUIET, 17)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.tracks[track] = {"input":input, "cap":cap}
	row.remove = host.button(line, "脱下", _remove.bind(slot))
	for control in [point, choice, grade, lock, row.remove]:
		control.focus_entered.connect(_select.bind(slot))
	_layout(line)
	_rows[slot] = row

func set_enabled(value: bool) -> void:
	_enabled = value and Mode.allows_tools()
	if not _enabled:
		_clear()

func _clear() -> void:
	_parts = null
	_timer = 0
	for row in _rows.values():
		row.item = null
		row.catalog = []

func tick(delta: float, shown: bool) -> void:
	if not shown or not _enabled:
		_timer = 0
		return
	_timer -= delta
	if _timer > 0: return
	_timer = 0.15
	if _session(): _sync()

func _session() -> bool:
	if not _enabled: return false
	var api = Bridge.for_panel(host)
	var parts: Parts = api.body() if api else null
	_content.visible = parts != null
	_idle.visible = parts == null
	if not parts:
		if _parts != null: _clear()
		return false
	if not is_instance_valid(_parts) or parts != _parts:
		_clear()
		_parts = parts
		if _rows.is_empty(): _list_points()
	return true

func _valid(slot: StringName, required := true) -> bool:
	if not _session(): return false
	var item := _parts.binding_at(slot)
	if _rows[slot].item != item or (required and not item):
		_sync()
		host.note("装备已变化，请重新选择。")
		return false
	_slot = slot
	return true

func _filter(zone: String) -> void:
	_zone = zone
	_scroll.scroll_vertical = 0
	if _session(): _sync()

func _select(slot: StringName) -> void:
	if not _enabled or not is_instance_valid(_parts): return
	if _rows.has(_slot): _rows[_slot].point.set_pressed_no_signal(false)
	_slot = slot
	_rows[slot].point.set_pressed_no_signal(true)
	_show_details()

func _fill_choices(slot: StringName, choice: OptionButton) -> void:
	choice.clear()
	_add_choice(choice, "未穿戴", {})
	choice.set_item_disabled(0, true)
	var api = Bridge.for_panel(host)
	for option in api.equipment_options(slot):
		_add_choice(choice, option.name, option)
	if slot == &"thigh_root":
		_add_choice(choice, "腿环", {"kind":Kind.GARTER})
	if slot == Gear.WAND:
		for level in [3, 4]:
			_add_choice(choice, "震动棒 · %d 级" % level, {"kind":Kind.WAND, "level":level})
	if slot == Gear.INSERT:
		_add_choice(choice, "插入式震动棒", {"kind":Kind.INSERT_WAND})
	if slot == Gear.BEADS:
		for kind in Gear.PULL_KINDS:
			for level in Gear.BEAD_SIZES:
				_add_choice(choice, "%s · %d 级" % [Gear.TYPES[kind].name, level], {"kind":kind, "level":level})
	if slot in Gear.EGG_SITES:
		_add_choice(choice, "跳蛋 · 自动分配空位", {"kind":Kind.VIBRATION_EGG})
	if slot in Upper.ALL_SLOTS and _parts.can_set_sample_upper_piece(slot, true):
		_add_choice(choice, "补回此处的上身绳缚", {"kind":Kind.UPPER_ROPE})

func _sync() -> void:
	_refreshing = true
	var count := 0
	var first := &""
	var sites := 0
	for slot in _rows:
		var row: Dictionary = _rows[slot]
		var item := _parts.binding_at(slot)
		if item and slot != Gear.SUIT_BACK and (not item.gear or slot == item.gear.covered[0]): count += 1
		row.line.visible = _zone == ZONES[0] or _zone == row.zone or (_zone == ZONES[1] and item != null)
		if row.line.visible:
			if first == &"": first = slot
			sites += 1
		_update_row(slot, row, item)
	_empty.visible = sites == 0
	_count.text = "显示 %d 个部位　共穿戴 %d 件" % [sites, count]
	if first != &"" and not _rows[_slot].line.visible: _slot = first
	for slot in _rows:
		_rows[slot].point.set_pressed_no_signal(slot == _slot and sites > 0)
	_show_details()
	var rope := _parts.upper_rope
	_rope_remove.disabled = not rope
	_rope_status.text = "整套穿戴会替换相应部位的装备。"
	if rope:
		_rope_status.text = "当前为%s＋%s，%d 级。调整任一段的等级会同步整套。" % [Upper.FRONT_LABELS[rope.front], Upper.BACK_LABELS[rope.back], rope.grade]
	_refreshing = false

func _block(slot: StringName) -> String:
	if _parts.covered_by_suit(slot): return "请先脱下全身衣。"
	if _parts.covered_by_armbinder(slot): return "请先脱下%s。" % _parts.arm_cover_name()
	if _parts.covered_by_tape(slot): return "请先移除外层胶带。"
	if slot == &"toes" and _parts.is_worn(&"footwear"): return "请先脱下鞋履。"
	if _parts.blocked_by_chastity(slot): return "更换类型前请先脱下贞操带。"
	if slot in [Gear.BEADS, Gear.INSERT] and _parts.inner_cover():
		return "内层受到遮挡，脱下前请先移除%s。" % _parts.inner_cover().display_name
	return ""

func _can_choose(slot: StringName) -> bool:
	if _parts.blocked_by_chastity(slot) or _parts.covered_by_suit(slot): return false
	if slot == Gear.MUZZLE: return _parts.has_harness_gag() and not _parts.is_worn(slot)
	if slot in [Gear.WAND, Gear.SUIT_FRONT]: return not _parts.is_worn(slot)
	if slot in [Gear.BEADS, Gear.INSERT]: return true
	return not _parts.fitting_blocked(slot)

func _explain(slot: StringName, row: Dictionary) -> String:
	var item: Gear = row.item
	if row.block: return row.block
	if item:
		if item.upper_rope: return "修改等级会同步整套上身绳缚。可单独脱下本段，或在下方脱下整套。"
		if item.is_shackle and not item.has_hand_fastening: return "解锁会同时脱下这件拘束具。"
		if item.kind == Kind.LATEX_SUIT: return "前后锁可分别切换，脱下任一行都会移除整件全身衣。"
		if item.kind == Kind.JACKET: return "脱下拘束衣时会一并移除加固带。"
		if item.kind == Kind.MOUTH_PLUG: return "脱下口栓时会一并移除内件。"
		if item.kind in Gear.PULL_KINDS: return "此处只有挣扎耐久。替换类型前请先脱下。"
		if item.gear and item.gear.covered.size() > 1: return "同一件拘束具覆盖多个部位，修改后同步生效。"
		if item.kind in [Kind.WAND, Kind.INSERT_WAND, Kind.LATEX_SUIT_II]: return "替换类型前请先脱下。"
		if not _editable(item, "durability"): return "这件拘束具的耐久由游戏固定。"
		if not item.has_slip_track: return "这件拘束具没有滑脱耐久。"
		if not item.lockable: return "这件拘束具无法上锁。"
		return "编辑耐久后按回车或点击其他位置即可生效。"
	if slot in Gear.EGG_SLOTS: return "请在「后庭内」或「小穴内」添加，游戏会自动分配空位。"
	if slot == Gear.SUIT_BACK: return "请在「全身衣」一行穿戴带有后锁的全身衣。"
	if slot == Gear.PLUG_CORE: return "内件随口栓一起穿戴。"
	if slot == Gear.MUZZLE: return "穿戴口套需要先佩戴马具口球。"
	if slot == Upper.WRIST_SLOT: return "请先在下方穿上整套上身绳缚。"
	if slot in Upper.SHOULDERS or slot in Upper.INNER_SHOULDERS.values(): return "肩带随手臂外层或整套上身绳缚一起穿戴。"
	if slot in Parts.BAND_SITES: return "加固带随手臂外层一起穿戴。"
	if row.choice.disabled: return "请在主部位选择拘束具，关联部位将一同穿戴。"
	return "选择拘束具类型即可穿戴。"

func _update_row(slot: StringName, row: Dictionary, item: Gear) -> void:
	var changed: bool = row.item != item
	var choice: OptionButton = row.choice
	var grade: OptionButton = row.grade
	var lock: Button = row.lock
	var catalog := [_parts.primary_family, slot in Upper.ALL_SLOTS and _parts.can_set_sample_upper_piece(slot, true)]
	if changed or row.catalog != catalog:
		if choice.get_popup().visible: choice.get_popup().hide()
		if grade.get_popup().visible: grade.get_popup().hide()
		if row.catalog != catalog:
			_fill_choices(slot, choice)
			row.catalog = catalog
		grade.clear()
		if item:
			for level in _levels(item): grade.add_item("%d 级" % level, level)
		grade.disabled = grade.item_count == 0
		if grade.disabled:
			grade.add_item("%d 级" % item.level if item and item.level else "—")
		grade.tooltip_text = "等级固定" if item and grade.disabled else ""
	row.item = item
	row.block = _block(slot)
	var name_text := item.display_name if item else "未穿戴"
	if item and item.egg_site in Gear.EGG_SITES: name_text += " · " + Gear.EGG_SITES[item.egg_site]
	if choice.get_item_text(0) != name_text: choice.set_item_text(0, name_text)
	if choice.selected != 0: choice.select(0)
	choice.disabled = choice.item_count <= 1 or not _can_choose(slot)
	choice.tooltip_text = _explain(slot, row) if choice.disabled else name_text
	row.remove.disabled = not item or _parts.fitting_blocked(slot)
	row.remove.tooltip_text = row.block
	if item and not grade.disabled and grade.get_selected_id() != item.level:
		grade.select(grade.get_item_index(item.level))
	var locked := item != null and item.locked_at(slot)
	var hidden := _parts.covered_by_suit(slot) or _parts.covered_by_tape(slot)
	lock.disabled = not item or not item.lockable or (hidden if locked else _parts.covered_for_tools(slot))
	lock.text = "已锁" if locked else ("未锁" if item and item.lockable else "—")
	lock.add_theme_color_override("font_color", Palette.GOLD if locked else Palette.QUIET)
	lock.tooltip_text = "点击解锁" if locked else "点击上锁"
	if lock.disabled: lock.tooltip_text = row.block if row.block else "无法上锁"
	elif locked and item.is_shackle and not item.has_hand_fastening: lock.tooltip_text = "解锁并脱下"
	for track in TRACKS:
		var input: SpinBox = row.tracks[track].input
		var cap: Label = row.tracks[track].cap
		if changed and input.get_line_edit().has_focus():
			input.get_line_edit().release_focus()
		input.visible = item != null and _editable(item, track)
		cap.size_flags_horizontal = Control.SIZE_FILL if input.visible else Control.SIZE_EXPAND_FILL
		if input.visible:
			var maximum := _capacity(item, track)
			cap.text = "/ " + String.num(maximum, 1)
			if not input.get_line_edit().has_focus():
				input.max_value = maximum
				input.set_value_no_signal(item.get(track))
		else:
			cap.text = "固定" if item and (track == "durability" or item.has_slip_track) else "—"

func _show_details() -> void:
	var row: Dictionary = _rows[_slot]
	var item: Gear = row.item
	var status := "%s　·　%s" % [_names[_slot], row.choice.get_item_text(0)]
	if item:
		if item.wet_left > 0.0: status += "　湿紧 · 剩余 %d 秒" % ceili(item.wet_left)
		if item.level > 0: status += "　%d 级" % item.level
		if row.grade.disabled: status += "（固定）"
		if item.kind == Kind.LATEX_SUIT: status += "　" + ["未锁", "前锁", "后锁", "双锁"][item.suit_locks]
		elif item.lockable: status += "　" + row.lock.text
		else: status += "　不可上锁"
	if _empty.visible: status = "当前没有选中项"
	_summary.text = status
	_summary.tooltip_text = status
	_hint.text = "切换到其他分组即可穿戴。" if _empty.visible else _explain(_slot, row)
	for track in TRACKS:
		_refills[track].disabled = not item or not _editable(item, track)
		var bar: ProgressBar = _bars[track]
		bar.visible = not _refills[track].disabled
		if bar.visible:
			bar.max_value = _capacity(item, track)
			bar.value = item.get(track)
			bar.tooltip_text = "%s　%.1f / %.1f" % [TRACKS[track], bar.value, bar.max_value]

func _levels(item: Gear) -> Array:
	if Gear.K9_IDS.has(item.kind): return []
	if item.kind in Gear.MOUTH_KINDS or item.kind in Gear.JACKET_PARTS or item.is_tape: return []
	if item.kind in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II, Kind.MUZZLE, Kind.PLUG_CORE, Kind.INSERT_WAND]: return []
	if item.is_shackle and item.kind != Kind.CHASTITY_BELT: return []
	if item.kind in [Kind.BELL_RING, Kind.WAND]: return [3, 4]
	if item.kind == Kind.BLINDFOLD: return [1, 2, 3, 4, 5]
	return [2, 3, 4]

func _editable(item: Gear, track: String) -> bool:
	if item.is_shackle or (item.is_accessory and item.kind not in Gear.PULL_KINDS): return false
	if item.kind == Kind.LATEX_SUIT or (item.kind == Kind.LATEX_SUIT_II and not item.leaking): return false
	if track == "slip_durability" and not item.has_slip_track: return false
	return _capacity(item, track) >= 0.1

func _capacity(item: Gear, track: String) -> float:
	if track == "slip_durability": return item.slip_max_durability
	if item.leaking: return minf(item.max_durability, Gear.FITTED_RATIO * item.original_durability)
	return item.max_durability

func _result(ok: bool, success: String, failure := "此部位受遮挡或不满足穿戴条件，请先检查相关装备。") -> void:
	_sync()
	host.note(success if ok else failure)

func _wear(index: int, slot: StringName) -> void:
	if index <= 0 or not _valid(slot, false): return
	var choice: OptionButton = _rows[slot].choice
	if choice.disabled or index >= choice.item_count: return
	var option: Dictionary = choice.get_item_metadata(index)
	var ok := false
	var point := _slot
	match option.kind:
		Kind.GARTER: ok = _parts.wear_garter()
		Kind.UPPER_ROPE: ok = _parts.set_sample_upper_piece(point, true)
		Kind.WAND: ok = _parts.equip_wand(-1, option.level)
		Kind.INSERT_WAND: ok = _parts.equip_insert()
		Kind.BEADS, Kind.ANAL_HOOK: ok = _parts.equip_beads(option.level, false, option.kind)
		Kind.VIBRATION_EGG:
			point = _parts.equip_egg(point)
			ok = point != &""
		_:
			if point in Gear.CHEST_SLOTS and option.kind not in Gear.RINGS:
				point = _parts.chest_belt_slot()
			var api = Bridge.for_panel(host)
			ok = api.set_equipment(point, option.kind, true, option.advanced, option.dildo_gag)
	if ok: _slot = point
	_result(ok, "装备已穿上。", "该类型暂时无法穿戴，请先检查关联装备或脱下当前装备。")

func _remove(slot: StringName) -> void:
	if not _valid(slot): return
	var item: Gear = _rows[slot].item
	var point := Gear.SUIT_FRONT if slot == Gear.SUIT_BACK else slot
	var api = Bridge.for_panel(host)
	api.set_equipment(point, item.kind, false)
	# 移除外层后，同一部位可能会露出原先的内层。
	_result(_parts.binding_at(point) != item, "装备已脱下。", "请先脱下覆盖该部位的装备。")

func _toggle_lock(slot: StringName) -> void:
	if not _valid(slot) or _rows[slot].lock.disabled: return
	var item: Gear = _rows[slot].item
	var locked := item.locked_at(slot)
	var ok := _parts.unlock(slot) if locked else _parts.add_lock(slot)
	_result(ok, "已解锁。" if locked else "已上锁。")

func _change_grade(index: int, point: StringName) -> void:
	if not _valid(point): return
	var item: Gear = _rows[point].item
	var level: int = _rows[point].grade.get_item_id(index)
	if level not in _levels(item): return
	if item.upper_rope:
		item.upper_rope.grade = level
		for slot in _names:
			var piece := _parts.binding_at(slot)
			if piece and piece.upper_rope == item.upper_rope: piece._practice_level = level
	elif Gear.supports_advanced_belt(item.kind):
		item._practice_level = 0
		item.navy = level == 4
		item.advanced = level == 3
		if item.charm > Gear.charm_limit(level):
			item.charm = Gear.Charm.NONE
			item.charm_elapsed = 0
	else:
		item.navy = false
		item._practice_level = level
		if item.motor:
			var motor := item.motor
			var fraction := motor.charge / motor.capacity
			motor.capacity = Gear.Motor.new(level, motor.wand).capacity
			motor.charge = motor.capacity * fraction
		if _parts.active_gear.has(item):
			var effect = _parts.active_gear[item]
			if item.kind in Gear.PULL_KINDS: effect.base_pleasure = Gear.BEAD_SIZES[level].pulse
			if item.kind == Kind.BELL_RING: effect.base_pleasure = Gear.BELL_PULL[level]
	_parts._refresh_equipment()
	_result(item.level == level, "装备已调整为 %d 级。" % level)

func _refill(track: String) -> void:
	if not _valid(_slot): return
	_set_wear(_capacity(_rows[_slot].item, track), _slot, track)

func _set_wear(value: float, slot: StringName, track: String) -> void:
	if _refreshing or not is_finite(value) or not _valid(slot): return
	var item: Gear = _rows[slot].item
	if not _editable(item, track): return
	item.set(track, clampf(value, 0.1, _capacity(item, track)))
	_parts._finish_durability_change()
	_result(true, "耐久已更新。")

func _rope(wear: bool) -> void:
	if not _session(): return
	var ok := _parts.equip_upper_rope(_front.selected, _back.selected, _rope_grade.get_selected_id(), 1.0, true) if wear else _parts.remove_upper_rope()
	if ok and wear: _slot = &"shoulder_left"
	_result(ok, "整套绳缚已穿上。" if wear else "整套绳缚已脱下。", "请先脱下全身衣、拘束衣或单手套。")
