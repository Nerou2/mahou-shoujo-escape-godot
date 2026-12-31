extends Control

const Actor := preload("res://player/player.gd")
const WallCrevice := preload("res://factory/wall_crevice.gd")
const Ground := preload("res://factory/ground_pickup.gd")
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
var pressed_at := Vector2.INF
var _landing := Vector2.INF
var icon: TextureRect
var _preview_slot := INVALID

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
	if slot != INVALID and not (magic and Actor.Inventory.is_thigh(slot)): return slot
	var preview := Rect2(point + PREVIEW_OFFSET - PREVIEW_SIZE * 0.5, PREVIEW_SIZE)
	var best_area := PREVIEW_SIZE.x * PREVIEW_SIZE.y * 0.1
	for i in range(SLOTS.size(), Actor.Inventory.THIGH_START):
		if not slots[i].is_visible_in_tree(): continue
		var area := slots[i].get_global_rect().intersection(preview).get_area()
		if area > best_area and actor.can_move_pocket(source, i, false):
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
			hud.get_node("MagicHUD").panel, hud.event_log.list, hud.stage.get("minimap"), hud.stage.get("mission"),
			hud.stage.get("contents_panel")]:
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
	return GROUND if source < SLOTS.size() and _on_ground(point) else INVALID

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
	if Actor.Inventory.is_thigh(slot) or Actor.Inventory.is_thigh(source):
		if target == INVALID:
			var reason := actor.thigh_move_block(source, slot)
			return reason if not reason.is_empty() else "暂时无法存取"
		if actor.inventory.drag_item(slot):
			return "合并到大腿根" if Actor.Inventory.is_thigh(slot) else tr("合并到%s") % tr(actor.inventory.slot_label(slot))
		return "放入大腿根" if Actor.Inventory.is_thigh(slot) else tr("取到%s") % tr(actor.inventory.slot_label(slot))
	if target == INVALID:
		if maxi(source, slot) >= SLOTS.size() and actor.mana < Actor.POCKET_COST: return "魔力不足"
		return "无法放入"
	if maxi(source,slot) >= SLOTS.size():
		return tr("%s · %d 魔力") % [tr(actor.inventory.pocket_action(source,slot)),Actor.POCKET_COST]
	var place := tr(actor.inventory.slot_label(slot))
	var other := actor.inventory.item_at(slot)
	if not other: return tr("移到%s") % place
	if Actor.Inventory.can_stack(other, item): return tr("合并到%s") % place
	return tr("交换 · %s") % other.inventory_label()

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
	if actor.body.at_home:
		if not source is int or not _on_ground(screen): return null
		var rack = hud.stage.control_site(screen, true)
		if rack: hover_rect = hud.stage.get_canvas_transform() * Rect2(rack.global_position - Vector2(5,2), Vector2(10,14))
		return rack
	if source is int:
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
	elif is_instance_valid(source) and source is Ground and _on_ground(screen):
		# World icons and their floating tags start a forced drag on press.
		if pressed_at.is_finite() and screen.distance_to(pressed_at) < (10.0 if touch else 5.0):
			return null
		return hud.factory.get_canvas_transform().affine_inverse() * screen
	return null

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if touch_at.is_finite(): at_position = touch_at
	if magic:
		if data != item or get_tree().paused: return false
		var previous := hover_rect
		hover_rect = Rect2()
		var destination: Variant = _magic_destination(at_position)
		var offer: Dictionary = actor.escape.telekinesis.offer(source, item, destination) if destination != null else {}
		var valid: bool = not offer.is_empty() and offer.reason.is_empty()
		if not valid: hover_rect = Rect2()
		var landing := at_position if destination is Vector2 and not offer.is_empty() else Vector2.INF
		# The camera may move the start of the trail under a stationary pointer.
		if previous != hover_rect or _landing != landing or landing.is_finite(): queue_redraw()
		_landing = landing
		hover_valid = valid
		_hint(at_position, offer.label if valid else offer.get("reason", item.inventory_label()), Style.Highlight if valid or offer.is_empty() else WARNING)
		return valid
	var point := get_global_transform() * at_position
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
	if magic:
		if data == item and not get_tree().paused:
			actor.escape.telekinesis.use(source, item, _magic_destination(at_position))
		return
	var point := get_global_transform() * at_position
	var target := _destination(point, data, _slot_at(point))
	if target == GROUND:
		var screen := get_global_transform_with_canvas() * at_position
		var world := actor.get_canvas_transform().affine_inverse() * screen
		actor.discard_slot(source, null, false, actor.global_position.direction_to(world))
	elif target >= 0 and (Actor.Inventory.is_thigh(source) or Actor.Inventory.is_thigh(target)):
		actor.move_thigh(source,target)
	elif target >= 0 and maxi(source, target) >= SLOTS.size():
		actor.move_pocket(source, target)
	elif target >= 0:
		actor.transfer_item(source, target)

func _draw() -> void:
	if magic and _landing.is_finite() and is_instance_valid(source):
		var tint := TARGET_COLOR if hover_valid else WARNING
		var start := get_global_transform().affine_inverse() * (source as Ground).get_global_transform_with_canvas().origin
		draw_dashed_line(start, _landing, Color(tint, 0.65), 1.5, 6.0, true, true)
		draw_circle(_landing, 11, Style.Midnight)
		draw_arc(_landing, 11, 0.0, TAU, 30, tint, 2.0, true)
		if hover_valid:
			draw_circle(_landing, 3.5, tint)
		else:
			for side in [-1, 1]:
				var delta := Vector2(4, 4 * side)
				draw_line(_landing - delta, _landing + delta, tint, 2.0, true)
	elif magic and hover_rect.has_area():
		draw_rect(get_global_transform().affine_inverse() * hover_rect.grow(-2), Color("#c8bbff"), false, 2)
	elif not magic:
		var inverse := get_global_transform().affine_inverse()
		var origin := inverse * slots[source].get_global_rect()
		draw_rect(origin.grow(-2), Color(Style.Ink, 0.42))
		if hover_target >= 0:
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
