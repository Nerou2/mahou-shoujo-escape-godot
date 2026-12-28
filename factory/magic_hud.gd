extends Control

const Keys := preload("res://factory/key_bindings.gd")

const Actor := preload("res://player/player.gd")
const FacilityHUD := preload("res://factory/hud.gd")
const Spell := Actor.Spell
const Readout := preload("res://factory/spell_readout.gd")
const Preview := preload("res://factory/action_preview.gd")
const SpellSlot := preload("res://factory/spell_slot.gd")
const ORDER_PATH := "user://spell_bar.cfg"
const CARD_WIDTH := 230.0
@onready var actor: Actor = $"../../../Player"
@onready var encounter = $"../../../PatrolEncounter"
@onready var survey = $"../../../Perception"
@onready var device = $"../../../InputDevice"
var cast := SpellSlot.new()
var unlock := SpellSlot.new()
var bolt := SpellSlot.new()
var bolt_pending: ReferenceRect
var order_profile := ""
var held_bolt_key: Key = KEY_NONE
var held_burst_key: Key = KEY_NONE
var _disabled_press: Spell
var buttons: Dictionary[Spell, SpellSlot] = {}
var readouts: Dictionary[Spell, Readout] = {}
var last_cast_penalty := -1.0
var last_sage := false
var last_sight := false
var last_sight_rank := -1
var last_proficiency := -1
var last_availability := Vector4i(-1, -1, -1, -1)
var last_cast: Spell
var last_invisibility_blocked := false
var last_calming := false
var last_cooldown_revision := -1
var last_bolt_window := false
var last_speed := -1.0
const CommandFace := preload("res://factory/command_face.gd")
const Style := CommandFace.Style
var panel := PanelContainer.new()
var _finding_start := Vector2.INF
var finding_heading := HBoxContainer.new()
var preview := HBoxContainer.new()
var line_facts := HBoxContainer.new()
var line_height := preload("res://factory/height_badge.gd").new()
var power := Label.new()
var unfasten := Button.new()
var cut := Button.new()
var title := Label.new()
var detail := Label.new()
var height_badge := preload("res://factory/height_badge.gd").new()
var fixture_marks := preload("res://factory/fixture_marks.gd").new()
var picture := TextureRect.new()
var facility_preview := preload("res://factory/facility_preview.gd").new()
var contents_icon := FacilityHUD.content_icon()

var actions := GridContainer.new()
var context := Label.new()
var _pointed: Spell
var _shown: Spell
var _tile := Vector2.ZERO
const RowHeight := 132.0
const DoubleHeight := 176.0
const RowGap := 4
const SingleWidth := 70.0
const SmallWidth := 50.0

func needs_two_rows() -> bool:
	return buttons.size() > 6

func minimum_row_width() -> float:
	var columns := ceili(buttons.size() * 0.5)
	return maxf(320, columns * SingleWidth + (columns - 1) * actions.get_theme_constant("h_separation"))

# Keep the buttons in input order. Changing columns preserves drag handles, focus and charges.
func fit_row(available: float) -> Vector2:
	var gap := actions.get_theme_constant("h_separation")
	var count := buttons.size()
	var split := needs_two_rows() or available < count * SingleWidth + gap * (count - 1)
	var columns := ceili(count * 0.5) if split else count
	var width := clampf(floorf((available - gap * (columns - 1)) / columns), SmallWidth, 184)
	var tile := Vector2(width, (DoubleHeight - RowGap) * 0.5 if split else RowHeight)
	if tile != _tile:
		_tile = tile
		actions.columns = columns
		for spell: Spell in buttons:
			buttons[spell].fit_tile(tile, split)
	return Vector2(columns * width + (columns - 1) * gap, DoubleHeight if split else RowHeight)

func _add_spell(spell: Spell, button: SpellSlot) -> void:
	actions.add_child(button)
	button.swap_requested.connect(_swap_slots)
	button.gui_input.connect(_spell_input.bind(spell))
	button.icon = CommandFace.spell_texture(spell)
	button.theme_type_variation = &"SpellSlot"
	CommandFace.skin(button, 2, 4, Color("#292949"))
	button.add_theme_color_override("icon_disabled_color", CommandFace.Disabled)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(84, RowHeight)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.accessibility_name = spell.resource_name
	var readout := Readout.new()
	readout.title.text = spell.resource_name
	button.add_child(readout)
	button.draw.connect(readout.queue_redraw)
	readouts[spell] = readout
	buttons[spell] = button

