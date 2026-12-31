extends Control

const SpellReadout := preload("res://factory/spell_readout.gd")
const Actor := preload("res://player/player.gd")
const HookTrial := preload("res://factory/hook_trial.gd")
var hook_trial: HookTrial
const Keys := preload("res://factory/key_bindings.gd")
var action_strip := preload("res://factory/action_strip.gd").new()
var interrupt_button := action_strip.stop
var interruption := preload("res://factory/break_feedback.gd").new()
var transformation_button: Button
const Factory := preload("res://factory/factory.gd")
const SearchFixture := preload("res://search_fixture.gd")
const FixtureArt := preload("res://factory/art/fixture_details.webp")
const ArtSize := Vector2i(480, 240)

@onready var stage = $"../.."
@onready var factory := stage as Factory
@onready var floor_plan = $"../../Floor"
@onready var player: Actor = $"../../Player"
var _drag_interrupted := false
@onready var input_device = $"../../InputDevice"
var console := preload("res://factory/command_panel.gd").new()
var room := ""
var _room_position := Vector2.INF
var _on_bed := false
var binding_audio := preload("res://factory/binding_audio.gd").new()
var hero_voice := preload("res://factory/hero_voice.gd").new()
const Feedback := preload("res://factory/imbalance_feedback.gd")
var feedback: Feedback
var ui_sounds := preload("res://factory/ui_sounds.gd").new()
var foot_placement := preload("res://factory/foot_placement.gd").new()
var acquisition := preload("res://factory/acquisition_feedback.gd").new()
var event_log := preload("res://factory/event_log.gd").new()
const ActionFeed := preload("res://factory/action_feed.gd")
var action_feed := ActionFeed.new()
var sheet_feed := ActionFeed.new()
var value_feedback := preload("res://factory/value_feedback.gd").new()
const DetailWindow := preload("res://factory/detail_window.gd")
var detail_window := DetailWindow.new()
var nearby_lens: Button
var findings_lens: Button
var ui_font := preload("res://factory/art/fonts/body.otf")
const Prompt := preload("res://factory/interaction_prompt.gd")
const CommandFace := preload("res://factory/command_face.gd")
var door_prompt := Prompt.new()
const ListSwipe := preload("res://factory/list_swipe.gd")
const PickupRows := ListSwipe.MaxRows
const PickupIcon := 32
const PickupGap := 12
const PickupWidth := 356.0
const PickupWear := 70.0
const PickupMinWidth := 252.0
var pickup_list := ItemList.new()
var pickup_swipe := ListSwipe.new()
var listed_pickups: Array[Factory.Pickup] = []
var _prompt_slot := -1
var _prompt_stops := false
signal prompt_resolved(target: Node2D)
var prompt_target: Node2D:
	get:
		return prompt_target if is_instance_valid(prompt_target) and not prompt_target.is_queued_for_deletion() else null
var nudge_prompt := Prompt.new(true)
var info_panel := PanelContainer.new()
var info_title := Label.new()
var _shown_info: Array = []
var info_summary := Label.new()
var height_badge := preload("res://factory/height_badge.gd").new()
var fixture_marks := preload("res://factory/fixture_marks.gd").new()
var info_door_type := Label.new()
var crevice_actions := VBoxContainer.new()

