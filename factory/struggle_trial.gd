extends Control

const Keys := preload("res://factory/key_bindings.gd")

const Style := preload("res://factory/interface_finish.gd")
const Round := preload("res://player/balance_struggle.gd")
const Binding := Round.Binding
const Board := preload("res://factory/struggle_board.gd")
const Instrument := Board.Instrument
const SlipBoard := preload("res://factory/slip_board.gd")
const Slip := SlipBoard.Slip
const Inspector := preload("res://factory/body_inspector.gd")
signal practice_closed
signal practice_tension(item: Binding)
const TouchSticks := preload("res://factory/touch_sticks.gd")
var sticks := TouchSticks.new(TouchSticks.Mode.SIDES)
var shade := Control.new()
var board := Board.new()
var slip_board := SlipBoard.new()
var title := Label.new()
var gear_mark := Control.new()
var full_round := Control.new()
var damage_factor := Style.label("", 18, Board.CORAL)
const METHODS := [Binding.Method.STRUGGLE, Binding.Method.SLIP]
var target_slot: StringName
var target_picker := OptionButton.new()
var mode_tabs := HBoxContainer.new()
var mode_buttons: Array[Button] = []
var untie := Button.new()
var practice_mode := 0
var caption := Label.new()
var condition := preload("res://factory/restraint_meter.gd").new(Binding.Method.STRUGGLE, true)
var readout := preload("res://factory/qte_readout.gd").new()
signal effort_spent

const Voice := preload("res://factory/qte_voice.gd")
var voice := Voice.new()
var result := Label.new()
var result_row := HBoxContainer.new()
var drain := Style.label("", 18, Style.Mint)
var again := Button.new()
var close_button := Button.new()
var pause_button := Button.new()
var help_button := Button.new()
var help_sheet := preload("res://factory/qte_help.gd").new()
var settings := HBoxContainer.new()
var slip_settings := HBoxContainer.new()
var dex_slider := HSlider.new()
var slip_wear_slider := HSlider.new()
var slip_level_slider := HSlider.new()
var dex_value := Label.new()
var slip_wear_value := Label.new()
var slip_level_value := Label.new()
var strength_slider := HSlider.new()
var durability_slider := HSlider.new()
var level_slider := HSlider.new()
var strength_value := Label.new()
var durability_value := Label.new()
var level_value := Label.new()
var round_state: Round:
	get: return board.round_state
