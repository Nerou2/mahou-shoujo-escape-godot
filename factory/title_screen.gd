extends Control

const Terms := preload("res://factory/terms.gd")
const Presets := preload("res://factory/terms_presets.gd")

const Night := preload("res://factory/night_ui.gd")
const Medals := preload("res://factory/medal_menu.gd")
var medal_score := 0
var medal_hard := false
var medal_aura := Medals.Art.new()
var medal_profile: Build.Progress
const BuildMode := preload("res://factory/build_mode.gd")

const Archive := preload("res://factory/archive_menu.gd")
const Build := preload("res://player/talent_build.gd")
const GuidePath := "res://factory/field_guide.gd"
const DebugScene := "res://pixel_top/debug_factory.tscn"
const Portrait := preload("res://factory/art/title_character.png")
const Matte := preload("res://factory/title_character.gdshader")
var character := Sprite2D.new()
var hardcore := CheckButton.new()
const AudioMenu := preload("res://factory/audio_menu.gd")
const TransferPanel := preload("res://factory/save_transfer.gd")
const DeviceMenu := preload("res://factory/device/device_menu.gd")
const DisplayOptions := preload("res://factory/display_options.gd")
const Device := preload("res://factory/input_device.gd")
const Finish := preload("res://factory/interface_finish.gd")
const NightSky := preload("res://factory/art/title_sky.svg")
var draft := {}
var presets := Presets.new()
var opening_seed := randi()
var initial := SpinBox.new()
const Strip := preload("res://factory/shift_strip.gd")
const CoverSize := Vector2(1440, 900)
const SettingsY := 650
const LinksY := 530
const Credits := [
	["@haimian667", "海绵布丁版小人、白布口塞、郊狼配对"],
	["@qiaolin523", "英日翻译、术语表与本地化插件"],
	["@JunnyHUI", "Windows 便携存档、地图标记、屏幕水痕"],
	["@xinghuozhong", "K9 收押模组"],
	["@Mitki-code", "郊狼与负鼠设备联动"],
	["@slimelu", "反馈结算、存读档和巡逻问题，提出资源优化建议"],
	["@XyTT2N2bTc", "口部状态、安检与呼吸法修复，房间、法术和物品配置"],
	["@cjw28166", "月光工坊模组管理器"],
	["@Annywer", "月光工坊原版框架与模组格式"],
]
var credits_view := ColorRect.new()
var more := Button.new()
var alert_button := Button.new()
var back_button := Button.new()
var alert_controls: Array[Control] = []
var utility_controls: Array[Control] = []

@onready var start_button: Button = $Menu/Actions/Start
@onready var debug_button: Button = $Menu/Actions/Debug
@onready var abilities: Button = $Menu/Actions/Abilities
@onready var exit_button: Button = $Menu/Exit

const Loot := preload("res://factory_loot.gd")
const Alert := preload("res://factory/alert_rules.gd")

