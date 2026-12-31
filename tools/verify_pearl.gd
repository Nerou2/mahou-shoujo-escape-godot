extends "res://tools/verify_touch.gd"

const Options := preload("res://factory/display_options.gd")
const Art := preload("res://factory/portrait_panel.gd")
const Marker := preload("res://player/marker.gd")
const Fabric := Options.Fabric

func check_sheet(tex: Texture2D, style: int) -> void:
	check(tex.resource_path.begins_with(Options.PEARL_DIR) == (style == Fabric.PEARL), "pearl routing " + tex.resource_path)
	check(tex.resource_path.begins_with(Options.SKIN_DIR) == (style == Fabric.SKIN), "skin routing " + tex.resource_path)

func check_insert(style: int) -> void:
	var solo := Options.fabric("res://factory/art/insert_solo.png").get_image()
	for variant in ["solo", "rope_2", "rope_3", "rope_4", "belt_2", "belt_3", "belt_4"]:
		var sheet := Options.fabric("res://factory/art/insert_%s.png" % variant)
		check_sheet(sheet, style)
		var patch := sheet.get_image()
		check(patch.get_size() == Vector2i(208,208) and patch.get_pixel(0,0).a == 0., "insert registration " + variant)
		# The upper lens flanks stay visible while the lower flanks pass behind the fabric.
		for x in [94,114]:
			var lens := patch.get_pixel(x,89)
			check(lens.a > .99 and lens.b > lens.r + .08 and lens.g > .33, "insert visible lens " + variant)
		for x in [90,118]:
			var fold := patch.get_pixel(x,97)
			check(fold.a > .99 and fold.b < fold.r + .05 and (fold.g > .55) == (style != Fabric.BLACK), "insert rear concealed by fabric " + variant)
		check(patch.get_pixel(104,112) == solo.get_pixel(104,112), "insert wrap recedes into fold " + variant)
		# The top stroke carries the highlight. The open centre shows the blue lid.
		check((patch.get_pixel(104,95).g > .7) == (variant == "solo"), "insert wrap over emblem " + variant)
		if variant == "solo":
			var centre := patch.get_pixel(104,97)
			check(centre.b > centre.r + .08 and patch.get_pixel(104,95).g > centre.g + .05, "open pearl heart")
		else:
			check(patch.get_pixel(104,97).g < .5, "insert wrap over lens centre " + variant)
		check((patch.get_pixel(63,100).g > .7) == (style != Fabric.BLACK), "insert matching fabric " + variant)
		if style == Fabric.SKIN:
			check(patch.get_pixel(63,100).r > patch.get_pixel(63,100).b + .12, "insert warm shading " + variant)

func check_motion() -> void:
	var original := "res://factory/art/qte/"
	for entry in [
		["fall_atlas.webp", Vector2i(860,760), Vector2i(859,828)],
		["armbinder_atlas.webp", Vector2i(752,1128), Vector2i(657,1885)],
		["armbinder_leather.png", Vector2i(133,126), Vector2i(22,109)],
		["leg_atlas.webp", Vector2i(1175,588), Vector2i(1294,836)],
		# The ring opening and the narrow fold above the strap expose fabric.
		["recline_atlas.webp", Vector2i(680,292), Vector2i(820,388)],
		["recline_atlas.webp", Vector2i(636,295), Vector2i(635,289)],
		["recline_atlas.webp", Vector2i(680,292), Vector2i(675,285)],
		["raised_feet.png", Vector2i(802,1282), Vector2i(802,1609)]
	]:
		var src: Image = load(original + entry[0]).get_image()
		var alt := Options.fabric(original + entry[0]).get_image()
		check(alt.get_size() == src.get_size(), entry[0] + " registration")
		var trim: Vector2i = entry[1]
		var cloth: Vector2i = entry[2]
		check(absf(alt.get_pixelv(trim).g - src.get_pixelv(trim).g) < .06, entry[0] + " equipment colour")
		check(alt.get_pixelv(cloth).g > src.get_pixelv(cloth).g + .16, entry[0] + " fabric colour")