func _ready() -> void:
	theme = preload("res://factory/interface_finish.gd").make_theme(ui_font)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#1d2236f5")
	box.border_color = Color("#7986a8")
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 9
	box.content_margin_right = 9
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	for prompt in [door_prompt, nudge_prompt]:
		add_child(prompt)
		move_child(prompt, 0)
	door_prompt.gui_input.connect(_prompt_input.bind(false))
	nudge_prompt.gui_input.connect(_prompt_input.bind(true))
	_setup_pickup_list(box)
	for control: Control in [door_prompt, nudge_prompt, pickup_list]:
		control.gui_input.connect(_pickup_wheel.bind(control))
	info_panel.add_theme_stylebox_override("panel", box)
	info_panel.position = Vector2(20, 70)
	info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	info_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 5)
	info_title.add_theme_font_size_override("font_size", 18)
	info_title.add_theme_color_override("font_color", Color("#edf1f7"))
	info_title.mouse_filter = Control.MOUSE_FILTER_STOP
	info_title.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	info_title.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			info_title.accept_event()
			_inspect_nearby()
	)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 10)
	info_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_door_type.add_theme_font_size_override("font_size", 15)
	info_door_type.add_theme_color_override("font_color", Color("#bdc8df"))
	heading.add_child(info_title)
	heading.add_child(info_door_type)
	heading.add_child(height_badge)
	lines.add_child(heading)
	var summary_row := HBoxContainer.new()
	summary_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(summary_row)
	info_summary.custom_minimum_size.x = 232
	info_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_summary.add_theme_font_size_override("font_size",16)
	lines.add_child(info_summary)
	fixture_marks.mount(summary_row, lines)
	crevice_actions.add_theme_constant_override("separation", 6)
	lines.add_child(crevice_actions)
	crevice_actions.hide()
	info_panel.add_child(lines)
	add_child(info_panel)
	move_child(info_panel, 0)
	info_panel.hide()
	if not factory:
		for control in [door_prompt, nudge_prompt, pickup_list]: control.hide()
	console.name = "CommandPanel"
	add_child(console)
	move_child(console, 0)
	add_child(binding_audio)
	add_child(preload("res://factory/hop_audio.gd").new(player))
	player.body.binding_equipped.connect(binding_audio.on_equipped)
	player.body.struggle_tension.connect(binding_audio.on_tension)
	player.body.pull_tension.connect(binding_audio.on_tension)
	$StruggleTrial.practice_tension.connect(binding_audio.on_tension)
	add_child(ui_sounds)
	ui_sounds.field.bind(player)
	player.action_resolved.connect(ui_sounds.result)
	add_child(foot_placement)
	move_child(foot_placement, console.get_index())
	player.foot_item_placed.connect(foot_placement.present.bind(player))
	add_child(acquisition)
	move_child(acquisition,$BodyInspector.get_index())
	for prompt in [pickup_list, door_prompt, nudge_prompt]:
		move_child(prompt,acquisition.get_index())
	add_child(action_feed)
	move_child(action_feed,$BodyInspector.get_index())
	if factory: factory.hold_notice_changed.connect(event_log.attempt)
	player.action_reported.connect(action_feed.report)
	player.posture_changed.connect(_report_posture)
	player.spell_cast.connect(func(_spell: Actor.Spell, result: int, _method: int):
		if result != Actor.Spell.Result.STARTED:
			ui_sounds.result(result == Actor.Spell.Result.SUCCESS)
	)
	player.techniques.strike.connect(func(move, _direction, _reach, _heights, _damage):
		if move == Actor.Techniques.Move.PUNCH:
			if player.techniques.gun_rank: return
			if player.techniques.swing_ranged and player.body.trait_of("mouth_bound") == 0:
				hero_voice.moment(&"hadouken_power" if player.techniques.swing_strong else &"hadouken")
				return
			action_feed.report(("强化波动拳" if player.techniques.swing_strong else "波动拳") if player.techniques.wave_rank else "你挥出一拳", &"punch")
		else:
			action_feed.report("你踢出一脚", &"kick")
	)
	add_child(value_feedback)
	move_child(value_feedback, 0)
	var trial := $StruggleTrial
	trial.voice.portrait = console.portrait
	trial.voice.feed.barks = action_feed.barks
	value_feedback.track(player, trial.portrait)
	trial.shade.visibility_changed.connect(func():
		player.pleasure.decay_paused = trial.live and trial.shade.visible
		if trial.shade.visible:
			value_feedback.move_to(trial.portrait)
			if trial.live: event_log.show_over_trial(trial.shade, console.map_header.size.y + trial.Head + 8.0, console.dock)
		else:
			event_log.restore_from_trial(trial.shade)
			value_feedback.move_to(self)
			move_child(value_feedback, 0))
	if factory: player.inventory.received.connect(_item_received)
	detail_window.name = "DetailWindow"
	add_child(detail_window)
	var bag = $InventoryBar
	bag.examine_requested.connect(detail_window.show_items)
	door_prompt.lens = DetailWindow.mount_lens(door_prompt, _inspect_pickup, true)
	door_prompt.lens.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	door_prompt.lens.offset_left = -door_prompt.lens.custom_minimum_size.x
	door_prompt.lens.hide()
	nearby_lens = DetailWindow.mount_lens(heading, _inspect_nearby)
	findings_lens = DetailWindow.mount_lens($MagicHUD.finding_heading, _inspect_finding)
	$MagicHUD.finding_heading.move_child(findings_lens,1)
	findings_lens.visible = $MagicHUD.picture.visible
	var vignette := preload("res://factory/pleasure_vignette.gd").new(player, console.pleasure)
	add_child(vignette.echo)
	move_child(vignette.echo, 0)
	add_child(vignette)
	player.vibration_started.connect(vignette.vibrate)
	player.spell_cast.connect(vignette.sync.unbind(3))
	player.pleasure.voice_resolved.connect(func():
		match player.pleasure.voice:
			Actor.Pleasure.Voice.QUIET: ui_sounds.result(true)
			Actor.Pleasure.Voice.MISSED: ui_sounds.result(false)
	)
	var cutin := preload("res://factory/climax_cutin.gd").new(player, input_device)
	add_child(cutin)
	action_feed.climax_line_selected.connect(cutin.present)
	var pause_menu := preload("res://factory/pause_menu.gd").new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	add_child(event_log)
	event_log.bind(player, action_feed, factory.hold_progress if factory else Callable(), $BodyInspector.names_by_point, console.run_clock)
	add_child(hero_voice)
	hero_voice.bind(player, pause_menu)
	if factory and preload("res://factory/display_options.gd").imbalance_fx:
		feedback = Feedback.new()
		feedback.install(self, hero_voice, player, action_feed, cutin)
	if factory: factory.mana_absorption_started.connect(hero_voice.effort)
	action_feed.spoken_action.connect(hero_voice.field_action)
	hero_voice.balance_spoken.connect(action_feed.show_balance_line)
	$BodyInspector.backdrop.add_child(sheet_feed)
	sheet_feed.process_mode = Node.PROCESS_MODE_ALWAYS
	sheet_feed.beside = $BodyInspector.sheet
	$BodyInspector.backdrop.hidden.connect(sheet_feed.clear_messages)
	hero_voice.event_spoken.connect(_show_event_line)
	hero_voice.chant_stopped.connect(func():
		action_feed.discard_chant()
		sheet_feed.discard_chant())
	trial.voice.line_selected.connect(hero_voice.trial_action)
	action_feed.hidden.connect(hero_voice.clear_pending)
	trial.shade.hidden.connect(hero_voice.clear_pending)
	player.impacted.connect(hero_voice.impact)
	player.escape.manual_effort.connect(hero_voice.effort)
	trial.effort_spent.connect(hero_voice.effort)
	console.pause_button.pressed.connect(pause_menu.open_menu)
	interrupt_button.pressed.connect(_interrupt_action)
	add_child(action_strip)
	add_child(interruption)
	player.disrupted.connect(_on_disrupted)
	if factory: factory.hold_broken.connect(_on_hold_broken)
	player.pleasure.value_changed.connect(_reset_interruption)
	console.preview.action_strip = action_strip
	action_feed.configure(player, console.portrait, console, [$BodyInspector.backdrop, trial.shade, detail_window, pause_menu])