func _ready() -> void:
	Terms.install()
	AudioMenu.Mix.route(&"Master")
	get_window().title = "魔法少女又白给了 · " + $Menu/Location.text
	character.texture = Portrait
	character.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	character.flip_h = true
	character.material = ShaderMaterial.new()
	character.material.shader = Matte
	add_child(character)
	move_child(character, 0)
	resized.connect(_layout_cover)
	_layout_cover()
	$Menu.draw.connect(_draw_menu)
	_add_comet()
	var resolution := DisplayOptions.new()
	resolution.position = Vector2(76, SettingsY)
	resolution.size = Vector2(240, 50)
	resolution.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	resolution.add_theme_color_override("font_color",Finish.Quiet)
	resolution.add_theme_stylebox_override("normal",Finish.box(Color("#161d34"),Color("#444966"),12,4,5))
	resolution.add_theme_stylebox_override("hover",Finish.box(Finish.Plate,Finish.Highlight,12,4,5))
	$Menu.add_child(resolution)
	if OS.has_feature("android"):
		_add_compat_switch()
	var switch := preload("res://factory/marker_switch.gd").new()
	var profile := Build.Progress.new()
	switch.wears_hat = profile.wears_santa_hat
	_add_profile_switch(profile)
	_add_medal(profile)
	switch.position = Vector2(326,SettingsY)
	switch.size = Vector2(146,50)
	switch.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	$Menu.add_child(switch)
	_add_fabric_switch()
	var pairing := _appearance_button("DevicePair",128)
	DeviceMenu.bind_entry(pairing)
	pairing.pressed.connect(_open_pairing.bind(pairing))

	var load_button := Button.new()
	load_button.name = "Load"
	load_button.text = "读档"
	load_button.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	load_button.pressed.connect(_open_saves)
	$Menu.add_child(load_button)
	var row := HBoxContainer.new()
	row.position = Vector2(92,676)
	row.size.x = 596
	row.add_theme_constant_override("separation",16)
	$Menu.add_child(row)
	var caption := Label.new()
	caption.text = "初始警戒"
	var number := initial
	number.step = 10
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	number.custom_minimum_size.x = 86
	var field := number.get_line_edit()
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_stylebox_override("normal",Finish.box(Color("#12172e"),Color("#5b617f"),4,4,5))
	field.add_theme_font_size_override("font_size",19)
	field.add_theme_color_override("font_color",Finish.Paper)
	number.max_value = 100
	var level := Label.new()
	for control in [caption,number,level]:
		control.add_theme_font_size_override("font_size",20)
		control.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
		row.add_child(control)
	var bonus := Label.new()
	bonus.name = "MediaBonus"
	bonus.position = Vector2(92,721)
	bonus.add_theme_font_size_override("font_size",16)
	bonus.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	$Menu.add_child(bonus)
	Alert.hardcore_requested = false
	hardcore.name = "Hardcore"
	hardcore.text = "硬核模式"
	hardcore.position = Vector2(86,759)
	hardcore.size = Vector2(154,40)
	hardcore.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	hardcore.add_theme_font_size_override("font_size",19)
	hardcore.add_theme_color_override("font_color",Finish.Print)
	hardcore.add_theme_color_override("font_pressed_color",Finish.Gold)
	hardcore.add_theme_color_override("font_disabled_color",Finish.Quiet)
	hardcore.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Device.bind_menu_accept(hardcore)
	$Menu.add_child(hardcore)
	var rule := Finish.label("",16,Finish.Quiet)
	rule.position = Vector2(maxf(263, hardcore.position.x + hardcore.size.x + 14),759)
	hardcore.resized.connect(func(): rule.position.x = maxf(263, hardcore.position.x + hardcore.size.x + 14))
	rule.size = Vector2(435,40)
	rule.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rule.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	$Menu.add_child(rule)
	alert_controls = [row,bonus,hardcore,rule]
	hardcore.toggled.connect(func(enabled: bool):
		_refresh_alert()
		rule.add_theme_color_override("font_color",Finish.Gold if enabled else Finish.Quiet)
	)
	number.value_changed.connect(func(amount:float):
		Alert.initial = int(amount)
		var tier := Alert.tier_for(Alert.initial)
		hardcore.disabled = tier < 2
		if hardcore.disabled: hardcore.button_pressed = false
		rule.text = "初始警戒达到 40 可开启" if hardcore.disabled else "无法存档　·　危险值 +40"
		hardcore.accessibility_description = rule.text
		_refresh_bonus()
		_refresh_alert()
		bonus.add_theme_color_override("font_color",Finish.Gold if amount > 0 else Finish.Quiet)
		level.text = Alert.NAMES[tier]
		level.add_theme_color_override("font_color",Strip.Tones[tier])
	)
	var last: Dictionary = presets.entries.get(Presets.LAST,{})
	draft = last.get("selected",{}).duplicate()
	number.set_value_no_signal(last.get("alert",0))
	number.value_changed.emit(number.value)
	hardcore.button_pressed = last.get("hardcore",false)

	start_button.get_node("Arrow").add_theme_color_override("font_color",Finish.Ink)
	_style_button(start_button, true)
	load_button.size = Vector2(126,72)
	if BuildMode.allows_tools():
		debug_button.position.y = SettingsY - $Menu/Actions.position.y
		_style_button(debug_button, false)
		debug_button.add_theme_color_override("font_color", Finish.Quiet)
		debug_button.pressed.connect(_launch.bind(DebugScene))
	else:
		debug_button.free()
		debug_button = null
	exit_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	load_button.position = $Menu/Actions.position + Vector2(0,96)
	_style_button(load_button, false)
	load_button.draw.connect(func(): preload("res://factory/save_menu.gd").draw_tray(load_button,Vector2(28,36),false))
	_style_button(abilities, false)
	abilities.draw.connect(func():
		var center := Vector2(26,36)
		abilities.draw_arc(center,13,0,TAU,36,Finish.Highlight,1.4,true)
		Finish.spark(abilities,center,10,Night.Gold)
		Finish.spark(abilities,center+Vector2(10,-10),4,Finish.Paper)
	)
	exit_button.tooltip_text = exit_button.text
	exit_button.accessibility_name = exit_button.text
	exit_button.text = ""
	exit_button.size = Vector2(54,50)
	_style_button(exit_button,false)
	exit_button.draw.connect(func():
		var c := exit_button.size*.5
		var ink := Color("#ffb7c7") if exit_button.is_hovered() else Finish.Quiet
		exit_button.draw_arc(c,11,-1,PI+1,36,ink,2,true)
		exit_button.draw_line(c+Vector2(0,-14),c,ink,2,true)
	)
	var audio := Button.new()
	audio.name = "Audio"
	audio.tooltip_text = "音量、按键与画面设置"
	audio.accessibility_name = audio.tooltip_text
	audio.position = Vector2(556,LinksY)
	audio.size = Vector2(148,56)
	audio.text = "设置"
	audio.alignment = HORIZONTAL_ALIGNMENT_CENTER
	audio.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	audio.add_theme_font_size_override("font_size", 22)
	_style_button(audio, false)
	$Menu.add_child(audio)
	audio.draw.connect(func(): AudioMenu.settings_icon(audio, Vector2(27,28), Finish.Highlight))
	audio.pressed.connect(_open_audio.bind(audio))
	_guide_link("图鉴", 236, false)
	_guide_link("帮助", 396, true)
	for i in 2:
		var link := Button.new()
		link.name = "Warehouse" if i==0 else "StarPool"
		link.position = Vector2(384,572) if i else Vector2(76,LinksY)
		link.size = Vector2(174,72) if i else Vector2(148,56)
		link.text = "仓库" if i==0 else "星轨抽取"
		link.icon = preload("res://factory/art/warehouse.svg") if i==0 else Archive.Stage.Tape
		link.expand_icon = true
		link.add_theme_constant_override("icon_max_width",31)
		link.add_theme_constant_override("h_separation",7)
		link.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
		link.add_theme_font_size_override("font_size",20)
		_style_button(link,false)
		if i: link.add_theme_color_override("font_color",Finish.Gold)
		link.pressed.connect(_archive.bind(i,link))
		$Menu.add_child(link)
	var language := preload("res://factory/game_language.gd").picker()
	language.size = Vector2(158,50)
	language.add_theme_font_size_override("font_size",18)
	language.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	_style_button(language,false)
	$Menu.add_child(language)
	_add_credits()
	_add_community()
	_make_navigation()
	$Menu/Credits.resized.connect(_layout_corners)
	$Menu/Language.resized.connect(_layout_corners)
	$Menu/Outfit.resized.connect(_layout_corners)
	resized.connect(_layout_corners)
	_layout_corners()
	for button: Button in [load_button,abilities,more,back_button,audio,$Menu/Help,$Menu/Catalog]:
		for state in ["normal","hover","pressed"]:
			button.get_theme_stylebox(state).content_margin_left = 42
	abilities.pressed.connect(_open_abilities)
	start_button.pressed.connect(_launch.bind(ProjectSettings.get_setting_with_override("application/run/play_scene")))
	exit_button.pressed.connect(func(): get_tree().quit())
	_fit_captions()
	start_button.grab_focus()
	Finish.reveal($Menu)
	if get_tree().has_meta(&"load_error"):
		_open_saves()