var cut_anchor := Button.new()

func _ready() -> void:
	cut_anchor.text = "切断钢索"
	cut_anchor.hide()
	CommandFace.skin(cut_anchor, 2, 4, Color("#563733"))
	cut_anchor.pressed.connect(func(): survey.factory.lines.cut_anchor())
	add_child(cut_anchor)
	add_child(actions)
	context.draw.connect(_draw_context)
	actions.add_theme_constant_override("v_separation", RowGap)
	_add_spell(Actor.PERCEPTION, cast)
	_add_spell(Actor.BOLT, bolt)
	_add_spell(actor.unlock_spell(), unlock)
	for spell: Spell in actor.build.loadout:
		if spell != actor.unlock_spell():
			var button := SpellSlot.new()
			_add_spell(spell, button)
			if actor.build.spell_locked(spell):
				button.charge_slot = true
				button.charge_started.connect(_begin_burst)
				button.charge_released.connect(_release_burst)
				button.charge_canceled.connect(func():
					if held_burst_key == KEY_NONE and actor.charging_burst(): actor.cancel_cast()
				)
			else:
				button.pressed.connect(_optional_cast.bind(spell))
	cast.pressed.connect(func(): actor.cast_spell(Actor.PERCEPTION))
	bolt.charge_slot = true
	bolt_pending = CommandFace.pending_border(bolt)
	bolt.charge_started.connect(actor.press_bolt.bind(&"bolt_button"))
	bolt.charge_released.connect(actor.release_bolt.bind(&"bolt_button"))
	bolt.charge_aimed.connect(actor.aim_touch_bolt)
	bolt.charge_canceled.connect(actor.cancel_touch_bolt)
	unlock.pressed.connect(_unlock)
	actions.add_theme_constant_override("h_separation", 2 if buttons.size() >= 9 else 4)
	survey.factory.spell_aim_changed.connect(func(previous, current):
		if previous:
			buttons[previous].aiming = false
			if device.using_touch and _pointed == previous: _pointed = null
		if current: buttons[current].aiming = true
	)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -20 - CARD_WIDTH
	panel.offset_right = -20
	panel.offset_top = 70
	panel.custom_minimum_size.x = CARD_WIDTH
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.add_theme_stylebox_override("panel", Style.box(Style.Ocean, Style.Rim, 9, 4))
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_child(finding_heading)
	finding_heading.add_child(title)
	finding_heading.add_child(line_facts)
	line_facts.add_theme_constant_override("separation",10)
	line_facts.add_child(line_height)
	line_facts.add_child(power)
	line_facts.add_child(unfasten)
	unfasten.text = "解开"
	unfasten.custom_minimum_size = Vector2(68,40)
	unfasten.focus_mode = Control.FOCUS_NONE
	CommandFace.skin(unfasten)
	unfasten.pressed.connect(func(): survey.factory.lines.unfasten())
	line_facts.add_child(cut)
	line_facts.hide()
	cut.text = "切断"
	cut.custom_minimum_size = Vector2(68,40)
	cut.focus_mode = Control.FOCUS_NONE
	CommandFace.skin(cut)
	cut.pressed.connect(func(): survey.factory.lines.cut())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Style.Paper)
	title.add_theme_font_size_override("font_size", 15)
	var close := Button.new()
	CommandFace.skin(close)
	close.custom_minimum_size = Vector2(28, 28)
	close.focus_mode = Control.FOCUS_NONE
	close.text = "×"
	close.tooltip_text = "收起详情"
	close.pressed.connect(survey.close_detail)
	finding_heading.add_child(close)
	picture.custom_minimum_size = Vector2(92,56)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.add_child(contents_icon)
	preview.add_theme_constant_override("separation",10)
	column.add_child(preview)
	preview.add_child(picture)
	facility_preview.custom_minimum_size = Vector2(92,64)
	facility_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.add_child(facility_preview)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.add_theme_font_size_override("font_size", 14)
	var summary_column := VBoxContainer.new()
	summary_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.add_child(summary_column)
	summary_column.add_child(detail)
	summary_column.add_child(height_badge)
	fixture_marks.mount(preview, column)
	panel.gui_input.connect(_finding_input)
	panel.hide()
	actor.spell_cast.connect(func(spell: Spell, result: int, _method: int):
		if result == Spell.Result.STARTED and buttons.has(spell):
			buttons[spell].pulse()
		elif spell == Actor.Talents.BURST and not actor.charging_burst():
			held_burst_key = KEY_NONE
	)
	actor.body.equipment_changed.connect(_labels)
	actor.body.durability_changed.connect(_labels)
	device.changed.connect(_number_slots)
	survey.survey_changed.connect(_survey_changed)
	survey.scanned.connect(_scan_feedback)
	_restore_order()
	_number_slots()

