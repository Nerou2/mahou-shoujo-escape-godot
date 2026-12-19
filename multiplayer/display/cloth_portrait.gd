extends MeshInstance2D

# All coordinates live on the original portrait plates. The ends turn into
# shadow at the edge of the head. The gaps are the two foreground hair locks.
const FRONT = 0
const JAPANESE = 1
const STRAIGHT = 2
const PRAYER = 3
const SUIT = 4
const SLEEVE = 5
# Top / bottom of the opaque cloth at 41 evenly spaced columns, without
# the end caps. Parameterizing by band width keeps the pleats legible when
# turning around the head. These correspond to cloth35.png (2172 x 724).
const TOP = [
	18,
	35,
	55,
	76,
	99,
	124,
	149,
	174,
	197,
	220,
	241,
	260,
	276,
	291,
	303,
	314,
	323,
	331,
	338,
	341,
	342,
	340,
	337,
	331,
	322,
	313,
	302,
	290,
	275,
	257,
	237,
	215,
	191,
	165,
	140,
	115,
	91,
	70,
	50,
	31,
	17
]
const BOTTOM = [
	703,
	686,
	668,
	649,
	629,
	609,
	588,
	568,
	547,
	528,
	509,
	492,
	475,
	461,
	448,
	438,
	429,
	421,
	415,
	412,
	410,
	411,
	416,
	422,
	431,
	443,
	456,
	471,
	488,
	506,
	525,
	547,
	569,
	591,
	611,
	631,
	649,
	665,
	679,
	692,
	703
]
# Each point is [column, upper x, upper y, lower x, lower y, shade].
# The outside ends roll towards the nape. All paths run left to right.
const PATHS = [
	[
		[[1, 198, 318, 202, 336, .46], [3, 210, 319, 213, 348, .82], [6, 226, 325, 227, 356, .72]],
		[
			[7, 244, 335, 250, 369, .85],
			[9, 258, 345, 265, 373, 1],
			[12, 282, 359, 287, 378, 1],
			[16, 308, 371, 311, 383, 1],
			[20, 336, 377, 335, 387, 1],
			[24, 364, 375, 362, 388, 1],
			[28, 393, 367, 389, 391, 1],
			[31, 420, 361, 409, 388, 1],
			[34, 441, 354, 424, 380, .94],
			[37, 454, 350, 438, 373, .75],
			[39, 457, 352, 444, 368, .43]
		]
	],
	[
		[
			[12, 148, 378, 161, 407, .64],
			[15, 160, 391, 172, 413, .91],
			[20, 197, 406, 196, 422, 1],
			[24, 220, 403, 221, 424, 1],
			[29, 268, 389, 275, 425, 1],
			[33, 325, 360, 305, 412, .84]
		],
		[
			[34, 365, 346, 357, 390, .78],
			[36, 382, 338, 384, 377, .95],
			[38, 402, 330, 403, 362, .67],
			[40, 403, 334, 406, 355, .37]
		]
	],
	[
		[
			[13, 178, 370, 191, 397, .67],
			[17, 191, 383, 206, 408, .97],
			[20, 214, 391, 217, 413, 1],
			[24, 239, 389, 245, 415, 1],
			[29, 284, 378, 292, 419, 1],
			[32, 342, 367, 337, 417, .83]
		],
		[
			[33, 417, 362, 396, 414, .78],
			[35, 431, 359, 421, 411, .92],
			[38, 454, 357, 451, 398, .61],
			[40, 456, 365, 455, 391, .36]
		]
	],
	[
		[
			[14, 115, 373, 127, 399, .68],
			[18, 125, 386, 135, 410, .95],
			[20, 136, 393, 140, 416, 1],
			[24, 166, 400, 162, 424, 1],
			[28, 218, 398, 217, 435, 1],
			[32, 297, 381, 282, 433, .82]
		],
		[
			[33, 375, 388, 355, 442, .78],
			[36, 400, 386, 390, 437, .95],
			[38, 422, 386, 415, 427, .64],
			[40, 423, 390, 418, 420, .36]
		]
	],
	[
		[
			[14, 247, 643, 262, 681, .66],
			[18, 268, 654, 276, 686, .95],
			[20, 287, 656, 295, 684, 1],
			[24, 325, 634, 346, 676, 1],
			[29, 391, 572, 391, 654, .8]
		],
		[
			[30, 527, 496, 513, 581, .73],
			[35, 553, 472, 550, 552, .95],
			[38, 581, 458, 588, 525, .6],
			[40, 582, 465, 587, 509, .35]
		]
	],
	[
		[
			[0, 332, 399, 338, 433, .39],
			[2, 334, 394, 341, 443, .65],
			[6, 367, 409, 363, 465, .92],
			[10, 391, 423, 399, 484, .77]
		],
		[
			[11, 464, 459, 465, 517, .84],
			[15, 512, 487, 507, 530, 1],
			[18, 545, 501, 544, 527, 1],
			[20, 567, 507, 566, 526, 1],
			[23, 587, 491, 574, 520, .68]
		]
	]
]
const ORIGINS = [Vector2.ZERO, Vector2(224, 0), Vector2(224, 0), Vector2(224, 0), Vector2(70, 0), Vector2(381, -3)]
const fabric = preload("res://multiplayer/display/cloth.png")
static var bands = {}
var art
var reverse
var rear_source
var rear_style = -1
var tied = false


