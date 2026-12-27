extends Control

const Keys := preload("res://factory/key_bindings.gd")

const ActorMarker := preload("res://player/marker.gd")
const MapFloor := preload("res://search_floor.gd")
const Memory := preload("res://factory/explored_map.gd")
const Fog := preload("res://factory/map_visibility.gdshader")
const FontFace := preload("res://factory/art/fonts/body.otf")
const Gold := Color("#ffca77")
const Mint := Color("#70e2cf")
const Ink := Color("#121826")
const Paper := Color("#e2ecf6")
const MiniSize := Vector2(216, 148)
const Landmarks := preload("res://factory/map_landmarks.gd")
const Notes := Landmarks.Notes
const VentMarks := preload("res://modpanel/vent_marks.gd")
const FixtureMarks := preload("res://modpanel/fixture_marks.gd")
var _fixtures := preload("res://modpanel/fixture_overlay.gd").new()
var _fixture_refresh := 0
var _vent_spots: Dictionary[Node2D, Vector2] = {}
var _vent_info := {}
var landmarks: Landmarks
const Security := preload("res://factory/security.gd")
var security: Security
var _tracking_units := false
var _mod_enemies := false
var _mini_wheel := false
var _mini_zoom := 1.0
signal mini_zoom_changed(value: float)
const OfflineEnemy := Color("#b5b5b5")
var _spots: Dictionary[Node2D, Vector2] = {}
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const EdgeRadius := 25.0
const MaxZoom := 3
const ZoomStep := 1.5
const LabelSize := 19
const MapItem := preload("res://items/item.gd")
var _world_tools := false
var _warp_button: Button
var _warp_more: Button
var _warp_bar: PanelContainer
var _warp_x: LineEdit
var _warp_y: LineEdit
var _warp_label: Label
var _warp_ok: Button
var _warp_back: Button
var _warp_point := Vector2.INF
var _warp_previous := Vector2.INF
var _warp_run := ""
const BarHeight := 68.0
const DistrictLine := Color("#ff8979")
const DistrictNames := ["西北区","西南区","东北区","东南区"]
var _floor_map: MapFloor
var _district_edges: Array[Rect2] = []
var _district := 0

signal dismissed
signal expand_requested
var layout: Dictionary
var memory: Memory
var reveal_all := false
var compact := false
var player_point := Vector2.INF
var heading := 0.0
var posture := 0
var _body: ActorMarker.Actor.Body
var _extent := Rect2()
var _floors: Array[Rect2] = []
var _occupied: Array[Rect2] = []
var _geometry := Node2D.new()
var _marks := Node2D.new()
var _pressed := false
var _dragging := false
var _origin := Vector2.ZERO
var _last_drag := Vector2.ZERO
var _edge_site: Node2D
var _height_hits: Dictionary[Node2D, Rect2] = {}
var _player_edge := Vector2.INF
var _contacts: Dictionary[int, Vector2] = {}
var _pinch_span := 0.0
var _filters: Array[Button] = []
var _counts := PackedInt32Array()
var _kind := -1
var _prior_zoom := 0
var _prior_pan := Vector2.ZERO
var _matches: Array[Node2D] = []
var _preview: Node2D
var _ping_site: Node2D
var _browse_motion: Tween
var _browse_buttons: Array[Button] = []
var _reset_filter: Button
var _scrub: Control
var _mark_preview: Button
var _zoom_tween: Tween
var _zoom_flash := 0.0
var _feedback: Node2D
var _pulse: Tween
var _phase := 1.0
var _pulse_player := false
var _hovered: Node2D
var _close: Button
var _pan := Vector2.ZERO
var _zoom := 0
var _zoom_buttons: Array[Button] = []
var _locate: Button
var _target: Button
var _opposite: Button
var _clear: Button
var _target_text := ""
var _travel := Vector2.ZERO
var _centered := Vector2.ZERO
const Device := preload("res://factory/input_device.gd")
var device: Device