func _restore_order() -> void:
	var by_id := {}
	for spell: Spell in buttons:
		by_id[spell.id] = buttons[spell]
	var ids := PackedStringArray(by_id.keys())
	ids.sort()
	order_profile = ",".join(ids)
	var config := ConfigFile.new()
	if config.load(ORDER_PATH) != OK:
		return
	var saved: Variant = config.get_value("slots", order_profile, PackedStringArray())
	if not saved is PackedStringArray or saved.size() != ids.size():
		return
	var sorted: PackedStringArray = saved.duplicate()
	sorted.sort()
	if sorted != ids:
		return
	for index in saved.size():
		actions.move_child(by_id[saved[index]], index)

func _swap_slots(source: Button, destination: Button) -> void:
	var previous := source.get_index()
	actions.move_child(source, destination.get_index())
	actions.move_child(destination, previous)
	_number_slots()
	var order := PackedStringArray()
	order.resize(buttons.size())
	for spell: Spell in buttons:
		order[buttons[spell].get_index()] = spell.id
	var config := ConfigFile.new()
	var result := config.load(ORDER_PATH)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		push_warning("Could not read spell bar preferences.")
		return
	config.set_value("slots", order_profile, order)
	if config.save(ORDER_PATH) != OK:
		push_warning("Could not save spell bar preferences.")

static func _slot_key_label(index: int) -> String:
	return Keys.key_name(Keys.spell_codes[index])

func _number_slots() -> void:
	_pointed = null
	for spell: Spell in buttons:
		var index := buttons[spell].get_index()
		var numbered: bool = not device.show_action_names and index < Keys.spell_codes.size()
		readouts[spell].set_input(_slot_key_label(index) if numbered else "", device.show_action_names)
	_labels()

func _labels() -> void:
	last_availability.x = -1
	_refresh_stats(true)

func _refresh_stats(parts_changed := false) -> void:
	var rank := actor.build.skill(&"ever_sight")
	if last_sight != actor.sight_enabled or last_sight_rank != rank:
		last_sight = actor.sight_enabled
		last_sight_rank = rank
		last_availability.x = -1
		parts_changed = true
	# The inspector can query before the HUD process tick, including while the scene is paused.
	var speed := actor.action_time_factor()
	if last_sage != actor.sage_ready:
		last_sage = actor.sage_ready
		last_availability.x = -1
		parts_changed = true
	var penalty := Spell.pleasure_penalty(actor.cast_pleasure_fraction())
	if not parts_changed and last_cast_penalty == penalty and last_speed == speed and last_proficiency == actor.magic_proficiency:
		return
	last_cast_penalty = penalty
	last_proficiency = actor.magic_proficiency
	last_speed = speed
	for spell: Spell in buttons:
		var readout := readouts[spell]
		if parts_changed:
			readout.refresh_parts(spell, actor)
		if readout.refresh_stats(actor, spell) or parts_changed:
			_spell_hint(spell, readout)

func spell_readout(spell: Spell) -> Readout:
	_refresh_stats()
	return readouts[spell]

