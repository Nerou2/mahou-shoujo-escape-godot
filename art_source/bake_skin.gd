extends SceneTree

# Run with a graphical renderer after the black and pearl sheets are current.
# Rebuild standing_*.png with bake_standing_gear.gd -- --skin afterwards.
const Art := "res://factory/art/"
const Combined := ["bead_sizes.png", "bead_backing.png"]
const Standing := ["standing_legs.png", "standing_cuffs.png", "standing_shoes.png"]
var panel := SubViewport.new()
var sprite := Sprite2D.new()
var material := ShaderMaterial.new()
var count := 0

func _initialize() -> void:
	run.call_deferred()

func original(file: String) -> String:
	for path in [Art + file, Art + "qte/" + file, Art + "qte/" + file.get_basename() + ".webp"]:
		if FileAccess.file_exists(path):
			return path
	return ""

func bake(source: String, alternate: String, target: String) -> bool:
	var base := Image.load_from_file(ProjectSettings.globalize_path(source))
	if not base:
		printerr("Missing base for ", target)
		return false
	var white: Image
	if alternate.is_empty():
		# Backing and strand sheets store the two palettes side by side.
		var half := Vector2i(base.get_width() / 2, base.get_height())
		white = base.get_region(Rect2i(Vector2i(half.x,0),half))
		base = base.get_region(Rect2i(Vector2i.ZERO,half))
	else:
		white = Image.load_from_file(ProjectSettings.globalize_path(alternate))
	if not white or white.get_size() != base.get_size():
		printerr("Mismatched palette pair for ", target)
		return false
	base.convert(Image.FORMAT_RGBA8)
	white.convert(Image.FORMAT_RGBA8)
	# Match the source textures used for the standing preview on fine hair edges.
	if target.ends_with("/hero_unbound.png"):
		base.fix_alpha_edges()
		white.fix_alpha_edges()
	material.set_shader_parameter("dark", ImageTexture.create_from_image(base))
	material.set_shader_parameter("crystals", target.get_file() in ["beads.png","bead_sizes.png","拉珠.png"])
	panel.size = white.get_size()
	sprite.texture = ImageTexture.create_from_image(white)
	panel.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var result := panel.get_texture().get_image()
	if not result or result.get_size() != white.get_size() or result.save_png(target) != OK:
		printerr("Could not bake ", target)
		return false
	print(target, " ", result.get_size())
	count += 1
	return true

func run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Use the graphical renderer for the fabric bake.")
		quit(1)
		return
	panel.transparent_bg = true
	root.add_child(panel)
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	material.shader = Shader.new()
	material.shader.code = FileAccess.get_file_as_string("res://art_source/skin.gdshader")
	sprite.material = material
	panel.add_child(sprite)
	for sub in ["", "reserve/"]:
		var input: String = Art + sub + "pearl/"
		var output: String = Art + sub + "skin/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
		for file in DirAccess.get_files_at(input):
			if not file.ends_with(".png") or file in Standing:
				continue
			if not await bake(original(sub + file), input + file, output + file):
				quit(1)
				return
	if not await bake(Art + "beads.png", Art + "beads_white.png", Art + "skin/beads.png"):
		quit(1)
		return
	for file in Combined:
		if not await bake(Art + file, "", Art + "skin/" + file):
			quit(1)
			return
	print("SKIN_OK ", count)
	quit()
