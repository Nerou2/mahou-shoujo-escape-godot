extends Node

const Mode := preload("res://modpanel/availability.gd")
const SceneEditor := preload("res://modpanel/scene_editor.gd")
const Map := preload("res://modpanel/world_map.gd")
const VentMarks := preload("res://modpanel/vent_marks.gd")
const FixtureDiscovery := preload("res://modpanel/fixture_discovery.gd")
const FixtureMarks := preload("res://modpanel/fixture_marks.gd")
const TrapDiscovery := preload("res://modpanel/trap_discovery.gd")
const Loot := preload("res://factory_loot.gd")

const Item := preload("res://items/item.gd")
const Inventory := preload("res://player/inventory.gd")
const Shapes := preload("res://factory/sight_geometry.gd")
const Ground := preload("res://factory/ground_pickup.gd")
enum Placement { BESIDE, SELECTED }

var _host
var _enabled := false
var _scene_id := 0
var _refresh := 0.0
var _map: Map
var _position: Label
var _info: Label
var _x: LineEdit
var _y: LineEdit
var _finish: Button
var _spawn: Button
var _placement: OptionButton
var _preview: Label
var _light: Button
var _mini_enemies: CheckButton
var _vents: CheckButton
var _minus: Button
var _plus: Button
var _group: OptionButton
var _item: OptionButton
var _count: SpinBox
var _extra_pockets: SpinBox
var _pocket_info: Label
var _pocket_hint: Label
var _collapse: Button
var _choices := {}
var _body: VBoxContainer
var _basic: VBoxContainer
var _open_detail: Button
var _back: Button
var _detail: VBoxContainer
var _detail_map: Map
var _detail_zoom: Label
var _detail_info: Label
var _inspector
var _edit_scene: Button
var _scene_editor: SceneEditor
var _catalog_script
var _detail_data := {}
var _detail_refresh := 0.0
var _detail_active := false