func _effect(spell: Spell) -> String:
	if spell == Actor.PERCEPTION and last_sight_rank > 0: return actor.build.spell_hint(spell)
	if spell == Actor.Talents.BLADE and actor.build.skill(&"blade") >= 3: return "可直接切割 %d 次，不占道具栏。" % actor.blade_limit()
	if spell.brief:
		var values := {}
		if spell == Actor.Talents.BLADE: values.uses = actor.blade_limit()
		elif spell == Actor.BOLT: values = {"low": actor.bolt_damage(0.0), "high": actor.bolt_damage(1.0)}
		return spell.text(spell.brief, values)
	return actor.build.spell_hint(spell)

func describe_spell(preview: Preview, spell: Spell) -> void:
	var readout := spell_readout(spell)
	var cooldown := Readout.time_text(actor.spell_duration(spell))
	var cast_time := "咏唱 " + Readout.time_text(readout.windup) if readout.windup > 0 else "瞬发"
	var stats := "成功率 %s　%s　%s %s" % [readout.odds.text, cast_time,
			spell.cooldown_after + "冷却", cooldown]
	var badge := "%s　%d 魔力" % [readout.parts_text(spell), actor.spell_cost(spell)]
	if spell == Actor.PERCEPTION and actor.sight_enabled:
		badge = "常驻感知已开启"
		stats = "立即关闭，无需咏唱"
	var reason := ""
	if preview.source.disabled:
		if readout.method == Spell.Method.NONE: reason = readout.blocked_parts(spell)
		elif actor.mana < actor.spell_cost(spell): reason = "魔力不足"
		elif actor.cooldown_left(spell) > 0: reason = "冷却剩余 " + readout.clock.text
		elif actor.busy_for_spell(): reason = _cast_block()
		elif spell == Actor.UNLOCK: reason = "附近没有可开启的锁"
		else: reason = actor.recast_block(spell)
	var remaining := buttons[spell].remaining_hint()
	if not remaining.is_empty(): stats += "\n" + remaining
	preview.present(buttons[spell].icon, spell.resource_name, badge, _effect(spell), stats, reason)

func _spell_hint(spell: Spell, readout: Readout) -> void:
	var button := buttons[spell]
	var lines := PackedStringArray([spell.resource_name])
	var index := button.get_index()
	if not device.using_touch and index < Keys.spell_codes.size():
		var key := _slot_key_label(index)
		if spell == Actor.PERCEPTION:
			key += " / L3" if device.using_gamepad else " / V"
		elif spell == Actor.BOLT:
			key += " / View" if device.using_gamepad else " / L"
		lines[0] += "　[" + key + "]"
	lines.append(readout.summary_text)
	var cooldown := Readout.time_text(actor.spell_duration(spell))
	if spell != Actor.PERCEPTION or not actor.sight_enabled:
		lines.append(spell.cooldown_after + "冷却 " + cooldown)
	lines.append(_effect(spell))
	if spell != Actor.PERCEPTION or not actor.sight_enabled:
		lines.append(readout.parts_hint(spell))
	lines.append("拖动左上角换位" if device.using_touch or button.charge_slot else "拖动图标换位")
	button.accessibility_description = "\n".join(lines)
	if _shown == spell: _update_context(spell)

func _update_context(spell: Spell) -> void:
	_shown = spell
	if not spell: return
	context.text = spell.resource_name
	if spell == Actor.PERCEPTION and actor.sight_enabled:
		context.text = "感知中 · 再按关闭"
	context.accessibility_description = buttons[spell].accessibility_description
	context.queue_redraw()

func _draw_context() -> void:
	if not _shown: return
	if _shown == Actor.PERCEPTION and actor.sight_enabled: return
	var readout := readouts[_shown]
	var y := context.size.y * .5
	var x := context.size.x - 162
	readout.draw_requirements(context, Vector2(x, y), actor.mana)
	var at := Vector2(x + 105, y)
	context.draw_arc(at, 6, 0, TAU, 24, CommandFace.Muted, 1.4, true)
	context.draw_polyline(PackedVector2Array([at+Vector2(0,-4), at, at+Vector2(3,1)]), CommandFace.Muted, 1.4, true)
	context.draw_string(CommandFace.BodyFont, at + Vector2(10, 5), Readout.seconds_label(readout.windup), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Style.Paper)

