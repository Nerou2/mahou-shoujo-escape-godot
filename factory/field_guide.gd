extends Control

signal closed
const Guide := preload("res://factory/guide_catalog.gd")
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Gear := preload("res://factory/gear_marks.gd")
const Device := preload("res://factory/input_device.gd")
const Binding := Guide.Binding
const Kind := Binding.Kind
const Inspector := preload("res://factory/body_inspector.gd")
const ModelPaths := Inspector.ModelPaths
const Exhibit := preload("res://factory/exhibit_view.gd")
const BodyFont := preload("res://factory/art/fonts/body.otf")
const Page := Guide.Page
const Muted := Color("#99a7c9")
const Rule := Color("#343b59")

var start_in_help := false
var preview_alert := 0
var return_label := "返回主页"
var page := Page.BINDINGS
var tabs: Array[Button] = []
var search := LineEdit.new()
var index := ItemList.new()
var index_swipe := preload("res://factory/list_swipe.gd").new()
var count := Style.label("",17,Muted)
var reader := VBoxContainer.new()
var scroll := preload("res://factory/touch_scroll.gd").new()
var cache := {}
var results := []
var active := {}
var studio: Exhibit
var heading: Label
var stats: VBoxContainer
var grades: Array[Button] = []
var back: Button
var suit_rear := false
var wand_strapped := false
var _bookmarks := {}
var _query := ""
var _terms := PackedStringArray()
var _before_search := {}
var _swipe := Vector2.INF
var _progress := Control.new()
var _row := -1
var _choice := 0
var _arrows: Array[Button] = []
var _fade: Tween
var _revision := 0
var _paper := Control.new()

func _ready() -> void:
	name = "FieldGuide"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Style.make_theme(BodyFont, 20)
	preload("res://factory/modal_fit.gd").center(self, _paper, Vector2(1440,900))
	_paper.draw.connect(_draw_paper)
	var masthead := Style.label("基地手册",34,Style.Paper,true)
	_place(masthead,119,34,217,58)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	_place(nav,319,34,886,62)
	for i in Guide.PAGES.size():
		var tab := _button(Guide.PAGES[i],92)
		tab.toggle_mode = true
		tab.add_theme_font_size_override("font_size",23)
		_flat_tab(tab)
		tab.pressed.connect(_switch_page.bind(i))
		nav.add_child(tab)
		tabs.append(tab)
	back = _button(return_label,144)
	Night.action(back)
	back.pressed.connect(_close)
	_place(back,1236,39,144,48)
	_setup_index()
	Style.reveal(self)
	_place(scroll,492,150,888,694)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	reader.size_flags_horizontal = SIZE_EXPAND_FILL
	reader.add_theme_constant_override("separation",20)
	scroll.add_child(reader)
	_place(_progress,492,131,888,4)
	_progress.mouse_filter = MOUSE_FILTER_IGNORE
	_progress.draw.connect(_draw_progress)
	scroll.get_v_scroll_bar().changed.connect(_progress.queue_redraw)
	scroll.get_v_scroll_bar().value_changed.connect(_progress.queue_redraw.unbind(1))
	_switch_page(Page.HELP if start_in_help else Page.BINDINGS)
	index.grab_focus()

func _draw_progress() -> void:
	var bar := scroll.get_v_scroll_bar()
	if bar.max_value <= bar.page: return
	var width := _progress.size.x
	_progress.draw_rect(Rect2(0,1,width,2),Night.Rim)
	_progress.draw_rect(Rect2(0,0,width*(bar.value+bar.page)/bar.max_value,4),Night.Violet)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Night.Ink)

func _draw_paper() -> void:
	Night.wash(_paper,Rect2(0,0,1440,118),Color("#323155"),Color("#171c36"))
	Night.wash(_paper,Rect2(22,118,423,738),Color("#1e2442"),Color("#161b34"),true)
	_paper.draw_line(Vector2(445,118),Vector2(445,856),Night.Rim)
	Night.line(_paper,Vector2(445,118),Vector2(1398,118))
	Night.line(_paper,Vector2(445,118),Vector2(29,118),Night.Violet)
	Night.orbit(_paper,Vector2(74,63),29,Night.Violet)
	Style.draw_key(_paper,Vector2(66,70),8,-.66,Night.Gold)
	Night.line(_paper,Vector2(45,793),Vector2(401,793),Night.Violet)
	Night.line(_paper,Vector2(1379,856),Vector2(978,856))