func gate_accepted() -> void:
	if hero_voice.moment(&"gate_open"):
		action_feed.gate_voice_frame = Engine.get_process_frames()

func mission_pickup(item: Actor.Item, _slot: int, monitor_code: StringName) -> void:
	var cue := &""
	if item.has_key(factory.exit_gate.access_code):
		cue = &"exit_pass"
	elif item.has_key(monitor_code):
		cue = &"monitor_pass"
	elif item.recording_id != &"" and item.rarity == Actor.Item.Rarity.RARE:
		cue = &"rare_tape"
	if cue != &"" and hero_voice.first_pickup(cue):
		action_feed.pickup_voice_frame = Engine.get_process_frames()

func _show_event_line(family: StringName, take: int, seconds: float) -> void:
	if family == &"escaped": return
	var feed := action_feed
	if $StruggleTrial.shade.visible:
		feed = $StruggleTrial.voice.feed
	elif $BodyInspector.backdrop.visible:
		feed = sheet_feed
	if feed.is_visible_in_tree():
		var words: String
		if ActionFeed.Barks.MOMENTS.has(family):
			words = ActionFeed.Barks.MOMENTS[family]
			if take: words = "唔……（%s）" % words
		else:
			words = ActionFeed.Barks.EVENT_LINES[family][take]
		feed.post_speech(words, console.portrait, player.voice_tier(), seconds, family)

func use_hook(source: HookTrial.Hook) -> bool:
	if hook_trial: return false
	var site := source.first_available(player)
	if site == &"": return false
	# Practice hooks at home still attach ordinary straps immediately.
	if not factory and site not in Actor.Body.Binding.HOOK_PULL_SITES:
		return source.attach(player,site)
	if source.direct_latch(player,site):
		if not source.attach(player,site): return false
		player.action_reported.emit(source.latch_hint(),&"release")
		player.action_resolved.emit(true)
		return true
	var trial := HookTrial.new()
	if trial.begin(player,source): return true
	trial.free()
	return false

func set_restraint_controls(active: bool) -> void:
	player.set_restraint_controls(active)
	stage.set_field_input_enabled(not active)
	for control: Control in [$PostureControls, $InventoryBar, $TechniqueBar, $MagicHUD, door_prompt, nudge_prompt, pickup_list]:
		control.process_mode = Node.PROCESS_MODE_DISABLED if active else Node.PROCESS_MODE_INHERIT

func _item_received(item: Actor.Item, slot: int) -> void:
	var bar := $InventoryBar
	var dest: Control = bar.buttons[slot]
	var icon: Control = bar.icons[slot] if slot < bar.icons.size() else dest
	acquisition.picked(item, _pickup_origin(item), dest, icon)

func _pickup_origin(item: Actor.Item) -> Vector2:
	var start := player.get_global_transform_with_canvas().origin
	var panel = factory.contents_panel
	if panel.buttons.has(item): return panel.pickup_origin(item,start)
	if not pickup_list.visible: return start
	var selection := pickup_list.get_selected_items()
	if selection.is_empty(): return start
	var i := selection[0]
	var drop := listed_pickups[i]
	if not is_instance_valid(drop) or drop.item != item: return start
	var rect := pickup_list.get_item_rect(i)
	var pos := Vector2(rect.position.x + PickupIcon*.5,rect.get_center().y-pickup_list.get_v_scroll_bar().value)
	return pickup_list.get_global_transform() * pos if Rect2(Vector2.ZERO,pickup_list.size).has_point(pos) else start

func _report_posture(pose: Actor.Posture) -> void:
	if player.being_escorted or hero_voice.pending_physical == Actor.PhysicalCue.FELL:
		return
	match pose:
		Actor.Posture.STANDING: player.action_reported.emit("你站了起来", &"stand")
		Actor.Posture.CROUCHING: player.report_action("你蹲了下来", &"info", CommandFace.symbol_texture(&"crouch"), "蹲下")
		Actor.Posture.SITTING:
			var line := "你坐在了床上" if player.bed and player.bed.on_surface else "你坐了下来"
			player.action_reported.emit("你坐在了圆凳上" if player.on_stool else line, &"sit")
		Actor.Posture.SUPINE: player.action_reported.emit("你仰躺下来", &"lie")