func check_footwear() -> void:
	for entry in [
		["toe_cuffs", Vector2i(272,41), [Vector2i(312,55),Vector2i(344,51)]],
		["ankle_cuffs", Vector2i(286,703), [Vector2i(317,1814),Vector2i(327,1639)]],
		["ankle_cuffs_navy", Vector2i(286,703), [Vector2i(317,1814),Vector2i(327,1639)]],
		["ankle_shackles", Vector2i(278,214), [Vector2i(368,157),Vector2i(247,178),Vector2i(326,1168)]],
		["high_heels", Vector2i(291,203), [Vector2i(266,121),Vector2i(316,638),Vector2i(326,1312)]],
		["high_heels_navy", Vector2i(291,203), [Vector2i(266,121),Vector2i(316,638),Vector2i(326,1312)]],
		["rope_legs", Vector2i(302,1684), [Vector2i(313,1678),Vector2i(975,1678),Vector2i(1637,1678)]]
	]:
		var path: String = "res://factory/art/portrait_" + entry[0] + ".png"
		var original: Image = load(path).get_image()
		var plate := Options.fabric(path).get_image()
		check(plate.get_size() == original.get_size(), entry[0] + " registration")
		check(plate.get_pixelv(entry[1]).g > original.get_pixelv(entry[1]).g + .25, entry[0] + " stocking")
		for point: Vector2i in entry[2]:
			check(plate.get_pixelv(point) == original.get_pixelv(point), entry[0] + " hardware " + str(point))
		if entry[0] == "rope_legs":
			# Compare against the same pose, above the turns and below the knot.
			var standing := Options.fabric(Art.BaseArt.resource_path).get_image()
			var spread := Options.fabric("res://factory/art/portrait_ankle_cuffs.png").get_image()
			for column in 3:
				for open_pose in [false,true]:
					var bare := spread if open_pose else standing
					var offset := 1456 if open_pose else 0
					var rope_origin := 1280 if open_pose else -1168
					for point in [Vector2i(280,1503),Vector2i(310,1562)]:
						var y: int = point.y - offset
						var shade := bare.get_pixel(point.x,y).g8 - plate.get_pixel(column*662+point.x,y+rope_origin).g8
						check(shade > 0 and shade < 18, "soft rope contact at knee " + str(point) + " grade " + str(column))
		if entry[0].begins_with("high_heels"):
			for point in [Vector2i(528,156),Vector2i(293,932),Vector2i(412,915)]:
				var glint := plate.get_pixelv(point)
				check(glint.a == 1.0 and glint.g > .75, entry[0] + " opaque glint " + str(point))
			check(plate.get_pixel(401,180).a == 0.0, entry[0] + " gap remains clear")
		if entry[0] == "ankle_shackles":
			var base := Options.fabric(Art.BaseArt.resource_path).get_image()
			for band in [640,960]:
				check(plate.get_pixel(269,band+17) == base.get_pixel(269,1905), "closed shackle shin seam")

func check_reserve(folder: String) -> void:
	var dir := "res://factory/art/reserve/"
	if not preload("res://factory/build_mode.gd").allows_tools():
		check(not ResourceLoader.exists(dir+folder+"拘束衣.png"), "reserve art stays out of public exports")
		return
	for asset in ["铃铛项圈","拘束衣","震动棒","插入式震动棒","震动棒附皮带","背祷式单手套","肛勾","拉珠"]:
		var path: String = dir + asset + ".png"
		var alternate := Options.fabric(path)
		check(alternate.resource_path == dir+folder+asset+".png", asset+" reserve path")
		check(alternate.get_size() == load(path).get_size(), asset+" reserve alignment")
	var beads := Options.fabric(dir+"拉珠.png").get_image()
	var source: Image = load(dir+"拉珠.png").get_image()
	for point in [Vector2i(294,430),Vector2i(489,430),Vector2i(339,592),Vector2i(404,672)]:
		check(beads.get_pixelv(point).g > source.get_pixelv(point).g + .23, "reserve fabric edge " + str(point))
	for point in [Vector2i(405,394),Vector2i(402,504),Vector2i(403,603)]:
		for plate in [source,beads]:
			var tint: Color = plate.get_pixelv(point)
			check(tint.r > tint.b and tint.b > tint.g + .08 and tint.r > .69 and tint.a == 1.0, "pink crystal " + str(point))
	check(beads.get_pixel(402,504).g > source.get_pixel(402,504).g + .12, "crystal picks up backing")
	for point in [Vector2i(404,451),Vector2i(402,561),Vector2i(404,637),Vector2i(379,679),Vector2i(549,611),Vector2i(315,561)]:
		check(beads.get_pixelv(point) == source.get_pixelv(point), "reserve protected area " + str(point))
	var bell := Options.fabric(dir+"铃铛项圈.png").get_image()
	var dark_bell: Image = load(dir+"铃铛项圈.png").get_image()
	for pt in [Vector2i(16,10), Vector2i(12,33), Vector2i(13,36), Vector2i(68,33), Vector2i(71,64)]:
		check(bell.get_pixelv(pt) == dark_bell.get_pixelv(pt) and bell.get_pixelv(pt).a > 0.9, "collar contour and hardware " + str(pt))
	check(bell.get_pixel(41,49).g > dark_bell.get_pixel(41,49).g + .2, "collar contact shadow on light cloth")
	for asset in ["开口器","全身乳胶拘束衣2型"]:
		var path: String = dir + asset + ".png"
		check(Options.fabric_path(path) == path, asset+" retains material")