func _place(control: Control, x: float, y: float, w: float, h: float) -> void:
	_paper.add_child(control)
	control.position = Vector2(x,y)
	control.size = Vector2(w,h)

func _button(text: String, width: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width,44)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Device.bind_menu_accept(button)
	return button

func _flat_tab(button: Button) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed"]:
		var selected := state.contains("pressed")
		var fill := Color("#3d4268") if state.begins_with("hover") else (Color("#36365a") if selected else Color.TRANSPARENT)
		var skin := Style.box(fill, Night.Gold, 9,4,5)
		skin.set_border_width_all(0)
		if selected: skin.border_width_bottom = 3
		button.add_theme_stylebox_override(state,skin)
	button.add_theme_color_override("font_color",Style.Quiet)
	button.add_theme_color_override("font_pressed_color",Night.Gold)
	button.add_theme_color_override("font_hover_pressed_color",Style.Paper)

func _setup_index() -> void:
	search.clear_button_enabled = true
	search.tooltip_text = "多个关键词用空格分隔" if OS.has_feature("mobile") else "Ctrl+F 搜索 · 多个关键词用空格分隔"
	for state in ["normal","focus"]:
		var frame := Style.box(Night.Ink,Night.Violet if state == "focus" else Night.Rim,14,6,7)
		frame.content_margin_left = 49
		search.add_theme_stylebox_override(state,frame)
	search.draw.connect(func():
		var c := Vector2(23,roundf(search.size.y*.5)-2)
		search.draw_circle(c,8,Night.Violet,false,2,true)
		search.draw_line(c+Vector2(5,5),c+Vector2(13,13),Night.Violet,2,true)
	)
	search.add_theme_color_override("font_placeholder_color",Muted)
	search.add_theme_color_override("font_color",Style.Paper)
	search.add_theme_color_override("caret_color",Style.Highlight)
	search.text_changed.connect(_filter)
	search.text_submitted.connect(func(_value: String): index.grab_focus())
	_place(search,43,151,358,52)
	_place(index,34,224,386,539)
	index.fixed_icon_size = Vector2i(32,32)
	index.add_theme_font_size_override("font_size",21)
	index.add_theme_constant_override("v_separation",16)
	index.add_theme_constant_override("icon_margin",14)
	index.add_theme_color_override("guide_color",Rule)
	index.add_theme_color_override("font_color",Style.Quiet)
	index.add_theme_color_override("font_selected_color",Style.Paper)
	index.add_theme_stylebox_override("panel",Style.box(Color.TRANSPARENT,Color.TRANSPARENT,12,10,0))
	index.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	index.add_theme_stylebox_override("cursor",StyleBoxEmpty.new())
	index.add_theme_stylebox_override("cursor_unfocused",StyleBoxEmpty.new())
	for key: String in ["selected","selected_focus","hovered","hovered_selected","hovered_selected_focus"]:
		var selected := key.contains("selected")
		var fill := Color("#393b64") if key.ends_with("focus") else Color("#2f3352")
		var skin := Style.box(fill if selected else Color("#252a48"),Night.Gold,9,2,4)
		skin.set_border_width_all(0)
		if selected: skin.border_width_left = 4
		skin.expand_margin_left = 10
		index.add_theme_stylebox_override(key,skin)
	index.allow_reselect = false
	index.allow_search = false
	index.item_selected.connect(_select)
	index.gui_input.connect(index_swipe.item_tap.bind(index))
	index.focus_neighbor_top = index.get_path_to(search)
	search.focus_neighbor_bottom = search.get_path_to(index)
	_place(count,46,807,218,40)
	for step in [-1,1]:
		var button := _button("",56)
		button.accessibility_name = "上一条" if step < 0 else "下一条"
		button.tooltip_text = button.accessibility_name + ("  PgUp" if step < 0 else "  PgDn") if not OS.has_feature("mobile") else button.accessibility_name
		Night.action(button)
		button.draw.connect(_arrow.bind(button,step))
		button.pressed.connect(_step.bind(step))
		_place(button,278+_arrows.size()*66,802,56,50)
		_arrows.append(button)