func configure(floor_map: MapFloor, explored: Memory, debug: bool, mini: bool, input_device: Device, places: Landmarks) -> void:
	landmarks = places
	landmarks.changed.connect(_refresh_tracking)
	device = input_device
	device.changed.connect(_marks.queue_redraw)
	_floor_map = floor_map
	layout = floor_map.active_plan
	memory = explored
	reveal_all = debug
	compact = mini
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	accessibility_name = "放大地图" if compact else "探索地图"
	if compact:
		size = MiniSize
		mouse_entered.connect(_marks.queue_redraw)
		mouse_exited.connect(_marks.queue_redraw)
	for f in layout.floors:
		var area := Rect2(f[0], f[1], f[2], f[3])
		_floors.append(area)
		_extent = _extent.merge(area) if _extent.has_area() else area
	if not debug:
		var mask := ShaderMaterial.new()
		mask.shader = Fog
		var bounds := _to_plan(memory.bounds)
		mask.set_shader_parameter("plan_bounds", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
		mask.set_shader_parameter("explored", memory.texture)
		_geometry.material = mask
	add_child(_geometry)
	_geometry.draw.connect(_paint_plan)
	add_child(_marks)
	_marks.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_marks.draw.connect(_paint_marks)
	resized.connect(_frame)
	if not compact:
		_feedback = Node2D.new()
		add_child(_feedback)
		_feedback.draw.connect(_draw_feedback)
		mouse_exited.connect(_hover.bind(null))
		_close = _map_button(self,"收起地图")
		_close.text = "×"
		_close.pressed.connect(_dismiss_map)
		_make_zoom_controls()
		_make_filters()
		visibility_changed.connect(_stop_browse)
		_locate = _map_button(self, "定位角色")
		_locate.pressed.connect(func(): _focus_point(player_point,true))
		_locate.draw.connect(_draw_locate)
		_target = _map_button(self, "定位标记")
		_target.pressed.connect(func(): _focus_point(landmarks.sites[landmarks.tracked]))
		_target.draw.connect(_draw_target)
		_opposite = _map_button(self,"切换到管道另一端")
		_opposite.text = "另一端"
		_opposite.add_theme_font_size_override("font_size",18)
		_opposite.pressed.connect(_switch_vent)
		_clear = _map_button(self, "取消标记")
		_clear.text = "×"
		_clear.pressed.connect(func(): landmarks.toggle_tracking(landmarks.tracked))
		_refresh_tracking()
		if FixtureMarks.Mode.allows_panel(): _make_warp_bar()

func set_world_tools(value: bool) -> void:
	if compact or not _warp_button: return
	_world_tools = value and FixtureMarks.Mode.allows_panel()
	_sync_warp()

func _warp_action(parent: Control, caption: String, action: Callable) -> Button:
	var button := _map_button(parent,caption)
	button.text = caption
	button.add_theme_font_size_override("font_size",17)
	button.custom_minimum_size = Vector2(22 + caption.length() * 17,38)
	button.pressed.connect(action)
	return button

func _warp_field(row: HBoxContainer, axis: String) -> LineEdit:
	var caption := Label.new()
	caption.text = axis
	row.add_child(caption)
	var field := LineEdit.new()
	field.custom_minimum_size.x = 105
	field.accessibility_name = "传送坐标 " + axis
	field.text_changed.connect(_warp_edited.unbind(1))
	row.add_child(field)
	return field

func _make_warp_bar() -> void:
	_warp_button = _warp_action(self,"传送",_warp_to_marker)
	_warp_button.position = Vector2(7,11)
	_warp_button.size = Vector2(56,46)
	_warp_button.hide()
	_warp_more = _warp_action(self,"坐标与返回",_begin_warp)
	_warp_more.position = Vector2(69,11)
	_warp_more.size = Vector2(112,46)
	_warp_more.hide()
	_warp_bar = PanelContainer.new()
	add_child(_warp_bar)
	_warp_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_warp_bar.offset_left = 5
	_warp_bar.offset_right = -73
	_warp_bar.offset_top = 4
	_warp_bar.offset_bottom = 64
	_warp_bar.add_theme_stylebox_override("panel",Style.box(Ink,Mint,4,2))
	_warp_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	_warp_bar.add_child(row)
	_warp_x = _warp_field(row,"X")
	_warp_y = _warp_field(row,"Y")
	_warp_label = Label.new()
	_warp_label.clip_text = true
	_warp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_warp_label.add_theme_font_override("font",FontFace)
	_warp_label.add_theme_font_size_override("font_size",16)
	row.add_child(_warp_label)
	_warp_ok = _warp_action(row,"确认传送",_relocate.bind(false))
	_warp_back = _warp_action(row,"返回上次位置",_relocate.bind(true))
	_warp_action(row,"取消",_cancel_warp)
	_warp_bar.hide()
	visibility_changed.connect(_sync_warp)

func _warp_stage():
	if not _world_tools or not FixtureMarks.Mode.allows_panel() or not is_inside_tree(): return null
	var stage = get_tree().current_scene
	if not is_instance_valid(stage) or stage.is_queued_for_deletion() or not stage.is_ancestor_of(self): return null
	if not stage.has_method("_relocate_player") or stage.escaped or not is_instance_valid(stage.player): return null
	return stage

func _sync_warp() -> void:
	if not _warp_bar: return
	_cancel_warp()
	_warp_button.visible = is_visible_in_tree() and _warp_stage() != null
	_sync_marker_warp()

func _marker_position() -> Vector2:
	var site := landmarks.tracked
	if not (site is Landmarks.Waypoint or site is Notes.Pin) or not landmarks.sites.has(site): return Vector2.INF
	return landmarks.sites[site] * MapFloor.PLAN_SCALE + MapFloor.OFFSET

func _sync_marker_warp() -> void:
	if not _warp_more: return
	_warp_more.visible = _warp_button.visible and _marker_position().is_finite()
	_warp_button.tooltip_text = "传送至当前追踪的标记，并保留标记" if _warp_more.visible else "点选位置、输入坐标或返回上次位置"
	_layout_filters()
	_marks.queue_redraw()

func _warp_to_marker() -> void:
	var point := _marker_position()
	_begin_warp()
	if point.is_finite() and _warp_bar.visible:
		_warp_preview(point)
		_relocate(false)

func _cancel_warp() -> void:
	if not _warp_bar: return
	_clear_gesture()
	_warp_bar.hide()
	_warp_point = Vector2.INF
	_marks.queue_redraw()

func _dismiss_map() -> void:
	if _warp_bar and _warp_bar.visible:
		_cancel_warp()
	else:
		dismissed.emit()

func _begin_warp() -> void:
	var stage = _warp_stage()
	if not stage: return
	_stop_browse()
	_clear_gesture()
	_hover(null)
	var run: String = stage.player.build.progress.run_id
	if _warp_run != run:
		_warp_run = run
		_warp_previous = Vector2.INF
	_warp_back.disabled = not _warp_previous.is_finite()
	_warp_back.tooltip_text = "仅可返回本局上一次传送前的位置"
	if not _warp_back.disabled:
		_warp_back.tooltip_text = "返回 X %s   Y %s" % [_warp_previous.x,_warp_previous.y]
	_warp_bar.show()
	_warp_x.clear()
	_warp_y.clear()
	_warp_preview(Vector2.INF)

func _warp_edited() -> void:
	var point := Vector2.INF
	if _warp_x.text.is_valid_float() and _warp_y.text.is_valid_float():
		point = Vector2(_warp_x.text.to_float(), _warp_y.text.to_float())
	_warp_preview(point)

func _warp_preview(point: Vector2) -> void:
	_warp_point = point
	_warp_ok.disabled = not point.is_finite()
	var text := "单击地图或输入坐标。墙内和图外可能卡住，出口可能直接结算。"
	if point.is_finite():
		var room := _floor_map.location_at(point) if Rect2(_floor_map.view_bounds()).has_point(point) else ""
		text = "%s   X %s   Y %s\n不限落点，谨防卡住或直接结算。" % [room if room else "地图外",point.x,point.y]
	elif _warp_x.text or _warp_y.text:
		text = "请输入有效的有限 X、Y 坐标。"
	_warp_label.text = text
	_warp_label.tooltip_text = text
	_marks.queue_redraw()

func _relocate(previous: bool) -> void:
	var stage = _warp_stage()
	if not stage or not _warp_bar.visible or not is_visible_in_tree(): return
	var p = stage.player
	if p.build.progress.run_id != _warp_run: return
	var point := _warp_previous if previous else _warp_point
	if not point.is_finite(): return
	if p.being_escorted or p.bed.transferring or p.grip_owner() or p.steering_decoy or get_tree().get_first_node_in_group(&"active_lockpick"):
		_warp_label.text = "请等押送、移动或交互结束后再传送。"
		return
	var origin: Vector2 = p.global_position
	# 只记录本局传送前的位置。回程不依赖当前地图的可见范围。
	if origin != point: _warp_previous = origin
	stage._relocate_player(point)
	if stage.lines: stage.lines.previous = point
	_cancel_warp()
	dismissed.emit()

func _map_button(parent: Control, label: String) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", FontFace)
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_stylebox_override("normal", Style.box(Style.Ocean, Style.Edge, 4, 2))
	button.add_theme_stylebox_override("disabled", Style.box(Ink, Style.Rim, 4, 2))
	button.add_theme_stylebox_override("hover", Style.box(Style.Plate, Mint, 4, 2))
	button.add_theme_stylebox_override("pressed", Style.box(Style.Rim, Mint, 4, 2))
	button.accessibility_name = label
	button.tooltip_text = label
	return button

func _make_filters() -> void:
	_counts.resize(Landmarks.Titles.size())
	for i in Landmarks.Titles.size():
		var button := _map_button(self,Landmarks.Titles[i])
		button.pressed.connect(_filter_map.bind(i))
		button.draw.connect(_draw_filter.bind(button,i))
		_filters.append(button)
	for step in [-1,1]:
		var button := _map_button(self,"上一个地点" if step<0 else "下一个地点")
		button.text = "‹" if step<0 else "›"
		button.size = Vector2(48,48)
		button.pressed.connect(_browse.bind(step))
		_browse_buttons.append(button)
	_scrub = Control.new()
	add_child(_scrub)
	_scrub.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	_scrub.gui_input.connect(_seek)
	_scrub.draw.connect(_draw_scrub)
	_mark_preview = _map_button(self,"标记地点")
	_mark_preview.add_theme_font_size_override("font_size",18)
	_mark_preview.clip_text = true
	_mark_preview.pressed.connect(_toggle_preview)
	_reset_filter = _map_button(self,"显示全部地点")
	_reset_filter.text = "全部"
	_reset_filter.tooltip_text = "显示全部地点　Backspace" if not OS.has_feature("mobile") else "显示全部地点"
	_reset_filter.add_theme_font_size_override("font_size",18)
	_reset_filter.pressed.connect(_filter_map.bind(-1))

func _layout_filters() -> void:
	var left := 240 if size.x>=1180 else 70
	if _warp_more and _warp_more.visible: left = maxi(left, 188)
	var step := minf(130,floorf((size.x-left-80)/_filters.size()))
	for i in _filters.size():
		var button := _filters[i]
		button.position = Vector2(left+i*step,9)
		button.size = Vector2(step-5,50)
	var y := size.y-BarHeight+10
	var start := 80 if size.x<1150 else 165
	_browse_buttons[0].position = Vector2(start,y)
	_scrub.position = Vector2(start+48,y)
	_scrub.size = Vector2(clampf(size.x-1120,84,244),48)
	_browse_buttons[1].position = Vector2(_scrub.position.x+_scrub.size.x,y)
	_mark_preview.position = Vector2(_browse_buttons[1].position.x+58,y)
	_reset_filter.position = Vector2(size.x-308,y)
	_reset_filter.size = Vector2(72,48)

func _draw_filter(button: Button, index: int) -> void:
	var active := index == _kind
	if active:
		button.draw_rect(Rect2(1,1,button.size.x-2,48),Color(Mint,.15))
		button.draw_rect(Rect2(2,47,button.size.x-4,3),Mint)
	var wide := button.size.x>=98
	var caption: String = Landmarks.Titles[index]
	var tone := Mint if active else Paper
	Landmarks.symbol(button,Vector2(19,25),index,1.25)
	if wide:
		button.draw_string(FontFace,Vector2(36,22),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16,tone)
	button.draw_string(FontFace,Vector2(36,42 if wide else 32),str(_counts[index]),HORIZONTAL_ALIGNMENT_LEFT,-1,17,tone if active else Style.Print)

# Only discovered, usable sites participate. Never enumerate the scene for this list.
func _index_sites() -> void:
	_counts.fill(0)
	_matches.clear()
	for site in landmarks.sites:
		var kind := Landmarks.kind(site)
		if kind in [Landmarks.Kind.NONE,Landmarks.Kind.PIN]: continue
		_counts[kind] += 1
		if kind == _kind: _matches.append(site)
	for i in _filters.size():
		var button := _filters[i]
		button.disabled = _counts[i]==0
		button.modulate.a = .46 if button.disabled else 1.0
		button.accessibility_name = "%s　%d" % [Landmarks.Titles[i],_counts[i]]
		button.queue_redraw()
	if _matches.is_empty(): _kind = -1
	if not _matches.has(_preview): _preview = null
	if _kind>=0:
		_matches.sort_custom(func(a,b):
			return player_point.distance_squared_to(landmarks.sites[a]) < player_point.distance_squared_to(landmarks.sites[b]))
	_reset_filter.visible = _kind>=0
	_scrub.visible = _reset_filter.visible
	for button in _browse_buttons:
		button.visible = _kind>=0
		button.disabled = _matches.size()<2 and _preview!=null

func _filter_map(index: int) -> void:
	if _kind<0:
		_prior_zoom = _zoom
		_prior_pan = _pan
	_kind = -1 if index==_kind else index
	_preview = null
	_hover(null)
	_spots.clear()
	_height_hits.clear()
	_edge_site = null
	_index_sites()
	_marks.queue_redraw()
	_feedback.queue_redraw()
	if _kind<0:
		_zoom = _prior_zoom
		_pan = _prior_pan
	_frame()
	if _kind>=0: _browse(1)

func _browse(step: int) -> void:
	if _matches.is_empty(): return
	var index := _matches.find(_preview)
	if index<0: index = -1 if step>0 else 0
	_select_match(posmod(index+step,_matches.size()))

func _toggle_preview() -> void:
	landmarks.toggle_tracking(_preview)
	if landmarks.tracked: _ping(false)

func _sync_preview() -> void:
	_scrub.queue_redraw()
	_mark_preview.visible = _preview != null
	if not _preview: return
	var selected := _preview == landmarks.tracked
	var label := Landmarks.description(_preview)
	_mark_preview.tooltip_text = ("取消标记" if selected else "标记") + "　" + label
	_mark_preview.accessibility_name = _mark_preview.tooltip_text
	_mark_preview.add_theme_color_override("font_color",Mint if selected else Gold)
	var symbol := "✓" if selected else "＋"
	_mark_preview.text = symbol if _mark_preview.size.x < 112 else symbol + " " + label

func _draw_scrub() -> void:
	var n := _matches.size()
	if not n: return
	var index := _matches.find(_preview)
	var width := _scrub.size.x-20
	var dx := width / n
	_scrub.draw_string(FontFace,Vector2(0,23),"%d / %d" % [index+1,n],HORIZONTAL_ALIGNMENT_CENTER,_scrub.size.x,17,Gold)
	for i in n:
		var x := 10+i*dx
		_scrub.draw_rect(Rect2(x,34,maxf(1,dx-minf(dx*.2,3)),4),Gold if i==index else Style.Rim)
		if _matches[i]==landmarks.tracked:
			_scrub.draw_circle(Vector2(x+dx*.5,44),2.5,Mint)
		if i==index:
			_scrub.draw_circle(Vector2(x+dx*.5,36),5,Gold,true,-1,true)

func _seek(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if not event.pressed: return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_browse(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			_scrub.accept_event()
			return
		if event.button_index!=MOUSE_BUTTON_LEFT: return
	elif not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT): return
	var fraction := clampf((event.position.x-10)/(_scrub.size.x-20),0,1)
	var index := mini(_matches.size()-1,floori(fraction*_matches.size()))
	if _preview!=_matches[index]: _select_match(index)
	_scrub.accept_event()

func _select_match(index: int) -> void:
	_preview = _matches[index]
	_sync_preview()
	for button in _browse_buttons: button.disabled = _matches.size()==1
	if _zoom==0: _zoom_at(1,size*.5)
	var goal := _focus_offset(landmarks.sites[_preview])
	_stop_browse()
	if _pan.distance_to(goal)<24:
		_move_plan(goal)
	else:
		_browse_motion = create_tween()
		_browse_motion.tween_method(_apply_pan,_pan,goal,.21).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_ping(false,_preview)

func _stop_browse() -> void:
	if _browse_motion:
		_browse_motion.kill()
		_browse_motion = null

func _make_zoom_controls() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	row.offset_left = -224
	row.offset_right = -28
	row.offset_top = -58
	row.offset_bottom = -10
	row.add_theme_constant_override("separation", 8)
	for step in [-1,0,1]:
		var button := _map_button(row, ["缩小地图", "复位地图", "放大地图"][step+1])
		button.text = ["−","复位","+"][step+1]
		button.custom_minimum_size.x = 76 if step == 0 else 52
		if step == 0: button.add_theme_font_size_override("font_size", 19)
		button.pressed.connect(_zoom_button.bind(step))
		_zoom_buttons.append(button)

func _switch_vent() -> void:
	var vent: Landmarks.Vent = landmarks.tracked
	landmarks.toggle_tracking(vent.other)
	_focus_point(landmarks.sites[vent.other])

func _place_target() -> void:
	var width := clampf(size.x - 740, 200, 286)
	var x := roundf((size.x - width - 54) * .5)
	if _kind>=0:
		width = minf(width,maxf(158,size.x-850))
		x = size.x-320-width-54
		var end := x-10 if landmarks.tracked else size.x-320
		_mark_preview.size = Vector2(maxf(48,end-_mark_preview.position.x),48)
	_sync_preview()
	var y := size.y - BarHeight + 10
	_target.position = Vector2(x,y)
	_target.size = Vector2(width - (86 if _opposite.visible else 0),48)
	_opposite.position = Vector2(x+width-80,y)
	_opposite.size = Vector2(80,48)
	_clear.position = Vector2(x+width+6,y)
	_clear.size = Vector2(48,48)

func _refresh_tracking() -> void:
	_marks.queue_redraw()
	if compact: return
	_sync_marker_warp()
	if visible and player_point.is_finite(): _index_sites()
	var site := landmarks.tracked
	_feedback.queue_redraw()
	_target.visible = site != null
	_clear.visible = _target.visible
	_opposite.visible = landmarks.route_by_vent.has(site)
	_place_target()
	if site:
		_target_text = Landmarks.description(site)
		_target.accessibility_name = "定位" + _target_text
		_target.tooltip_text = _target_text
		_target.queue_redraw()

func _draw_locate() -> void:
	var center := Vector2(24, 24)
	_locate.draw_arc(center, 10, 0, TAU, 32, Gold, 2, true)
	_locate.draw_circle(center, 3.5, Gold)
	for axis in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		_locate.draw_line(center + axis * 8, center + axis * 14, Gold, 2, true)
	if _locate.size.x<100: return
	_locate.draw_string(FontFace, Vector2(44,31), "定位角色", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Paper)

func _draw_target() -> void:
	if not landmarks.tracked: return
	Landmarks.site_symbol(_target, Vector2(24,24), landmarks.tracked, 1.35)
	_target.draw_string(FontFace, Vector2(46,31), _target_text, HORIZONTAL_ALIGNMENT_LEFT, _target.size.x - 60, 18, Mint)
	var at := Vector2(_target.size.x - 16, 24)
	_target.draw_polyline(PackedVector2Array([at+Vector2(-4,-6), at+Vector2(2,0), at+Vector2(-4,6)]), Mint, 2, true)

# The short ping repaints only this overlay, never the rooms or the fog.
func _ping(player: bool, site: Node2D = null) -> void:
	_ping_site = site
	if _pulse: _pulse.kill()
	_pulse_player = player
	_pulse = create_tween()
	_pulse.tween_method(_advance_ping,0.0,1.0,.52)

func _advance_ping(t: float) -> void:
	_phase = t
	_feedback.queue_redraw()

func _hover(site: Node2D) -> void:
	if _hovered == site: return
	if landmarks.route_by_vent.has(site) or landmarks.route_by_vent.has(_hovered): _marks.queue_redraw()
	_hovered = site
	_feedback.queue_redraw()

func _draw_feedback() -> void:
	if _zoom_flash > 0:
		var at := Vector2(size.x-224+_zoom*50,size.y-BarHeight+5)
		_feedback.draw_rect(Rect2(at-Vector2(2,4),Vector2(50,9)),Color(Mint,.28*_zoom_flash))
		_feedback.draw_rect(Rect2(at-Vector2(0,1),Vector2(46,3)),Color(Paper,_zoom_flash))
	if _hovered and _spots.has(_hovered):
		_feedback.draw_arc(_spots[_hovered],19 if _edge_site == _hovered else 15,0,TAU,40,Color(Paper,.86),1.5,true)
	if _preview and _spots.has(_preview) and _preview!=_edge_site:
		var pos := _spots[_preview]
		for i in 4:
			var angle := i*PI*.5
			_feedback.draw_arc(pos,18,angle-.45,angle+.45,12,Gold,2.5,true)
	if _phase >= 1: return
	var at := _geometry.transform * player_point
	if not _pulse_player:
		var pin := _ping_site if _ping_site else landmarks.tracked
		if not _spots.has(pin): return
		at = _spots[pin]
		if landmarks.route_by_vent.has(pin) and _focused_route() == landmarks.route_by_vent[pin]:
			_trace_duct(pin)
	var ink := Gold if _pulse_player or (_ping_site and _ping_site != landmarks.tracked) else Mint
	var fade := 1.0-_phase
	var r := (27.0 if _pulse_player else 14.0)+28.0*(1.0-fade*fade)
	_feedback.draw_arc(at,r,0,TAU,64,Color(ink,fade*.72),2,true)
	for i in 4:
		var angle := i*PI*.5
		var radius := r+8*fade
		_feedback.draw_arc(at,radius,angle-.22,angle+.22,12,Color(ink,fade),3,true)

# Travel from the paired entrance toward the selected pin, including bends.
func _trace_duct(vent: Landmarks.Vent) -> void:
	var route := landmarks.routes[landmarks.route_by_vent[vent]]
	var length := 0.0
	for i in range(1,route.size()):
		length += route[i-1].distance_to(route[i])
	var remaining := length * (1.0-_phase if landmarks.sites[vent] == route[0] else _phase)
	for i in range(1,route.size()):
		var span := route[i-1].distance_to(route[i])
		if remaining > span:
			remaining -= span
			continue
		var point := _geometry.transform * route[i-1].move_toward(route[i],remaining)
		if point.y > BarHeight+9 and point.y < size.y-BarHeight-9:
			_feedback.draw_circle(point,8,Color(Mint,.32),true,-1,true)
			_feedback.draw_circle(point,3,Paper,true,-1,true)
		return

func _focus_offset(point: Vector2) -> Vector2:
	return (size*.5-_centered-point*_geometry.scale).clamp(-_travel,_travel)

func _focus_point(point: Vector2, player := false) -> void:
	if _zoom == 0: _zoom_at(1, size * 0.5)
	_move_plan(_focus_offset(point))
	_ping(player)

func _zoom_button(step: int) -> void:
	var anchor := _geometry.transform * (landmarks.sites[_preview] if _preview else player_point)
	if not Rect2(Vector2.ZERO,size).grow(-BarHeight).has_point(anchor):
		anchor = size * 0.5
	_zoom_at(_zoom + step if step else 0, anchor)

func _zoom_at(level: int, anchor: Vector2) -> void:
	level = clampi(level, 0, MaxZoom)
	if level == _zoom: return
	# Keep the plan point under the cursor fixed until an edge reaches the viewport.
	var offset := anchor - size * 0.5
	_pan = offset - (offset - _pan) * pow(ZoomStep, level - _zoom)
	_zoom = level
	_frame()
	if _zoom_tween: _zoom_tween.kill()
	_zoom_tween = create_tween()
	_zoom_tween.tween_method(func(value: float):
		_zoom_flash = value
		_feedback.queue_redraw(), 1.0, 0.0, .32)

func _to_plan(world: Rect2) -> Rect2:
	return Rect2((world.position - MapFloor.OFFSET) / MapFloor.PLAN_SCALE, world.size / MapFloor.PLAN_SCALE)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_SIZE_CHANGED]:
		_clear_gesture()

func _clear_gesture() -> void:
	_pressed = false
	_dragging = false
	_contacts.clear()
	_pinch_span = 0

func set_mod_enemies(value: bool) -> void:
	var enabled: bool = value and preload("res://factory/build_mode.gd").allows_panel()
	if _mod_enemies == enabled: return
	_mod_enemies = enabled
	if not compact and is_visible_in_tree(): _frame()
	_marks.queue_redraw()

func set_mini_zoom(enabled: bool, value := 1.0) -> void:
	if not compact: return
	_mini_wheel = enabled and preload("res://factory/build_mode.gd").allows_panel()
	mouse_force_pass_scroll_events = not _mini_wheel
	var next := clampf(value, 0.5, 3.0) if _mini_wheel and is_finite(value) else 1.0
	if is_equal_approx(_mini_zoom, next): return
	_mini_zoom = next
	_frame()

func _mini_scroll(event: InputEventMouseButton) -> void:
	# 缩放到上下限时也拦截滚轮，以免切换地面物品。
	accept_event()
	if not event.pressed or event.canceled or _pressed or get_tree().paused: return
	if not is_visible_in_tree() or not Rect2(Vector2.ZERO, size).has_point(event.position): return
	if get_viewport().gui_get_hovered_control() != self: return
	var panel := get_node_or_null("/root/ModPanel")
	if panel and panel.is_open(): return
	var stage := get_tree().current_scene
	if not is_instance_valid(stage) or not stage.is_processing_unhandled_input(): return
	var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
	var amount := event.factor if event.factor > 0.0 else 1.0
	var previous := _mini_zoom
	set_mini_zoom(true, previous + direction * 0.25 * amount)
	if _mini_zoom != previous: mini_zoom_changed.emit(_mini_zoom)

func follow(world: Vector2, angle: float, pose := 0, body: ActorMarker.Actor.Body = null) -> void:
	_body = body
	posture = pose
	if compact and FixtureMarks.Mode.allows_panel() and Time.get_ticks_msec() >= _fixture_refresh:
		_fixture_refresh = Time.get_ticks_msec() + FixtureMarks.REFRESH_MS
		_marks.queue_redraw()
	var show_units := security != null and security.active(Security.Command.TRACKING)
	if show_units or _tracking_units or _mod_enemies: _marks.queue_redraw()
	_tracking_units = show_units
	var point := (world - MapFloor.OFFSET) / MapFloor.PLAN_SCALE
	if compact and player_point == point:
		if heading != angle:
			heading = angle
			_marks.queue_redraw()
		return
	player_point = point
	heading = angle
	if not compact:
		_district = _floor_map.support_zone(world)
		_fixtures.pinned = ""
		if _district_edges.is_empty(): _index_districts()
		_clear_gesture()
		_hover(null)
		_spots.clear()
		_height_hits.clear()
		_edge_site = null
		_ping(true)
		_player_edge = Vector2.INF
		if landmarks.notes: landmarks.notes.flash_on_open()
		if _zoom_tween: _zoom_tween.kill()
		_zoom_flash = 0
		_zoom = 0
		_pan = Vector2.ZERO
		_kind = -1
		_preview = null
		_index_sites()
		if landmarks.tracked: _refresh_tracking()
	_frame()

func _frame() -> void:
	if player_point == Vector2.INF: return
	var scale_factor := 0.62 * _mini_zoom
	var center := player_point
	if not compact:
		var area := _extent if reveal_all or _tracking_units or _mod_enemies else _to_plan(memory.explored_bounds).intersection(_extent)
		if not area.has_area(): area = Rect2(player_point, Vector2.ONE)
		for route in landmarks.routes.values():
			for point in route: area = area.expand(point)
		for site in _matches: area = area.expand(landmarks.sites[site])
		area = area.expand(player_point).grow(16)
		_layout_filters()
		center = area.get_center()
		var available := size - Vector2(196, 2 * BarHeight + 56)
		scale_factor = minf(4.5, minf(available.x / area.size.x, available.y / area.size.y)) * pow(ZoomStep, _zoom)
		_travel = ((area.size * scale_factor - available) * 0.5).max(Vector2.ZERO)
		_zoom_buttons[0].disabled = _zoom == 0
		_zoom_buttons[1].disabled = _zoom == 0
		_zoom_buttons[2].disabled = _zoom == MaxZoom
		var y := size.y - BarHeight + 10
		_close.position = Vector2(size.x-66,10)
		_close.size = Vector2(48,48)
		_locate.position = Vector2(20, y)
		_locate.size = Vector2(48 if _kind>=0 and size.x<1150 else 132, 48)
		_place_target()
	if not is_equal_approx(_geometry.scale.x, scale_factor):
		_geometry.queue_redraw()
	_geometry.scale = Vector2.ONE * scale_factor
	_centered = size * 0.5 - center * scale_factor
	_move_plan(_pan)

func _move_plan(offset: Vector2) -> void:
	_stop_browse()
	_apply_pan(offset)

func _apply_pan(offset: Vector2) -> void:
	_pan = offset.clamp(-_travel, _travel)
	_geometry.position = _centered + _pan
	if not compact:
		_hover(null)
		mouse_default_cursor_shape = Control.CURSOR_DRAG if _dragging else (Control.CURSOR_MOVE if _zoom else Control.CURSOR_POINTING_HAND)
		_feedback.queue_redraw()
	_marks.queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not compact and event is InputEventMouseButton and event.pressed and landmarks.notes:
		if landmarks.notes.wheel.begin(event,true):
			accept_event()
			return
	if event is InputEventMouseMotion and not compact:
		if not _pressed:
			if _warp_bar and _warp_bar.visible:
				mouse_default_cursor_shape = Control.CURSOR_CROSS
				return
			var site := _site_at(event.position,13) if not device.using_touch else null
			_hover(site)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if site or not _zoom or _near_player_edge(event.position) else Control.CURSOR_MOVE
			return
		var delta: Vector2 = event.position - _origin
		if _dragging or delta.length_squared() > 64:
			_dragging = true
			# Discard overshoot against the map edge so reversing responds immediately.
			_move_plan(_pan + event.position - _last_drag)
			_last_drag = event.position
		accept_event()
		return
	if not event is InputEventMouseButton: return
	if compact and _mini_wheel and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_mini_scroll(event)
		return
	if not compact and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and not _pressed:
			_zoom_at(_zoom + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1), event.position)
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT: return
	accept_event()
	if event.pressed:
		_stop_browse()
		_pressed = true
		_dragging = false
		_origin = event.position
		_last_drag = _origin
		return
	var clicked: bool = _pressed and not _dragging and not event.canceled and Rect2(Vector2.ZERO, size).has_point(event.position)
	_pressed = false
	_dragging = false
	mouse_default_cursor_shape = Control.CURSOR_MOVE if _zoom else Control.CURSOR_POINTING_HAND
	if not clicked: return
	if compact:
		expand_requested.emit()
		return
	if _warp_bar and _warp_bar.visible:
		if event.position.y < BarHeight or event.position.y >= size.y - BarHeight: return
		var target: Vector2 = (_geometry.transform.affine_inverse() * event.position) * MapFloor.PLAN_SCALE + MapFloor.OFFSET
		_warp_x.text = "%.2f" % target.x
		_warp_y.text = "%.2f" % target.y
		_warp_edited()
		return
	var site := _site_at(event.position, 21.0 if device.using_touch else 13.0)
	if site and site == _edge_site and site == landmarks.tracked:
		_focus_point(landmarks.sites[site])
	elif site:
		landmarks.toggle_tracking(site)
		if landmarks.tracked: _ping(false)
	elif _near_player_edge(event.position):
		_focus_point(player_point,true)
	elif FixtureMarks.Mode.allows_panel() and event.position.y >= BarHeight and event.position.y < size.y - BarHeight:
		# 记录地图坐标，缩放、平移和小地图跟随后仍指向同一地点。
		var point: Vector2 = _geometry.transform.affine_inverse() * event.position
		landmarks.mark_position(point, self)
		_ping(false)
	else:
		dismissed.emit()

