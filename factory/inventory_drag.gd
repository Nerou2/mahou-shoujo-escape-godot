extends Control

const Actor := preload("res://player/player.gd")
const WallCrevice := preload("res://factory/wall_crevice.gd")
const INVALID := -1
const GROUND := -2
const Style := preload("res://factory/interface_finish.gd")
const TARGET_COLOR := Color("#9fe3cc")
const WARNING := Color("#ffb9a4")
const SLOTS := Actor.Inventory.Slot
const PREVIEW_OFFSET := Vector2(0, -33)
const PREVIEW_SIZE := Vector2(38, 38)

var actor: Actor
var source: Variant
var magic := false
var hover_rect := Rect2()
var item: Actor.Item
var panel: Control
var slots: Array[Button]
var hover_target := INVALID
var hover_valid := false
var drop_label := Label.new()
var touch := false
var touch_at := Vector2.INF
var icon: TextureRect
var _preview_slot := INVALID
var _page_step := 0
var _page_wait := 0.0

func _init(player: Actor, slot: Variant, bounds: Control, buttons: Array[Button], controlled: Actor.Item = null) -> void:
	actor = player
	source = slot
	magic = controlled != null
	item = controlled if magic else actor.inventory.drag_item(slot)
	panel = bounds
	slots = buttons

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_window().focus_exited.connect(_cancel)

func make_preview() -> Control:
	var preview := Control.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = Style.stack_face(item).icon
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = PREVIEW_SIZE
	icon.position = PREVIEW_OFFSET - icon.size * 0.5
	preview.add_child(icon)
	add_child(drop_label)
	drop_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drop_label.add_theme_font_size_override("font_size", 16)
	drop_label.add_theme_stylebox_override("normal", Style.box(Style.Midnight, Style.Edge, 10, 4))
	drop_label.hide()
	return preview

func _slot_at(point: Vector2) -> int:
	var slot := INVALID
	var left := INVALID
	var right := INVALID
	var gap := 6.0 if touch else 3.0
	for i in slots.size():
		if not slots[i].is_visible_in_tree(): continue
		var rect := slots[i].get_global_rect()
		if rect.has_point(point):
			slot = i
			break
		# Split horizontal gutters between the neighboring slots. Do not reach
		# vertically into the discard button or the other row.
		if point.y >= rect.position.y and point.y < rect.end.y:
			if point.x >= rect.end.x and point.x - rect.end.x <= gap * 2.0: left = i
			if point.x < rect.position.x and rect.position.x - point.x <= gap * 2.0: right = i
	if slot == INVALID and left >= 0 and right >= 0:
		var midpoint := (slots[left].get_global_rect().end.x + slots[right].get_global_rect().position.x) * 0.5
		slot = left if point.x < midpoint else right
	# A raised touch preview can overlap the pockets while the finger is on
	# the row below. Direct hits win except for thighs, which reject telekinesis.
	if not touch or not source is int or source >= SLOTS.size(): return slot
	if slot != INVALID and (Actor.Access.enabled_for("carried") or not (magic and Actor.Inventory.is_thigh(slot))): return slot
	var preview := Rect2(point + PREVIEW_OFFSET - PREVIEW_SIZE * 0.5, PREVIEW_SIZE)
	var best_area := PREVIEW_SIZE.x * PREVIEW_SIZE.y * 0.1
	for i in range(SLOTS.size(), Actor.Inventory.THIGH_START):
		if not slots[i].is_visible_in_tree(): continue
		var area := slots[i].get_global_rect().intersection(preview).get_area()
		if area > best_area and actor.can_move_pocket(source, i):
			slot = i
			best_area = area
	return slot

func _align_preview(point: Vector2, slot: int) -> void:
	_preview_slot = slot
	if not touch or not icon: return
	var offset := PREVIEW_OFFSET
	if slot >= 0 and (not source is int or slot != source):
		offset = slots[slot].get_global_rect().get_center() - point
	icon.position = offset - icon.size * 0.5

func _on_ground(point: Vector2) -> bool:
	# This full-screen drag layer receives drops over the HUD as well as the map.
	var hud = get_parent()
	if not hud._prompt_bounds().has_point(point): return false
	if panel.get_global_rect().has_point(point): return false
	var tray: Control = hud.console.bag.item_row
	if tray.is_visible_in_tree() and tray.size.y > 0 and tray.get_global_rect().grow(6).has_point(point): return false
	for control: Control in [hud.console.poses, hud.console.spell_dock, hud.door_prompt, hud.nudge_prompt, hud.pickup_list, hud.info_panel,
			hud.get_node("MagicHUD").panel, hud.event_log.list, hud.factory.get("minimap"), hud.factory.get("mission"),
			hud.factory.get("contents_panel")]:
		if control and control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			return false
	return true

