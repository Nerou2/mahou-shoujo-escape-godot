extends SceneTree

const Save := preload("res://factory/save_slots.gd")
const Binding := preload("res://player/restraint.gd")
const Gear := preload("res://factory/gear_marks.gd")
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("HUD: " + label)

func settle() -> void:
	for frame in 5:
		await process_frame

func tap(control: Control) -> void:
	var at := root.get_final_transform() * control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	await settle()

func point_at(at: Vector2, touch := false) -> void:
	var event := InputEventMouseMotion.new()
	event.device = InputEvent.DEVICE_ID_EMULATION if touch else 0
	event.position = at
	event.global_position = at
	event.relative = Vector2.RIGHT
	root.push_input(event, true)

func check_hover(panel, button: Button) -> void:
	point_at(button.get_global_rect().get_center())
	check(not panel.preview.visible, "brief pass does not open a preview")
	await create_timer(.25).timeout
	await settle()
	var preview = panel.preview
	check(preview.is_visible_in_tree() and preview.source == button and preview.heading.text == button.accessibility_name, "hover identifies " + button.accessibility_name)
	check(root.get_visible_rect().encloses(preview.get_global_rect()) and not preview.get_global_rect().intersects(button.get_parent().get_global_rect()), "preview clears action grid")
	check(root.gui_get_hovered_control() == button, "preview leaves button interactive")

func check_bar_icons(magic) -> void:
	for spell in magic.buttons:
		var info = magic.readouts[spell]
		var button: Button = magic.buttons[spell]
		var bounds := Rect2(Vector2.ZERO, button.size)
		check(not info.title.visible and not info.odds.visible and button.icon != null and button.accessibility_name == spell.resource_name, "named desktop glyph " + spell.resource_name)
		check(bounds.encloses(info.parts_box) and info.parts_box.has_area() and info.cost.is_visible_in_tree() and info.cost.text == str(spell.mana_cost).trim_suffix(".0"), "visible desktop marks " + spell.resource_name)
		check(bounds.encloses(info.key_box) and info.key_box.end.x < info.jewel.x - 6, "keycap clears mana symbol " + spell.resource_name)
		check(not info.parts_box.intersects(info.cost.get_rect()), "desktop method clears cost")
		if info.clock.visible:
			check(not info.clock.get_rect().intersects(info.parts_box), "timer clears casting method " + spell.resource_name)

func touch_layout(panel) -> void:
	point_at(Vector2(3,3), true)
	await settle()
	check(not panel.preview.visible and panel.spells.device.show_action_names, "touch dismisses hover and restores labels")

func check_rail(panel) -> void:
	var rail: Rect2 = panel.status_rail.get_global_rect()
	check(rail.end.x <= panel.portrait.global_position.x and rail.position.y > panel.tab.get_global_rect().end.y,"rail clears portrait and toggle")
	check(rail.end.y < panel.spells.context.global_position.y - 150,"rail clears messages and actions")
	var seen: Array[Rect2] = []
	for button in panel.sheet.effects.buttons:
		if not button.is_visible_in_tree(): continue
		var box: Rect2 = button.get_global_rect()
		check(rail.encloses(box) and box.size.x >= 32,"readable icon inside rail")
		if seen.size() == 1: check(seen[0].position.x == box.position.x and seen[0].end.y < box.position.y,"top to bottom")
		for other in seen: check(not other.intersects(box),"icons do not overlap")
		seen.append(box)
	check(seen.size() == panel.sheet.effects.effect_count and not seen.is_empty(),"all effects in rail")

func check_drawer(panel) -> void:
	await tap(panel.auto_fold)
	var box: Rect2 = panel.portrait.get_global_rect()
	var width: float = panel.dock.size.x
	check(panel.auto_fold.button_pressed and not panel.drawer.visible and panel.portrait.is_visible_in_tree(),"auto keeps portrait")
	point_at(panel.auto_fold.get_global_rect().get_center())
	await settle()
	check(not panel.drawer.visible and box.encloses(panel.auto_fold.get_global_rect()),"switch reachable inside portrait without triggering hover")
	var strip = panel.sheet.effects
	check(panel.status_rail.is_visible_in_tree() and strip.is_visible_in_tree(),"folded status icons always visible")
	check_rail(panel)
	for icon in strip.buttons:
		if not icon.visible: continue
		await tap(icon)
		check(strip.caption.is_visible_in_tree() and not paused and panel.portrait.get_global_rect()==box,"touch reads effect in place")
		break
	var feed = panel.hud.action_feed
	feed.post_speech("呼……",panel.portrait,0,4.0)
	for frame in 16: await process_frame
	var card = feed.lines[0]
	var message_gap: float = box.position.x - card.get_global_rect().end.x
	var log_gap: float = box.position.x - panel.hud.event_log.list.get_global_rect().end.x
	point_at(box.get_center())
	var moving := false
	for frame in 16:
		await process_frame
		var edge: float = panel.portrait.global_position.x
		if edge < box.position.x and edge > box.position.x-panel.Playfield.INSPECTOR: moving = true
		check(absf(edge-card.get_global_rect().end.x-message_gap)<1.1,"speech follows portrait during slide")
		check(absf(edge-panel.hud.event_log.list.get_global_rect().end.x-log_gap)<1.1,"event feed follows portrait during slide")
	var opened: Rect2 = panel.portrait.get_global_rect()
	check(moving and panel.drawer.visible and absf(opened.end.x-panel.anatomy.global_position.x)<1 and panel.anatomy.get_global_rect().end.x == panel.size.x,"portrait slides left, equipment occupies right edge")
	check(not panel.status_rail.visible and strip.get_parent()==panel.anatomy_list,"restore statuses in open drawer")
	check(opened.encloses(panel.auto_fold.get_global_rect()),"switch travels with portrait")
	point_at(panel.anatomy.get_global_rect().get_center())
	for frame in 32: await process_frame
	check(panel.drawer.visible,"drawer stays open over equipment")
	point_at(Vector2(320,300))
	for frame in 36: await process_frame
	check(not panel.drawer.visible and panel.portrait.get_global_rect()==box,"moving away restores portrait")
	check(absf(box.position.x-card.get_global_rect().end.x-message_gap)<1.1,"speech follows retraction")
	feed.clear_messages()
	await tap(panel.portrait)
	for frame in 16: await process_frame
	check(panel.drawer.visible and not paused and panel.portrait.get_global_rect()==opened and panel.dock.size.x==width,"touch opens drawer without reframing")
	await tap(panel.auto_fold)
	check(not panel.fold.button_pressed and panel.drawer.visible,"restore manual sidebar")