var binding: Binding
var _slip_start := 0.0
var practice_limit := 0.0
var practice_stamina := 0.0
var live := false
var was_paused := false
var suspended := false
var recheck_inputs := false
var sources := [{}, {}]
var released_until_up := [false, false]
var recoil := [0.0,0.0]
var axes := [false, false]
var mouse_keys := false
const Monitor := preload("res://factory/trial_monitor.gd")
const Head := 88.0
const Foot := 98.0
var monitor := Monitor.new()
var instrument_panel := preload("res://factory/qte_stage.gd").new()
var header := HBoxContainer.new()
var page := VBoxContainer.new()
var footer := HBoxContainer.new()
var action_row := HBoxContainer.new()
var _entry_tween: Tween
var _switching_round := false
var _release_voiced := false
var portrait := preload("res://factory/qte_portrait.gd").new()
@onready var device = $"../../../InputDevice"
@onready var inspector: Inspector = $"../BodyInspector"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspector.actor.escape.qte_started.connect(_live_round)
	inspector.actor.escape.qte_stamina_spent.connect(_on_effort_spent)
	inspector.actor.escape.forced_release.connect(_grip_lost)
	for surface: Control in [board,slip_board]:
		surface.draw.connect(_draw_release.bind(surface))
	inspector.actor.escape.qte_interrupted.connect(_on_pleasure_interrupt)
	get_parent().hero_voice.event_spoken.connect(_note_release_voice)
	# The modal still catches input across the HUD. Only shade the disabled equipment buttons.
	shade.draw.connect(func():
		var console = get_parent().console
		var dock: Control = console.dock
		var right: float = console.portrait.get_rect().end.x
		shade.draw_rect(Rect2(right,console.map_header.size.y,maxf(0,size.x-right),dock.position.y-console.map_header.size.y),Color("#080f205a"))
		shade.draw_rect(Rect2(dock.get_rect().end.x,dock.position.y,size.x-dock.size.x,dock.size.y),Monitor.INK)
	)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := instrument_panel
	shade.add_child(panel)
	panel.head = Head
	panel.add_child(monitor)
	header.add_theme_constant_override("separation", 10)
	panel.add_child(header)
	gear_mark.custom_minimum_size.x = 66
	gear_mark.draw.connect(func(): Instrument.target(gear_mark, binding))
	header.add_child(gear_mark)
	panel.add_child(portrait)
	panel.add_child(readout)
	inspector.actor.stamina_changed.connect(readout.queue_redraw)
	inspector.actor.pleasure.value_changed.connect(readout.queue_redraw.unbind(1))
	inspector.actor.stamina_changed.connect(_refresh_tabs)
	inspector.body.durability_changed.connect(_refresh_target)
	inspector.body.equipment_changed.connect(_refresh_target)
	page.add_theme_constant_override("separation", 12)
	panel.add_child(page)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_theme_constant_override("separation", 0)
	header.add_child(heading)
	title.add_theme_font_override("font", Style.Display)
	title.add_theme_color_override("font_color",Style.Gold)
	title.add_theme_font_size_override("font_size", 28)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(title)
	caption.add_theme_font_size_override("font_size", 18)
	caption.add_theme_color_override("font_color", Style.Quiet)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(caption)
	full_round.position = Vector2(82,0)
	full_round.size = Vector2(30,32)
	full_round.draw.connect(Instrument.finish_flag.bind(full_round))
	full_round.tooltip_text = "完成整轮才造成伤害"
	full_round.accessibility_name = full_round.tooltip_text
	damage_factor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	full_round.mouse_filter = Control.MOUSE_FILTER_PASS
	damage_factor.mouse_filter = Control.MOUSE_FILTER_PASS
	damage_factor.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	target_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_picker.hide()
	target_picker.fit_to_longest_item = false
	target_picker.accessibility_name = "切换挣扎目标"
	target_picker.item_selected.connect(_switch_target)
	help_button.draw.connect(Instrument.action.bind(help_button, &"help"))
	help_button.tooltip_text = "操作说明"
	help_button.accessibility_name = "操作说明"
	help_button.custom_minimum_size = Vector2(48, 40)
	help_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style(help_button)
	help_button.pressed.connect(_open_help)
	close_button.custom_minimum_size = Vector2(54, 35)
	close_button.draw.connect(func():
		if close_button.text.is_empty(): Instrument.action(close_button, &"close")
	)
	_style(close_button)
	close_button.pressed.connect(_on_end_pressed)
	mode_tabs.add_theme_constant_override("separation", 7)
	mode_tabs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(mode_tabs)
	header.add_child(pause_button)
	header.add_child(help_button)
	action_row.add_theme_constant_override("separation", 12)
	action_row.custom_minimum_size.y = 46
	page.add_child(action_row)
	action_row.add_child(target_picker)
	action_row.add_child(damage_factor)
	board.add_child(full_round)
	var mode_group := ButtonGroup.new()
	var names := ["挣扎", "滑脱"]
	for i in names.size():
		var button := Button.new()
		button.text = names[i]
		button.toggle_mode = true
		button.button_group = mode_group
		button.custom_minimum_size = Vector2(108, 50)
		_style(button)
		button.draw.connect(Instrument.tab.bind(button,i == 1))
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var selected: bool = state in ["pressed","hover_pressed"]
			var fill := Color("#214146") if selected else Color("#202a42")
			if state == "disabled": fill = Color("#161d30")
			elif state in ["hover","hover_pressed"]: fill = fill.lightened(.08)
			var skin := Style.box(fill,Color("#5eaeaa") if selected else Color("#394667"),38,4,5)
			skin.content_margin_right = 13
			button.add_theme_stylebox_override(state,skin)
		for state in ["font_pressed_color","font_hover_pressed_color"]:
			button.add_theme_color_override(state,Instrument.Active)
		button.add_theme_color_override("font_disabled_color",Color("#8b97af"))
		mode_tabs.add_child(button)
		mode_buttons.append(button)
		button.pressed.connect(_select_mode.bind(i))
	mode_buttons[0].set_pressed_no_signal(true)
	untie.text = "解开"
	untie.custom_minimum_size = Vector2(88, 50)
	_style(untie)
	Style.removal_action(untie)
	untie.pressed.connect(_start_live_method.bind(Binding.Method.UNTIE))
	mode_tabs.add_child(untie)
	settings.add_theme_constant_override("separation", 14)
	_add_slider("力量", strength_slider, strength_value, 12, 5, 7)
	_add_slider("耐久", durability_slider, durability_value, roundi(100 * Binding.MAX_TIGHTEN_RATIO), 100, 9)
	_add_slider("等级", level_slider, level_value, Binding.MAX_LEVEL, Binding.Traits.row(Binding.Kind.BELT).grade, Binding.MAX_LEVEL, 1)
	slip_settings.add_theme_constant_override("separation", 14)
	_add_slider("灵巧", dex_slider, dex_value, 10, 5, 6, 0, slip_settings)
	_add_slider("耐久", slip_wear_slider, slip_wear_value, 100, 65, 5, 0, slip_settings)
	_add_slider("等级", slip_level_slider, slip_level_value, Binding.MAX_LEVEL, 2, Binding.MAX_LEVEL, 1, slip_settings)
	page.add_child(condition)
	board.custom_minimum_size = Vector2(340,250)
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.focus_mode = Control.FOCUS_ALL
	board.accessibility_name = title.text
	page.add_child(board)
	slip_board.custom_minimum_size = board.custom_minimum_size
	slip_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slip_board.focus_mode = Control.FOCUS_ALL
	page.add_child(slip_board)
	slip_board.hide()
	page.add_child(settings)
	page.add_child(slip_settings)
	panel.add_child(voice)
	voice.mount(panel)
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	panel.add_child(footer)
	result_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_row.add_theme_constant_override("separation", 14)
	footer.add_child(result_row)
	drain.mouse_filter = Control.MOUSE_FILTER_PASS
	var drain_padding := StyleBoxEmpty.new()
	drain_padding.content_margin_left = 28
	drain.add_theme_stylebox_override("normal", drain_padding)
	drain.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	drain.draw.connect(func(): readout.Vital.symbol(drain, 0, Vector2(10, roundf(drain.size.y/2)), 21, Style.Mint))
	result_row.add_child(drain)
	footer.add_child(again)
	pause_button.draw.connect(Instrument.action.bind(pause_button, &"pause"))
	pause_button.custom_minimum_size = Vector2(48, 35)
	pause_button.accessibility_name = "暂停"
	_style(pause_button)
	pause_button.pressed.connect(_pause)
	footer.add_child(close_button)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_theme_font_size_override("font_size", 20)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_row.add_child(result)
	_style(again)
	again.add_theme_stylebox_override("normal",Style.box(Color("#205054"), Instrument.Active, 20, 6, 6))
	again.add_theme_color_override("font_color",Instrument.Active)
	again.pressed.connect(_on_again_pressed)
	for button: Button in [again, pause_button, close_button]:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	resized.connect(_fit_field)
	page.minimum_size_changed.connect(_fit_page)
	get_parent().console.dock.item_rect_changed.connect(_fit_field)
	shade.visibility_changed.connect(_field_visibility)
	shade.add_child(sticks)
	sticks.changed.connect(_touch_changed)
	shade.add_child(help_sheet)
	help_sheet.closed.connect(func(): help_button.grab_focus())
	device.changed.connect(_labels)
	_labels()
	shade.hide()