func _inspect_pickup() -> void:
	var target := _prompt_action_target() as Factory.GroundPickup
	if not target or factory.hold_target or target.concealed(): return
	if not pickup_list.visible and target != factory.interaction_target(): return
	var locations: Dictionary[Actor.Item, String] = {}
	if pickup_list.visible:
		# The live query filtered reach and visibility. Only include drops already listed.
		for pickup in factory.pickup_choices:
			if pickup is Factory.GroundPickup and pickup in listed_pickups and not pickup.concealed():
				locations[pickup.item] = room
	else:
		locations[target.item] = room
	detail_window.show_items(target.item, locations, door_prompt.lens)

func _inspect_nearby() -> void:
	var info: Array = factory.fixture_info(prompt_target)
	var site := factory.nearby_crevice()
	detail_window.show_facility(info,site != null,nearby_lens,site)

func _inspect_finding() -> void:
	var survey = factory.perception
	if survey.selected < 0:
		return
	var entry: Dictionary = survey.findings[survey.selected]
	if entry.key is Actor.Item:
		detail_window.show_items(entry.key, {entry.key: entry.detail}, findings_lens)
	else:
		var info: Array = factory.describe_fixture(entry.key,false)
		detail_window.show_facility(info,false,findings_lens,factory.crevice_for(entry.key))
		var anchor: Vector2 = survey.anchor_for(entry)
		if detail_window.visible and anchor != Vector2.INF:
			detail_window.section.text = floor_plan.location_at(anchor)

func _setup_pickup_list(box: StyleBoxFlat) -> void:
	pickup_list.name = "PickupList"
	pickup_list.focus_mode = Control.FOCUS_NONE
	pickup_list.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pickup_list.fixed_icon_size = Vector2i.ONE * PickupIcon
	pickup_list.add_theme_font_size_override("font_size", 18)
	pickup_list.add_theme_constant_override("v_separation", PickupGap)
	pickup_list.add_theme_constant_override("icon_margin", 12)
	pickup_list.add_theme_color_override("font_color", Color("#e2e6fc"))
	pickup_list.add_theme_color_override("font_selected_color", Color("#fff1ce"))
	var panel := box.duplicate() as StyleBoxFlat
	panel.bg_color = Color("#111b2bf9")
	panel.border_color = Prompt.Style.Edge
	panel.set_corner_radius_all(7)
	panel.content_margin_left = 17
	pickup_list.add_theme_stylebox_override("panel", panel)
	ListSwipe.style(pickup_list.get_v_scroll_bar())
	for state in ["selected", "selected_focus", "hovered", "hovered_selected"]:
		var skin := Prompt.Style.pickup_skin(state != "hovered")
		pickup_list.add_theme_stylebox_override(state, skin)
	pickup_list.draw.connect(_draw_pickup_rows)
	pickup_list.item_selected.connect(_choose_pickup)
	pickup_list.gui_input.connect(pickup_swipe.item_tap.bind(pickup_list, true))
	pickup_list.hide()
	add_child(pickup_list)
	move_child(pickup_list, 0)

func _draw_pickup_rows() -> void:
	# ItemList row bounds include the panel margin but not the scroll offset.
	var offset := pickup_list.get_v_scroll_bar().value
	var first := floori(offset / (PickupIcon + PickupGap))
	for i in range(first, mini(first + PickupRows + 1, listed_pickups.size())):
		var row := pickup_list.get_item_rect(i)
		var y := roundf(row.get_center().y - offset)
		if y < 18 or y > pickup_list.size.y - 18: continue
		if pickup_list.is_selected(i):
			Prompt.Style.pickup_pointer(pickup_list,5,y)
		var pickup := listed_pickups[i]
		if not is_instance_valid(pickup) or not pickup.item: continue
		var item := pickup.item
		if not Prompt.Style.shows_wear(item): continue
		var label_end: float = pickup_list.get_item_metadata(i)
		var width := minf(PickupWear, row.size.x - label_end - 20)
		if width < 44: continue
		var x := row.end.x - width - 12
		Prompt.Style.pickup_wear(pickup_list,ui_font,item,Vector2(x,y),width)

func _choose_pickup(index: int) -> void:
	if index < listed_pickups.size() and is_instance_valid(listed_pickups[index]):
		factory.select_pickup(listed_pickups[index])

func _sync_pickup_list(target: Node2D) -> void:
	# While holding, the interaction query returns only the locked target.
	# Keep the displayed rows and selection until the next live query.
	var choices := factory.pickup_choices
	if target is Factory.Pickup and target == factory.hold_target and target in listed_pickups:
		choices = listed_pickups
	if choices.size() < 2 or target is SearchFixture or player.restraint_controls or factory.aimed_spell:
		if pickup_list.visible:
			listed_pickups.clear()
			if player.crouch_pickup.is_empty():
				pickup_list.get_v_scroll_bar().value = 0
			pickup_list.hide()
			door_prompt.reset_size()
			nudge_prompt.reset_size()
			factory.perception._refresh_drawing()
		return
	var index := choices.find(target)
	if choices != listed_pickups:
		var scroll := pickup_list.get_v_scroll_bar()
		var offset := scroll.value
		var selected := pickup_list.get_selected_items()
		# Rebuilding should not scroll back to a selection the player swiped away from.
		var keep_focus := index >= 0 and not selected.is_empty() and listed_pickups.find(target) == selected[0]
		pickup_swipe.start = Vector2.INF
		listed_pickups.assign(choices)
		pickup_list.clear()
		var font := pickup_list.get_theme_font("font")
		var points := pickup_list.get_theme_font_size("font_size")
		for pickup in choices:
			var label := pickup.item.inventory_label()
			var face := Prompt.Style.stack_face(pickup.item)
			var row := pickup_list.add_item(label, face.icon)
			pickup_list.set_item_custom_fg_color(row,Prompt.Style.QualityInk[face.rarity])
			var text_width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
			var label_end := PickupIcon + pickup_list.get_theme_constant("icon_margin") + ceilf(text_width)
			pickup_list.set_item_metadata(row, label_end)
			if Prompt.Style.shows_wear(pickup.item) and label_end + 64 > PickupMinWidth - 36:
				pickup_list.set_item_tooltip(row, label + "　" + pickup.item.wear_label())
			else:
				pickup_list.set_item_tooltip_enabled(row, text_width > PickupMinWidth - 80)
		pickup_list.show()
		scroll.value = offset
		if keep_focus: pickup_list.select(index)
		factory.perception._refresh_drawing()
	if index >= 0 and not pickup_list.is_selected(index):
		pickup_list.select(index)
		pickup_list.ensure_current_is_visible()

