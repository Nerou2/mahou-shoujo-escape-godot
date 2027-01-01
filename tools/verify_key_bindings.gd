extends "res://tools/verify_touch.gd"

const Keys := preload("res://factory/key_bindings.gd")
const Options := Keys.Options
const Help := preload("res://factory/guide_help.gd")

func key_event(code: Key, down := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	return event

func press_key(code: Key) -> void:
	for down in [true,false]:
		Input.parse_input_event(key_event(code,down))
		Input.flush_buffered_events()

func run() -> void:
	var file := "user://test_keys_%d.cfg" % OS.get_process_id()
	Options.settings_path = file
	var manager := root.get_node("KeyboardBindings") as Keys
	manager.reload_keys()
	check(Keys.valid(Keys.defaults), "defaults valid")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	check(Keys.matches(key_event(KEY_T),&"miracle") and not key_event(KEY_T).is_action("transfer_item"), "T belongs only to transformation")
	check(Keys.label(&"transfer_item").is_empty() and pad.is_action_pressed("transfer_item"), "unbound keyboard transfer keeps gamepad A")
	check(Keys.allowed(KEY_NONE,&"transfer_item") and not Keys.allowed(KEY_NONE,&"miracle"), "only transfer can be unbound")
	var help := str(Help.topics(false))
	check("按 T 变身" in help and "点「换位」再选去向" in help and "按  选择去向" not in help, "default guide uses pointer transfer")
	for code in [KEY_HOME, KEY_END, KEY_PAGEUP, KEY_PAGEDOWN, KEY_BACKSPACE, KEY_EQUAL, KEY_MINUS, KEY_0, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_KP_0]:
		var reserved := Keys.defaults.duplicate()
		reserved[&"map"] = code
		check(not manager.save_layout(reserved), "map rejects navigation key %d" % code)
	var legacy := {"map":KEY_HOME, "interact":KEY_M, "punch":KEY_X, "kick":KEY_SPACE, "transfer_item":KEY_I, "use_remote":KEY_T}
	check(Options.store_option("keyboard", "bindings", legacy), "legacy fixture")
	manager.reload_keys()
	check(Keys.valid(Keys.bindings) and Keys.bindings[&"interact"] == KEY_M and Keys.bindings[&"map"] not in Keys.MapCommands, "repair map only when M is taken")
	check(Keys.bindings[&"punch"] == KEY_X and Keys.bindings[&"interrupt"] != KEY_X,"preserve legacy X")
	check(Keys.bindings[&"kick"] == KEY_SPACE and Keys.bindings[&"arm_struggle"] != KEY_SPACE,"preserve legacy Space")
	check(Keys.bindings[&"use_remote"] == KEY_T and Keys.bindings[&"miracle"] != KEY_T and key_event(KEY_I).is_action("transfer_item"), "keep custom T and transfer keys on migration")
	check(manager.save_layout(Keys.defaults), "clear legacy fixture")
	check(Keys.bindings[&"arm_struggle"] == KEY_SPACE and Keys.conflict(Keys.defaults, &"arm_struggle", KEY_A) == &"move_west", "arm shortcut shares pick key but not movement")
	var font := preload("res://factory/art/fonts/body.otf")
	for key in [KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_KP_MULTIPLY, KEY_KP_DIVIDE, KEY_KP_PERIOD]:
		var caption := Keys.key_name(key)
		check(caption.length() == 4 and caption.begins_with("Num"), "short keypad label")
		for box in [Vector2i(42,25), Vector2i(56,18), Vector2i(70,19)]:
			var points := Keys.fit_key(font, caption, box.x, box.y)
			check(points >= 12 and font.get_string_size(caption,0,-1,points).x <= box.x, "key fits " + caption)
	var invalid := Keys.defaults.duplicate()
	invalid[&"interact"] = KEY_W
	check(not manager.save_layout(invalid) and Keys.bindings == Keys.defaults, "reject conflicting layout")
	check(Keys.conflict(Keys.defaults, &"pick_hit", KEY_P) == &"trial_pause", "trial conflict")
	check(Keys.conflict(Keys.defaults, &"pick_hit", KEY_E) == &"", "field and trial can share")
	check(Keys.key_name(KEY_COMMA) == "," and Keys.key_name(KEY_SPACE) == "空格", "short labels")
	check(Options.store_option("map", "pixel_actor", false), "unrelated preference")
	for action in ProjectSettings.get_property_list():
		var path := String(action.name)
		if not path.begins_with("input/") or path.begins_with("input/ui_"): continue
		var events: Array = ProjectSettings.get_setting(path).events
		if not events.is_empty() and events[0] is InputEventKey:
			check(Keys.defaults.has(path.trim_prefix("input/")), "configurable "+path)
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	tap(current_scene.get_node("Menu/More"))
	await process_frame
	tap(current_scene.get_node("Menu/Audio"))
	await process_frame
	var menu = current_scene.get_node("AudioMenu")
	await process_frame
	var before: Rect2 = menu.keys_tab.get_global_rect()
	tap(menu.keys_tab)
	await process_frame
	await process_frame
	check(before.is_equal_approx(menu.keys_tab.get_global_rect()), "settings: tabs stay in place when switching pages")
	var kb = menu.keyboard
	check(kb.is_visible_in_tree() and not menu.audio_page.visible, "keyboard tab")
	tap(kb.tabs["交互"])
	await process_frame
	check(kb.buttons[&"map_marker"].is_visible_in_tree() and Keys.label(&"map_marker")=="鼠标中键","marker default")
	check(kb.grid.get_combined_minimum_size().y<=358,"marker fits interaction page")
	check(kb.caps[&"transfer_item"].text=="未绑定", "show unbound transfer in settings")
	tap(kb.buttons[&"transfer_item"])
	press_key(KEY_T)
	check(kb.listening==&"transfer_item" and "变身" in kb.status.text and Keys.label(&"miracle")=="T", "unbound transfer cannot displace transformation")
	press_key(KEY_I)
	manager.reload_keys()
	check(key_event(KEY_I).is_action("transfer_item") and pad.is_action_pressed("transfer_item") and "按 I 选择去向" in str(Help.topics(false)), "custom keyboard transfer, pad and guide")
	kb._restore_one(&"transfer_item")
	manager.reload_keys()
	check(not key_event(KEY_I).is_action("transfer_item") and pad.is_action_pressed("transfer_item") and Keys.bindings==Keys.defaults, "restore only keyboard transfer")
	tap(kb.tabs["战斗"])
	await process_frame
	tap(kb.buttons[&"miracle"])
	press_key(KEY_I)
	manager.reload_keys()
	check(Keys.matches(key_event(KEY_I),&"miracle") and "按 I 变身" in str(Help.topics(false)) and "按 I 变身" not in str(Help.topics(true)), "transformation rebinding updates desktop guide")
	kb._restore_one(&"miracle")
	tap(kb.tabs["交互"])
	await process_frame
	tap(kb.buttons[&"map_marker"])
	press_key(KEY_HOME)
	check(kb.listening==&"map_marker" and kb.status.text=="该键用于地图操作","marker map shortcut conflict")
	press_key(KEY_W)
	check(kb.listening==&"map_marker" and Keys.label(&"move_north")=="W","no mouse swap into movement")
	press_key(KEY_F11)
	manager.reload_keys()
	check(Keys.bindings[&"map_marker"]==KEY_F11,"marker key persists")
	kb.listen(&"map_marker")
	var side := InputEventMouseButton.new()
	side.button_index = MOUSE_BUTTON_XBUTTON1
	side.pressed = true
	root.push_input(side,true)
	manager.reload_keys()
	check(Keys.bindings[&"map_marker"]==-MOUSE_BUTTON_XBUTTON1,"marker side button persists")
	kb._restore_one(&"map_marker")
	manager.reload_keys()
	check(Keys.bindings==Keys.defaults,"marker restore")
	kb.listen(&"map")
	press_key(KEY_HOME)
	check(kb.listening == &"map" and kb.status.text == "该键用于地图操作" and Keys.label(&"map") == "M", "map conflict explained")
	press_key(KEY_ESCAPE)
	tap(kb.tabs["移动"])
	await process_frame
	press_key(KEY_PAGEUP)
	check(kb.page=="小游戏","keys: previous group via page up")
	press_key(KEY_PAGEDOWN)
	check(kb.page=="移动","keys: next group via page down")
	tap(kb.lookup)
	press_key(KEY_R)
	var hit := root.gui_get_focus_owner()
	check(kb.lookup.button_pressed and "1 /" in kb.status.text,"keys: shared key lookup")
	press_key(KEY_R)
	check(root.gui_get_focus_owner()!=hit and Keys.bindings==Keys.defaults,"keys: lookup cycles without edits")
	press_key(KEY_ESCAPE)
	check(not kb.cancel.visible and kb.lookup.has_focus(),"keys: exit lookup without leaving settings")
	tap(kb.tabs["移动"])
	await process_frame
	await process_frame
	check(kb.reset.disabled, "reset disabled at defaults")
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.position = kb.grid.get_global_rect().get_center()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	root.push_input(wheel,true)
	check(kb.page == "小游戏","keys: wheel wraps to final group")
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	root.push_input(wheel,true)
	await process_frame
	await process_frame
	check(kb.page == "移动","keys: wheel returns to movement")
	tap(kb.buttons[&"move_north"])
	press_key(KEY_UP)
	check(kb.listening == &"move_north" and not kb.confirm.visible, "arrow reserved")
	press_key(KEY_ESCAPE)
	check(kb.listening == &"" and kb.is_visible_in_tree(), "escape cancels capture")
	tap(kb.buttons[&"move_north"])
	press_key(KEY_S)
	await process_frame
	await process_frame
	check(kb.caps[&"move_north"].text == "W → S", "preview exchange")
	check(kb.caps[&"move_south"].text == "S → W" and Keys.label(&"move_south") == "S", "preview second binding without committing")
	check(kb.confirm.visible and Keys.label(&"move_north") == "W", "conflicting key needs confirmation")
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().is_empty():
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("keys.png"))
	tap(kb.confirm)
	check(Keys.label(&"move_north") == "S" and Keys.label(&"move_south") == "W", "swap")
	await process_frame
	await process_frame
	tap(kb.restores[&"move_north"])
	check(kb.confirm.visible and Keys.label(&"move_north") == "S","keys: individual restore previews collision")
	press_key(KEY_ESCAPE)
	tap(kb.buttons[&"move_north"])
	press_key(KEY_E)
	check("交互" in kb.status.text and kb.confirm.visible,"keys: cross-page conflict")
	await process_frame
	await process_frame
	tap(kb.confirm)
	check(Keys.label(&"interact") == "S","keys: cross-page exchange")
	tap(kb.tabs["战斗"])
	await process_frame
	await process_frame
	tap(kb.undo)
	check(kb.page == "移动" and Keys.label(&"interact") == "E" and Keys.label(&"move_north") == "S","keys: undo restores both pages")
	await process_frame
	await process_frame
	tap(kb.redo)
	check(Keys.label(&"interact")=="S" and Keys.label(&"move_north")=="E","keys: redo exchanges both bindings")
	tap(kb.undo)
	check(Keys.label(&"interact")=="E" and kb.redo.visible,"keys: redo remains available")
	check(Keys.fall_code(key_event(KEY_S)) == KEY_W and Keys.fall_label(KEY_W) == "S", "balance uses directions")
	check(key_event(KEY_UP).is_action("move_north"), "arrow preserved")
	for action in Keys.defaults:
		if not InputMap.has_action(action): continue
		var original: Array = ProjectSettings.get_setting("input/"+action).events
		for i in range(1,original.size()):
			check(InputMap.action_has_event(action, original[i]), "secondary retained "+action)
	tap(kb.tabs["交互"])
	await process_frame
	await process_frame
	tap(kb.buttons[&"interact"])
	press_key(KEY_Y)
	check(kb.future.is_empty() and not kb.redo.visible,"keys: new edit clears redo")
	check(key_event(KEY_Y).is_action("interact") and not key_event(KEY_E).is_action("interact"), "new interaction replaces old")
	await process_frame
	await process_frame
	tap(kb.restores[&"interact"])
	check(Keys.label(&"interact") == "E" and Keys.label(&"move_north") == "S","keys: single restore leaves movement alone")
	var undo := key_event(KEY_Z)
	undo.ctrl_pressed = true
	root.push_input(undo,true)
	undo.pressed = false
	root.push_input(undo,true)
	check(Keys.label(&"interact") == "Y","keys: undo single restore")
	await process_frame
	await process_frame
	check("按住 Y" in str(Help.topics(false)), "help uses new key")
	tap(kb.buttons[&"map"])
	press_key(KEY_N)
	tap(kb.tabs["法术栏"])
	await process_frame
	await process_frame
	tap(kb.buttons[&"spell_1"])
	press_key(KEY_O)
	check(Keys.spell_codes[0] == KEY_O, "spell slot key")
	press_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	check(not current_scene.has_node("AudioMenu"), "escape returns to title")
	var cfg := ConfigFile.new()
	check(cfg.load(file) == OK and not cfg.get_value("map","pixel_actor",true), "preserve unrelated preferences")
	Options.settings_path = file + ".empty"
	manager.reload_keys()
	check(Keys.bindings == Keys.defaults, "fresh preferences use defaults")
	Options.settings_path = file
	manager.reload_keys()
	check(Keys.label(&"interact") == "Y" and Keys.spell_codes[0] == KEY_O, "persisted layout reloaded")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await process_frame
	press_key(KEY_M)
	check(not current_scene.overview.visible, "old key no longer opens map")
	press_key(KEY_N)
	check(current_scene.overview.visible and paused, "new key opens map")
	press_key(KEY_N)
	await process_frame
	check(not current_scene.overview.visible and not paused, "new key closes map")
	var pause = current_scene.get_node("Overlay/Location/PauseMenu")
	check(pause.open_menu(), "pause")
	await process_frame
	await process_frame
	tap(pause.home.get_node("Audio"))
	await process_frame
	menu = pause.get_node("AudioMenu")
	tap(menu.keys_tab)
	await process_frame
	await process_frame
	kb = menu.keyboard
	check(kb.caps[&"move_north"].text == "S", "pause displays saved change")
	tap(kb.buttons[&"move_north"])
	press_key(KEY_I)
	check(Keys.label(&"move_north") == "I" and paused, "capture in pause")
	tap(kb.buttons[&"posture_crouch"])
	press_key(KEY_F8)
	check(key_event(KEY_F8).is_action_pressed("posture_crouch") and not key_event(KEY_F4).is_action_pressed("posture_crouch"), "replace function key")
	await process_frame
	tap(kb.reset)
	press_key(KEY_ESCAPE)
	check(Keys.label(&"move_north") == "I" and kb.is_visible_in_tree(), "cancel reset")
	await process_frame
	await process_frame
	tap(kb.reset)
	await process_frame
	await process_frame
	tap(kb.confirm)
	manager.reload_keys()
	check(Keys.bindings == Keys.defaults and key_event(KEY_E).is_action("interact"), "reset saved")
	press_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	check(paused and pause.panel.visible, "back stays paused")
	pause._resume()
	press_key(KEY_M)
	check(current_scene.overview.visible, "map reset without restart")
	if current_scene.overview.visible: press_key(KEY_M)
	unload_current_scene()
	await create_timer(0.6).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("KEYS ",checks," checks ",errors," errors")
	quit(int(errors>0))
