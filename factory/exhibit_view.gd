extends Control

const Options := preload("res://factory/display_options.gd")
const Backdrop := preload("res://factory/studio_backdrop.gdshader")
var viewport := SubViewport.new()
var camera := Camera3D.new()
var display := Node3D.new()
var source: PackedScene
var _leather_level := 2
# Keep grade overrides alive while queued viewport draws still use the previous finish.
var _finishes: Dictionary[StandardMaterial3D, Dictionary] = {}
var model: Node3D
var field := ShaderMaterial.new()
var yaw := 0.0
var pitch := 0.80
var dragging := false
var _drag_pointer := -1
var _home := Vector2.ZERO
const ZoomKeys := {KEY_EQUAL:1, KEY_KP_ADD:1, KEY_MINUS:-1, KEY_KP_SUBTRACT:-1, KEY_0:0, KEY_KP_0:0}
const ZoomLevels := [0.76,1.0,1.35,1.8,2.4]
var zoom_level := 1
var _magnification := 1.0
var _zoom_motion: Tween
var view_keys: Array[Button] = []
var upright := false
var pixel_inspection := false
var thumbnail := false
var compact := false
var equipment_inspection := false
var exhibit_bounds := AABB()
var texture := TextureRect.new()
var ruler := Control.new()
const GagCore := preload("res://items/models/gag_core.glb")
var _gag_core: Node3D
const Armbinder := preload("res://items/models/armbinder.glb")
var fitting_mask := -1
var _collar_lights := -1

func show_armbinder(shoulders: bool, upper_band: bool, wrist_band: bool, asset: PackedScene = Armbinder) -> void:
	show_model(asset, true, false, true)
	var mask := int(shoulders) + 2 * int(upper_band) + 4 * int(wrist_band)
	if mask == fitting_mask:
		return
	fitting_mask = mask
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with("Shoulders_"):
			part.visible = shoulders
		elif part.name.begins_with("UpperBand_"):
			part.visible = upper_band
		elif part.name.begins_with("WristBand_"):
			part.visible = wrist_band
	_render()

func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	var paper := ColorRect.new()
	add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.shader = Backdrop
	paper.material = field
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	# A page can replace this preview before its first draw. In OpenGL, destroying
	# an unrendered sky in the same frame leaks its two radiance textures.
	RenderingServer.frame_pre_draw.connect(_setup_environment.bind(stage), CONNECT_ONE_SHOT)
	stage.add_child(display)
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	_light(stage, Vector3(-3,5,4), Color("#ffe7cd"), 2.1)
	_light(stage, Vector3(4,2,-4), Color("#a7cfe7"), 1.9)
	_light(stage, Vector3(2,1,4), Color("#f0f1ff"), 0.65)
	_set_preview(null)
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(texture)
	texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ruler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ruler)
	ruler.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ruler.draw.connect(_draw_frame)
	if not thumbnail and not compact:
		for step in [-1,0,1]:
			_make_view_key(step)
	resized.connect(_render)
	visibility_changed.connect(_visibility)
	focus_entered.connect(ruler.queue_redraw)
	focus_exited.connect(ruler.queue_redraw)
	_render()

func _setup_environment(stage: Node3D) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#d6edf9")
	sky_mat.sky_horizon_color = Color("#626779")
	sky_mat.ground_horizon_color = Color("#58515a")
	sky_mat.ground_bottom_color = Color("#20252c")
	sky.sky_material = sky_mat
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.ambient_light_energy = 0.66
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	stage.add_child(env)

