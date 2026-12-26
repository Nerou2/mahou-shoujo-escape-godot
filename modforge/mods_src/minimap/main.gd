extends Node
# 小地图：读取原版 Floor.patches 画房间地形，读取 online.states 画队友。
# 点击地图 / 输入坐标 / 最近队友 -> 传送到对应位置。

var api
var layer: CanvasLayer
var panel: PanelContainer
var map: Control
var map_font: Font
var status_lbl: Label
var tab_status: Label
var enable_box: CheckBox
var enemy_box: CheckBox
var x_edit: LineEdit
var y_edit: LineEdit

var enabled := true
var show_enemies := true
var panel_pos := Vector2(16, 210)
var dragging := false
var drag_off := Vector2.ZERO
var last_player
var tick := 0.0
var floorplan
var map_bounds := Rect2()
var patches_cache: Array = []

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		enabled = bool(saved.get("enabled", true))
		show_enemies = bool(saved.get("enemies", true))
		var p = saved.get("pos")
		if p is Array and p.size() == 2:
			panel_pos = Vector2(float(p[0]), float(p[1]))
	map_font = load("res://factory/art/fonts/body.otf")
	if map_font == null:
		map_font = ThemeDB.fallback_font
	_build_overlay()
	api.add_tab("小地图", func(p): _build_tab(p))
	set_process(true)
	api.log("minimap loaded")

