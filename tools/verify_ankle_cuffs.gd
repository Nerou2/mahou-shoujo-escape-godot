extends "res://tools/verify_touch.gd"

const Portrait := preload("res://factory/portrait_panel.gd")
const Options := Portrait.StandingLayer.Options
const Cuffs := State.Binding.Kind.LEATHER_ANKLE_CUFFS

func _count_dye(frame: Image, area: Rect2i, navy := false) -> int:
	var count := 0
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			var pixel := frame.get_pixel(x, y)
			if pixel.a <= 0.5: continue
			if navy:
				if pixel.r < 0.25 and pixel.b - pixel.r > 0.10:
					count += 1
			elif pixel.r - maxf(pixel.g, pixel.b) > 0.14:
				count += 1
	return count

func _inspect(panel: Portrait, label: String, grade: int) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var pose := root.get_final_transform() * panel.figure.surface.get_global_transform_with_canvas()
	var margin := frame.get_pixelv(Vector2i(pose * Vector2(48, 2020)))
	check(margin.r8 < 230 and margin.g8 < 230, "cuff strip leaves the outer margin clear " + label)
	# Stop above the shoe ribbons, but include the raised edge at both calf motion extrema.
	for region in [Rect2(460, 1910, 130, 88), Rect2(228, 2010, 122, 90)]:
		var area := Rect2i(pose * region)
		var red := _count_dye(frame, area)
		var blue := _count_dye(frame, area, true)
		check(blue > 10 if grade == 4 else blue <= 2, "cuff dye " + label + " blue pixels " + str(blue))
		check(red > 10 if grade == 2 else red <= 2, "cuff dye " + label + " red pixels " + str(red))
	if not OS.get_cmdline_user_args().is_empty():
		var cutout := frame.get_region(Rect2i(pose * Rect2(184, 1580, 440, 832)))
		check(cutout.save_png(OS.get_cmdline_user_args()[0].path_join(label + ".png")) == OK, "capture " + label)

func _step_on_heels(grade: int) -> void:
	var traps = current_scene.traps
	var player = current_scene.player
	var body = player.body
	var cuff = body.binding_at(&"ankle")
	var wear: float = cuff.durability
	check(cuff.level == grade and cuff.has_lock and not body.wearing_heels, "locked cuffs before trap")
	var key = next_plate(traps,traps.Kind.HEELS)
	if key != null:
		var origin: Vector2 = player.global_position
		player.global_position = Vector2(key) * traps.GRID
		traps._physics_process(0.0)
		player.global_position = origin
		check(traps.spent.has(key) and body.wearing_heels, "heel trap fired")
		check(body.binding_at(&"ankle") == cuff and cuff.level == grade and cuff.has_lock and cuff.durability == wear, "trap keeps cuff, grade, lock and wear")
		return
	check(false, "missing unused heel plate")

func _check_flat_atlases() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(142, 466)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var panel := Portrait.new()
	view.add_child(panel)
	panel.set_process(false)
	panel.size = view.size
	panel.position.y = 0
	for target in ["ankle_cuffs", "equipped_legs", "foot_plate", "rope_legs", "metal_plates", "heel_plates", "toe"]:
		var body := Portrait.Body.new()
		match target:
			"ankle_cuffs": body.equip_binding(&"ankle", Cuffs)
			"equipped_legs": body.equip_binding(&"below_knee", State.Binding.Kind.BELT)
			"foot_plate": body.equip_binding(&"ankle", State.Binding.Kind.SHORT_ANKLE_SHACKLES)
			"rope_legs":
				body.primary_family = State.Binding.Family.ROPE
				body.equip_binding(&"mid_calf")
			"metal_plates": body.equip_binding(&"ankle", State.Binding.Kind.ANKLE_SHACKLES)
			"heel_plates": body.equip_binding(&"footwear")
			"toe": body.equip_binding(&"toes", State.Binding.Kind.TOE_CUFFS)
		panel.show_equipment(body)
		var slot: String = "foot_plate" if target == "toe" else target
		var good: Texture2D = panel.leg_material.get_shader_parameter(slot)
		var flat := Image.create(good.get_width(), good.get_height(), false, Image.FORMAT_RGBA8)
		flat.fill(Color.WHITE)
		panel.leg_material.set_shader_parameter(slot, ImageTexture.create_from_image(flat))
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		var white := 0
		for y in range(250, 466, 4):
			for x in [12, 130]:
				var pixel := frame.get_pixel(x, y)
				if pixel.r8 > 250 and pixel.g8 > 250 and pixel.b8 > 250: white += 1
		check(white < 3, "opaque replacement leaves leg margins clear " + target)
		panel.leg_material.set_shader_parameter(slot, good)
		body.free()
	view.free()

