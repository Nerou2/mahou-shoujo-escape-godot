extends ColorRect

const Keys := preload("res://factory/key_bindings.gd")
const Options := preload("res://factory/display_options.gd")
const Terms := preload("res://factory/terms.gd")
const Presets := preload("res://factory/terms_presets.gd")
const PRESET_PAGE := -3
const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Device := preload("res://factory/input_device.gd")
const Art := preload("res://factory/talent_art.gd")
const Symbols := preload("res://factory/art/terms_tabs.svg")
const Edge := Color("#394563")
const Soft := Color("#a7b5ce")
const Active := Color("#a9ecda")
const LeftWidth := 916
const ListHeight := 520

signal back
signal confirmed
const Alert := preload("res://factory/alert_rules.gd")
var rules := Alert.new()
var opening_seed := 0
var preview: Button
var preview_area: Control
var security_score: Label
var build
var selected := {}
var viewing := false
var former := false
var catalogue := Terms.RULES
var alert := 0
var hardcore := false
var panel := Panel.new()
var list := preload("res://factory/touch_scroll.gd").new()
var rows := Control.new()
var summary := preload("res://factory/terms_rewards.gd").new()
var pack: Label
var cargo := []
var start: Button
var hard: Button
var review: Button
var clear: Button
var presets: Presets
var preset_button: Button
const PresetList := preload("res://factory/preset_list.gd")
var preset_list: PresetList
var preset_rows: Array[Dictionary]:
	get: return preset_list.preset_rows if preset_list else []
var edit_slot: int:
	get: return preset_list.edit_slot if preset_list else -1
var tabs: Array[Button] = []
var levels: Array[Button] = []
var group := 0
var last_group := 0
var options := {}

func place(node: Control, rect: Rect2, parent := panel as Control) -> void:
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size

func button(text: String, rect: Rect2, action: Callable, parent := panel as Control) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Device.bind_menu_accept(b)
	place(b,rect,parent)
	return b

func _choice(b: Button, accent: Color, points: int, read_only: bool) -> void:
	b.toggle_mode = true
	b.add_theme_font_size_override("font_size",points)
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		var chosen := state in ["pressed","hover_pressed"]
		var hover := state in ["hover","hover_pressed"]
		var fill := accent if chosen else Color("#23304b")
		var border := accent if chosen or hover else Color("#465472")
		var ink := Style.Ink if chosen else Style.Paper
		if state=="disabled":
			fill = Color("#141d31")
			border = Color("#2d3951")
			ink = Color("#7d8ba5")
		var skin := Style.box(fill.lightened(.08) if hover else fill,border,2,1,6)
		if chosen:
			skin.border_width_bottom = 3
			skin.border_color = accent.darkened(.25)
		b.add_theme_stylebox_override(state,skin)
		b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",ink)
	var focus := Style.box(Color.TRANSPARENT,Night.Violet,0,0,6)
	focus.draw_center = false
	focus.set_expand_margin_all(2)
	b.add_theme_stylebox_override("focus",focus)
	if read_only:
		b.mouse_filter = MOUSE_FILTER_IGNORE
		b.focus_mode = FOCUS_NONE

