extends ColorRect

signal closed
signal lighting_changed
signal interface_changed
signal opacity_changed(percent: Vector2i)

const DisplayOptions := preload("res://factory/display_options.gd")

const Mix := preload("res://factory/audio_mix.gd")
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")
const Dial := preload("res://factory/art/alert_dial.svg")
const SAMPLES := {
	&"Voice": [preload("res://factory/audio/albion/field/sense/1-01.wav"), -5.0],
	&"Motor": [preload("res://player/vibration/a1.wav"), -12.0],
	&"Speaker": [preload("res://factory/audio/speaker/rain-love.ogg"), -12.0],
	&"Effects": [preload("res://factory/audio/field/unlock.wav"), -10.0],
	&"Interface": [preload("res://factory/audio/ui_success.wav"), -9.0]
}

var preview := AudioStreamPlayer.new()
var cutoff := Timer.new()
var commit := Timer.new()
var sliders := {}
var mutes := {}
var tests := {}
var dirty := false
var _restore := {}
var compare: Button
var _opening := {}
var _edited := {}
var _selected := &"Master"
var reset_button: Button
var _before_reset := {}
var _resetting := false
var readouts := {}
var _pulses := {}
var _dragging: HSlider
var _playing: StringName
var _duration := 0.0
var _peak := 0.0
var _bus := 0
var audio_page := VBoxContainer.new()
var keyboard := preload("res://factory/keyboard_menu.gd").new()
var sound_tab: Button
var keys_tab: Button
var video_tab: Button
var video_page := VBoxContainer.new()
var frame_choices: Array[Button] = []
var scale_choices: Array[Button] = []
var reset_minimap: Button
var opacity_sliders: Array[HSlider] = []
var _opacity_dirty := false
var notice: Label
var qualities: Array[Button] = []
var tabs: Array[Button] = []

