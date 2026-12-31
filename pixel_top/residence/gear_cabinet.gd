extends ColorRect

signal closed
const Keys := preload("res://factory/key_bindings.gd")
const Room := preload("res://pixel_top/residence/fitting_room.gd")
const B := Room.B
const Style := preload("res://factory/interface_finish.gd")
const Wood := preload("res://pixel_top/residence/cabinet_style.gd")
const Gear := preload("res://factory/gear_marks.gd")
const Portrait := preload("res://factory/portrait_panel.gd")
const Diagram := preload("res://factory/equipment_diagram.gd")
const Inspector := preload("res://factory/body_inspector.gd")
const Tabs := [Gear.Mark.HEAD,Gear.Mark.TORSO,Gear.Mark.LEGS,Gear.Mark.HEART]
const Tints := [Wood.Ink,Wood.Muted,Color("#38648c"),Color("#724484"),Color("#a03350"),Color("#985722")]
var actor
var fitting: Room
var portrait := Portrait.new()
var figure := Control.new()
var studio := preload("res://factory/exhibit_view.gd").new()
var rows := GridContainer.new()
var selected := &""
var rear := false
var groups := [[],[],[],[]]
var tabs: Array[Button] = []
var flip: Button
var accept: Button
var undo: Button
var reset: Button
var locks: Button
var status := Style.label("",20,Wood.Ink)
var title := Style.label("",21,Wood.Ink,true)
var detail := Style.label("",18,Wood.Muted)
var cursor := &""
var pins := {}
var quick_lock: Button
var choosing_mode := false

func _ready() -> void:
	var profile = actor.build.progress
	fitting = Room.new(actor.body,profile.cabinet())
	color = Wood.Shade
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),22)
	var panel := Panel.new()
	preload("res://factory/modal_fit.gd").center(self,panel,Vector2(1260,740))
	Wood.frame(panel,378,92,636)
	panel.draw.connect(func(): panel.draw_line(Vector2(808,116),Vector2(808,610),Wood.Edge))
	portrait.framed = false
	_place(panel,portrait,Rect2(22,29,336,610))
	var skin := Room.Options.home_skin
	if skin and Room.Options.Skins.owns(profile.archive,skin):
		portrait.set_home_outfit(load(Room.Options.Skins.LIST[skin].pose))
	flip = _button(panel,"",_turn,Rect2(156,660,64,54))
	_icon(flip,Gear.texture(Gear.Mark.TURN),"转身")
	_place(panel,Style.label("拘束具柜",Keys.fit_key(Style.Display,tr("拘束具柜"),147,32),Wood.Ink,true),Rect2(402,15,158,62))
	var count := tr("%d 款") % profile.cabinet().size()
	_place(panel,Style.label(count,Keys.fit_key(get_theme_default_font(),count,85,19),Wood.Muted),Rect2(565,17,90,60))
	var sites := fitting.choices.keys()
	for i in 4:
		for group in Room.Body.REGIONS[i].groups:
			for part in group.parts:
				for leaf in (part[2] if part.size()>2 else [part]):
					if leaf[0] in sites:
						groups[i].append(leaf[0])
						sites.erase(leaf[0])
		var tab := _button(panel,"",_group.bind(i),Rect2(658+i*76,18,67,56))
		_icon(tab,Gear.texture(Tabs[i]),Room.Body.REGIONS[i].name)
		tab.toggle_mode = true
		tabs.append(tab)
	groups[3].append_array(sites)
	for i in 4:
		tabs[i].disabled = groups[i].is_empty()
		if not selected and not tabs[i].disabled: selected = groups[i][0]
	locks = _button(panel,"上锁",_select.bind(&""),Rect2(978,18,116,56))
	_icon(locks,Style.LockIcon,"上锁")
	locks.toggle_mode = true
	_button(panel,"返回",_close,Rect2(1110,18,120,56))
	_place(panel,figure,Rect2(392,113,409,501))
	figure.draw.connect(_draw_map)
	figure.gui_input.connect(_touch_map)
	studio.compact = true
	_place(panel,studio,Rect2(830,115,400,212))
	studio.field.set_shader_parameter("cabinet",true)
	_place(panel,title,Rect2(830,334,398,37))
	_place(panel,detail,Rect2(830,373,396,31))
	quick_lock = _button(panel,"",_lock_selected,Rect2(1166,335,64,64))
	_icon(quick_lock,Style.LockIcon,"上锁")
	quick_lock.toggle_mode = true
	var scroll := preload("res://factory/touch_scroll.gd").new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(panel,scroll,Rect2(830,414,404,204))
	rows.columns = 4
	for axis in ["h_separation","v_separation"]: rows.add_theme_constant_override(axis,9)
	scroll.add_child(rows)
	_place(panel,status,Rect2(404,656,325,60))
	for label in [title,status,detail]: label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	undo = _button(panel,"撤回",_undo.bind(false),Rect2(742,656,117,60))
	reset = _button(panel,"重置",_undo.bind(true),Rect2(871,656,117,60))
	accept = _button(panel,"确认佩戴",_confirm,Rect2(1000,656,230,60),true)
	_refresh()
	Style.reveal(panel)

