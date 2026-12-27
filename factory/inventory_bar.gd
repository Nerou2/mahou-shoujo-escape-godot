extends VBoxContainer

const Keys := preload("res://factory/key_bindings.gd")

const Actor := preload("res://player/player.gd")
const Remote := preload("res://items/remote.gd")
const Inventory := preload("res://player/inventory.gd")
const HandleIcon := preload("res://factory/art/brass_handle.webp")
const Style := preload("res://factory/interface_finish.gd")
const SlotPlate := preload("res://factory/slot_plate.gd")
const ItemDrag := preload("res://factory/inventory_drag.gd")
const Face := preload("res://factory/command_face.gd")
const Gear := preload("res://factory/gear_marks.gd")
const StorageGap := 4
@onready var player: Actor = $"../../../Player"
@onready var inventory: Inventory = player.inventory
@onready var device = $"../../../InputDevice"
var shortcut := Button.new()
signal examine_requested(item: Actor.Item, locations: Dictionary[Actor.Item, String], launcher: Button)
var caption := Button.new()
var _tray_skin := Style.box(Color("#131b2bfa"), Color("#4a5874"), 0, 0, 9)
var _item_icon := TextureRect.new()
var _item_tile := Panel.new()
var _swap: Tween
var _shown_grade := -1
var _shown_slot := -1
var _shown_item: Actor.Item
var _wear := ""
var action_keys: Dictionary[Button, Label] = {}
var item_row := HBoxContainer.new()
var discard := Button.new()
var discard_menu := PopupMenu.new()
var _discard_slot := -1
var equip := Button.new()
var storage := HBoxContainer.new()
var storage_grid := VBoxContainer.new()
var pocket_row := HBoxContainer.new()
var thigh_row := HBoxContainer.new()
var _pager := VBoxContainer.new()
var _previous_page := Button.new()
var _next_page := Button.new()
var _page_label := Label.new()
var _pocket_page := 0
var storage_key := Control.new()
var count_plate := Style.box(Color("#10172bf5"),Style.Edge,4,0,4)
var counts: Array[Label] = []
var _short_mana := false
var throw_button := Button.new()
var remote_button := Button.new()
var _shown_remote: Remote
var _remote_seconds := -1
var _remote_touch := false
var _orb_slot := -1
var _orb_step := -1
var transfer := MenuButton.new()
var cancel_transfer := Button.new()
var transfer_bar := Face.ActionProgress.new()
var _flight: Tween
var active_line := Face.SelectionLine.new()
var _can_offer := false
var _offered_slots := 0
var _source_slot := -1
var _source_item: Inventory.Item
var icons: Array[TextureRect] = []
var empty_plates: Array[StyleBox] = []
var quality_plates := [null,Style.quality_tile(1),Style.quality_tile(2),Style.quality_tile(3)]
var buttons: Array[Button] = []
var panel_bounds: Control
var manipulate := Button.new()
@onready var hud = get_parent()
@onready var survey = $"../../../Perception"