# The first touch still drives mouse emulation. A second contact cancels its tap.
func _pinch(event: InputEvent) -> void:
	var at: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventScreenTouch:
		if not event.pressed:
			_contacts.erase(event.index)
			if _contacts.size() < 2: _pinch_span = 0
			return
		if _contacts.size() >= 2 or at.y < BarHeight or at.y >= size.y-BarHeight: return
	elif not _contacts.has(event.index): return
	_contacts[event.index] = at
	if _contacts.size() != 2: return
	_pressed = false
	_dragging = false
	var pair := _contacts.values()
	var span := maxf(40, pair[0].distance_to(pair[1]))
	if _pinch_span == 0:
		_pinch_span = span
		return
	var ratio := span / _pinch_span
	if ratio > 1.25 or ratio < .8:
		_zoom_at(_zoom + (1 if ratio > 1 else -1), pair[0].lerp(pair[1],.5))
		_pinch_span = span

func _input(event: InputEvent) -> void:
	if compact or not visible: return
	if event is InputEventKey and landmarks.notes and landmarks.notes.wheel.begin(event,true):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_pinch(event)
		return
	var back: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if _warp_bar and _warp_bar.visible:
		if back or event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			_cancel_warp()
			return
		if event is InputEventKey and (_warp_x.has_focus() or _warp_y.has_focus()): return
	if back or event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and Keys.matches(event, &"map")):
		get_viewport().set_input_as_handled()
		_dismiss_map()
	elif event is InputEventJoypadButton and event.pressed and _kind>=0 and not _pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		_browse(1 if event.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not _pressed and not event.get_modifiers_mask():
		var command: StringName = Keys.MapCommands.get(event.keycode, &"")
		match event.keycode:
			KEY_UP: _move_plan(_pan + Vector2.DOWN*64)
			KEY_DOWN: _move_plan(_pan + Vector2.UP*64)
			KEY_LEFT: _move_plan(_pan + Vector2.RIGHT*64)
			KEY_RIGHT: _move_plan(_pan + Vector2.LEFT*64)
			KEY_ENTER, KEY_KP_ENTER:
				if not _preview or event.echo: return
				_toggle_preview()
			_ when command in [&"previous", &"next"]:
				if _kind<0: return
				_browse(1 if command == &"next" else -1)
			_ when command == &"tracked":
				if not landmarks.tracked: return
				_focus_point(landmarks.sites[landmarks.tracked])
			_ when command == &"clear":
				if _kind<0 or event.echo: return
				_filter_map(-1)
			_ when command == &"player": _focus_point(player_point,true)
			_ when command == &"zoom_in": _zoom_button(1)
			_ when command == &"zoom_out": _zoom_button(-1)
			_ when command == &"reset_zoom": _zoom_button(0)
			_: return
		get_viewport().set_input_as_handled()

func _draw() -> void:
	Night.wash(self, Rect2(Vector2.ZERO, size),Color("#1c2040f1") if compact else Color("#191e3d"),Ink,true)
	var step := 18 if compact else 40
	for x in range(0, int(size.x), step):
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color("#829bc311"))
	for y in range(0, int(size.y), step):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color("#829bc311"))