func _build_overlay() -> void:
	layer = CanvasLayer.new()
	layer.name = "MinimapLayer"
	layer.layer = 110
	add_child(layer)

	panel = PanelContainer.new()
	panel.name = "MinimapPanel"
	panel.position = panel_pos
	panel.custom_minimum_size = Vector2(304, 252)
	panel.size = Vector2(304, 252)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.025, 0.04, 0.07, 0.88)
	sb.border_color = Color("3e5f8a")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	panel.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	vb.add_child(head)
	var title := _label("小地图", 16, Color("ffd36b"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(title)
	var hint := _label("拖动标题", 12, Color("8ea3c2"))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(hint)
	head.gui_input.connect(_on_head_input)

	map = Control.new()
	map.custom_minimum_size = Vector2(292, 196)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.clip_contents = true
	map.draw.connect(_draw_map.bind(map))
	map.gui_input.connect(_on_map_input)
	vb.add_child(map)

	status_lbl = _label("等待进入地图……", 12, Color("8fd6a8"))
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(status_lbl)
	panel.visible = enabled

func _build_tab(p: VBoxContainer) -> void:
	var title := _label("小地图", 24, Color("ffd36b"))
	p.add_child(title)
	var desc := _label("读取原版房间 Floor.patches 画地形；队友来自 online.states。点击地图、输入坐标或点「最近队友」传送自己。拖动地图标题可移动位置。", 15, Color("b9c9e2"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)

	enable_box = CheckBox.new()
	enable_box.text = "显示小地图"
	enable_box.set_pressed_no_signal(enabled)
	enable_box.toggled.connect(_on_enable)
	p.add_child(enable_box)

	enemy_box = CheckBox.new()
	enemy_box.text = "显示巡逻/敌人（橙色点）"
	enemy_box.set_pressed_no_signal(show_enemies)
	enemy_box.toggled.connect(_on_enemies)
	p.add_child(enemy_box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	p.add_child(row)
	x_edit = LineEdit.new()
	x_edit.placeholder_text = "X 坐标"
	x_edit.custom_minimum_size = Vector2(130, 44)
	row.add_child(x_edit)
	y_edit = LineEdit.new()
	y_edit.placeholder_text = "Y 坐标"
	y_edit.custom_minimum_size = Vector2(130, 44)
	row.add_child(y_edit)
	var go := Button.new()
	go.text = "传送到坐标"
	go.custom_minimum_size = Vector2(150, 44)
	go.pressed.connect(_tab_teleport)
	row.add_child(go)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	p.add_child(row2)
	var here := Button.new()
	here.text = "填入当前位置"
	here.custom_minimum_size = Vector2(150, 44)
	here.pressed.connect(_fill_here)
	row2.add_child(here)
	var mate := Button.new()
	mate.text = "传送到最近队友"
	mate.custom_minimum_size = Vector2(180, 44)
	mate.pressed.connect(_teleport_nearest_mate)
	row2.add_child(mate)
	var save := Button.new()
	save.text = "保存设置"
	save.custom_minimum_size = Vector2(120, 44)
	save.pressed.connect(_save)
	row2.add_child(save)
	var reset := Button.new()
	reset.text = "重置位置"
	reset.custom_minimum_size = Vector2(110, 44)
	reset.pressed.connect(_reset_pos)
	row2.add_child(reset)

	tab_status = _label("点击地图上的房间即可传送；红点是你，绿点是队友。", 14, Color("8fd6a8"))
	tab_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(tab_status)

func _label(t: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if map_font != null:
		l.add_theme_font_override("font", map_font)
	return l

func _save() -> void:
	api.save_json("settings", {"enabled": enabled, "enemies": show_enemies, "pos": [panel.position.x, panel.position.y]})

func _on_enable(v: bool) -> void:
	enabled = v
	panel.visible = v
	_save()

func _on_enemies(v: bool) -> void:
	show_enemies = v
	_save()

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		if status_lbl != null:
			status_lbl.text = "等待进入地图……"
		return
	if p != last_player:
		last_player = p
		_fill_here()
	tick += dt
	if tick < 0.25:
		return
	tick = 0.0
	_refresh_map()
	if panel.visible:
		map.queue_redraw()
	var zone := _zone_name(p.global_position if p is Node2D else Vector2.ZERO)
	if status_lbl != null:
		status_lbl.text = "点击地图传送 · " + zone
	if tab_status != null:
		tab_status.text = "当前区域：" + zone

func _reset_pos() -> void:
	panel.position = Vector2(16, 210)
	_save()
	_notify("小地图位置已重置")

func _refresh_map() -> void:
	var st = api.find_one("pixel_top/stage.gd")
	if st == null:
		return
	floorplan = st.get_node_or_null("Floor")
	patches_cache = []
	map_bounds = Rect2()
	if floorplan == null:
		return
	var arr = floorplan.get("patches")
	if not (arr is Array):
		return
	for item in arr:
		var area := _patch_area(item)
		if area.size.x <= 0.0 or area.size.y <= 0.0:
			continue
		patches_cache.append(item)
		if map_bounds.size == Vector2.ZERO:
			map_bounds = area
		else:
			map_bounds = map_bounds.merge(area)
	if map_bounds.size == Vector2.ZERO and last_player is Node2D:
		map_bounds = Rect2(last_player.global_position - Vector2(600, 400), Vector2(1200, 800))

func _patch_area(item) -> Rect2:
	var a = item.get("area") if item != null else null
	return a if a is Rect2 else Rect2()

func _patch_name(item) -> String:
	var n = item.get("name") if item != null else ""
	return str(n) if n != null else ""

func _zone_name(pos: Vector2) -> String:
	if floorplan != null and floorplan.has_method("location_at"):
		var z = floorplan.call("location_at", pos)
		if z != null:
			return str(z)
	return "未知区域"

func _map_transform(size: Vector2) -> Dictionary:
	var pad := 8.0
	if map_bounds.size.x <= 0.0 or map_bounds.size.y <= 0.0:
		return {"scale": 1.0, "offset": Vector2.ZERO}
	var sx := (size.x - pad * 2.0) / map_bounds.size.x
	var sy := (size.y - pad * 2.0) / map_bounds.size.y
	var sc := minf(sx, sy)
	var off := Vector2((size.x - map_bounds.size.x * sc) * 0.5, (size.y - map_bounds.size.y * sc) * 0.5)
	return {"scale": sc, "offset": off - map_bounds.position * sc}

func _world_to_map(pos: Vector2, size: Vector2) -> Vector2:
	var t := _map_transform(size)
	return pos * float(t["scale"]) + Vector2(t["offset"])

func _map_to_world(pos: Vector2, size: Vector2) -> Vector2:
	var t := _map_transform(size)
	var sc := float(t["scale"])
	if sc <= 0.0:
		return Vector2.INF
	return (pos - Vector2(t["offset"])) / sc
func _draw_map(c: Control) -> void:
	var size := c.size
	c.draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.025, 0.045, 0.9), true)
	for gx in range(0, int(size.x), 32):
		c.draw_line(Vector2(gx, 0), Vector2(gx, size.y), Color(0.12, 0.2, 0.32, 0.35), 1.0)
	for gy in range(0, int(size.y), 32):
		c.draw_line(Vector2(0, gy), Vector2(size.x, gy), Color(0.12, 0.2, 0.32, 0.35), 1.0)
	if map_bounds.size == Vector2.ZERO or patches_cache.is_empty():
		c.draw_string(map_font, Vector2(10, 24), "等待地图数据……", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("8ea3c2"))
		return
	var idx := 0
	for item in patches_cache:
		var area := _patch_area(item)
		var sc := float(_map_transform(size)["scale"])
		var r := Rect2(_world_to_map(area.position, size), area.size * sc)
		var fill := Color(0.18, 0.34, 0.54, 0.38) if idx % 2 == 0 else Color(0.15, 0.29, 0.48, 0.32)
		c.draw_rect(r, fill, true)
		c.draw_rect(r, Color(0.36, 0.62, 0.92, 0.65), false, 1.0)
		if r.size.x > 54.0 and r.size.y > 24.0:
			var nm := _patch_name(item)
			if not nm.is_empty():
				c.draw_string(map_font, r.position + Vector2(4, 13), nm, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6, 10, Color(0.75, 0.86, 1.0, 0.9))
		idx += 1
	if show_enemies:
		for u in api.find_all("factory/patrol.gd"):
			if u is Node2D:
				var ep: Vector2 = u.global_position
				if map_bounds.has_point(ep):
					c.draw_circle(_world_to_map(ep, size), 3.0, Color(1.0, 0.62, 0.2, 0.95))
	var online = api.find_one("online.gd")
	if online != null:
		var st = online.get("states")
		var me = int(online.get("me"))
		if st is Dictionary:
			for id in st.keys():
				if int(id) == me:
					continue
				var s = st[id]
				if not (s is Array) or s.size() < 2:
					continue
				var tp := Vector2(float(s[0]), float(s[1]))
				if not map_bounds.has_point(tp):
					continue
				var mp := _world_to_map(tp, size)
				c.draw_circle(mp, 4.0, Color(0.3, 1.0, 0.55, 1.0))
				c.draw_arc(mp, 5.0, 0, TAU, 16, Color(0.1, 0.4, 0.2, 1.0), 1.0)
				var nm2 := str(online.call("nickname", int(id))) if online.has_method("nickname") else str(id)
				c.draw_string(map_font, mp + Vector2(6, -5), nm2, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.7, 1.0, 0.8, 0.95))
	var p = api.player()
	if p is Node2D:
		var mp2 := _world_to_map(p.global_position, size)
		c.draw_circle(mp2, 5.0, Color(1.0, 0.85, 0.25, 1.0))
		c.draw_arc(mp2, 7.0, 0, TAU, 20, Color(1.0, 1.0, 1.0, 0.9), 1.5)
	c.draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.55, 0.8, 0.8), false, 1.0)