func _check_spread_strips(style: int) -> void:
	var previous := Options.fabric_style
	Options.fabric_style = style
	var view := SubViewport.new()
	view.size = Vector2i(670, 2422)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var panel := Portrait.new()
	view.add_child(panel)
	panel.set_process(false)
	panel.size = view.size
	var mat := panel.leg_material
	for kind: int in [State.Binding.Kind.ROPE, State.Binding.Kind.BELT, -1]:
		var rope := kind == State.Binding.Kind.ROPE
		var legs := Portrait.Body.new()
		legs.primary_family = State.Binding.Family.ROPE if rope else State.Binding.Family.LEATHER
		if kind != -1:
			for slot in [&"above_knee", &"below_knee"]:
				legs.equip_binding(slot, kind, false, false, rope, not rope)
		legs.equip_binding(&"ankle", State.Binding.Kind.SHORT_ANKLE_SHACKLES)
		panel.show_equipment(legs)
		var label := "%s/%s" % [style, kind]
		check(mat.get_shader_parameter("cuff_pose") == 5 and bool(mat.get_shader_parameter("worn_slots") & 4) == (kind != -1),
				"spread knee seam fixture " + label)
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		var origin := Vector2i(panel.figure.surface.get_global_transform_with_canvas().origin)
		# The first rope turn starts at 1509. Isolate the stocking above it.
		for x in [280, 310, 380, 420]:
			var top := origin + Vector2i(x, 1468)
			var level := image.get_pixelv(top).g8
			check(level > 170 and absi(level - image.get_pixelv(top + Vector2i.UP).g8) < 5,
					"continuous thigh at spread knee " + label + " " + str(x))
			# A smooth but over-bright band passes the one-pixel seam test.
			var lower := image.get_pixelv(top + Vector2i(0, 30))
			check(lower.g8 <= level + 8 and lower.b8 <= image.get_pixelv(top).b8 + 8,
					"thigh does not bleach before knee trim " + label + " " + str(x))
		legs.free()
	# Keep the atlas corner intact and corrupt only the spread strip, at HUD size.
	view.size = Vector2i(142, 466)
	panel.size = view.size
	var body := Portrait.Body.new()
	body.primary_family = State.Binding.Family.LEATHER
	body.equip_binding(&"ankle", Cuffs, false, false, true)
	body.equip_binding(&"footwear", State.Binding.Kind.HIGH_HEELS)
	panel.show_equipment(body)
	check(mat.get_shader_parameter("cuff_pose") == 1 and body.wearing_heels, "spread cuff and heel fixture")
	await RenderingServer.frame_post_draw
	var normal := view.get_texture().get_image()
	var atlas: Texture2D = mat.get_shader_parameter("ankle_cuffs")
	var partial := atlas.get_image()
	partial.clear_mipmaps()
	partial.fill_rect(Rect2i(0, 4, 1324, 512), Color.WHITE)
	partial.generate_mipmaps()
	mat.set_shader_parameter("ankle_cuffs", ImageTexture.create_from_image(partial))
	await RenderingServer.frame_post_draw
	var frame := view.get_texture().get_image()
	var pose := panel.figure.surface.get_global_transform_with_canvas()
	for point in [Vector2(48, 1550), Vector2(595, 1720), Vector2(48, 1890), Vector2(510, 1816)]:
		var pixel := Vector2i(pose * point)
		var light := normal.get_pixelv(pixel).g8
		check((light > 165 if point.x == 510 else light < 165) and absi(frame.get_pixelv(pixel).g8 - light) < 8,
				"partial atlas fallback preserves open stance " + str(point))
	body.free()
	view.free()
	Options.fabric_style = previous

func run() -> void:
	if DisplayServer.get_name() != "headless":
		for style in [Options.Fabric.PEARL, Options.Fabric.SKIN]:
			await _check_spread_strips(style)
	if DisplayServer.get_name() != "headless": await _check_flat_atlases()
	# The original crop started below the triangular tip of the right cuff.
	var tip := Rect2i(527, 485, 31, 20)
	check(_count_dye(Portrait.AnkleCuffs.get_image(), tip) > 100, "original red cuff tip")
	check(_count_dye(Portrait.NavyAnkles.get_image(), tip) == 0, "dyed cuff tip")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	var body = current_scene.player.body
	for site in body._worn.keys():
		body.unlock(site)
		body.take_off(site)
	body.primary_family = State.Binding.Family.LEATHER
	body.equip_binding(&"below_knee", State.Binding.Kind.BELT, false, true, true)
	var panel: Portrait = hud.console.portrait
	panel.set_process(false)
	for grade in [2, 3, 4]:
		body.equip_binding(&"ankle", Cuffs, false, true, grade == 3, grade == 4)
		for heels in [false, true]:
			if heels:
				_step_on_heels(grade)
			check(panel.leg_material.get_shader_parameter(&"cuff_pose") == 1, "spread pose")
			check(panel.leg_material.get_shader_parameter(&"cuff_level") == grade, "portrait matches cuff level")
			check(panel.leg_material.get_shader_parameter(&"wearing_heels") == heels, "portrait matches footwear")
			if DisplayServer.get_name() != "headless":
				for phase in [0.0, 3.08, 6.03]:
					panel.idle_time = phase
					panel._process(0.0)
					await _inspect(panel, "cuff_%d_%d_%d" % [int(heels), grade, phase], grade)
				var atlas = panel.leg_material.get_shader_parameter(&"ankle_cuffs")
				var missing := Image.create(4, 4, false, Image.FORMAT_RGBA8)
				missing.fill(Color.WHITE)
				panel.leg_material.set_shader_parameter(&"ankle_cuffs", ImageTexture.create_from_image(missing))
				await _inspect(panel, "fallback_%d_%d" % [int(heels), grade], grade)
				panel.leg_material.set_shader_parameter(&"ankle_cuffs", atlas)
		# A grade change while the shoe plate is already visible must refresh it too.
		if grade == 4 and DisplayServer.get_name() != "headless":
			body.equip_binding(&"ankle", Cuffs, false, true, true)
			await _inspect(panel, "cuff_while_shod", 3)
		body.unlock(&"footwear")
		body.take_off(&"footwear")
	unload_current_scene()
	await create_timer(0.4).timeout
	print("CUFF ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