func _draw_legend() -> void:
	var title := "工厂平面图" if reveal_all else "探索地图"
	var y := size.y - BarHeight
	for edge in [0.0, y]:
		Night.wash(_marks,Rect2(0,edge,size.x,BarHeight),Color("#242847"),Night.Ink)
	for at in [BarHeight, y]:
		_marks.draw_line(Vector2(0,at),Vector2(size.x,at),Style.Rim)
	Night.orbit(_marks,Vector2(36,34),21,Night.Violet)
	Style.spark(_marks, Vector2(36,34), 13, Night.Gold)
	if size.x>=1180 and not (_warp_more and _warp_more.visible): _marks.draw_string(FontFace, Vector2(73,44), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Paper)
	if _kind<0:
		_marks.draw_colored_polygon(PackedVector2Array([Vector2(182,y+22),Vector2(193,y+42),Vector2(182,y+38),Vector2(171,y+42)]),Gold)
		_marks.draw_string(FontFace, Vector2(203,y+41), "朝向", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Style.Print)
		_marks.draw_rect(Rect2(258,y+31,24,6),Gold)
		_marks.draw_string(FontFace, Vector2(293,y+41), "门", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Style.Print)
		if not landmarks.tracked or size.x >= 1280:
			_marks.draw_dashed_line(Vector2(333,y+34),Vector2(367,y+34),DistrictLine,2.5,7)
			var label: String = "支援区界" if reveal_all and _zoom == 0 else DistrictNames[_district]
			_marks.draw_string(FontFace, Vector2(377,y+41), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Style.Print)
	if _kind<0 and not landmarks.tracked and not (_warp_bar and _warp_bar.visible) and size.x>=1060:
		var help := "长按标记 · 点图标追踪" if device.using_touch else "中键标记 · 长按选类型"
		_marks.draw_string(FontFace,Vector2(460,y+41),tr(help),HORIZONTAL_ALIGNMENT_CENTER,size.x-820,17,Style.Quiet)
	for i in MaxZoom+1:
		_marks.draw_rect(Rect2(size.x-224+i*50,y+4,46,3),Mint if i <= _zoom else Style.Rim)
	var hint := "拖动查看" if _zoom else ("双指缩放" if device.using_touch else "滚轮缩放")
	if _kind>=0 or (landmarks.tracked and size.x < 1140): return
	_marks.draw_string(FontFace, Vector2(size.x-410,y+41), hint, HORIZONTAL_ALIGNMENT_RIGHT, 166, 18, Style.Quiet)