func _ready() -> void:
	name = "TermsMenu"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#070b1af5")
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),19)
	preload("res://factory/modal_fit.gd").center(self, panel, Vector2(1360,850))
	panel.add_theme_stylebox_override("panel",Style.box(Color("#11192e"),Night.Rim,0,0,11))
	panel.draw.connect(_frame)
	place(Style.label("特别收押条例",34,Night.Gold,true),Rect2(96,15,350,62))
	security_score=Style.label("",18,Night.Gold)
	security_score.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	place(security_score,Rect2(356,20,190,56))
	if not viewing:
		preview=button("初始装备",Rect2(550,21,182,52),func(): page(last_group if group==-2 else -2))
		_choice(preview,Active,20,false)
	review = button("",Rect2(746,21,198,52),func(): page(last_group if group==-1 else -1))
	_choice(review,Night.Violet,20,false)
	hard = button("",Rect2(968,21,364,52),_toggle_hard)
	hard.name = "Hard"
	_choice(hard,Color("#ffab9c"),20,viewing)
	hard.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hard.draw.connect(_hard_switch)
	var alert_label := Style.label("初始警戒",21,Style.Paper)
	place(alert_label,Rect2(30,90,108,55))
	alert_label.add_theme_font_size_override("font_size",Keys.fit_key(alert_label.get_theme_font("font"),tr(alert_label.text),102,21))
	for i in 11:
		var level := button(str(i*10),Rect2(142+i*73,92,70,49),set_alert.bind(i*10))
		_choice(level,Night.Gold,21,viewing)
		levels.append(level)
	for i in Terms.GROUPS.size():
		var tab := button(Terms.GROUPS[i],Rect2(28+i*114.6,163,113,54),page.bind(i))
		tab.toggle_mode = true
		tab.icon = AtlasTexture.new()
		tab.icon.atlas = Symbols
		tab.icon.region = Rect2(i*64,0,64,64)
		tab.add_theme_font_size_override("font_size",16)
		tab.add_theme_constant_override("icon_max_width",18)
		tab.add_theme_constant_override("h_separation",3)
		for state: String in ["normal","hover","pressed","hover_pressed"]:
			var on := state in ["pressed","hover_pressed"]
			var skin := Style.box(Color("#302e51") if on else Color("#1b253f"),Night.Violet if on else Edge,10,1,2)
			skin.set_border_width_all(0)
			skin.border_width_bottom = 3 if on else 1
			if state.begins_with("hover"): skin.bg_color = skin.bg_color.lightened(.09)
			tab.add_theme_stylebox_override(state,skin)
		tab.add_theme_color_override("font_pressed_color",Night.Violet)
		tabs.append(tab)
	place(list,Rect2(28,230,LeftWidth,ListHeight))
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus = true
	list.add_child(rows)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	place(summary,Rect2(968,92,364,658))
	if not viewing:
		Night.action(button("返回家中",Rect2(28,772,164,56),cancel))
		preset_button = button("条例预设",Rect2(210,772,232,56),func(): page(last_group if group==PRESET_PAGE else PRESET_PAGE))
		_choice(preset_button,Night.Violet,20,false)
		clear = button("清空条例",Rect2(782,772,162,56),_clear)
		Night.action(clear)
		pack = Style.label("",19,Style.Print)
		pack.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pack.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		place(pack,Rect2(460,772,304,56))
	else:
		place(Style.label("本局条例",21,Active),Rect2(30,772,400,56))
	start = button("返回暂停菜单" if viewing else "开始游戏",Rect2(968,772,364,56),cancel if viewing else accept)
	start.add_theme_font_size_override("font_size",23)
	Night.action(start,true)
	rules.value=alert
	former = viewing and Terms.old_run()
	if former:
		catalogue = Terms.RULES.merged(Terms.FORMER,true)
		for key in Terms.ADDED: catalogue.erase(key)
	if not viewing:
		rules.configure_departure(build,opening_seed)
		if not Options.k9_enabled: selected.erase(Terms.K9Terms.KEY)
		if not Options.shock_collar_enabled: selected.erase("shock_detection")
		rules.prune(selected)
	page(-1 if viewing and not selected.is_empty() else 0)
	(review if start.disabled else start).grab_focus()
	Style.reveal(panel)

func _frame() -> void:
	Night.wash(panel,Rect2(2,9,1356,115),Color("#736bd824"),Color("#736bd800"),true)
	Night.line(panel,Vector2(27,1),Vector2(884,1))
	Night.line(panel,Vector2(1332,849),Vector2(590,849),Night.Violet)
	var p := Vector2(56,47)
	Night.orbit(panel,p,23,Night.Gold)
	Style.spark(panel,p,19,Night.Gold)
	Night.line(panel,Vector2(333,27),Vector2(333,67),Color(Night.Gold,.46))
	panel.draw_line(Vector2(28,760),Vector2(1332,760),Edge)
	for i in 11:
		var width := 67 if i < 10 else 69
		var tint := Color("#ffa08d") if i>=4 else Night.Gold
		panel.draw_rect(Rect2(143+i*73,146,width,3),tint if i*10<=alert else Edge)

func _hard_switch() -> void:
	var tint := Color("#ffae9d") if hardcore else Soft
	var fill := Color("#733f4e") if hardcore else Color("#141d30")
	hard.draw_style_box(Style.box(fill,tint,0,0,12),Rect2(294,14,51,24))
	hard.draw_circle(Vector2(332 if hardcore else 307,26),8,tint)

