extends OptionButton

static var _pending := ConfigFile.new()
static var settings_path := "user://display.cfg":
	set(path):
		settings_path = path
		_pending.clear()
		fabric_style = _saved_fabric()
		suit_black = _saved_suit_black()
		marker_style = _saved_marker()
		scene_quality = _saved_quality()
		ui_percent = _saved_percent()
		minimap_layout = _saved_minimap()
		imbalance_fx = _community("imbalance_fx",2)
		k9_enabled = _community("k9",1) == 1
		shock_collar_enabled = _community("shock_collar",1) == 1
		moonlight_enabled = _community("moonlight",1) == 1

const BORDERLESS := Vector2i.ZERO
const EXCLUSIVE := Vector2i(-1, -1)

const UI_SIZES := [80, 90, 100, 110, 120]
# Position is a fraction of the available travel, so edges survive resizing.
const DEFAULT_MAP := Vector3(0, 1, 1)
const MAP_MIN := 0.7
const MAP_MAX := 2.0
static var ui_percent := _saved_percent()
static var minimap_layout := _saved_minimap()

static func _saved_percent() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK: return 100
	var percent: Variant = cfg.get_value("interface","percent",100)
	return percent if percent is int and percent in UI_SIZES else 100

static func _saved_minimap() -> Vector3:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK: return DEFAULT_MAP
	var layout: Variant = cfg.get_value("interface","minimap",DEFAULT_MAP)
	if not layout is Vector3 or not layout.is_finite(): return DEFAULT_MAP
	return layout.clamp(Vector3(0,0,MAP_MIN),Vector3(1,1,MAP_MAX))

static var portrait_compat := _portrait_default()
static var suit_black := _saved_suit_black()

enum Fabric { BLACK, PEARL, SKIN }
# Existing profiles store a bool under portrait/pearl.
const FABRIC_VALUES := [false, true, "skin"]
const ART_DIR := "res://factory/art/"
const FABRIC_DIRS := ["", "pearl/", "skin/"]
const PEARL_DIR := ART_DIR + FABRIC_DIRS[Fabric.PEARL]
const SKIN_DIR := ART_DIR + FABRIC_DIRS[Fabric.SKIN]
static var _fabric_paths: Dictionary[String, String] = {}
static var fabric_style := _saved_fabric():
	set(style):
		if style != fabric_style: _fabric_paths.clear()
		fabric_style = style

# Legacy art tools still toggle the two original fabrics.
static var pearl: bool:
	get: return fabric_style == Fabric.PEARL
	set(white): fabric_style = Fabric.PEARL if white else Fabric.BLACK

static func _saved_suit_black() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(settings_path) == OK and cfg.get_value("portrait", "suit_black", false) == true

static func _saved_fabric() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK: return Fabric.BLACK
	return maxi(Fabric.BLACK, FABRIC_VALUES.find(cfg.get_value("portrait", "pearl", false)))

# Only paths are cached. A new menu selection applies to the next scene,
# and inactive motion sheets can be unloaded with their mesh.
static func fabric_path(source: String) -> String:
	if suit_black and source in ["res://factory/art/hero_latex_suit.png", "res://factory/art/hero_latex_suit_back.png"]:
		source = source.get_basename() + "_black.png"
	if fabric_style == Fabric.BLACK: return source
	if not _fabric_paths.has(source):
		# Keep staged costumes with their originals, outside shipping exports.
		var dir := source.get_base_dir() + "/" if source.begins_with(ART_DIR + "reserve/") else ART_DIR
		var alt: String = dir + FABRIC_DIRS[fabric_style] + source.get_file().get_basename() + ".png"
		_fabric_paths[source] = alt if ResourceLoader.exists(alt) else source
	return _fabric_paths[source]

static func fabric(source: String) -> Texture2D:
	return load(fabric_path(source))

static func _portrait_default() -> bool:
	if not OS.has_feature("android"): return false
	var cfg := ConfigFile.new()
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	var fallback := adapter.contains("maleoon") or adapter.contains("maleon")
	if cfg.load(settings_path) != OK: return fallback
	return cfg.get_value("portrait", "compatibility", fallback)

enum Quality { CLASSIC, BALANCED, HIGH }
static var scene_quality := _saved_quality()
static var imbalance_fx := _community("imbalance_fx",2)
static var moonlight_enabled := _community("moonlight",1) == 1
static var k9_enabled := _community("k9",1) == 1
static var shock_collar_enabled := _community("shock_collar",1) == 1

static func _community(key: String, maximum: int) -> int:
	var config := ConfigFile.new()
	if config.load(settings_path) != OK: return 0
	var value = config.get_value("community", key, 0)
	return value if value is int and value >= 0 and value <= maximum else 0

static func _saved_quality() -> int:
	var preset := Quality.BALANCED if OS.has_feature("mobile") else Quality.HIGH
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK: return preset
	var value = cfg.get_value("map","lighting",preset)
	return value if value is int and value in Quality.values() else preset

enum MarkerStyle { ORIGINAL, PR4, ARROW }
# Existing profiles store a bool. Named styles share the same key and pending writes.
const MARKER_VALUES := [true, "pr4", false]
static var marker_style := _saved_marker()

# The offline comparison tool can still opt into classic assets.
static var foundry := true