static func _section(point):
	return Vector4(point[1], point[2], point[3], point[4])


static func _band(style):
	if bands.has(style):
		return bands[style]
	var positions = PackedVector2Array()
	var uvs = PackedVector2Array()
	var colors = PackedColorArray()
	var indices = PackedInt32Array()
	const V = 6
	for run in PATHS[style]:
		var start = positions.size()
		for segment in run.size() - 1:
			var a = run[segment]
			var b = run[segment + 1]
			var before = _section(run[maxi(segment - 1, 0)])
			var after = _section(run[mini(segment + 2, run.size() - 1)])
			var p = _section(a)
			var q = _section(b)
			var steps = (b[0] - a[0]) * 2
			for i in range(0 if segment == 0 else 1, steps + 1):
				var t = i / float(steps)
				var col = lerpf(a[0], b[0], t)
				var curve = p.cubic_interpolate(q, before, after, t)
				var shade = lerpf(a[5], b[5], t)
				var k = mini(39, floori(col))
				var upper = lerpf(TOP[k], TOP[k + 1], col - k)
				var lower = lerpf(BOTTOM[k], BOTTOM[k + 1], col - k)
				# Preserve the alpha edge at all scales, even after mip filtering.
				var pad = 12. / (lower - upper)
				var edge = positions.size()
				for j in V + 1:
					var v = lerpf(-pad, 1. + pad, j / float(V))
					positions.append(
						ORIGINS[style] + Vector2(lerpf(curve.x, curve.z, v), lerpf(curve.y, curve.w, v))
					)
					uvs.append(Vector2(.02 + .024 * col, lerpf(upper, lower, v) / 724.))
					colors.append(Color(shade, .98 * shade + .02, .79 * shade + .21))
					if edge > start and j > 0:
						var n = edge + j
						indices.append_array(PackedInt32Array([n - V - 2, n - V - 1, n, n - V - 2, n, n - 1]))
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var cutout = ArrayMesh.new()
	cutout.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	bands[style] = cutout
	return cutout