# A district can change only at an aisle split or a room edge. Sample the
# exact cells once per layout and merge consecutive edges for continuous dashes.
func _index_districts() -> void:
	var cuts := _floor_map.support_split
	var bounds := Rect2(MapFloor.OFFSET + _extent.position * MapFloor.PLAN_SCALE, _extent.size * MapFloor.PLAN_SCALE)
	var xs := {bounds.position.x:true, bounds.end.x:true, cuts.x:true}
	var ys := {bounds.position.y:true, bounds.end.y:true, cuts.y:true, cuts.z:true}
	for patch in _floor_map.patches:
		if patch.name == "环廊": continue
		var room: Rect2 = patch.area
		xs[room.position.x] = true
		xs[room.end.x] = true
		ys[room.position.y] = true
		ys[room.end.y] = true
	var x := xs.keys()
	var y := ys.keys()
	x.sort()
	y.sort()
	var grid: Array[PackedInt32Array] = []
	for j in y.size()-1:
		var row := PackedInt32Array()
		for i in x.size()-1:
			var point := Vector2(x[i]+x[i+1],y[j]+y[j+1])*0.5
			row.append(_floor_map.support_zone(point))
		grid.append(row)
	for vertical in [false,true]:
		var across := x if vertical else y
		var along := y if vertical else x
		for i in range(1,across.size()-1):
			var start := -1
			for j in along.size():
				var border := j < along.size()-1 and (grid[j][i] != grid[j][i-1] if vertical else grid[i][j] != grid[i-1][j])
				if border and start < 0: start = j
				if not border and start >= 0:
					var a := Vector2(across[i], along[start]) if vertical else Vector2(along[start], across[i])
					var b := Vector2(across[i], along[j]) if vertical else Vector2(along[j], across[i])
					_district_edges.append(_to_plan(Rect2(a,b-a)))
					start = -1

func _paint_districts(scale_factor: float) -> void:
	for edge in _district_edges:
		var a := edge.position
		var b := edge.end
		if reveal_all and not _zoom and edge.size.y == 0:
			var inset := (size.x * 0.5 - 28.0) / scale_factor
			if is_equal_approx(a.x,_extent.position.x): a.x = _extent.get_center().x - inset
			if is_equal_approx(b.x,_extent.end.x): b.x = _extent.get_center().x + inset
		_geometry.draw_line(a,b,Color(Ink,.90),5.0/scale_factor,true)
		_geometry.draw_dashed_line(a,b,DistrictLine,2.3/scale_factor,8.0/scale_factor)

func _district_names(t: Transform2D) -> void:
	if not reveal_all or _zoom > 0: return
	var cuts := _floor_map.support_split
	for zone in 4:
		var west := zone < 2
		var y := ((cuts.y if west else cuts.z) - MapFloor.OFFSET.y) / MapFloor.PLAN_SCALE
		var p := Vector2(68 if west else size.x-68, (t * Vector2(0,y)).y)
		var side := -1 if zone%2 == 0 else 1
		p.y += 24*side
		while p.y > BarHeight+16 and p.y < size.y-BarHeight-16 and not _available(p,36):
			p.y += 12*side
		if p.y <= BarHeight+16 or p.y >= size.y-BarHeight-16: continue
		var tint := DistrictLine if zone == _district else Color("#dfacaf")
		_marks.draw_string(FontFace,(p+Vector2(-48,8)).round(),DistrictNames[zone],HORIZONTAL_ALIGNMENT_CENTER,96,21,tint)