func _destination(point: Vector2, data: Variant, slot: int) -> int:
	if data != item or actor.inventory.drag_item(source) != item or actor.locked or get_tree().paused:
		return INVALID
	if actor.recovery_stage() < Actor.Recovery.ACTION: return INVALID
	if slot >= 0:
		if Actor.Inventory.is_thigh(slot) or Actor.Inventory.is_thigh(source):
			return slot if actor.can_move_thigh(source,slot) else INVALID
		if maxi(slot, source) >= SLOTS.size():
			return slot if actor.can_move_pocket(source, slot) else INVALID
		return slot if actor.transfer_targets(source) & (1 << slot) else INVALID
	return GROUND if (source < SLOTS.size() or Actor.Access.enabled_for("carried")) and _on_ground(point) else INVALID

func _hint(at: Vector2, text: String, tint: Color) -> void:
	drop_label.visible = not text.is_empty()
	if not drop_label.visible: return
	if drop_label.text != text:
		drop_label.text = text
		drop_label.reset_size()
	if drop_label.get_theme_color("font_color") != tint:
		drop_label.add_theme_color_override("font_color", tint)
	var pos := at - Vector2(drop_label.size.x * 0.5, 60 + drop_label.size.y)
	if _preview_slot >= 0:
		var inverse := get_global_transform().affine_inverse()
		var center := inverse * slots[_preview_slot].get_global_rect().get_center()
		var top := inverse * slots[0].get_global_rect().position
		pos.x = center.x - drop_label.size.x * 0.5
		pos.y = minf(pos.y, top.y - 8 - drop_label.size.y)
	if pos.y < 6: pos.y = at.y + 24
	pos.x = clampf(pos.x, 6, size.x - drop_label.size.x - 6)
	drop_label.position = pos.round()

func _action(slot: int, target: int) -> String:
	if target == GROUND: return "丢弃"
	if slot == INVALID or slot == source: return ""
	if mini(source, slot) >= SLOTS.size():
		if target == INVALID: return "无法放入"
		return "放入大腿根" if Actor.Inventory.is_thigh(slot) else "存入背包"
	if Actor.Inventory.is_thigh(slot) or Actor.Inventory.is_thigh(source):
		if target == INVALID:
			var reason := actor.thigh_move_block(source, slot)
			return reason if not reason.is_empty() else "暂时无法存取"
		return "放入大腿根" if Actor.Inventory.is_thigh(slot) else "取到" + actor.inventory.slot_label(slot)
	if target == INVALID:
		if maxi(source, slot) >= SLOTS.size() and actor.mana < Actor.pocket_cost(): return "魔力不足"
		return "无法放入"
	if slot >= SLOTS.size(): return "存入背包 · %d 魔力" % Actor.pocket_cost()
	var place := actor.inventory.slot_label(slot)
	if source >= SLOTS.size(): return "取到%s · %d 魔力" % [place, Actor.pocket_cost()]
	var other := actor.inventory.item_at(slot)
	if not other: return "移到" + place
	if Actor.Inventory.can_stack(other, item): return "合并到" + place
	return "交换 · " + other.inventory_label()

func _magic_destination(at: Vector2) -> Variant:
	var hud = get_parent()
	var sheet = hud.get_node("BodyInspector")
	var screen := get_global_transform() * at
	var slot := _slot_at(screen)
	_align_preview(screen, slot)
	if slot >= 0:
		hover_rect = slots[slot].get_global_rect()
		return slot
	if hud.console.gear_surface.is_visible_in_tree() and hud.console.gear_surface.get_global_rect().has_point(screen):
		hover_rect = hud.console.gear_surface.get_global_rect()
		return sheet.selected
	if hud.console.worn_grid.is_visible_in_tree() and hud.console.worn_grid.get_global_rect().has_point(screen):
		for point: StringName in hud.console.worn_slots:
			var button: Button = hud.console.quick_slots[point]
			if button.is_visible_in_tree() and button.get_global_rect().has_point(screen):
				hover_rect = button.get_global_rect()
				return point
	if source is int or Actor.Access.enabled_for("carried"):
		var survey = hud.factory.perception
		var detail = hud.get_node("MagicHUD").panel
		if detail.visible and detail.get_global_rect().has_point(screen) and survey.selected >= 0:
			var key = survey.findings[survey.selected].key
			if key is WallCrevice:
				hover_rect = detail.get_global_rect()
				return key
		var world: Vector2 = hud.factory.get_canvas_transform().affine_inverse() * screen
		for site in hud.factory.crevices:
			if site.contains_pointer(world):
				hover_rect = hud.factory.get_canvas_transform() * site.survey_bounds()
				return site
	return null

