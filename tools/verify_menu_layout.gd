extends "res://tools/verify_touch.gd"

const Language := preload("res://factory/game_language.gd")

func _settle() -> void:
	for frame in 4: await process_frame

func _check_controls(panel: Control) -> void:
	var bounds := root.get_visible_rect().grow(.5)
	var visible: Array[Control] = []
	for node: BaseButton in panel.find_children("*","BaseButton",true,false):
		if not node.is_visible_in_tree(): continue
		var rect := node.get_global_rect()
		check(bounds.encloses(rect), "menu within viewport " + str(node.name))
		for earlier in visible:
			check(not rect.intersects(earlier.get_global_rect()), "overlapping menu actions %s/%s" % [node.name,earlier.name])
		visible.append(node)

func _check_slots(menu: Control) -> void:
	check(menu.rows.size() == 24 and menu.tabs.size() == 6, "24 save slots on six pages")
	for i in menu.tabs.size():
		tap(menu.tabs[i])
		await _settle()
		check(menu.page == i and menu.tabs[i].button_pressed, "select save page %d" % i)
		for j in menu.rows.size():
			var row: Button = menu.rows[j]
			check(row.is_visible_in_tree() == (j / 4 == i), "save page %d shows correct slot range" % i)
			if row.visible: check(row.size.y >= 52, "save slot touch target")
		_check_controls(menu)

func _fill_history(slots) -> void:
	for i in 24:
		var order := (i*7)%24
		slots._set_slot(i,{"data":{"room":["零件库","控制室","档案室","旧工具间"][i%4],"time":"2026-12-22 10:%02d:00" % order,"debug":false,"run_seconds":order*145,"shift":{"alert":order*4}}})
	slots._enable_rows()
	slots._show_page(1,6)
	await _settle()

func _check_history(slots) -> void:
	await _fill_history(slots)
	check(slots.timeline.visible and slots.jumps.size()==6 and slots.history.size()==24,"save: full timeline")
	_check_controls(slots)
	tap(slots.older)
	await _settle()
	check(slots._offset==6 and slots.page==1 and not slots.pending,"save: older group leaves grid untouched")
	tap(slots.newer)
	await _settle()
	tap(slots.jumps[0])
	await _settle()
	check(slots.rows[17].has_focus() and slots.page==4 and not slots.pending,"save: latest shortcut only locates")
	_guide_key(KEY_PAGEDOWN,true)
	check(slots.rows[10].has_focus() and not slots.pending,"save: next by date across pages")
	_guide_key(KEY_PAGEUP,true)
	check(slots.rows[17].has_focus(),"save: previous by date")
	await _settle()
	tap(slots.rows[17])
	await _settle()
	check(slots.pending==18 and slots.back.has_focus() and slots.jumps[0].disabled,"save: confirmation defaults to cancel")
	tap(slots.jumps[2])
	_guide_key(KEY_PAGEDOWN,true)
	check(slots.page==4 and slots.pending==18,"save: confirmation locks timeline")
	_secondary()
	await _settle()
	check(not slots.pending and slots.rows[17].has_focus() and slots.jumps[0].button_pressed,"save: cancel restores selection")
	check(slots.rows[16].modulate.a==1.0 and not slots.jumps[1].disabled,"save: cancel restores siblings")
	# Replace the fixture in memory only. No slot gets written by this test.
	for i in 24: slots._set_slot(i,{})
	slots._enable_rows()
	check(not slots.timeline.visible,"save: empty timeline collapses")

func _secondary() -> void:
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.pressed = down
		root.push_input(click,true)

func _guide_key(code: Key, ctrl := false, shift := false) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.ctrl_pressed = ctrl
		key.shift_pressed = shift
		key.pressed = down
		root.push_input(key,true)

func _check_index_swipe(guide) -> void:
	var list: ItemList = guide.index
	var bar := list.get_v_scroll_bar()
	var at := list.get_global_rect().get_center()
	var before: int = guide._row
	finger(0,at,true)
	drag(0,at-Vector2(3,110))
	finger(0,at-Vector2(3,110),false)
	await _settle()
	check(bar.value >= 100 and guide._row == before and list.is_selected(before),"guide: swipe list without opening an entry")
	var row := list.get_item_at_position(at-list.global_position,true)
	finger(0,at,true)
	finger(0,at,false,true)
	check(guide._row == before,"guide: cancelled touch ignores entry")
	finger(0,at,true)
	drag(0,at+Vector2(2,2))
	finger(0,at+Vector2(2,2),false)
	await _settle()
	check(row > 0 and guide._row == row and list.is_selected(row),"guide: tap visible row after swipe")
	finger(0,at,true)
	drag(0,at+Vector2(0,180))
	finger(0,at+Vector2(0,180),false)
	await _settle()
	check(bar.value == 0 and guide._row == row,"guide: swipe list back to first row")
	var first := list.global_position + list.get_item_rect(0).get_center()
	finger(0,first,true)
	finger(0,first,false)
	await _settle()
	check(guide._row == 0,"guide: first entry still actionable")