# The animated sleeve plate stores displacements by vertex number. Sample
# its head grid at each cloth vertex instead of advancing another animation.
const SLEEVE_SHADER = """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D poses : filter_nearest, repeat_disable;
uniform float motion_frame;
uniform vec2 travel;
uniform int vertex_count;
vec2 shift_at(ivec2 cell, int frame) {
	int k = cell.y * 20 + cell.x + vertex_count * frame;
	int width = textureSize(poses,0).x;
	return texelFetch(poses, ivec2(k % width, k / width),0).rg;
}
vec2 shift(vec2 p, int frame) {
	vec2 grid = p / vec2(83.78182,83.27710);
	ivec2 a = ivec2(floor(grid));
	vec2 f = fract(grid);
	vec2 top = mix(shift_at(a,frame),shift_at(a+ivec2(1,0),frame),f.x);
	vec2 bottom = mix(shift_at(a+ivec2(0,1),frame),shift_at(a+ivec2(1,1),frame),f.x);
	return mix(top,bottom,f.y);
}
void vertex() {
	vec2 v = mix(shift(VERTEX,int(floor(motion_frame))),shift(VERTEX,int(ceil(motion_frame))),fract(motion_frame));
	VERTEX += (v * 255.0 - vec2(128.0)) * travel / 127.0;
}
"""
static var sleeve_shader


static func texture_for_item():
	return fabric


# The native bit has a fixed read-only display name. Keep its definition
# untouched because other characters can wear a regular bit at the same time.
class LocalLabels:
	extends Node
	var panels = []
	var current = false
	var journal
	var header
	var badge

	func attach(command, part):
		name = "LocalClothLabels"
		command.add_child(self)
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = 100
		set_process(false)
		var inspector = command.get_node_or_null("../BodyInspector")
		panels = [command.selected_heading]
		if inspector:
			panels.append_array([inspector.selected_name, inspector.notes])
		header = command.gear_surface
		journal = command.hud.event_log
		# The native journal is connected first. Capture this entry, not whichever
		# one is last after another item, a locker or a door has reported.
		part.binding_notice.connect(_on_binding_notice)

	func _on_binding_notice(point, item, _event):
		if (
			point != &"mouth"
			or not item
			or item.kind != 16
			or not is_instance_valid(journal)
			or journal.entries.is_empty()
		):
			return
		var entry = journal.entries.back()
		if "口衔" in entry.words:
			# equip_binding posts its notice before the item can be tagged as cloth.
			_after_notice.call_deferred(item, entry)

	func _after_notice(item, entry):
		if (
			not is_instance_valid(journal)
			or not preload("res://multiplayer/room/wardrobe.gd").cloth_item(item)
			or "口衔" not in entry.words
		):
			return
		entry.words = entry.words.replace("口衔", "白布口塞")
		entry.typeset()
		journal.list.queue_redraw()
		journal.queue_redraw()

	func configure(active, texture):
		if active and not is_instance_valid(badge) and texture:
			# The native equipment icon is drawn directly on the header. Preserve
			# that drawing underneath and keep the details button fully clickable.
			badge = ColorRect.new()
			badge.name = "WhiteClothIcon"
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			header.add_child(badge)
			badge.position = Vector2(10, 4)
			badge.size = Vector2(54, 54)
			var theme_panel = header.get_theme_stylebox("panel")
			badge.color = theme_panel.bg_color if theme_panel is StyleBoxFlat else Color("223246")
			badge.color.a = 1.
			var pic = TextureRect.new()
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			pic.texture = texture
			badge.add_child(pic)
			pic.position = Vector2(2, 2)
			pic.size = Vector2(50, 50)
		current = active
		set_process(active)
		_process(0.)

	func _process(_dt):
		var source = "口衔" if current else "白布口塞"
		var replacement = "白布口塞" if current else "口衔"
		for label in panels:
			if is_instance_valid(label) and source in label.text:
				label.text = label.text.replace(source, replacement)
		if is_instance_valid(badge):
			var shown = current and is_instance_valid(panels[0]) and "白布口塞" in panels[0].text
			if badge.visible != shown:
				badge.visible = shown


static func sync_local(command, part):
	var active = preload("res://multiplayer/room/wardrobe.gd").cloth_item(part.binding_at(&"mouth"))
	var names = command.get_node_or_null("LocalClothLabels")
	if not names:
		names = LocalLabels.new()
		names.attach(command, part)
	if active or names.current:
		names.configure(active, texture_for_item() if active else null)
	sync(command.portrait, part)