func _make_view_key(step: int) -> void:
	var key := Button.new()
	add_child(key)
	view_keys.append(key)
	key.focus_mode = Control.FOCUS_NONE
	key.flat = true
	key.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	key.tooltip_text = ["缩小","复位","放大"][step+1]
	key.accessibility_name = key.tooltip_text
	key.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT if step>0 else (PRESET_BOTTOM_LEFT if step<0 else PRESET_TOP_LEFT))
	key.offset_left = -50 if step>0 else 8
	key.offset_top = -50 if step else 8
	key.size = Vector2(42,42)
	key.pressed.connect(_adjust_view.bind(step))
	key.draw.connect(func():
		var c := key.size*.5
		var tone := Color("#91edd9") if key.is_hovered() else Color("#dce4fa")
		if key.disabled: tone.a = .34
		key.draw_circle(c,17,Color("#0a1323c0"),true,-1,true)
		key.draw_arc(c,17,0,TAU,36,Color(tone,tone.a*.4),1,true)
		if step:
			key.draw_line(c-Vector2(7,0),c+Vector2(7,0),tone,2,true)
			if step>0:key.draw_line(c-Vector2(0,7),c+Vector2(0,7),tone,2,true)
		else:
			key.draw_arc(c,8,-PI*.85,PI*.88,28,tone,2,true)
			key.draw_polyline(PackedVector2Array([c+Vector2(-7,-10),c+Vector2(-7,-3),c+Vector2(0,-3)]),tone,2,true)
	)
	key.hide()

func _reset_zoom() -> void:
	if _zoom_motion: _zoom_motion.kill()
	zoom_level = 1
	_magnification = 1.0

func _adjust_view(step: int) -> void:
	dragging = false
	grab_focus()
	if not step:
		_reset_zoom()
		yaw = _home.x
		pitch = _home.y
		_render()
		return
	var level := clampi(zoom_level+step,0,ZoomLevels.size()-1)
	if level==zoom_level:return
	zoom_level = level
	if _zoom_motion: _zoom_motion.kill()
	_zoom_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_zoom_motion.tween_method(func(scale_by: float):
		_magnification = scale_by
		_render(),_magnification,ZoomLevels[level],.15)

func _light(stage: Node3D, pos: Vector3, tone: Color, energy: float) -> void:
	var lamp := DirectionalLight3D.new()
	stage.add_child(lamp)
	lamp.position = pos
	lamp.look_at(Vector3.ZERO)
	lamp.light_color = tone
	lamp.light_energy = energy

func _set_preview(art: Texture2D) -> void:
	dragging = false
	texture.texture = art if art else viewport.get_texture()
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if art else TextureRect.STRETCH_SCALE
	mouse_default_cursor_shape = Control.CURSOR_ARROW if art else Control.CURSOR_DRAG
	tooltip_text = "" if art else ("拖动旋转 · 双击复位" if OS.has_feature("mobile") else "拖动旋转 · 双击复位 · 方向键微调")
	accessibility_name = "穿戴预览" if art else "旋转模型"

func _remember_home() -> void:
	# Start and reset at exactly the same Vector2 precision.
	_home = Vector2(yaw,pitch)
	yaw = _home.x
	pitch = _home.y

func show_model(asset: PackedScene, front := false, pixel := false, equipment := false) -> void:
	if texture.texture != viewport.get_texture():
		_set_preview(null)
	var gear := asset != null and asset.resource_path.begins_with("res://items/models/gear/")
	equipment = equipment or gear
	if source == asset and equipment_inspection == equipment and not pixel and not pixel_inspection:
		return
	_reset_zoom()
	equipment_inspection = equipment
	pixel_inspection = pixel
	viewport.msaa_3d = Viewport.MSAA_DISABLED if pixel else Viewport.MSAA_4X
	texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if pixel else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	fitting_mask = -1
	_collar_lights = -1
	source = asset
	_leather_level = 2
	_gag_core = null
	if model:
		display.remove_child(model)
		model.queue_free()
		model = null
	if asset:
		model = asset.instantiate()
		display.add_child(model)
		if pixel or equipment_inspection:
			var parts := model.find_children("*", "MeshInstance3D", true, false)
			var to_display := display.global_transform.affine_inverse()
			for i in parts.size():
				var part:MeshInstance3D = parts[i]
				var bounds:AABB = to_display * part.global_transform * part.get_aabb()
				exhibit_bounds = bounds if i == 0 else exhibit_bounds.merge(bounds)
	yaw = 0.0 if pixel else -0.29
	front = front or gear
	upright = front
	pitch = PI/2 if pixel else (0.25 if front else 0.95)
	if thumbnail:
		yaw = -0.4
		pitch = 0.46
	elif asset == Armbinder:
		# Keep the chest link centered over the sleeve until the player rotates it.
		yaw = -0.08
		pitch = 0.10
	elif pixel and model and model.has_meta(&"inspection_angles"):
		var angles: Vector2 = model.get_meta(&"inspection_angles")
		yaw = angles.x
		pitch = angles.y
	_remember_home()
	_render()