func check_collar(view: Art) -> void:
	var actor := preload("res://player/player.tscn").instantiate()
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(actor)
	var body: Art.Body = actor.body
	body.equip_binding(&"neck",State.Binding.Kind.COLLAR)
	body.equip_binding(&"eyes",State.Binding.Kind.BLINDFOLD)
	view.show_equipment(body)
	var neck := body.binding_at(&"neck")
	check(view.collar.visible and view.blindfold.visible and view.collar.get_index() > view.blindfold.get_index(), "collar above ordinary layers")
	for kind in [State.Binding.Kind.JACKET,State.Binding.Kind.LATEX_SUIT,State.Binding.Kind.LATEX_SUIT_II]:
		var slot := &"armbinder" if kind == State.Binding.Kind.JACKET else &"suit"
		body.equip_binding(slot,kind)
		view.show_equipment(body)
		check(body.is_worn(slot) and not view.collar.visible and body.binding_at(&"neck") == neck, "outer neckline covers collar " + str(kind))
		if slot == &"armbinder":
			body.apply_tool(State.Binding.JACKET_UPPER,Method.CUT,1.0)
			view.show_equipment(body)
			check(body.jacket_wrist() and not body.jacket_upper() and not view.collar.visible, "light jacket covers collar")
		body.set_sample_worn(slot,false,kind)
		view.show_equipment(body)
		check(view.collar.visible and body.binding_at(&"neck") == neck, "collar reappears " + str(kind))
	actor.free()

func check_skin_sheets() -> void:
	for file in ResourceLoader.list_directory(Options.PEARL_DIR):
		if not file.ends_with(".png"): continue
		var path := Options.SKIN_DIR + file
		check(ResourceLoader.exists(path), "missing skin counterpart " + file)
		if not ResourceLoader.exists(path): continue
		var pearl: Texture2D = load(Options.PEARL_DIR + file)
		var fitted: Texture2D = load(path)
		check(fitted.get_size() == pearl.get_size(), "matching sheet dimensions " + file)
	var free := Options.fabric(Art.UnboundArt.resource_path).get_image()
	var original := Art.UnboundArt.get_image()
	check(free.get_pixel(325,396) == original.get_pixel(325,396), "unchanged face")
	var sleeve := free.get_pixel(147,657)
	check(sleeve.r > .95 and sleeve.g > .83 and sleeve.r > sleeve.b + .09, "warm standing fabric")
	check(Options.fabric("res://factory/art/beads.png").resource_path == Options.SKIN_DIR + "beads.png", "dedicated skin strand")
	var sizes := Options.fabric("res://factory/art/bead_sizes.png").get_image()
	var backing := Options.fabric("res://factory/art/bead_backing.png")
	check(sizes.get_size() == Vector2i(420,270) and backing.get_size() == Vector2(210,460), "dedicated skin backing and both sizes")
	for pt in [Vector2i(48,170),Vector2i(159,186)]:
		var shadow := sizes.get_pixelv(pt)
		check(shadow.r > shadow.b + .13, "warm fabric behind moving crystal")
	for pt in [Vector2i(102,220),Vector2i(312,220)]:
		var jewel := sizes.get_pixelv(pt)
		check(jewel.r > jewel.b and jewel.b > jewel.g + .08, "crystal retains its colour")
	Options.suit_black = true
	check(Options.fabric_path(Art.SuitArt.resource_path) == Options.SKIN_DIR+"hero_latex_suit_black.png", "black shell with skin stockings")
	Options.suit_black = false