var profile_level: int

func _select_profile(id: int) -> void:
	var old: int = Build.Progress.active_slot
	Build.Progress.active_slot = id
	if get_tree().reload_current_scene() != OK:
		Build.Progress.active_slot = old if Build.Progress.slot_exists(old) else 0
		$Menu.show()

func _add_profile_switch(profile: Build.Progress) -> void:
	var button := Button.new()
	button.name = "Profile"
	button.position = Vector2(482,29)
	button.size = Vector2(222,52)
	profile_level = profile.level
	button.tooltip_text = "选择养成档案"
	button.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	button.add_theme_font_size_override("font_size",20)
	_style_button(button,false)
	if profile.slot == 1: button.add_theme_color_override("font_color",Night.Gold)
	for state in ["normal","hover","pressed"]:
		button.get_theme_stylebox(state).content_margin_right = 47
	button.draw.connect(func():
		var ink := Night.Gold if profile.slot == 1 else Finish.Highlight
		button.draw_polyline(PackedVector2Array([Vector2(178,21),Vector2(199,21),Vector2(193,15)]),ink,2,true)
		button.draw_polyline(PackedVector2Array([Vector2(199,31),Vector2(178,31),Vector2(184,37)]),ink,2,true)
	)
	var choices := PopupMenu.new()
	choices.name = "Profiles"
	choices.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	choices.add_theme_font_size_override("font_size", 23)
	choices.add_theme_constant_override("v_separation", 16)
	button.add_child(choices)
	choices.id_pressed.connect(func(id: int):
		if id != Build.Progress.active_slot: _select_profile(id)
	)
	button.pressed.connect(func():
		choices.clear()
		for id in Build.Progress.list_slots():
			choices.add_radio_check_item(TransferPanel.slot_caption(Build.Progress.profile_prefix, id), id)
			choices.set_item_checked(choices.item_count - 1, id == Build.Progress.active_slot)
		var rect: Rect2 = button.get_global_rect()
		choices.max_size = Vector2i(480, 640)
		choices.popup(Rect2i(Vector2i(rect.position + Vector2(0, rect.size.y)), Vector2i(320, mini(640, 16 + 52 * choices.item_count))))
	)
	$Menu.add_child(button)

