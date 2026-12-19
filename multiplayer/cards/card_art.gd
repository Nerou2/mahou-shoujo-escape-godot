extends RefCounted
const Rules = preload("res://multiplayer/cards/card_round.gd")
const ROOT = "user://card_faces41"
const LIMIT = 16 * 1024 * 1024
const PALETTE = ["d63640", "086fb2", "3c8940", "fdde27"]
var cache = {}


func _path(kind, index):
	return ROOT + "/%d_%s.png" % [kind, "all" if index < 0 else str(index)]


func saved(kind, index):
	return FileAccess.file_exists(_path(kind, index))


func _keep(path, pic):
	# Hold at most the visible hands plus a small buffer on mobile.
	if cache.size() >= 60:
		cache.erase(cache.keys()[0])
	cache[path] = pic
	return pic


func _texture(path):
	if cache.has(path):
		var current = cache[path]
		cache.erase(path)
		return _keep(path, current)
	if path.begins_with("res://"):
		return _keep(path, load(path))
	if not FileAccess.file_exists(path):
		return null
	var image = Image.load_from_file(path)
	if not image or image.is_empty():
		return null
	image.generate_mipmaps()
	return _keep(path, ImageTexture.create_from_image(image))


func texture(kind, index, deck_only = false):
	if not deck_only:
		var pic = _texture(_path(kind, index))
		if pic:
			return pic
	return _texture(_path(kind, -1))


func classic(number):
	return _texture("res://multiplayer/cards/faces/%d.png" % (54 if number < 0 else number))


func four_color(number):
	# All four wild cards use the pack's neutral black diamond by default.
	return _texture("res://multiplayer/cards/faces/c%d.png" % mini(52, number))


func put(kind, index, path):
	if kind not in [1, 2, 3] or index < -1 or index >= Rules.size_of(kind):
		return "请选择要修改的牌"
	if path.is_empty():
		return "未选择图片"
	# Android's document picker may return a content URI with no suffix.
	var file = FileAccess.open(path, FileAccess.READ)
	if not file:
		return "无法读取这张图片，请重选"
	var length = file.get_length()
	if length > LIMIT:
		return "请选择 16 MB 以内的图片"
	var data = PackedByteArray()
	while not file.eof_reached() and data.size() <= LIMIT:
		var part = file.get_buffer(65536)
		if part.is_empty():
			break
		data.append_array(part)
	file.close()
	if data.size() > LIMIT:
		return "请选择 16 MB 以内的图片"
	if data.size() < 12:
		return "没有读到图片数据"
	var image = Image.new()
	var err = ERR_FILE_UNRECOGNIZED
	if data[0] == 137 and data[1] == 80 and data[2] == 78 and data[3] == 71:
		err = image.load_png_from_buffer(data)
	elif data[0] == 255 and data[1] == 216:
		err = image.load_jpg_from_buffer(data)
	elif data.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = image.load_webp_from_buffer(data)
	if err != OK or image.is_empty():
		return "请选择 PNG、JPG 或 WebP 图片"
	var zoom = minf(1., minf(512. / image.get_width(), 768. / image.get_height()))
	if zoom < 1.:
		image.resize(
			maxi(1, roundi(image.get_width() * zoom)),
			maxi(1, roundi(image.get_height() * zoom)),
			Image.INTERPOLATE_LANCZOS
		)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT)) != OK:
		return "无法创建本地牌面目录"
	var dest = _path(kind, index)
	var temp = dest + ".tmp.png"
	if image.save_png(temp) != OK:
		return "图片保存失败，请检查可用空间"
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(dest)) != OK:
		return "无法保存到本地牌面目录"
	image.generate_mipmaps()
	_keep(dest, ImageTexture.create_from_image(image))
	return ""


func clear_art(kind, index):
	if not saved(kind, index):
		return true
	var path = _path(kind, index)
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
		return false
	cache.erase(path)
	return true


