extends VBoxContainer

const Body := preload("res://player/body_parts.gd")
const Binding := Body.Binding
const Upper := Binding.Upper
const Style := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")

var body: Body
var front: Array[Button]
var back: Array[Button]
var grade: Array[Button]
var wear := Button.new()
var refit := Button.new()
var remove := Button.new()
var summary := Style.label("", 17, Style.Mint)
var pieces: Dictionary[StringName, CheckBox] = {}
var cuffs: CheckBox

func _init(actor_body: Body, labels: Dictionary, handcuffs: CheckBox) -> void:
	body = actor_body
	name = "上身绳缚"
	add_theme_constant_override("separation", 9)
	front = choices(self, "正面", Upper.FRONT_NAMES)
	back = choices(self, "背面", Upper.BACK_NAMES)
	var grades := []
	for index in Binding.BELT_GRADES.size():
		grades.append(tr("%d 级 · %s") % [index + 2, tr(Binding.BELT_GRADES[index])])
	grade = choices(self, "等级", grades)
	var actions := HBoxContainer.new()
	add_child(actions)
	wear.theme_type_variation = &"PrimaryAction"
	wear.pressed.connect(_wear)
	remove.text = "取下整套"
	remove.pressed.connect(body.remove_upper_rope)
	for button in [wear, remove]:
		_mount_button(actions, button)
	add_child(HSeparator.new())
	var status := HBoxContainer.new()
	add_child(status)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(summary)
	refit.text = "补回绳段"
	refit.tooltip_text = "按已穿戴的绑法和等级补回空位，保留其余装备和松紧"
	refit.pressed.connect(body.refit_upper_rope.bind(1.0, true))
	_mount_button(status, refit)
	refit.size_flags_horizontal = Control.SIZE_SHRINK_END
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)
	for slots in [Upper.FRONT_SLOTS, Upper.BACK_SLOTS]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		column.add_child(Style.label("正面" if slots == Upper.FRONT_SLOTS else "背面", 15, Style.Quiet))
		for slot: StringName in slots:
			var check := CheckBox.new()
			check.text = labels[slot]
			check.toggled.connect(_toggle_piece.bind(slot))
			pieces[slot] = check
			_mount_button(column, check)
	cuffs = handcuffs
	columns.get_child(1).add_child(cuffs)

static func _mount_button(row: Container, button: Button) -> void:
	button.custom_minimum_size.y = 36
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Device.bind_menu_accept(button)
	row.add_child(button)

static func choices(parent: Container, caption: String, options: Array) -> Array[Button]:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Style.label(caption, 16, Style.Quiet)
	label.custom_minimum_size.x = 54
	row.add_child(label)
	var group := ButtonGroup.new()
	var buttons: Array[Button] = []
	for option in options:
		var button := Button.new()
		button.text = option
		button.accessibility_name = caption + "　" + option
		button.theme_type_variation = &"BodySlot"
		button.toggle_mode = true
		button.button_group = group
		buttons.append(button)
		_mount_button(row, button)
	buttons[0].button_pressed = true
	return buttons

func _selected(options: Array[Button]) -> int:
	return options.find(options[0].button_group.get_pressed_button())

func _wear() -> void:
	body.equip_upper_rope(_selected(front), _selected(back), _selected(grade) + 2, 1.0, true)

func _toggle_piece(on: bool, slot: StringName) -> void:
	if not body.set_sample_upper_piece(slot, on):
		sync()

# Unapplied choices stay separate from the pieces of the currently worn set.
func sync(opening := false) -> void:
	var combo := body.upper_rope
	if opening and combo:
		front[combo.front].button_pressed = true
		back[combo.back].button_pressed = true
		grade[combo.grade - 2].button_pressed = true
	var suited := body.is_worn(Binding.SUIT_FRONT)
	wear.text = "替换整套" if combo else "穿戴整套"
	wear.disabled = not body.can_equip_upper_rope(_selected(back), true)
	var blocked := "先取下乳胶全身拘束衣" if suited else ("先取下" + body.arm_cover_name() if body.is_worn(&"armbinder") else "")
	wear.tooltip_text = blocked if blocked else "替换对应部位的装备，保留手铐"
	refit.disabled = not body.can_refit_upper_rope(false, true)
	remove.disabled = not blocked.is_empty() or not combo
	remove.tooltip_text = blocked if blocked else "胸绳一同取下，保留手铐和其他独立装备"
	var chest := body.binding_at(body.chest_belt_slot())
	var slots := Upper.slots_for(combo.back) if combo else []
	var count := 0
	for slot in pieces:
		var check := pieces[slot]
		var item := body.binding_at(Upper.INNER_SHOULDERS.get(slot,slot) if body.is_worn(&"armbinder") else slot)
		var worn := item != null and item.upper_rope != null
		if worn: count += 1
		check.set_pressed_no_signal(worn)
		check.disabled = not body.can_set_sample_upper_piece(slot, not worn)
		if blocked: check.tooltip_text = blocked
		elif worn and slot in Upper.CHEST_ANCHORS and chest and chest.is_chest_rope: check.tooltip_text = "取下这段绳和胸绳"
		elif worn: check.tooltip_text = "取下这处绳缚"
		elif slot not in slots: check.tooltip_text = "当前绑法不含此处" if combo else "先穿戴整套"
		elif check.disabled: check.tooltip_text = "先取下该部位的装备"
		else: check.tooltip_text = "补回这处绳缚"
		check.accessibility_description = check.tooltip_text
	if combo:
		summary.text = tr("已穿戴　%s＋%s　%d 级 · %s　%d / %d 段") % [tr(Upper.FRONT_LABELS[combo.front]),
				tr(Upper.BACK_LABELS[combo.back]), combo.grade, tr(Binding.BELT_GRADES[combo.grade - 2]), count, slots.size()]
	else:
		summary.text = "先取下乳胶全身拘束衣" if suited else "未穿戴上身绳缚"