func _add_medal(profile: Build.Progress) -> void:
	medal_hard = profile.medal_mode()
	var button := Button.new()
	button.name = "Medal"
	button.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.position = Vector2(720,10)
	button.size = Vector2(144,144)
	button.flat = true
	medal_aura.attach(button,Vector2(72,72),144)
	_refresh_medal(button,profile,medal_hard)
	button.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			button.accept_event()
			_refresh_medal(button,medal_profile,not medal_hard)
	)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Device.bind_menu_accept(button)
	for state in ["normal","hover","pressed","focus"]:
		button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	button.draw.connect(func():
		var focus := button.is_hovered() or button.has_focus()
		var at := Vector2(72,72 if medal_score else 45)
		if focus: Night.orbit(button,at,60 if medal_score else 32,Night.Gold)
		if not medal_score:
			Medals.Art.paint(button,at,90,0)
			var best := medal_profile.best_danger(medal_hard)
			var label := tr("硬核") if medal_hard else tr("普通模式")
			var caption := "%s  %d" % [label,best] if best or medal_hard else tr("徽章")
			button.draw_string(Medals.Body,Vector2(0,101),caption,HORIZONTAL_ALIGNMENT_CENTER,144,20,Night.Gold)
	)
	button.pressed.connect(func():
		$Menu.hide()
		var menu := Medals.new()
		menu.hard = medal_hard
		menu.closed.connect(func(records, hard):
			_refresh_medal(button,records,hard)
			$Menu.show()
			button.grab_focus()
		)
		add_child(menu)
	)
	$Menu.add_child(button)

func _refresh_medal(button: Button, profile: Build.Progress, hard: bool) -> void:
	medal_profile = profile
	medal_hard = hard
	medal_score = profile.medal_number(profile.worn_medal(hard),hard)
	medal_aura.show_score(medal_score,hard)
	button.tooltip_text = tr("%s　%d　·　右键切换成绩") % [tr("硬核") if hard else tr("普通模式"),profile.best_danger(hard)]
	button.queue_redraw()

func _make_navigation() -> void:
	var history := Button.new()
	history.name = "History"
	history.text = "历史记录"
	history.position = Vector2(522,426)
	history.size = Vector2(182,64)
	history.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	history.add_theme_font_size_override("font_size",22)
	_style_button(history,false)
	history.pressed.connect(_open_history.bind(history))
	$Menu.add_child(history)
	utility_controls.append(history)
	var transfer:= Button.new()
	transfer.name = "SaveTransfer"
	transfer.text = "存档管理"
	transfer.position = Vector2(246, 426)
	transfer.size = Vector2(200, 64)
	transfer.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	transfer.add_theme_font_size_override("font_size", 22)
	_style_button(transfer, false)
	transfer.pressed.connect(func():
		var panel = TransferPanel.new()
		panel.setup($Menu/Location.get_theme_font("font"), Build.Progress.profile_prefix, Build.Progress.active_slot)
		panel.slot_changed.connect(func(id: int):
			panel.queue_free()
			_select_profile(id)
		)
		panel.closed.connect(func():
			# Refresh cached progress and opening rules after replacing the active profile.
			if panel.current_replaced:
				_select_profile(Build.Progress.active_slot)
				return
			$Menu.show()
			transfer.grab_focus()
		)
		$Menu.hide()
		add_child(panel)
	)
	$Menu.add_child(transfer)
	utility_controls.append(transfer)
	utility_controls.append_array([$Menu/Warehouse,$Menu/Catalog,$Menu/Help,$Menu/Audio,$Menu/MapMarker])
	if debug_button: utility_controls.append(debug_button)
	if $Menu/Resolution.visible: utility_controls.append($Menu/Resolution)
	utility_controls.append(back_button)
	for button: Button in [more,alert_button,back_button]:
		button.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
		button.add_theme_font_size_override("font_size",22)
		_style_button(button,false)
		$Menu.add_child(button)
	more.name = "More"
	more.text = "菜单"
	more.position = Vector2(570,572)
	more.size = Vector2(134,72)
	more.draw.connect(func():
		for y in [29,36,43]:
			more.draw_line(Vector2(20,y),Vector2(40,y),Finish.Highlight,2,true)
	)
	more.pressed.connect(_show_utilities.bind(true))
	back_button.name = "Return"
	back_button.text = "返回"
	back_button.position = Vector2(76,426)
	back_button.size = Vector2(134,64)
	back_button.draw.connect(func():
		back_button.draw_polyline(PackedVector2Array([Vector2(28,24),Vector2(20,32),Vector2(28,40)]),Night.Gold,2,true)
	)
	back_button.pressed.connect(_show_utilities.bind(false))
	alert_button.name = "AlertSummary"
	alert_button.position = Vector2(408,476)
	alert_button.size = Vector2(296,72)
	alert_button.toggle_mode = true
	alert_button.add_theme_font_size_override("font_size",20)
	alert_button.draw.connect(func():
		var y := -5 if alert_button.button_pressed else 5
		alert_button.draw_polyline(PackedVector2Array([Vector2(264,36-y),Vector2(272,36+y),Vector2(280,36-y)]),Finish.Highlight,2,true)
	)
	alert_button.toggled.connect(_show_alert)
	_show_utilities(false)