# Keep the rows still when switching between objects at different positions.
func _place_pickup_list(center: Vector2) -> void:
	var bounds := _prompt_bounds(true)
	var gap := 4.0
	# Keep the same touch targets when the first tap hides the keyboard caps.
	var right := roundf(center.x + 66)
	var left := roundf(center.x - 66)
	var width := minf(PickupWidth, bounds.end.x - right)
	var x := right
	if width < PickupMinWidth:
		width = clampf(left - bounds.position.x, PickupMinWidth, PickupWidth)
		x = left - width
	var split := width
	var stacked := false
	if nudge_prompt.visible:
		var primary := door_prompt.keyed_width()
		var secondary := nudge_prompt.keyed_width()
		stacked = width < primary + secondary + gap
		if not stacked:
			split = clampf(roundf((width - gap) * 0.5), primary, width - gap - secondary)
		nudge_prompt.size = Vector2(width if stacked else width - gap - split, 46)
	door_prompt.size = Vector2(split, 46)
	var rows := mini(PickupRows, listed_pickups.size())
	var padding := pickup_list.get_theme_stylebox("panel").get_minimum_size().y
	var actions := door_prompt.size.y + gap
	if stacked: actions += nudge_prompt.size.y + gap
	var height := minf((PickupIcon + PickupGap) * rows + padding, bounds.size.y - actions)
	var full_height := height + actions
	var y := clampf(center.y - full_height * 0.5, bounds.position.y, bounds.end.y - full_height)
	pickup_list.size = Vector2(width, height)
	pickup_list.position = Vector2(maxf(bounds.position.x, x), y).round()
	# A hold caption with a pocket charge can be wider than the list.
	door_prompt.position = Vector2(minf(pickup_list.position.x, bounds.end.x - door_prompt.size.x), pickup_list.position.y + height + gap)
	if nudge_prompt.visible:
		var offset := Vector2(0, door_prompt.size.y + gap) if stacked else Vector2(split + gap, 0)
		nudge_prompt.position = door_prompt.position + offset

func _pickup_wheel(event: InputEvent, control: Control) -> void:
	if not pickup_list.visible and not prompt_target is SearchFixture: return
	if event is InputEventMouseButton and factory.cycle_pickup_wheel(event, prompt_target):
		control.accept_event()

func _is_stop_action(target: Node2D) -> bool:
	if target is Factory.ManaSpring: return factory.channel == target
	return target is Factory.Openable and target.is_gripped()

# A tap on a row and its action can arrive before the next HUD frame.
func _prompt_action_target() -> Node2D:
	if not pickup_list.visible:
		# Repeated taps must not trigger the inverse action before its label appears.
		if _prompt_stops != _is_stop_action(prompt_target):
			return null
		if prompt_target is HookTrial.Hook and factory.interaction_slot(prompt_target) != _prompt_slot:
			return null
		return prompt_target
	var index := pickup_list.get_selected_items()
	if index.is_empty() or index[0] >= listed_pickups.size():
		return null
	var pickup := listed_pickups[index[0]]
	return pickup if is_instance_valid(pickup) and pickup == factory.interaction_target() else null

func _prompt_input(event: InputEvent, nudge: bool) -> void:
	var extra: bool = input_device.extra_press(event)
	if not extra and not (event is InputEventMouseButton and event.is_action_pressed("move_to_pointer")): return
	var target := _prompt_action_target()
	if target and not factory.try_interact(target, &"interact" if extra else &"move_to_pointer", nudge, event.index if extra else -1):
		ui_sounds.result(false)
	(nudge_prompt if nudge else door_prompt).accept_event()

func detail_texture(tile: Variant) -> Texture2D:
	if tile is Texture2D:return tile
	if tile < 0:
		return null
	if tile in [Factory.Detail.DRONE, Factory.Detail.BOX]:
		return Factory.Patrol.portrait(Factory.Patrol.Kind.DRONE if tile == Factory.Detail.DRONE else Factory.Patrol.Kind.BOX)
	if tile == Factory.Detail.RACK:
		return preload("res://factory/art/rack.webp")
	if tile == Factory.Detail.CRATE:
		return preload("res://factory/art/case.webp")
	if tile == Factory.Detail.READER:
		return Factory.AccessDoor.Reader.ReaderArt
	if tile == Factory.Detail.KNOB:
		return preload("res://factory/art/round_knob_detail.png")
	if tile == Factory.Detail.CREVICE:
		return preload("res://factory/art/wall_crevice_detail.png")
	var texture := AtlasTexture.new()
	texture.filter_clip = true
	texture.atlas = FixtureArt
	texture.region = Rect2i(Vector2i(tile % 3, floori(tile / 3.0)) * ArtSize, ArtSize)
	return texture