func _unlock_target() -> Variant:
	var fixture = survey.hud.prompt_target
	if fixture and survey.factory.spell_lock_in_reach(fixture):
		return fixture
	var point: StringName = $"../BodyInspector".selected
	var item := actor.body.binding_at(point)
	return point if item and not actor.body.covered_by_suit(point) and not actor.body.covered_by_tape(point) and item.locked_at(point) else null

func _begin_burst(key: Key = KEY_NONE) -> void:
	if actor.charging_burst() or not actor.ready_burst.is_empty(): return
	if actor.cast_spell(Actor.Talents.BURST) == Spell.Result.STARTED:
		held_burst_key = key

func _release_burst(key: Key = KEY_NONE) -> void:
	if key != held_burst_key: return
	held_burst_key = KEY_NONE
	actor.release_burst()

func _optional_cast(spell: Spell) -> void:
	if spell.aim_prompt and (spell != Actor.Talents.DECOY or actor.build.skill(&"projection") >= 2):
		if survey.factory.aimed_spell == spell:
			survey.factory.aimed_spell = null
			return
		survey.factory.aimed_spell = spell
		survey.hud.event_log.record("拖动瞄准，松手施放" if spell == Actor.Talents.BURST and device.using_touch else spell.aim_prompt, &"spell")
	else:
		survey.factory.aimed_spell = null
		actor.cast_spell(spell)

func _unlock() -> void:
	if actor.unlock_spell() == Actor.Talents.REMOTE:
		_optional_cast(Actor.Talents.REMOTE)
		return
	survey.factory.aimed_spell = null
	var target = _unlock_target()
	if target is Node2D:
		survey.factory.try_interact(target, &"mouth_nudge", true)
	elif target is StringName:
		actor.cast_spell(actor.unlock_spell(), target)
	else:
		report_unavailable(actor.unlock_spell())

func _process(_delta: float) -> void:
	cut_anchor.visible = is_instance_valid(actor.tow_source) and survey.factory.lines.can_cut_anchor()
	if cut_anchor.visible:
		cut_anchor.global_position = actor.get_global_transform_with_canvas().origin + Vector2(-cut_anchor.size.x*.5,46)
	if survey.selected_line: _sync_line()
	_refresh_stats()
	bolt_pending.visible = actor.bolt_pending
	var active := actor.casting
	var current: Spell = active if active in buttons else survey.factory.aimed_spell
	if not current: current = _pointed
	var locked := actor.busy_for_spell()
	var has_target := not locked and actor.mana >= actor.spell_cost(Actor.UNLOCK) and buttons.has(Actor.UNLOCK) and _unlock_target() != null
	# Costs are whole numbers. Equipment and durability changes invalidate this snapshot in _labels.
	var state := Vector4i(floori(actor.mana), int(locked), int(has_target), actor.magic_knife_count())
	var calming := actor.pleasure.calm_left > 0.0
	var invisibility_blocked := not actor.recast_block(Actor.Talents.INVISIBLE).is_empty()
	var bolt_window := actor.bolt_press_window()
	var changed := (state != last_availability or active != last_cast or invisibility_blocked != last_invisibility_blocked or calming != last_calming
			or last_cooldown_revision != actor.cooldown_revision or last_bolt_window != bolt_window)
	if changed:
		last_bolt_window = bolt_window
		if last_cooldown_revision != actor.cooldown_revision and buttons.has(Actor.Talents.BLINK):
			_spell_hint(Actor.Talents.BLINK, readouts[Actor.Talents.BLINK])
		last_cooldown_revision = actor.cooldown_revision
		last_invisibility_blocked = invisibility_blocked
		last_calming = calming
		last_availability = state
		last_cast = active
		for spell: Spell in buttons:
			var readout := readouts[spell]
			if (spell == Actor.PERCEPTION and actor.sight_enabled) or (spell == Actor.Talents.BURST and not actor.ready_burst.is_empty()):
				buttons[spell].disabled = false
				readout.set_low_mana(false)
				readout.display_clock(actor, spell)
				continue
			readout.set_low_mana(actor.mana < actor.spell_cost(spell) and active != spell)
			var unavailable := locked or readout.low_mana or readout.method == Spell.Method.NONE
			if spell == Actor.UNLOCK and not has_target: unavailable = true
			if spell != Actor.BOLT or not bolt_window:
				unavailable = unavailable or not actor.recast_block(spell).is_empty()
			# Charge buttons must still receive their release event.
			buttons[spell].disabled = unavailable and not (spell == active and (active == Actor.BOLT or actor.charging_burst()))
			if spell != active:
				readout.display_clock(actor, spell)
	if current != _shown or (changed and current): _update_context(current)
	context.visible = current != null and not survey.hud.action_strip.visible
	if active and readouts.has(active):
		readouts[active].display_clock(actor, active)
	# The cast bar temporarily owns the same edge when refreshing an effect.
	_remaining(Actor.Talents.DECOY, encounter.decoy_left)
	_remaining(Actor.Talents.INVISIBLE, actor.invisible_left)
	if not changed and (not actor.spell_cooldowns.is_empty() or actor.invisible_cooldown > 0.0):
		for spell: Spell in buttons:
			if spell != active and actor.cooldown_left(spell) > 0.0:
				readouts[spell].display_clock(actor, spell)
	_remaining(Actor.Talents.CALM, actor.pleasure.calm_left)
	_remaining(Actor.MUSCLE, actor.muscle_uses)