func _refresh_alert() -> void:
	var label := tr("硬核模式") if hardcore.button_pressed else tr("初始警戒")
	alert_button.text = "%s　%d" % [label,Alert.initial]
	alert_button.add_theme_color_override("font_color",Night.Gold if hardcore.button_pressed else Finish.Print)

func _show_alert(open: bool) -> void:
	alert_button.set_pressed_no_signal(open)
	for control in alert_controls: control.visible = open
	$Menu.queue_redraw()

func _show_utilities(open: bool) -> void:
	_show_alert(false)
	for control in [start_button,abilities,$Menu/Load,$Menu/StarPool,more,alert_button]: control.visible = not open
	for control in utility_controls: control.visible = open
	if open: $Menu/Warehouse.grab_focus()
	else: more.grab_focus()

func _add_community() -> void:
	var entry := Button.new()
	entry.name = "Community"
	entry.text = "社区模组"
	entry.size = Vector2(174,50)
	entry.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	entry.add_theme_font_size_override("font_size",20)
	_style_button(entry,false)
	$Menu.add_child(entry)
	entry.pressed.connect(func():
		var page := preload("res://factory/community_menu.gd").new()
		$Menu.hide()
		page.closed.connect(func():
			$Menu.show()
			entry.grab_focus()
		)
		add_child(page)
	)

func _add_credits() -> void:
	var entry := Button.new()
	entry.name = "Credits"
	entry.text = "致谢"
	entry.size = Vector2(158,50)
	entry.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	entry.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	entry.add_theme_font_size_override("font_size",20)
	_style_button(entry,false)
	entry.draw.connect(func(): Finish.spark(entry,Vector2(27,25),10,Night.Gold))
	$Menu.add_child(entry)

	credits_view.hide()
	credits_view.color = Color("#090d20c9")
	credits_view.theme = Theme.new()
	credits_view.theme.default_font = $Menu/Location.get_theme_font("font")
	add_child(credits_view)
	credits_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	credits_view.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	Night.frame(panel)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",20)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var heading := Finish.label("致谢",32,Night.Gold,true)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(heading)
	var back := Button.new()
	back.name = "Back"
	back.text = "返回"
	back.custom_minimum_size = Vector2(110,50)
	back.add_theme_font_size_override("font_size",20)
	_style_button(back,false)
	header.add_child(back)
	var rule := ColorRect.new()
	rule.color = Night.Rim
	rule.custom_minimum_size.y = 1
	column.add_child(rule)
	var names := GridContainer.new()
	names.columns = 2
	names.add_theme_constant_override("h_separation",32)
	names.add_theme_constant_override("v_separation",18)
	for credit in Credits:
		names.add_child(Finish.label(credit[0],23,Night.Violet))
		names.add_child(Finish.label(credit[1],22,Finish.Print))
	column.add_child(names)
	entry.pressed.connect(func():
		$Menu.hide()
		credits_view.show()
		back.grab_focus()
	)
	back.pressed.connect(_close_credits)

func _close_credits() -> void:
	credits_view.hide()
	$Menu.show()
	$Menu/Credits.grab_focus()

func _input(event: InputEvent) -> void:
	if not credits_view.visible and not ($Menu.visible and (back_button.visible or alert_button.button_pressed)): return
	var secondary: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	if secondary and $Menu/Medal.is_visible_in_tree() and $Menu/Medal.get_global_rect().has_point(event.position): return
	var cancel: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if secondary or cancel or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if credits_view.visible: _close_credits()
		elif back_button.visible: _show_utilities(false)
		else:
			_show_alert(false)
			alert_button.grab_focus()

