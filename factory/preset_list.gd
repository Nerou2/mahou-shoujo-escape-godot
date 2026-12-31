extends Control

const Presets := preload("res://factory/preset_slots.gd")
const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Device := preload("res://factory/input_device.gd")
const Edge := Color("#394563")
const Soft := Color("#a7b5ce")
const Active := Color("#a9ecda")

signal applied(data: Dictionary)
var presets: Presets
var describe: Callable
var current: Dictionary
var can_save := true
var preset_rows: Array[Dictionary] = []
enum Edit { NONE, OVERWRITE, RENAME, DELETE }
var edit_slot := -1
var edit_action := Edit.NONE

func setup(storage: Presets, summary: Callable) -> void:
	presets = storage
	describe = summary
	for i in Presets.SLOTS.size(): _add_preset(i)

func refresh(snapshot: Dictionary, allow_save := true) -> void:
	current = snapshot
	can_save = allow_save
	_refresh_presets()

func cancel_edit() -> bool:
	if edit_slot < 0: return false
	var origin: Button = preset_rows[edit_slot].apply
	_refresh_presets()
	origin.grab_focus()
	return true

func place(node: Control, rect: Rect2, parent: Control) -> void:
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size

func button(text: String, rect: Rect2, action: Callable, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Device.bind_menu_accept(b)
	place(b,rect,parent)
	return b

func _add_preset(i: int) -> void:
	var row := Panel.new()
	place(row,Rect2(0,i*176,size.x,162),self)
	var title := Style.label("",25,Night.Violet)
	title.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place(title,Rect2(28,14,570,42),row)
	var requirement := Style.label("",18,Color("#ffb6a5"))
	requirement.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	place(requirement,Rect2(28,19,570,36),row)
	var field := LineEdit.new()
	field.max_length = Presets.NAME_LIMIT
	field.placeholder_text = tr("预设 %d")%(i+1)
	field.text_submitted.connect(func(_text): _save_preset(i))
	place(field,Rect2(22,10,576,48),row)
	var stats := Style.label("",20,Style.Paper)
	place(stats,Rect2(28,62,570,36),row)
	var names := Style.label("",18,Soft)
	names.mouse_filter = MOUSE_FILTER_PASS
	names.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place(names,Rect2(28,105,570,32),row)
	var apply := button("载入",Rect2(620,20,130,55),_apply_preset.bind(i),row)
	var save := button("保存",Rect2(762,20,130,55),_save_preset.bind(i),row)
	var rename := button("改名",Rect2(620,87,130,55),_edit_preset.bind(i,Edit.RENAME),row)
	var remove := button("删除",Rect2(762,87,130,55),_edit_preset.bind(i,Edit.DELETE),row)
	for b in [apply,save,rename,remove]: Night.action(b)
	remove.add_theme_color_override("font_color",Color("#ffab9c"))
	preset_rows.append({"panel":row,"title":title,"requirement":requirement,"field":field,"stats":stats,"names":names,
		"apply":apply,"save":save,"rename":rename,"remove":remove})

func _edit_preset(i: int, action: Edit) -> void:
	_refresh_presets(i,action)
	if action==Edit.RENAME:
		var field: LineEdit = preset_rows[i].field
		field.text = presets.entries[Presets.SLOTS[i]].get("name","")
		field.grab_focus()
		field.select_all()
	elif action==Edit.DELETE:
		preset_rows[i].apply.grab_focus()

func _refresh_presets(slot := -1, action := Edit.NONE) -> void:
	edit_slot = slot
	edit_action = action
	for i in preset_rows.size():
		var row := preset_rows[i]
		var data: Dictionary = presets.entries.get(Presets.SLOTS[i],{})
		var editing := i==slot
		var contents := data.duplicate()
		contents.erase("name")
		var same := contents==current
		row.panel.add_theme_stylebox_override("panel",Style.box(Color("#1c3541") if same else Color("#19233c"),Active if same else Edge,0,0,6))
		row.title.text = data.get("name",tr("预设 %d")%(i+1))
		row.field.visible = editing and action==Edit.RENAME
		row.title.visible = not row.field.visible
		row.rename.visible = not editing and not data.is_empty()
		row.remove.visible = row.rename.visible
		row.apply.accessibility_description = ""
		row.requirement.hide()
		row.title.size.x = 570
		row.apply.disabled = data.is_empty()
		row.apply.text = "取消" if editing else "载入"
		row.save.disabled = (same or not can_save) and not editing
		row.save.text = ["保存","确认覆盖","确定","确认删除"][action] if editing else ("已保存" if same else "保存")
		var tint := Color("#ffab9c") if action==Edit.DELETE else Night.Gold
		row.save.add_theme_color_override("font_color",tint if editing else Style.Paper)
		for b in [row.apply,row.save]: b.position.y = 53 if data.is_empty() else 20
		row.stats.text = "空栏"
		row.names.text = ""
		row.names.tooltip_text = ""
		for icon in row.names.get_children():
			icon.hide()
			icon.queue_free()
		if not data.is_empty():
			var blocked: String = describe.call(row,contents)
			if not editing and not blocked.is_empty():
				row.apply.disabled = true
				row.apply.accessibility_description = tr(blocked)
				row.requirement.text = tr(blocked)
				row.requirement.show()
				var span: float = row.requirement.get_minimum_size().x
				row.requirement.position.x = 598-span
				row.requirement.size.x = span
				row.title.size.x = 554-span

func _save_preset(i: int) -> void:
	var key: String = Presets.SLOTS[i]
	var row := preset_rows[i]
	var saved: bool
	match edit_action if edit_slot==i else Edit.NONE:
		Edit.RENAME: saved = presets.rename_slot(key,row.field.text)
		Edit.DELETE: saved = presets.delete_slot(key)
		_:
			if presets.entries.has(key) and edit_slot!=i:
				_edit_preset(i,Edit.OVERWRITE)
				return
			saved = presets.store(key,current)
	if not saved:
		for icon in row.names.get_children(): icon.hide()
		row.names.text = "保存失败"
		return
	_refresh_presets()
	(row.save if row.apply.disabled else row.apply).grab_focus()

func _apply_preset(i: int) -> void:
	if edit_slot==i:
		_refresh_presets()
		return
	var contents: Dictionary = presets.entries[Presets.SLOTS[i]].duplicate()
	contents.erase("name")
	applied.emit(contents)