func _arrow(button: Button, step: int) -> void:
	var c := button.size*.5
	var ink := Muted if button.disabled else Night.Gold
	button.draw_polyline(PackedVector2Array([c+Vector2(-4*step,-8),c+Vector2(4*step,0),c+Vector2(-4*step,8)]),ink,2.5,true)

func _step(step: int) -> void:
	if results.size() < 2: return
	var next := wrapi(_row+step,0,results.size())
	index.select(next)
	index.ensure_current_is_visible()
	_select(next)

func _switch_page(next: Page, carry := false) -> void:
	if cache.has(page):
		if next == page:
			tabs[page].set_pressed_no_signal(true)
			return
		_bookmarks[page] = {"query":_query, "row":_row, "list_y":index.get_v_scroll_bar().value,
			"article_y":scroll.scroll_vertical, "choice":_choice,"before":_before_search}
	page = next
	_swipe = Vector2.INF
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == page)
	_catalog(page)
	var saved: Dictionary = _bookmarks.get(page,{})
	_before_search = saved.get("before",{})
	if carry:
		if saved.get("query","").is_empty(): _before_search = saved
		saved = {"query":_query}
	search.text = saved.get("query","")
	search.placeholder_text = "搜索问题或关键词" if page == Page.HELP else tr("搜索%s或关键词") % tr(Guide.PAGES[page])
	search.accessibility_name = search.placeholder_text
	search.focus_neighbor_top = search.get_path_to(tabs[page])
	_filter(search.text,saved.get("row",0),saved.get("choice",-1))
	if saved.has("article_y"):
		_restore_scroll(saved,_revision)

func _restore_scroll(saved: Dictionary, revision: int) -> void:
	# Wrapping and the 3D preview update the scroll range after layout.
	await get_tree().process_frame
	await get_tree().process_frame
	if revision != _revision: return
	index.get_v_scroll_bar().value = saved.list_y
	scroll.scroll_vertical = saved.article_y

func _catalog(category: Page) -> Array:
	if not cache.has(category):
		var entries := Guide.entries(category)
		for entry in entries:
			var fields := PackedStringArray([entry.group,entry.get("keywords","")])
			for section: Dictionary in [entry.get("facts",{}),entry.sections] + entry.get("bands",{}).values():
				for key in section:
					fields.append(str(key))
					fields.append(str(section[key]))
			# Search both the visible translation and the original title.
			entry.search_title = (entry.title + " " + tr(entry.title)).to_lower()
			for i in fields.size():
				fields[i] += " " + tr(fields[i])
			entry.search_tags = " ".join(fields.slice(0,2)).to_lower()
			entry.search_text = entry.search_title + " " + " ".join(fields).to_lower()
		cache[category] = entries
	return cache[category]

func _matches(text: String) -> bool:
	for word in _terms:
		if not text.contains(word): return false
	return true

func _empty_results() -> void:
	_clear_reader()
	count.text = "0 / 0"
	var notice := _read_label("没有找到匹配项",30,Style.Paper,true)
	var links := HFlowContainer.new()
	links.add_theme_constant_override("h_separation",12)
	reader.add_child(links)
	for category in tabs.size():
		if category == page: continue
		var hits := 0
		for entry in _catalog(category):
			if _matches(entry.search_text): hits += 1
		if hits:
			var jump := _button("%s  %d" % [Guide.PAGES[category],hits],132)
			Night.action(jump)
			jump.pressed.connect(_switch_page.bind(category,true))
			links.add_child(jump)
	if links.get_child_count() == 0:
		var clear := _button("清空搜索",134)
		Night.action(clear)
		clear.pressed.connect(search.clear)
		links.add_child(clear)
	else:
		notice.text = "其他分类中的结果"