func _ready() -> void:
	add_theme_constant_override("separation", 4)
	caption.alignment = HORIZONTAL_ALIGNMENT_LEFT
	caption.tooltip_text = "查看持有道具"
	caption.pressed.connect(func():
		if player.bells.can_hold(inventory.selected):
			player.bells.toggle(inventory.selected)
		else:
			_inspect(inventory.selected, caption)
	)
	caption.gui_input.connect(_slot_input.bind(-1))
	caption.set_drag_forwarding(_begin_drag.bind(caption, -1), Callable(), Callable())
	Face.skin(caption)
	_tray_skin.shadow_color = Color("#06091077")
	_tray_skin.shadow_size = 4
	_tray_skin.shadow_offset = Vector2(0,2)
	caption.add_theme_font_size_override("font_size", 19)
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		var skin := caption.get_theme_stylebox(state) as StyleBoxFlat
		skin.content_margin_left = 62
		skin.content_margin_bottom = 23
		skin.border_color = Color.TRANSPARENT
		if state == "normal": skin.bg_color = Color.TRANSPARENT
	_item_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_tile.position = Vector2(3,4)
	_item_tile.size = Vector2(48,48)
	caption.add_child(_item_tile)
	_item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item_tile.add_child(_item_icon)
	_item_icon.position = Vector2(3,3)
	_item_icon.size = Vector2(42,42)
	caption.draw.connect(_draw_item_info)
	item_row.add_theme_constant_override("separation", 6)
	item_row.alignment = BoxContainer.ALIGNMENT_END
	item_row.mouse_filter = Control.MOUSE_FILTER_STOP
	item_row.draw.connect(_draw_tray)
	manipulate.name = "Telekinesis"
	manipulate.toggle_mode = true
	manipulate.text = "控物"
	manipulate.accessibility_name = "魔力控物"
	for button: Button in [manipulate, equip, throw_button, remote_button, transfer, cancel_transfer, discard, shortcut]:
		Face.skin(button)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 19)
	manipulate.custom_minimum_size = Vector2(88,Face.CommandHeight)
	manipulate.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	manipulate.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	manipulate.expand_icon = true
	manipulate.add_theme_constant_override("icon_max_width", 52)
	manipulate.add_theme_font_size_override("font_size", 21)
	manipulate.draw.connect(_draw_control)
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		var skin := manipulate.get_theme_stylebox(state) as StyleBoxFlat
		skin.content_margin_top = 12
		skin.content_margin_bottom = 8
		if state == "normal":
			skin.bg_color = Color("#312b54")
			skin.border_color = Color("#716aa2")
		if state.contains("pressed"): skin.bg_color = Color("#4b447c")
	for button: Button in [caption, equip, throw_button, remote_button, transfer, cancel_transfer, discard]:
		button.custom_minimum_size.y = 56
	equip.add_theme_color_override("font_color", Style.Mint)
	throw_button.add_theme_color_override("font_color", Style.Mint)
	shortcut.add_theme_color_override("font_color", Face.Muted)
	player.body.equipment_changed.connect(_sync_control)
	_sync_control()
	hud.pickup_list.set_drag_forwarding(_drag_row, Callable(), Callable())
	$"../MagicHUD".panel.set_drag_forwarding(_drag_detail, Callable(), Callable())
	item_row.add_child(caption)
	_tray_action(equip, "佩戴")
	equip.pressed.connect(player.equip_garter)
	item_row.add_child(equip)
	_tray_action(throw_button, "投掷")
	throw_button.toggle_mode = true
	throw_button.toggled.connect(func(active):
		throw_button.text = "取消" if active else "投掷"
		_action_hint(throw_button, "取消投掷" if active else "投掷")
	)
	item_row.add_child(throw_button)
	remote_button.name = "UseRemote"
	remote_button.visible = false
	remote_button.add_theme_font_size_override("font_size", 16)
	remote_button.custom_minimum_size.x = 68
	remote_button.add_theme_constant_override("icon_max_width", 32)
	item_row.add_child(remote_button)
	transfer.flat = false
	_tray_action(transfer, "换位")
	_tray_action(cancel_transfer, "取消换位")
	_tray_action(discard, "丢弃")
	transfer.about_to_popup.connect(_offer_transfer)
	transfer.get_popup().visibility_changed.connect(_place_transfer, CONNECT_DEFERRED)
	transfer.get_popup().id_pressed.connect(_choose_destination)
	transfer.get_popup().window_input.connect(_transfer_menu_input)
	item_row.add_child(transfer)
	cancel_transfer.hide()
	cancel_transfer.pressed.connect(player.cancel_transfer)
	item_row.add_child(cancel_transfer)
	add_child(discard_menu)
	discard_menu.add_theme_font_size_override("font_size", 18)
	discard_menu.add_theme_constant_override("v_separation", 12)
	discard_menu.index_pressed.connect(_discard_choice)
	player.discard_choice_requested.connect(_offer_discard)
	discard.pressed.connect(player.discard_selected)
	item_row.add_child(discard)
	add_child(item_row)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.add_theme_constant_override("separation", 4)
	row.add_child(manipulate)
	shortcut.custom_minimum_size.x = 52
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		shortcut.get_theme_stylebox(state).content_margin_top = 48
	shortcut.accessibility_name = "切换道具栏"
	shortcut.draw.connect(_draw_cycle)
	shortcut.gui_input.connect(_slot_input.bind(-1))
	shortcut.pressed.connect(_cycle)
	row.add_child(shortcut)
	var selection := ButtonGroup.new()
	for slot in Inventory.Slot.values():
		var button := Button.new()
		button.button_group = selection
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(64, Face.CommandHeight)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("normal",SlotPlate.new())
		button.add_theme_stylebox_override("hover",SlotPlate.new(false,true))
		button.add_theme_stylebox_override("pressed",SlotPlate.new(true))
		button.add_theme_stylebox_override("hover_pressed",SlotPlate.new(true,true))
		button.add_theme_stylebox_override("disabled",SlotPlate.new(false,false,true))
		button.pressed.connect(_select_slot.bind(slot))
		button.gui_input.connect(_slot_input.bind(slot))
		button.set_drag_forwarding(_begin_drag.bind(button, slot), Callable(), Callable())
		button.draw.connect(_draw_socket.bind(button,slot))
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		button.add_child(icon)
		icon.set_anchors_preset(Control.PRESET_CENTER_TOP)
		icon.offset_left = -26
		icon.offset_right = 26
		icon.offset_bottom = 57
		icons.append(icon)
		row.add_child(button)
		buttons.append(button)
	transfer_bar.mount(buttons[0])
	storage.add_theme_constant_override("separation", StorageGap)
	storage_key.custom_minimum_size.x = 24
	storage_key.mouse_filter = Control.MOUSE_FILTER_PASS
	storage_key.draw.connect(_draw_storage_key)
	storage.add_child(storage_key)
	storage_grid.add_theme_constant_override("separation", StorageGap)
	for line in [pocket_row, thigh_row]:
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		line.add_theme_constant_override("separation", StorageGap)
		storage_grid.add_child(line)
	storage.add_child(storage_grid)
	_build_pager()
	row.add_child(storage)
	# Reserve stable drag targets for every tier, hiding unavailable pockets.
	for slot in range(Inventory.Slot.size(), Inventory.THIGH_START + inventory.thighs.size()):
		var pocket := Button.new()
		pocket.custom_minimum_size = Vector2(56,(Face.CommandHeight - StorageGap)*.5)
		Face.skin(pocket, 2)
		pocket.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pocket.expand_icon = true
		pocket.add_theme_constant_override("icon_max_width", 42)
		empty_plates.append(pocket.get_theme_stylebox("normal"))
		pocket.draw.connect(_draw_storage_slot.bind(pocket, slot))
		if Inventory.is_thigh(slot):
			pocket.pressed.connect(_thigh_pressed.bind(slot))
		else:
			pocket.pressed.connect(_pocket_pressed.bind(slot))
		var line := thigh_row if Inventory.is_thigh(slot) else pocket_row
		line.add_child(pocket)
		pocket.set_drag_forwarding(_begin_drag.bind(pocket, slot), Callable(), Callable())
		pocket.gui_input.connect(_slot_input.bind(slot))
		buttons.append(pocket)
	for cell in buttons:
		var count := Label.new()
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.add_theme_stylebox_override("normal",count_plate)
		count.add_theme_font_size_override("font_size",15)
		count.add_theme_color_override("font_color",Style.Paper)
		cell.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		count.offset_right = -3
		count.offset_top = 3
		counts.append(count)
	player.mana_changed.connect(_sync_pocket_cost.unbind(1))
	player.costs_changed.connect(_costs_changed)
	_sync_pocket_cost()
	inventory.changed.connect(_refresh)
	inventory.received.connect(_reveal_received)
	inventory.swapped.connect(_animate_swap)
	player.body.equipment_changed.connect(_refresh)
	player.posture_changed.connect(_sync_transfer.bind(true).unbind(1))
	device.changed.connect(_show_shortcut)
	_show_shortcut()
	_refresh()

