extends OptionButton

const Skins := preload("res://player/skins.gd")
const Session := preload("res://player/save_session.gd")

static var _pending := ConfigFile.new()
static var settings_path := "user://display.cfg":
	set(path):
		settings_path = path
		_pending.clear()
		fabric_style = _saved_fabric()
		suit_black = _saved_suit_black()
		iron_skin = &""
		home_skin = &""
		marker_style = _saved_marker()
		overhead_standing = _saved_overhead()
		scene_quality = _saved_quality()
		Engine.max_fps = _saved_frame_limit()
		ui_percent = _saved_percent()
		hud_opacity = _saved_opacity()
		auto_fold = _saved_toggle("auto_fold",true)
		Skins.healthy = _saved_toggle("healthy",false)
		health_skin = Skins.CASUAL
		minimap_layout = _saved_minimap()
		imbalance_fx = _community("imbalance_fx",2)
		k9_enabled = _community("k9",1) == 1
		shock_collar_enabled = _community("shock_collar",1) == 1
		moonlight_enabled = _community("moonlight",1) == 1

const BORDERLESS := Vector2i.ZERO
const EXCLUSIVE := Vector2i(-1, -1)

const FRAME_LIMITS := [60, 90, 120, 144, 0]
const UI_SIZES := [80, 90, 100, 110, 120]
# Position is a fraction of the available travel, so edges survive resizing.
const DEFAULT_MAP := Vector3(0, 1, 1)
const MAP_MIN := 0.7
const MAP_MAX := 2.0
static var ui_percent := _saved_percent()
# Percentages for the bottom command bar (x) and right sidebar (y).
static var hud_opacity := _saved_opacity()
static var auto_fold := _saved_toggle("auto_fold",true)
static var healthy: bool:
	get: return Skins.healthy
static var health_skin := Skins.CASUAL
static var minimap_layout := _saved_minimap()

static func _static_init() -> void:
	Engine.max_fps = _saved_frame_limit()
	Skins.healthy = _saved_toggle("healthy",false)

static func _saved_toggle(key: String, fallback: bool) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	return cfg.get_value("interface",key,fallback) == true

static func _saved_opacity() -> Vector2i:
	var cfg := ConfigFile.new()
	var full := Vector2i(100,100)
	if cfg.load(settings_path) != OK: return full
	var value: Variant = cfg.get_value("interface","hud_opacity",full)
	return value.clamp(Vector2i.ZERO,full) if value is Vector2i else full

static func _saved_frame_limit() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK: return 60
	var limit: Variant = cfg.get_value("window","max_fps",60)
	return limit if limit is int and limit in FRAME_LIMITS else 60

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
static var iron_skin: StringName
static var home_skin: StringName
static var iron_triad: bool:
	get: return iron_skin == Skins.DEFECT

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

# The home portrait has no field equipment layers. Keep the last field fabric.
static var home_casual: bool:
	get: return home_skin == Skins.CASUAL

# Old saves inherit the original device preference once. New games start in black.
static func restore_wardrobe() -> void:
	var game: Session = Session.current
	var archive: Dictionary = game.files.get("progress",{}).get("escape",{}).get("archive",{}) if game else {}
	var outfit: Dictionary = game.files.wardrobe.portrait if game and game.files.has("wardrobe") else {}
	fabric_style = FABRIC_VALUES.find(outfit.pearl) if outfit else _saved_fabric()
	if fabric_style == Fabric.SKIN and not Skins.owns(archive,Skins.NUDE_TONE): fabric_style = Fabric.BLACK
	home_skin = _equipped(outfit,archive,"home")
	var chosen: StringName = outfit.get("health_skin",home_skin)
	health_skin = chosen if health_available(archive,chosen) else Skins.CASUAL
	iron_skin = _equipped(outfit,archive,"iron")
	suit_black = outfit.get("suit_black",_saved_suit_black())
	if game and not outfit: _remember_wardrobe(game)

static func health_art() -> Texture2D:
	return load(Skins.LIST[health_skin].pose)

static func health_available(archive: Dictionary, id: StringName) -> bool:
	return id == Skins.CASUAL or (id in Skins.LIST and Skins.LIST[id].slot == "home" and Skins.owns(archive,id))

static func _equipped(outfit: Dictionary, archive: Dictionary, slot: String) -> StringName:
	var id = outfit.get(slot+"_skin",&"")
	if id is StringName and id in Skins.LIST and Skins.LIST[id].slot == slot and Skins.owns(archive,id): return id
	return &""

static func _remember_wardrobe(game: Session) -> void:
	game.files.wardrobe = {"portrait":{"pearl":FABRIC_VALUES[fabric_style],"home_casual":home_casual,
		"home_skin":home_skin,"health_skin":health_skin,"iron_skin":iron_skin,"suit_black":suit_black}}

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
static var overhead_standing := _saved_overhead()

# The offline comparison tool can still opt into classic assets.
static var foundry := true

static func _saved_marker() -> int:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	return maxi(0, MARKER_VALUES.find(cfg.get_value("map", "pixel_actor", true)))

static func _saved_overhead() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK: return true
	return cfg.get_value("map","overhead_standing",true) != false

static func pixel_pending() -> bool:
	return _pending.has_section_key("map", "pixel_actor") or _pending.has_section_key("map","overhead_standing")

static func pixel_enabled() -> bool:
	return marker_style != MarkerStyle.ARROW

static func store_option(section: String, key: String, value: Variant) -> bool:
	if section == "portrait":
		if healthy and key in ["pearl","home_skin","iron_skin","suit_black"]: return false
		if key == "health_skin" and (not healthy or not Session.current): return false
	if section == "portrait" and Session.current:
		var archive: Dictionary = Session.current.files.get("progress",{}).get("escape",{}).get("archive",{})
		if key == "health_skin" and not health_available(archive,value): return false
		if key in ["home_skin","iron_skin"] and value != &"":
			if not value in Skins.LIST or Skins.LIST[value].slot+"_skin" != key or not Skins.owns(archive,value): return false
		if key == "pearl" and value is String and value == "skin" and not Skins.owns(archive,Skins.NUDE_TONE): return false
	# Keep session changes across scenes and retry them together on the next write.
	if section == "map" and key == "pixel_actor":
		marker_style = maxi(0, MARKER_VALUES.find(value))
	elif section == "map" and key == "overhead_standing":
		overhead_standing = value
	elif section == "map" and key == "lighting":
		scene_quality = value
	elif section == "window" and key == "max_fps":
		if not value is int or value not in FRAME_LIMITS: return false
		Engine.max_fps = value
	elif section == "interface" and key == "percent":
		ui_percent = value
	elif section == "interface" and key == "hud_opacity":
		hud_opacity = value
	elif section == "interface" and key == "healthy":
		Skins.healthy = value
	elif section == "interface" and key == "auto_fold":
		auto_fold = value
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
	elif section == "portrait" and key == "iron_skin":
		iron_skin = value
	elif section == "portrait" and key == "health_skin":
		health_skin = value
	elif section == "portrait" and key == "home_skin":
		home_skin = value
	elif section == "portrait" and key == "pearl":
		fabric_style = maxi(Fabric.BLACK, FABRIC_VALUES.find(value))
	if Session.current and section == "portrait" and key in ["pearl","health_skin","home_skin","iron_skin","suit_black"]:
		_remember_wardrobe(Session.current)
		return true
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