func _filter(query: String, preferred := -1, choice := -1) -> void:
	var words := query.to_lower().replace("　"," ").split(" ",false)
	var restore := {}
	if preferred < 0 and _terms.is_empty() and not words.is_empty():
		_before_search = {"row":_row,"choice":_choice,"list_y":index.get_v_scroll_bar().value,"article_y":scroll.scroll_vertical}
	_terms = words
	_query = query
	results.clear()
	index.clear()
	var related := []
	var mentions := []
	for entry: Dictionary in cache[page]:
		if _matches(entry.search_title):
			results.append(entry)
		elif _matches(entry.search_tags):
			related.append(entry)
		elif _matches(entry.search_text):
			mentions.append(entry)
	results.append_array(related)
	results.append_array(mentions)
	for i in results.size():
		var entry: Dictionary = results[i]
		var icon: Texture2D = entry.get("icon")
		if not icon and entry.has("variants"):
			icon = Gear.texture(Gear.ByKind.get(entry.variants[0].kind,Gear.Mark.BELT))
		var caption: String = entry.title if icon else "%02d    %s" % [i+1,tr(entry.title)]
		var row := index.add_item(caption,icon)
		if entry.has("item"): Style.quality_list(index,row,entry.item.rarity)
		index.set_item_tooltip_enabled(row,false)
	for button in _arrows: button.disabled = results.size() < 2
	index.get_v_scroll_bar().value = 0
	if results.is_empty():
		_empty_results()
	else:
		if preferred < 0 and _terms.is_empty():
			restore = _before_search
			_before_search = {}
			preferred = results.find(active)
			if preferred >= 0:
				index.select(preferred)
				index.ensure_current_is_visible()
				_show_index_count(preferred)
				for label in reader.find_children("*","Label",true,false): label.queue_redraw()
				return
			if not restore.is_empty():
				preferred = restore.row
				choice = restore.choice
		var row := maxi(0,preferred)
		index.select(row)
		index.ensure_current_is_visible()
		_select(row,choice)
		if not restore.is_empty(): _restore_scroll(restore,_revision)

func _clear_reader() -> void:
	_revision += 1
	_row = -1
	_choice = 0
	if _fade: _fade.kill()
	reader.modulate.a = 1.0
	for child in reader.get_children():
		reader.remove_child(child)
		child.queue_free()
	grades.clear()
	studio = null
	scroll.drag_surface = null
	active = {}
	scroll.scroll_vertical = 0

func _highlight(label: Label) -> void:
	if _terms.is_empty(): return
	var text := label.tr(label.text).to_lower()
	for word in _terms:
		var start := text.find(word)
		while start >= 0:
			for i in range(start,start+word.length()):
				var box := label.get_character_bounds(i)
				if box.has_area():
					label.draw_rect(box,Color(Night.Gold,.19))
					label.draw_line(Vector2(box.position.x,box.end.y),box.end,Night.Gold,1.5)
			start = text.find(word,start+word.length())

func _read_label(text: String, points: int, tint: Color, title := false) -> Label:
	var label := Style.label(text,points,tint,title)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing",5)
	reader.add_child(label)
	label.draw.connect(_highlight.bind(label))
	return label

func _rule(parent: Control) -> void:
	var rule := ColorRect.new()
	rule.color = Rule
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(rule)

func _show_index_count(row: int) -> void:
	_row = row
	count.text = "%d / %d" % [row+1,results.size()]

func _slide_heading(value: float) -> void:
	heading.position.x = roundf(value)