func _check_reader(guide) -> void:
	var before: Dictionary = guide.active
	guide.search.text = "no-such-subject"
	guide.search.text_changed.emit(guide.search.text)
	await _settle()
	tap(guide.reader.get_child(1).get_child(0))
	await _settle()
	check(guide.active==before and guide.search.text.is_empty(),"guide: no-hit reset returns to prior topic")
	guide.search.text = "魔力　法术栏"
	guide.search.text_changed.emit(guide.search.text)
	await _settle()
	check(guide.results.size()>=2 and guide.active.search_text.contains("法术栏") and guide.active.search_text.contains("魔力"),"guide: combined search")
	_guide_key(KEY_END)
	await _settle()
	check(guide.scroll.scroll_vertical>0,"guide: end of long article")
	_guide_key(KEY_HOME)
	check(guide.scroll.scroll_vertical==0,"guide: home")
	var at: Vector2 = guide.scroll.get_global_rect().get_center()
	finger(0,at,true)
	drag(0,at-Vector2(4,130))
	finger(0,at-Vector2(4,130),false)
	await _settle()
	check(guide.scroll.scroll_vertical>0 and guide._row==0,"guide: vertical swipe scrolls article")
	finger(0,at,true)
	drag(0,at+Vector2(4,160))
	finger(0,at+Vector2(4,160),false)
	await _settle()
	check(guide.scroll.scroll_vertical==0 and guide._row==0,"guide: swipe article back to start")
	finger(0,at,true)
	drag(0,at+Vector2(-122,6))
	finger(0,at+Vector2(-122,6),false)
	await _settle()
	check(guide._row==1 and guide.index.is_selected(1),"guide: horizontal swipe browses results")
	guide.search.text = "魔法弹 基础法术"
	guide.search.text_changed.emit(guide.search.text)
	await _settle()
	check(guide.results.is_empty(),"guide: other category only")
	tap(guide.reader.get_child(1).get_child(0))
	await _settle()
	check(guide.page==Guide.Page.SPELLS and guide.results.size()==1 and guide.search.text=="魔法弹 基础法术","guide: carry terms to matching category")
	_guide_key(KEY_TAB,true)
	await _settle()
	check(guide.page==Guide.Page.EFFECTS,"guide: cycle category")
	_guide_key(KEY_TAB,true,true)
	await _settle()
	check(guide.page==Guide.Page.SPELLS and guide.results.size()==1,"guide: reverse category preserves result")
	tap(guide.tabs[guide.Page.HELP])
	await _settle()
	guide.search.clear()
	await _settle()