func _remaining(spell: Spell, left: float) -> void:
	if buttons.has(spell):
		var full: float = encounter.decoy_duration() if spell == Actor.Talents.DECOY else maxf(spell.duration, spell.uses)
		buttons[spell].set_remaining(0.0 if spell == actor.casting else left, full, spell.uses > 0)

func _spell_input(event: InputEvent, spell: Spell) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return
	var button := buttons[spell]
	if event.pressed:
		if device.using_touch: _pointed = spell
		_disabled_press = spell if button.disabled else null
	else:
		# Disabled slots can still be dragged to rearrange the spell bar.
		if not event.canceled and _disabled_press == spell and button.disabled and Rect2(Vector2.ZERO, button.size).has_point(event.position) and not get_viewport().gui_is_dragging():
			report_unavailable(spell)
		_disabled_press = null

func _cast_block() -> String:
	var recovery := actor.recovery_block(Actor.Recovery.ACTIVE)
	return recovery if not recovery.is_empty() else "动作进行中"

func report_unavailable(spell: Spell) -> void:
	# Disabled slots must not start a cast or release an already charging bolt.
	var readout := spell_readout(spell)
	var history = survey.hud.event_log
	var reason := actor.recast_block(spell)
	if readout.method == Spell.Method.NONE or actor.mana < actor.spell_cost(spell) or actor.cooldown_left(spell) > 0:
		readout.flash_restriction()
	if readout.method == Spell.Method.NONE:
		history.spell_result(spell, Spell.Result.NO_METHOD, Spell.Method.NONE)
	elif actor.mana < actor.spell_cost(spell):
		history.spell_result(spell, Spell.Result.NO_MANA, Spell.Method.NONE)
	elif not reason.is_empty():
		history.spell_blocked(spell, "冷却中" if actor.cooldown_left(spell) > 0 else reason)
	elif actor.busy_for_spell():
		history.spell_blocked(spell, _cast_block())
	else:
		history.spell_result(spell, Spell.Result.NO_TARGET, Spell.Method.NONE)