static func sync(portrait, part):
	var surface = portrait.gag.surface
	if not is_instance_valid(surface):
		return
	var overlay = surface.get_node_or_null("WhiteCloth35")
	var item = part.binding_at(&"mouth")
	if not preload("res://multiplayer/room/wardrobe.gd").cloth_item(item):
		if overlay:
			overlay.tied = false
			overlay.hide()
			overlay._on_view()
			surface.self_modulate = overlay.get_meta("previous")
		return
	if not overlay:
		if not texture_for_item():
			return
		overlay = new()
		overlay.art = portrait
		overlay.name = "WhiteCloth35"
		overlay.set_meta("previous", surface.self_modulate)
		overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		overlay.mesh = _band(FRONT)
		overlay.texture = fabric
		surface.add_child(overlay)
		portrait.figure.visibility_changed.connect(overlay._on_view)
		portrait.visibility_changed.connect(overlay._on_view)
	overlay.material = surface.material
	surface.self_modulate = Color.TRANSPARENT
	overlay.tied = true
	overlay.show()
	overlay._on_view()


func _on_view():
	var rear = tied and art.is_visible_in_tree() and not art.figure.visible
	set_process(rear)
	if rear:
		_process(0.)
	elif is_instance_valid(reverse):
		reverse.hide()


func _process(_delta):
	if not tied or not is_instance_valid(art) or art.figure.visible:
		set_process(false)
		if is_instance_valid(reverse):
			reverse.hide()
		return
	var source
	var style = FRONT
	if is_instance_valid(art.rope_back) and art.rope_back.visible:
		source = art.rope_back.get_child(0)
		if source.texture:
			match source.texture.resource_path.get_file():
				"portrait_rope_back_japanese.png":
					style = JAPANESE
				"portrait_rope_back_straight.png":
					style = STRAIGHT
				"portrait_rope_back_prayer.png":
					style = PRAYER
	elif is_instance_valid(art.suit_back) and art.suit_back.visible:
		source = art.suit_back.get_child(0)
		style = SUIT
	elif is_instance_valid(art.armbinder_motion) and art.armbinder_motion.visible:
		source = art.armbinder_motion
		style = SLEEVE
	if style == FRONT or not is_instance_valid(source) or not source.material:
		if is_instance_valid(reverse):
			reverse.hide()
		return
	if style != rear_style or not is_instance_valid(reverse) or rear_source != source:
		_fit(source, style)
	reverse.show()
	var mat = source.material
	if style in [JAPANESE, STRAIGHT, PRAYER]:
		var eyes = mat.get_shader_parameter("eyes")
		var shift = mat.get_shader_parameter("head_shift")
		var pose = mat.get_shader_parameter("suit_pose")
		if eyes is Vector4 and shift is Vector2 and pose is Vector4:
			var eye = Vector2(eyes.x + eyes.z, eyes.y + eyes.w) * .5
			reverse.rotation = .013 * pose.x
			reverse.position = shift + eye - eye.rotated(reverse.rotation)
	elif style == SLEEVE:
		reverse.material.set_shader_parameter("motion_frame", mat.get_shader_parameter("motion_frame"))


func _fit(source, style):
	if not is_instance_valid(reverse):
		reverse = MeshInstance2D.new()
		reverse.name = "WrapToNape36"
		reverse.texture = fabric
		reverse.texture_filter = texture_filter
		source.add_child(reverse)
	elif source != rear_source:
		reverse.reparent(source, false)
	rear_style = style
	rear_source = source
	reverse.transform = Transform2D.IDENTITY
	reverse.mesh = _band(style)
	reverse.material = null
	if style == SUIT:
		reverse.material = source.material
	if style == SLEEVE:
		if not sleeve_shader:
			sleeve_shader = Shader.new()
			sleeve_shader.code = SLEEVE_SHADER
		var mat = ShaderMaterial.new()
		mat.shader = sleeve_shader
		for key in ["poses", "travel", "vertex_count"]:
			mat.set_shader_parameter(key, source.material.get_shader_parameter(key))
		reverse.material = mat
