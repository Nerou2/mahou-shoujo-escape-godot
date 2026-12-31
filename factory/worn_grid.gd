extends Control

# The inspector supplies occupied sites, locks and reach. Layout never filters covered sites.
signal picked(slot: StringName)

const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Body := preload("res://player/body_parts.gd")
const Binding := Body.Binding
const Gear := preload("res://factory/gear_marks.gd")
const SiteMarks := preload("res://factory/site_marks.gd")
const GroupMarks := [Gear.Mark.HEAD, Gear.Mark.TORSO, Gear.Mark.LEGS, Gear.Mark.HEART]
const GroupColors := [Color("#a8caff"), Color("#bcb0f4"), Color("#8ddccf"), Color("#efb6cd")]
const Short := {
	Binding.SUIT_FRONT:"前拉链", Binding.SUIT_BACK:"后拉链",
	&"armbinder_upper_band":"臂带", &"armbinder_wrist_band":"腕带",
	&"mid_upper_arm":"上臂", &"above_elbow":"肘上", &"below_elbow":"肘下", &"mid_forearm":"小臂",
	&"mid_thigh":"大腿中", &"above_knee":"膝上", &"below_knee":"膝下", &"mid_calf":"小腿中",
	&"nipples_outer":"乳头外", &"wand":"震动棒", &"egg_1":"跳蛋1", &"egg_2":"跳蛋2", &"egg_3":"跳蛋3",
}
const Diagram := preload("res://factory/equipment_diagram.gd")
const Gutter := 30
const Gap := 4

var slots: Array[StringName] = []
var buttons: Dictionary[StringName,Button] = {}
var hint := Style.label("",16,Style.Paper)
var sheet: Control
var _groups: Array[Array] = []
var worn_count := 0
var _bands: Array[Rect2] = []
var _columns := 1
var expanded := false
var diagram_bounds := Rect2()
var selection_phase := 1.0
var _contact_marks: Dictionary[StringName, Vector2i]:
	get: return sheet.effects.contact_marks

func bind(inspector: Control) -> void:
	sheet = inspector
	hint.clip_text = true
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	for region in Body.REGIONS:
		_groups.append([])
		_bands.append(Rect2())
	resized.connect(_arrange)
	sheet.heights_changed.connect(refresh_hints)
	sheet.effects.contact_changed.connect(_mark_changed)
	sheet.selection_changed.connect(queue_redraw)
	sheet.body.durability_changed.connect(refresh_hints)

func _button(slot: StringName) -> Button:
	var button := Button.new()
	button.name = slot
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.draw.connect(_draw_slot.bind(button,slot))
	button.mouse_entered.connect(_preview.bind(slot))
	button.focus_entered.connect(_preview.bind(slot))
	button.mouse_exited.connect(_preview.bind(&""))
	button.focus_exited.connect(_preview.bind(&""))
	button.pressed.connect(picked.emit.bind(slot))
	add_child(button)
	return button

func icon_mode() -> bool:
	return not expanded and _columns > 1

func _preview(slot: StringName) -> void:
	hint.text = sheet.names_by_point[slot] if slot != &"" and icon_mode() else ""

func refresh() -> void:
	hint.text = ""
	slots.clear()
	worn_count = 0
	for group in _groups: group.clear()
	for slot: StringName in sheet.points:
		var item: Binding = sheet.displayed_binding(slot)
		if not item:
			if buttons.has(slot): buttons[slot].hide()
			continue
		if sheet.body.is_worn(slot): worn_count += 1
		var group := _groups[sheet.part_region[slot]]
		if slot in Binding.SUIT_ZIPS:
			group.insert(0 if slot == Binding.SUIT_FRONT else 1,slot)
		else:
			group.append(slot)
		if not buttons.has(slot): buttons[slot] = _button(slot)
		buttons[slot].accessibility_name = sheet.names_by_point[slot] + "　" + item.display_name
		buttons[slot].show()
	for group in _groups: slots.append_array(group)
	for i in slots.size(): move_child(buttons[slots[i]],i)
	_columns_for_load()
	_arrange()
	refresh_hints()

func set_expanded(value: bool) -> void:
	expanded = value
	hint.text = ""
	_columns_for_load()
	_arrange()