const Binding := preload("res://player/restraint.gd")
const LeatherColors := {
	3: {"Hide":"#302d38","Edge":"#191822","Liner":"#17151a","Cord":"#918c99"},
	4: {"Hide":"#214779","Edge":"#102345","Liner":"#141d33","Cord":"#8faece"}
}
const RopeColors := {
	3: {"Fibre":"#8a1726"},
	4: {"Fibre":"#0d3662"}
}

func _show_gag_core(extended: bool) -> void:
	if extended == (_gag_core != null and _gag_core.visible):
		return
	# Both straps use the Patent mesh as the centre of the interchangeable core.
	var ball := model.get_node("Patent") as MeshInstance3D
	if not _gag_core:
		_gag_core = GagCore.instantiate()
		model.add_child(_gag_core)
		_gag_core.position = ball.transform * ball.get_aabb().get_center()
	ball.visible = not extended
	_gag_core.visible = extended
	yaw = -1.15 if extended else -0.29
	pitch = 0.54 if extended else 0.25
	_remember_home()
	_render()

# 模型默认正对镜头展示的种类。
const FRONT_VIEW := {Binding.Kind.BALL_GAG: true, Binding.Kind.HARNESS_GAG: true, Binding.Kind.OPENER: true, Binding.Kind.CLOTH_WAD: true, Binding.Kind.MOUTH_PLUG: true, Binding.Kind.BIT_GAG: true, Binding.Kind.CLOTH_GAG: true, Binding.Kind.X_GAG: true, Binding.Kind.BLINDFOLD: true, Binding.Kind.HIGH_HEELS: true}

func show_equipment(asset: PackedScene, kind: Binding.Kind, level: int, dildo_gag := false, rear := false) -> void:
	var same := source == asset
	show_model(asset, FRONT_VIEW.get(kind, false), false, true)
	if kind == Binding.Kind.INSERT_WAND and not same:
		# Show the raised tip and the pearlescent underside in one view.
		yaw = 0.40
		pitch = -0.37
		_remember_home()
		_render()
	if kind == Binding.Kind.LATEX_SUIT and (not same or (_home.x > 0) != rear):
		yaw = PI - 0.18 if rear else -0.18
		pitch = 0.08
		_remember_home()
		_render()
	if kind == Binding.Kind.MOUTH_PLUG:
		for part in model.find_children("Core_*","MeshInstance3D",true,false):
			part.visible = dildo_gag
		_render()
	if Binding.Traits.of(kind, "ball"):
		_show_gag_core(dildo_gag)
		return
	var rope: bool = Binding.Traits.row(kind).family == Binding.Family.ROPE
	if (not rope and not Binding.Traits.of(kind, "upgradable")) or level == _leather_level:
		return
	_leather_level = level
	var colors := RopeColors if rope else LeatherColors
	var palette: Dictionary = colors.get(level,{})
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var base := part.mesh.surface_get_material(i) as StandardMaterial3D
			if not base or not colors[3].has(base.resource_name):
				continue
			var finish: StandardMaterial3D
			if palette.has(base.resource_name):
				var finishes: Dictionary = _finishes.get_or_add(base, {})
				if not finishes.has(level):
					finish = base.duplicate()
					finish.albedo_color = Color(palette[base.resource_name])
					finishes[level] = finish
				finish = finishes[level]
			part.set_surface_override_material(i,finish)
	_render()

func show_collar_lights(collar: Binding.ShockCollar) -> void:
	if not model: return
	var strength := collar.strength if collar and collar.ready else 0
	if _collar_lights == strength: return
	_collar_lights = strength
	for i in 3:
		var lamp := model.find_child("Power%d" % (i+1), true, false) as MeshInstance3D
		if lamp: lamp.visible = i < strength
	_render()