func _name_of(point: StringName) -> String:
	if point==Room.Upper.WRIST_SLOT: return tr("上身绳缚")
	if point in B.TAPE_HANDS: return tr("分缠胶带")
	if point==B.TAPE_OUTER: return tr("双手胶带")
	if point==B.SUIT_FRONT: return tr("全身")
	return tr(fitting.model.slot_names.get(point,"躯干"))

func _place(parent: Control, child: Control, rect: Rect2) -> void:
	parent.add_child(child)
	child.position = rect.position
	child.size = rect.size
	if child is Label: child.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _button(parent: Control, words: String, action: Callable, rect := Rect2(), primary := false) -> Button:
	var b := Button.new()
	b.text = words
	Wood.button(b,primary)
	_place(parent,b,rect)
	b.pressed.connect(action)
	return b

func _icon(b: Button, art: Texture2D, hint: String) -> void:
	b.icon = art
	b.expand_icon = true
	if b.text.is_empty(): b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width",34)
	b.tooltip_text = hint
	b.accessibility_name = hint

func _group(index: int) -> void:
	_select(groups[index][0])

func _select(point: StringName) -> void:
	selected = point
	rows.get_parent().scroll_vertical = 0
	_list_choices()

func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _map() -> void:
	_clear(figure)
	locks.button_pressed = selected.is_empty()
	for i in 4:
		tabs[i].button_pressed = selected in groups[i]
		if not tabs[i].button_pressed: continue
		var points: Array = groups[i].duplicate()
		points.sort_custom(func(a,b): return Diagram.pin(a,null).y<Diagram.pin(b,null).y)
		var count := ceili(points.size()*.5)
		var gap := minf(78.0,490.0/count)
		var mid := (Diagram.pin(points.front(),null).y+Diagram.pin(points.back(),null).y)*.835
		var center := clampf(mid,count*gap*.5,501-count*gap*.5)
		for j in points.size():
			var point: StringName = points[j]
			var y := center+(floorf(j*.5)-(count-1)*.5)*gap
			var b := _button(figure,_name_of(point),_select.bind(point),Rect2(4 if j%2==0 else 304,y-25,101,50))
			b.add_theme_font_size_override("font_size",Keys.fit_key(b.get_theme_font("font"),b.text,87,18))
			b.tooltip_text = b.text
			b.toggle_mode = true
			b.button_pressed = point==selected
			b.set_meta("point",point)
			if fitting.model.is_worn(point): b.add_theme_color_override("font_color",Wood.Active)
	figure.queue_redraw()

func _touch_map(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed): return
	var nearest := &""
	var radius := 26.0
	for point in pins:
		var distance: float = pins[point].distance_to(event.position)
		if distance<radius:
			nearest = point
			radius = distance
	if nearest:
		figure.accept_event()
		if selected: _select(nearest)
		else: _inspect(fitting.model.binding_at(nearest),nearest,"已锁" if fitting.model.binding_at(nearest).locked_at(nearest) else "")

func _draw_map() -> void:
	pins.clear()
	var frame := Diagram.outline(figure,Rect2(104,5,201,491),Wood.Muted,Color("#f1c7a6"))
	for point in fitting.model._worn:
		var item := fitting.model.binding_at(point)
		if item:
			var pos := frame*Diagram.pin(point,item)
			Diagram.mark(figure,pos,Wood.Brass if item.locked_at(point) else Wood.Active)
			if not selected and item.trait_of("lockable"): pins[point] = pos
	for b in figure.get_children():
		var point: StringName = b.get_meta("point")
		var left: bool = b.position.x<110
		var pos := Diagram.pin(point,null)
		if left: pos.x = 120-pos.x
		var target := frame*pos
		pins[point] = target
		var start: Vector2 = b.position+Vector2(b.size.x if left else 0,25)
		var tone := Wood.Brass if selected==point else (Wood.Active if fitting.model.is_worn(point) else Wood.Muted)
		figure.draw_polyline(PackedVector2Array([start,Vector2(start.x+(10 if left else -10),target.y),target]),Color(tone,1 if point==selected else .48),1.5,true)
		Diagram.mark(figure,target,tone)
	if not selected and cursor:
		var pos := frame*Diagram.pin(cursor,fitting.model.binding_at(cursor))
		figure.draw_arc(pos,17,0,TAU,36,Wood.Brass,2,true)