func _on_map_input(event: InputEvent) -> void:
	var pressed := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pressed = true
		pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		pressed = true
		pos = event.position
	if not pressed:
		return
	var wp := _map_to_world(pos, map.size)
	if wp == Vector2.INF:
		return
	_teleport_world(wp)

func _on_head_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			dragging = true
			drag_off = get_viewport().get_mouse_position() - panel.position
		else:
			dragging = false
			_save()
	elif event is InputEventMouseMotion and dragging:
		panel.position = get_viewport().get_mouse_position() - drag_off
		var vs := get_viewport().get_visible_rect().size
		panel.position.x = clampf(panel.position.x, 4, maxf(4, vs.x - panel.size.x - 4))
		panel.position.y = clampf(panel.position.y, 4, maxf(4, vs.y - panel.size.y - 4))
func _standable(wp: Vector2) -> bool:
	if not wp.is_finite():
		return false
	if patches_cache.is_empty():
		return map_bounds.has_point(wp)
	for item in patches_cache:
		var area := _patch_area(item)
		if area.grow(-3.0).has_point(wp):
			return true
	return false

func _teleport_world(wp: Vector2) -> void:
	var p = api.player()
	if p == null or not (p is Node2D):
		_notify("先进入游戏")
		return
	if not _standable(wp):
		_notify("该位置不是可站立区域")
		return
	p.global_position = wp
	var esc = p.get("escape")
	if esc != null:
		if esc.get("target") != null:
			if esc.has_method("cancel"):
				esc.call("cancel")
		if p.has_method("_interrupt_movement"):
			p.call("_interrupt_movement")
	var st = api.find_one("pixel_top/stage.gd")
	if st != null:
		var cam = st.get("camera")
		if cam != null and cam.has_method("reset_smoothing"):
			cam.call("reset_smoothing")
	_notify("已传送：%s  (%.0f, %.0f)" % [_zone_name(wp), wp.x, wp.y])
	api.log("minimap teleport %.1f %.1f" % [wp.x, wp.y])
	map.queue_redraw()

func _tab_teleport() -> void:
	var x := float(x_edit.text.strip_edges())
	var y := float(y_edit.text.strip_edges())
	_teleport_world(Vector2(x, y))

func _fill_here() -> void:
	var p = api.player()
	if p is Node2D and x_edit != null and y_edit != null:
		x_edit.text = "%.1f" % p.global_position.x
		y_edit.text = "%.1f" % p.global_position.y

func _teleport_nearest_mate() -> void:
	var p = api.player()
	var online = api.find_one("online.gd")
	if p == null or online == null:
		_notify("还没有进入联机局")
		return
	var st = online.get("states")
	var me = int(online.get("me"))
	if not (st is Dictionary):
		_notify("没有队友状态")
		return
	var best := Vector2.INF
	var bd := 1.0e20
	for id in st.keys():
		if int(id) == me:
			continue
		var s = st[id]
		if not (s is Array) or s.size() < 2:
			continue
		var tp := Vector2(float(s[0]), float(s[1]))
		var d: float = p.global_position.distance_squared_to(tp)
		if d < bd:
			bd = d
			best = tp
	if best == Vector2.INF:
		_notify("当前没有队友")
		return
	_teleport_world(best)

func _notify(t: String) -> void:
	api.notify(t)
	if status_lbl != null:
		status_lbl.text = t
	if tab_status != null:
		tab_status.text = t