func _visibility() -> void:
	dragging = false
	if is_visible_in_tree():
		_render()
	else:
		_reset_zoom()
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _render() -> void:
	if not is_node_ready() or not is_visible_in_tree() or size.x < 2 or size.y < 2:
		return
	var density := 2.0 if compact else (0.5 if pixel_inspection and not thumbnail else 1.0)
	viewport.size = Vector2i((size * density).ceil())
	field.set_shader_parameter("dimensions", size)
	camera.size = maxf(3.0 if upright else 2.1, 3.35 * size.y / size.x)
	var eye := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*5.0
	var right := Vector3(cos(yaw),0,-sin(yaw))
	var back := eye.normalized()
	var up := back.cross(right)
	camera.transform = Transform3D(Basis(right,up,back),eye)
	if equipment_inspection or pixel_inspection:
		var span := exhibit_bounds.size
		camera.size = 1.14 * maxf(up.abs().dot(span),right.abs().dot(span)*size.y/size.x)
		var angled := equipment_inspection or (model and model.has_meta(&"inspection_angles"))
		if thumbnail or angled:
			camera.position += exhibit_bounds.get_center()
		if angled:
			# Keep a readable width even for edge-on views.
			camera.size = maxf(camera.size, span.length() * .50)
	camera.size /= _magnification
	if not view_keys.is_empty():
		var active := model!=null and not compact and not thumbnail and size.x>=200 and size.y>=140
		view_keys[0].visible = active
		view_keys[2].visible = active
		view_keys[0].disabled = zoom_level==0
		view_keys[2].disabled = zoom_level==ZoomLevels.size()-1
		view_keys[1].visible = active and (zoom_level!=1 or Vector2(yaw,pitch)!=_home)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	ruler.queue_redraw()

func _draw_frame() -> void:
	var edge := Color("#899da593")
	var gap := 4.0 if compact else 12.0
	for x in [gap,size.x-gap]:
		for y in [gap,size.y-gap]:
			if not view_keys.is_empty() and (view_keys[0].visible if y>gap else (x==gap and view_keys[1].visible)): continue
			var corner := Vector2(x,y)
			ruler.draw_line(corner,corner+Vector2(12 if x==gap else -12,0),edge,1.4)
			ruler.draw_line(corner,corner+Vector2(0,12 if y==gap else -12),edge,1.4)
	if not compact:
		for i in range(-5,6):
			var x := size.x*0.5+i*8.0
			ruler.draw_line(Vector2(x,size.y-10),Vector2(x,size.y-10-(5 if i==0 else 2)),edge)
		if model:
			var mark := size.x*.5 + wrapf(yaw-_home.x,-PI,PI) * 40.0 / PI
			ruler.draw_circle(Vector2(mark,size.y-12),3,Color("#84e2d5"),true,-1,true)
	if has_focus():
		ruler.draw_rect(Rect2(Vector2.ONE,size-Vector2(2,2)),Color("#b2b9fa"),false,1)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_SIZE_CHANGED]:
		dragging = false

func _gui_input(event: InputEvent) -> void:
	if not model: return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION: return
	var limit := PI/2 if pixel_inspection else 1.4
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var pointer: int = event.index if event is InputEventScreenTouch else -1
		if dragging and pointer != _drag_pointer: return
		var reset: bool = event.double_tap if event is InputEventScreenTouch else event.double_click
		dragging = event.pressed and not reset
		if event.pressed:
			_drag_pointer = pointer
			grab_focus()
		if event.pressed and reset:
			_adjust_view(0)
			accept_event()
			return
	elif event is InputEventKey and event.pressed and not event.echo and not event.is_command_or_control_pressed() and event.keycode in ZoomKeys and not view_keys.is_empty():
		_adjust_view(ZoomKeys[event.keycode])
		accept_event()
		return
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if not dragging or _drag_pointer != (event.index if event is InputEventScreenDrag else -1): return
		yaw -= event.relative.x * 0.010
		pitch = clampf(pitch + event.relative.y * 0.009, -limit, limit)
	elif event.is_action_pressed("ui_left",true) or event.is_action_pressed("ui_right",true):
		yaw += -0.13 if event.is_action_pressed("ui_left",true) else 0.13
	elif event.is_action_pressed("ui_up",true) or event.is_action_pressed("ui_down",true):
		pitch = clampf(pitch + (0.13 if event.is_action_pressed("ui_up",true) else -0.13),-limit,limit)
	else:
		return
	_render()
	accept_event()