static func content_icon() -> TextureRect:
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.hide()
	return icon

func show_contents(icon: TextureRect, tile: Variant, inspect_contents: bool, site: Factory.WallCrevice) -> void:
	if tile is Texture2D:
		icon.hide()
		return
	var stored: Actor.Item
	if tile == Factory.Detail.OPEN_LOCKER:
		stored = factory.locker.shelf.item
	elif tile == Factory.Detail.CREVICE and site and (inspect_contents or factory.perception.sensed.has(site.item)):
		stored = site.item
	icon.visible = stored != null
	icon.texture = stored.icon if stored else null
	if stored:
		var box := Rect2(.42,.41,.17,.23) if tile == Factory.Detail.CREVICE else Rect2(.397,.438,.116,.151)
		icon.anchor_left = box.position.x
		icon.anchor_top = box.position.y
		icon.anchor_right = box.end.x
		icon.anchor_bottom = box.end.y

func _prompt_bounds(avoid_contents := false) -> Rect2:
	var top := console.map_header.size.y
	var width := console.dock.size.x
	if avoid_contents:
		var contents: Control = factory.get("contents_panel")
		if contents and contents.visible: width = contents.position.x
	var bottom := console.field_corner().y if avoid_contents else console.dock.position.y
	return Rect2(0, top, width, bottom - top).grow(-10)

func _place_prompts(anchor: Vector2, above: bool, actor_screen: Vector2, upper_gap := 23.0) -> void:
	# Keep both choices in one column, including when the fixture card shifts them.
	var width := door_prompt.get_combined_minimum_size().x if door_prompt.visible else 0.0
	if nudge_prompt.visible:
		width = maxf(width,nudge_prompt.get_combined_minimum_size().x)
		nudge_prompt.size.x = width
	if door_prompt.visible: door_prompt.size.x = width
	var extra := nudge_prompt.size.y + 4.0 if nudge_prompt.visible else 0.0
	var group_height := door_prompt.size.y + extra if door_prompt.visible else nudge_prompt.size.y
	var bounds := _prompt_bounds(true)
	var rim: float = player.marker.jump_guide_radius() * player.get_canvas_transform().get_scale().y + 5.0
	var upper := minf(anchor.y - upper_gap, actor_screen.y - rim - (24.0 if player.invisible_left > 0 else 0.0)) - group_height
	var lower := maxf(anchor.y + 23.0, actor_screen.y + rim)
	if above and upper < bounds.position.y:
		above = lower + group_height > bounds.end.y
	elif not above and lower + group_height > bounds.end.y:
		above = upper >= bounds.position.y
	var top := upper if above else lower
	top = clampf(top, bounds.position.y, maxf(bounds.position.y, bounds.end.y - group_height))
	var x := clampf(anchor.x - width * 0.5, bounds.position.x, maxf(bounds.position.x, bounds.end.x - width))
	if info_panel.visible and prompt_target is SearchFixture:
		var card := info_panel.get_global_rect().grow(8)
		card.position -= global_position
		if card.intersects(Rect2(x, top, width, group_height)):
			if card.end.x + width <= bounds.end.x:
				x = card.end.x
			else:
				top = minf(card.end.y, bounds.end.y - group_height)
	var y := top + extra if above else top
	door_prompt.position = Vector2(x, y).round()
	if nudge_prompt.visible:
		nudge_prompt.position = Vector2(x, top if above or not door_prompt.visible else top + door_prompt.size.y + 4.0).round()

func _can_interrupt() -> bool:
	if get_tree().paused or player.menu_paused or player.movement_locked or hook_trial or $StruggleTrial.shade.visible:
		return false
	if player.escape.bead_chain > 0 or player.escape.picking or $BodyInspector.backdrop.visible:
		return false
	return _has_action()

func _has_action(include_hold := true) -> bool:
	return player.casting != null or player.bolt_pending or player.escape.target != null \
		or player.transfer_destination >= 0 or player.posture_target >= 0 or (player.bed and player.bed.transferring) \
		or (factory != null and (factory.aimed_spell != null or (include_hold and is_instance_valid(factory.hold_target)) or factory.channel != null \
		or factory.throw_button.button_pressed))

func _reset_interruption(amount: float) -> void:
	if amount == 0.0: interruption.clear()

func _on_hold_broken() -> void:
	# A new spell already owns the strip when its start signal drops the old hold.
	if interruption.visible or _has_action(false): return
	_on_disrupted(Actor.Disruption.ACTION)

func _on_disrupted(reason: Actor.Disruption) -> void:
	if get_tree().paused or player.menu_paused or player.being_escorted: return
	if reason in [Actor.Disruption.RELEASE,Actor.Disruption.MOTOR_RELEASE]:
		var area := preload("res://factory/playfield.gd").rect(size)
		interruption.disrupted(Vector2(area.get_center().x,area.size.y*.24),reason)
		return
	if not _has_action() or hook_trial or $StruggleTrial.shade.visible or $BodyInspector.backdrop.visible or player.escape.picking: return
	if factory and factory.hold_target != null and not is_instance_valid(factory.hold_target): return
	_position_strip()
	action_strip.sample(self)
	interruption.broken(action_strip,reason)

