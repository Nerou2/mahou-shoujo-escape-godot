extends ColorRect

const Style := preload("res://factory/interface_finish.gd")
const Security := preload("res://factory/security.gd")
const TINT := [Style.Mint,Style.Highlight,Style.Gold,Color("#87cffa")]
var security: Security

func _ready() -> void:
	name = "SecurityTerminal"
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#0a1024ba")
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),18)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Style.window())
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	panel.add_child(column)
	var header := Style.print_header(column)
	var title := Style.label("安保终端",26,Style.Print,true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(Style.label(tr("警戒  %d") % security.encounter.alert.value,18,Style.Gold))
	var back := Button.new()
	back.text = "返回"
	back.custom_minimum_size = Vector2(82,42)
	back.pressed.connect(_close)
	header.add_child(back)
	column.add_child(Style.label("限选一项 · 收押后重置",16,Style.Quiet))
	var details := ["所有停机敌人","暂停旧工具间巡检",
		"警戒值" if security.reduction() else "警戒值已达下限","地图标出所有活动敌人"]
	var first: Button
	for i in Security.ACTIONS.size():
		var button := Button.new()
		button.name = "Command%d" % i
		button.custom_minimum_size = Vector2(488,56)
		button.disabled = i == Security.Command.RECORDS and security.reduction() == 0
		button.pressed.connect(_choose.bind(i))
		column.add_child(button)
		var tint: Color = TINT[i] if not button.disabled else Style.Quiet
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(row)
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		row.offset_left = 56
		row.offset_right = -18
		row.add_theme_constant_override("separation",20)
		row.add_child(Style.label(Security.ACTIONS[i],20,tint))
		var target := Style.label(details[i],16,Style.Quiet)
		target.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(target)
		var value := "−%d" % security.reduction() if i == Security.Command.RECORDS else tr("%d 秒") % Security.DURATIONS[i]
		row.add_child(Style.label("—" if button.disabled else value,20,tint))
		for label in row.get_children(): label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# A Button does not include its child row in its own minimum size.
		button.custom_minimum_size.x = maxf(488, row.get_combined_minimum_size().x + 56 + 18)
		button.accessibility_name = tr(Security.ACTIONS[i])+" · "+tr(details[i])+("" if button.disabled else " "+value)
		button.draw.connect(_symbol.bind(button,i,tint))
		if not first: first = button
	first.grab_focus()
	get_tree().paused = true

func _symbol(button: Button, id: int, ink: Color) -> void:
	var p := Vector2(28,button.size.y * 0.5)
	match id:
		Security.Command.MAINTENANCE:
			button.draw_arc(p,14,0,TAU,36,ink,2,true)
			for x in [-5,2]: button.draw_rect(Rect2(p+Vector2(x,-6),Vector2(3,12)),ink)
		Security.Command.INSPECTION:
			button.draw_arc(p,12,-PI*0.33,PI*1.4,36,ink,2,true)
			button.draw_polyline(PackedVector2Array([p+Vector2.UP*7,p,p+Vector2(6,3)]),ink,2,true)
			button.draw_line(p+Vector2(-10,11),p+Vector2(12,-12),ink,2,true)
		Security.Command.RECORDS:
			for j in 3: button.draw_rect(Rect2(p+Vector2(-12+6*j,6-5*j),Vector2(4,5+5*j)),ink)
			button.draw_polyline(PackedVector2Array([p+Vector2(10,-12),p+Vector2(10,6),p+Vector2(6,2),p+Vector2(10,6),p+Vector2(14,2)]),ink,2,true)
		Security.Command.TRACKING:
			for radius in [7,14]: button.draw_arc(p,radius,0,TAU,36,ink,1.5,true)
			button.draw_line(p,p+Vector2(9,-10),ink,2,true)
			button.draw_circle(p+Vector2(-7,5),3,ink)

func _choose(id: int) -> void:
	if security.execute(id): _close()

func _close() -> void:
	hide()
	get_tree().paused = false
	queue_free()

func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B,JOY_BUTTON_START])):
		get_viewport().set_input_as_handled()
		_close()