func _toggle_hard() -> void:
	hardcore = not hardcore
	update()

func _clear() -> void:
	selected.clear()
	if group<0: page(last_group)
	else: update()

func blocked(key: String, level := 1) -> String:
	if viewing: return ""
	return rules.unavailable(key,level,selected)

func _next_level(key: String, direction: int) -> int:
	var level: int=selected.get(key,0)+direction
	while level>0 and level<=catalogue[key][3].size() and blocked(key,level): level+=direction
	return level

# -1 is the cross-category selection, in the same order as the catalogue.
func page(index: int) -> void:
	if preview_area:
		preview_area.queue_free()
		preview_area=null
	list.visible=index!=-2
	group = index
	if index>=0: last_group = index
	for node in rows.get_children():
		rows.remove_child(node)
		node.queue_free()
	options.clear()
	preset_list = null
	if index==PRESET_PAGE:
		rows.custom_minimum_size.y = ListHeight
		list.scroll_vertical = 0
		preset_list = PresetList.new()
		place(preset_list,Rect2(0,0,LeftWidth,ListHeight),rows)
		preset_list.setup(presets,_describe_preset)
		preset_list.applied.connect(_apply_preset)
		update()
		return
	if index==-2:
		preview_area=preload("res://factory/opening_preview.gd").new()
		place(preview_area,Rect2(28,230,LeftWidth,ListHeight))
		update()
		return
	var keys := catalogue.keys().filter(func(key): return selected.has(key) if group==-1 else catalogue[key][0]==group)
	if not Options.k9_enabled and not (viewing and selected.has(Terms.K9Terms.KEY)): keys.erase(Terms.K9Terms.KEY)
	if not Options.shock_collar_enabled and not (viewing and selected.has("shock_detection")): keys.erase("shock_detection")
	var stride := clampi(ListHeight/maxi(1,keys.size()),65,104)
	rows.custom_minimum_size.y = keys.size()*stride
	list.scroll_vertical = 0
	for i in keys.size():
		_add_row(keys[i],i*stride,stride,LeftWidth-(22 if keys.size()*stride>ListHeight else 0))
	update()

func _describe_preset(row: Dictionary, data: Dictionary) -> String:
	var applicable: Dictionary = data.selected.duplicate()
	var previous := rules.value
	rules.value = data.alert
	rules.prune(applicable)
	rules.value = previous
	var danger := Terms.effective(Terms.points(applicable)+Terms.alert_points(data.alert),data.hardcore)
	row.stats.text = tr("警戒 %d%s　　危险值 %s　　%d 条")%[data.alert,tr(" · 硬核") if data.hardcore else "",Terms.score_text(danger),applicable.size()]
	var titles: Array = applicable.keys().map(func(key): return tr(catalogue[key][1]))
	row.names.text = tr("、").join(titles)
	var lines := PackedStringArray()
	for n in range(0,titles.size(),4):
		lines.append(tr("、").join(titles.slice(n,n+4)))
	row.names.tooltip_text = "\n".join(lines)
	if data.selected.has("shock_detection") and not Options.shock_collar_enabled: return "需启用电击项圈"
	return "需启用 K9" if data.selected.has(Terms.K9Terms.KEY) and not Options.k9_enabled else ""

func _apply_preset(data: Dictionary) -> void:
	selected = data.selected.duplicate()
	hardcore = data.hardcore
	set_alert(data.alert)
	page(last_group if selected.is_empty() else -1)
	preset_button.grab_focus()