func _inspect(item: B, point: StringName, reason: String) -> void:
	cursor = point
	title.text = item.display_name
	var variant: String = "" if not item.charm else " · "+tr(B.CHARM_TEXT[item.charm]).get_slice(" · ",0)
	detail.text = _name_of(point)+variant+("　"+tr(reason) if reason else "")
	detail.tooltip_text = detail.text
	if not selected:
		quick_lock.visible = true
		quick_lock.disabled = not fitting.model.can_add_lock(point) or fitting.model.miracle_rank>0
		quick_lock.button_pressed = item.locked_at(point)
		title.size.x = 326
		detail.size.x = 326
	studio.visible = true
	var asset := Inspector.equipment_model(item.kind,item)
	if item.trait_of("sleeve"):
		var reinforced := item.trait_of("sleeve")>=2
		studio.show_armbinder(true,reinforced,reinforced,asset)
	else:
		studio.show_equipment(asset,item.kind,item.level,item.dildo_gag)
	figure.queue_redraw()

func _tile(item: B, point: StringName, reason: String, action: Callable, worn: bool) -> void:
	var b := _button(rows,"",action)
	b.custom_minimum_size = Vector2(89,91)
	b.disabled = not reason.is_empty()
	b.accessibility_name = _name_of(point)+" "+tr(item.display_name)+" "+tr(reason)
	b.tooltip_text = b.accessibility_name
	var mark := Gear.texture(Gear.ByKind[item.kind])
	var tint: Color = Tints[item.level]
	b.draw.connect(_draw_tile.bind(b,mark,item.level,tint,worn,item.locked_at(point)))
	if not selected:
		var site := Style.label(_name_of(point),15,Wood.Muted)
		site.add_theme_font_size_override("font_size",Keys.fit_key(get_theme_default_font(),site.text,85,15))
		site.mouse_filter = MOUSE_FILTER_IGNORE
		site.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(b,site,Rect2(0,60,89,28))
	b.mouse_entered.connect(_inspect.bind(item,point,reason))
	b.focus_entered.connect(_inspect.bind(item,point,reason))
	if rows.get_child_count()==1: _inspect(item,point,reason)

func _draw_tile(b: Button, art: Texture2D, level: int, tint: Color, worn: bool, locked: bool) -> void:
	var tone := tint if not b.disabled or worn else Color(tint,.35)
	b.draw_texture_rect(art,Rect2(16,9,56,56),false,tone)
	for i in (level if selected else 0):
		var p := Vector2(44+(i-(level-1)*.5)*12,76)
		b.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*4,p+Vector2.RIGHT*4,p+Vector2.DOWN*4,p+Vector2.LEFT*4]),tone)
	if locked: b.draw_texture_rect(Style.LockIcon,Rect2(63,4,22,22),false,Wood.Brass)
	elif worn: b.draw_circle(Vector2(76,12),5,Wood.Active)
	elif b.disabled: b.draw_line(Vector2(14,66),Vector2(75,10),Color(Wood.Muted,.6),2,true)

func _list_choices() -> void:
	choosing_mode = false
	undo.disabled = fitting.plan.is_empty()
	accept.disabled = undo.disabled
	detail.tooltip_text = ""
	_clear(rows)
	_map()
	var body := fitting.model
	var current := body.binding_at(_lock_site()) if selected else null
	quick_lock.visible = current!=null and current.trait_of("lockable")>0
	quick_lock.disabled = not body.can_add_lock(_lock_site()) or body.miracle_rank>0
	quick_lock.button_pressed = current!=null and current.locked_at(selected)
	title.size.x = 326 if quick_lock.visible else 398
	detail.size.x = title.size.x
	if selected:
		for entry in fitting.choices[selected]:
			var item := Room.Collection.make(entry)
			var worn: bool = current!=null and Room.Collection.pattern(selected,current)==entry
			_tile(current if worn else item,selected,"已佩戴" if worn else Room.reason(body,selected,entry),_try.bind(entry),worn)
		if current: _inspect(current,selected,"已锁" if current.locked_at(selected) else "已佩戴")
	else:
		cursor = &""
		var sites := body._worn.keys()
		if body.is_worn(B.SUIT_BACK) and B.SUIT_BACK not in sites: sites.append(B.SUIT_BACK)
		for point in sites:
			var item := body.binding_at(point)
			if not item or not item.trait_of("lockable"): continue
			if item.gear and item.gear.covered[0]!=point: continue
			var state := "已锁" if item.locked_at(point) else ""
			if not state and not body.can_add_lock(point): state = "外层遮挡"
			if body.miracle_rank: state = "变身中"
			_tile(item,point,state,_lock.bind(point),true)
		if not rows.get_child_count():
			studio.visible = false
			title.text = "柜子是空的" if fitting.choices.is_empty() else "暂无可上锁的装备"
			detail.text = "在家完整取下的装备会收进柜子。" if fitting.choices.is_empty() else ""

