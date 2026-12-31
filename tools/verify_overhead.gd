extends SceneTree

# Checks player/overhead.gd paint(): LF and CRLF patterns give the same texture, and every static layer is built.
# Reads pixels from the images, so nothing is rendered.
const OVERHEAD := "res://player/overhead.gd"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("Overhead: " + message)

func run() -> void:
	var script: GDScript = load(OVERHEAD)
	# Both endings are spelled out, so the result does not depend on how Git checked this file out.
	# The leading line break matches the triple-quoted patterns.
	# The trailing empty row adds a closing line break; it must not add an image row (height counts non-empty lines).
	var rows := ["", ".#w", "1.z", ""]
	var palette := {"1": "102030", "z": "405060"}
	var inks: Dictionary = script.PALETTE
	var expected := [["", inks["#"], inks["w"]], [palette["1"], "", palette["z"]]]
	for ending: String in ["\n", "\r\n"]:
		var texture: Texture2D = script.paint(ending.join(rows), palette)
		var label := "CRLF" if ending == "\r\n" else "LF"
		check(texture != null, label + " 图案没有生成贴图")
		if texture == null: continue
		var image := texture.get_image()
		check(image.get_size() == Vector2i(3, 2), "%s 图案尺寸应为 3×2，实际 %s" % [label, image.get_size()])
		if image.get_size() != Vector2i(3, 2): continue
		for y in 2:
			for x in 3:
				var pixel := image.get_pixel(x, y)
				if expected[y][x] == "": check(pixel.a == 0.0, "%s (%d,%d) 应透明" % [label, x, y])
				else: check(pixel.a == 1.0 and pixel.to_html(false) == expected[y][x], "%s (%d,%d) 应为 %s，实际 %s" % [label, x, y, expected[y][x], pixel.to_html()])
	# The layer list comes from the source, so a new static layer is covered without editing this file.
	var constants := script.get_script_constant_map()
	var call := RegEx.create_from_string("paint\\((\\w+)")
	var layers := 0
	for line in script.source_code.split("\n"):
		if not line.begins_with("static var "): continue
		var name := line.get_slice(" ", 2)
		var value = script.get(name)
		var textures: Array = value if value is Array else [value]
		var calls := call.search_all(line)
		check(calls.size() == textures.size(), "%s 的贴图数与 paint 调用数不一致" % name)
		for i in mini(calls.size(), textures.size()):
			layers += 1
			var pattern: PackedStringArray = constants[calls[i].get_string(1)].replace("\r", "").split("\n", false)
			var size := Vector2i(pattern[0].length(), pattern.size())
			check(textures[i] != null and Vector2i(textures[i].get_size()) == size, "%s[%d] 应是 %s 的贴图" % [name, i, size])
	check(layers > 0, "没有读到静态贴图")
	print("Overhead: %d layers, %d failures" % [layers, failures])
	quit(1 if failures else 0)