func _refresh_bonus() -> void:
	var rates := Loot.media_bonus(Alert.initial)
	$Menu/MediaBonus.text = tr("资料与录像带　罕见 +%s%%　稀有 +%s%%") % [String.num(rates.x / 100.0,2),String.num(rates.y / 100.0,2)]

func _fit_captions() -> void:
	$Menu/Profile.text = "%s    Lv.%d" % [tr(Build.Progress.slot_name(Build.Progress.active_slot)),profile_level]
	# The drawn symbols reserve space even when a translated label is longer.
	for button: Button in [start_button,abilities,$Menu/Load,$Menu/Audio,$Menu/Help,$Menu/Catalog]:
		var points := 28 if button == start_button else 22
		var span := button.size.x - (64 if button == $Menu/Load else 54)
		if button == start_button:
			span = button.get_node("Arrow").position.x - button.get_theme_stylebox("normal").content_margin_left - 5
		var font := button.get_theme_font("font")
		var caption := tr(button.text)
		while points > 16 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x > span:
			points -= 1
		button.add_theme_font_size_override("font_size",points)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_bonus()
		_refresh_alert()
		_fit_captions()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if $Menu.visible and not back_button.visible and not alert_button.button_pressed:
			get_tree().quit()
		else:
			Device.navigate_back(get_viewport())

func _appearance_button(id: String, width: float) -> Button:
	var button := Button.new()
	button.name = id
	button.size = Vector2(width, 50)
	button.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	button.add_theme_font_size_override("font_size", 21)
	_style_button(button, false)
	$Menu.add_child(button)
	return button

func _add_fabric_switch() -> void:
	var button := _appearance_button("Outfit",166)
	var refresh := func():
		button.text = "白丝连体衣  ⇄" if DisplayOptions.pearl else "黑丝连体衣  ⇄"
		button.tooltip_text = "换成黑丝连体衣" if DisplayOptions.pearl else "换成白丝连体衣"
		character.material.set_shader_parameter("pearl", DisplayOptions.pearl)
		character.material.set_shader_parameter("outfit", DisplayOptions.fabric(Portrait.resource_path))
		$Menu/MapMarker.queue_redraw()
	button.pressed.connect(func():
		DisplayOptions.pearl = not DisplayOptions.pearl
		refresh.call()
		if not DisplayOptions.store_option("portrait","pearl",DisplayOptions.pearl):
			button.tooltip_text = "衣装选择尚未保存"
	)
	refresh.call()

func _add_compat_switch() -> void:
	var button := CheckButton.new()
	button.name = "PortraitCompat"
	button.position = Vector2(76,SettingsY)
	button.size = Vector2(240,50)
	button.text = "立绘兼容模式"
	button.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	button.add_theme_font_size_override("font_size",19)
	button.add_theme_stylebox_override("normal",Finish.box(Color("#161d34"),Color("#444966"),12,4,5))
	button.button_pressed = DisplayOptions.portrait_compat
	button.toggled.connect(func(enabled: bool):
		DisplayOptions.portrait_compat = enabled
		if not DisplayOptions.store_option("portrait","compatibility",enabled):
			push_warning("Could not save portrait compatibility mode.")
	)
	$Menu.add_child(button)
	utility_controls.append(button)
	button.visible = back_button.visible

func _open_pairing(origin: Button) -> void:
	$Menu.hide()
	var menu := DeviceMenu.new()
	menu.closed.connect(func(): $Menu.show(); origin.grab_focus())
	add_child(menu)

func _open_audio(origin: Button) -> void:
	$Menu.hide()
	var menu := AudioMenu.new()
	menu.closed.connect(func(): $Menu.show(); origin.queue_redraw(); origin.grab_focus())
	add_child(menu)

func _open_saves() -> void:
	$Menu.hide()
	var menu := preload("res://factory/save_menu.gd").new()
	menu.closed.connect(func(): $Menu.show(); $Menu/Load.grab_focus())
	add_child(menu)
	if get_tree().has_meta(&"load_error"):
		menu.message.text = get_tree().get_meta(&"load_error")
		get_tree().remove_meta(&"load_error")

func _open_history(origin: Button) -> void:
	$Menu.hide()
	var history := preload("res://factory/run_history.gd").new()
	history.closed.connect(func(): $Menu.show(); origin.grab_focus())
	add_child(history)