func _field_visibility() -> void:
	if not shade.is_visible_in_tree():
		monitor.stop()
		return
	monitor.visible = live
	if live: monitor.watch(get_parent())
	_fit_field()

func _fit_field() -> void:
	if not shade.is_visible_in_tree(): return
	var hud := get_parent()
	var dock: Control = hud.console.dock
	var top: float = hud.console.map_header.size.y
	if dock.size.x <= 0 or size.y <= top: return
	var extent := Vector2(dock.size.x, size.y - top)
	instrument_panel.position = Vector2(0, top)
	instrument_panel.size = extent
	var stage := instrument_panel
	var bottom := extent.y - Foot
	var left := clampf(roundf(extent.x * .407),322,518)
	var column := minf(extent.x - left - 28,740)
	var x := roundf(left + (extent.x - left - column - 28)*.5)
	header.position = Vector2(16,0)
	header.size = Vector2(extent.x - 36,Head)
	var figure_top := Head + 90
	stage.gauges = Rect2()
	if live:
		var band := clampf(roundf(extent.y*.17),126,158)
		monitor.fit(hud,Vector2(left*.56,band))
		monitor.position = Vector2(24,Head + 28 + roundf((band-monitor.size.y)*.5))
		readout.position = Vector2(monitor.get_rect().end.x+32,Head+28)
		readout.size = Vector2(left-readout.position.x-22,band)
		stage.gauges = readout.get_rect()
		figure_top = Head + 48 + band
	else:
		readout.position = Vector2(32,Head+27)
		readout.size = Vector2(left-60,42)
	portrait.position = Vector2(0,figure_top)
	portrait.size = Vector2(left,extent.y-figure_top)
	stage.hero = portrait.get_rect()
	# When the side rail is folded, the event feed sits below the mode tabs.
	var slim := size.x - extent.x < 360
	var base := bottom - 113
	var margin := clampf(extent.y - 700, 22, 55)
	var dial_top := maxf(base-500,Head + (103.0 if slim and live else margin))
	stage.dial = Rect2(x+4,dial_top,column-8,base-dial_top)
	_fit_page()
	voice.position = Vector2(x,base+9)
	voice.size = Vector2(column,bottom-base-16)
	footer.position = Vector2(x,bottom)
	footer.size = Vector2(column,Foot)
	stage.tray = footer.get_rect()
	shade.queue_redraw()
	stage.queue_redraw()

# The target picker and practice sliders can change the minimum after the first layout.
func _fit_page() -> void:
	var dial := instrument_panel.dial
	if not dial.has_area(): return
	var inset := clampf((dial.size.x - board.custom_minimum_size.x) * .5, 14, 21)
	var inside := dial.grow(-inset)
	if not inside.has_area(): return
	var room := inside.size / inside.size.max(page.get_combined_minimum_size())
	var fit := minf(room.x,room.y)
	page.scale = Vector2.ONE * fit
	page.position = inside.position
	page.size = inside.size / fit

