extends SceneTree

const Options := preload("res://factory/display_options.gd")
const Terms := preload("res://factory/terms.gd")
const Menu := preload("res://factory/terms_menu.gd")
const Build := preload("res://player/talent_build.gd")

func _initialize() -> void:
	run.call_deferred()

func _settle() -> void:
	for i in 20: await process_frame

func _click(button: Button) -> void:
	assert(button.is_visible_in_tree())
	for press in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = press
		root.push_input(event,true)
		await process_frame
	await _settle()

func _check_terms(active: bool) -> void:
	var menu := Menu.new()
	menu.build = Build.new()
	menu.alert = 90
	menu.selected = {Terms.K9Terms.KEY:2,"shock_detection":1}
	menu.presets = preload("res://factory/terms_presets.gd").new()
	root.add_child(menu)
	menu.page(7)
	await _settle()
	assert(menu.options.has(Terms.K9Terms.KEY) == active)
	assert(menu.selected.has(Terms.K9Terms.KEY) == active)
	assert(menu.options.has("shock_detection") == active)
	# K9 tier 2 uses its own starting kit without the shock collar.
	assert(not menu.selected.has("shock_detection"))
	if active:
		assert(menu.options.shock_detection.more.disabled)
		menu.toggle(Terms.K9Terms.KEY,1)
		menu.toggle("shock_detection",1)
		assert(menu.selected.has("shock_detection"))
	menu.set_alert(0)
	assert(not menu.selected.has("shock_detection"))
	if active:
		assert(menu.options.shock_detection.more.disabled)
		menu.set_alert(90)
		menu.toggle("shock_detection",1)
		assert(menu.selected.has("shock_detection"))
	var rules := preload("res://factory/alert_rules.gd").new()
	rules.value = 90
	var body := preload("res://player/body_parts.gd").new()
	assert(body.sample_kinds(&"neck").has(body.Binding.Kind.SHOCK_COLLAR) == active)
	rules.fit_uniform_piece(body,&"neck")
	assert(body.binding_at(&"neck").kind == (body.Binding.Kind.SHOCK_COLLAR if active else body.Binding.Kind.COLLAR))
	body.free()
	menu.queue_free()
	await process_frame

func run() -> void:
	Options.settings_path = "user://community-test-%d.cfg" % OS.get_process_id()
	assert(not Options.k9_enabled and Options.imbalance_fx == 0)
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await _settle()
	var entry = current_scene.get_node("Menu/Community")
	assert(not entry.get_global_rect().intersects(current_scene.get_node("Menu/Language").get_global_rect()))
	assert(root.get_visible_rect().encloses(entry.get_global_rect()))
	await _click(entry)
	var page = current_scene.get_node("CommunityMenu")
	assert(not entry.is_visible_in_tree())
	assert(not Options.moonlight_enabled)
	await _click(page.find_child("moonlight1",true,false))
	Options.settings_path = Options.settings_path
	assert(Options.moonlight_enabled and page.notice.text == "重启后生效")
	assert(not Options.shock_collar_enabled)
	assert(root.get_visible_rect().encloses(page.find_child("moonlight1",true,false).get_global_rect()))
	await _click(page.find_child("shock_collar1",true,false))
	await _click(page.find_child("k91",true,false))
	await _click(page.find_child("imbalance_fx1",true,false))
	Options.settings_path = Options.settings_path
	assert(Options.shock_collar_enabled and Options.k9_enabled and Options.imbalance_fx == 1)
	await _click(page.find_child("Back",true,false))
	assert(entry.has_focus())
	await _check_terms(true)
	await _click(entry)
	page = current_scene.get_node("CommunityMenu")
	await _click(page.find_child("imbalance_fx2",true,false))
	assert(Options.imbalance_fx == 2)
	assert(page.find_child("moonlight1",true,false).button_pressed)
	await _click(page.find_child("moonlight0",true,false))
	await _click(page.find_child("shock_collar0",true,false))
	await _click(page.find_child("k90",true,false))
	await _click(page.find_child("imbalance_fx0",true,false))
	var back := InputEventAction.new()
	back.action = &"ui_cancel"
	back.pressed = true
	root.push_input(back,true)
	await process_frame
	assert(entry.has_focus() and not current_scene.has_node("CommunityMenu"))
	Options.settings_path = Options.settings_path
	assert(not Options.k9_enabled and Options.imbalance_fx == 0)
	assert(not Options.moonlight_enabled)
	assert(not Options.shock_collar_enabled)
	await _check_terms(false)
	assert(Terms.valid({Terms.K9Terms.KEY:3}))
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await process_frame
	assert(current_scene.get_node("Overlay/Location").feedback == null)
	assert(not current_scene.player.has_node("K9Ending"))
	print("COMMUNITY PASS")
	quit()
