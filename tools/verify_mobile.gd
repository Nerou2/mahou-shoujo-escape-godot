extends "res://tools/verify_touch.gd"

const Actor := preload("res://player/player.gd")
const PanelArt := preload("res://factory/portrait_panel.gd")
const Motion := preload("res://factory/portrait_motion.gd")
const Options := preload("res://factory/display_options.gd")

func back() -> void:
	current_scene.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame

func check_menu() -> void:
	preload("res://player/escape_progress.gd").profile_prefix = "user://mobile_%d_" % Time.get_ticks_usec()
	# The missing parent simulates a settings directory that cannot be written.
	Options.settings_path = "user://test_display_%d/display.cfg" % OS.get_process_id()
	Options.portrait_compat = false
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	var title = current_scene
	tap(current_scene.get_node("Menu/More"))
	await process_frame
	if not title.has_node("Menu/PortraitCompat"):
		title.get_node("Menu/Resolution").hide()
		title._add_compat_switch()
	await process_frame
	var credits := title.get_node("Menu/Credits") as Button
	tap(credits)
	await process_frame
	check(title.credits_view.is_visible_in_tree() and not credits.is_visible_in_tree(),"touch opens credits")
	await back()
	check(credits.is_visible_in_tree() and not title.credits_view.visible,"Android back returns from credits")
	var marker := title.get_node("Menu/MapMarker") as Button
	check(marker.text == "初版小人", "default original actor")
	var overhead := title.get_node("Menu/OverheadStanding") as CheckButton
	check(overhead.button_pressed and not overhead.get_global_rect().intersects(marker.get_global_rect()), "standing selector has its own hit area")
	tap(overhead)
	check(not Options.overhead_standing and Options.marker_style==Options.MarkerStyle.ORIGINAL, "standing view independent of actor style")
	tap(marker)
	check(marker.text == "海绵布丁版" and Options.pixel_enabled(), "PR4 from title")
	tap(marker)
	check(marker.text == "原版箭头" and not Options.pixel_enabled() and not FileAccess.file_exists(Options.settings_path), "map switch applies without storage")
	check(overhead.disabled and not overhead.button_pressed, "arrow retains standing preference")
	check(marker.get_tooltip().contains("尚未保存"), "temporary change indicated in tooltip")
	var button: CheckButton = title.get_node("Menu/PortraitCompat")
	tap(button)
	check(Options.portrait_compat and button.button_pressed and button.text == "立绘兼容模式", "compatibility switch applies without storage")
	check(DirAccess.make_dir_absolute(Options.settings_path.get_base_dir()) == OK, "restore settings directory")
	check(Options.store_option("window","size",Vector2i(1280,800)), "retry pending options on resolution change")
	var cfg := ConfigFile.new()
	check(Options.portrait_compat and cfg.load(Options.settings_path) == OK and cfg.get_value("portrait","compatibility",false), "compatibility switch persists")
	check(cfg.get_value("map","pixel_actor",true) == false and not marker.get_tooltip().contains("尚未保存"), "pending marker persists with portrait and window")
	check(not Options._saved_overhead(), "pending standing preference saved")
	check(not button.get_global_rect().intersects(marker.get_global_rect()), "portrait option clear of map switch")
	cfg.set_value("map","pixel_actor","redrawn")
	cfg.save(Options.settings_path)
	check(Options._saved_marker() == Options.MarkerStyle.ORIGINAL,"retired marker falls back to original")
	check(Options.store_option("map","pixel_actor",false),"restore arrow")
	title._open_saves()
	await back()
	check(title.get_node("Menu").visible, "back from saves")
	tap(title.back_button)
	tap(title.start_button)
	await create_timer(.35).timeout
	tap(current_scene.get_node("SaveMenu").rows[0])
	await scene_changed
	current_scene.hub.book()
	await back()
	check(not current_scene.hub.visible and current_scene.player.can_process(), "back from abilities")