func _add_slider(title: String, slider: HSlider, value_label: Label, maximum: int, initial: int, ticks: int, minimum := 0, container: HBoxContainer = null) -> void:
	var group := VBoxContainer.new()
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.add_theme_constant_override("separation", 0)
	(container if container else settings).add_child(group)
	var row := HBoxContainer.new()
	group.add_child(row)
	var label := Label.new()
	label.text = title
	label.add_theme_color_override("font_color", Board.METAL)
	label.add_theme_font_size_override("font_size", 18)
	value_label.add_theme_font_size_override("font_size", 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	value_label.add_theme_color_override("font_color", Board.MINT)
	row.add_child(value_label)
	slider.accessibility_name = tr(title)
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 1
	slider.value = initial
	slider.tick_count = ticks
	slider.custom_minimum_size.y = 26
	group.add_child(slider)
	slider.value_changed.connect(func(_value: float) -> void: _practice_round())

func _style(button: Button) -> void:
	button.custom_minimum_size.y = 54 if OS.has_feature("mobile") else 50
	if button in [pause_button,help_button,close_button,again]:
		var square: bool = button in [pause_button,help_button]
		for state in ["normal","hover","pressed"]:
			var color := Color("#1f2942") if state == "normal" else Color("#34466a")
			var skin := Style.box(color,Color("#536180") if state == "normal" else Style.Highlight,8 if square else 19,5,24 if square else 6)
			button.add_theme_stylebox_override(state,skin)
	button.add_theme_font_size_override("font_size", 19)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func start_practice() -> bool:
	if not preload("res://factory/build_mode.gd").allows_tools() or inspector.actor.locked or shade.visible:
		return false
	live = false
	_show_modal()
	_practice_round(true)
	return true

func _practice_round(layout_changed := false) -> void:
	if live:
		return
	var retry_was_disabled := again.disabled
	_reset_boards()
	dex_value.text = str(roundi(dex_slider.value))
	practice_limit = inspector.actor.stamina_limit
	practice_stamina = practice_limit
	if practice_mode > 0:
		binding = Binding.new(Binding.Kind.BELT, roundi(slip_level_slider.value))
		binding.receive_escape_damage(binding.original_durability * (1.0 - slip_wear_slider.value/100.0), Binding.Method.SLIP, false)
		slip_wear_value.text = "%d%%" % roundi(slip_wear_slider.value)
		slip_level_value.text = str(binding.level)
		var slip := Slip.new(binding, roundi(dex_slider.value))
		slip.hold_factor = inspector.actor.attribute_time_factor(slip.dexterity)
		slip.stroke_resolved.connect(_practice_slip_stroke)
		_set_slip(slip)
		again.disabled = slip.finished()
	else:
		var strength := roundi(strength_slider.value)
		var percent := roundi(durability_slider.value)
		binding = Binding.new(Binding.Kind.BELT, roundi(level_slider.value))
		binding.receive_escape_damage(binding.max_durability * (1.0 - percent / 100.0), Binding.Method.STRUGGLE, true)
		var stage := binding.state()
		strength_value.text = str(strength)
		durability_value.text = "%d%%" % percent
		level_value.text = str(binding.level)
		var status := ""
		if percent == 0:
			status = "耐久耗尽"
		elif stage >= Binding.State.LOOSE:
			status = Binding.STATE_NAMES[stage]
		if status.is_empty():
			var round_game := Round.new(binding, strength, randi(), roundi(dex_slider.value))
			round_game.other_region_levels = inspector.body.other_restraint_levels(target_slot)
			round_game.hold_factor = inspector.actor.action_time_factor(strength)
			round_game.zone_scored.connect(_practice_zone)
			_set_round(round_game)
		else:
			_end_label()
			board.queue_redraw()
			_show_result(status)
			result.add_theme_color_override("font_color", Board.AMBER)
		again.disabled = round_state == null
	_refresh_target(layout_changed or again.disabled != retry_was_disabled)

func _live_round() -> void:
	var escape := inspector.actor.escape
	present_round(escape.slot, escape.target, escape.balance, escape.slip_round)
	_say(Voice.Beat.BEGIN)

func present_round(slot: StringName, item: Binding, game: Round, slip: Slip) -> void:
	live = true
	_release_voiced = false
	binding = item
	_show_modal(slot)
	if slip:
		_slip_start = binding.slip_durability
		_set_slip(slip)
	else:
		_set_round(game)
		if game.phase == Round.Phase.FINISHED:
			_show_summary()
	_refresh_target(true)

func _show_modal(slot: StringName = &"") -> void:
	pause_button.visible = live
	if live:
		inspector.set_live_action(true)
	else:
		was_paused = get_tree().paused
		get_tree().paused = true
	inspector.hide()
	target_slot = slot if live else inspector.selected
	portrait.present(inspector.body, target_slot, binding if live else null)
	shade.show()
	if not _switching_round:
		if _entry_tween and _entry_tween.is_valid():
			_entry_tween.kill()
		_entry_tween = Style.reveal(instrument_panel)
	suspended = false
	_sync_triggers()
	_layout_mode()
	_active_board().grab_focus()

func _select_mode(index: int) -> void:
	if index == int(slip_board.visible):
		return
	if live:
		_start_live_method(METHODS[index])
		return
	practice_mode = index
	_layout_mode()
	_practice_round(true)

func _on_again_pressed() -> void:
	if not again.visible or again.disabled:
		return
	if live:
		_start_live_method(Binding.Method.STRUGGLE)
	else:
		_practice_round()

func _start_live_method(way: Binding.Method) -> void:
	var point := target_slot
	var previous := binding
	if inspector.body.binding_at(point) != previous or not inspector.actor.escape.can_choose_qte_method(point, way):
		_refresh_tabs()
		return
	_restart_round(point, way, previous)

func _restart_round(point: StringName, way: Binding.Method, previous: Binding = null) -> void:
	# The old action settles and the next starts synchronously in the same modal.
	_switching_round = true
	_close()
	if not previous or inspector.body.binding_at(point) == previous:
		if not previous or inspector.selected != point:
			inspector._select(point)
		inspector._act(way)
	_switching_round = false

func _active_board() -> Control:
	return slip_board if (inspector.actor.escape.slip_round != null if live else practice_mode > 0) else board

func _layout_mode() -> void:
	var is_slip := _active_board() == slip_board
	var mode := "滑脱" if is_slip else "挣扎"
	_active_board().accessibility_name = mode
	var dex_group := dex_slider.get_parent()
	var container := slip_settings if is_slip else settings
	if dex_group.get_parent() != container:
		dex_group.reparent(container, false)
		container.move_child(dex_group, 0 if is_slip else 1)
	settings.visible = not live and not is_slip
	slip_settings.visible = not live and is_slip
	board.visible = not is_slip
	slip_board.visible = is_slip
	again.visible = not live
	readout.player = inspector.actor if live else null
	_fit_field()
	_labels()

func _refresh_target(layout_changed := false) -> void:
	if not shade.visible or not binding:
		return
	var level := tr("%d 级") % binding.level if binding.level else tr("无等级")
	title.text = binding.display_name
	condition.method = METHODS[int(slip_board.visible)]
	condition.display(binding, live and inspector.body.binding_at(target_slot) != binding)
	caption.text = ("" if live else tr("练习 · ")) + inspector.full_site_label(target_slot)
	if live and inspector.body.binding_at(target_slot) == binding:
		var support := inspector.actor.environment_at(target_slot)
		if slip_board.visible and support.y:
			caption.text += tr(" · 灵巧 +%d") % support.y
		elif not slip_board.visible and support.x:
			caption.text += tr(" · 力量 +%d") % support.x
		if binding.wet_left > 0.0: caption.text += tr(" · 湿紧")
	gear_mark.tooltip_text = level
	gear_mark.accessibility_name = level
	gear_mark.queue_redraw()
	var playing := round_state != null and round_state.phase != Round.Phase.FINISHED
	full_round.visible = playing and round_state.full_round_only
	_refresh_target_picker()
	damage_factor.custom_minimum_size.x = 130 if damage_factor.visible else 0
	action_row.visible = target_picker.visible
	if slip_board.trial:
		_refresh_slip_result(slip_board.trial)
	elif playing:
		_show_drain(Round.DRAIN)
	elif not live and not round_state and binding.durability > 0.0:
		_show_drain(inspector.actor.escape.FINISH_DRAIN)
	else:
		drain.hide()
	_refresh_tabs(layout_changed)

func _show_drain(rate: float) -> void:
	if live: rate *= inspector.actor.escape.effort_factor()
	drain.text = "−%s/s" % String.num(rate * inspector.body.stamina_cost_factor, 2).trim_suffix(".0")
	drain.tooltip_text = "持续滑脱消耗体力" if slip_board.visible else "持续挣扎消耗体力"
	drain.accessibility_name = drain.tooltip_text + " " + drain.text
	drain.show()

func _refresh_target_picker() -> void:
	damage_factor.hide()
	target_picker.visible = live and board.visible and inspector.body.in_armbinder_contest(target_slot)
	if not target_picker.visible:
		return
	var body := inspector.body
	var choices := body.arm_struggle_choices(inspector.actor.struggle_strength_at)
	target_picker.clear()
	if choices.is_empty():
		target_picker.hide()
		return
	var highest: float = choices.values().max()
	var index := -1
	for point in choices:
		var label: String = inspector.names_by_point[point]
		var ratio := choices[point]
		target_picker.add_item("%s · %s%% %s" % [label, String.num(100.0 * ratio, 1).trim_suffix(".0"), "★" if is_equal_approx(ratio, highest) else ""])
		target_picker.set_item_metadata(target_picker.item_count - 1, point)
		if point == target_slot:
			index = target_picker.item_count - 1
	target_picker.select(index)
	target_picker.tooltip_text = "只有 ★ 部位的挣扎能造成伤害"
	if body.binding_at(target_slot) == binding:
		var factor := body.arm_choice_factor(target_slot, choices)
		if factor < 1.0:
			damage_factor.text = tr("伤害 × %d%%") % roundi(100.0 * factor)
			damage_factor.show()

func _switch_target(index: int) -> void:
	if live and inspector.actor.recovery_stage() < inspector.actor.Recovery.ACTION: return
	var point: StringName = target_picker.get_item_metadata(index)
	if point == target_slot or not inspector.body.arm_struggle_choices(inspector.actor.struggle_strength_at).has(point):
		return
	_restart_round(point, Binding.Method.STRUGGLE)

func _refresh_tabs(layout_changed := false) -> void:
	if not shade.visible or not binding:
		return
	var blocked := live and inspector.actor.recovery_stage() < inspector.actor.Recovery.ACTION
	if target_picker.disabled != blocked:
		target_picker.disabled = blocked
		layout_changed = true
	var same_target := not live or inspector.body.binding_at(target_slot) == binding
	var removable := live and same_target and inspector.actor.escape.can_choose_qte_method(target_slot, Binding.Method.UNTIE)
	if untie.visible != removable:
		untie.visible = removable
		layout_changed = true
	for i in mode_buttons.size():
		var button := mode_buttons[i]
		var disabled := live and (not same_target or not inspector.actor.escape.can_choose_qte_method(target_slot, METHODS[i]))
		if button.disabled != disabled:
			button.disabled = disabled
			layout_changed = true
		button.set_pressed_no_signal(i == int(slip_board.visible))
	if live:
		var settled := round_state != null and round_state.phase == Round.Phase.FINISHED
		var can_repeat := settled and same_target
		if again.visible != can_repeat or again.disabled != mode_buttons[0].disabled:
			again.visible = can_repeat
			again.disabled = mode_buttons[0].disabled
			layout_changed = true
	if layout_changed:
		_wire_focus()

func _wire_focus() -> void:
	var controls: Array[Control] = [help_button]
	for button in mode_buttons:
		if not button.disabled:
			controls.append(button)
	if untie.visible: controls.append(untie)
	if target_picker.visible and not target_picker.disabled:
		controls.append(target_picker)
	controls.append(_active_board())
	if settings.visible:
		controls.append_array([strength_slider, dex_slider, durability_slider, level_slider])
	if slip_settings.visible:
		controls.append_array([dex_slider, slip_wear_slider, slip_level_slider])
	if again.visible and not again.disabled:
		controls.append(again)
	if live: controls.append(pause_button)
	controls.append(close_button)
	for i in controls.size():
		var c := controls[i]
		c.focus_next = c.get_path_to(controls[(i+1) % controls.size()])
		c.focus_previous = c.get_path_to(controls[posmod(i-1,controls.size())])
		c.focus_neighbor_right = c.focus_next
		c.focus_neighbor_left = c.focus_previous
		c.focus_neighbor_bottom = c.focus_next
		c.focus_neighbor_top = c.focus_previous

func _show_result(words: String) -> void:
	result.text = words
	result.visible = not words.is_empty()

func _end_label(action := "") -> void:
	close_button.text = action
	close_button.accessibility_name = action if action else "关闭"
	close_button.tooltip_text = "" if action else close_button.accessibility_name

func _set_round(value: Round) -> void:
	_end_label("结束本轮")
	board.round_state = value
	value.zone_scored.connect(_scored_line)
	value.hold_lost.connect(_missed_line)
	if not live: _say(Voice.Beat.BEGIN)
	board.flash = 0.0
	_refresh_readout()
	board.queue_redraw()
	_show_result("")
	result.add_theme_color_override("font_color", Board.METAL)

func _say(beat: Voice.Beat) -> void:
	var still_bound: bool = inspector.body.has_bindings() if live else beat != Voice.Beat.FREED
	voice.say(beat, binding.state(METHODS[int(slip_board.visible)]), inspector.actor, still_bound)

# Removal emits its mouth line synchronously, before the scoring callback chooses a line.
func _note_release_voice(family: StringName, _take: int, _seconds: float) -> void:
	if live and family == &"gag_off" and inspector.body.binding_at(target_slot) != binding:
		_release_voiced = true

func _scored_line() -> void:
	var freed := inspector.body.binding_at(target_slot) != binding if live else binding.remaining_for(METHODS[int(slip_board.visible)]) <= 0.0
	# The mouth release already has its own voice and matching caption.
	if live and _release_voiced:
		return
	_say(Voice.Beat.FREED if freed else Voice.Beat.PROGRESS)

func _grip_lost(side: int) -> void:
	released_until_up[side] = not sources[side].is_empty()
	recoil[side] = 1.0
	_active_board().queue_redraw()

func _draw_release(surface: Control) -> void:
	for side in 2:
		if not released_until_up[side] and recoil[side] <= 0.0: continue
		var at: Vector2 = surface.key_origin(side)+Vector2(0,16)
		var key := Rect2(at-Vector2(55,26),Vector2(110,52))
		Instrument.released(surface,key,recoil[side])

func _on_pleasure_interrupt() -> void:
	if live and shade.visible:
		_say(Voice.Beat.INTERRUPTED)

func _missed_line() -> void:
	if not (voice.pulse and voice.pulse.is_running()):
		_say(Voice.Beat.MISS)

func _practice_zone() -> void:
	var damage := minf(round_state.zone_damage(), binding.max_durability)
	binding.receive_escape_damage(damage, Binding.Method.STRUGGLE, true)
	if damage > 0.0:
		practice_tension.emit(binding)
	round_state.result_damage += damage
	if binding.durability <= 0.0:
		round_state.phase = Round.Phase.FINISHED
	_refresh_target()

func _practice_slip_stroke(grade: Slip.Grade) -> void:
	var slip := slip_board.trial
	var damage := Slip.damage_for(grade, binding, slip.dexterity)
	if damage != 0.0:
		binding.receive_escape_damage(damage, Binding.Method.SLIP, true)
		_refresh_target()

func _set_slip(slip: Slip) -> void:
	slip_board.trial = slip
	if not live: _say(Voice.Beat.BEGIN)
	_refresh_readout()
	slip.stroke_resolved.connect(_slip_sound)
	_end_label("结束滑脱" if live else "结束练习")
	result.add_theme_color_override("font_color", Board.METAL)
	slip_board.queue_redraw()

func _slip_sound(grade: Slip.Grade) -> void:
	if grade == Slip.Grade.CLEAN:
		_scored_line()
	else:
		_say(Voice.Beat.MISS)
	get_parent().ui_sounds.result(grade == Slip.Grade.CLEAN)

func _refresh_slip_result(slip: Slip) -> void:
	if slip.finished():
		drain.hide()
		var stage := slip.binding.state(Binding.Method.SLIP)
		if slip.exhausted:
			_show_result("体力不足")
		elif slip.binding.slip_floor_ratio() > 0.0 and slip.binding.slip_room() <= 0.000001:
			_show_result("需先松开加固带")
		elif stage >= Binding.State.LOOSE:
			_show_drain(inspector.actor.escape.FINISH_DRAIN)
			_show_result(Binding.STATE_NAMES[stage])
		else:
			_show_result(tr("任一耐久 ≤ %d%% 可滑脱") % roundi(100 * slip.binding.effective_slip_threshold(slip.dexterity)))
		result.add_theme_color_override("font_color", Board.MINT if stage >= Binding.State.LOOSE else Board.CORAL)
	else:
		_show_drain(Slip.STAMINA_RATE)
		_show_result("")

func _on_end_pressed() -> void:
	if round_state and round_state.phase != Round.Phase.FINISHED:
		if live and inspector.actor.escape.balance != round_state:
			_close()
		else:
			_finish_round(true)
	else:
		_close()

func _finish_round(abandoned := false) -> void:
	portrait.reset()
	if live:
		if inspector.actor.escape.balance == round_state:
			inspector.actor.escape.finish_balance()
	else:
		round_state.phase = Round.Phase.FINISHED
	_clear_inputs()
	_refresh_target()
	if untie.visible:
		untie.grab_focus()
	elif live and again.visible and not again.disabled:
		again.grab_focus()
	var earned := round_state.result_damage
	if earned <= 0.0:
		_say(Voice.Beat.MISS)
	elif abandoned or (inspector.actor.stamina <= 0.0 if live else practice_stamina <= 0.0):
		_say(Voice.Beat.REST)
	if earned == 0:
		get_parent().ui_sounds.result(false)
	var words := _show_summary()
	if live and inspector.body.binding_at(target_slot) == binding:
		var site: String = inspector.names_by_point[target_slot]
		inspector.actor.report_action("%s · %s" % [tr(binding.target_name(target_slot, site)), words], &"info", binding, tr(site) + " · " + words)

func _show_summary() -> String:
	_end_label()
	drain.hide()
	var earned := round_state.result_damage
	var loss := String.num(earned, 2).trim_suffix(".0")
	_show_result(tr("耐久 −%s") % loss if earned > 0 else "没能挣松")
	result.add_theme_color_override("font_color", Board.MINT if earned > 0 else Board.DIM)
	board.queue_redraw()
	return tr("耐久减少 %s") % loss if earned > 0 else tr("没能挣松")

func _close() -> void:
	help_sheet.hide()
	var was_slip := slip_board.trial != null
	if live and was_slip and inspector.body.binding_at(target_slot) == binding:
		var change := _slip_start - binding.slip_durability
		if not is_zero_approx(change):
			var outcome := tr("松动了") if change > 0 else tr("收紧了")
			var site: String = inspector.names_by_point[target_slot]
			inspector.actor.report_action((tr("%s松动了") if change > 0 else tr("%s收紧了")) % tr(binding.target_name(target_slot, site)), &"info", binding, tr(site) + " · " + outcome)
	if live and was_slip and inspector.actor.escape.slip_round == slip_board.trial:
		inspector.actor.escape.cancel()
	elif live and round_state and inspector.actor.escape.balance == round_state:
		inspector.actor.escape.finish_balance()
	_reset_boards()
	shade.hide()
	inspector.show()
	if live:
		inspector.set_live_action(false)
	else:
		get_tree().paused = was_paused
	if live and inspector.backdrop.visible:
		inspector._refresh_selected()
		if inspector.untie.is_visible_in_tree() and not inspector.untie.disabled:
			inspector.untie.grab_focus()
		elif was_slip and inspector.slip.is_visible_in_tree() and not inspector.slip.disabled:
			inspector.slip.grab_focus()
		elif inspector.struggle.is_visible_in_tree() and not inspector.struggle.disabled:
			inspector.struggle.grab_focus()
		else:
			inspector.close_button.grab_focus()
	else:
		get_viewport().gui_release_focus()
	var was_practice := not live
	live = false
	binding = null
	if was_practice:
		practice_closed.emit()

func _refresh_readout() -> void:
	readout.balance = round_state
	readout.slip = slip_board.trial
	readout.visible = round_state != null or slip_board.trial != null
	if not live and readout.visible:
		readout.practice_fraction = practice_stamina / practice_limit
	readout.queue_redraw()

func _reset_boards() -> void:
	voice.reset()
	portrait.reset()
	_clear_inputs()
	board.round_state = null
	slip_board.trial = null
	_refresh_readout()

func _labels() -> void:
	var pad: bool = device.using_gamepad
	again.text = "继续挣扎" if live else tr("重试　%s") % ("Y" if pad else Keys.label(&"retry"))
	board.set_controls(device.using_touch, pad, mouse_keys)
	if device.using_touch:
		again.text = "继续挣扎" if live else "重试"
	pause_button.tooltip_text = "暂停" if device.using_touch else tr("暂停　") + Keys.label(&"trial_pause")
	slip_board.keys = board.keys
	slip_board.accessibility_description = board.accessibility_description
	slip_board.queue_redraw()

func _set_input(side: int, source: StringName, down: bool) -> void:
	if suspended or (not round_state and not slip_board.trial):
		return
	if down:
		sources[side][source] = true
	else:
		sources[side].erase(source)
	var held: bool = not sources[side].is_empty()
	if released_until_up[side]:
		released_until_up[side] = held
		if not held: _active_board().queue_redraw()
		return
	if held: recoil[side] = 0.0
	if slip_board.trial:
		slip_board.trial.press(side, held)
		slip_board.queue_redraw()
	else:
		round_state.press(side, held)

func _clear_inputs() -> void:
	sticks.clear()
	if slip_board.trial:
		slip_board.trial.clear_input()
		slip_board.queue_redraw()
	for i in 2:
		released_until_up[i] = false
		recoil[i] = 0.0
		sources[i].clear()
		if round_state:
			round_state.press(i, false)

func _open_help() -> void:
	_clear_inputs()
	help_sheet.present(_active_board() == slip_board, device.using_touch, round_state and round_state.full_round_only)

func _trigger_down(side: int, pressure: float) -> bool:
	return pressure > (0.28 if axes[side] else 0.55)

func _sync_triggers() -> void:
	# Opening or refocusing the modal may follow a release delivered to another window.
	var devices := Input.get_connected_joypads()
	for side in 2:
		var axis := JOY_AXIS_TRIGGER_LEFT if side == 0 else JOY_AXIS_TRIGGER_RIGHT
		var pressure := 0.0
		for id in devices:
			pressure = maxf(pressure, Input.get_joy_axis(id, axis))
		axes[side] = _trigger_down(side, pressure)

func _pause() -> void:
	get_parent().get_node("PauseMenu").pause_trial(self)

func resume_from_menu() -> void:
	recheck_inputs = true

func _recheck_inputs() -> void:
	# Reconcile missed releases only when simulation resumes.
	recheck_inputs = false
	_sync_triggers()
	for side in 2:
		if not sticks.held(-1.0 if side == 0 else 1.0): sources[side].erase(&"touch")
		if not axes[side]: sources[side].erase(&"pad")
		if not Input.is_physical_key_pressed(Keys.bindings[Keys.Movement[side]]): sources[side].erase(&"key")
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT if side == 0 else MOUSE_BUTTON_RIGHT): sources[side].erase(&"mouse")
		if sources[side].is_empty():
			_set_input(side, &"key", false)