func _process(delta: float) -> void:
	if _page_step == 0 or not get_viewport().gui_is_dragging(): return
	_page_wait -= delta
	if _page_wait > 0.0: return
	get_parent().console.bag.turn_pocket_page(_page_step)
	_page_wait = 0.85
	queue_redraw()

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if touch_at.is_finite(): at_position = touch_at
	var point := get_global_transform() * at_position
	var bar = get_parent().console.bag
	if bar.pocket_pager_at(point):
		var step: int = bar.pocket_arrow_at(point)
		if _page_step != step: _page_wait = 0.5
		_page_step = step
		hover_target = INVALID
		hover_rect = Rect2()
		_align_preview(point, INVALID)
		_hint(at_position, "悬停翻页" if step else "", TARGET_COLOR)
		queue_redraw()
		return false
	_page_step = 0
	var direct := not magic and Actor.Access.enabled_for("carried")
	var dest: Variant = _magic_destination(at_position) if direct else null
	var install: bool = dest is WallCrevice and bar.manipulate.button_pressed
	if direct and not dest is StringName and not install: hover_rect = Rect2()
	if magic or dest is StringName or install:
		if data != item or get_tree().paused: return false
		var previous := hover_rect
		hover_rect = Rect2()
		var destination: Variant = dest if direct else _magic_destination(at_position)
		var offer: Dictionary = actor.escape.telekinesis.offer(source, item, destination) if destination != null else {}
		var valid: bool = not offer.is_empty() and offer.reason.is_empty()
		if not valid: hover_rect = Rect2()
		if previous != hover_rect: queue_redraw()
		_hint(at_position, offer.label if valid else offer.get("reason", item.inventory_label()), Style.Highlight if valid or offer.is_empty() else WARNING)
		return valid
	var slot := _slot_at(point)
	_align_preview(point, slot)
	var target := _destination(point, data, slot)
	var valid := target != INVALID
	var highlight := slot if slot != source else INVALID
	if hover_target != highlight or hover_valid != valid:
		hover_target = highlight
		hover_valid = valid
		queue_redraw()
	_hint(at_position, _action(slot, target), WARNING if target < 0 else TARGET_COLOR)
	return valid

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if touch_at.is_finite(): at_position = touch_at
	if get_parent().console.bag.pocket_pager_at(get_global_transform() * at_position): return
	if not magic and Actor.Access.enabled_for("carried") and data == item and not get_tree().paused:
		var destination: Variant = _magic_destination(at_position)
		if destination is StringName or (destination is WallCrevice and get_parent().console.bag.manipulate.button_pressed):
			actor.escape.telekinesis.use(source, item, destination)
			return
	if magic:
		if data == item and not get_tree().paused:
			actor.escape.telekinesis.use(source, item, _magic_destination(at_position))
		return
	var point := get_global_transform() * at_position
	var target := _destination(point, data, _slot_at(point))
	if target == GROUND:
		actor.discard_slot(source)
	elif target >= 0 and (Actor.Inventory.is_thigh(source) or Actor.Inventory.is_thigh(target)):
		actor.move_thigh(source,target)
	elif target >= 0 and maxi(source, target) >= SLOTS.size():
		actor.move_pocket(source, target)
	elif target >= 0:
		actor.transfer_item(source, target)

func _draw() -> void:
	if hover_rect.has_area():
		draw_rect(get_global_transform().affine_inverse() * hover_rect.grow(-2), Color("#c8bbff"), false, 2)
	elif not magic:
		var inverse := get_global_transform().affine_inverse()
		if slots[source].is_visible_in_tree():
			var origin := inverse * slots[source].get_global_rect()
			draw_rect(origin.grow(-2), Color(Style.Ink, 0.42))
		if hover_target >= 0 and slots[hover_target].is_visible_in_tree():
			var bounds := inverse * slots[hover_target].get_global_rect().grow(-2)
			var tint := TARGET_COLOR if hover_valid else WARNING
			draw_rect(bounds, Color(tint, 0.16))
			draw_rect(bounds, tint, false, 2)

func _input(event: InputEvent) -> void:
	# Godot may query the desktop cursor for drops even when a finger owns the drag.
	if touch and event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		touch_at = get_global_transform().affine_inverse() * event.position
	if visible and (event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		get_viewport().set_input_as_handled()
		_cancel()

func _cancel() -> void:
	if visible and get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		hide()
		queue_free()
	elif what == NOTIFICATION_PAUSED:
		_cancel()