# Zoom changes stroke widths. Panning only moves the cached plan.
func _paint_plan() -> void:
	var scale_factor := _geometry.scale.x
	var wall_width := 3.0 / _mini_zoom if compact else clampf(1.9 * scale_factor, 1.6, 4.0) / scale_factor
	var door_width := 5.0 / _mini_zoom if compact else clampf(4.0 * scale_factor, 4.0, 8.0) / scale_factor
	for f in layout.floors:
		var fill := Color("#354655") if f[4] == "环廊" else Color("#435b67")
		_geometry.draw_rect(Rect2(f[0], f[1], f[2], f[3]), fill)
	for wall in layout.walls:
		_geometry.draw_line(Vector2(wall[0], wall[1]), Vector2(wall[2], wall[3]), Color("#a2b9c5"), wall_width)
	for segment in _floor_map.get_meta(&"scene_walls", []):
		_geometry.draw_line((segment[0] - MapFloor.OFFSET) / MapFloor.PLAN_SCALE,
			(segment[1] - MapFloor.OFFSET) / MapFloor.PLAN_SCALE, Color("#a2b9c5"), wall_width)
	if not compact: _paint_districts(scale_factor)
	for door in layout.doors:
		var p := Vector2(door[0], door[1])
		var axis := Vector2.DOWN if door[2] else Vector2.RIGHT
		_geometry.draw_line(p - axis * 10, p + axis * 10, Gold, door_width)

func _known(point: Vector2) -> bool:
	return reveal_all or memory.knows(MapFloor.world(point.x, point.y))

func _room_label(label: String, point: Vector2, room_size: Vector2, player: Vector2) -> void:
	var center := _geometry.transform * point
	var at := center
	var points := clampi(floori((room_size.x - 6) / label.length()), 16, LabelSize)
	var translated := tr(label)
	var width := FontFace.get_string_size(translated, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var half := Vector2(width * .5 + 5, 14)
	# Small edge rooms need an outside label to keep the door and walls legible.
	if room_size.x < half.x * 2 or room_size.y < half.y * 2:
		var relative := (point - _extent.get_center()) / _extent.size
		if layout.get("branches",{}).has(label):
			var path: Array = layout.branches[label]
			var outward := signf(point.y-path.back().y)
			var first: Vector2 = path[1]-path[0]
			if first.y*outward>0:
				at.x -= signf(path[2].x-path[1].x)*(room_size.x*.5+half.x+6)
			else:
				at.y += outward*(room_size.y*.5+half.y+6)
		elif layout.has("exit_direction") and label=="基地大门":
			at += layout.exit_direction*(room_size*.5+half+Vector2.ONE*6)
		elif absf(relative.y) > .35:
			at.y += signf(relative.y) * (room_size.y * .5 + half.y + 6)
		elif absf(relative.x) > .42:
			at.x += signf(relative.x) * (room_size.x * .5 + half.x + 6)
	if absf(at.x-player.x) < half.x + 40 and absf(at.y-player.y) < half.y + 40:
		at.x = center.x
		var direction := 1 if at.y > player.y else -1
		if player.y < BarHeight + 74: direction = 1
		elif player.y > size.y - BarHeight - 74: direction = -1
		at.y = player.y + direction * (half.y + 40)
	if at.x < half.x or at.x > size.x - half.x or at.y < BarHeight+half.y or at.y > size.y-BarHeight-half.y:
		return
	_occupied.append(Rect2(at - half, half * 2))
	var baseline := (at + Vector2(-width * .5, points * .36)).round()
	_marks.draw_string_outline(FontFace, baseline, translated, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 5, Ink)
	_marks.draw_string(FontFace, baseline, translated, HORIZONTAL_ALIGNMENT_LEFT, -1, points, Paper)

func _site_at(at: Vector2, radius: float) -> Node2D:
	if not compact and (at.y < BarHeight or at.y >= size.y - BarHeight): return null
	for site in _height_hits:
		if is_instance_valid(site) and _height_hits[site].has_point(at): return site
	var best: Node2D
	var distance := radius * radius
	for site in _spots:
		var d := _spots[site].distance_squared_to(at)
		if d <= distance and is_instance_valid(site):
			distance = d
			best = site
	# The chevron extends beyond the ordinary icon. Neighbouring pins keep priority.
	if not best and not compact and _edge_site and at.distance_squared_to(_spots[_edge_site]) <= EdgeRadius * EdgeRadius:
		return _edge_site
	return best

func _get_tooltip(at: Vector2) -> String:
	if _warp_bar and _warp_bar.visible: return ""
	var site := _site_at(at, 10)
	if site: return Landmarks.description(site)
	if compact:
		var fixture := _fixtures.hit(at)
		if fixture: return _fixtures.tips[fixture]
	return "定位角色" if _near_player_edge(at) else ""

func _near_player_edge(at: Vector2) -> bool:
	return _player_edge.distance_squared_to(at) <= EdgeRadius * EdgeRadius

func _available(at: Vector2, radius: float) -> bool:
	var box := Rect2(at, Vector2.ZERO).grow(radius)
	for other in _occupied:
		if box.intersects(other): return false
	return true

func _place_symbol(origin: Vector2, bounds: Rect2, radius: float) -> Vector2:
	var point := origin.clamp(bounds.position, bounds.end)
	if _available(point, radius): return point
	# Prefer a nearby floor tile to moving the icon into the void across a wall.
	var fallback := Vector2.INF
	for step in [radius, radius * 2, radius * 3, radius * 4]:
		for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT,
				Vector2(-1,-1), Vector2(1,-1), Vector2(-1,1), Vector2(1,1)]:
			var candidate: Vector2 = point + direction * step
			if not bounds.has_point(candidate) or not _available(candidate, radius): continue
			if fallback == Vector2.INF: fallback = candidate
			var local := _geometry.to_local(_marks.to_global(candidate))
			for floor_rect in _floors:
				if floor_rect.has_point(local): return candidate
		if fallback != Vector2.INF and step >= radius * 3: break
	return fallback

# Intersect the bearing with the inset map edge. The small expand control owns its corner.
func _bearing_point(area: Rect2, direction: Vector2) -> Vector2:
	var inset := 18.0 if compact else EdgeRadius+8
	var half := area.size * 0.5 - Vector2.ONE * inset
	var ray := direction / half
	var offset := direction / maxf(absf(ray.x), absf(ray.y))
	if compact and offset.x > half.x - 26 and offset.y > half.y - 24:
		offset *= maxf((half.x - 26) / offset.x, (half.y - 24) / offset.y)
	return area.get_center() + offset

func _draw_tracking(at: Vector2, bearing: Vector2) -> void:
	var radius := 9.0 if compact else (15.0 if not bearing.is_zero_approx() else 11.0)
	_marks.draw_arc(at, radius, 0, TAU, 40, Ink, 4, true)
	_marks.draw_arc(at, radius, 0, TAU, 40, Mint, 2, true)
	if bearing.is_zero_approx():
		if not compact and landmarks.route_by_vent.has(landmarks.tracked):
			for i in 4:
				var angle := PI*.5*i + PI*.25
				_marks.draw_arc(at,17,angle-.32,angle+.32,9,Paper,2.5,true)
		return
	var center := at + bearing * (radius + 2)
	var side := bearing.orthogonal() * (5 if compact else 7)
	var chevron := PackedVector2Array([center + side, center + bearing * (4 if compact else 6), center - side])
	_marks.draw_polyline(chevron, Ink, 5, true)
	_marks.draw_polyline(chevron, Mint, 2.5, true)