func _touch_changed(_axis: Vector2) -> void:
	if not can_process() or inspector.actor.menu_paused: return
	for side in 2:
		var down := sticks.held(-1.0 if side == 0 else 1.0)
		if sources[side].has(&"touch") != down:
			_set_input(side, &"touch", down)

func _touch_control(point: Vector2) -> bool:
	for control: Control in [help_button,mode_tabs,target_picker,settings,slip_settings,again,pause_button,close_button]:
		if control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			return true
	return false

func _input(event: InputEvent) -> void:
	if not shade.visible:
		return
	if suspended:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var side := int(event.axis == JOY_AXIS_TRIGGER_RIGHT)
		var down := _trigger_down(side, event.axis_value)
		if axes[side] != down:
			axes[side] = down
			if not help_sheet.visible:
				_set_input(side, &"pad", down)
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	if help_sheet.visible:
		if event.is_action_pressed("ui_cancel") or (pad and pad.button_index == JOY_BUTTON_B and pad.pressed):
			help_sheet.dismiss()
		elif event is InputEventMouse or event.is_action("ui_accept"):
			return
		get_viewport().set_input_as_handled()
		return
	# Godot emits a left mouse event before the first touch. Keep it for buttons only.
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and _active_board().get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event is InputEventScreenTouch and event.pressed:
			if not instrument_panel.get_global_rect().has_point(event.position) or _touch_control(event.position): return
			var side := Instrument.touch_side(_active_board(),event.position)
			if side >= 0:
				sticks.press_side(event.index,side)
				return
		sticks.touch(event)
		return
	if live and ((key and key.pressed and not key.echo and Keys.matches(key, &"trial_pause")) or (pad and pad.pressed and pad.button_index == JOY_BUTTON_START)):
		_pause()
	elif event.is_action_pressed("ui_cancel") or (pad and pad.button_index == JOY_BUTTON_B and pad.pressed):
		if live:
			_on_end_pressed()
		else:
			_close()
	elif key and (Keys.matches(key,&"move_west") or Keys.matches(key,&"move_east") or Keys.matches(key,&"retry")):
		if not key.echo:
			if Keys.matches(key,&"retry"):
				if key.pressed:
					_on_again_pressed()
			else:
				if mouse_keys:
					mouse_keys = false
					_labels()
				_set_input(int(Keys.matches(key,&"move_east")), &"key", key.pressed)
	elif pad and pad.button_index == JOY_BUTTON_Y:
		if pad.pressed:
			_on_again_pressed()
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var side := int(event.button_index == MOUSE_BUTTON_RIGHT)
		if slip_board.trial and not event.pressed and sources[side].has(&"mouse") and close_button.get_global_rect().has_point(event.position):
			_close()
			get_viewport().set_input_as_handled()
			return
		if (event.pressed and not _active_board().get_global_rect().has_point(event.position)) or (not event.pressed and not sources[side].has(&"mouse")):
			return
		if not mouse_keys:
			mouse_keys = true
			_labels()
		_set_input(side, &"mouse", event.pressed)
	elif not event.is_action("inspect_body"):
		return
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): _refresh_target()
	if what not in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN] or not is_node_ready() or not shade.visible or inspector.actor.menu_paused:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		suspended = true
		_clear_inputs()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_sync_triggers()
		suspended = false

