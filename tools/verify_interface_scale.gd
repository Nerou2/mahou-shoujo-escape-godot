extends "res://tools/verify_field_layout.gd"

const Options := preload("res://factory/display_options.gd")

func mouse(at: Vector2, down: bool, key := MOUSE_BUTTON_LEFT) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = key
	click.position = at
	click.pressed = down
	root.push_input(click,true)

func drag(start: Vector2, end: Vector2) -> void:
	mouse(start,true)
	var move := InputEventMouseMotion.new()
	move.position = end
	move.relative = end-start
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move,true)
	mouse(end,false)
	await settle()

func touch(id: int, point: Vector2, action: String) -> void:
	var event: InputEvent = InputEventScreenDrag.new() if action=="move" else InputEventScreenTouch.new()
	event.index = id
	event.position = root.get_final_transform() * point
	if event is InputEventScreenTouch: event.pressed = action=="down"
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check_map_gestures(mini: Control) -> void:
	var start := mini.get_global_rect().get_center()
	var end := start + Vector2(60,-100)
	touch(0,start,"down")
	touch(0,end,"move")
	touch(0,end,"up")
	await settle()
	check(not paused and mini.get_global_rect().get_center().distance_to(end)<2,"one finger moves map")
	var left := end - Vector2(33,0)
	var right := end + Vector2(33,0)
	touch(0,left,"down")
	touch(1,right,"down")
	right.x += 30
	touch(1,right,"move")
	touch(1,right,"up")
	touch(0,left,"up")
	await settle()
	check(not paused and mini.scale.x>1.35 and Options.minimap_layout.z==mini.scale.x,"two fingers resize map without opening")

func snapshot(title: String) -> void:
	if not "shots" in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("factory-scale-"+title+".png"))

func check_commands(panel) -> void:
	var last := 0.0
	for part: Control in [panel.poses,panel.spell_dock,panel.moves,panel.bag]:
		var box := part.get_global_rect()
		check(box.position.x >= last-.01 and root.get_visible_rect().grow(.01).encloses(box),"scaled dock clears neighbours "+str(box)+" after "+str(last))
		last = box.end.x
	check(panel.meters.get_global_rect().end.x <= panel.run_clock.global_position.x,"scaled meters clear clock")
	check(panel.anatomy_list.get_global_rect().end.y <= panel.gear_surface.global_position.y+.1,"equipment fits above actions")