func _add_row(key: String, y: int, stride: int, width: int) -> void:
	var rule: Array = catalogue[key]
	var row := Panel.new()
	var height := stride-4
	place(row,Rect2(0,y,width,height),rows)
	row.mouse_filter = MOUSE_FILTER_PASS
	var top := floori((height-56)*.5)
	var title := Style.label(rule[1],21,Style.Paper)
	place(title,Rect2(22,top,124,28),row)
	var why_x := maxf(156.0,title.position.x+title.get_minimum_size().x+14)
	var cleared: int = mini(build.progress.cleared_term_level(key,former),rule[3].size())
	if cleared:
		var count: int = rule[3].size()
		var badge := Control.new()
		badge.name = "Cleared"
		badge.mouse_filter = MOUSE_FILTER_PASS
		badge.tooltip_text = tr("已通过") if count==1 else tr("最高通过第 %d 档，共 %d 档") % [cleared,count]
		badge.accessibility_name = badge.tooltip_text
		var span := (count*16 if count>1 else 0) + (30 if cleared==count else 0)
		place(badge,Rect2(title.position.x+title.get_minimum_size().x+12,top+2,span,30),row)
		badge.draw.connect(_draw_clear.bind(badge,cleared,count))
		why_x = badge.get_rect().end.x+14
	var why := Style.label("",17,Color("#ffb6a5"))
	place(why,Rect2(why_x,top+1,width-268-why_x,28),row)
	var desc := Style.label("",18,Soft)
	place(desc,Rect2(22,top+28,width-296,28),row)
	var field := Panel.new()
	place(field,Rect2(width-(94 if viewing else 254),top+3,80 if viewing else 240,50),row)
	field.add_theme_stylebox_override("panel",Style.box(Color("#10182c"),Edge,0,0,6))
	var value := Style.label("",23,Style.Paper)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(value,Rect2(0 if viewing else 80,2,80,34),field)
	field.draw.connect(_marks.bind(field,key))
	var entry := {"panel":row,"title":title,"why":why,"desc":desc,"value":value,"field":field}
	if not viewing:
		entry.less = _step_button(field,key,-1)
		entry.more = _step_button(field,key,1)
	options[key] = entry

func _draw_clear(badge: Control, cleared: int, count: int) -> void:
	if count>1:
		for i in count:
			var p := Vector2(8+i*16,15)
			Art.diamond(badge,p,6,Night.Gold if i<cleared else Color("#72809c"),i<cleared)
			if i<cleared: Style.spark(badge,p,3,Color("#fff8da"))
	if cleared<count: return
	var center := Vector2(badge.size.x-14,15)
	badge.draw_circle(center,11,Night.Gold,true,-1,true)
	badge.draw_arc(center,13,0,TAU,32,Color(Night.Gold,.65),1,true)
	badge.draw_polyline(PackedVector2Array([center+Vector2(-6,0),center+Vector2(-2,4),center+Vector2(6,-4)]),Night.Ink,2.6,true)

func _step_button(field: Panel, key: String, direction: int) -> Button:
	var more := direction>0
	var b := button("+" if more else "−",Rect2(160 if more else 0,0,80,50),_step.bind(key,direction),field)
	Night.action(b,false,0)
	b.add_theme_font_size_override("font_size",28)
	b.add_theme_color_override("font_disabled_color",Color("#63718e"))
	b.add_theme_color_override("font_color",Active if more else Style.Paper)
	b.accessibility_name = ("提高" if more else "降低")+catalogue[key][1]
	return b

# A step selects the next defined tier. Some clauses start at two danger points.
func _marks(field: Panel, key: String) -> void:
	var steps: int = catalogue[key][3].size()
	if not viewing and key in ["padlocks","extra","tag","weak","clumsy","snug","grade"]:
		while steps>1 and blocked(key,steps): steps-=1
	var x := field.size.x*.5-steps*7+2
	for i in steps:
		field.draw_rect(Rect2(x+i*14,40,10,3),Active if i<selected.get(key,0) else Color("#475474"))

func _step(key: String, direction: int) -> void:
	var next := _next_level(key,direction)
	if next>=0 and next<=catalogue[key][3].size(): toggle(key,next)

func toggle(key: String, level: int) -> void:
	if viewing or (level>0 and blocked(key,level)): return
	if level==0 or selected.get(key)==level:
		selected.erase(key)
		rules.prune(selected)
		if group==-1:
			_refresh_review()
			return
	else:
		selected[key]=level
		var prior_count := selected.size()
		rules.prune(selected)
		if group==-1 and selected.size()!=prior_count:
			_refresh_review()
			return
	update()

func _refresh_review() -> void:
	var previous := list.scroll_vertical
	page(last_group if selected.is_empty() else -1)
	list.scroll_vertical = previous

func set_alert(value: int) -> void:
	if viewing: return
	alert=value
	rules.value=alert
	if alert<40: hardcore=false
	rules.prune(selected)
	if group==-1:
		_refresh_review()
		return
	update()