func _finding_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton: return
	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		panel.accept_event()
		survey.cycle(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_finding_start = event.position
			return
		var delta: Vector2 = event.position - _finding_start
		_finding_start = Vector2.INF
		if not event.canceled and absf(delta.x) >= 36 and absf(delta.x) > absf(delta.y)*1.4:
			panel.accept_event()
			survey.cycle(-1 if delta.x > 0 else 1)

func _sync_line() -> void:
	var device = survey.selected_line
	var network = survey.factory.lines
	cut.visible = network.can_cut()
	unfasten.visible = network.release_point().is_finite()
	power.visible = device.kind != 0
	if not power.visible: return
	var live: bool = network.active(device)
	var status := "冷却" if device.cooldown > 0 else ("通电" if live else "断电")
	if power.text != status:
		power.text = status
		power.add_theme_color_override("font_color",Style.Quiet if device.cooldown > 0 else (Color("#ff978a") if live else Style.Mint))

func _survey_changed() -> void:
	var line = survey.selected_line
	line_facts.visible = line != null
	preview.visible = line == null
	if line:
		title.text = line.title
		line_height.set_range(line.height)
		survey.hud.findings_lens.hide()
		fixture_marks.present([])
		_sync_line()
		panel.reset_size()
		panel.show()
		return
	panel.visible = survey.selected >= 0
	if panel.visible:
		var entry: Dictionary = survey.findings[survey.selected]
		title.text = entry.title
		detail.text = entry.detail
		contents_icon.hide()
		var info: Array = []
		if entry.key is Actor.Item:
			picture.texture = entry.key.icon
			title.text = entry.key.inventory_label()
			if not entry.key.stackable() and not entry.key.reusable:
				detail.text += "　耐久 " + entry.key.wear_label()
		elif entry.key is Node or entry.key is Rect2 or entry.key is StringName:
			info = survey.factory.describe_fixture(entry.key, false)
			title.text = info[0]
			detail.text = survey.fixture_summary(info)
			picture.texture = survey.hud.detail_texture(info[2])
			survey.hud.show_contents(contents_icon, info[2], false, survey.factory.crevice_for(entry.key))
		else:
			picture.texture = null
		detail.get_parent().visible = not fixture_marks.present(info)
		detail.visible = not detail.text.is_empty()
		if entry.key is Actor.Item:
			height_badge.set_range(entry.key.height)
		else:
			height_badge.present([] if fixture_marks.visible else info)
		if fixture_marks.visible:
			title.text = info.back().title
		var modeled := facility_preview.present_path(entry.key.inspect_model.resource_path) if entry.key is Actor.Item and entry.key.inspect_model else facility_preview.present(info)
		picture.visible = not modeled and picture.texture != null
		var icon_parent: Control = facility_preview if modeled else picture
		if contents_icon.get_parent() != icon_parent:
			contents_icon.reparent(icon_parent, false)
		var can_expand:bool = entry.key is Actor.Item or entry.key is Node or entry.key is Rect2 or (entry.key is StringName and not entry.detail.is_empty())
		detail.max_lines_visible = 3 if can_expand else -1
		if survey.hud.findings_lens:
			survey.hud.findings_lens.visible = can_expand
		panel.reset_size()

func _scan_feedback(count: int) -> void:
	if survey.auto_scanning: return
	var summary := "新发现 %d 项" % count if count > 0 else "没有新发现"
	if survey.restored_view:
		summary = "视野已恢复" + ("，" + summary if count > 0 else "")
	survey.hud.event_log.record("%s · %s" % [Actor.PERCEPTION.resource_name, summary], &"spell", summary, CommandFace.spell_texture(Actor.PERCEPTION))

func _input(event: InputEvent) -> void:
	if device.using_touch and (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		_pointed = null
	if event is InputEventKey and not event.pressed and not event.echo:
		if held_burst_key != KEY_NONE and Keys.code_of(event) == held_burst_key:
			_release_burst(held_burst_key)
		if Keys.code_of(event) == held_bolt_key:
			held_bolt_key = KEY_NONE
			actor.release_bolt(&"bolt_digit")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.is_command_or_control_pressed() or event.alt_pressed or event.meta_pressed:
		return
	var index := Keys.spell_codes.find(Keys.code_of(event))
	if index < 0 or index >= actions.get_child_count():
		return
	var button := actions.get_child(index) as Button
	if button.is_visible_in_tree():
		if button.disabled:
			report_unavailable(buttons.find_key(button))
		elif button == buttons.get(Actor.Talents.BURST) and actor.build.spell_locked(Actor.Talents.BURST):
			_begin_burst(Keys.code_of(event))
		elif button == bolt:
			held_bolt_key = Keys.code_of(event)
			actor.press_bolt(&"bolt_digit")
		else:
			button.pressed.emit()
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and panel.visible and not survey.factory.aimed_spell:
		survey.close_detail()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cycle_findings") and not survey.findings.is_empty():
		survey.cycle(-1 if event is InputEventKey and event.shift_pressed else 1)
		get_viewport().set_input_as_handled()