func _columns_for_load() -> void:
	# Stable while selecting. The action count never changes a shortcut's location.
	_columns = 1 if slots.size() <= (7 if expanded else 6) else 2
	if _rows(_columns) > (10 if expanded else 8): _columns = 3
	if not expanded and _rows(_columns) > 9: _columns = 4

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): refresh_hints()

func refresh_hints() -> void:
	for slot in slots:
		var row := buttons[slot]
		var part: String = sheet.names_by_point[slot]
		row.tooltip_text = tr(part) + "　" + tr(sheet.points[slot].tooltip_text)
		row.accessibility_description = sheet.points[slot].tooltip_text
		row.queue_redraw()

func _rows(columns: int) -> int:
	var count := 0
	for group in _groups:
		count += ceili(float(group.size()) / columns)
	return count

func _arrange() -> void:
	queue_redraw()
	if slots.is_empty() or size.x <= Gutter: return
	diagram_bounds = Rect2()
	if slots.size() <= (5 if expanded else 3) and size.y >= 220:
		_arrange_diagram()
		return
	var count := _rows(_columns)
	var bands := 0
	for group in _groups:
		if not group.is_empty(): bands += 1
	var gap := 3 if count >= 9 else Gap
	var cap := 82 if _columns == 1 else (76 if expanded else 58)
	var height := clampi(floori((size.y - gap*(count-1) - (bands-1)*4) / count), 1, cap)
	var y := 0
	for region in _groups.size():
		var group := _groups[region]
		if group.is_empty(): continue
		var top := y
		var start := 0
		for remaining in range(ceili(float(group.size())/_columns),0,-1):
			# Spread short final rows across the group instead of stretching a single icon.
			var length := ceili(float(group.size()-start)/remaining) if icon_mode() else mini(_columns,group.size()-start)
			var width := (size.x-Gutter+Gap) / length
			for column in length:
				var row := buttons[group[start+column]]
				var x := roundi(column*width)
				row.position = Vector2(Gutter+x,y)
				row.size = Vector2(roundi((column+1)*width)-x-Gap,height)
			start += length
			y += height+gap
		_bands[region] = Rect2(0,top,Gutter-5,y-top-gap)
		y += 4

func _pin(slot: StringName) -> Vector2:
	return Diagram.pin(slot, sheet.body.binding_at(slot))

func _arrange_diagram() -> void:
	var column := 164 if expanded else 114
	var height := mini(78 if expanded else 58,floori(size.y / slots.size()) - 8)
	var diagram_size := Vector2(column - 20, size.y - 32)
	diagram_bounds = Rect2(Vector2(1,16),diagram_size)
	var order := slots.duplicate()
	order.sort_custom(func(a,b): return _pin(a).y < _pin(b).y)
	var y := 4.0
	for i in order.size():
		var point: StringName = order[i]
		var ideal := size.y * _pin(point).y / 300 - height * .5
		y = clampf(roundf(ideal), y, size.y + 4 - (height + 8) * (order.size() - i))
		var row := buttons[point]
		row.position = Vector2(column,y)
		row.size = Vector2(size.x-column,height)
		y += height + 8

func _draw_diagram() -> void:
	var frame := Diagram.outline(self,diagram_bounds)
	for slot in slots:
		var point := frame * _pin(slot)
		var row := buttons[slot].get_rect()
		var edge := Vector2(row.position.x,row.get_center().y)
		var color: Color = Style.Gold if slot == sheet.selected else GroupColors[sheet.part_region[slot]]
		var elbow := edge.x - 14
		draw_polyline(PackedVector2Array([point,Vector2(elbow-8,point.y),Vector2(elbow,edge.y),edge]),Color(color,.65),1.4,true)
		Diagram.mark(self,point,color)
		draw_rect(Rect2(edge - Vector2(3,3),Vector2(6,6)),color)

func _get_tooltip(at_position: Vector2) -> String:
	if diagram_bounds.has_area(): return ""
	for i in _groups.size():
		if not _groups[i].is_empty() and _bands[i].has_point(at_position):
			return Body.REGIONS[i].name
	return ""