func _archive(tab: int, origin: Button) -> void:
	$Menu.hide()
	var menu := Archive.new()
	menu.view = tab
	menu.closed.connect(func():
		$Menu/MapMarker.wears_hat = menu.profile.wears_santa_hat
		$Menu/MapMarker.queue_redraw()
		$Menu.show()
		origin.grab_focus()
	)
	add_child(menu)

func _launch(scene: String) -> void:
	if scene == DebugScene and not BuildMode.allows_tools(): return
	if scene != DebugScene or Build.new().sensitivity_remaining() != 0:
		_open_abilities(scene)
	else:
		get_tree().change_scene_to_file(scene)

func _open_abilities(scene := "") -> void:
	$Menu.hide()
	var window := preload("res://factory/talent_menu.gd").new()
	window.launch_after_save = not scene.is_empty()
	var origin := abilities if scene.is_empty() else (debug_button if scene == DebugScene else start_button)
	var restore := func():
		$Menu.show()
		origin.grab_focus()
	window.closed.connect(restore)
	if not scene.is_empty():
		window.saved.connect(func():
			Alert.hardcore_requested = scene != DebugScene and hardcore.button_pressed
			window.closed.disconnect(restore)
			if scene == DebugScene: _enter([],scene)
			else: _terms.call_deferred(scene,window.build)
		)
	add_child(window)

func _terms(scene: String, build) -> void:
	var page := preload("res://factory/terms_menu.gd").new()
	page.build = build
	page.presets = presets
	page.selected = draft.duplicate()
	page.opening_seed = opening_seed
	page.alert = Alert.initial
	page.hardcore = hardcore.button_pressed
	var remember := func():
		draft = page.selected.duplicate()
		initial.value = page.alert
		hardcore.button_pressed = page.hardcore
		Alert.hardcore_requested = page.hardcore
	page.back.connect(func():
		remember.call()
		_open_abilities.call_deferred(scene))
	page.confirmed.connect(func():
		remember.call()
		_enter(page.cargo,scene))
	add_child(page)

func _enter(keys: Array, scene: String) -> void:
	# Defer the scene switch until the talent menu has finished closing.
	_start.call_deferred(keys,scene)

func _start(keys: Array, scene: String) -> void:
	var tree := get_tree()
	if tree.change_scene_to_file(scene) != OK:
		$Menu.show()
		start_button.grab_focus()
		return
	if keys: tree.set_meta(Archive.Pool.PENDING,keys)
	if scene != DebugScene:
		presets.start(tree,draft,Alert.initial,Alert.hardcore_requested)
		tree.set_meta(Terms.DRAFT_SEED,opening_seed)

func _guide_link(caption: String, x: int, help: bool) -> void:
	var button := Button.new()
	button.name = "Help" if help else "Catalog"
	button.text = caption
	button.position = Vector2(x,LinksY)
	button.size = Vector2(148,56)
	button.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	button.add_theme_font_size_override("font_size", 22)
	_style_button(button, false)
	$Menu.add_child(button)
	button.draw.connect(func():
		var tint := Finish.Highlight
		if help:
			button.draw_arc(Vector2(25,28),11,0,TAU,40,tint,1.8,true)
			button.draw_string(button.get_theme_font("font"), Vector2(20,35), "?", HORIZONTAL_ALIGNMENT_CENTER,10,18,tint)
		else:
			Finish.draw_book(button, Vector2(25,28))
	)
	button.pressed.connect(_open_guide.bind(button,help))

func _open_guide(origin: Button, help: bool) -> void:
	if not $Menu.visible: return
	var guide_script := load(GuidePath) as GDScript
	if not guide_script or not guide_script.can_instantiate():
		origin.grab_focus()
		return
	var guide = guide_script.new()
	guide.start_in_help = help
	$Menu.hide()
	guide.closed.connect(func(): $Menu.show(); origin.grab_focus())
	add_child(guide)

func _style_button(button: Button, primary: bool) -> void:
	Device.bind_menu_accept(button)
	var pad := 21 if primary or button.name == &"Load" else (15 if button.alignment == HORIZONTAL_ALIGNMENT_RIGHT else 7)
	Night.action(button, primary, pad)
	if button.name == &"Language":
		for state in ["normal","hover","pressed"]:
			button.get_theme_stylebox(state).content_margin_left = 30

func _layout_corners() -> void:
	var origin: Vector2 = $Menu.position
	var top_right := Vector2(size.x-30,30) - origin
	$Menu/Outfit.position = top_right - Vector2($Menu/Outfit.size.x,0)
	$Menu/DevicePair.position = $Menu/Outfit.position - Vector2($Menu/DevicePair.size.x+12,0)
	var footer := Vector2(30,size.y-70) - origin
	$Menu/Credits.position = footer
	$Menu/Language.position = footer + Vector2($Menu/Credits.size.x+12,0)
	$Menu/Community.position = $Menu/Language.position + Vector2($Menu/Language.size.x+12,0)
	exit_button.position = Vector2(top_right.x-exit_button.size.x,footer.y)