func _interrupt_action() -> void:
	if not _can_interrupt(): return
	player.cancel_current_action(false, true)
	_sync_interrupt()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_room_position = Vector2.INF
	elif what == NOTIFICATION_DRAG_END:
		_drag_interrupted = false
	elif what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_SIZE_CHANGED]:
		if is_inside_tree() and get_viewport().gui_is_dragging():
			# Removing the preview during notification traversal can invalidate the scene tree.
			_drag_interrupted = true
			_cancel_interrupted_drag.call_deferred()

func _cancel_interrupted_drag() -> void:
	if _drag_interrupted:
		_drag_interrupted = false
		if get_viewport().gui_is_dragging(): get_viewport().gui_cancel_drag()

func _input(event: InputEvent) -> void:
	# A release may arrive before the deferred cleanup, especially after an app switch.
	if _drag_interrupted or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.canceled):
		_drag_interrupted = true
		_cancel_interrupted_drag()
	if event is InputEventKey and event.pressed and not event.echo and Keys.matches(event, &"interrupt") and _can_interrupt():
		_interrupt_action()
		get_viewport().set_input_as_handled()

func _position_strip() -> void:
	var left := minf(console.spells.actions.position.x, console.side.position.x - action_strip.size.x - 12)
	action_strip.position = Vector2(left, console.shortcut_top - action_strip.size.y - 8).round()

func _sync_interrupt() -> void:
	if not _can_interrupt():
		action_strip.hide()
		interrupt_button.hide()
		return
	var key := "" if input_device.using_touch or input_device.using_gamepad else Keys.label(&"interrupt")
	if interruption.visible: interruption.clear()
	_position_strip()
	if not action_strip.visible:
		console.preview.dismiss()
	action_strip.present(self,key)

func _process(_delta: float) -> void:
	if not factory or hook_trial:
		_sync_interrupt()
		return
	prompt_target = factory.interaction_target()
	var target := prompt_target
	prompt_resolved.emit(target)
	_sync_pickup_list(target)
	var in_detail: bool = target is Factory.WallCrevice and not pickup_list.visible
	if in_detail != crevice_actions.visible:
		var prompt_parent: Control = crevice_actions if in_detail else self
		door_prompt.reparent(prompt_parent, false)
		nudge_prompt.reparent(prompt_parent, false)
		crevice_actions.visible = in_detail
	var show_nearby: bool = factory.perception.selected < 0 and not factory.perception.selected_line
	_present_fixture(factory.fixture_info(target, show_nearby) if in_detail or show_nearby else [])
	_update_prompt(target, in_detail)
	_sync_interrupt()
	if not value_feedback.changes.is_empty():
		var keep_clear := Rect2()
		if pickup_list.visible:
			keep_clear = pickup_list.get_rect()
		elif target is Factory.ManaSpring:
			keep_clear = target.get_canvas_transform() * target.survey_bounds()
		if not in_detail:
			for prompt in [door_prompt,nudge_prompt]:
				if prompt.visible:
					keep_clear = keep_clear.merge(prompt.get_rect()) if keep_clear.has_area() else prompt.get_rect()
		var contents: Control = factory.get("contents_panel")
		if contents and contents.visible:
			keep_clear = keep_clear.merge(contents.get_rect()) if keep_clear.has_area() else contents.get_rect()
		value_feedback.field_obstacle = keep_clear
	if player.position != _room_position or _on_bed != factory.bed.on_surface:
		_room_position = player.position
		_on_bed = factory.bed.on_surface
		room = floor_plan.location_at(_room_position)
		var location := tr(room)
		if _on_bed:
			room += " · 床面"
			location += tr(" · 床面")
		if console.location.text != location:
			console.location.text = location

func _present_fixture(info: Array) -> void:
	info_panel.visible = not info.is_empty()
	if info.is_empty() or info == _shown_info:
		return
	_shown_info = info
	var compact := fixture_marks.present(info)
	info_title.text = info.back().title if compact else info[0]
	height_badge.present([] if compact else info)
	info_summary.text = info[1]
	# Keep install instructions beside the action. Other descriptions live in the inspection window.
	info_summary.visible = crevice_actions.visible
	info_title.tooltip_text = info[1]
	fixture_marks.get_parent().visible = compact
	info_door_type.text = info[3] if info.size() > 3 else ""
	info_door_type.visible = not compact and not info_door_type.text.is_empty()
	nearby_lens.accessibility_name = "查看" + info_title.text

func _spring_prompt(source: Factory.ManaSpring) -> void:
	var absorbing := _prompt_stops
	var full := not absorbing and player.mana_room <= 0.000001
	var action := "已满" if full else ("停止" if absorbing else "吸收")
	var capacity: float = source.CAPACITIES[source.grade]
	var amount := "%d / %d" % [ceili(source.remaining), int(capacity)]
	door_prompt.present(input_device,action,false,not full,source.Wisp,amount,Prompt.Water,80)
	door_prompt.progress = source.remaining / capacity
	door_prompt.tooltip_text = source.title()