class Face:
	extends Button
	var family = 1
	var value = 0
	var face_font
	var pic
	var stock
	var enlarge_index = false
	var chosen = false
	var playable = true
	var box = StyleBoxFlat.new()
	var small = StyleBoxFlat.new()
	var hot = false

	func init(style, font, kind, number, shape, interactive, deck_only, source_only):
		family = kind
		value = number
		face_font = font
		size = shape
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if interactive else Control.CURSOR_ARROW
		if interactive:
			tooltip_text = Rules.label(family, value)
			mouse_entered.connect(_hover.bind(true))
			mouse_exited.connect(_hover.bind(false))
		if number >= 0 and not source_only:
			pic = style.texture(kind, number, deck_only)
		stock = style.four_color(number) if kind == Rules.COLORS and number >= 0 else style.classic(number)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var empty = StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		box.bg_color = Color("fff9eb")
		box.set_corner_radius_all(clampi(int(shape.x * .1), 4, 13))
		box.shadow_size = 3
		box.shadow_offset = Vector2(0, 2)
		box.shadow_color = Color("02121e53")
		small.bg_color = Color("fffdf5f7")
		small.set_corner_radius_all(4)
		clip_contents = true

	func _hover(on):
		hot = on
		queue_redraw()

	# Both the face and its corner come from the same CC0 source. The full
	# uncropped card is used in the picker and the three game tiles.
	func _poker(bounds):
		if not enlarge_index or value < 0:
			draw_texture_rect(stock, bounds, false)
			return
		var source = Rect2(6, 7, 38, 94) if value < 52 else Rect2(6, 7, 38, 182)
		var factor = clampf(size.x / 154., .35, .61)
		if value >= 52:
			factor *= .8
		var corner = Rect2(bounds.position + Vector2(1, 1), source.size * factor)
		draw_texture_rect_region(stock, corner, source)
		# Leave the full corner clear, even for court cards and the ten.
		var body = Rect2(44, 36, 232, 376)
		var left = corner.end.x + 1.
		var scale_ = minf((bounds.end.x - left - .5) / body.size.x, (bounds.size.y - 2.) / body.size.y)
		var shape = body.size * scale_
		var place = Vector2(left, bounds.get_center().y - shape.y * .5)
		draw_texture_rect_region(stock, Rect2(place, shape), body)

	func _custom(bounds):
		var src = pic.get_size()
		var crop = bounds.size * minf(src.x / bounds.size.x, src.y / bounds.size.y)
		draw_texture_rect_region(pic, bounds, Rect2((src - crop) * .5, crop))
		# The original printed index stays readable on arbitrary photos.
		var color_game = family == Rules.COLORS
		var source = Rect2(6, 7, 38, 94) if value < 52 else Rect2(6, 7, 38, 182)
		if color_game:
			source = Rect2(22, 22, 95 if value < 52 and value % 13 == 12 else 77, 77)
		var factor = clampf(size.x / 154., .31, .82)
		if color_game:
			factor = clampf(size.x / 225., .22, .68)
		elif value >= 52:
			factor *= .8
		var shape = source.size * factor
		var badge = Rect2(bounds.position + Vector2(1, 1), shape + Vector2(4, 4))
		draw_style_box(small, badge)
		draw_texture_rect_region(stock, Rect2(badge.position + Vector2(2, 2), shape), source)

	func _draw():
		var color_game = family == Rules.COLORS and value >= 0 and not pic
		var pad = 5. if chosen else (3. if hot else 2.)
		if pic:
			pad = maxf(4., pad)
		var area = Rect2(Vector2.ZERO, size)
		if color_game:
			var fit = stock.get_size() if stock else Vector2(288, 450)
			fit *= minf((size.x - 4.) / fit.x, (size.y - 4.) / fit.y)
			area.size = fit + Vector2.ONE * 4.
			area.position = (size - area.size) * .5
		box.bg_color = Color("ffcd69") if color_game and (chosen or hot) else Color.WHITE
		box.set_border_width_all(4 if chosen else (2 if hot else 1))
		box.set_corner_radius_all(clampi(roundi(area.size.x * (.155 if color_game else .08)), 4, 35))
		box.border_color = Color("ffcd69" if chosen or hot else ("91bdd0" if value < 0 else "b3bac3"))
		draw_style_box(box, area)
		var bounds = area.grow(-pad)
		if stock:
			if pic:
				_custom(bounds)
			elif color_game:
				draw_texture_rect(stock, bounds, false)
			else:
				_poker(bounds)
		elif value >= 0:
			draw_string(
				face_font,
				Vector2(0, size.y * .53),
				Rules.label(family, value),
				HORIZONTAL_ALIGNMENT_CENTER,
				size.x,
				14,
				Color("18253a")
			)
		if not playable:
			draw_rect(area, Color("16243c56"))


func face(parent, font, kind, id, x, y, w, h, interactive = false, deck_only = false, source_only = false):
	var item = Face.new()
	item.init(self, font, kind, id, Vector2(w, h), interactive, deck_only, source_only)
	parent.add_child(item)
	item.position = Vector2(x, y)
	return item