static func _saved_marker() -> int:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	return maxi(0, MARKER_VALUES.find(cfg.get_value("map", "pixel_actor", true)))

static func pixel_pending() -> bool:
	return _pending.has_section_key("map", "pixel_actor")

static func pixel_enabled() -> bool:
	return marker_style != MarkerStyle.ARROW

static func store_option(section: String, key: String, value: Variant) -> bool:
	# Keep session changes across scenes and retry them together on the next write.
	if section == "map" and key == "pixel_actor":
		marker_style = maxi(0, MARKER_VALUES.find(value))
	elif section == "map" and key == "lighting":
		scene_quality = value
	elif section == "interface" and key == "percent":
		ui_percent = value
	elif section == "interface" and key == "minimap":
		minimap_layout = value
	elif section == "community" and key == "imbalance_fx":
		imbalance_fx = value
	elif section == "community" and key == "k9":
		k9_enabled = value == 1
	elif section == "community" and key == "shock_collar":
		shock_collar_enabled = value == 1
	elif section == "community" and key == "moonlight":
		moonlight_enabled = value == 1
	elif section == "portrait" and key == "suit_black":
		suit_black = value
	elif section == "portrait" and key == "pearl":
		fabric_style = maxi(Fabric.BLACK, FABRIC_VALUES.find(value))
	_pending.set_value(section, key, value)
	var cfg := ConfigFile.new()
	var result := cfg.load(settings_path)
	var path := ProjectSettings.globalize_path(settings_path)
	if result == ERR_PARSE_ERROR:
		# ConfigFile keeps the readable prefix. Preserve the original before repairing it.
		var backup := path + ".bad." + FileAccess.get_md5(path)
		if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(path, backup) != OK: return false
	elif result not in [OK, ERR_FILE_NOT_FOUND]:
		return false
	for group in _pending.get_sections():
		for option in _pending.get_section_keys(group):
			cfg.set_value(group, option, _pending.get_value(group, option))
	var temp := path + ".%d.tmp" % OS.get_process_id()
	if cfg.save(temp) != OK: return false
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	_pending.clear()
	return true

const Sizes := [Vector2i(1024,640), Vector2i(1280,720), Vector2i(1280,800),
	Vector2i(1440,900), Vector2i(1600,900), Vector2i(1680,1050), Vector2i(1920,1080),
	Vector2i(1920,1200), Vector2i(2560,1440), Vector2i(2560,1600)]
static var loaded := false

func _ready() -> void:
	name = "Resolution"
	if OS.has_feature("mobile"):
		hide()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	custom_minimum_size = Vector2(240, 38)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_font_size_override("font_size", 18)
	add_item("独占全屏")
	set_item_metadata(0, EXCLUSIVE)
	add_item("无边框窗口")
	set_item_metadata(1, BORDERLESS)
	var win := get_window()
	for dims: Vector2i in Sizes:
		add_item(_caption(dims))
		set_item_metadata(item_count - 1, dims)
	if not loaded:
		loaded = true
		var cfg := ConfigFile.new()
		if cfg.load(settings_path) == OK and cfg.has_section_key("window","size") and "--resolution" not in OS.get_cmdline_args():
			var saved = cfg.get_value("window", "size")
			if saved is Vector2i and (saved in [EXCLUSIVE, BORDERLESS] or saved in Sizes):
				_apply(saved)
	item_selected.connect(_choose)
	win.size_changed.connect(_sync)
	visibility_changed.connect(_sync)
	_sync()

func _caption(dims: Vector2i) -> String:
	return tr("分辨率　%d × %d") % [dims.x, dims.y]

func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready(): return
	for i in range(2, item_count):
		var dims: Vector2i = get_item_metadata(i)
		set_item_text(i, _caption(dims))
	_sync()

func _sync() -> void:
	if not is_visible_in_tree(): return
	var win := get_window()
	var limit := DisplayServer.screen_get_usable_rect(win.current_screen).size
	var current := win.size
	if win.mode == Window.MODE_FULLSCREEN: current = BORDERLESS
	elif win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN: current = EXCLUSIVE
	select(-1)
	for i in item_count:
		var dims: Vector2i = get_item_metadata(i)
		set_item_disabled(i, dims.x > limit.x or dims.y > limit.y)
		if current == dims: select(i)
	if selected < 0:
		text = _caption(current)

func _choose(index: int) -> void:
	if is_item_disabled(index): return
	var dims: Vector2i = get_item_metadata(index)
	_apply(dims)
	if not store_option("window", "size", dims): push_warning("Could not save window mode.")

func _apply(dims: Vector2i) -> void:
	var win := get_window()
	# Godot's non-exclusive fullscreen is a borderless desktop window.
	# Manually resizing an undecorated window to screen size triggers exclusive mode on Windows.
	if dims == BORDERLESS or dims == EXCLUSIVE:
		win.mode = Window.MODE_FULLSCREEN if dims == BORDERLESS else Window.MODE_EXCLUSIVE_FULLSCREEN
	else:
		var area := DisplayServer.screen_get_usable_rect(win.current_screen)
		if dims.x > area.size.x or dims.y > area.size.y: return
		win.mode = Window.MODE_WINDOWED
		win.size = dims
		win.move_to_center()
	_sync.call_deferred()