func check_navigation(stage, hud) -> void:
	var pause = hud.get_node("PauseMenu")
	var panel = hud.console
	check(panel.auto_fold.button_pressed and not panel.status_rail.visible,"no empty status tray")
	stage.player.body.equip_binding(&"eyes",preload("res://player/restraint.gd").Kind.BLINDFOLD)
	await process_frame
	await process_frame
	check(panel.status_rail.is_visible_in_tree(),"equipment exposes compact effects")
	var strip = panel.sheet.effects
	for button in strip.buttons:
		if not button.is_visible_in_tree(): continue
		tap(button)
		await process_frame
		check(strip.caption.is_visible_in_tree() and not panel.drawer.visible,"touch reads vertical effect")
		await back()
		check(strip.selected < 0 and not strip.caption.visible and not paused,"back closes only effect detail")
		tap(button)
		break
	stage.player.body.remove_binding(&"eyes")
	await process_frame
	await process_frame
	check(not panel.status_rail.visible and strip.selected < 0,"last effect closes tray")
	tap(stage.minimap)
	await process_frame
	check(paused and stage.overview.visible, "open map")
	await back()
	check(not stage.overview.visible and not paused, "back closes only map")
	await back()
	check(pause.visible and paused, "back pauses play")
	var marker := pause.home.get_node("MapMarker") as Button
	check(not stage.player.marker.pixel_mode and marker.text == "原版箭头", "map and pause follow title marker")
	tap(marker)
	var cfg := ConfigFile.new()
	check(stage.player.marker.pixel_mode and marker.text == "初版小人", "pause switch updates actor")
	var overhead := pause.home.get_node("OverheadStanding") as CheckButton
	check(not overhead.disabled and not overhead.button_pressed, "pause restores independent standing view")
	var radius: float = stage.player.marker.shape.radius
	var reach: float = stage.player.marker.jump_guide_radius()
	tap(overhead)
	check(Options.overhead_standing and Options._saved_overhead() and Options.marker_style==Options.MarkerStyle.ORIGINAL, "pause persists standing view only")
	check(stage.player.marker.shape.radius==radius and stage.player.marker.jump_guide_radius()==reach,"standing view preserves collision and jump guide")
	for pose in Actor.Posture.values():
		check(stage.player.marker.uses_overhead(pose)==(pose==Actor.Posture.STANDING),"only standing uses the overhead view")
	check(cfg.load(Options.settings_path) == OK and cfg.get_value("map","pixel_actor",false), "pause marker persists")
	check(cfg.get_value("portrait","compatibility",false) and cfg.get_value("window","size") == Vector2i(1280,800), "map switch preserves other options")
	tap(marker)
	check(stage.player.marker.pixel_mode and marker.text == "海绵布丁版" and Options.marker_style == Options.MarkerStyle.PR4, "PR4 from pause")
	check(Options._saved_marker() == Options.MarkerStyle.PR4, "persist PR4 selection")
	DirAccess.remove_absolute(Options.settings_path)
	DirAccess.remove_absolute(Options.settings_path.get_base_dir())
	await back()
	check(not pause.visible and not paused and stage.get_node("InputDevice").using_touch, "resume without keyboard hints")
	stage.aimed_spell = stage.player.Talents.BURST
	await back()
	check(not stage.aimed_spell and not paused, "cancel aim before pause")
	hud.event_log.record("记录测试",&"info")
	hud.event_log._review()
	await back()
	check(not hud.event_log.expanded and not paused, "close log before pause")

func check_clip() -> void:
	var clip := preload("res://factory/art/qte/unbound_idle.res")
	var arrays := clip.surface_get_arrays(0)
	var motion := Motion.new()
	motion.set_clip(clip,preload("res://factory/art/qte/unbound_atlas.png"))
	var updated := clip.surface_get_arrays(0)
	check(motion.mesh == clip and updated[Mesh.ARRAY_VERTEX] == arrays[Mesh.ARRAY_VERTEX] and updated[Mesh.ARRAY_INDEX] == arrays[Mesh.ARRAY_INDEX], "clip keeps vertex addresses")
	check(updated[Mesh.ARRAY_COLOR].size() == clip.surface_get_array_len(0) and updated[Mesh.ARRAY_COLOR][0] == Color.WHITE, "animated clip uses neutral vertex color")
	motion.free()

# A transparent viewport distinguishes the actual figure from the decorated panel.
func sample(body, compat: bool) -> float:
	Options.portrait_compat = compat
	var vp := SubViewport.new()
	vp.size = Vector2i(222,820)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var panel := PanelArt.new()
	panel.framed = false
	panel.size = Vector2(vp.size)
	vp.add_child(panel)
	panel.show_equipment(body)
	var surface := panel.figure.surface
	check((surface.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR) == compat, "texture profile")
	var colors: PackedColorArray = surface.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check(colors.size() == surface.mesh.surface_get_array_len(0) and colors.count(Color.WHITE) == colors.size(), "standing mesh uses neutral vertex color")
	await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var pixels := [0,0,0]
	var light := 0.0
	for y in range(0,img.get_height(),3):
		for x in range(0,img.get_width(),3):
			var c := img.get_pixel(x,y)
			if c.a < 0.75: continue
			if c.v > 0.10: pixels[floori(y / 274.0)] += 1
			light += c.v
	check(pixels.min() > 500, "non-black pixels in all three portrait regions")
	print("PORTRAIT ",compat," ",pixels," ",light)
	vp.queue_free()
	return light

func run() -> void:
	check(not is_quit_on_go_back(), "Android back does not quit the running scene")
	await check_menu()
	change_scene_to_file(preload("res://factory/save_slots.gd").DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var hud = stage.get_node("Overlay/Location")
	await check_navigation(stage,hud)
	check_clip()
	if DisplayServer.get_name() != "headless":
		var normal := await sample(stage.player.body,false)
		var simple := await sample(stage.player.body,true)
		check(normal > 0 and absf(simple - normal) < normal * 0.15, "compatible portrait retains brightness")
	unload_current_scene()
	await create_timer(0.4).timeout
	print("MOBILE ",checks," checks ",errors," errors")
	quit(int(errors > 0))