func _select(row: int, choice := -1) -> void:
	if row < 0 or row >= results.size(): return
	var previous := _row
	_clear_reader()
	_show_index_count(row)
	active = results[row]
	if not search.has_focus():
		_fade = Style.reveal(reader)
		if previous >= 0 and previous != row:
			var heading_offset := 12.0 * signi(row-previous)
			_fade.parallel().tween_method(_slide_heading,heading_offset,0.0,.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_read_label(active.group,20,Night.Violet)
	var tint: Color = Style.QualityInk[active.item.rarity] if active.has("item") else Style.Paper
	heading = _read_label(active.title,40,tint,true)
	if page != Page.HELP:
		_exhibit(choice)
	else:
		_rule(reader)
	var match_block: Control
	for label: String in active.sections:
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation",7)
		var section := Style.label(label,22,Night.Gold)
		section.add_theme_stylebox_override("normal",Style.box(Color.TRANSPARENT,Color.TRANSPARENT,17,0,0))
		section.draw.connect(func(): Style.spark(section,Vector2(5,section.size.y*.5),6,Night.Gold))
		block.add_child(section)
		section.draw.connect(_highlight.bind(section))
		var body := Style.label(active.sections[label],22,Style.Print)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_constant_override("line_spacing",6)
		block.add_child(body)
		body.draw.connect(_highlight.bind(body))
		reader.add_child(block)
		if not match_block and not _terms.is_empty() and not _matches(active.search_title):
			var content := (label + " " + body.text).to_lower()
			for term in _terms:
				if content.contains(term):
					match_block = block
					break
		if page == Page.HELP and label != active.sections.keys().back(): _rule(reader)

	if match_block: _reveal_match(match_block,_revision)

func _reveal_match(block: Control, revision: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if revision != _revision or _terms.is_empty() or scroll.scroll_vertical > 0: return
	if block.position.y + block.size.y > scroll.size.y:
		scroll.scroll_vertical = maxi(0,int(block.position.y)-24)

func _exhibit(preferred: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",32)
	reader.add_child(row)
	var has_model := active.has("model") or active.has("variants") or (active.has("item") and active.item.inspect_model != null)
	if has_model:
		studio = Exhibit.new()
		scroll.drag_surface = studio
		studio.custom_minimum_size = Vector2(392,276)
		row.add_child(studio)
	else:
		var art := CenterContainer.new()
		art.custom_minimum_size = Vector2(258,235)
		row.add_child(art)
		art.draw.connect(_draw_medallion.bind(art))
		var glyph := TextureRect.new()
		glyph.texture = active.icon
		glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glyph.custom_minimum_size = Vector2(130,130)
		art.add_child(glyph)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation",10)
	row.add_child(info)
	stats = VBoxContainer.new()
	stats.add_theme_constant_override("separation",9)
	var choice := 0
	if active.has("variants") and active.variants.size() > 1:
		var options := HBoxContainer.new()
		info.add_child(options)
		for i in active.variants.size():
			var variant: Binding = active.variants[i]
			var label := "%d 级" % variant.level
			if variant.kind in Binding.BELT_NAMES or variant.kind in Binding.ROPE_NAMES or variant.kind in Binding.ACCESSORY_NAMES:
				label = Binding.BELT_GRADES[variant.level - 2]
			var button := _button(label,94)
			button.toggle_mode = true
			button.size_flags_horizontal = SIZE_EXPAND_FILL
			_flat_tab(button)
			options.add_child(button)
			grades.append(button)
			button.pressed.connect(_grade.bind(i))
			var term := search.text.strip_edges()
			if i > 0 and not term.is_empty() and not active.title.contains(term) and active.variants[i].display_name.contains(term):
				choice = i
	if active.has("variants") and active.variants[0].kind == Kind.LATEX_SUIT:
		_model_choices(info, ["蓝色","黑色"], Exhibit.Options.suit_black, _save_suit_color)
		_model_choices(info, ["正面","背面"], suit_rear, func(value): suit_rear = value)
	if active.has("variants") and active.variants[0].kind == Kind.WAND:
		_model_choices(info, ["单独","附皮带"], wand_strapped, func(value): wand_strapped = value)
	info.add_child(stats)
	if active.has("variants"):
		_grade(preferred if preferred >= 0 else choice)
	else:
		if active.has("bands"):
			_alert_choices(info)
		else:
			_facts(active.facts)
		if active.has("model"):
			studio.show_model(load(active.model),false,true)
		elif has_model:
			studio.show_model(active.item.inspect_model,active.item.display_upright,active.item.pixel_inspection)
	_rule(reader)

func _draw_medallion(art: Control) -> void:
	var center := art.size * 0.5
	var grade: int = active.item.rarity if active.has("item") else 0
	art.draw_circle(center,101,Style.QualityBase[grade])
	Night.orbit(art,center,100,Style.QualityInk[grade])
	for i in 4:
		var dir := Vector2.from_angle(i * PI / 2)
		art.draw_line(center + dir*92,center + dir*108,Style.QualityInk[grade],2,true)

func _alert_choices(info: Control) -> void:
	var row := HBoxContainer.new()
	info.add_child(row)
	info.move_child(row,0)
	row.add_child(Style.label("警戒",19,Muted))
	var group := ButtonGroup.new()
	var selected: int = active.bands.keys().front()
	for threshold: int in active.bands:
		if threshold <= preview_alert: selected = threshold
		var button := _button(str(threshold),48)
		button.add_theme_font_size_override("font_size",19)
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.accessibility_name = "警戒 %d" % threshold
		_flat_tab(button)
		row.add_child(button)
		button.pressed.connect(func():
			preview_alert = threshold
			_facts(active.facts.merged(active.bands[threshold]))
		)
	group.get_buttons()[active.bands.keys().find(selected)].button_pressed = true
	_facts(active.facts.merged(active.bands[selected]))

func _model_choices(info: Control, labels: Array, selected: bool, select: Callable) -> void:
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	info.add_child(row)
	for i in labels.size():
		var button := _button(labels[i],94)
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		_flat_tab(button)
		row.add_child(button)
		button.button_pressed = i == int(selected)
		button.pressed.connect(func():
			select.call(i == 1)
			_grade(_choice)
		)

func _show_suit(binding: Binding) -> void:
	studio.show_equipment(Inspector.equipment_model(binding.kind,binding),binding.kind,binding.level,false,suit_rear)

func _save_suit_color(black: bool) -> void:
	if black != Exhibit.Options.suit_black and not Exhibit.Options.store_option("portrait", "suit_black", black):
		push_warning("Could not save suit color.")

func _grade(choice: int) -> void:
	_choice = choice
	for i in grades.size():
		grades[i].set_pressed_no_signal(i == choice)
	var binding: Binding = active.variants[choice]
	heading.text = binding.display_name
	_facts(Guide.binding_facts(binding))
	if binding.kind == Kind.LATEX_SUIT:
		_show_suit(binding)
	elif binding.is_sleeve:
		var reinforced := binding.kind in Binding.REINFORCED_SLEEVES
		studio.show_armbinder(true,reinforced,reinforced,Inspector.equipment_model(binding.kind,binding))
	else:
		studio.show_equipment(Inspector.equipment_model(binding.kind,binding,wand_strapped),binding.kind,binding.level,binding.deep_gag)

func _facts(values: Dictionary) -> void:
	for child in stats.get_children():
		stats.remove_child(child)
		child.queue_free()
	for key: String in values:
		var row := HBoxContainer.new()
		var name_label := Style.label(key,19,Muted)
		name_label.draw.connect(_highlight.bind(name_label))
		row.add_child(name_label)
		var value := Style.label(values[key],20,Style.Paper)
		value.size_flags_horizontal = SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(value)
		value.draw.connect(_highlight.bind(value))
		stats.add_child(row)
		if key != values.keys().back(): _rule(stats)

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_swipe = Vector2.INF
			if not scroll.get_global_rect().has_point(event.position): return
			if studio and studio.get_global_rect().has_point(event.position): return
			if get_viewport().gui_get_hovered_control() is BaseButton: return
			_swipe = event.position
		elif _swipe.is_finite():
			var delta: Vector2 = event.position - _swipe
			_swipe = Vector2.INF
			if not event.canceled and absf(delta.x) > 72 and absf(delta.x) > absf(delta.y)*2:
				_step(-1 if delta.x > 0 else 1)
		return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	var secondary: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	if key and key.pressed and not key.echo and key.is_command_or_control_pressed() and key.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		_switch_page(wrapi(page + (-1 if key.shift_pressed else 1),0,tabs.size()))
		index.grab_focus()
		return
	if key and key.pressed and not search.has_focus() and key.keycode in [KEY_HOME,KEY_END]:
		get_viewport().set_input_as_handled()
		scroll.scroll_vertical = 0 if key.keycode == KEY_HOME else int(scroll.get_v_scroll_bar().max_value)
		return
	if secondary and search.get_global_rect().has_point(event.position): return
	if secondary or event.is_action_pressed("ui_cancel") or (pad and pad.pressed and pad.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		if search.text.is_empty():
			_close()
		else:
			search.clear()
			index.grab_focus()
	elif key and key.pressed and not key.echo and key.is_command_or_control_pressed() and key.keycode == KEY_F:
		get_viewport().set_input_as_handled()
		search.grab_focus()
		search.select_all()
	elif event.is_action_pressed("ui_page_up") or event.is_action_pressed("ui_page_down") or (pad and pad.pressed and pad.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]):
		get_viewport().set_input_as_handled()
		_step(-1 if event.is_action_pressed("ui_page_up") or (pad and pad.button_index == JOY_BUTTON_LEFT_SHOULDER) else 1)
	elif index.has_focus() and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		get_viewport().set_input_as_handled()
		_switch_page(wrapi(page + (1 if event.is_action_pressed("ui_right") else -1),0,tabs.size()))

func _close() -> void:
	hide()
	closed.emit()
	queue_free()