func check_layout(stage, panel, extent: Vector2i) -> void:
	root.content_scale_size = extent
	await settle()
	var screen := root.get_visible_rect()
	check(screen.size.is_equal_approx(Vector2(extent)), "logical viewport")
	var poses = panel.poses
	var bag = panel.bag
	var spells = panel.spells.actions
	var left := 0.0
	for block: Control in [poses, spells, panel.moves, bag]:
		var rect := block.get_global_rect()
		check(rect.position.x >= left and screen.encloses(rect), "distinct command block " + block.name)
		left = rect.end.x
	for pose: Button in poses.buttons.values():
		check(pose.size.x >= 120 and pose.size.y >= 54, "pose button " + pose.text)
		check(not pose.accessibility_name.is_empty() and pose.tooltip_text == pose.accessibility_name, "posture icon has name and hint")
	check(stage.minimap.get_global_rect().end.y < poses.global_position.y, "map clears raised poses")
	check(poses.buttons[stage.player.Posture.SITTING].global_position.y >= poses.buttons[stage.player.Posture.STANDING].get_global_rect().end.y, "poses in two rows")
	check(panel.moves.punch.size.y >= 100 and bag.manipulate.size.y >= 100 and bag.manipulate.size.x >= 80, "full-height attack and control")
	for slot in bag.Inventory.Slot.values():
		var button: Button = bag.buttons[slot]
		if button.visible:
			check(button.size.y >= 100 and button.size.x >= 64 and bag.panel_bounds.get_global_rect().encloses(button.get_global_rect()), "inventory slot " + str(slot))
			check(button.accessibility_name.begins_with(bag.inventory.slot_label(slot)) and button.tooltip_text.begins_with(bag.inventory.slot_label(slot)), "slot icon identifies location " + str(slot))
	check(panel.shift_home.get_parent() == panel.top_bar and panel.top_bar.size.x == screen.size.x,"unified top bar")
	check(panel.tab.get_global_rect().end.x <= panel.portrait.global_position.x and panel.tab.position.y >= panel.top_bar.size.y,"fold outside portrait")
	check(not panel.anatomy.get_global_rect().intersects(panel.portrait.get_global_rect()), "portrait clears inspector")
	check(panel.portrait.get_global_rect().position.y >= panel.map_header.size.y - .01 and panel.portrait.get_global_rect().end.y <= panel.dock.position.y + .01, "portrait clears both bars")
	# Preserve the pre-redesign portrait size, including its separate flip control.
	var height := minf(extent.y - 171, (extent.x - roundf(extent.x*.65)) * .42 / .30)
	var flip := 40.0 if panel.portrait_flip.visible else 0.0
	var expected := Vector2(height * .30, minf(height, extent.y - 171 - flip))
	check(panel.portrait.size.distance_to(expected) < .05, "original portrait frame")
	for meter in [panel.endurance, panel.mana, panel.pleasure, panel.fall]:
		check(meter.tooltip_text == meter.caption and not meter.accessibility_description.is_empty(), "meter hint " + meter.caption)
	var slider: HSlider = panel.mana.limit
	var old_limit: float = stage.player.mana_refill_limit
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = slider.get_global_rect().get_center()
		click.pressed = down
		root.push_input(click, true)
	await settle()
	check(absf(stage.player.mana_refill_limit - slider.max_value * .5) <= 1.0, "mana marker tracks click on compact rail")
	stage.player.set_mana_refill_limit(old_limit)
	var magic = panel.spells
	magic.cast.grab_focus()
	await settle()
	check(panel.preview.is_visible_in_tree() and panel.preview.heading.text == magic.cast.accessibility_name, "focus reveals spell name")
	check(screen.encloses(panel.preview.get_global_rect()) and panel.preview.get_global_rect().end.y <= panel.dock.global_position.y, "focus hint clears dock")
	magic.cast.release_focus()
	await settle()
	check(not panel.preview.visible, "focus hint clears on release")
	check_bar_icons(magic)
	var before: float = panel.dock.size.x
	await tap(panel.fold)
	check(not panel.anatomy.visible and not panel.gear_surface.visible and panel.dock.size.x > before + 200, "fold gives map more space")
	check(panel.portrait.size.distance_to(expected) < .05, "fold keeps portrait dimensions")
	await tap(panel.portrait)
	check(paused and panel.sheet.backdrop.visible, "portrait still opens details when folded")
	await tap(panel.sheet.close_button)
	check(not paused and not panel.sheet.backdrop.visible and panel.fold.button_pressed, "close returns to folded field")
	await tap(panel.fold)
	check(panel.anatomy.visible and panel.dock.size.x == before, "restore map")
	await tap(panel.sheet.launcher)
	check(paused and panel.sheet.backdrop.visible, "all sites opens details")
	await tap(panel.sheet.close_button)

func clear_equipment(body) -> void:
	# Remove outer layers first so taking off rings or sleeves cannot relocate an inner piece.
	var slots: Array = body._worn.keys()
	slots.reverse()
	for slot in slots:
		body.remove_binding(slot)
	check(not body.has_bindings(), "clear equipment before fitting")

# Measure the visible text, not just the control's accessible name or the font's line padding.
func text_rect(label: Label) -> Rect2:
	var rect := label.get_global_rect()
	var points := label.get_theme_font_size("font_size")
	rect.position.y = rect.get_center().y - points * .5
	rect.size.y = points
	return rect