func _alternate_prompt(target: Node2D, slot: int, locked: bool) -> void:
	if target is Factory.Pickup:
		var nudge: int = target.nudge_slot(player)
		if nudge >= 0 and not target.relocates(player, slot):
			var label: String = target.nudge_label(player,nudge) if target is Factory.WallCrevice else "移到身侧"
			nudge_prompt.present(input_device,label,true)
			nudge_prompt.tooltip_text = ""
			nudge_prompt.show()
			return
	elif locked and target.allows_magic and not factory.hold_target:
		var spell := player.unlock_spell()
		var readout: SpellReadout = $MagicHUD.spell_readout(spell)
		nudge_prompt.present_unlock(input_device,spell,readout,player,target)
		nudge_prompt.show()
		return
	nudge_prompt.hide()

func _update_prompt(target: Node2D, in_detail: bool) -> void:
	if target:
		var slot := factory.interaction_slot(target)
		_prompt_slot = slot
		_prompt_stops = _is_stop_action(target)
		var locked_fixture := target is Factory.Openable and bool(target.has_lock)
		var cabinet := (target if target is SearchFixture else target.get_parent()) as SearchFixture
		var lock_only := locked_fixture and slot < 0
		# The cabinet card already shows the lock. Keep tool and spell actions.
		door_prompt.visible = not (lock_only and info_panel.visible and cabinet and target.passcode.is_empty())
		if target is Factory.ManaSpring:
			_spring_prompt(target)
		else:
			door_prompt.tooltip_text = ""
			var action: String = target.interaction_label(player, slot, false) if pickup_list.visible else target.interaction_label(player, slot)
			if lock_only:
				door_prompt.present(input_device,action,false,false,Prompt.Style.LockIcon)
			else:
				var icon: Texture2D = Prompt.Style.stack_face(target.item).icon if pickup_list.visible and target is Factory.Pickup and target.item else null
				if target is SearchFixture:
					var item := factory._interaction_item(target, slot)
					if item: icon = item.icon
				var inspectable: bool = target is Factory.GroundPickup and not target.concealed()
				var detail := ""
				var pocket := false
				var stack := player.pickup_stack(target.item, slot) if inspectable and slot >= 0 else -1
				if stack >= 0 and not target.relocates(player, slot):
					pocket = stack >= Actor.Inventory.Slot.size()
					detail = Prompt.Style.merge_hint(player.inventory.drag_item(stack), target.item, Actor.POCKET_COST if pocket else 0)
				var tint := Prompt.Style.Highlight if pocket else Prompt.Style.Mint
				door_prompt.present(input_device,action,not _prompt_stops and factory.needs_hold(target, slot),true,icon,detail,tint,0.0,inspectable,pocket)
		_alternate_prompt(target,slot,locked_fixture)
		var holding := target == factory.hold_target
		var secondary := holding and factory._nudging and nudge_prompt.visible
		if not target is Factory.ManaSpring:
			door_prompt.progress = factory.hold_progress() if holding and not secondary else -1.0
		nudge_prompt.progress = factory.hold_progress() if secondary else -1.0
		door_prompt.modulate.a = 0.62 if secondary else 1.0
		nudge_prompt.modulate.a = 0.62 if holding and not secondary else 1.0
		var contact: Vector2 = target.handle_toward(player.global_position) if target is Factory.Openable and not locked_fixture else target.interaction_point()
		if target.has_method("display_contact"): contact = target.display_contact(contact)
		var anchor: Vector2 = target.get_canvas_transform() * contact
		# Offset to the side opposite the actor to keep the direction marker visible.
		var actor_screen := player.get_global_transform_with_canvas().origin
		var above := actor_screen.y >= anchor.y
		if target is Factory.ManaSpring:
			# Leave the wisp, actor and rising mana values clear while channeling.
			above = anchor.y < actor_screen.y - 24.0
			var margin: float = target.survey_bounds().size.y * 0.5 * target.get_canvas_transform().get_scale().y
			anchor.y += maxf(0.0, margin - 20.0) * (-1.0 if above else 1.0)
		if cabinet:
			# Anchor the action outside the case, away from its handle.
			var bounds := cabinet.get_global_transform_with_canvas() * cabinet.frame
			anchor.y = minf(anchor.y, bounds.position.y) if above else maxf(anchor.y, bounds.end.y)
		if pickup_list.visible:
			_place_pickup_list(actor_screen)
		elif not in_detail:
			# Keep the handle prompt above the rising lock, including after the lock is removed.
			var gap := 23.0
			if target is Factory.Openable:
				gap = maxf(gap, 20.0 * target.get_canvas_transform().get_scale().y)
			_place_prompts(anchor, above, actor_screen, gap)
	else:
		nudge_prompt.hide()
		var unlocking := player.casting_scene_unlock()
		door_prompt.visible = unlocking or factory.bed.transferring
		door_prompt.modulate.a = 1.0
		if door_prompt.visible:
			door_prompt.tooltip_text = ""
			if unlocking:
				door_prompt.present(input_device,player.casting.resource_name,false,false,CommandFace.spell_texture(player.casting),"",Prompt.Style.Highlight)
				door_prompt.progress = player.cast_progress
			else:
				door_prompt.present(input_device,"下床" if factory.bed.on_surface else "上床",false,false)
				door_prompt.progress = factory.bed.elapsed / factory.bed.duration(player)
			var at := player.get_global_transform_with_canvas().origin
			_place_prompts(at, true, at)
