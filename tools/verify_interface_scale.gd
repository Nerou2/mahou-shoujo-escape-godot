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
	var lower: HSlider = menu.opacity_sliders[0]
	var right: HSlider = menu.opacity_sliders[1]
	check(lower.value == 100 and right.value == 100,"HUD opacity defaults")
	for index in Options.UI_SIZES.size():
		await tap(menu.scale_choices[index])
		var percent: int = Options.UI_SIZES[index]
		check(Options.ui_percent==percent and is_equal_approx(root.content_scale_factor,percent/100.0),"settings apply %d" % percent)
		check(absf(root.get_visible_rect().size.x*root.content_scale_factor-1440)<2,"scaled logical viewport")
		check(root.get_visible_rect().encloses(menu.video_page.get_global_rect()),"video options visible")
		check_commands(panel)
	await snapshot("settings")
	var field: Rect2 = panel.Playfield.rect(root.get_visible_rect().size)
	var previewed := [false]
	lower.drag_started.connect(func(): previewed[0] = pause.self_modulate.a == 0)
	await tap(lower)
	check(previewed[0],"drag reveals HUD without pause dimming")
	var render_area: Rect2 = panel.Playfield.render_rect(root.get_visible_rect().size)
	check(render_area.size.x == field.size.x and render_area.end.y == root.get_visible_rect().end.y,"extend only below bottom bar")
	check(lower.value == 50 and right.value == 100,"touch changes only bottom opacity")
	var bottom := [panel.dock,panel.item_dock,panel.spell_dock,panel.poses,panel.moves,panel.spells.actions,panel.bag]
	var sidebar := [panel.side,panel.anatomy,panel.gear_surface,panel.tab,panel.auto_fold,panel.status_rail,panel.bead_view,panel.portrait_flip,panel.opacity_rail]
	for control in bottom:
		check(is_equal_approx(control.modulate.a,.5),"bottom opacity " + control.name)
	for control in sidebar:
		check(control.modulate.a == 1,"sidebar unaffected " + control.name)
	var rail := right.get_global_rect()
	await drag(rail.get_center(),rail.position + Vector2(rail.size.x*.28,rail.size.y*.5))
	check(right.value > 20 and right.value < 35 and lower.value == 50,"separate right drag")
	var chosen := Vector2i(int(lower.value),int(right.value))
	for control in sidebar:
		check(is_equal_approx(control.modulate.a,right.value/100.0),"sidebar opacity " + control.name)
	check(is_equal_approx(panel.portrait.self_modulate.a,right.value/100.0) and panel.portrait.modulate.a == 1,"only the portrait frame fades")
	var room = stage.get_node("RoomSight")
	var camera: Transform2D = room.get_canvas_transform().affine_inverse()
	check(room._shadow_view.is_equal_approx(camera * root.get_visible_rect()),"map and shadows extend below both bars while paused")
	check(room._view.is_equal_approx(camera * field),"HUD preview preserves sight limits")
	for section in [panel.top_bar,panel.room_plate,panel.map_header,panel.shift_home]:
		check(section.modulate.a == 1 and section.self_modulate.a == 1,"top bar opacity independent of sidebar")
	check(pause.self_modulate.a == 1,"pause backdrop unaffected")
	check(panel.Playfield.render_rect(root.get_visible_rect().size) == root.get_visible_rect(),"both translucent panels render over the scene")
	check(panel.Playfield.rect(root.get_visible_rect().size) == field,"opacity keeps the gameplay area fixed")
	await snapshot("opacity")
	menu._back()
	await settle()
	Options.settings_path = path
	check(Options.hud_opacity == chosen,"both opacities saved on quick exit")
	check(Options.ui_percent == 120,"scale retained")
	pause._resume()
	await settle()
	await snapshot("hud")
	var objective: Rect2 = stage.mission.get_global_rect()
	check(objective.end.x <= stage.miracle.button.global_position.x-4 and not objective.intersects(mini.get_global_rect()),"mission clears shortcuts after moving map")
	check(mini._bounds.grow(.1).encloses(mini.get_global_rect()),"resized viewport contains minimap")
	check(not mini.get_global_rect().intersects(stage.mission.get_global_rect()),"map clears objective")
	await drag(mini.get_global_rect().get_center(),Vector2(-100,-400))
	check(mini.position.is_equal_approx(mini._bounds.position) and not paused,"map stops at field edge")
	await drag(mini.get_global_rect().get_center(),root.get_visible_rect().end)
	check(not panel.bag.item_row.visible,"map drag leaves the field clear")
	point_at(panel.bag.get_global_rect().get_center())
	await settle()
	var tray: Rect2 = panel.bag.item_row.get_global_rect()
	check(panel.bag.item_row.is_visible_in_tree() and tray.has_area(),"item tray reopens from the scaled inventory")
	check(not mini.get_global_rect().intersects(tray),"bottom right placement clears the active item tray")
	check(pause.open_menu(),"reopen settings at full size")
	await settle()
	await tap(pause.home.get_node("Audio"))
	menu = pause.get_node("AudioMenu")
	await tap(menu.video_tab)
	check(menu.opacity_sliders[0].value == chosen.x and menu.opacity_sliders[1].value == chosen.y,"reopen opacity controls")
	await tap(menu.reset_minimap)
	check(Options.hud_opacity == chosen,"map reset leaves opacity alone")
	menu.opacity_sliders[0].value = 0
	menu.opacity_sliders[1].value = 0
	for control in bottom + sidebar:
		check(control.modulate.a == 0,"HUD fully transparent " + control.name)
	check(panel.portrait.self_modulate.a == 0 and panel.portrait.modulate.a == 1,"clear portrait frame without dimming figure")
	# The TextureRect owns layout. Its child mesh displays the portrait.
	check(panel.portrait.figure.modulate.a == 1,"portrait layer preserves its mesh")
	var mesh = panel.portrait.figure.surface
	check(mesh.modulate.a == 1 and mesh.self_modulate.a == 1,"portrait mesh stays opaque")
	menu._back()
	await settle()
	pause._resume()
	await settle()
	await snapshot("clear")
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