func run() -> void:
	const Progress := preload("res://player/escape_progress.gd")
	var folder := "user://pearl_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_absolute(folder)
	Progress.profile_prefix = folder.path_join("g2_")
	Progress.storage_path = Progress.profile_prefix+"escape_progress.cfg"
	preload("res://player/talent_build.gd").storage_path = Progress.profile_prefix+"talents.cfg"
	Options.settings_path = "user://outfit-test-%s-%s.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	check(not current_scene.has_node("Menu/Outfit"), "outfit moved to wardrobe")
	check_sheet(current_scene.character.material.get_shader_parameter("outfit"), Fabric.BLACK)
	current_scene.start_button.pressed.emit()
	current_scene.get_node("SaveMenu").rows[0].pressed.emit()
	await scene_changed
	current_scene.player.position = current_scene.wardrobe.position + Vector2(-11,-12)
	current_scene.interact()
	var wardrobe = current_scene.hub.get_child(-1)
	check(Options.fabric_style == Fabric.BLACK and wardrobe.choices[wardrobe.DefaultHome].button_pressed, "default black outfit")
	wardrobe.tabs[1].pressed.emit()
	wardrobe.choices[Fabric.SKIN].pressed.emit()
	check(Options.fabric_style==Fabric.BLACK and wardrobe._worn()==Fabric.BLACK,"locked fabric preview only")
	var unlocks: Dictionary = wardrobe.profile.archive.duplicate(true)
	unlocks.skins = [Options.Skins.NUDE_TONE,Options.Skins.CASUAL]
	check(wardrobe.profile._commit(unlocks,wardrobe.profile.tapes),"unlock outfit fixture")
	var labels := ["黑丝连体衣","白丝连体衣","肉丝连体衣"]
	for style: int in [Fabric.PEARL, Fabric.SKIN, Fabric.BLACK, Fabric.PEARL]:
		var button: Button = wardrobe.choices[style]
		button.pressed.emit()
		check(button.text.begins_with(labels[style]), "outfit label")
		check(button.button_pressed and not wardrobe.choices[(style+1)%3].button_pressed, "selected outfit only")
		check(Options.fabric_style == style and Options.Session.current.files.wardrobe.portrait.pearl == Options.FABRIC_VALUES[style], "persisted fabric")
		check_insert(style)
		check_sheet(wardrobe.preview.texture, style)
		check(wardrobe.preview.texture.resource_path.ends_with("/hero_unbound.png"), "wardrobe shows unbound portrait")
		var cover: Image = Options.fabric(preload("res://factory/title_screen.gd").Portrait.resource_path).get_image()
		for point in [Vector2i(468,1210), Vector2i(509,1200)]:
			check((cover.get_pixelv(point).g > .5) == (style != Fabric.BLACK), "cover fold colour " + str(point))
		check(cover.get_pixel(533,1174).g < .18, "cover strap remains dark")
		check(Marker.base_sheet(Options.MarkerStyle.ORIGINAL,Marker.Actor.Posture.STANDING) == Marker.Field.Standing, "portrait palette preserves original map actor")
		var view := Art.new()
		root.add_child(view)
		check_sheet(view.figure.surface.texture, style)
		check_sheet(view.leg_material.get_shader_parameter("equipped_legs"), style)
		check_sheet(view.leg_material.get_shader_parameter("rope_legs"), style)
		var suit := Options.fabric(Art.SuitArt.resource_path)
		check_sheet(suit, style)
		check(Options.fabric(Art.SuitBack.resource_path) == Art.SuitBack, "latex back stays blue")
		var original := Art.SuitArt.get_image()
		var dressed := suit.get_image()
		check(dressed.get_size() == original.get_size(), "suit registration")
		# Import bleed can change RGB under zero alpha at the edge of the hem.
		var upper := Rect2i(0,0,662,2140)
		var a := original.get_region(upper)
		var b := dressed.get_region(upper)
		a.premultiply_alpha()
		b.premultiply_alpha()
		check(a.get_data() == b.get_data(), "keep blue suit above hem")
		for point in [Vector2i(305,2210),Vector2i(397,2210),Vector2i(273,2354),Vector2i(421,2354)]:
			check((dressed.get_pixelv(point).g > original.get_pixelv(point).g + .25) == (style != Fabric.BLACK), "suit stocking " + str(point))
		for i in 3:
			var sheet: SpriteFrames = Art.NavyLayers if i == 2 else Art.Layers
			var frame: AtlasTexture = sheet.get_frame_texture("arms_black" if i == 1 else "arms", 0)
			view.arms.texture = frame
			view.arms.sync_art()
			check_sheet(view.arms.surface.texture, style)
			if style != Fabric.BLACK:
				var plate := view.arms.surface.texture.get_image()
				var corner := Vector2i(frame.region.position)
				check(plate.get_pixelv(corner+Vector2i(110, 12)).a < .04, "no diagonal strap on single band")
				check(plate.get_pixelv(corner+Vector2i(226, 34)).a > .9, "single band keeps its leather")
		if preload("res://factory/build_mode.gd").allows_tools(): check_collar(view)
		view.free()
		if style == Fabric.SKIN:
			check_skin_sheets()
			check_motion()
			check_footwear()
			check_reserve("skin/")
	check_motion()
	check_footwear()
	check_reserve("pearl/")
	wardrobe.tabs[0].pressed.emit()
	var casual: Button = wardrobe.choices[wardrobe.CASUAL]
	casual.pressed.emit()
	check(casual.text.begins_with("绯结假日") and casual.button_pressed and not wardrobe.choices[Fabric.PEARL].is_visible_in_tree() and wardrobe.choices[Fabric.PEARL].button_pressed, "home hides field tab and preserves its selection")
	check(wardrobe.framed.visible and wardrobe.preview.texture.resource_path.ends_with("casual.webp"),"wardrobe card")
	await process_frame
	tap(wardrobe.enlarge)
	await process_frame
	var viewer = wardrobe.get_node("SkinViewer")
	check(root.get_visible_rect().encloses(viewer.reset.get_global_rect()), "zoom controls inside screen")
	viewer._scale(2)
	check(viewer.zoom==2 and viewer.art.texture==wardrobe.preview.texture,"gallery opens matching illustration")
	tap(viewer.reset)
	check(viewer.zoom==1,"gallery zoom reset")
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	root.push_input(cancel)
	await process_frame
	check(is_instance_valid(wardrobe) and not wardrobe.has_node("SkinViewer"),"cancel closes only gallery")
	wardrobe.switch_art.pressed.emit()
	check(wardrobe.preview.texture == wardrobe.Casual and wardrobe.preview.texture.get_width() * wardrobe.preview.scale.x < 411, "full casual wardrobe preview")
	Options.restore_wardrobe()
	check(Options.home_casual and Options.fabric_style == Fabric.PEARL, "home selection preserves field fabric on reload")
	wardrobe._close()
	await process_frame
	var console = current_scene.hud.console
	var resident = console.portrait
	check(resident.showing_home_outfit() and not console.portrait_flip.visible, "home-only front view")
	check(resident.figure.surface.material == null and resident.message_face()[0] == resident.home_outfit, "casual uses its own face and no fabric shader")
	var body = current_scene.player.body
	body.equip_binding(&"wrist")
	check(not resident.showing_home_outfit() and resident.figure.texture == Art.BaseArt, "equipment restores registered layers")
	body.remove_binding(&"wrist")
	check(resident.showing_home_outfit(), "casual returns after equipment removal")
	var field := Art.new()
	root.add_child(field)
	field.show_equipment(body)
	check(field.figure.texture == Art.UnboundArt and not field.showing_home_outfit(), "field ignores home outfit")
	check_sheet(field.figure.surface.texture, Fabric.PEARL)
	field.free()
	current_scene.interact()
	wardrobe = current_scene.hub.get_child(-1)
	check(wardrobe.choices[wardrobe.CASUAL].button_pressed, "wardrobe remembers casual")
	wardrobe.choices[wardrobe.DefaultHome].pressed.emit()
	wardrobe._close()
	await process_frame
	Options.restore_wardrobe()
	check(not Options.home_casual and current_scene.hud.console.portrait.figure.texture == Art.UnboundArt, "selecting default clears home override")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.settings_path))
	unload_current_scene()
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("PEARL ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