func _paint_landmarks(t: Transform2D, player: Vector2) -> void:
	_spots.clear()
	_height_hits.clear()
	_edge_site = null
	var area := Rect2(Vector2.ZERO, size)
	if compact:
		_occupied.append(Rect2(size - Vector2(28,26), Vector2(28,26)))
	else:
		area = area.grow_individual(0,-BarHeight,0,-BarHeight)
	var radius := 8.0 if compact else 10.0
	var bounds := area.grow(-radius - 2)
	_occupied.append(Rect2(player, Vector2.ZERO).grow(11 if compact else 26))
	if not compact:
		_occupied.append(Rect2(player + Vector2.UP.rotated(heading)*29, Vector2.ZERO).grow(10))
	var length := 10 * _geometry.scale.x
	for door in layout.doors:
		var at := t * Vector2(door[0],door[1])
		if not area.has_point(at): continue
		var half := Vector2(3,length) if door[2] else Vector2(length,3)
		_occupied.append(Rect2(at-half,half*2))
	# In view, keep the same placement order so selecting a crowded icon never moves it.
	var tracked := landmarks.tracked
	var bearing := Vector2.ZERO
	if tracked:
		var origin := t * landmarks.sites[tracked]
		if tracked is Landmarks.Waypoint and area.has_point(origin):
			_spots[tracked] = origin
			_occupied.append(Rect2(origin, Vector2.ZERO).grow(radius + 2))
		if not area.has_point(origin):
			bearing = area.get_center().direction_to(origin)
			var edge := _bearing_point(area, bearing)
			_spots[tracked] = edge
			_edge_site = tracked
			_occupied.append(Rect2(edge, Vector2.ZERO).grow(radius + 5 if compact else EdgeRadius))
			if not compact:
				_marks.draw_circle(edge,18,Ink,true,-1,true)
				_marks.draw_circle(edge,18,Color(Mint,.22),true,-1,true)
	_player_edge = Vector2.INF
	if not compact and not area.grow(-22).has_point(player):
		var direction := area.get_center().direction_to(player)
		_player_edge = _bearing_point(area, direction)
		if _edge_site and _player_edge.distance_to(_spots[_edge_site]) < 54:
			_player_edge = _spots[_edge_site] - direction * 56
		_occupied.append(Rect2(_player_edge,Vector2.ZERO).grow(EdgeRadius))
		_marks.draw_circle(_player_edge,18,Ink,true,-1,true)
		_marks.draw_arc(_player_edge,16,0,TAU,40,Gold,2,true)
		var side := direction.orthogonal()*7
		_marks.draw_colored_polygon(PackedVector2Array([_player_edge+direction*10,_player_edge-direction*6+side,_player_edge-direction*3,_player_edge-direction*6-side]),Gold)
	for site in landmarks.sites:
		var origin := t * landmarks.sites[site]
		if not area.has_point(origin): continue
		var kind := Landmarks.kind(site)
		if kind == Landmarks.Kind.NONE or (_kind>=0 and kind!=_kind and site!=tracked): continue
		var fixed_door := compact and site is Notes.Pin and site.door != null
		var at := origin.clamp(bounds.position, bounds.end) if fixed_door else _place_symbol(origin, bounds, radius)
		if at == Vector2.INF:
			if site != tracked and site != _preview and not site is Notes.Pin: continue
			at = origin.clamp(bounds.position, bounds.end)
		_spots[site] = at
		_occupied.append(Rect2(at, Vector2.ZERO).grow(radius))
		if at.distance_to(origin) > radius + 3:
			_marks.draw_line(origin,at,Style.Quiet,1.2,true)
			_marks.draw_circle(origin,1.7,Paper)
	for site in _spots:
		if site is Landmarks.Waypoint: continue
		if landmarks.route_by_vent.has(site):
			var highlight := landmarks.route_by_vent[site] == _focused_route()
			_marks.draw_arc(_spots[site],9 if compact else 12,0,TAU,32,Mint if highlight else Landmarks.Lilac,3 if highlight else 2,true)
		Landmarks.site_symbol(_marks, _spots[site], site, .88 if compact else 1.1)
	if tracked and _spots.has(tracked) and (not tracked is Landmarks.Waypoint or tracked == _edge_site):
		_draw_tracking(_spots[tracked], bearing)
	if not compact and _world_tools:
		_paint_heights(area)

func _paint_heights(area: Rect2) -> void:
	var bounds := area.grow(-12)
	for site in _spots:
		if site == _edge_site or not is_instance_valid(site): continue
		var height: int
		if site is Landmarks.Hook:
			height = site.mount_height
		elif site is Landmarks.Crevice:
			height = site.height
		else:
			continue
		var text: String = MapItem.HEIGHT_NAMES.get(height,"")
		if text.is_empty(): continue
		var origin: Vector2 = _spots[site]
		var pos := _place_symbol(origin + Vector2(24,0),bounds,11.0)
		if not pos.is_finite():
			pos = (origin + Vector2(0, -23 if origin.y > area.position.y+34 else 23)).clamp(bounds.position,bounds.end)
		if origin.distance_to(pos) > 28.0:
			_marks.draw_line(origin.lerp(pos,12.0 / origin.distance_to(pos)),pos,Mint,1.0,true)
		var rect := Rect2(pos-Vector2(10,10),Vector2(20,20))
		_height_hits[site] = rect
		_occupied.append(rect)
		_marks.draw_rect(rect,Ink)
		_marks.draw_string(FontFace,rect.position+Vector2(0,16),text,HORIZONTAL_ALIGNMENT_CENTER,20,16,Mint)

func _paint_waypoint() -> void:
	var site := landmarks.tracked
	if not site is Landmarks.Waypoint or not _spots.has(site): return
	# 放在人物和敌人上层，允许标记当前站立的位置。
	Landmarks.site_symbol(_marks, _spots[site], site, 0.88 if compact else 1.1)
	if site != _edge_site: _draw_tracking(_spots[site], Vector2.ZERO)

func _unit_point(unit, t: Transform2D, radius: float) -> Vector2:
	if not is_instance_valid(unit) or unit.is_queued_for_deletion() or not unit.is_inside_tree(): return Vector2.INF
	if unit.defeated_hidden() or (unit.health <= 0 and not _mod_enemies): return Vector2.INF
	var at: Vector2 = t * ((unit.global_position - MapFloor.OFFSET) / MapFloor.PLAN_SCALE)
	if not Rect2(Vector2.ZERO,size).grow(-radius).has_point(at): return Vector2.INF
	if not compact and (at.y < BarHeight or at.y > size.y - BarHeight): return Vector2.INF
	return at

func _unit_color(unit: Security.Patrol) -> Color:
	if _mod_enemies and unit.health <= 0: return OfflineEnemy
	if _mod_enemies and unit.iron: return Color("#ff739f")
	if unit.kind == Security.Patrol.Kind.DRONE: return Color("#ff887c")
	if unit.kind == Security.Patrol.Kind.TURRET: return Color("#ffc65a")
	return Color("#df9eff")

func _paint_units(t: Transform2D) -> void:
	if not security or not is_instance_valid(security.encounter): return
	var radius := 3.5 if compact else 6.0
	for unit in security.encounter.enemies:
		var at := _unit_point(unit,t,radius)
		if not at.is_finite(): continue
		var tint := _unit_color(unit)
		_marks.draw_circle(at,radius+2,Ink)
		if _mod_enemies and unit.iron:
			var r := radius + 1.0
			_marks.draw_colored_polygon(PackedVector2Array([at+Vector2.UP*r,at+Vector2.RIGHT*r,at+Vector2.DOWN*r,at+Vector2.LEFT*r]),tint)
		elif unit.kind == Security.Patrol.Kind.DRONE:
			_marks.draw_circle(at,radius,tint)
		elif unit.kind == Security.Patrol.Kind.TURRET:
			_marks.draw_colored_polygon(PackedVector2Array([at+Vector2.UP*radius,at+Vector2.ONE*radius,at+Vector2(-radius,radius)]),tint)
		else:
			_marks.draw_rect(Rect2(at-Vector2.ONE*radius,Vector2.ONE*radius*2),tint)
		if _mod_enemies and unit.elite: _marks.draw_arc(at,radius+2,0,TAU,24,tint,1.0,true)
	# 只有真实的安保终端查询才显示剩余时间。
	if not _tracking_units: return
	if compact:
		_marks.draw_rect(Rect2(4,4,52,20),Ink)
		_marks.draw_string(FontFace,Vector2(9,20),tr("%d 秒") % ceili(security.remaining),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Mint)
	else:
		_marks.draw_rect(Rect2(12,BarHeight+6,380,34),Ink)
		_marks.draw_circle(Vector2(30,BarHeight+23),5,Color("#ff887c"))
		_marks.draw_rect(Rect2(119,BarHeight+18,10,10),Color("#df9eff"))
		_marks.draw_string(FontFace,Vector2(43,BarHeight+29),"无人机",HORIZONTAL_ALIGNMENT_LEFT,-1,17,Paper)
		_marks.draw_string(FontFace,Vector2(137,BarHeight+29),"拘束盒",HORIZONTAL_ALIGNMENT_LEFT,-1,17,Paper)
		var top := Vector2(221,BarHeight+17)
		_marks.draw_colored_polygon(PackedVector2Array([top,top+Vector2(6,11),top+Vector2(-6,11)]),Color("#ffc65a"))
		_marks.draw_string(FontFace,Vector2(235,BarHeight+29),"炮台",HORIZONTAL_ALIGNMENT_LEFT,-1,17,Paper)
		_marks.draw_string(FontFace,Vector2(306,BarHeight+29),tr("%d 秒") % ceili(security.remaining),HORIZONTAL_ALIGNMENT_LEFT,-1,17,Mint)

func _focused_route() -> int:
	return landmarks.route_by_vent.get(_hovered, landmarks.route_by_vent.get(_preview, landmarks.route_by_vent.get(landmarks.tracked,-1)))

func _draw_routes(t: Transform2D) -> void:
	var focus := _focused_route()
	for pair in landmarks.routes:
		if pair != focus:
			_route_line(t * landmarks.routes[pair], Landmarks.Lilac if focus < 0 else Color(Landmarks.Lilac,.4),false)
	if focus >= 0:
		_route_line(t * landmarks.routes[focus],Mint,true)

func _route_line(line: PackedVector2Array, tint: Color, active: bool) -> void:
	var weight := (1.5 if compact else 2.5) + (1 if active else 0)
	if active: _marks.draw_polyline(line,Color(Mint,.22),weight+7,true)
	_marks.draw_polyline(line,Color(Ink,.74),weight+2,true)
	for i in range(1,line.size()):
		_marks.draw_dashed_line(line[i-1],line[i],tint,weight,4 if compact else 8)
	for point in [line[0],line[-1]]:
		_marks.draw_circle(point,2.5,tint)