func setup(host, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	_host = host
	_body = body
	_basic = VBoxContainer.new()
	body.add_child(_basic)
	var area: VBoxContainer = host.section(_basic, "")
	var header: HBoxContainer = host.row(area)
	_open_detail = host.button(header, "详细地图", _enter_detail)
	_open_detail.add_theme_color_override("font_color", Map.PLAYER)
	_open_detail.tooltip_text = "放大查看房间和对象，搜索位置，进入场景编辑，修改挂钩耐久、门锁、箱柜、地面物品和探索范围。"
	header.add_spacer(false)
	_mini_enemies = CheckButton.new()
	_mini_enemies.text = "大小地图显示敌人"
	_mini_enemies.tooltip_text = "小地图实时显示附近敌人，大地图显示打开时全图的敌人位置。圆点为无人机，方块为拘束盒，菱形为铁男，三角为炮台。精英有外圈，停机时变灰。不点亮地形。"
	_mini_enemies.button_pressed = host.pref("world.mini_enemies", false)
	_mini_enemies.toggled.connect(_toggle_mini_enemies)
	header.add_child(_mini_enemies)
	var warning: Label = host.label(header, "点亮会记录地形、管道、交互物和机关。")
	warning.add_theme_color_override("font_color", Map.LOOT)
	warning.add_theme_font_size_override("font_size", 15)
	_light = host.button(header, "点亮本局地图", _light_map)
	_light.tooltip_text = "点亮全图并记录管道、交互物和机关，不开锁、不搜柜、不触发机关。已点亮的旧档可再次点击补全。保存后，原版也可读取支持的记录。"
	var status: HBoxContainer = host.row(area)
	_position = host.label(status, "尚未进入对局")
	_position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_position.clip_text = true
	_vents = CheckButton.new()
	_vents.text = "小地图管道编号"
	_vents.tooltip_text = "常驻小地图与面板地图使用相同编号。面板地图的管道标记可单独筛选。"
	_vents.button_pressed = host.pref("world.vents", false)
	_vents.toggled.connect(_toggle_vents)
	status.add_child(_vents)
	_map = Map.new()
	var filters: HBoxContainer = host.row(area)
	host.label(filters, "筛选")
	var labels := {"enemy":"敌人","item":"物品","door":"门","box":"箱柜","hook":"挂钩","spring":"魔力泉","hazard":"机关","vent":"管道"}
	for key: String in labels:
		var layer := CheckBox.new()
		layer.text = labels[key]
		layer.add_theme_font_size_override("font_size", 16)
		layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var initial: bool = _vents.button_pressed if key == "vent" else true
		layer.button_pressed = host.pref("world.layer." + key, initial)
		_map.layers[key] = layer.button_pressed
		layer.toggled.connect(_filter_map.bind(key))
		filters.add_child(layer)
	var row: HBoxContainer = host.row(area)
	_map.picked.connect(_pick)
	_map.feedback.connect(host.note)
	row.add_child(_map)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side.custom_minimum_size.x = 270
	row.add_child(side)
	var legend: HBoxContainer = host.row(side)
	for entry in [["角色", Map.PLAYER], ["敌人", Map.FOE], ["障碍", Map.WALL]]:
		_key(legend, entry)
	legend = host.row(side)
	for entry in [["物品", Map.LOOT], ["魔力泉", Map.SPRING], ["陷阱", Map.HAZARD]]:
		_key(legend, entry)
	legend = host.row(side)
	host.label(legend, "挂钩高度")
	for height in [Item.Height.HIGH, Item.Height.MEDIUM, Item.Height.LOW]:
		_key(legend, [Item.HEIGHT_NAMES[height], Map.HOOK_COLORS[height]])
	row = host.row(side)
	_minus = host.button(row, "−", _map.step_zoom.bind(-1))
	_minus.tooltip_text = "缩小"
	host.button(row, "全图", _map.change_zoom.bind(1.0))
	host.button(row, "2倍", _map.change_zoom.bind(2.0))
	host.button(row, "4倍", _map.change_zoom.bind(4.0))
	_plus = host.button(row, "+", _map.step_zoom.bind(1))
	_plus.tooltip_text = "放大"
	host.label(side, "滚轮缩放，拖动空白处平移。")
	host.label(side, "可拖动敌人，方形炮台固定。")
	host.label(side, "选点和坐标仅用于生成物品。")
	row = host.row(side)
	_x = _coordinate(row, "X")
	_y = _coordinate(row, "Y")
	row = host.row(side)
	host.button(row, "角色位置", _locate)
	_finish = host.button(row, "一键通关", _finish_run)
	_finish.tooltip_text = "立即进入成功结算，按本局实际情况发放奖励。调试局只预览。"
	_info = host.label(area, "将鼠标移到地图上查看房间、坐标和目标。")
	_info.clip_text = true
	var items: VBoxContainer = host.section(_basic, "")
	row = host.row(items)
	var caption: Label = host.label(row, "物品生成位置")
	caption.add_theme_color_override("font_color", Map.PLAYER)
	_placement = OptionButton.new()
	_placement.add_item("角色身旁")
	_placement.add_item("地图指定位置")
	_placement.tooltip_text = "指定位置使用地图十字或上方 X、Y 坐标。关闭面板后恢复为角色身旁。"
	row.add_child(_placement)
	_preview = host.label(row, "")
	_preview.clip_text = true
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row = host.row(items)
	_group = OptionButton.new()
	_group.custom_minimum_size.x = 145
	_group.item_selected.connect(_fill_group)
	row.add_child(_group)
	_item = OptionButton.new()
	_item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item.fit_to_longest_item = false
	row.add_child(_item)
	host.label(row, "数量（1～10）")
	_count = SpinBox.new()
	_count.min_value = 1
	_count.max_value = 10
	_count.value = 1
	_count.custom_minimum_size.x = 104
	row.add_child(_count)
	_spawn = host.button(row, "生成物品", _spawn_items)
	_add_pockets(items)
	_placement.item_selected.connect(func(_index): _preview_spawn())
	_item.item_selected.connect(func(_index): _preview_spawn())
	_count.value_changed.connect(func(_value): _preview_spawn())
	_count.get_line_edit().text_changed.connect(func(_text): _preview_spawn())
	_map.visibility_changed.connect(_reset_if_closed)

	host.register_action("world.spawn", "生成所选物品", _spawn_items)

func _build_detail() -> bool:
	_catalog_script = load("res://modpanel/map_catalog.gd")
	var inspector_script := load("res://modpanel/map_inspector.gd") as Script
	if not _catalog_script or not _catalog_script.can_instantiate() or not inspector_script or not inspector_script.can_instantiate():
		_host.note("无法加载详细地图，请检查 MOD 文件是否完整。")
		return false
	_detail = _host.section(_body, "")
	_detail.get_parent().hide()
	var header: HBoxContainer = _host.row(_detail)
	_back = _host.button(header, "返回地图与物品", _leave_detail)
	_back.add_theme_color_override("font_color", Map.PLAYER)
	_host.label(header, "详细地图").add_theme_color_override("font_color", Map.LOOT)
	_edit_scene = _host.button(header, "场景编辑", _toggle_scene)
	_edit_scene.toggle_mode = true
	_edit_scene.add_theme_color_override("font_color", Map.PLAYER)
	header.add_spacer(false)
	_detail_map = Map.new()
	_detail_map.detailed = true
	_host.button(header, "角色位置", _focus_player)
	_host.button(header, "全图", _detail_map.change_zoom.bind(1.0))
	_host.button(header, "−", _detail_map.step_zoom.bind(-1))
	_detail_zoom = _host.label(header, "×1.00")
	_detail_zoom.custom_minimum_size.x = 65
	_host.button(header, "+", _detail_map.step_zoom.bind(1))
	var row: HBoxContainer = _host.row(_detail)
	row.add_child(_detail_map)
	_inspector = inspector_script.new()
	row.add_child(_inspector)
	_inspector.custom_minimum_size.x = 330
	_inspector.size_flags_horizontal = Control.SIZE_SHRINK_END
	_inspector.setup(_host)
	_scene_editor = SceneEditor.new()
	row.add_child(_scene_editor)
	_scene_editor.setup(_host, _detail_map)
	_scene_editor.edited.connect(_detail_edited)
	_scene_editor.hide()
	_detail_info = _host.label(_detail, "")
	_detail_info.clip_text = true
	_detail_info.custom_minimum_size.y = 24
	_detail_map.feedback.connect(_host.note)
	_detail_map.inspected.connect(_inspector.inspect)
	_detail_map.placed.connect(_inspector.place)
	_detail_map.boxed.connect(_inspector.box)
	_detail_map.canceled.connect(_inspector.cancel)
	_inspector.changed.connect(_sync_detail)
	_inspector.focus_requested.connect(_detail_map.focus_detail)
	_inspector.edited.connect(_detail_edited)
	_body.get_parent().resized.connect(_resize_detail)
	return true

func _toggle_scene() -> void:
	var edit := _edit_scene.button_pressed and _detail_active and _stage() != null
	_edit_scene.set_pressed_no_signal(edit)
	_edit_scene.text = "退出编辑" if edit else "场景编辑"
	_inspector.cancel()
	_inspector.visible = not edit
	_detail_map.clear_preview()
	_detail_map.scene_editor = _scene_editor if edit else null
	if edit:
		_scene_editor.open(_detail_map.stage)
	else:
		_scene_editor.close()
	_sync_detail()

func _resize_detail() -> void:
	var view := _body.get_parent() as ScrollContainer
	_detail_map.custom_minimum_size = Vector2(420, maxf(420, view.size.y - 116))

func _enter_detail() -> void:
	var stage = _stage()
	if not stage or stage.get_instance_id() != _scene_id or _detail_active: return
	if not _detail and not _build_detail(): return
	_map.cancel_drag()
	_detail_active = true
	_detail_map.stage = stage
	_basic.hide()
	_detail.get_parent().show()
	_resize_detail()
	_body.get_parent().scroll_vertical = 0
	_back.grab_focus()
	_refresh_detail(stage)

func _leave_detail() -> void:
	if not _detail_active: return
	_detail_active = false
	if _edit_scene.button_pressed: _toggle_scene()
	_detail.get_parent().hide()
	_detail_map.stage = null
	_detail_map.clear_preview()
	_detail_data = {}
	_detail_map.configure_detail({}, {}, "", "browse")
	_inspector.reset()
	_basic.show()
	_refresh = 0.0
	_body.get_parent().scroll_vertical = 0

func _focus_player() -> void:
	var stage = _stage()
	if stage and _detail_map.stage == stage:
		_detail_map.focus_detail(stage.player.global_position)

func _sync_detail() -> void:
	if _detail_active and not _detail_data.is_empty():
		_detail_map.configure_detail(_detail_data, _inspector.filters, _inspector.selected, _inspector.tool)

func _refresh_detail(stage) -> void:
	if not _detail_active or not _detail.is_visible_in_tree() or stage != _detail_map.stage: return
	_detail_refresh = 0.2
	_detail_data = _catalog_script.scan(stage)
	_inspector.refresh(stage, _detail_data)
	if _scene_editor.visible: _scene_editor.refresh()
	_sync_detail()

func _detail_edited() -> void:
	if not _detail_active: return
	_detail_map.clear_preview()
	var stage = _stage()
	if stage:
		FixtureMarks.invalidate(stage)
		for view in [stage.minimap, stage.overview]: view._marks.queue_redraw()
		_refresh_detail(stage)

func _tick_detail(stage, delta: float) -> void:
	_detail_refresh -= delta
	if _detail_refresh <= 0: _refresh_detail(stage)
	_detail_zoom.text = "×%.2f" % _detail_map.zoom
	if _scene_editor.visible:
		_detail_info.text = _scene_editor.footer()
		_detail_info.tooltip_text = _detail_info.text
		return
	var mouse := _detail_map.get_local_mouse_position()
	var info := _detail_map.drag_text
	if info.is_empty() and Rect2(Vector2.ZERO, _detail_map.size).has_point(mouse):
		info = _detail_map.describe(mouse)
	_detail_info.text = info.get_slice("\n", 0) if info else "单击查看对象，拖动平移，滚轮缩放。详细地图不改变物品生成位置。"
	_detail_info.tooltip_text = info

func _add_pockets(area: VBoxContainer) -> void:
	var row: HBoxContainer = _host.row(area)
	_host.label(row, "额外背包格").add_theme_color_override("font_color", Map.PLAYER)
	_extra_pockets = SpinBox.new()
	_extra_pockets.accessibility_name = "额外背包格"
	_extra_pockets.tooltip_text = "原有 1～3 格之外，可再增加 0～10 格。减少格数或停用本页前，请取出要收起的格子里的物品。"
	_extra_pockets.custom_minimum_size.x = 105
	_extra_pockets.suffix = "格"
	_extra_pockets.max_value = Inventory.MAX_EXTRA_POCKETS
	_extra_pockets.step = 1
	_extra_pockets.value = _host.pref("world.extra_pockets", 0)
	_extra_pockets.value_changed.connect(_pockets_changed)
	row.add_child(_extra_pockets)
	_pocket_info = _host.label(row, "")
	_collapse = _host.button(row, "按设置收起", func(): _pockets_changed(int(_extra_pockets.value)))
	_collapse.hide()
	_pocket_hint = _host.label(row, "")
	_pocket_hint.add_theme_font_size_override("font_size", 15)
	_pocket_hint.tooltip_text = "开局携带和存取规则不变。MOD 读档会恢复额外格里的物品。如果设置的格数不足，本局会临时扩容，取出物品后可按设置收起。"

func _pocket_player():
	var stage: Node = _host.game()
	if not is_instance_valid(stage) or stage.is_queued_for_deletion(): return null
	var actor := stage.get_node_or_null("Player")
	if not actor or not actor.is_node_ready() or actor.is_queued_for_deletion() or not actor.has_method("set_extra_pockets"): return null
	return actor

func _show_pockets() -> void:
	var actor = _pocket_player()
	_pocket_hint.text = "0～10 格。开局携带和存取规则不变。原版读档时，额外物品在脚边。"
	if not actor:
		_pocket_info.text = "原有 1～3 格"
		_collapse.hide()
		return
	var total: int = actor.inventory.pockets.size()
	_collapse.visible = total > Inventory.active_capacity(actor.build.points.z)
	if _collapse.visible: _pocket_hint.text = "原版读档时，额外物品在脚边。"
	_pocket_info.text = "本局共 %d 格" % total + ("（读档临时扩容）" if _collapse.visible else "")

func _resize_pockets(count: int, enabling := false) -> bool:
	var actor = _pocket_player()
	# 重新启用时保留读档临时增加的格子，等玩家主动收起。
	if actor and not (enabling and actor.inventory.pockets.size() > Inventory.pocket_capacity(actor.build.points.z) + count):
		var reason: String = actor.set_extra_pockets(count)
		if not reason.is_empty():
			_host.note(reason)
			return false
	else:
		Inventory.extra_pockets = count
	return true

func _pockets_changed(count: int) -> void:
	if not _enabled or not Mode.allows_tools(): return
	if not _resize_pockets(count):
		_extra_pockets.set_value_no_signal(Inventory.extra_pockets)
		return
	_host.save_pref("world.extra_pockets", count)
	_show_pockets()
	_host.note("额外背包格已设为 %d 格。" % count)

func _key(row: HBoxContainer, entry: Array) -> void:
	var swatch := ColorRect.new()
	swatch.color = entry[1]
	swatch.custom_minimum_size = Vector2(10, 10)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	_host.label(row, entry[0])

func _coordinate(row: HBoxContainer, axis: String) -> LineEdit:
	_host.label(row, axis)
	var edit := LineEdit.new()
	edit.custom_minimum_size.x = 92
	edit.max_length = 15
	edit.text_changed.connect(func(_text):
		_map.point = _input_point()
		_map.queue_redraw()
		_preview_spawn())
	row.add_child(edit)
	return edit

func set_enabled(value: bool) -> bool:
	var active := value and Mode.allows_tools()
	if not _extra_pockets or not _resize_pockets(int(_extra_pockets.value) if active else 0, active): return false
	_enabled = active
	_show_pockets()
	if _map: _bind(null)
	return true

func _toggle_mini_enemies(value: bool) -> void:
	if not _enabled or not Mode.allows_tools(): return
	_host.save_pref("world.mini_enemies", value)
	_set_map_enemies(_stage(), value)
	_host.note("大小地图已显示敌人，停机时变灰。" if value else "大小地图已恢复安保终端的查询规则。")

func _set_map_enemies(stage, value: bool) -> void:
	if not is_instance_valid(stage): return
	for view in [stage.minimap, stage.overview]:
		if is_instance_valid(view): view.set_mod_enemies(value)

func _save_mini_zoom(value: float) -> void:
	if _enabled and Mode.allows_tools():
		_host.save_pref("world.mini_zoom", value)

func _filter_map(value: bool, key: String) -> void:
	_map.set_layer(value, key)
	_host.save_pref("world.layer." + key, value)

func _toggle_vents(value: bool) -> void:
	if not _enabled or not Mode.allows_tools(): return
	_host.save_pref("world.vents", value)
	_update_vents(_stage(), value)
	_host.note("小地图已显示管道出口，同号出口相连。" if value else "已关闭小地图的管道编号。")

func _update_vents(stage, value: bool) -> void:
	VentMarks.bind(stage, value)
	_refresh = 0.0
	_map.queue_redraw()
	if not is_instance_valid(stage) or stage.is_queued_for_deletion() or not stage.is_inside_tree(): return
	if is_instance_valid(stage.minimap): stage.minimap._marks.queue_redraw()

func _exit_tree() -> void:
	VentMarks.bind(null, false)
	FixtureMarks.invalidate(null)

func _stage():
	if not _enabled or not Mode.allows_tools(): return null
	var stage = _host.game()
	if not is_instance_valid(stage) or not stage.is_node_ready() or stage.is_queued_for_deletion(): return null
	if not stage.has_method("_relocate_player") or not stage.has_node("Player/BodyParts"): return null
	if stage.escaped or not is_instance_valid(stage.player) or stage.player.is_queued_for_deletion(): return null
	return stage

func _bind(stage) -> void:
	if is_instance_valid(_map.stage) and is_instance_valid(_map.stage.overview):
		_map.stage.overview.set_world_tools(false)
	if stage: stage.overview.set_world_tools(_enabled)
	_leave_detail()
	FixtureMarks.invalidate(null)
	_update_vents(_map.stage, false)
	_set_map_enemies(_map.stage, false)
	if is_instance_valid(_map.stage) and is_instance_valid(_map.stage.minimap):
		var previous = _map.stage.minimap
		if previous.mini_zoom_changed.is_connected(_save_mini_zoom):
			previous.mini_zoom_changed.disconnect(_save_mini_zoom)
		previous.set_mini_zoom(false)
	_scene_id = stage.get_instance_id() if stage else 0
	_map.cancel_drag()
	_map.stage = stage
	_map.zoom = 1.0
	_map.center = Vector2.INF
	_map.point = Vector2.INF
	_position.text = "尚未进入对局"
	_info.text = "将鼠标移到地图上查看房间、坐标和目标。"
	_x.clear()
	_y.clear()
	_choices.clear()
	_group.clear()
	_item.clear()
	_reset_spawn()
	_preview.text = "请先进入对局。"
	for action in [_finish, _spawn, _group, _item, _placement, _light, _plus, _minus, _open_detail]:
		action.disabled = stage == null
	for field in [_x, _y, _count]:
		field.editable = stage != null
	if stage:
		_update_vents(stage, _enabled and _vents.button_pressed)
		stage.minimap.set_mini_zoom(_enabled, _host.pref("world.mini_zoom", 1.0))
		stage.minimap.mini_zoom_changed.connect(_save_mini_zoom)
		_set_map_enemies(stage, _enabled and _mini_enemies.button_pressed)
		_catalog(stage)
		_pick(stage.player.global_position)
	_map.queue_redraw()
	_refresh = 0.0

func tick(delta: float, shown: bool) -> void:
	if not _enabled: return
	var stage = _stage()
	if _scene_id != (stage.get_instance_id() if stage else 0): _bind(stage)
	if not shown: _leave_detail()
	if not shown and (_placement.selected == Placement.SELECTED or _count.value != 1): _reset_if_closed()
	if shown and not _detail_active: _show_pockets()
	if not shown or not stage: return
	if _detail_active:
		_tick_detail(stage, delta)
		return
	_refresh -= delta
	if _refresh > 0: return
	_refresh = 0.08
	_preview_spawn()
	var at: Vector2 = stage.player.global_position
	var alive := 0
	for unit in stage.get_node("PatrolEncounter").enemies:
		if Map.unit_on_map(unit) and unit.health > 0: alive += 1
	_position.text = "角色    %s    X %.1f    Y %.1f        敌人 %d        地面物品 %d        缩放 ×%.2f" % [
		stage.get_node("Floor").location_at(at), at.x, at.y, alive, stage.get_node("GroundItems").get_child_count(), _map.zoom]
	var mouse := _map.get_local_mouse_position()
	if _map.drag_text:
		_info.text = _map.drag_text
	elif Rect2(Vector2.ZERO, _map.size).has_point(mouse):
		_info.text = _map.describe(mouse)
	elif _map.point.is_finite():
		var room: String = stage.get_node("Floor").location_at(_map.point)
		_info.text = "选点    %s    X %.1f    Y %.1f" % [room if room else "地图外", _map.point.x, _map.point.y]
	else:
		_info.text = "请输入有效的 X 和 Y 坐标。"
	_map.queue_redraw()

func _light_map() -> void:
	var stage = _stage()
	if not stage or stage.get_instance_id() != _scene_id: return
	# 原生大小地图共用这份地形蒙版。原版存档会保存它的扫描行和探索边界。
	var room = stage.get_node("RoomSight")
	var memory = room.memory
	memory.remember(Shapes.rectangle(memory.bounds))
	memory.upload()
	room.refresh_known_walls()
	var routes := VentMarks.discover_all(stage)
	var fixtures := FixtureDiscovery.discover_all(stage)
	var traps := TrapDiscovery.discover_all(stage)
	FixtureMarks.invalidate(stage)
	stage.perception._refresh_drawing()
	stage.perception.survey_changed.emit()
	for view in [stage.minimap, stage.overview]:
		view._frame()
		view._geometry.queue_redraw()
		view._marks.queue_redraw()
		view.queue_redraw()
	_host.note("已点亮本局地图，记录了 %d 条管道、%d 处交互物和 %d 处机关。" % [routes, fixtures, traps])

func _input_point() -> Vector2:
	if not _x.text.is_valid_float() or not _y.text.is_valid_float(): return Vector2.INF
	var at := Vector2(_x.text.to_float(), _y.text.to_float())
	if not at.is_finite() or maxf(absf(at.x), absf(at.y)) > 1000000.0: return Vector2.INF
	return at

func _pick(at: Vector2) -> void:
	_x.text = "%.2f" % at.x
	_y.text = "%.2f" % at.y
	_map.point = _input_point()
	_map.queue_redraw()
	_preview_spawn()

func _locate() -> void:
	var stage = _stage()
	if stage and stage.get_instance_id() == _scene_id:
		_pick(stage.player.global_position)
		_map.change_zoom(_map.zoom)

func _finish_run() -> void:
	var stage = _stage()
	if not stage or _detail_active or _finish.disabled or stage.get_instance_id() != _scene_id: return
	_finish.disabled = true
	_host.close_panel()
	if not is_instance_valid(stage) or stage != _stage() or stage.escaped: return
	if stage.overview.visible: stage.overview.hide()
	stage._finish_escape()

func _catalog(stage) -> void:
	var tools := {}
	for i in Loot.TOOLS.size():
		tools[Loot.TOOLS[i][1]] = Loot.tool.bind(i)
	tools["尖锐的铁片"] = Loot.shard.bind(Item.Rarity.UNCOMMON)
	tools["锋利的铁片"] = Loot.shard.bind(Item.Rarity.RARE)
	tools["锐利的针"] = func(): return Loot.Needle.duplicate()
	tools["震荡弹"] = func(): return Loot.Capsule.duplicate()
	var keys := {"万能钥匙":Loot.master_key, "拘束具钥匙":Loot.restraint_key}
	for room in stage.card_rooms:
		keys[room + "钥匙卡"] = Loot.access_card.bind(room, stage.card_rooms[room])
	for room in stage._door_by_room:
		if not stage.card_rooms.has(room):
			keys[room + "钥匙"] = Loot.key_for.bind(room, Loot.room_lock_id(room))
	for box in stage.containers:
		if box.passcode:
			keys[box.room + "密码卡"] = Loot.Vaults.card.bind(box.room, stage.vault_seed)
		elif box.kind == "safe":
			keys[box.title() + "钥匙"] = Loot.key_for.bind(box.title(), box.door.lock_kind)
	var gear := {
		"腿环": Loot.garter, "林肯法球": Loot.relic.bind(Item.Relic.ORB),
		"闪烁匕首": Loot.relic.bind(Item.Relic.DAGGER),
		"遥控器": func(): return Loot.Remote.new(false),
		"稀有遥控器": func(): return Loot.Remote.new(true)}
	var documents := {}
	for i in Loot.FILES.size():
		documents[Loot.FILES[i][1]] = Loot.document.bind(i)
	var recordings := {}
	for skill in Loot.RECORDINGS:
		recordings[Loot.RECORDINGS[skill]] = Loot.recording.bind(skill, 1)
	_choices = {"工具和消耗品":tools, "钥匙和卡片":keys, "装备":gear, "资料":documents, "录像带":recordings}
	for kind in _choices: _group.add_item(kind)
	_fill_group(0)

func _fill_group(index: int) -> void:
	_item.clear()
	if index < 0 or index >= _group.item_count: return
	for title in _choices[_group.get_item_text(index)]: _item.add_item(title)
	_preview_spawn()

func _reset_if_closed() -> void:
	if is_instance_valid(_host) and not _host.is_open(): _reset_spawn()

func _reset_spawn() -> void:
	_placement.select(Placement.BESIDE)
	_count.value = 1

func _spawn_reject(stage, at: Vector2) -> String:
	if not at.is_finite(): return "请输入有效的 X 和 Y 坐标。"
	var floor_node = stage.get_node("Floor")
	if not Rect2(floor_node.view_bounds()).has_point(at): return "选点在地图外。"
	var radius := Ground.CLEARANCE
	for wall in floor_node.walls:
		if wall.grow(radius).has_point(at): return "落点太靠近墙壁。"
	if floor_node.location_at(at) in ["", "出口", "东侧出口"]: return "请在房间或走廊内选点。"
	for door in stage.new_doors:
		if is_instance_valid(door) and door.survey_bounds().abs().grow(radius).has_point(at): return "请避开门槛。"
	for group in [stage.containers, stage.scenery]:
		for obj in group:
			if is_instance_valid(obj) and obj is CollisionObject2D and obj.collision_layer and obj.survey_bounds().abs().grow(radius).has_point(at):
				return "落点有家具或障碍物。"
	if stage.bed.bounds.grow(radius).has_point(stage.bed.to_local(at)): return "请避开床铺。"
	for unit in stage.get_node("PatrolEncounter").enemies:
		if Map.unit_on_map(unit) and at.distance_to(unit.global_position) < radius + unit.hull_radius: return "落点已有敌人。"
	var circle := CircleShape2D.new()
	circle.radius = radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.collision_mask = 1
	query.exclude = [stage.player.get_rid()]
	query.transform = Transform2D(0, at)
	if not stage.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty(): return "落点被障碍物挡住了。"
	return ""

func _quantity() -> int:
	var field := _count.get_line_edit()
	if field.has_focus():
		if not field.text.is_valid_int(): return 0
		return field.text.to_int()
	return int(_count.value)

func _preview_spawn() -> void:
	if not _preview or _item.selected < 0: return
	var stage = _stage()
	if not stage or stage.get_instance_id() != _scene_id: return
	var title := _item.get_item_text(_item.selected)
	var count := _quantity()
	var target := "角色身旁"
	var reason := ""
	if _placement.selected == Placement.SELECTED:
		var at := _input_point()
		reason = _spawn_reject(stage, at)
		target = "地图指定位置"
		if at.is_finite():
			var room: String = stage.get_node("Floor").location_at(at)
			target = "%s  X %.2f  Y %.2f" % [room, at.x, at.y]
	if count < 1 or count > 10: reason = "请输入 1～10 的整数。"
	_preview.text = "  %s ×%d    %s    %s" % [title, count, target, reason]
	_preview.tooltip_text = _preview.text
	_preview.add_theme_color_override("font_color", Map.FOE if reason else Map.LOOT)

func _place_ground(stage, item: Item, at: Vector2) -> void:
	# 沿用原版读档时的落地流程，保留铁片、工具和装备的全部属性。
	var node := Ground.new()
	stage.get_node("GroundItems").add_child(node)
	node.global_position = at
	node.item = item
	node._support_height = stage.needle_height_at if item.is_needle else stage.player.support_height_at
	node._settle()
	stage._register_ground(node)

func _spawn_items() -> void:
	if not _enabled or _detail_active or not Mode.allows_tools(): return
	var stage = _stage()
	if not stage or stage.get_instance_id() != _scene_id or _item.selected < 0:
		_host.note("请先进入对局并选择物品。")
		return
	var p = stage.player
	if p.being_escorted or p.bed.transferring:
		_host.note("请等押送或移动结束后再生成物品。")
		return
	var title := _item.get_item_text(_item.selected)
	var create: Callable = _choices[_group.get_item_text(_group.selected)][title]
	var count := _quantity()
	if count < 1 or count > 10:
		_host.note("请输入 1～10 的整数，本次未生成物品。")
		return
	var selected := _placement.selected == Placement.SELECTED
	var at := _input_point()
	var target := "角色身旁"
	if selected:
		var reason := _spawn_reject(stage, at)
		if reason:
			_host.note(reason + "本次未生成物品。")
			return
		target = "%s（%.2f，%.2f）" % [stage.get_node("Floor").location_at(at), at.x, at.y]
	var batch: Array[Item] = []
	for i in count:
		var item: Item = create.call()
		if not item or item in batch:
			_host.note("物品创建失败，本次未生成物品。")
			return
		item.apply_pick_limit(p.build.points.y)
		batch.append(item)
	for item in batch:
		if selected: _place_ground(stage, item, at)
		else: stage._drop_item(item, true)
	_refresh = 0
	_map.queue_redraw()
	_host.note("已在%s生成 %s ×%d。" % [target, title, count])
