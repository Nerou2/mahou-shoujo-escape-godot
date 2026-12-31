extends ColorRect

const Keys := preload("res://factory/key_bindings.gd")

signal closed
const Style := preload("res://factory/interface_finish.gd")
const Struggle := preload("res://player/balance_struggle.gd")
var heading := Style.label("", 29, Style.Paper, true)
var instructions := Style.label("", 20, Style.Paper)
var details := Style.label("", 16, Style.Quiet)
var controls := Style.label("", 16, Style.Highlight)
var back := Button.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#14192ce8")
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 494
	panel.add_theme_stylebox_override("panel", Style.window())
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	panel.add_child(stack)
	stack.add_child(heading)
	stack.add_child(HSeparator.new())
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions.add_theme_constant_override("line_spacing", 6)
	stack.add_child(instructions)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_constant_override("line_spacing", 4)
	stack.add_child(details)
	stack.add_child(controls)
	back.text = "返回操作"
	back.add_theme_font_size_override("font_size", 20)
	back.custom_minimum_size = Vector2(90, 42)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	stack.add_child(back)
	back.focus_next = NodePath(".")
	back.focus_previous = NodePath(".")
	back.pressed.connect(dismiss)
	hide()

func present(slip: bool, touch := false, full_round_only := false) -> void:
	heading.text = "滑脱操作" if slip else "挣扎操作"
	if slip:
		instructions.text = "按住亮起的一侧，让指针停在绿区，直到圆环填满。"
		details.text = "松手后指针回弹一半。按错方向或越过黄边，拘束具会收紧。紧勒缩窄绿区和黄边，灵巧则加宽。"
	else:
		instructions.text = "按住亮起的一侧，把滑块拉进绿区，等短条填满。最后一段同时按住两侧。"
		var damage := "绳索紧勒时，完成整轮才扣耐久。" if full_round_only else "每完成一段，拘束具扣一次耐久。"
		details.text = tr(damage) + "\n" + tr("紧勒缩窄绿区，灵巧加宽边缘。拉到底后继续按住，绿区会靠近滑块。同组拘束具合计满 %d 级后，绿区固定。") % Struggle.ZONE_STOP_LEVEL
	controls.text = tr("键盘 %s / %s　·　鼠标左 / 右键　·　手柄 LT / RT") % [Keys.label(&"move_west"),Keys.label(&"move_east")]
	controls.visible = not touch
	if touch:
		instructions.text = tr("按住亮起的一侧，或向亮起的方向滑动。") + "\n" + (tr("让指针停在绿区，等圆环填满。") if slip else tr("把滑块拉进绿区，等短条填满。最后一段用双指按住两侧。"))
	show()
	back.grab_focus()

func dismiss() -> void:
	hide()
	closed.emit()