func _layout_cover() -> void:
	# Keep the controls and their drawn details in the same coordinate space.
	var extra := size - CoverSize
	$Menu.position = (extra * Vector2(.30, .50)).round()
	var art_scale := minf(size.y / CoverSize.y, size.x / 1200.0) * .52
	character.scale = Vector2.ONE * art_scale
	var art_height := character.texture.get_height() * art_scale
	character.position = Vector2(size.x * .78, maxf(art_height * .5 + 7.0, size.y - art_height * .5))
	queue_redraw()

func _draw() -> void:
	# Crop only the sky. The dial ticks follow the circles in the sky texture.
	var cover := maxf(size.x / CoverSize.x, size.y / CoverSize.y)
	draw_set_transform((size - CoverSize * cover) * .5, 0, Vector2.ONE * cover)
	draw_texture(NightSky,Vector2.ZERO)
	var dust := RandomNumberGenerator.new()
	dust.seed = 23958
	for i in 245:
		var at := Vector2(dust.randf_range(0,1440),dust.randf_range(0,900))
		var opacity := dust.randf_range(.15,.8)
		if at.x < 670 and at.y > 219: opacity *= .24
		draw_circle(at,dust.randf_range(.45,1.45),Color("#eff1ff",opacity),true,-1,true)
	var origin := Vector2(1120,354)
	for i in 120:
		var d := Vector2.from_angle(i*TAU/120)
		draw_line(origin+d*369,origin+d*(389 if i%5==0 else 376),Color("#ebe5ff80"),1.4 if i%5==0 else 1.0,true)
	for i in 12:
		var d := Vector2.from_angle(i*TAU/12)
		Finish.spark(self,origin+d*416,12,Color("#fff2d9"))
	for at in [Vector2(687,168),Vector2(127,186),Vector2(768,585),Vector2(1355,683),Vector2(1321,57)]:
		Finish.spark(self,at,7,Color("#fff6db"))

func _draw_menu() -> void:
	var menu := $Menu as Control
	Finish.draw_key(menu, Vector2(89,55), 12, -.51, Night.Gold)
	Night.line(menu, Vector2(304,55), Vector2(462,55),Color("#c9bafb"))
	menu.draw_set_transform(Vector2(364,233), -.29, Vector2(1,.36))
	menu.draw_arc(Vector2.ZERO,325,0,TAU,150,Color("#ddd6ff40"),1.4,true)
	menu.draw_arc(Vector2.ZERO,338,3.4,5.7,90,Color("#ffe6af61"),2,true)
	menu.draw_set_transform(Vector2.ZERO)
	Finish.spark(menu,Vector2(589,131),24,Night.Gold)
	Finish.spark(menu,Vector2(616,106),9,Finish.Paper)
	Finish.spark(menu,Vector2(565,161),6,Finish.Paper)
	Night.line(menu,Vector2(76,395),Vector2(704,395),Color("#b9b3e194"))
	if not back_button.visible:
		if alert_button.button_pressed:
			Night.wash(menu,Rect2(68,662,644,149),Color("#232845ee"),Color("#201e46ab"))
			Night.line(menu,Vector2(76,662),Vector2(712,662))
			Night.line(menu,Vector2(704,811),Vector2(68,811),Night.Violet)
			menu.draw_line(Vector2(92,753),Vector2(688,753),Color("#c9d4ff26"))
		return
	var divider_y := (LinksY + 56 + SettingsY) * .5
	for side in [-1,1]:
		Night.line(menu, Vector2(390+side*19,divider_y),Vector2(390+side*318,divider_y), Color("#aca7d792"))
	Finish.spark(menu, Vector2(390,divider_y),9,Night.Gold)

func _add_comet() -> void:
	var comet := Node2D.new()
	$Menu.add_child(comet)
	comet.draw.connect(func():
		Finish.spark(comet, Vector2.ZERO, 8, Night.Gold)
		comet.draw_circle(Vector2.ZERO, 11, Color("#ffdea01c"), true,-1,true)
	)
	var move := func(t:float):
		if not comet.is_visible_in_tree(): return
		comet.position = Vector2(364,233) + (Vector2.from_angle(t)*Vector2(325,117)).rotated(-.29)
		comet.modulate.a = .32+.68*absf(cos(t*3))
	move.call(0.0)
	comet.create_tween().set_loops().tween_method(move,0.0,TAU,17.0)