func _physics_process(delta: float) -> void:
	if not shade.visible or suspended or help_sheet.visible:
		return
	if recheck_inputs:
		_recheck_inputs()
	if live and not get_tree().paused:
		for i in 2:
			if recoil[i] > 0.0:
				recoil[i] = maxf(0.0,recoil[i]-delta*2.6)
				_active_board().queue_redraw()
	_advance_round(delta)
	if shade.visible and portrait.visible:
		portrait.advance(delta)

func _pay_practice(cost: float) -> void:
	if cost <= 0.0:
		return
	cost = minf(practice_stamina, cost * inspector.body.stamina_cost_factor)
	practice_stamina -= cost
	readout.practice_fraction = practice_stamina / practice_limit
	readout.queue_redraw()
	_on_effort_spent(cost)

func _on_effort_spent(cost: float) -> void:
	if cost > 0.0:
		portrait.on_stamina_spent(cost)
		effort_spent.emit()

func _advance_round(delta: float) -> void:
	if live and inspector.actor.balance.checking():
		_close()
		return
	if live and (get_tree().paused or inspector.actor.locked):
		return
	var slip := slip_board.trial
	if slip:
		var redraw := slip.needs_frame()
		var dexterity := slip.dexterity
		var exhausted := slip.exhausted
		if live:
			var escape := inspector.actor.escape
			if escape.slip_round == slip:
				escape.advance(delta)
			if not shade.visible:
				return
			if escape.slip_round != slip:
				_close()
				return
		elif redraw:
			_pay_practice(slip.advance(delta, inspector.actor.stamina_budget(practice_stamina)))
		if slip.dexterity != dexterity:
			readout.queue_redraw()
			redraw = true
		if slip.exhausted != exhausted:
			_refresh_slip_result(slip)
		if redraw:
			slip_board.queue_redraw()
		return
	if not round_state or round_state.phase == Round.Phase.FINISHED:
		return
	var scored := round_state.scored_steps()
	var before := round_state.ends
	var strength := round_state.strength
	var scoring_side := -1 if round_state.is_final_pair() else round_state.active_side
	if live:
		if inspector.actor.escape.balance != round_state:
			_close()
			return
		inspector.actor.escape.advance(delta)
		if not shade.visible:
			return
		if round_state.phase != Round.Phase.FINISHED and inspector.actor.escape.balance == null:
			_close()
			return
	else:
		_pay_practice(round_state.advance(delta, inspector.actor.stamina_budget(practice_stamina)))
	if round_state.strength != strength:
		readout.queue_redraw()
	if round_state.scored_steps() > scored:
		board.score_pulse(before, scoring_side)
		get_parent().ui_sounds.result(true)
	if round_state.phase == Round.Phase.FINISHED:
		_finish_round()
	if round_state.phase != Round.Phase.READY:
		board.queue_redraw()