func run() -> void:
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	var title = current_scene
	for extent in [Vector2i(1024,640),Vector2i(1280,720),Vector2i(1280,960)]:
		root.size = extent
		for locale in Language.Codes:
			Language.apply(locale)
			await _settle()
			_check_controls(title.get_node("Menu"))
			check(title.start_button.visible and not title.has_node("Menu/StarPool") and not title.get_node("Menu/Audio").visible and not title.has_node("Menu/Hardcore"),"title: compact home "+locale)
			for id in ["DevicePair","Credits","Language","Exit"]:
				check(title.get_node("Menu/"+id).is_visible_in_tree(),"home corner visible "+id+" "+locale)
			tap(title.more)
			await _settle()
			check(not title.start_button.visible and not title.has_node("Menu/Warehouse") and title.get_node("Menu/Audio").visible,"title: secondary actions replace home "+locale)
			_check_controls(title.get_node("Menu"))
			var entry := title.get_node("Menu/Credits") as Button
			check(not title.credits_view.visible and entry.get_global_rect().end.x < title.get_node("Menu/Language").get_global_rect().position.x and entry.position.y == title.get_node("Menu/Language").position.y, "credits and language share footer "+locale)
			tap(entry)
			await _settle()
			var back := title.credits_view.find_child("Back",true,false) as Button
			check(not entry.is_visible_in_tree() and back.has_focus(), "credits take focus "+locale)
			_check_controls(title.credits_view)
			var labels := []
			for label in title.credits_view.find_children("*","Label",true,false):
				check(label.is_visible_in_tree() and root.get_visible_rect().encloses(label.get_global_rect()),"credit fits "+locale)
				labels.append(label.text)
			for credit in title.Credits:
				check(credit[0] in labels and credit[1] in labels,"credit shown "+credit[0])
			match locale:
				"zh_CN": tap(back)
				"en": _guide_key(KEY_ESCAPE)
				_: _secondary()
			await _settle()
			check(entry.has_focus() and not title.credits_view.visible, "credits return to title "+locale)
			_guide_key(KEY_ESCAPE)
			await _settle()
			check(title.more.has_focus() and title.start_button.visible, "menu: escape restores origin")
			var button: Button = title.start_button
			var load_button: Button = title.get_node("Menu/Load")
			var load_box := load_button.get_global_rect()
			var span := load_button.get_theme_font("font").get_string_size(tr(load_button.text),HORIZONTAL_ALIGNMENT_LEFT,-1,load_button.get_theme_font_size("font_size")).x
			check(span+load_button.get_theme_stylebox("normal").get_minimum_size().x <= load_box.size.x, "load caption fits beside icon "+locale)
			check(load_box.position.x-button.get_global_rect().end.x == 16 and title.more.global_position.x-load_box.end.x == 16,"home action gutters "+locale)
			var text := button.get_theme_font("font").get_string_size(tr(button.text),HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size"))
			check(text.x + button.get_theme_stylebox("normal").content_margin_left <= button.get_node("Arrow").position.x, "start clears arrow " + locale)
	Language.apply("zh_CN")
	tap(title.more)
	await _settle()
	tap(title.get_node("Menu/Help"))
	await _settle()
	var guide = title.get_node("FieldGuide")
	check(guide.back.is_visible_in_tree() and guide.page == Guide.Page.HELP, "help opens directly")
	tap(guide.tabs[Guide.Page.BINDINGS])
	await _settle()
	check(guide.index.get_item_icon(0) != null and guide.active.has("variants"), "guide uses gear marks")
	await _check_index_swipe(guide)
	tap(guide._arrows[0])
	await _settle()
	var last: int = guide.results.size()-1
	check(guide._row == last and guide.index.is_selected(last), "guide: previous wraps to final entry")
	var offset: float = guide.index.get_v_scroll_bar().value
	check(offset > 0,"guide: active entry brought into view")
	tap(guide.tabs[Guide.Page.HELP])
	await _settle()
	guide.search.text = "魔法"
	guide.search.text_changed.emit(guide.search.text)
	await _settle()
	check(guide.results.size() > 1,"guide: multiple search hits")
	tap(guide._arrows[1])
	await _settle()
	var entry: Dictionary = guide.active
	tap(guide.tabs[Guide.Page.BINDINGS])
	await _settle()
	check(guide._row == last and is_equal_approx(guide.index.get_v_scroll_bar().value,offset), "guide: restores index position")
	tap(guide.tabs[Guide.Page.HELP])
	await _settle()
	check(guide.search.text == "魔法" and guide.active == entry and guide._row == 1, "guide: category remembers its search and selection")
	_secondary()
	await _settle()
	check(guide.search.text.is_empty() and guide.active == entry and guide.results.size() == guide.cache[Guide.Page.HELP].size(), "guide: clear search preserves current article")
	await _check_reader(guide)
	guide.search.text = "zzzzzzzz"
	guide.search.text_changed.emit(guide.search.text)
	check(guide.active.is_empty() and guide._arrows[0].disabled and guide._arrows[1].disabled, "guide: empty search disables both directions")
	tap(guide.back)
	await _settle()
	tap(title.back_button)
	await _settle()
	tap(title.get_node("Menu/Load"))
	await _settle()
	var load_menu = title.get_node("SaveMenu")
	for extent in [Vector2i(1024,640),Vector2i(1280,720),Vector2i(1280,960)]:
		root.size = extent
		await _settle()
		await _check_slots(load_menu)
	_guide_key(KEY_HOME)
	check(load_menu.page == 0, "save: Home opens first page")
	await _settle()
	var start: Vector2 = load_menu.rows[1].get_global_rect().get_center()
	finger(0,start,true)
	drag(0,start-Vector2(96,0))
	finger(0,start-Vector2(96,0),false)
	await _settle()
	check(load_menu.page == 1 and not load_menu.pending,"save: horizontal swipe turns page without choosing")
	_guide_key(KEY_END)
	check(load_menu.page == 5, "save: End opens last page")
	await _settle()
	tap(load_menu.back)
	await _settle()
	check(title.get_node("Menu/Load").has_focus(), "restore load focus")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await _settle()
	var hud = current_scene.get_node("Overlay/Location")
	var menu = hud.get_node("PauseMenu")
	tap(hud.console.pause_button)
	await _settle()
	check(paused and menu.spread.visible, "pause by touch")
	_check_controls(menu.spread)
	check(menu.commands.get_global_rect().end.x < menu.home.global_position.x, "separate action and options columns")
	check(menu.current_room.text == hud.console.location.text and menu.elapsed.text == hud.console.run_clock.text, "pause reflects HUD")
	var stamp: float = current_scene.run_seconds
	for via_button in [true,false]:
		tap(menu.catalog)
		await _settle()
		var book = menu.get_node("FieldGuide")
		check(paused and not menu.panel.visible and book.back.text == "返回暂停菜单","pause: field guide overlays paused run")
		check(root.get_visible_rect().encloses(book.back.get_global_rect()), "pause: guide back button on screen")
		var alert = current_scene.get_node("PatrolEncounter").alert
		var prior: int = alert.value
		check(book.preview_alert == prior, "pause: guide starts at current alert")
		tap(book.tabs[Guide.Page.TRAPS])
		await _settle()
		var controls: Array = book.reader.find_children("*","Button",true,false).filter(func(b):return b.accessibility_name.begins_with("警戒 "))
		check(controls.size() == 4, "pause: pressure plate alert options")
		if not controls.is_empty():
			tap(controls.front() if prior >= 70 else controls.back())
			await _settle()
			check(book.preview_alert != prior and alert.value == prior and paused, "pause: preview never changes run alert")
		tap(book.tabs[Guide.Page.ITEMS])
		await _settle()
		book.search.text = "锐利的针"
		book.search.text_changed.emit(book.search.text)
		await _settle()
		check(book.page == Guide.Page.ITEMS and book.results.size() == 1 and book.active.title == "锐利的针","pause: search current catalog")
		_secondary()
		await _settle()
		check(book.search.text.is_empty() and paused and not menu.panel.visible,"pause: first back clears search")
		if via_button: tap(book.back)
		else: _secondary()
		await _settle()
		check(not menu.has_node("FieldGuide") and menu.catalog.has_focus() and menu.panel.visible and paused and current_scene.run_seconds == stamp,"pause: guide returns to catalog button without advancing run")
	for action in [menu.save_button,menu.load_button]:
		tap(action)
		await _settle()
		var slots = menu.get_node("SaveMenu")
		check(slots.saving == (action == menu.save_button) and not menu.panel.visible, "open slots from pause")
		await _check_slots(slots)
		if slots.saving:
			slots.rows[22].grab_focus()
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed = true
			root.push_input(wheel,true)
			await _settle()
			check(slots.page == 0 and slots.rows[2].has_focus(), "save: wrap preserves focused column")
			await _check_history(slots)
			_secondary()
		else:
			tap(slots.back)
		await _settle()
		check(paused and current_scene.run_seconds == stamp and action.has_focus(), "return to pause without advancing time")
	for code in [KEY_F5,KEY_F9]:
		_guide_key(code)
		await _settle()
		var picker = menu.get_node("SaveMenu")
		check(picker.saving==(code==KEY_F5) and paused and not picker.pending,"pause: shortcut only opens picker")
		_secondary()
		await _settle()
	tap(menu.abandon)
	await _settle()
	_check_controls(menu.confirmation)
	check(menu.save_first.is_visible_in_tree() and menu.cancel_abandon.has_focus(),"pause: exit offers save with safe focus")
	tap(menu.save_first)
	await _settle()
	var before_exit = menu.get_node("SaveMenu")
	check(before_exit.saving and paused,"pause: open save before leaving")
	_secondary()
	await _settle()
	check(menu.confirmation.visible and menu.save_first.has_focus(),"pause: backing out restores save-first focus")
	_secondary()
	await _settle()
	check(menu.abandon.has_focus() and paused and current_scene.run_seconds == stamp,"pause: nested back preserves run")
	tap(menu.resume)
	await _settle()
	check(not paused and not menu.visible, "resume")
	print("MENU LAYOUT ",checks," checks ",errors," errors")
	quit(int(errors > 0))
