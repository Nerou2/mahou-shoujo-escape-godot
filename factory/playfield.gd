extends RefCounted

const COMMAND_HEIGHT := 106.0
const DOCK := COMMAND_HEIGHT + 12.0
const HEADER := 52.0
const INSPECTOR := 292.0
const PORTRAIT_ASPECT := 0.30
# Keep the room framing and blindfold reach stable as the HUD changes shape.
const ROOM_VIEW_HEIGHT := 196.5

static var wide := false
static var folded := false

# Preserve the original portrait box independently of the action bar and sidebar.
static func portrait_size(viewport: Vector2, flip_height: float) -> Vector2:
	var available := viewport.y - 171.0
	var original_side := viewport.x - roundf(viewport.x * 0.65)
	var height := minf(available, original_side * 0.42 / PORTRAIT_ASPECT)
	return Vector2(height * PORTRAIT_ASPECT, minf(height, available - flip_height))

static func rect(viewport: Vector2) -> Rect2:
	if wide: return Rect2(Vector2.ZERO, viewport)
	return Rect2(0, 0, viewport.x - roundf(portrait_size(viewport, 0).x) - (0.0 if folded else INSPECTOR), viewport.y - DOCK)

# Lighting and fog extend behind translucent panels. Targeting and camera
# framing continue to use rect(), independently of the player's HUD preferences.
static func render_rect(viewport: Vector2) -> Rect2:
	var area := rect(viewport)
	var opacity := preload("res://factory/display_options.gd").hud_opacity
	if opacity.x < 100: area.size.y = viewport.y
	if opacity.y < 100: area.size.x = viewport.x
	return area

static func camera_bias(viewport: Vector2, zoom: Vector2) -> Vector2:
	return (viewport * 0.5 - rect(viewport).get_center()) / zoom