func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(1440,900)
	var path := "user://verify_interface_%d.cfg" % OS.get_process_id()
	Options.settings_path = path
	seed(142)
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var actor = stage.get_node("Player")
	actor.build.loadout.assign(actor.Talents.OPTIONS)
	actor.build.points = Vector3i(2,1,10)
	actor.build.skills[&"wave"] = 3
	actor.build.progress.tapes[&"miracle"] = actor.build.Skills.RARE_THRESHOLDS.back()
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var hud = stage.get_node("Overlay/Location")
	var panel = hud.console
	var mini = stage.minimap
	clear_equipment(actor.body)
	actor.body.equip_binding(&"thigh_root")
	await settle()
	await touch_layout(panel)
	await check_loaded_inventory(stage,panel)
	var before: Rect2 = mini.get_global_rect()
	mouse(before.get_center(),true)
	point_at(before.get_center()+Vector2(135,-66))
	check(mini.position != before.position,"map previews position during drag")
	mini.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	mouse(before.get_center()+Vector2(135,-66),false)
	check(mini.position.is_equal_approx(before.position) and not paused,"losing focus cancels drag without committing")
	await drag(before.get_center(),before.get_center()+Vector2(275,-155))
	check(not paused and mini.position.distance_to(before.position+Vector2(275,-155)) < 2,"minimap drag moves without opening")
	var grip: Vector2 = mini.get_global_rect().position + Vector2(mini.get_global_rect().size.x-10,10)
	await drag(grip,grip + Vector2(74,-50))
	check(not paused and mini.scale.x>1.25,"corner resizes minimap")
	var enlarged: float = mini.scale.x
	mouse(mini.get_global_rect().get_center(),true,MOUSE_BUTTON_WHEEL_UP)
	mouse(mini.get_global_rect().get_center(),false,MOUSE_BUTTON_WHEEL_UP)
	check(mini.scale.x>enlarged,"wheel resizes minimap")
	var stored := Options.minimap_layout
	Options.settings_path = path
	check(Options.minimap_layout.is_equal_approx(stored) and stored != Options.DEFAULT_MAP,"minimap saved")
	await tap(mini)
	check(stage.overview.visible and paused,"tap on moved map opens overview")
	stage.overview.dismissed.emit()
	await settle()
	var pause = hud.get_node("PauseMenu")
	check(pause.open_menu(),"pause for settings")
	await settle()
	await tap(pause.home.get_node("Audio"))
	var menu = pause.get_node("AudioMenu")
	await tap(menu.video_tab)
	for index in Options.UI_SIZES.size():
		await tap(menu.scale_choices[index])
		var percent: int = Options.UI_SIZES[index]
		check(Options.ui_percent==percent and is_equal_approx(root.content_scale_factor,percent/100.0),"settings apply %d" % percent)
		check(absf(root.get_visible_rect().size.x*root.content_scale_factor-1440)<2,"scaled logical viewport")
		check(root.get_visible_rect().encloses(menu.video_page.get_global_rect()),"video options visible")
		check_commands(panel)
	await snapshot("settings")
	Options.settings_path = path
	check(Options.ui_percent == 120,"scale retained")
	menu._back()
	await settle()
	pause._resume()
	await settle()
	await snapshot("hud")
	check(mini._bounds.grow(.1).encloses(mini.get_global_rect()),"resized viewport contains minimap")
	check(not mini.get_global_rect().intersects(stage.mission.get_global_rect()),"map clears objective")
	await drag(mini.get_global_rect().get_center(),Vector2(-100,-400))
	check(mini.position.is_equal_approx(mini._bounds.position) and not paused,"map stops at field edge")
	await drag(mini.get_global_rect().get_center(),root.get_visible_rect().end)
	var tray: Rect2 = panel.bag.item_row.get_global_rect()
	check(panel.bag.item_row.is_visible_in_tree() and tray.has_area(),"item tray remains visible while moving map")
	check(not mini.get_global_rect().intersects(tray),"bottom right placement clears the active item tray")
	check(pause.open_menu(),"reopen settings at full size")
	await settle()
	await tap(pause.home.get_node("Audio"))
	menu = pause.get_node("AudioMenu")
	await tap(menu.video_tab)
	await tap(menu.reset_minimap)
	menu._back()
	await settle()
	pause._resume()
	await settle()
	check(mini.position.x == 12 and mini.scale == Vector2.ONE and Options.minimap_layout==Options.DEFAULT_MAP,"reset restores map only")
	check(root.content_scale_factor > 1,"map reset keeps interface size")
	await check_map_gestures(mini)
	await tap(mini)
	check(paused and stage.overview.visible,"pinch followed by tap opens overview at maximum scale")
	var middle: Vector2 = stage.overview.size * .5
	await drag(middle,middle+Vector2(56,28))
	check(stage.overview._pan.is_equal_approx(Vector2(56,28)),"overview respects scaled pointer delta "+str(stage.overview._pan))
	await snapshot("overview")
	await tap(stage.overview._zoom_buttons[1])
	check(stage.overview._pan.is_zero_approx(),"reset overview after scaling interface")
	stage.overview.dismissed.emit()
	await settle()
	var mode: bool = actor.techniques.ranged
	await tap(panel.moves.mode)
	check(actor.techniques.ranged != mode,"scaled command receives touch")
	root.content_scale_size = Vector2i(1600,900)
	await settle()
	await drag(mini.get_global_rect().get_center(),mini.get_global_rect().get_center()+Vector2(0,160))
	check(stage.miracle.button.is_visible_in_tree() and not mini.get_global_rect().intersects(stage.miracle.button.get_global_rect()),"expanded minimap clears transformation control")
	check(mini._bounds.grow(.01).encloses(mini.get_global_rect()),"placement survives changing aspect ratio")
	check_commands(panel)
	await snapshot("wide")
	stage.queue_free()
	await settle()
	check(root.content_scale_factor==1,"leaving run restores title size")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("RESULT %d checks %d errors" % [checks,errors])
	quit(1 if errors else 0)