func _update_pack() -> void:
	var capacity := preload("res://player/inventory.gd").pocket_capacity(build.points.z)
	pack.text = "禁止携带" if selected.has("no_cargo") else tr("空间背包") + "   %d / %d" % [cargo.size(),capacity]

func _describe(key: String, level: int) -> String:
	if not viewing and key=="padlocks" and blocked(key,level).is_empty():
		return tr("给 %d 件初始装备上锁") % rules.lock_count(selected,level)
	return Terms.description(key,level,former)

func update() -> void:
	if pack: _update_pack()
	if preset_button: preset_button.set_pressed_no_signal(group==PRESET_PAGE)
	if preset_list: preset_list.refresh(Presets.snapshot(selected,alert,hardcore))
	security_score.text=tr("警戒加分  +%d")%Terms.alert_points(alert)
	if preview: preview.set_pressed_no_signal(group==-2)
	if preview_area: preview_area.present(rules,selected,opening_seed)
	for i in levels.size():
		levels[i].set_pressed_no_signal(alert==10*i)
	panel.queue_redraw()
	hard.disabled = alert<40
	hard.text = tr("   硬核　") + (tr("警戒 40 解锁") if alert<40 else (tr("危险值 +40 · 仅自动存档") if hardcore else ""))
	hard.set_pressed_no_signal(hardcore)
	hard.queue_redraw()
	review.disabled = selected.is_empty()
	review.text = tr("已选条例　%d") % selected.size()
	review.set_pressed_no_signal(group==-1)
	if clear: clear.disabled = selected.is_empty()
	var counts := {}
	for key in selected:
		var category: int = catalogue[key][0]
		counts[category] = counts.get(category,0)+1
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(group==i)
		var tab: Button = tabs[i]
		tab.text = tr(Terms.GROUPS[i])+(" %d"%counts[i] if counts.has(i) else "")
		tab.add_theme_font_size_override("font_size",Keys.fit_key(tab.get_theme_font("font"),tab.text,84,16))
	for key in options:
		var entry: Dictionary = options[key]
		var level: int = selected.get(key,0)
		var next := _next_level(key,1)
		var shown := level if level else (next if next<=catalogue[key][3].size() else 1)
		var reason := blocked(key,shown)
		var muted := not reason.is_empty()
		entry.why.text = reason
		var right: float = entry.field.position.x-14
		if muted:
			entry.why.add_theme_font_size_override("font_size",Keys.fit_key(entry.why.get_theme_font("font"),tr(reason),right-entry.why.position.x,17))
		entry.desc.text = _describe(key,shown)
		entry.desc.add_theme_font_size_override("font_size",Keys.fit_key(entry.desc.get_theme_font("font"),entry.desc.text,right-entry.desc.position.x,18))
		entry.desc.add_theme_color_override("font_color",Active if level else (Color("#8d9cb8") if muted else Style.Quiet))
		entry.title.add_theme_color_override("font_color",Active if level else (Soft if muted else Style.Paper))
		var skin := Style.box(Color("#1c3541") if level else Color("#19233c"),Color("#568f8e") if level else Color("#27334d"),0,0,5)
		skin.border_width_left = 4
		entry.panel.add_theme_stylebox_override("panel",skin)
		var tiers: Array = catalogue[key][3]
		entry.value.text = tiers[level-1][1] if level else "0"
		entry.value.add_theme_color_override("font_color",Active if level else Soft)
		entry.field.queue_redraw()
		if not viewing:
			entry.less.disabled = level==0
			entry.more.disabled = muted or next>tiers.size()
			entry.more.tooltip_text = (reason if muted else (blocked(key,level+1) if level<tiers.size() else "")) if entry.more.disabled else _describe(key,next)
			entry.less.tooltip_text = _describe(key,_next_level(key,-1)) if _next_level(key,-1)>0 else ("取消条例" if level else "")
	summary.refresh(selected,build.skill(&"luck")>=3,alert,hardcore,former)

func accept() -> void:
	if viewing: return
	rules.prune(selected)
	if selected.has("no_cargo"): cargo.clear()
	# Keep the page visible while the departure curtain closes.
	confirmed.emit()

func cancel() -> void:
	back.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if not panel.visible: return
	var secondary: bool = event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT
	if secondary or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if preset_list and preset_list.cancel_edit(): return
		if group in [-2,PRESET_PAGE]: page(last_group)
		else: cancel()