func check_caption(button: Button, label: Label, spell: Resource) -> Rect2:
	var name := spell.resource_name
	var rect := text_rect(label)
	var points := label.get_theme_font_size("font_size")
	var span := label.get_theme_font("font").get_string_size(label.tr(name), HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	check(label.is_visible_in_tree() and label.text == name and points >= 13, "visible full name " + name)
	check(label.size.x >= span and rect.has_area() and button.get_global_rect().encloses(rect), "name fits " + name)
	return rect

func check_bar_titles(magic) -> void:
	for spell in magic.buttons:
		var info = magic.readouts[spell]
		var title := check_caption(magic.buttons[spell], info.title, spell)
		if info.clock.visible:
			var center: Vector2 = info.get_global_transform() * magic.buttons[spell].glyph_center()
			check(info.clock.get_global_rect().get_center().distance_to(center) <= 1 and not text_rect(info.clock).intersects(text_rect(info.cost)), "touch timer stays on glyph and clears mana " + spell.resource_name)
		# The command row scales to fit a full loadout.
		var parts: Rect2 = info.get_global_transform() * info.parts_box
		check(not title.intersects(parts) and not title.intersects(info.cost.get_global_rect()), "spell marks clear " + spell.resource_name)
		for state: Label in [info.odds, info.clock]:
			if state.visible:
				var mark := text_rect(state)
				check(not mark.intersects(title) and not mark.intersects(parts), "state clears " + spell.resource_name)

func check_unlock_row(stage, panel) -> void:
	var actor = stage.player
	var sheet = panel.sheet
	var previous = actor.body.primary_family
	actor.body.primary_family = Binding.Family.LEATHER
	actor.body.equip_binding(&"mid_calf", Binding.Kind.BELT, false, true)
	sheet._select(&"mid_calf")
	var hands := [actor.Inventory.Slot.RIGHT_HAND, actor.Inventory.Slot.LEFT_HAND]
	await settle()
	check_caption(sheet.unlock_spell, sheet.unlock_title, actor.unlock_spell())
	for hand in hands:
		var height = actor.held_height(hand)
		var key = stage.Loot.restraint_key() if hand==hands.front() else stage.Loot.master_key()
		check(actor.inventory.receive(key, hand, height, height), "distinct key fixture")
		await settle()
		check(sheet.tool_buttons[hand].is_visible_in_tree() and sheet.unlock_spell.size.x < 160, "physical key shares row")
		var title := check_caption(sheet.unlock_spell, sheet.unlock_title, actor.unlock_spell())
		title.position -= sheet.unlock_spell.global_position
		check(not title.intersects(sheet._unlock_icon) and not title.grow(7).has_point(sheet._unlock_parts), "key glyph and method clear name")
		check(not title.intersects(Rect2(sheet._unlock_jewel - Vector2(6,7), Vector2(32,14))), "cost clears name")
	check(sheet.struggle.text == "挣扎" and sheet.slip.text == "滑脱", "touch action labels")
	await check_hover(panel, sheet.unlock_spell)
	check(not sheet.unlock_title.visible and sheet._unlock_icon.has_area() and not sheet._unlock_icon.has_point(sheet._unlock_jewel), "desktop unlock costs clear key")
	check(sheet.struggle.text.is_empty() and sheet.struggle.icon != null and sheet.slip.text.is_empty() and sheet.slip.icon != null, "desktop action glyphs")
	await check_hover(panel, sheet.tool_buttons[hands.front()])
	await check_hover(panel, sheet.struggle)
	await check_hover(panel, sheet.slip)
	await touch_layout(panel)
	check_caption(sheet.unlock_spell, sheet.unlock_title, actor.unlock_spell())
	for hand in hands: actor.inventory.remove_at(hand)
	actor.body.remove_binding(&"mid_calf")
	actor.body.primary_family = previous
	await settle()

func check_loaded_inventory(stage, panel) -> void:
	var actor = stage.player
	var bag = actor.inventory
	var left = actor.Inventory.Slot.LEFT_HAND
	var height = actor.held_height(left)
	var storage := range(bag.Slot.size(), bag.Slot.size() + bag.pockets.size())
	storage.append_array(range(bag.THIGH_START, bag.THIGH_START + bag.thighs.size()))
	for index in storage.size():
		var slot = storage[index]
		check(bag.receive(stage.Loot.tool(index),left,height,height), "receive pocket tool")
		if not bag.is_thigh(slot): bag.move_pocket_item(left,slot,height)
		else: bag.move_thigh_item(left,slot,true,height)
	for slot in actor.Inventory.Slot.values():
		height = actor.held_height(slot)
		check(bag.receive(stage.Loot.tool([0,4,1,3][slot]),slot,height,height), "receive carried tool")
	bag.select(left)
	for slot in [&"eyes", &"neck", &"mid_thigh", &"above_knee", &"below_knee", &"mid_calf", &"ankle", &"above_elbow", &"below_elbow", &"mid_forearm", &"mid_upper_arm", &"wrist"]:
		actor.body.equip_binding(slot)
	panel.sheet._select(&"wrist")
	await settle()
	var bar = panel.bag
	var slots: Array[Rect2] = []
	for slot in bag.Slot.values() + storage:
		var button: Control = bar.buttons[slot]
		var bounds := button.get_global_rect()
		check(bag.drag_item(slot) != null and button.is_visible_in_tree() and bar.get_global_rect().grow(.01).encloses(bounds), "loaded inventory slot %d" % slot)
		for other in slots: check(not other.intersects(bounds), "distinct loaded inventory slots")
		slots.append(bounds)
	check(panel.poses.get_global_rect().end.x <= panel.spell_dock.global_position.x and panel.spell_dock.get_global_rect().end.x <= panel.moves.global_position.x, "loaded spell panel clears pose and attack buttons")
	var tray: Rect2 = bar.item_row.get_global_rect()
	check(panel.worn_slots.size() == 13 and tray.has_area() and root.get_visible_rect().encloses(tray), "loaded equipment and tray")
	for control: Control in [panel.portrait, panel.spell_dock, panel.moves, panel.poses, panel.gear_surface, stage.miracle.button]:
		check(not control.get_global_rect().intersects(tray) and not control.get_global_rect().intersects(bar.get_global_rect()), "loaded tray and bag clear " + control.name)
	check_bar_titles(panel.spells)
	check(bar.item_row.is_visible_in_tree() and tray.end.x <= panel.side.global_position.x, "touch tray clears the sidebar")
	await check_hover(panel,panel.spells.unlock)
	check(not bar.item_row.is_visible_in_tree(), "mouse over spells hides the item tray")
	var star: Rect2 = stage.miracle.button.get_global_rect()
	var grid: Rect2 = panel.spells.actions.get_global_rect()
	var tip: Rect2 = panel.preview.get_global_rect()
	var attack: Rect2 = panel.moves.get_global_rect()
	check(absf(grid.position.x-tip.position.x)<1 and tip.end.y <= grid.position.y-7, "preview clears spell grid")
	check(star.position.x >= panel.spell_dock.get_global_rect().end.x and star.end.x < attack.position.x and absf(star.position.y-attack.position.y)<1, "transformation fits between spells and attacks")
	check_bar_icons(panel.spells)
	point_at(bar.buttons[left].get_global_rect().get_center())
	await settle()
	tray = bar.item_row.get_global_rect()
	check(bar.item_row.is_visible_in_tree() and tray.has_area() and tray.end.y <= bar.global_position.y and tray.position.x >= bar.global_position.x, "mouse opens the tray above inventory")
	point_at(bar.discard.get_global_rect().get_center())
	await settle()
	check(bar.item_row.is_visible_in_tree() and root.gui_get_hovered_control() == bar.discard, "pointer crosses to the item actions")
	point_at(panel.dock.get_global_rect().get_center()-Vector2(0,320))
	await settle()
	check(not bar.item_row.visible and star == stage.miracle.button.get_global_rect(), "field has no persistent floating tray or moving shortcuts")
	await touch_layout(panel)

func check_full_bar() -> void:
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	var actor = stage.get_node("Player")
	actor.build.loadout.assign(actor.Talents.OPTIONS)
	actor.build.points = Vector3i(2,1,9)
	actor.build.skills[&"wave"] = 3
	actor.build.progress.tapes[&"miracle"] = actor.build.Skills.RARE_THRESHOLDS.back()
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var panel = stage.get_node("Overlay/Location").console
	check(not panel.auto_fold.button_pressed and panel.drawer.visible, "manual preference survives scene change")
	var magic = panel.spells
	clear_equipment(actor.body)
	await settle()
	var transform_button: Button = stage.miracle.button
	check(transform_button.is_visible_in_tree() and transform_button.global_position.y >= panel.dock.global_position.y and transform_button.get_global_rect().end.x <= panel.moves.global_position.x, "innate transformation stays inside the dock")
	check(actor.unlock_spell() == actor.Talents.REMOTE and magic.buttons.size() == actor.Talents.OPTIONS.size() + 2, "every optional spell on the bar")
	check_bar_icons(magic)
	for attack: Button in [panel.moves.punch, panel.moves.kick]:
		await check_hover(panel, attack)
		check(not panel.preview.get_global_rect().intersects(magic.actions.get_global_rect()), "attack preview clears both spell rows")
		check(panel.preview.get_global_rect().end.x <= panel.side.global_position.x + 1, "attack preview stays within field")
		check(attack.tooltip_text.is_empty() and panel.preview.tag.text.contains("体力") and panel.preview.facts.text.contains("间隔"), "attack details use shared preview")
		check(panel.preview.reason.visible == attack.disabled, "attack blocker follows availability")
		point_at(Vector2(3,3))
		await settle()
	await check_hover(panel, magic.unlock)
	check(panel.preview.tag.text.contains(str(actor.unlock_spell().mana_cost).trim_suffix(".0")) and panel.preview.facts.text.contains("成功率"), "desktop spell details include cost and chance")
	await touch_layout(panel)
	check_bar_titles(magic)
	await check_unlock_row(stage,panel)
	await check_unlock_hud(stage,stage.get_node("Overlay/Location"))
	actor.body.equip_binding(&"thigh_root")
	await settle()
	await check_loaded_inventory(stage,panel)
	var ranged: bool = actor.techniques.ranged
	var empowered: bool = actor.techniques.empowered
	await tap(panel.moves.mode)
	await tap(panel.moves.boost)
	check(actor.techniques.ranged != ranged and actor.techniques.empowered != empowered,"touch toggles both raised wave controls")
	await tap(panel.moves.mode)
	await tap(panel.moves.boost)
	var switches: Rect2 = panel.moves.switches.get_global_rect()
	check(switches.end.y <= panel.moves.global_position.y and switches.position.x >= magic.actions.get_global_rect().end.x, "wave switches above attacks and clear of spells")
	check(not switches.intersects(panel.bag.item_row.get_global_rect()) and switches.encloses(panel.moves.boost.get_global_rect()),"wave controls clear item actions")
	var positions := {}
	for spell in magic.buttons:
		check(magic.buttons[spell].size.y >= 80 and magic.buttons[spell].size.x >= 68, "full size double row tile")
		positions[spell] = magic.readouts[spell].title.get_global_rect()
	actor.pleasure.value = actor.pleasure.maximum * .634
	await settle()
	check(magic.readouts[actor.PERCEPTION].odds.visible, "compact success chance")
	check_bar_titles(magic)
	actor.mana = 0
	for spell in magic.buttons: actor._start_cooldown(spell.id, 12)
	actor.invisible_cooldown = 12
	await settle()
	check(magic.readouts[actor.PERCEPTION].clock.visible and magic.cast.disabled, "compact cooldown")
	check_bar_titles(magic)
	for spell in magic.buttons:
		check(magic.readouts[spell].title.get_global_rect() == positions[spell], "stable name during cooldown " + spell.resource_name)
	await check_hover(panel, magic.cast)
	check_bar_icons(magic)
	check(not panel.preview.reason.text.is_empty() and magic.readouts[actor.PERCEPTION].cooldown_fraction > 0, "disabled hover and cooldown sweep")
	check(actor.casting == null, "hover does not cast")
	point_at(Vector2(3,3))
	await settle()
	check(not panel.preview.visible, "pointer exit clears preview")
	var timer = magic.readouts[actor.PERCEPTION]
	var duration: float = actor.skill_cooldown(actor.PERCEPTION.cooldown)
	actor._start_cooldown(actor.PERCEPTION.id, actor.PERCEPTION.cooldown)
	for quarter in range(4,-1,-1):
		magic._process(0)
		check(is_equal_approx(timer.cooldown_fraction, quarter * .25), "cooldown sector remaining quarter " + str(quarter))
		check(timer.clock.visible == (quarter > 0), "countdown follows sector " + str(quarter))
		if quarter > 0: actor._advance_cooldowns(duration * .25)
	check(magic.cast.disabled and timer.ready_light == 0, "low mana prevents ready flash")
	actor.mana = actor.PERCEPTION.mana_cost
	actor._start_cooldown(actor.PERCEPTION.id, actor.PERCEPTION.cooldown)
	magic._process(0)
	actor._advance_cooldowns(duration)
	magic._process(0)
	check(not magic.cast.disabled and timer.ready_light > 0, "usable spell lights on recovery")
	actor.mana = 0
	magic._process(0)
	await settle()
	check(timer.ready_light == 0 and not timer.is_processing(), "losing mana cancels ready light")
	unload_current_scene()

func check_spell_marks(actor, magic) -> void:
	var original: float = actor.mana
	var spell = actor.PERCEPTION
	var info = magic.spell_readout(spell)
	check(info.title.text == spell.resource_name and info.title.visible, "spell name without hover")
	check(info.mouth.required and info.hands.required and not info.require_both, "either casting method")
	check(info.parts_box.has_area() and not info.title.get_rect().intersects(info.parts_box.grow(-3)), "casting marks clear title")
	check(info.cost.text == str(spell.mana_cost).trim_suffix(".0") and magic.cast.tooltip_text.is_empty(), "numeric cost and no repeated popup")
	actor.mana = spell.mana_cost - 1
	await settle()
	check(info.low_mana and magic.cast.disabled, "missing mana before press")
	await tap(magic.cast)
	check(actor.casting == null and actor.mana < spell.mana_cost and info._intensity > 0.0, "blocked tap highlights cost without casting")
	var denied = actor.get_node("../Overlay/Location").event_log.entries.back()
	check(denied.compact() and denied.cue == &"blocked" and denied.brief == "魔力不足" and spell.resource_name in denied.words, "blocked spell tap shows reason and keeps spell in history")
	actor.mana = spell.mana_cost
	await settle()
	check(not info.low_mana and not magic.cast.disabled, "exact mana restores action")
	actor.mana = original

func check_unlock_hud(stage, hud) -> void:
	var p = stage.player
	var spell = p.unlock_spell()
	var panel = hud.console
	var sheet = panel.sheet
	var magic = panel.spells
	var prompt = hud.nudge_prompt
	var readout = magic.spell_readout(spell)
	var door = stage.cell_gate
	# The debug map starts with ordinary doors unlocked.
	var was_locked: bool = door.has_lock
	door.has_lock = true
	var home: Vector2 = p.global_position
	var heading: float = p.marker.global_rotation
	var pose: int = p.posture
	var slot: int = p.inventory.selected
	var mana: float = p.mana
	p.inventory.select(p.Inventory.Slot.MOUTH)
	p.apply_fitted_posture(p.Posture.STANDING, door.interaction_point() + door.face_normal() * 12)
	p.marker.global_rotation = door.global_rotation
	await physics_frame
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	p.mana = spell.mana_cost - 1
	await settle()
	check(hud.prompt_target == door and stage.spell_lock_in_reach(door), "lock prompt at reachable handle with mouth selected")
	var primary: Rect2 = hud.door_prompt.get_global_rect()
	var alternate: Rect2 = prompt.get_global_rect()
	check(hud.door_prompt.visible and primary.position.x == alternate.position.x and primary.size.x == alternate.size.x and not primary.intersects(alternate), "door and spell share one column")
	check(prompt.visible and prompt._unlock == readout and readout.low_mana and prompt._key.is_empty(), "lock prompt shares blocked mana state")
	check(prompt.text == spell.resource_name and prompt._icon != null and readout.summary_text in prompt.accessibility_description, "lock prompt keeps cost and chance off the action name")
	p.mana = spell.mana_cost
	await settle()
	check(not readout.low_mana and prompt.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "lock prompt restored at exact cost")
	p.body.equip_binding(&"fingers", Binding.Kind.FINGER_CUFFS)
	sheet._select(&"fingers")
	await settle()
	check(prompt.visible and prompt.mouse_default_cursor_shape == Control.CURSOR_ARROW and sheet.unlock_spell.disabled, "bound fingers cannot open either lock at base cost")
	check(not readout.low_mana and readout.mouth.required and not readout.hands.required, "target price and touch restrictions do not change bar cost or chant")
	if spell == p.Talents.REMOTE:
		var scene_price: int = p.unlock_cost(spell, &"", door)
		check(scene_price > 45 and prompt._unlock_cost == scene_price and str(scene_price) in prompt.tooltip_text, "visible door uses distance price")
		check(not magic.unlock.disabled and sheet._unlock_cost == 45 and "45 魔力" in sheet.unlock_spell.accessibility_description, "aiming remains available while selected restraint costs more")
		await check_hover(panel, sheet.unlock_spell)
		check("45 魔力" in panel.preview.tag.text and panel.preview.reason.visible, "hover uses restraint price and mana warning")
		await tap(sheet.unlock_spell)
		check(not p.casting and hud.event_log.entries.back().brief == p.unlock_reason(45), "denied restraint tap reports its own price")
		p.mana = 45
		await settle()
		check(not sheet.unlock_spell.disabled and prompt.mouse_default_cursor_shape == Control.CURSOR_ARROW, "exact restraint price leaves pricier door disabled")
		await tap(prompt)
		check(not p.casting and p.mana >= 45 and door.has_lock, "underfunded door tap does not cast on the cheaper restraint")
		await tap(magic.unlock)
		check(stage.aimed_spell == spell and not p.casting, "advanced bar enters aiming without casting at the selected restraint")
		await tap(magic.unlock)
		check(not stage.aimed_spell, "second tap cancels aiming")
		await tap(sheet.unlock_spell)
		check(p.casting_equipment_spell() and p._paid_mana == 45 and readout.cost.text == "45" and not readout.low_mana, "cast bar shows paid restraint cost")
		p.cancel_cast()
		p.mana = scene_price
		await settle()
		check(readout.cost.text == str(spell.mana_cost).trim_suffix(".0") and prompt.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "bar resets and door enables at exact distance price")
		await tap(prompt)
		check(p.casting_fixture() == door and p._paid_mana == scene_price and readout.cost.text == str(scene_price), "door shortcut pays its own price during the chant")
		p.cancel_cast()
		p.mana = scene_price
		p.body.equip_binding(&"eyes", Binding.Kind.BLINDFOLD)
		await settle()
		check(magic.unlock.disabled and sheet.unlock_spell.disabled and prompt._unlock_cost == p.LockBlock.BLINDFOLD, "blindfold blocks all remote routes")
		p.body.remove_binding(&"eyes")
	else:
		check(magic.unlock.disabled and prompt._unlock_cost == p.LockBlock.FINGERS, "basic bar and door reject bound fingers")
		await check_hover(panel, sheet.unlock_spell)
		check(panel.preview.reason.text == p.unlock_reason(p.LockBlock.FINGERS) and not "-" in panel.preview.tag.text, "unreachable lock hover explains restriction without a negative price")
		await tap(magic.unlock)
		check(not p.casting and hud.event_log.entries.back().brief == p.unlock_reason(p.LockBlock.FINGERS), "disabled basic slot reports touch restriction")
	p.body.remove_binding(&"fingers")
	await settle()
	check(not magic.unlock.disabled and prompt._unlock_cost == spell.mana_cost and p.inventory.selected == p.Inventory.Slot.MOUTH, "touch price returns without changing inventory selection")
	prompt.present(hud.input_device,"移到身侧",true)
	check(prompt._hold and not prompt._unlock and prompt._detail.is_empty() and "长按" in prompt.accessibility_name, "hold hint replaces spell and clears cost")
	if not was_locked: door.unlock()
	p.mana = mana
	p.inventory.select(slot)
	p.apply_fitted_posture(pose, home)
	p.marker.global_rotation = heading
	await touch_layout(panel)

func check_field_actions(stage, hud) -> void:
	var p = stage.player
	var spell = p.unlock_spell()
	await check_unlock_hud(stage, hud)
	var log = hud.event_log
	log.spell_result(spell,spell.Result.SUCCESS,0)
	var cast = log.entries.back()
	check(cast.icon and cast.brief == spell.resource_name and cast.words.contains("施放了"), "spell toast has a short title and full history")
	log.spell_result(spell,spell.Result.SUCCESS,0)
	check(log.entries.back() == cast and cast.short_text().ends_with("×2"), "repeated toast stacks without losing history")
	log._review()
	check(log.expanded and log._page().back() == cast and log.list.visible, "history retains expanded record")
	log.spell_blocked(spell,"魔力不足")
	var denial = log.entries.back()
	check(denial.stamp==hud.console.run_clock.text and not denial.stamp.is_empty(),"history: spell denial stamped with run clock")
	log._select_topic(log.Topic.MAGIC)
	check(log._page().back()==denial and cast in log._page(),"history: spells include cost denial")
	log._select_topic(log.Topic.ALERT)
	check(log._page().back()==denial and not cast in log._page(),"history: warnings exclude successful spells")
	log._review()
	log.record("第一行\n第二行", &"info", "很长的道具名称".repeat(6), cast.icon)
	var long_row = log.entries.back()
	check(not long_row.compact() and long_row.row_height(false) > 32, "long briefs use wrapped full text")
	log.record("相同结果", &"info", "第一件", cast.icon)
	log.record("相同结果", &"info", "第二件", cast.icon)
	check(log.entries.back().count == 1, "distinct summaries cannot merge")
	p.action_reported.emit("你迈开了步子", &"walk")
	check(log.entries.back().brief == "第二件", "ignore movement spam")

func check_grid(panel, expected: Array) -> void:
	var area: Rect2 = panel.worn_grid.get_global_rect()
	var in_sheet: bool = panel.sheet.backdrop.is_visible_in_tree()
	var rail: Control = panel.sheet.region_home if in_sheet else panel.anatomy
	var actions: Control = panel.sheet.studio if in_sheet else panel.gear_surface
	check(rail.get_global_rect().grow(.01).encloses(area) and root.get_visible_rect().encloses(area), "grid fits visible host")
	check(not area.intersects(panel.sheet.effects.get_global_rect()) and not area.intersects(actions.get_global_rect()), "grid clears effects and actions")
	var occupied: Dictionary[StringName, Rect2] = {}
	for slot in expected:
		var button: Button = panel.quick_slots.get(slot)
		check(button != null and button.is_visible_in_tree(), "visible shortcut " + slot)
		if not button: continue
		var rect := button.get_global_rect()
		check(area.grow(.01).encloses(rect), "grid contains " + slot)
		check(rect.size.x >= 54 and rect.size.y >= 26, "shortcut dimensions %s %s" % [slot, rect.size])
		for other in occupied:
			if rect.intersects(occupied[other]):
				check(false, "overlapping shortcuts %s and %s" % [slot, other])
		occupied[slot] = rect

func check_dense(body, panel, family: Binding.Family) -> void:
	clear_equipment(body)
	body.primary_family = family
	var rope := family == Binding.Family.ROPE
	for slot in [&"eyes", &"mouth", &"neck"] + body.LIMBS[1]:
		body.equip_binding(slot)
	body.equip_binding(&"wrist", Binding.Kind.HANDCUFFS)
	body.equip_binding(Binding.TAPE_HANDS[0])
	body.equip_binding(Binding.TAPE_OUTER)
	if rope:
		check(body.equip_upper_rope(Binding.Upper.Front.BOX, Binding.Upper.Back.STRAIGHT), "straight upper rope under sleeve")
	else:
		for slot in Binding.Upper.CHEST_ANCHORS + [&"below_elbow", &"mid_forearm"]:
			body.equip_binding(slot)
	body.equip_binding(&"nipples", Binding.Kind.TENSION_RING)
	body.equip_binding(&"nipples")
	for i in 3:
		body.equip_egg(&"anus_inner" if i == 1 else &"vagina_inner")
	body.equip_binding(&"vagina_outer")
	body.equip_binding(&"armbinder", Binding.Kind.REINFORCED_ARMBINDER, false, true)
	body.equip_binding(Binding.SUIT_FRONT)
	check(body.add_lock(Binding.SUIT_BACK), "lock rear zipper independently")
	await settle()
	# Both zipper contacts and both sites covered by one belt must remain selectable.
	var expected: Array = panel.sheet.points.keys().filter(body.is_worn)
	print("FIELD GRID ", "rope" if rope else "leather", " ", expected.size(), " sites, ", panel.worn_slots.size(), " shortcuts")
	check(expected.size() == (34 if rope else 33), "dense fixture coverage")
	check(panel.worn_slots.size() == expected.size() and expected.all(panel.worn_slots.has), "all occupied sites listed")
	await tap(panel.fold)
	check_rail(panel)
	check(panel.status_rail.size.x > 48,"dense effects wrap to more columns")
	await tap(panel.fold)
	var grid = panel.worn_grid
	check(grid.icon_mode(), "dense field keeps site names out of the grid")
	var original: StringName = panel.sheet.selected
	for point in [&"above_knee",&"armbinder_wrist_band"]:
		var row: Button = panel.quick_slots[point]
		row.grab_focus()
		await settle()
		check(grid.hint.text == panel.sheet.names_by_point[point] and row.accessibility_name.contains(grid.hint.text), "focus identifies the site " + point)
		check(panel.sheet.selected == original, "preview preserves targeted equipment")
		check(grid.hint.get_theme_font("font").get_string_size(grid.hint.text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x <= grid.hint.size.x, "site preview fits the header")
	panel.quick_slots[&"armbinder_wrist_band"].release_focus()
	check(grid.hint.text.is_empty(), "clear site preview on focus exit")
	var parent: Node = panel.worn_grid
	while parent and parent != panel:
		check(not parent is ScrollContainer, "no scroll container around shortcuts")
		parent = parent.get_parent()
	check_grid(panel, expected)
	var initial := {}
	for point in expected:
		initial[point] = panel.quick_slots[point].get_global_rect()
	for slot in [&"toes", &"mouth", &"armbinder_upper_band", &"egg_3", Binding.SUIT_FRONT, Binding.SUIT_BACK]:
		if not panel.quick_slots.has(slot): continue
		await tap(panel.quick_slots[slot])
		check(not paused and panel.sheet.selected == slot, "select dense shortcut " + slot)
		check(panel.sheet.studio.is_visible_in_tree() and panel.sheet.studio.texture.texture != null, "dense preview " + slot)
		for point in expected:
			check(panel.quick_slots[point].get_global_rect() == initial[point], "stable shortcut after selecting %s: %s" % [slot, point])
		check_grid(panel, expected)
	var sheet = panel.sheet
	# A newly fitted motor can briefly lock the player, including the equipment shortcut.
	for tick in Engine.physics_ticks_per_second:
		if sheet.actor.vibration_pause_left <= 0.0: break
		await physics_frame
	check(not sheet.actor.locked, "player can open equipment after motor startup")
	await tap(sheet.launcher)
	check(paused and sheet.equipped_home.is_visible_in_tree() and panel.worn_grid.get_parent() == sheet.equipped_home, "inspect all equipped sites")
	check(not grid.icon_mode(), "expanded equipment keeps names for lookup")
	check(root.get_visible_rect().encloses(sheet.sheet.get_global_rect()), "dense equipment sheet fits screen")
	check_grid(panel, expected)
	await tap(panel.quick_slots[&"ankle"])
	check(sheet.selected == &"ankle" and sheet.all_button.button_pressed and sheet.equipped_home.is_visible_in_tree(), "select without leaving overview")
	await tap(sheet.region_buttons[sheet.part_region[&"ankle"]])
	check(sheet.points[&"ankle"].is_visible_in_tree() and sheet.selected == &"ankle" and not panel.worn_grid.is_visible_in_tree(), "region remembers last selection")
	await tap(sheet.all_button)
	check(sheet.selected == &"ankle" and sheet.equipped_home.is_visible_in_tree(), "return to overview")
	await tap(sheet.close_button)
	check(not paused and panel.worn_grid.get_parent() == panel.anatomy_list, "restore field controls")
	for slot in expected:
		check(panel.quick_slots[slot].get_global_rect() == initial[slot], "field shortcut restored " + slot)

func _history_click(feed, index: int, cancel := false) -> void:
	var at := Vector2(176,feed._header_height()+10)
	var page = feed._page()
	for i in index: at.y += page[i].height
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = feed.list.get_global_transform()*at
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.canceled = cancel and not down
		root.push_input(event,true)
	await settle()

func check_history(feed) -> void:
	for i in 65: feed.record("记录 %d" % i,&"info")
	await tap(feed.toggle)
	check(feed.expanded and feed.entries.size() == feed.Capacity and feed.newer.disabled,"history: bounded review opens on latest")
	await tap(feed.older)
	check(feed.offset == 7 and feed.latest.visible,"history: touch pages overlap by one")
	var previous = feed._page()
	feed.record("新记录",&"info")
	check(feed._page() == previous and feed.unseen == 1,"history: new arrival keeps reading position at capacity")
	await tap(feed.newer)
	check(feed.offset == 1,"history: page forward")
	var center: Vector2 = feed.list.global_position + feed.Track.get_center()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = center
	click.pressed = true
	root.push_input(click,true)
	check(feed.seeking and feed.offset == 26,"history: seek to middle")
	point_at(center - Vector2(190,0))
	check(feed.offset == 52 and feed.older.disabled,"history: scrub beyond oldest clamps")
	click.pressed = false
	root.push_input(click,true)
	check(not feed.seeking,"history: seek ends on release")
	await tap(feed.latest)
	check(feed.offset == 0 and feed.unseen == 0 and not feed.latest.visible,"history: return to latest")
	await tap(feed.tabs[feed.Topic.ITEMS])
	check(feed.review.is_empty() and not feed.older.visible,"history: empty filter")
	for n in 18: feed.record("道具 %d"%n,&"take")
	await tap(feed.older)
	var pinned = feed._page()
	feed.record("体力耗尽",&"exhausted")
	check(feed.unseen==0 and feed.unread & (1<<feed.Topic.ALERT) and feed._page()==pinned,"history: other topics only set a dot")
	feed.record("新道具",&"take")
	check(feed.unseen==1 and feed._page()==pinned,"history: filtered page anchored")
	click.position = center + Vector2(-15,0)
	click.pressed = true
	root.push_input(click,true)
	check(feed.offset==8,"history: grabbing inside thumb keeps page")
	click.pressed = false
	root.push_input(click,true)
	click.position = feed.list.global_position + Vector2(220,180)
	click.pressed = true
	root.push_input(click,true)
	point_at(click.position-Vector2(92,15))
	click.position -= Vector2(92,15)
	click.pressed = false
	root.push_input(click,true)
	check(feed.topic==feed.Topic.GEAR and feed.offset==0,"history: horizontal swipe changes category")
	await tap(feed.tabs[feed.Topic.ALERT])
	check(feed.review.size()==1 and not (feed.unread & (1<<feed.Topic.ALERT)),"history: category read")
	await tap(feed.tabs[feed.Topic.ITEMS])
	check(feed._page()==pinned and feed.unseen==1,"history: topic remembers its own page and unread boundary")
	await _history_click(feed,2,true)
	check(feed.topic==feed.Topic.ITEMS,"history: canceled tap leaves category alone")
	await _history_click(feed,2)
	check(feed.topic==feed.Topic.ALL and feed._return.visible and feed._focus_entry==pinned[2] and feed._page().has(pinned[2]),"history: context centers the actual item")
	await tap(feed.older)
	check(not feed._page().has(pinned[2]) and feed._bookmark.visible,"history: selected event stays accessible off page")
	await tap(feed._bookmark)
	check(feed._page().has(pinned[2]),"history: timestamp jumps back")
	feed.record("后续警报",&"enemy")
	feed.record("后续道具",&"take")
	await tap(feed._return)
	check(feed.unread & (1<<feed.Topic.ALERT),"history: context keeps alerts unread")
	check(feed.topic==feed.Topic.ITEMS and feed._page()==pinned and feed.unseen==2,"history: back preserves page across arrivals")
	await tap(feed.tabs[feed.Topic.ITEMS])
	check(feed.offset==0 and feed.unseen==0,"history: reselect follows newest")
	await _history_click(feed,6)
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	root.push_input(cancel,true)
	check(feed.expanded and feed.topic==feed.Topic.ITEMS,"history: cancel returns to filter before dismissal")
	await tap(feed.tabs[feed.Topic.ALL])
	# Door events can scroll the page while the pointer settles.
	var chosen = feed._page()[4]
	await _history_click(feed,4)
	check(feed._focus_entry==chosen,"history: highlight row in all")
	var current_index: int = feed._page().find(chosen)
	check(current_index>=0,"history: highlighted row still on page")
	await _history_click(feed,current_index)
	check(feed._focus_entry==null,"history: tap to clear highlight")
	await tap(feed.tabs[feed.Topic.ALERT])
	for n in 60: feed.record("其他 %d"%n,&"info")
	check(feed.review.is_empty() and not feed.latest.visible,"history: expired events removed from filter")
	await tap(feed.tabs[feed.Topic.ALL])
	check(not feed.unread,"history: all clears category dots")
	for n in 8: feed.record("多行记录".repeat(12)+str(n),&"info")
	check(feed.list.position.y+feed.list.size.y*feed.list.scale.y <= feed.size.y,"history: wrapped page fits viewport")
	await tap(feed.close)
	check(feed.topic==feed.Topic.ALL and feed._page().back()==feed.entries.back(),"history: live feed ignores review filters")
	check(not feed.expanded and not feed.older.visible and feed.list.mouse_filter == Control.MOUSE_FILTER_IGNORE,"history: close restores click-through")

func run() -> void:
	for kind in Binding.Kind.values():
		check(Gear.ByKind.has(kind), "equipment glyph for " + str(kind))
	for mark in Gear.Mark.values():
		var icon := Gear.texture(mark)
		check(Rect2(Vector2.ZERO, icon.atlas.get_size()).encloses(icon.region), "glyph within atlas " + str(mark))
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	seed(31416)
	var debug := OS.get_cmdline_user_args().has("debug")
	var scene: String = Save.DEBUG_MAP if debug else ProjectSettings.get_setting_with_override("application/run/play_scene")
	const Options := preload("res://factory/display_options.gd")
	var config := Options.settings_path
	Options.settings_path = "user://layout-%d.cfg" % Time.get_ticks_usec()
	change_scene_to_file(scene)
	await scene_changed
	await physics_frame
	var stage = current_scene
	var hud = stage.get_node("Overlay/Location")
	var panel = hud.console
	check(panel.auto_fold.button_pressed and not panel.drawer.visible, "new profile starts folded")
	await tap(panel.auto_fold)
	check(not Options._saved_toggle("auto_fold",true) and panel.drawer.visible, "explicit off overrides default")
	for extent in [Vector2i(1440,900),Vector2i(1600,900)]:
		await check_layout(stage, panel, extent)
	await check_drawer(panel)
	var actor = stage.player
	var body = actor.body
	clear_equipment(body)
	await settle()
	check(panel.worn_slots.is_empty() and not panel.gear_surface.visible, "empty equipment")
	check_bar_titles(panel.spells)
	await check_unlock_row(stage,panel)
	await check_spell_marks(actor, panel.spells)
	await check_field_actions(stage,hud)
	await check_history(hud.event_log)
	var bar = panel.bag
	var pos: Vector2 = bar.manipulate.global_position
	await tap(bar.manipulate)
	check(bar.manipulate.button_pressed, "enable control")
	await tap(bar.manipulate)
	check(not bar.manipulate.button_pressed, "disable control")
	var left = actor.Inventory.Slot.LEFT_HAND
	var height = actor.held_height(left)
	var item = stage.Loot.tool(4)
	check(actor.inventory.receive(item, left, height, height), "receive tool")
	actor.inventory.select(left)
	await settle()
	check(bar.manipulate.global_position == pos and bar.caption.is_visible_in_tree(), "tray does not move control")
	for action in [bar.discard,bar.transfer]:
		check(action.is_visible_in_tree() and action.size.x >= 56 and action.size.y >= 48 and action.text.length() <= 2 and not action.accessibility_name.is_empty(), "tray action keeps hit area and purpose")
	check(bar.item_row.get_global_rect().end.y <= pos.y and panel.field_corner().y <= bar.item_row.global_position.y, "tray clears slots and speech")
	await tap(bar.caption)
	check(paused and hud.detail_window.item == item, "tray opens selected item")
	await tap(hud.detail_window.close_button)
	await tap(bar.transfer)
	var popup: PopupMenu = bar.transfer.get_popup()
	check(popup.visible and popup.item_count > 0, "tap opens transfer choices")
	check(popup.position.y + popup.size.y < bar.item_row.global_position.y and panel.field_corner().y <= popup.position.y, "transfer choices clear commands and messages")
	popup.hide()
	await settle()
	check(bar.discard.text == "丢弃" and bar.transfer.text == "换位" and not bar.action_keys[bar.discard].visible, "touch keeps action names without keycaps")
	for slot in [&"mid_thigh", &"ankle"]:
		body.equip_binding(slot)
	var entry = hud.event_log.entries.back()
	check(entry.brief == panel.sheet.names_by_point[&"ankle"] and entry.icon != null and entry.words.contains(body.binding_at(&"ankle").display_name), "new fitting condenses to site and gear icon")
	var gain = hud.value_feedback.changes.back()
	check(gain.kind == hud.value_feedback.Kind.EQUIPMENT and gain.icon != null and gain.text == "+2", "two fittings share one floating count")
	await settle()
	check(panel.worn_slots.size() == 2 and panel.gear_surface.visible, "equipped list tracks actual sites")
	var chosen: StringName = &"ankle" if panel.sheet.selected == &"mid_thigh" else &"mid_thigh"
	await tap(panel.quick_slots[chosen])
	check(panel.sheet.selected == chosen and not paused, "select equipped site on field")
	var studio = panel.sheet.studio
	check(studio.is_visible_in_tree() and studio.compact and studio.model != null and panel.eq_heading.get_global_rect().encloses(studio.get_global_rect()), "first level 3D preview")
	var yaw: float = studio.yaw
	var drag := InputEventScreenDrag.new()
	drag.position = root.get_final_transform() * studio.get_global_rect().get_center()
	drag.relative = Vector2(20,0)
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.pressed = down
		touch.position = drag.position
		Input.parse_input_event(touch)
		if down: Input.parse_input_event(drag)
		Input.flush_buffered_events()
	await settle()
	check(studio.yaw != yaw and not paused, "touch rotates field model")
	check(panel.equipment_marks.level == body.binding_at(chosen).level and panel.equipment_meta.text == panel.sheet.names_by_point[chosen], "selected item level and location")
	var meter = panel.sheet.struggle_meter
	var before: Rect2 = meter.get_global_rect()
	meter.grab_focus()
	await settle()
	check(meter.details.is_visible_in_tree() and meter.get_global_rect() == before and not meter.caption.visible, "focus reveals durability without shifting actions")
	meter.release_focus()
	await tap(panel.quick_slots[chosen])
	check(paused and panel.sheet.backdrop.visible and panel.sheet.selected == chosen, "repeat opens same site")
	check(not studio.compact and studio.size.x >= 300, "full model in details")
	check(not panel.worn_grid.icon_mode() and panel.worn_grid.diagram_bounds.has_area() and panel.sheet.studio.is_visible_in_tree(), "sparse equipment diagram and preview")
	check_grid(panel,panel.worn_slots)
	await tap(panel.sheet.struggle)
	var trial = hud.get_node("StruggleTrial")
	check(not paused and trial.shade.is_visible_in_tree() and trial.target_slot == chosen, "start trial from equipped site")
	check(studio.compact and studio.is_visible_in_tree() and panel.worn_grid.is_visible_in_tree() and panel.gear_surface.is_visible_in_tree(), "field equipment stays visible during trial")
	await tap(trial.close_button)
	await tap(trial.close_button)
	check(paused and panel.sheet.equipped_home.is_visible_in_tree() and panel.sheet.selected == chosen, "trial returns to selected equipment")
	await tap(panel.sheet.region_buttons[panel.sheet.part_region[&"eyes"]])
	await tap(panel.sheet.points[&"eyes"])
	check(panel.sheet.site_preview.is_visible_in_tree() and not panel.sheet.studio.visible and panel.sheet.selected == &"eyes", "empty site shows location only")
	await tap(panel.sheet.close_button)
	check(not paused and not panel.sheet.backdrop.visible, "back to play")
	root.content_scale_size = Vector2i(1440,900)
	for family in [Binding.Family.LEATHER, Binding.Family.ROPE]:
		await check_dense(body, panel, family)
	unload_current_scene()
	await create_timer(.6).timeout
	await check_full_bar()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.settings_path))
	Options.settings_path = config
	await create_timer(.6).timeout
	print("FIELD LAYOUT ",checks," checks ",errors," errors")
	quit(int(errors > 0))