func _ready() -> void:
	name = "AudioMenu"
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color.TRANSPARENT if get_parent() is ColorRect else Color("#0c1023ad")
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"), 18)
	Mix.route(&"Master")
	add_child(preview)
	for timer in [cutoff, commit]:
		timer.one_shot = true
		add_child(timer)
	set_process(false)
	cutoff.timeout.connect(_stop_preview)
	preview.finished.connect(_stop_preview)
	commit.timeout.connect(_save)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	Night.frame(panel)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var header := Style.print_header(column)
	column.custom_minimum_size.x = 700
	var title := Style.label("设置", 30, Style.Print, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	compare = _button(header,"用原值",110)
	compare.pressed.connect(_compare)
	header.add_child(keyboard.lookup)
	sound_tab = _button(header, "音量", 110)
	keys_tab = _button(header, "按键", 110)
	video_tab = _button(header, "画面", 110)
	tabs = [sound_tab,keys_tab,video_tab]
	for tab in tabs:
		tab.toggle_mode = true
		tab.add_theme_color_override("font_pressed_color",Night.Gold)
		tab.pressed.connect(_page.bind(tab))
	_button(header, "返回", 90).pressed.connect(_back)
	column.add_child(audio_page)
	audio_page.add_theme_constant_override("separation",14)
	column.add_child(keyboard)
	# Keep the tab strip under the pointer when switching pages.
	column.add_child(video_page)
	_make_video_page()
	for page in [audio_page,keyboard,video_page]: page.custom_minimum_size.y = 500
	_page(sound_tab)
	for key: StringName in Mix.CHANNELS:
		_row(audio_page, key)
		if key == &"Master": audio_page.add_child(HSeparator.new())
	_opening = _snapshot()
	_refresh_tests()
	sliders[&"Master"].grab_focus()

func _page(selected: Button) -> void:
	_stop_preview()
	keyboard.stop()
	compare.visible = selected == sound_tab
	keyboard.lookup.visible = selected == keys_tab
	for i in tabs.size():
		var active := tabs[i] == selected
		var page: Control = [audio_page,keyboard,video_page][i]
		if active and not page.visible: Style.reveal(page)
		page.visible = active
		tabs[i].set_pressed_no_signal(active)

func _make_video_page() -> void:
	video_page.add_theme_constant_override("separation",6)
	var header := HBoxContainer.new()
	video_page.add_child(header)
	var title := Style.label("场景光影",25,Style.Print,true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	notice = Style.label("",18,Night.Gold)
	header.add_child(notice)
	var choices := [
		["原版","像素原色 · 低显卡负载"],
		["均衡","动态光照、接触阴影和环境反射"],
		["精细","精细光影、金属地面反射"]
	]
	var group := ButtonGroup.new()
	for level in choices.size():
		var option := _button(video_page,"",0)
		qualities.append(option)
		option.toggle_mode = true
		option.button_group = group
		option.button_pressed = level == DisplayOptions.scene_quality
		option.size_flags_vertical = SIZE_EXPAND_FILL
		option.accessibility_name = choices[level][0]
		var copy := HBoxContainer.new()
		copy.mouse_filter = MOUSE_FILTER_IGNORE
		copy.add_theme_constant_override("separation",14)
		option.add_child(copy)
		copy.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		copy.offset_left = 84
		copy.offset_right = -64
		var label := Style.label(choices[level][0],24,Style.Print,true)
		label.custom_minimum_size.x = 110
		copy.add_child(label)
		var description := Style.label(choices[level][1],18,Style.Paper)
		description.size_flags_horizontal = SIZE_EXPAND_FILL
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(description)
		option.draw.connect(_draw_lighting.bind(option,level))
		option.pressed.connect(func():
			if level == DisplayOptions.scene_quality: return
			var saved := DisplayOptions.store_option("map","lighting",level)
			notice.text = "" if saved else "本次生效，尚未保存"
			lighting_changed.emit()
		)
	video_page.add_child(HSeparator.new())
	var limits := _choice_row("帧率上限")
	var rates := ButtonGroup.new()
	for limit: int in DisplayOptions.FRAME_LIMITS:
		var choice := _choice(limits,rates,str(limit) if limit else "不限帧",limit == Engine.max_fps)
		frame_choices.append(choice)
		choice.pressed.connect(func():
			if limit == Engine.max_fps: return
			var saved := DisplayOptions.store_option("window","max_fps",limit)
			notice.text = "" if saved else "本次生效，尚未保存"
		)
	var sizes := _choice_row("局内界面")
	var scales := ButtonGroup.new()
	for percent: int in DisplayOptions.UI_SIZES:
		var choice := _choice(sizes,scales,"%d%%"%percent,percent == DisplayOptions.ui_percent)
		scale_choices.append(choice)
		choice.pressed.connect(func():
			if percent == DisplayOptions.ui_percent: return
			var saved := DisplayOptions.store_option("interface","percent",percent)
			notice.text = "" if saved else "本次生效，尚未保存"
			interface_changed.emit()
		)
	var bars := HBoxContainer.new()
	bars.add_theme_constant_override("separation",32)
	video_page.add_child(bars)
	_opacity_control(bars,"底栏不透明度",Vector2i.AXIS_X)
	_opacity_control(bars,"右栏不透明度",Vector2i.AXIS_Y)
	var mini := HBoxContainer.new()
	mini.add_theme_constant_override("separation",24)
	video_page.add_child(mini)
	var map_title := Style.label("小地图",23,Style.Print,true)
	map_title.size_flags_horizontal = SIZE_EXPAND_FILL
	mini.add_child(map_title)
	reset_minimap = _button(mini,"恢复默认",140)
	reset_minimap.pressed.connect(func():
		var saved := DisplayOptions.store_option("interface","minimap",DisplayOptions.DEFAULT_MAP)
		notice.text = "" if saved else "本次生效，尚未保存"
		interface_changed.emit()
	)

func _choice_row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	video_page.add_child(row)
	var caption := Style.label(title,23,Style.Print,true)
	caption.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(caption)
	return row

func _choice(row: HBoxContainer, group: ButtonGroup, caption: String, selected: bool) -> Button:
	var button := _button(row,caption,98)
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = selected
	button.add_theme_color_override("font_pressed_color",Night.Gold)
	return button

func _opacity_control(row: HBoxContainer, caption: String, axis: int) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",0)
	row.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Style.label(caption,21,Style.Print,true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var readout := Style.label("",21,Night.Gold)
	header.add_child(readout)
	var slider := HSlider.new()
	opacity_sliders.append(slider)
	slider.accessibility_name = caption
	slider.custom_minimum_size.y = 48
	slider.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	slider.value = DisplayOptions.hud_opacity[axis]
	readout.text = "%d%%" % slider.value
	slider.scrollable = false
	slider.gui_input.connect(_wheel.bind(slider))
	_style_slider(slider,Night.Gold)
	slider.value_changed.connect(func(value: float):
		readout.text = "%d%%" % value
		DisplayOptions.hud_opacity[axis] = int(value)
		opacity_changed.emit(DisplayOptions.hud_opacity)
		_opacity_dirty = true
		commit.start(0.35)
	)
	column.add_child(slider)

func _draw_lighting(button: Button, level: int) -> void:
	var tone := Night.Gold if button.button_pressed else Night.Violet
	var center := Vector2(53,button.size.y*.5)
	var mark := Vector2(button.size.x-40,center.y)
	button.draw_arc(mark,11,0,TAU,32,tone,2,true)
	if button.button_pressed: button.draw_circle(mark,6,tone,true,-1,true)
	button.draw_circle(center,10,tone,true,-1,true)
	if level == DisplayOptions.Quality.CLASSIC:
		button.draw_circle(center+Vector2(4,-3),8,Night.Ink,true,-1,true)
		return
	for i in 8:
		var ray := Vector2.from_angle(i*PI/4.)
		button.draw_line(center+ray*13,center+ray*18,tone,2,true)
	if level == DisplayOptions.Quality.HIGH:
		Night.orbit(button,center,18,tone)
		Style.spark(button,center+Vector2(15,-12),4,tone)

static func settings_icon(button: Button, at: Vector2, ink: Color) -> void:
	for i in 3:
		var y := at.y + (i-1)*8
		var knob := at.x + (5 if i == 1 else -5)
		button.draw_line(Vector2(at.x-12,y),Vector2(at.x+12,y),ink,2,true)
		button.draw_circle(Vector2(knob,y),3.5,ink,true,-1,true)

static func speaker(button: Button, at: Vector2, silent: bool, ink: Color) -> void:
	var shape := PackedVector2Array()
	for p in [Vector2(-12,-5),Vector2(-7,-5),Vector2(0,-11),Vector2(0,11),Vector2(-7,5),Vector2(-12,5)]:
		shape.append(at + p)
	button.draw_colored_polygon(shape, ink)
	if silent:
		for side in [-1,1]:
			button.draw_line(at+Vector2(4,side*4),at+Vector2(12,-side*4),ink,2,true)
	else:
		for radius in [7,12]: button.draw_arc(at, radius, -0.82, 0.82, 18, ink, 2, true)

func _button(row: Container, caption: String, width: int, audition := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(width, 54)
	Night.action(button)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	if audition: button.set_meta(&"audio_preview", true)
	Device.bind_menu_accept(button)
	row.add_child(button)
	return button

func _row(column: Container, key: StringName) -> void:
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 15)
	column.add_child(row)
	var pair: Array = Mix.levels[key]
	var caption: String = Mix.CHANNELS[key]
	var tone := Night.Gold if key == &"Master" else Night.Violet
	var mute := _button(row, "", 50)
	mutes[key] = mute
	mute.toggle_mode = true
	mute.button_pressed = pair[1] or pair[0] == 0
	var title := Style.label(caption, 20, tone if key == &"Master" else Style.Print)
	title.custom_minimum_size.x = 86
	row.add_child(title)
	var slider := HSlider.new()
	sliders[key] = slider
	slider.accessibility_name = caption
	slider.focus_entered.connect(func(): _selected = key)
	slider.custom_minimum_size = Vector2(326, 54)
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	slider.value = pair[0]
	_restore[key] = pair[0] if pair[0] > 0 else 100
	slider.scrollable = false
	if not OS.has_feature("mobile"):
		slider.tooltip_text = tr("滚轮 ±5%　Shift + 滚轮 ±1%　M 静音")
		if key != &"Master": slider.tooltip_text += tr("　空格试听")
	slider.gui_input.connect(_wheel.bind(slider))
	slider.drag_started.connect(func():
		_dragging = slider
		if slider.value > 0: _restore[key] = slider.value
	)
	slider.drag_ended.connect(func(_changed): _dragging = null)
	_style_slider(slider,tone)
	slider.draw.connect(func():
		var x_tip := 12+(slider.size.x-24)*slider.ratio
		if _playing == key:
			var step := (slider.size.x-24)/36
			for bar in 36:
				var lit := bar < _peak*36
				var color := Style.Mint if bar<30 else Night.Gold
				slider.draw_rect(Rect2(12+step*bar,6,step-2,4),color if lit else Color(color,.14))
		var reference := _before_reset if not _before_reset.is_empty() else (_edited if not _edited.is_empty() else _opening)
		if not reference.is_empty():
			var old: Array = reference.levels[key]
			if old[0] != slider.value:
				var x_old: float = 12+(slider.size.x-24)*old[0]/100.0
				slider.draw_line(Vector2(x_old,17),Vector2(x_old,35),Style.Ink,5)
				slider.draw_line(Vector2(x_old,17),Vector2(x_old,35),Style.Mint,2)
		if get_viewport().gui_get_hovered_control() == slider or slider.has_focus():
			slider.draw_arc(Vector2(x_tip,slider.size.y*.5),16,0,TAU,36,Color(tone,.64),1.5,true)
		for i in range(1,10):
			var x := roundf(12+(slider.size.x-24)*i/10.0)
			slider.draw_line(Vector2(x,37),Vector2(x,44 if i == 5 else 40),Color(tone,.95 if x <= x_tip else .34),1)
	)
	row.add_child(slider)
	var label := _button(row,"",82)
	label.add_theme_font_size_override("font_size",18)
	readouts[key] = label
	label.tooltip_text = tr("恢复%s至 100%%") % tr(caption)
	label.pressed.connect(_set_level.bind(key,100,false))
	mute.draw.connect(func():
		var silent := mute.button_pressed or slider.value == 0
		speaker(mute, mute.size * 0.5, silent, Style.Quiet if silent else tone)
	)
	var refresh := func():
		var silent := mute.button_pressed or slider.value == 0
		mute.tooltip_text = tr("取消静音" if silent else "静音") + " · " + tr(caption)
		mute.accessibility_name = mute.tooltip_text
		mute.queue_redraw()
		slider.modulate.a = 0.52 if silent else 1.0
		label.text = "静音" if silent and slider.value > 0 else "%d%%" % slider.value
		label.accessibility_name = label.tooltip_text + " · " + label.text
		label.disabled = not silent and slider.value == 100
		for state in ["font_color","font_disabled_color"]:
			label.add_theme_color_override(state,Style.Quiet if silent else tone)
	refresh.call()
	slider.value_changed.connect(func(_amount: float):
		var old: int = Mix.levels[key][0]
		if slider.value == 0 and old > 0 and _dragging != slider:
			_restore[key] = old
		mute.set_pressed_no_signal(slider.value == 0)
		refresh.call()
		_change(key)
	)
	mute.toggled.connect(func(_on: bool):
		if slider.value == 0:
			slider.value = _restore[key]
			return
		refresh.call()
		_change(key)
	)
	if key == &"Master":
		reset_button = _button(row, "重置", 80)
		reset_button.pressed.connect(_reset)
	else:
		var test := _button(row, "试听", 80, true)
		test.accessibility_name = "试听" + caption
		test.pressed.connect(_listen.bind(key))
		test.draw.connect(_draw_preview.bind(test,key))
		tests[key] = test
	for control in row.get_children():
		control.size_flags_vertical = SIZE_SHRINK_CENTER

func _style_slider(slider: HSlider, tone: Color) -> void:
	for state in ["grabber", "grabber_highlight"]:
		slider.add_theme_icon_override(state, Dial)
	slider.add_theme_stylebox_override("slider", Style.box(Style.Rim, Color.TRANSPARENT, 0, 4, 4))
	for state in ["grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state, Style.box(tone, Color.TRANSPARENT, 0, 4, 4))

func _wheel(event: InputEvent, slider: HSlider) -> void:
	if not event is InputEventMouseButton or not event.pressed: return
	if event.button_index not in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: return
	slider.accept_event()
	slider.grab_focus()
	var step := 1 if event.shift_pressed else 5
	slider.value += step if event.button_index == MOUSE_BUTTON_WHEEL_UP else -step

func _change(key: StringName) -> void:
	if not _resetting and (not _before_reset.is_empty() or not _edited.is_empty()):
		_before_reset = {}
		_edited = {}
		for control in sliders.values(): control.queue_redraw()
	Mix.adjust(key, int(sliders[key].value), mutes[key].button_pressed)
	_refresh_tests()
	dirty = true
	commit.start(0.35)

func _refresh_tests() -> void:
	compare.disabled = _edited.is_empty() and Mix.levels == _opening.levels
	compare.text = "用原值" if _edited.is_empty() else "用新值"
	compare.tooltip_text = "切换到打开设置时的音量" if _edited.is_empty() else "切换到刚调好的音量"
	var undo := not _before_reset.is_empty()
	reset_button.text = "撤销" if undo else "重置"
	reset_button.tooltip_text = "撤销全部音量重置" if undo else "恢复全部音量"
	reset_button.disabled = not undo and Mix.levels.values().all(func(pair): return pair == [100,false])
	var muted := AudioServer.is_bus_mute(0)
	for key in tests:
		tests[key].disabled = muted or AudioServer.is_bus_mute(AudioServer.get_bus_index(key))
		tests[key].tooltip_text = ("总音量已静音" if muted else "该声道已静音") if tests[key].disabled else ""

	if _playing and tests[_playing].disabled: _stop_preview()

func _draw_preview(button: Button, key: StringName) -> void:
	if key != _playing: return
	var x := (button.size.x-12)*clampf(preview.get_playback_position()/_duration,0,1)
	var origin := Vector2(6, button.size.y-6)
	button.draw_line(origin,origin+Vector2.RIGHT*x,Style.Mint,3,true)
	Style.spark(button,origin+Vector2.RIGHT*x,4,Style.Mint)

func _process(delta: float) -> void:
	var db := maxf(AudioServer.get_bus_peak_volume_left_db(_bus,0),AudioServer.get_bus_peak_volume_right_db(_bus,0))
	_peak = maxf(move_toward(_peak,0,delta*2.8),clampf((db+54.0)/54.0,0,1))
	sliders[_playing].queue_redraw()
	tests[_playing].queue_redraw()

func _stop_preview() -> void:
	if not _playing: return
	preview.stop()
	cutoff.stop()
	set_process(false)
	var test: Button = tests[_playing]
	test.text = "试听"
	test.accessibility_name = "试听" + Mix.CHANNELS[_playing]
	test.queue_redraw()
	sliders[_playing].queue_redraw()
	_playing = &""

func _listen(key: StringName) -> void:
	var repeat := _playing == key
	_stop_preview()
	if repeat: return
	_playing = key
	tests[key].text = "停止"
	tests[key].accessibility_name = "停止" + Mix.CHANNELS[key]
	_peak = 0.0
	_bus = AudioServer.get_bus_index(key)
	preview.bus = key
	preview.stream = SAMPLES[key][0]
	preview.volume_db = SAMPLES[key][1]
	preview.play()
	_duration = minf(2.5,preview.stream.get_length())
	set_process(true)
	cutoff.start(_duration)

func _set_level(key: StringName, amount: int, muted: bool) -> void:
	var slider: HSlider = sliders[key]
	if slider.value == amount and mutes[key].button_pressed == muted: return
	if _pulses.has(key): _pulses[key].kill()
	var pulse := slider.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_pulses[key] = pulse
	slider.self_modulate = Color(1.4,1.55,1.45)
	pulse.tween_property(slider,"self_modulate",Color.WHITE,.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	slider.value = amount
	mutes[key].button_pressed = muted or amount == 0

func _snapshot() -> Dictionary:
	return {"levels":Mix.levels.duplicate(true),"restore":_restore.duplicate()}

func _apply_levels(snapshot: Dictionary) -> void:
	_resetting = true
	for key in sliders:
		var pair: Array = snapshot.levels[key] if snapshot else [100,false]
		_set_level(key,pair[0],pair[1])
		sliders[key].queue_redraw()
	if snapshot: _restore = snapshot.restore.duplicate()
	_resetting = false
	_refresh_tests()

func _compare() -> void:
	_before_reset = {}
	var original := _edited.is_empty()
	var snapshot := _opening if original else _edited
	_edited = _snapshot() if original else {}
	_apply_levels(snapshot)

func _reset() -> void:
	_stop_preview()
	var snapshot := _before_reset
	_before_reset = _snapshot() if snapshot.is_empty() else {}
	_edited = {}
	_apply_levels(snapshot)

func _save() -> void:
	if _opacity_dirty:
		_opacity_dirty = not DisplayOptions.store_option("interface","hud_opacity",DisplayOptions.hud_opacity)
		notice.text = "本次生效，尚未保存" if _opacity_dirty else ""
	if not dirty: return
	dirty = not Mix.save()
	if dirty: push_warning("Could not save volume settings.")

func _exit_tree() -> void:
	_save()

func _back() -> void:
	_stop_preview()
	hide()
	closed.emit()
	queue_free()

func _channel_key(event: InputEventKey) -> bool:
	if not sliders[_selected].has_focus(): return false
	var keys := Mix.CHANNELS.keys()
	match event.keycode:
		KEY_UP, KEY_DOWN:
			var step := 1 if event.keycode==KEY_DOWN else -1
			sliders[keys[posmod(keys.find(_selected)+step,keys.size())]].grab_focus()
		KEY_M:
			if not event.echo: mutes[_selected].button_pressed = not mutes[_selected].button_pressed
		KEY_SPACE:
			if not event.echo and tests.has(_selected) and not tests[_selected].disabled: _listen(_selected)
		KEY_HOME, KEY_END:
			sliders[_selected].value = 0 if event.keycode==KEY_HOME else 100
		_: return false
	return true

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if keyboard.visible and keyboard.handle(event):
		get_viewport().set_input_as_handled()
		return
	if not keyboard.cancel.visible and event is InputEventKey and event.pressed:
		if event.keycode==KEY_TAB and event.ctrl_pressed:
			if not event.echo:
				var active := tabs.find_custom(func(tab): return tab.button_pressed)
				_page(tabs[posmod(active+(-1 if event.shift_pressed else 1),tabs.size())])
				if keyboard.visible: keyboard.tabs[keyboard.page].grab_focus()
				elif video_page.visible: qualities[DisplayOptions.scene_quality].grab_focus()
				else: sliders[_selected].grab_focus()
			get_viewport().set_input_as_handled()
			return
		if audio_page.visible and not event.get_modifiers_mask() and _channel_key(event):
			get_viewport().set_input_as_handled()
			return
	var secondary: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if secondary or event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B,JOY_BUTTON_START]):
		get_viewport().set_input_as_handled()
		_back()