func _build_pager() -> void:
	storage.add_child(_pager)
	_pager.custom_minimum_size.x = 36
	_pager.add_theme_constant_override("separation", 1)
	_pager.add_child(_previous_page)
	_pager.add_child(_page_label)
	_pager.add_child(_next_page)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.add_theme_font_size_override("font_size", 14)
	_page_label.add_theme_color_override("font_color", Style.Mint)
	_pager.mouse_filter = Control.MOUSE_FILTER_STOP
	_pager.mouse_force_pass_scroll_events = false
	_pager.gui_input.connect(_page_wheel)
	for button: Button in [_previous_page, _next_page]:
		var back := button == _previous_page
		Face.skin(button, 1)
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 22)
		button.text = "‹" if back else "›"
		button.accessibility_name = "背包上一页" if back else "背包下一页"
		button.tooltip_text = button.accessibility_name + " · 滚轮或拖动物品时悬停翻页"
		button.mouse_force_pass_scroll_events = false
		button.gui_input.connect(_page_wheel)
		button.pressed.connect(turn_pocket_page.bind(-1 if back else 1))

func _page_wheel(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		turn_pocket_page(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()

func _sync_pages() -> void:
	var paged := inventory.pockets.size() > Inventory.STANDARD_POCKETS and Inventory.BuildMode.allows_panel()
	_pager.visible = paged
	# 给翻页按钮留出宽度，末页也保持原版三格时的总宽度。
	manipulate.custom_minimum_size.x = 80 if paged else 88
	shortcut.custom_minimum_size.x = 44 if paged else 52
	pocket_row.custom_minimum_size.x = 3 * 48 + 2 * StorageGap if paged else 0
	for i in range(Inventory.Slot.size(), buttons.size()):
		buttons[i].custom_minimum_size.x = 48 if paged else 56
	turn_pocket_page(0)

func turn_pocket_page(step: int) -> void:
	var count := inventory.pockets.size()
	var pages := ceili(float(count) / Inventory.STANDARD_POCKETS) if _pager.visible else 1
	_pocket_page = clampi(_pocket_page + step, 0, pages - 1)
	var first := _pocket_page * Inventory.STANDARD_POCKETS
	for i in Inventory.MAX_POCKETS:
		buttons[i + Inventory.Slot.size()].visible = i >= first and i < mini(first + Inventory.STANDARD_POCKETS, count)
	_previous_page.disabled = _pocket_page == 0
	_next_page.disabled = _pocket_page == pages - 1
	_page_label.text = "%d/%d" % [_pocket_page + 1, pages]

func pocket_pager_at(point: Vector2) -> bool:
	return _pager.is_visible_in_tree() and _pager.get_global_rect().has_point(point)

func pocket_arrow_at(point: Vector2) -> int:
	if not _previous_page.disabled and _previous_page.get_global_rect().has_point(point): return -1
	if not _next_page.disabled and _next_page.get_global_rect().has_point(point): return 1
	return 0

func _reveal_received(_item: Inventory.Item, slot: int) -> void:
	var index := slot - Inventory.Slot.size()
	if _pager.visible and index >= 0 and index < inventory.pockets.size():
		turn_pocket_page(floori(float(index) / Inventory.STANDARD_POCKETS) - _pocket_page)

func _draw_tray() -> void:
	if item_row.size.y < 1: return
	item_row.draw_style_box(_tray_skin,Rect2(Vector2.ZERO,item_row.size).grow(6))

func _draw_item_info() -> void:
	var pos := Vector2(62,47)
	caption.draw_string(Face.BodyFont,pos,tr(inventory.slot_label(inventory.selected)),HORIZONTAL_ALIGNMENT_LEFT,40,16,Style.Gold)
	if _wear.is_empty(): return
	var width := caption.size.x - 108
	var digits := Face.BodyFont.get_string_size(_wear,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	var track := Rect2(104,39,width - digits - 8,4)
	if track.size.x > 8:
		Style.wear_marks(caption,track,_shown_item,2)
	caption.draw_string(Face.BodyFont,Vector2(104,47),_wear,HORIZONTAL_ALIGNMENT_RIGHT,width,16,Face.Muted)

func _show_item(slot: int, item: Actor.Item, grade: int) -> void:
	var span := caption.get_theme_font("font").get_string_size(tr(caption.text),HORIZONTAL_ALIGNMENT_LEFT,-1,19).x
	caption.custom_minimum_size.x = clampf(ceilf(span) + 72,198,274)
	_item_icon.texture = preload("res://items/bell_ring.svg") if player.bells.can_hold(slot) else icons[slot].texture
	_item_tile.visible = _item_icon.texture != null
	if _shown_slot == slot and _shown_item == item and _shown_grade == grade: return
	_shown_grade = grade
	_shown_slot = slot
	_shown_item = item
	_item_tile.add_theme_stylebox_override("panel",Style.quality_tile(grade))
	if _swap: _swap.kill()
	caption.modulate.a = 1
	if not caption.visible: return
	# Animate only the artwork. The inspect and drag targets stay in place.
	_swap = create_tween().set_parallel()
	_swap.tween_property(_item_icon,"position:x",3.0,.15).from(7.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_swap.tween_property(caption,"modulate:a",1.0,.15).from(.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _action_hint(button: Button, label: String) -> void:
	button.tooltip_text = label
	button.accessibility_name = label

func _tray_action(button: Button, label: String) -> void:
	_action_hint(button,label)
	button.text = label if button != cancel_transfer else "取消"
	button.custom_minimum_size.x = 60
	if button in [equip,throw_button]: return
	button.add_theme_font_size_override("font_size",18)
	var key := Label.new()
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key.add_theme_font_size_override("font_size",15)
	key.add_theme_color_override("font_color",Face.Muted)
	key.add_theme_stylebox_override("normal", Style.box(Color("#12192b"),Color("#53607b"),3,0,4))
	button.add_child(key)
	action_keys[button] = key
	if button == discard:
		button.add_theme_color_override("font_color",Color("#ffc0b4"))
		var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
		normal.bg_color = Color("#332431")
		normal.border_color = Color("#754658")
		var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
		hover.bg_color = Color("#693442")
		hover.border_color = Color("#ffac99")

func _action_key(button: Button, value: String) -> void:
	var key := action_keys[button]
	key.text = value
	key.visible = not value.is_empty()
	key.size = Vector2(maxf(24,key.get_combined_minimum_size().x),26)
	key.position = Vector2(7,15)
	var inset := key.size.x + 7 if key.visible else 0.0
	button.custom_minimum_size.x = 60 + inset
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		var skin := button.get_theme_stylebox(state) as StyleBoxFlat
		skin.content_margin_left = 5 + inset

func _draw_cycle() -> void:
	var center := Vector2(shortcut.size.x * .5,36)
	var ink := Style.Gold if shortcut.is_hovered() or shortcut.button_pressed else Face.Muted
	for side in [0.0, PI]:
		shortcut.draw_set_transform(center,side)
		shortcut.draw_arc(Vector2.ZERO,13,-2.95,-.32,20,ink,2,true)
		shortcut.draw_polyline(PackedVector2Array([Vector2(6,-6),Vector2(13,-3),Vector2(15,-11)]),ink,2,true)
	shortcut.draw_set_transform(Vector2.ZERO)
	if shortcut.text.is_empty():
		shortcut.draw_string(Face.BodyFont,Vector2(0,84),tr("切换"),HORIZONTAL_ALIGNMENT_CENTER,shortcut.size.x,17,ink)
	else:
		shortcut.draw_line(Vector2(10,93),Vector2(shortcut.size.x-10,93),Color(ink,.36),1)

func _draw_control() -> void:
	var center := Vector2(manipulate.size.x * .5,38)
	if _control_clock > 0 and not manipulate.disabled:
		var fraction := clampf(_control_clock / player.skill_cooldown(Actor.CONTROL_COOLDOWN),0,1)
		Face.cooldown_sweep(manipulate,Rect2(3,4,manipulate.size.x-6,68),fraction)
		Face.countdown(manipulate,center.y,_control_clock)
		return
	if not manipulate.button_pressed:
		if not manipulate.disabled:
			for side in [0.0,PI]:
				manipulate.draw_arc(center,30,side-.72,side+.72,20,Color(Style.Highlight,.48),1.3,true)
		return
	var phase := Time.get_ticks_msec() * .0019
	for side in 2:
		var angle := phase + PI*side
		manipulate.draw_arc(center,30,angle-1.9,angle,24,Color(Style.Highlight,.8),1.5,true)
		Style.spark(manipulate,center+Vector2.from_angle(angle)*30,5,Style.Gold)

func _sync_control() -> void:
	var free := Actor.Access.enabled_for("carried")
	var blind := player.body.blindfold_level > 0 and not free
	manipulate.disabled = blind
	if blind: manipulate.button_pressed = false
	manipulate.icon = Face.symbol_texture(&"eyes_blocked" if blind else &"telekinesis")
	manipulate.tooltip_text = "眼部受限，无法控物" if blind else "魔力控物"
	if free:
		manipulate.tooltip_text = "控物 · 免魔力、无冷却。可拖动随身物品和视野内的物品。"
	_control_clock = 0.0 if free else player.control_left()
	manipulate.queue_redraw()

func _magic_drag(source: Variant, item: Actor.Item, origin: Control) -> Variant:
	if not manipulate.button_pressed or not item or player.locked or player.restraint_controls or get_tree().paused:
		return null
	var drag := ItemDrag.new(player, source, panel_bounds, buttons, item)
	drag.touch = device.using_touch
	hud.add_child(drag)
	if origin:
		origin.set_drag_preview(drag.make_preview())
	else:
		hud.force_drag(item, drag.make_preview())
	return item

func _drag_row(at: Vector2) -> Variant:
	var index: int = hud.pickup_list.get_item_at_position(at, true)
	if index < 0 or index >= hud.listed_pickups.size(): return null
	var pickup = hud.listed_pickups[index]
	return _magic_drag(pickup, pickup.item, hud.pickup_list) if is_instance_valid(pickup) else null

func _drag_detail(_at: Vector2) -> Variant:
	if survey.selected < 0: return null
	var entry: Dictionary = survey.findings[survey.selected]
	if not entry.key is Actor.Item: return null
	return _magic_drag(entry.box if entry.box else survey.pickup_for(entry), entry.key, $"../MagicHUD".panel)

func drag_container_item(_at: Vector2, button: Button, box: Node2D, item: Actor.Item) -> Variant:
	return _magic_drag(box, item, button)

func drag_world_item(screen: Vector2) -> bool:
	if not manipulate.button_pressed or get_viewport().gui_is_dragging(): return false
	var stage = survey.factory
	var world: Vector2 = stage.get_canvas_transform().affine_inverse() * screen
	var index: int = survey.tag_at(screen)
	var pickup = survey.pickup_for(survey.findings[index]) if index >= 0 else null
	if index < 0:
		pickup = stage.nearest_pickup(world, false, true)
	if not pickup or not survey.sight.can_see(pickup.interaction_point(), false, true): return false
	return _magic_drag(pickup, pickup.item, null) != null

func _pocket_pressed(slot: int) -> void:
	if inventory.drag_item(slot):
		_inspect(slot, buttons[slot])
	elif device.using_touch and inventory.item_at(inventory.selected):
		if not player.move_pocket(inventory.selected, slot) and player.mana < Actor.pocket_cost():
			player.action_reported.emit("魔力不足", &"blocked")

func _thigh_pressed(slot: int) -> void:
	if inventory.drag_item(slot):
		player.take_from_thigh(slot)
	else:
		player.move_thigh(inventory.selected,slot)

func _inspect(slot: int, launcher: Button) -> void:
	var item := inventory.drag_item(slot)
	if not item: return
	var locations: Dictionary[Actor.Item, String] = {}
	for i in buttons.size():
		var other := inventory.drag_item(i)
		if other and _pager.visible and i >= Inventory.Slot.size() and i < Inventory.THIGH_START:
			locations[other] = "空间背包 · 第 %d 格" % (i - Inventory.Slot.size() + 1)
		elif other and buttons[i].visible:
			locations[other] = inventory.slot_label(i) if i < Inventory.Slot.size() else ("大腿根" if Inventory.is_thigh(i) else "空间背包")
	examine_requested.emit(item, locations, launcher)

func _begin_drag(_at_position: Vector2, origin: Control, slot: int) -> Variant:
	var source := inventory.selected if slot < 0 else slot
	if player.locked or not inventory.drag_item(source):
		return null
	if manipulate.button_pressed and (not Inventory.is_thigh(source) or Actor.Access.enabled_for("carried")):
		return _magic_drag(source, inventory.drag_item(source), origin)
	var drag := ItemDrag.new(player, source, panel_bounds, buttons)
	drag.touch = device.using_touch
	hud.add_child(drag)
	origin.set_drag_preview(drag.make_preview())
	return drag.item

func _costs_changed() -> void:
	_sync_control()
	_sync_pocket_cost()
	_refresh()
	_show_shortcut()
	storage_key.queue_redraw()

func _sync_pocket_cost() -> void:
	var short := player.mana < Actor.pocket_cost()
	if short == _short_mana: return
	_short_mana = short
	storage_key.queue_redraw()

func _draw_storage_key() -> void:
	var magic := not inventory.pockets.is_empty()
	var thigh := buttons[Inventory.THIGH_START].visible
	var both := magic and thigh
	var h := (storage_key.size.y-StorageGap)*.5 if both else storage_key.size.y
	for leg in [false,true]:
		if not (thigh if leg else magic): continue
		var top := h + StorageGap if leg and both else 0.0
		var mid := Vector2(storage_key.size.x*.5,roundf(top+h*.5))
		var color := Style.Gold if leg else Face.Night.Violet
		storage_key.draw_rect(Rect2(0,top,storage_key.size.x,h),Color(color,.10))
		storage_key.draw_rect(Rect2(0,top,2,h),Color(color,.62))
		if leg:
			storage_key.draw_texture_rect(Gear.texture(Gear.Mark.LEGS),Rect2(mid-Vector2(10,11),Vector2(22,22)),false,color)
		else:
			var cost := Color("#ff978c") if _short_mana else Style.Highlight
			storage_key.draw_polyline(PackedVector2Array([mid+Vector2(-5,6),mid+Vector2(-1,12),mid+Vector2(-5,18),mid+Vector2(-9,12),mid+Vector2(-5,6)]),cost,1.5,true)
			storage_key.draw_string(Face.BodyFont,mid+Vector2(1,18),str(Actor.pocket_cost()),HORIZONTAL_ALIGNMENT_LEFT,13,15,cost)
			mid.y -= 10
			storage_key.draw_arc(mid+Vector2(1,-4),4,PI,TAU,12,color,1.7,true)
			storage_key.draw_polyline(PackedVector2Array([mid+Vector2(-6,-4),mid+Vector2(8,-4),mid+Vector2(9,7),mid+Vector2(-7,7),mid+Vector2(-6,-4)]),color,1.6,true)
			Style.spark(storage_key,mid+Vector2(1,1),4,color)

func _draw_storage_slot(control: Button, slot: int) -> void:
	var item := inventory.drag_item(slot)
	if not item:
		var center := (control.size * .5).round()
		var ink := Color(Face.Muted,.72 if control.is_hovered() else .38)
		control.draw_line(center-Vector2(6,0),center+Vector2(6,0),ink,2)
		control.draw_line(center-Vector2(0,6),center+Vector2(0,6),ink,2)
	elif item.relic == Actor.Item.Relic.ORB and Inventory.is_thigh(slot):
		_draw_orb_charge(control,control.size.y-5)
	elif Style.shows_wear(item):
		var area := Rect2(5, control.size.y - 5, control.size.x - 10, 3)
		Style.wear_marks(control,area,item,1.0)
	if _pager.visible and not Inventory.is_thigh(slot):
		var number := str(slot - Inventory.Slot.size() + 1)
		control.draw_string_outline(Face.BodyFont, Vector2(3,15), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Style.Ink)
		control.draw_string(Face.BodyFont, Vector2(3,15), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.Mint)

func _draw_location(button: Button, slot: int, center: Vector2, small: bool, tint: Color) -> void:
	var scale_factor := 0.62 if small else 1.0
	var ink := Color(tint, .5) if button.disabled else tint
	button.draw_set_transform(center,0,Vector2.ONE * scale_factor)
	match slot:
		Inventory.Slot.MOUTH:
			button.draw_texture_rect(Face.symbol_texture(&"mouth"),Rect2(-22,-22,44,44),false,ink)
		Inventory.Slot.FEET:
			# Footprints keep the storage slot distinct from the adjacent kick action.
			Face.footprints(button, ink)
		_:
			var palm := Face.symbol_texture(&"hands")
			if inventory.hand_capacity == 2:
				var direction := -1.0 if slot == Inventory.Slot.RIGHT_HAND else 1.0
				button.draw_set_transform(center,0,Vector2(direction,1)*scale_factor)
				button.draw_texture_rect(palm,Rect2(-20,-20,40,40),false,ink)
			else:
				for side in [-1,1]:
					button.draw_set_transform(center+Vector2.RIGHT*side*11*scale_factor,0,Vector2(-side,1)*scale_factor)
					button.draw_texture_rect(palm,Rect2(-14,-14,28,28),false,ink)
	button.draw_set_transform(Vector2.ZERO)
	if button.disabled:
		var diagonal := Vector2(16,-16)*scale_factor
		button.draw_line(center-diagonal,center+diagonal,Face.Blocked,7,true)
		button.draw_line(center-diagonal,center+diagonal,Face.Muted,3,true)

func _draw_socket(cell: Button, slot: int) -> void:
	var item := inventory.item_at(slot)
	var filled := item != null or inventory.handle_slot == slot or player.bells.hand == slot
	var point := Vector2(roundf(cell.size.x*.5),35)
	var ink := Style.Gold if cell.button_pressed else Face.Muted
	if not filled:
		_draw_location(cell,slot,point,false,ink)
	var tint := Face.Disabled if cell.disabled else ink
	if item and item.relic == Actor.Item.Relic.ORB:
		_draw_orb_charge(cell,63)
	elif Style.shows_wear(item):
		Style.wear_marks(cell,Rect2(8,61,cell.size.x-16,4),item,1)
	else:
		cell.draw_line(Vector2(9,63),Vector2(cell.size.x-9,63),Color(tint,.16))
	if filled and not device.show_action_names:
		var split := Inventory.is_hand(slot) and inventory.hand_capacity == 2
		var badge := Vector2(point.x-10 if split else point.x,82)
		_draw_location(cell,slot,badge,true,ink)
		if split:
			var side := "左" if slot == Inventory.Slot.LEFT_HAND else "右"
			cell.draw_string(Face.BodyFont,Vector2(point.x+4,89),tr(side),HORIZONTAL_ALIGNMENT_LEFT,-1,18,ink)
	else:
		cell.draw_string(Face.BodyFont,Vector2(0,88),tr(inventory.slot_label(slot)),HORIZONTAL_ALIGNMENT_CENTER,cell.size.x,17,tint)
	if not item: return
	if inventory.handle_slot == slot:
		cell.draw_texture_rect(HandleIcon, Rect2(point.x-11,8,22,8), false)

func _count(slot: int, item: Actor.Item) -> void:
	if item and item.relic == Actor.Item.Relic.ORB and (slot < Inventory.Slot.size() or Inventory.is_thigh(slot)):
		_orb_slot = slot
	var count := counts[slot]
	count.visible = item != null and item.stackable() and item.quantity > 1
	if count.visible:
		count.text = str(item.quantity)
		count.reset_size()
		count.offset_left = -3 - count.size.x
		count.offset_right = -3

# Move the artwork only. A second swap can use the new slot immediately.
func _animate_swap(source: int, destination: int) -> void:
	_flight = create_tween().set_parallel()
	for slot in [destination,source]:
		var icon := icons[slot]
		if not inventory.item_at(slot): continue
		var other := buttons[source if slot == destination else destination]
		var distance := other.position - buttons[slot].position
		var arc := -13.0 if slot == destination else 10.0
		icon.z_index = 1
		_flight.tween_method(_fly.bind(icon,icon.position,distance,arc),0.0,1.0,.22)

func _fly(t: float, icon: TextureRect, base: Vector2, distance: Vector2, arc: float) -> void:
	icon.position = base + distance * (1.0-smoothstep(0,1,t)) + Vector2.DOWN * arc * sin(PI*t)
	if t >= 1: icon.z_index = 0

func _refresh() -> void:
	if discard_menu.visible: discard_menu.hide()
	if _flight and _flight.is_valid():
		_flight.kill()
		_flight = null
		for icon in icons:
			icon.z_index = 0
			icon.offset_left = -26
			icon.offset_right = 26
			icon.offset_bottom = 57
	item_row.queue_redraw()
	var thigh := player.body.thigh_storage_site() != &""
	thigh_row.visible = thigh
	_sync_pages()
	var labels := PackedStringArray(["空间背包 · 存取 %d 魔力" % Actor.pocket_cost()])
	var restricted := player.body.arm_grade > 1 and not Actor.Access.enabled_for("carried")
	if thigh: labels.append("大腿根 · 双手受限" if restricted else "大腿根")
	storage_key.tooltip_text = "\n".join(labels)
	storage_key.queue_redraw()
	_orb_slot = -1
	var held_item := inventory.item_at(inventory.selected)
	equip.visible = held_item != null and held_item.is_garter
	for i in range(Inventory.Slot.size(), buttons.size()):
		var item := inventory.drag_item(i)
		_count(i,item)
		var face := Style.stack_face(item)
		buttons[i].icon = face.icon if face else null
		var plate: StyleBox = quality_plates[face.rarity] if face else empty_plates[i-Inventory.Slot.size()]
		if buttons[i].get_theme_stylebox("normal") != plate:
			buttons[i].add_theme_stylebox_override("normal",plate)
		buttons[i].mouse_default_cursor_shape = Control.CURSOR_DRAG if item else Control.CURSOR_ARROW
		buttons[i].queue_redraw()
		var summary := item.stack_summary() if item else ""
		buttons[i].tooltip_text = "空间背包 · %s · 存取 %d 魔力" % [item.inventory_label() if item else "空栏", Actor.pocket_cost()]
		if Inventory.is_thigh(i):
			buttons[i].visible = thigh
			buttons[i].modulate = Color("#888ca0") if restricted else Color.WHITE
			buttons[i].tooltip_text = "大腿根 · " + (item.inventory_label() + " · 取出" if item else "从手中放入")
			if restricted: buttons[i].tooltip_text = "双手受限"
		elif _pager.visible:
			buttons[i].tooltip_text = "第 %d 格 · " % (i - Inventory.Slot.size() + 1) + buttons[i].tooltip_text
		buttons[i].accessibility_name = buttons[i].tooltip_text
		if summary:
			buttons[i].tooltip_text += "\n" + summary
	for slot in Inventory.Slot.values():
		var enabled := inventory.slot_enabled(slot)
		buttons[slot].visible = slot != Inventory.Slot.RIGHT_HAND or inventory.hand_capacity == 2
		buttons[slot].disabled = not enabled
		var selected: bool = enabled and slot == inventory.selected
		buttons[slot].set_pressed_no_signal(selected)
		var item := inventory.item_at(slot)
		_count(slot,item)
		var held: bool = inventory.handle_slot == slot
		var face := Style.stack_face(item)
		var grade := int(face.rarity) if face else 0
		for state in [&"normal",&"hover",&"pressed",&"hover_pressed",&"disabled"]:
			var plate: SlotPlate = buttons[slot].get_theme_stylebox(state)
			plate.grade = grade
		buttons[slot].queue_redraw()
		var holding_bell: bool = player.bells.hand == slot
		icons[slot].texture = preload("res://items/bell_ring.svg") if holding_bell else (face.icon if face else (HandleIcon if held else null))
		icons[slot].offset_top = 17 if held and item else 6
		var line := item.description() if item else ""
		if held:
			line = "握住把手\n" + line if item else "把手"
		if holding_bell: line = "按住铃铛"
		var location := inventory.slot_label(slot)
		if slot == Inventory.Slot.FEET:
			match inventory.foot_mode:
				Inventory.FootMode.SOLE_BOUND: location += tr(" · 限 1 件，可装入墙缝")
				Inventory.FootMode.TOES_BOUND: location += tr(" · 限 1 件，仅可携带")
		buttons[slot].accessibility_name = location + (" " + item.inventory_label() if item else "")
		buttons[slot].tooltip_text = location + (" · " + line if line else (" · 空栏" if enabled else " · 不可用"))
		if slot == inventory.selected:
			active_line.follow(buttons[slot])
			active_line.visible = selected
			caption.add_theme_color_override("font_color",Style.QualityInk[grade])
			caption.text = item.inventory_label() if item else line
			var wear := Style.shows_wear(item)
			_wear = item.wear_label() if wear else ""
			caption.tooltip_text = caption.text + ("　" + _wear if wear else "")
			caption.queue_redraw()
			var bell_action := player.bells.can_hold(slot)
			if bell_action:
				caption.text = "松开铃铛" if holding_bell else "按住铃铛"
				caption.tooltip_text = caption.text
				caption.add_theme_color_override("font_color",Style.Gold)
			caption.disabled = item == null and not bell_action
			caption.visible = bell_action or not line.is_empty()
			_show_item(slot,item,grade)
			discard.visible = item != null
	var popup := transfer.get_popup()
	if popup.visible:
		for index in popup.item_count:
			if not _offer_matches(index):
				popup.hide()
				break
	_sync_transfer(true)

var _control_clock := 0.0

func _draw_orb_charge(cell: Button, y: float) -> void:
	var from := Vector2(8,y)
	var end := Vector2(cell.size.x-8,y)
	cell.draw_line(from,end,Color(Face.Muted,.28),3)
	if player.orb_ready:
		cell.draw_line(from,end,Style.Gold,3)
		Style.spark(cell,end,5,Style.Gold)
	elif player.orb_clock > 0:
		cell.draw_line(from,from.lerp(end,player.orb_clock/12.0),Style.Mint,3)

func _process(_delta: float) -> void:
	if _orb_slot >= 0:
		var charge := 120 if player.orb_ready else floori(player.orb_clock*10)
		if charge != _orb_step:
			_orb_step = charge
			buttons[_orb_slot].queue_redraw()
	var remaining := 0.0 if Actor.Access.enabled_for("carried") else player.control_left()
	if manipulate.button_pressed or _control_clock != remaining:
		_control_clock = remaining
		manipulate.queue_redraw()

func _physics_process(_delta: float) -> void:
	_sync_transfer()

func show_remote(remote: Remote, now: float) -> void:
	var seconds := remote.cooldown_left(now) if remote else 0
	if remote == _shown_remote and seconds == _remote_seconds and device.using_touch == _remote_touch: return
	_shown_remote = remote
	_remote_seconds = seconds
	_remote_touch = device.using_touch
	remote_button.visible = remote != null
	if not remote: return
	remote_button.disabled = seconds > 0
	remote_button.icon = remote.icon
	remote_button.add_theme_color_override("font_color",Style.QualityInk[remote.rarity])
	_action_hint(remote_button,"使用%s · %s" % [remote.display_name,remote.rarity_label()])
	remote_button.text = "%ds" % seconds if seconds else ("" if _remote_touch else Keys.label(&"use_remote"))
	remote_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if remote_button.text.is_empty() else HORIZONTAL_ALIGNMENT_LEFT

func _sync_transfer(refresh_targets := false) -> void:
	var destination := player.transfer_destination
	var active := destination >= 0
	cancel_transfer.visible = active
	transfer_bar.track(buttons[destination] if active else null,player.transfer_progress)
	# Inventory, equipment and pose changes refresh the choices. Only temporary locks and progress need polling.
	if equip.visible:
		equip.disabled = not player.can_equip_garter()
		equip.tooltip_text = "大腿根已占用" if player.body.is_worn(&"thigh_root") else ("需要用手佩戴" if equip.disabled else "佩戴腿环")
		if player.recovery_stage() < Actor.Recovery.ACTION:
			equip.tooltip_text = player.recovery_block(Actor.Recovery.ACTION)
	var eligible := player.can_start_transfer(inventory.selected)
	if not refresh_targets and eligible == _can_offer:
		return
	_can_offer = eligible
	var slots := player.transfer_targets(inventory.selected) if eligible else 0
	transfer.visible = slots != 0
	var popup := transfer.get_popup()
	if popup.visible and slots != _offered_slots:
		popup.hide()

func _offer_discard(slot: int, stack: Actor.Item) -> void:
	_discard_slot = slot
	discard_menu.clear()
	discard_menu.add_separator("丢弃")
	var mixed := stack.mixed_stack()
	for member in stack.stack_items():
		var label: String = member.display_name if mixed else member.display_name + " ×1"
		discard_menu.add_icon_item(member.icon, label)
		var index := discard_menu.item_count - 1
		discard_menu.set_item_icon_max_width(index, 32)
		discard_menu.set_item_metadata(index, member)
		if not mixed: break
	discard_menu.add_separator()
	discard_menu.add_item("整叠丢弃  ×%d" % stack.quantity)
	discard_menu.reset_size()
	var tray := item_row.get_global_rect()
	discard_menu.popup(Rect2i(Vector2i(tray.end.x, tray.position.y - 8) - discard_menu.size, discard_menu.size))
	discard_menu.set_focused_item(1)

func _discard_choice(index: int) -> void:
	if get_tree().paused or not is_visible_in_tree(): return
	if index < 1 or discard_menu.is_item_separator(index): return
	if inventory.item_at(_discard_slot) != discard_menu.get_item_metadata(1): return
	var whole := index == discard_menu.item_count - 1
	player.discard_slot(_discard_slot, discard_menu.get_item_metadata(index), whole)

func _offer_transfer() -> void:
	_source_slot = inventory.selected
	_source_item = inventory.item_at(_source_slot)
	_offered_slots = player.transfer_targets(_source_slot)
	var popup := transfer.get_popup()
	popup.clear()
	for slot: int in Inventory.Slot.values():
		if (_offered_slots & (1 << slot)) == 0:
			continue
		var item := inventory.item_at(slot)
		var label := item.inventory_label() if item else ""
		popup.add_item(inventory.slot_label(slot) + ("　" + label if item else ""), slot)
		var index := popup.item_count - 1
		popup.set_item_metadata(index, [item, item.quantity if item else 0])
		if item:
			popup.set_item_icon(index, Style.stack_face(item).icon)
			popup.set_item_icon_max_width(index, 36)
			popup.set_item_tooltip(index, label)
	if popup.item_count > 0:
		popup.set_focused_item(0)

func _place_transfer() -> void:
	# MenuButton finalizes the popup size when it opens.
	var popup := transfer.get_popup()
	if not popup.visible or not popup.is_embedded(): return
	var tray := item_row.get_global_rect()
	popup.position = Vector2i(tray.end.x, tray.position.y - 12) - popup.size

func _transfer_menu_input(event: InputEvent) -> void:
	var popup := transfer.get_popup()
	if event.is_action_pressed("transfer_item") and popup.get_focused_item() >= 0:
		var slot := popup.get_item_id(popup.get_focused_item())
		popup.set_input_as_handled()
		popup.hide()
		_choose_destination(slot)
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		popup.set_input_as_handled()
		popup.hide()

func _offer_matches(index: int) -> bool:
	var popup := transfer.get_popup()
	if index < 0 or _source_slot != inventory.selected or _source_item != inventory.item_at(_source_slot):
		return false
	var item := inventory.item_at(popup.get_item_id(index))
	return popup.get_item_metadata(index) == [item, item.quantity if item else 0]

func _choose_destination(slot: int) -> void:
	if _offer_matches(transfer.get_popup().get_item_index(slot)):
		player.transfer_item(_source_slot, slot)

func _show_shortcut() -> void:
	for slot in Inventory.Slot.values(): buttons[slot].queue_redraw()
	_remote_seconds = -1
	shortcut.tooltip_text = "切换道具栏"
	if not device.using_gamepad and not device.using_touch:
		var modifier := "Ctrl" if Keys.bindings[&"cycle_item_slot"] == KEY_SHIFT else "Shift"
		shortcut.tooltip_text = "{key} 下一个 · {mod} + {key} 上一个\n滚轮切换 · 右键查看道具".format({"key":Keys.label(&"cycle_item_slot"), "mod":modifier})
		shortcut.tooltip_text += "\nCtrl + 单击存取背包 · %d 魔力" % Actor.pocket_cost()
	shortcut.text = "" if device.using_touch else ("LB" if device.using_gamepad else Keys.label(&"cycle_item_slot"))
	var transfer_key := "" if device.using_touch else ("A" if device.using_gamepad else Keys.label(&"transfer_item"))
	_action_key(transfer,transfer_key)
	_action_key(cancel_transfer,transfer_key)
	_action_key(discard,"" if device.using_touch else ("R3" if device.using_gamepad else Keys.label(&"discard_item")))

func _cycle(direction := 1) -> void:
	if not player.locked and not get_viewport().gui_is_dragging():
		inventory.select_next(direction)

func _slot_input(event: InputEvent, slot: int) -> void:
	if not event is InputEventMouseButton or not event.pressed or get_viewport().gui_is_dragging(): return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if _pager.visible and slot >= Inventory.Slot.size() and slot < Inventory.THIGH_START:
			_page_wheel(event)
			return
		_cycle(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()
		return
	if slot < 0 or not inventory.drag_item(slot): return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		_inspect(slot, buttons[slot])
	elif event.button_index == MOUSE_BUTTON_LEFT and event.ctrl_pressed and not Inventory.is_thigh(slot):
		accept_event()
		_quick_pocket(slot)

func _quick_pocket(source: int) -> void:
	if player.recovery_stage() < Actor.Recovery.ACTION:
		player.action_reported.emit(player.recovery_block(Actor.Recovery.ACTION), &"blocked")
		return
	if not player.can_access_pocket():
		player.action_reported.emit("魔力不足" if player.mana < Actor.pocket_cost() else "当前无法存取", &"blocked")
		return
	var storing := source < Inventory.Slot.size()
	var targets := range(Inventory.Slot.size(), Inventory.Slot.size() + inventory.pockets.size()) if storing else [inventory.selected] + Actor.PICKUP_ORDER
	var destination := -1
	for slot: int in targets:
		if not player.can_move_pocket(source, slot): continue
		# Prefer merging a stack over occupying a second slot.
		if inventory.drag_item(slot):
			destination = slot
			break
		if destination < 0: destination = slot
	if destination < 0:
		var reason := "无可用道具栏"
		if storing:
			if source == inventory.handle_slot: reason = "先松开把手"
			elif not inventory.slot_enabled(source): reason = "道具栏不可用"
			else: reason = "空间背包已满"
		player.action_reported.emit(reason, &"blocked")
	elif player.move_pocket(source, destination):
		if storing: _reveal_received(inventory.drag_item(destination), destination)
		else: inventory.select(destination)

func _select_slot(slot: int) -> void:
	if player.locked:
		_refresh()
	elif slot == inventory.selected:
		_inspect(slot, buttons[slot])
	else:
		inventory.select(slot)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("transfer_item"):
		if player.transfer_destination >= 0:
			player.cancel_transfer()
		else:
			_sync_transfer()
			if not transfer.visible:
				return
			transfer.show_popup()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("discard_item") and discard.visible:
		player.discard_selected()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("cycle_item_slot"):
		var previous: bool = event is InputEventKey and (event.ctrl_pressed if Keys.code_of(event) == KEY_SHIFT else event.shift_pressed)
		_cycle(-1 if previous else 1)
		get_viewport().set_input_as_handled()