func _draw() -> void:
	var font := get_theme_default_font()
	if slots.is_empty():
		var center := (size * .5).round()
		draw_arc(center-Vector2(0,15),42,0,TAU,48,Style.Edge,1,true)
		draw_texture_rect(Gear.texture(Gear.Mark.BODY),Rect2(center-Vector2(28,43),Vector2(56,56)),false,Style.Quiet)
		draw_string(font,Vector2(0,center.y+58),tr("未穿戴装备"),HORIZONTAL_ALIGNMENT_CENTER,size.x,17,Style.Quiet)
		return
	if diagram_bounds.has_area():
		_draw_diagram()
		return
	for i in _groups.size():
		if _groups[i].is_empty(): continue
		var band := _bands[i]
		var hue: Color = GroupColors[i]
		draw_rect(band,Color(hue,.12))
		draw_rect(Rect2(band.position,Vector2(2,band.size.y)),Color(hue,.7))
		var mark := Rect2(2,roundf(band.get_center().y)-11,22,22)
		draw_texture_rect(Gear.texture(GroupMarks[i]),mark,false,hue)

func _mark_changed(slot: StringName) -> void:
	if buttons.has(slot): buttons[slot].queue_redraw()

func _draw_slot(row: Button, slot: StringName) -> void:
	var item: Binding = sheet.displayed_binding(slot)
	if not item: return
	var selected: bool = slot == sheet.selected
	var removable: bool = sheet.removable_points.get(slot,false)
	var reachable: bool = sheet.reachable_points.get(slot,false)
	var locked := item.locked_at(slot)
	var tint := Style.Gold if selected else (Style.Mint if removable else Style.Paper)
	var area := Rect2(Vector2.ZERO,row.size)
	var fill := Color("#534148") if selected else (Color("#21424c") if removable else Color("#232944"))
	if row.is_hovered() or row.has_focus(): fill = fill.lightened(.09)
	Night.wash(row,area,fill,fill.lerp(Night.Ink,.45))
	if item.tamper_tag: Style.tamper_marker(row)
	if selected:
		var x := row.size.x * selection_phase
		row.draw_rect(Rect2(0,0,3,row.size.y),Style.Gold)
		row.draw_rect(Rect2(0,row.size.y-2,x,2),Style.Gold)
		if selection_phase < 1.0:
			Style.spark(row,Vector2(x,row.size.y-2),4,Style.Gold)
	if _contact_marks.has(slot) and (icon_mode() or row.size.x < 210 or row.size.y < 56):
		var contact := _contact_marks[slot]
		var accent := Style.Mint if contact.y else Style.Gold
		var w := minf(36, row.size.x * .5)
		row.draw_rect(Rect2(5, 0, w, 3), accent)
		for i in maxi(contact.x,contact.y):
			row.draw_line(Vector2(8+5*i,6),Vector2(11+5*i,2),accent,2)
	if icon_mode():
		var status := locked or reachable
		var edge := minf(36,row.size.y-3)
		var center := (row.size*.5).round()
		if status:
			edge = minf(edge,(row.size.x-12)*.72)
			center.x -= 5
		SiteMarks.draw(row,slot,item,center,edge,GroupColors[sheet.part_region[slot]],sheet.body.prayer_pose())
		if status:
			var badge: Texture2D = Style.LockIcon if locked else sheet.CommandFace.symbol_texture(&"hands")
			var pos := Vector2(minf(row.size.x-16,center.x+edge*.5+3),2)
			row.draw_texture_rect(badge,Rect2(pos,Vector2(14,14)),false,Style.Gold if locked else Style.Mint)
		return
	var font := row.get_theme_default_font()
	if row.size.x >= 210 and row.size.y >= 56:
		_draw_card(row,slot,item,tint,locked,reachable)
		return
	var wide := row.size.x >= 210
	var part := tr(sheet.names_by_point[slot] if wide or (slot == Binding.SUIT_FRONT and sheet.body.sealed_suit) else Short.get(slot,sheet.names_by_point[slot]))
	var points := 18
	var status := locked or reachable
	var icon_size := 17
	var space := icon_size + 4 if status and not wide else 0
	var mid := floorf(row.size.y*.5)
	var text_width := font.get_string_size(part,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
	var available := row.size.x - space - (140 if wide else 48)
	if text_width > available:
		points = maxi(12, floori(points * available / text_width))
		text_width = font.get_string_size(part,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
	var edge := mini(32 if wide else 26, floori(row.size.y)-4)
	row.draw_texture_rect(Gear.texture(Gear.ByKind[item.kind]),Rect2(8,mid-floorf(edge*.5),edge,edge),false)
	var label_x := 47.0 if wide else 39.0
	var start := row.size.x-icon_size-7
	if status:
		var icon: Texture2D = Style.LockIcon if locked else sheet.CommandFace.symbol_texture(&"hands")
		var ink := tint if selected else (Style.Quiet if locked else Style.Mint)
		row.draw_texture_rect(icon,Rect2(start,mid-floorf(icon_size*.5),icon_size,icon_size),false,ink)
	row.draw_string(font,Vector2(label_x,mid+roundf(points*.36)),part,HORIZONTAL_ALIGNMENT_LEFT,available,points,tint)
	if not wide: return
	var room := start-label_x-text_width-10
	var item_title := tr(item.display_name)
	if (row.is_hovered() or row.has_focus()) and font.get_string_size(item_title,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x <= room:
		row.draw_string(font,Vector2(start-room-5,mid+5),item_title,HORIZONTAL_ALIGNMENT_RIGHT,room,14,Style.Quiet)
	elif item.level > 0:
		Gear.diamonds(row,Vector2(start-39,mid),item.level)

func _draw_card(row: Button, slot: StringName, item: Binding, tint: Color, locked: bool, reachable: bool) -> void:
	var mid := floorf(row.size.y*.5)
	var font := row.get_theme_default_font()
	var hue: Color = GroupColors[sheet.part_region[slot]]
	var edge := minf(row.size.y - 14,48)
	var icon := Rect2(8,mid-edge*.5,edge,edge)
	row.draw_rect(icon,Color(Style.Midnight,.56))
	row.draw_line(icon.position,icon.position+Vector2(10,0),Color(hue,.7))
	row.draw_line(icon.end-Vector2(10,0),icon.end,Color(hue,.7))
	row.draw_texture_rect(Gear.texture(Gear.ByKind[item.kind]),icon.grow(-3),false)
	var start := icon.end.x + 10
	var width := row.size.x - start - 10
	var part := tr(sheet.names_by_point[slot])
	var mark := 23 if locked or reachable else 0
	var part_size := 18
	while part_size > 12 and font.get_string_size(part,HORIZONTAL_ALIGNMENT_LEFT,-1,part_size).x > width-mark:
		part_size -= 1
	row.draw_string(font,Vector2(start,mid-3),part,HORIZONTAL_ALIGNMENT_LEFT,width-mark,part_size,tint)
	if item.level > 0 and font.get_string_size(part,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x <= width-mark-55:
		Gear.diamonds(row,Vector2(row.size.x-33-mark,mid-10),item.level)
	if locked or reachable:
		var status: Texture2D = Style.LockIcon if locked else sheet.CommandFace.symbol_texture(&"hands")
		row.draw_texture_rect(status,Rect2(row.size.x-28,mid-20,19,19),false,Style.Gold if locked else Style.Mint)
	var title := tr(item.display_name)
	if _contact_marks.has(slot):
		var bonus := _contact_marks[slot]
		var ink := Style.Mint if bonus.y else Style.Gold
		var badge := Rect2(row.size.x-58,mid+2,50,23)
		row.draw_rect(badge, Color(ink,.15))
		var symbol := sheet.CommandFace.symbol_texture(&"slip" if bonus.y else &"struggle") as Texture2D
		row.draw_texture_rect(symbol,Rect2(badge.position+Vector2(3,3),Vector2(17,17)),false,ink)
		row.draw_string(font,badge.position+Vector2(22,17),"+%d" % maxi(bonus.x,bonus.y),HORIZONTAL_ALIGNMENT_LEFT,28,15,ink)
		width -= 52
	var points := 16
	while points > 12 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x > width:
		points -= 1
	row.draw_string(font,Vector2(start,mid+19),title,HORIZONTAL_ALIGNMENT_LEFT,width,points,Style.Quiet)
