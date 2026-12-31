extends Control

# The comparison control only changes preview zoom, never the equipped plug.
const Style := preload("res://factory/interface_finish.gd")
const Options := preload("res://factory/display_options.gd")
const Face := preload("res://factory/art/hero_base.png")
const Plugs := preload("res://factory/art/portrait_mouth_plug.tres")

var plate: AtlasTexture
var zoomed := false

static func mount(grid: GridContainer) -> void:
	if Options.healthy: return
	var zoom := Button.new()
	zoom.name = "MouthPlugZoom"
	zoom.toggle_mode = true
	zoom.text = "口栓预览 · 放大"
	zoom.custom_minimum_size.y = 35
	zoom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	preload("res://factory/input_device.gd").bind_menu_accept(zoom)
	zoom.toggled.connect(func(active): zoom.text = "口栓预览 · 还原" if active else "口栓预览 · 放大")
	grid.add_child(zoom)
	# Keep both previews on the same row as the number of equipment choices changes.
	if grid.get_child_count() % grid.columns:
		grid.add_child(Control.new())
	for index in Plugs.get_frame_count(&"plug"):
		var preview := new()
		preview.name = "MouthPlug%d" % (index + 1)
		preview.plate = Plugs.get_frame_texture(&"plug", index)
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview.custom_minimum_size.y = 240
		grid.add_child(preview)
		var label := Style.label(grid.tr("口栓 %02d") % (index + 1), 16, Style.Paper)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -32
		preview.add_child(label)
		zoom.toggled.connect(preview._set_zoom)

func _set_zoom(active: bool) -> void:
	zoomed = active
	queue_redraw()

func _draw() -> void:
	var area := Rect2(0, 5, size.x, size.y - 37)
	var center := Vector2(336, 381 if zoomed else 326)
	var extent := area.size * ((212.0 if zoomed else 336.0) / area.size.x)
	var crop := Rect2(center - extent * 0.5, extent)
	draw_rect(Rect2(0, 5, size.x, size.y - 5), Style.Plate)
	draw_texture_rect_region(Options.fabric(Face.resource_path), area, crop)
	draw_texture_rect_region(plate, area, crop)
	draw_rect(Rect2(0, 5, size.x, size.y - 5), Style.Edge, false, 1.0)