func _turn() -> void:
	rear = not rear
	_face()

func _face() -> void:
	flip.visible = portrait.active_back_slot(fitting.model)!=&""
	rear = rear and flip.visible
	portrait.show_facing(fitting.model,&"",Portrait.Facing.BACK if rear else Portrait.Facing.FRONT)

func _refresh() -> void:
	portrait.show_equipment(fitting.model)
	_face()
	_list_choices()
	reset.disabled = undo.disabled
	accept.text = "确认上锁" if not undo.disabled and fitting.plan.all(func(change): return not change.has("entry")) else "确认佩戴"
	status.text = ""
	status.tooltip_text = ""
	if not undo.disabled:
		var last := fitting.plan.back() as Dictionary
		status.text = (tr("试穿　")+tr(Room.Collection.make(last.entry).display_name)) if last.has("entry") else (_name_of(last.point)+tr("　待上锁"))
		if last.get("mode",-1) >= 0: status.text += " · "+tr(B.Motor.NAMES[last.mode])
		status.tooltip_text = status.text

func _try(entry: Dictionary) -> void:
	var item := Room.Collection.make(entry)
	if item.motor or item.shock:
		_choose_mode(entry,item)
	else:
		_fit(entry,-1)

func _choose_mode(entry: Dictionary, item: B) -> void:
	choosing_mode = true
	accept.disabled = true
	undo.disabled = true
	quick_lock.hide()
	_inspect(item,selected,"满电")
	_clear(rows)
	rows.get_parent().scroll_vertical = 0
	var panel := Control.new()
	panel.custom_minimum_size = Vector2(392,186)
	rows.add_child(panel)
	_place(panel,Style.label("选择档位",21,Wood.Ink,true),Rect2(0,0,242,48))
	_button(panel,"取消",_refresh,Rect2(296,0,96,48))
	for i in B.Motor.NAMES.size():
		var key := _button(panel,"",_fit.bind(entry,i),Rect2(i*100,61,92,106))
		var label := Style.label(B.Motor.NAMES[i],20,Wood.Ink,true)
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(key,label,Rect2(0,55,92,40))
		key.accessibility_name = tr(B.Motor.NAMES[i])
		key.draw.connect(_draw_mode.bind(key,i))

func _draw_mode(key: Button, mode: int) -> void:
	if mode == B.Motor.Mode.RANDOM:
		var wave := PackedVector2Array([Vector2(21,36),Vector2(31,36),Vector2(37,20),Vector2(46,49),Vector2(53,28),Vector2(59,36),Vector2(71,36)])
		key.draw_polyline(wave,Wood.Active,4,true)
		return
	for i in 3:
		var height := 13+i*10
		key.draw_rect(Rect2(26+i*15,49-height,10,height),Wood.Active if i <= mode else Color(Wood.Muted,.22))

func _fit(entry: Dictionary, mode: int) -> void:
	var ok := fitting.try_on(selected,entry,mode)
	_refresh()
	if not ok: status.text = "当前无法佩戴"

func _lock_site() -> StringName:
	if not selected: return cursor
	if selected==&"nipples" and fitting.model.is_worn(&"nipples_outer"): return &"nipples_outer"
	return selected

func _lock_selected() -> void:
	_lock(_lock_site())

func _lock(point: StringName) -> void:
	if not fitting.lock(point): return
	_refresh()
	if not selected: _inspect(fitting.model.binding_at(point),point,"已锁")

func _undo(all: bool) -> void:
	fitting.undo(all)
	_refresh()

func _confirm() -> void:
	if fitting.confirm(): _close()
	else: status.text = "装备已变化，请重新试穿"

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if choosing_mode: _refresh()
		else: _close()

func _close() -> void:
	closed.emit()
	queue_free()