func _paint_segments(t: Transform2D) -> void:
	if not landmarks.notes: return
	for pin in landmarks.notes.pins:
		if pin.span.size()!=2 or (_kind>=0 and pin!=landmarks.tracked): continue
		var a: Vector2 = t*Notes.plan(pin.span[0])
		var b: Vector2 = t*Notes.plan(pin.span[1])
		if a.is_equal_approx(b): continue
		var tint: Color = Notes.COLORS[pin.category]
		_marks.draw_line(a,b,Ink,4,true)
		if pin.category==Notes.Type.WIRE:
			_marks.draw_dashed_line(a,b,tint,2,4)
		else:
			_marks.draw_line(a,b,tint,2,true)

func _entrance_labels(labeled: Dictionary, player: Vector2) -> void:
	if not landmarks.notes: return
	for pin: Notes.Pin in landmarks.notes.entrances.values():
		if not _spots.has(pin) or pin==_edge_site: continue
		var at := _spots[pin]
		if pin==landmarks.notes.highlighted:
			var remaining := landmarks.notes.flash_until-Time.get_ticks_msec()
			if remaining>0: _marks.draw_arc(at,14+4*sin(remaining*.01),0,TAU,32,Gold,2,true)
		if not compact and not labeled.has(pin.room):
			if _entry_label(pin,at,player): labeled[pin.room] = true

func _entry_label(pin: Notes.Pin, at: Vector2, player: Vector2) -> bool:
	var text := tr(pin.label())
	var points := 17
	var half := Vector2(FontFace.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x*.5+6,13)
	var margin: int = BarHeight+2
	var bounds := Rect2(2,margin,size.x-4,size.y-margin*2)
	for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP*2,Vector2.DOWN*2]:
		var center: Vector2 = at+dir*(half+Vector2.ONE*13)
		center = center.clamp(bounds.position+half,bounds.end-half)
		var box := Rect2(center-half,half*2)
		if box.grow(26).has_point(player): continue
		if _occupied.any(func(other: Rect2): return box.intersects(other)): continue
		_occupied.append(box)
		_marks.draw_rect(box,Color(Ink,.88))
		_marks.draw_string(FontFace,box.position+Vector2(0,19),text,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,points,Mint)
		return true
	return false

func _vent_position(origin: Vector2, bounds: Rect2, radius: float) -> Vector2:
	var center := origin.clamp(bounds.position, bounds.end)
	if _available(center, radius): return center
	# 紧邻房名、门或其他标记时，先在原点附近找空位，再向外扩展。
	var step := radius * 0.75
	var rings := ceili(bounds.size.length() / step)
	for ring in range(1, rings + 1):
		var count := maxi(8, ring * 6)
		for i in count:
			var candidate := (center + Vector2.UP.rotated(TAU * i / count) * ring * step).round()
			if bounds.has_point(candidate) and _available(candidate, radius): return candidate
	return center

func _reserve_markers(t: Transform2D) -> void:
	for site in _spots:
		_occupied.append(Rect2(_spots[site], Vector2.ZERO).grow(11 if compact else 16))
	if _tracking_units:
		_occupied.append(Rect2(4,4,52,20) if compact else Rect2(12,BarHeight+6,380,34))
	if (_tracking_units or _mod_enemies) and security and is_instance_valid(security.encounter):
		var unit_radius := 3.5 if compact else 6.0
		for unit in security.encounter.enemies:
			var at := _unit_point(unit,t,unit_radius)
			if at.is_finite(): _occupied.append(Rect2(at, Vector2.ZERO).grow(unit_radius + 3))

func _paint_vents(t: Transform2D) -> void:
	var entries := VentMarks.entries(get_tree().current_scene)
	if entries.is_empty(): return
	var area := Rect2(Vector2.ZERO, size)
	if not compact: area = area.grow_individual(0, -BarHeight, 0, -BarHeight)
	var radius := 8.0 if compact else 12.0
	var bounds := area.grow(-radius - 3.0)
	if not bounds.has_area(): return
	for entry in entries:
		var origin: Vector2 = t * ((entry.position - MapFloor.OFFSET) / MapFloor.PLAN_SCALE)
		if not area.has_point(origin): continue
		var at := _vent_position(origin, bounds, radius + 2.0)
		_vent_spots[entry.vent] = at
		_vent_info[entry.vent] = entry
		_occupied.append(Rect2(at, Vector2.ZERO).grow(radius + 2.0))
		if at.distance_to(origin) > radius:
			_marks.draw_line(origin, at, Color(VentMarks.TINT, 0.72), 1.2, true)
			_marks.draw_circle(origin, 1.7, VentMarks.TINT)
	var points := 11 if compact else 15
	var offset := (FontFace.get_ascent(points) - FontFace.get_descent(points)) * 0.5
	for vent in _vent_spots:
		var at := _vent_spots[vent]
		_marks.draw_circle(at, radius, VentMarks.TINT, true, -1, true)
		_marks.draw_circle(at, radius - 1.5, VentMarks.INK, true, -1, true)
		var baseline := (at + Vector2(-radius, offset)).round()
		_marks.draw_string(FontFace, baseline, str(_vent_info[vent].id), HORIZONTAL_ALIGNMENT_CENTER, radius * 2, points, VentMarks.TINT)

func _paint_marks() -> void:
	_vent_spots.clear()
	_vent_info.clear()
	_fixtures.clear()
	if player_point == Vector2.INF: return
	var t := _geometry.transform
	var p := t * player_point
	var shortcut_rect := Rect2()
	_occupied.clear()
	_draw_routes(t)
	_paint_segments(t)
	var labeled := {}
	if not compact:
		for f in layout.floors:
			var room: String = f[4]
			if room == "环廊" or labeled.has(room): continue
			var center := Vector2(f[0] + f[2] * 0.5, f[1] + f[3] * 0.5)
			if not _known(center): continue
			labeled[room] = true
			var label: String = {"东侧出口":"东侧大门","出口":"基地大门"}.get(room,room)
			_room_label(label, center, Vector2(f[2],f[3]) * _geometry.scale, p)
		_district_names(t)
	else:
		var hover := get_viewport().gui_get_hovered_control() == self
		_marks.draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), Mint if hover else Color("#687893"), false, 2)
		for corner in [Vector2(1,1), Vector2(-1,1), Vector2(1,-1), Vector2(-1,-1)]:
			var origin: Vector2 = size * 0.5 - (size * 0.5 - Vector2.ONE) * corner
			_marks.draw_polyline(PackedVector2Array([origin + Vector2(10 * corner.x,0), origin, origin + Vector2(0,10 * corner.y)]), Mint, 2)
		var shortcut := "＋" if device.using_touch else Keys.label(&"map")
		var span := clampf(FontFace.get_string_size(shortcut,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x + 2, 13, maxf(13,size.x - 26))
		shortcut_rect = Rect2(size.x - span - 13, size.y - 24, span + 8, 19)
		_marks.draw_rect(shortcut_rect, Ink)
		_marks.draw_string(FontFace, size - Vector2(span + 9, 9), shortcut, HORIZONTAL_ALIGNMENT_RIGHT, span, Keys.fit_key(FontFace,shortcut,span,16), Paper)
	_paint_landmarks(t,p)
	_entrance_labels(labeled,p)
	if compact:
		var stage := get_tree().current_scene
		var vents := VentMarks.enabled(stage)
		var fixtures: Array = FixtureMarks.entries(stage)
		if vents or not fixtures.is_empty():
			_occupied.append(shortcut_rect)
			_reserve_markers(t)
		if vents: _paint_vents(t)
		_fixtures.paint(self, fixtures)
	if _tracking_units or _mod_enemies: _paint_units(t)
	var arrow := PackedVector2Array([Vector2(0,-9), Vector2(6,6), Vector2(0,3), Vector2(-6,6)])
	if compact:
		_marks.draw_circle(p, 10, Color("#121826de"))
		_marks.draw_colored_polygon(Transform2D(heading, p) * arrow, Gold)
		_paint_waypoint()
		return
	if _player_edge == Vector2.INF:
		_marks.draw_circle(p, 24, Ink, true, -1, true)
		_marks.draw_arc(p, 23, 0, TAU, 64, Gold, 2, true)
		var tip := p + Vector2.UP.rotated(heading) * 29
		_marks.draw_colored_polygon(Transform2D(heading, tip).scaled_local(Vector2.ONE * 1.35) * arrow, Ink)
		_marks.draw_colored_polygon(Transform2D(heading, tip) * arrow, Gold)
		ActorMarker.draw_actor(_marks, posture, heading, p.round(), 1.0, 0, _body)
		_marks.draw_set_transform_matrix(Transform2D.IDENTITY)
	_paint_waypoint()
	_draw_legend()
	if _warp_bar and _warp_bar.visible and _warp_point.is_finite():
		var selected: Vector2 = t * ((_warp_point - MapFloor.OFFSET) / MapFloor.PLAN_SCALE)
		if Rect2(0,BarHeight,size.x,size.y - 2 * BarHeight).has_point(selected):
			_marks.draw_circle(selected,10,Ink,false,5.0,true)
			_marks.draw_circle(selected,10,Gold,false,2.0,true)
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				_marks.draw_line(selected-axis*15,selected+axis*15,Gold,2.0,true)
