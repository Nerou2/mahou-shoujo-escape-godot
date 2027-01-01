extends Control

const Passage := preload("res://factory/scene_passage.gd")
const Terms := preload("res://factory/terms.gd")

const Night := preload("res://factory/night_ui.gd")
const Medals := preload("res://factory/medal_menu.gd")
var medal_score := 0.0
var medal_hard := false
var medal_aura := Medals.Art.new()
var medal_profile: Build.Progress
const BuildMode := preload("res://factory/build_mode.gd")

const Slots := preload("res://factory/save_slots.gd")
const Build := preload("res://player/talent_build.gd")
const GuidePath := "res://factory/field_guide.gd"
const DebugScene := "res://pixel_top/debug_factory.tscn"
const Portrait := preload("res://factory/art/title_character.png")
const Matte := preload("res://factory/title_character.gdshader")
var character := Sprite2D.new()
const AudioMenu := preload("res://factory/audio_menu.gd")
const TransferPanel := preload("res://factory/save_transfer.gd")
const DeviceMenu := preload("res://factory/device/device_menu.gd")
const DisplayOptions := preload("res://factory/display_options.gd")
const Device := preload("res://factory/input_device.gd")
const Finish := preload("res://factory/interface_finish.gd")
const NightSky := preload("res://factory/art/title_sky.svg")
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
var back_button := Button.new()
var utility_controls: Array[Control] = []

@onready var start_button: Button = $Menu/Actions/Start
@onready var debug_button: Button = $Menu/Actions/Debug
@onready var exit_button: Button = $Menu/Exit

const Alert := preload("res://factory/alert_rules.gd")

func _ready() -> void:
	Terms.install()
	var previous: Slots.Session = Slots.Session.current
	Slots.Session.current = null
	Build.Progress.active_slot = 0
	var conversion := {}
	if not FileAccess.file_exists("user://moon_progress_g3/pending"):
		var problem := Slots.import_profiles({},conversion)
		if not problem.is_empty(): get_tree().set_meta(&"load_error",problem)
	if previous:
		var saved := Slots.read(previous.number)
		if saved.has("data") and saved.data.has("profile"):
			Build.Progress.active_slot = Build.Progress.run_slot(saved.data)
			Slots.Session.current = Slots.Session.new(Build.Progress.active_slot,saved.data.profile,saved.data.id)
			Slots.Session.current.bind_slot(previous.number,saved)
	DisplayOptions.restore_wardrobe()
	AudioMenu.Mix.route(&"Master")
	get_window().title = "魔法少女又白给了 · " + $Menu/Location.text
	character.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_refresh_cover()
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
	switch.overhead.position = Vector2(482,SettingsY)
	switch.overhead.size = Vector2(222,50)
	$Menu.add_child(switch.overhead)
	_add_health_switch()
	var pairing := _appearance_button("DevicePair",128)
	DeviceMenu.bind_entry(pairing)
	pairing.pressed.connect(_open_pairing.bind(pairing))

	var load_button := Button.new()
	load_button.name = "Load"
	load_button.text = "读取存档"
	load_button.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	load_button.pressed.connect(_open_saves)
	$Menu.add_child(load_button)
	Alert.hardcore_requested = false
	Alert.initial = preload("res://factory/terms_presets.gd").new().entries.get("last",{}).get("alert",0)
	start_button.get_node("Arrow").add_theme_color_override("font_color",Finish.Ink)
	_style_button(start_button, true)
	if BuildMode.allows_tools():
		debug_button.position.y = SettingsY + 62 - $Menu/Actions.position.y
		_style_button(debug_button, false)
		debug_button.add_theme_color_override("font_color", Finish.Quiet)
		debug_button.pressed.connect(_launch.bind(DebugScene))
	else:
		debug_button.free()
		debug_button = null
	exit_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_style_button(load_button, false)
	load_button.draw.connect(func(): preload("res://factory/save_menu.gd").draw_tray(load_button,Vector2(28,36),false))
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
	audio.position = Vector2(504,LinksY)
	audio.size = Vector2(200,56)
	audio.text = "设置"
	audio.alignment = HORIZONTAL_ALIGNMENT_CENTER
	audio.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	audio.add_theme_font_size_override("font_size", 22)
	_style_button(audio, false)
	$Menu.add_child(audio)
	audio.draw.connect(func(): AudioMenu.settings_icon(audio, Vector2(27,28), Finish.Highlight))
	audio.pressed.connect(_open_audio.bind(audio))
	_guide_link("图鉴", 76, false)
	_guide_link("帮助", 290, true)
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
	resized.connect(_layout_corners)
	_layout_corners()
	for button: Button in [load_button,more,back_button,audio,$Menu/Help,$Menu/Catalog]:
		button.clip_text = true
		for state in ["normal","hover","pressed"]:
			button.get_theme_stylebox(state).content_margin_left = 42
	start_button.pressed.connect(_open_saves.bind(true))
	exit_button.pressed.connect(func(): get_tree().quit())
	_fit_captions()
	start_button.grab_focus()
	Finish.reveal($Menu)
	if get_tree().has_meta(&"load_error"):
		_open_saves()
	if (OS.has_feature("android") or OS.has_feature("progress_test")) and not OS.has_feature("moonlight_integrated"):
		preload("res://factory/portable_progress/entry.gd").mount(self)

	if conversion: _show_conversion(conversion)

var conversion_close: Button

func _show_conversion(report: Dictionary) -> void:
	$Menu.hide()
	var overlay := ColorRect.new()
	overlay.name = "Conversion"
	overlay.color = Color("#060920bc")
	overlay.theme = Finish.make_theme(preload("res://factory/art/fonts/body.otf"),24)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	Night.frame(panel)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 660
	column.add_theme_constant_override("separation",20)
	panel.add_child(column)
	if report.has("error"):
		column.add_child(Finish.label("旧档尚未转换",32,Night.Gold,true))
		column.add_child(Finish.label(report.error,24))
	else:
		var heading := tr("旧档已转入 %d 号位") % report.number
		if report.replaced: heading += tr("　·　已替换预设档")
		column.add_child(Finish.label(heading,32,Night.Gold,true))
		var stats := HBoxContainer.new()
		column.add_child(stats)
		for cell in [["角色等级",report.before,report.level],["魔法币",report.balance,report.coins]]:
			var box := VBoxContainer.new()
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stats.add_child(box)
			box.add_child(Finish.label(cell[0],21,Finish.Quiet))
			box.add_child(Finish.label("%d  →  %d" % [cell[1],cell[2]],32,Night.Violet))
		column.add_child(HSeparator.new())
		column.add_child(Finish.label(tr("保留 %d 项技能、%d 件仓库物品。") % [report.skills,report.items],25))
		column.add_child(Finish.label("技能降低 1 级，最低保留 1 级。天赋点可重新分配。\n勋章、历史危险值、预设和局内进度已重置。",22,Finish.Quiet))
		column.add_child(Finish.label("原存档已保留。",21,Finish.Quiet))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation",18)
	column.add_child(buttons)
	var close := Button.new()
	close.name = "Close"
	close.text = "知道了"
	var browse := Button.new()
	browse.name = "Browse"
	browse.text = "查看存档"
	browse.visible = not report.has("error") or report.has("full")
	for action in [close,browse]:
		action.custom_minimum_size = Vector2(184,64)
		Night.action(action,action == browse or not browse.visible)
		Device.bind_menu_accept(action)
		buttons.add_child(action)
	close.pressed.connect(func():
		overlay.queue_free()
		$Menu.show()
		$Menu/Load.grab_focus()
	)
	browse.pressed.connect(func():
		overlay.queue_free()
		_open_saves()
		var menu = get_node("SaveMenu")
		if report.has("full"):
			menu.closed.connect(_retry_conversion,CONNECT_DEFERRED)
		else:
			var slot: int = report.number-1
			menu._show_page(slot / menu.PAGE_SIZE,slot)
	)
	conversion_close = close
	overlay.tree_exiting.connect(func(): conversion_close = null)
	(browse if browse.visible else close).grab_focus()

func _retry_conversion() -> void:
	if Slots.first_empty(): get_tree().reload_current_scene()

var profile_level: int

func _select_profile(id: int, pending := {}) -> void:
	var imported := {}
	var problem := Slots.import_profiles(imported)
	var extra_problem := _apply_transfer_extras(pending, imported, "")
	if imported.has(id):
		var record := Slots.read(imported[id])
		if record.has("data") and Slots.load_run(get_tree(),record.data,imported[id],record): return
	if not problem.is_empty(): get_tree().set_meta(&"load_error",problem)
	elif not extra_problem.is_empty(): get_tree().set_meta(&"load_error",extra_problem)
	if get_tree().reload_current_scene() != OK: $Menu.show()

# After the profiles are seeded into start runs, put an imported package's
# wardrobe/bar into the run that belongs to the same profile. Extras for
# profiles that were not seeded (run slots full or import failed) are dropped.
func _apply_transfer_extras(pending: Dictionary, imported: Dictionary, problem: String) -> String:
	for origin in pending:
		if not imported.has(int(origin)): continue
		var extra_problem: String = TransferPanel.apply_profile_extras(int(imported[int(origin)]),int(origin),pending[origin])
		if not extra_problem.is_empty() and problem.is_empty(): problem = extra_problem
	return problem

func _add_profile_switch(profile: Build.Progress) -> void:
	var button := Button.new()
	button.name = "Profile"
	button.position = Vector2(482,29)
	button.size = Vector2(222,52)
	profile_level = profile.level
	button.visible = Slots.Session.current != null
	button.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	button.add_theme_font_size_override("font_size",20)
	_style_button(button,false)
	button.pressed.connect(_open_saves)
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
			var caption := "%s  %s" % [label,Terms.score_text(best)] if best or medal_hard else tr("徽章")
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
	button.tooltip_text = tr("%s　%s　·　右键切换成绩") % [tr("硬核") if hard else tr("普通模式"),Terms.score_text(profile.best_danger(hard))]
	button.queue_redraw()

func _make_navigation() -> void:
	var history := Button.new()
	history.name = "History"
	history.text = "历史记录"
	history.position = Vector2(504,426)
	history.size = Vector2(200,64)
	history.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
	history.add_theme_font_size_override("font_size",22)
	_style_button(history,false)
	history.pressed.connect(_open_history.bind(history))
	$Menu.add_child(history)
	utility_controls.append(history)
	var transfer:= Button.new()
	transfer.name = "SaveTransfer"
	transfer.text = "存档管理"
	transfer.position = Vector2(290, 426)
	transfer.size = Vector2(200, 64)
	transfer.add_theme_font_override("font", $Menu/Location.get_theme_font("font"))
	transfer.add_theme_font_size_override("font_size", 22)
	_style_button(transfer, false)
	transfer.pressed.connect(func():
		var panel = TransferPanel.new()
		panel.setup($Menu/Location.get_theme_font("font"), Build.Progress.profile_prefix, Build.Progress.active_slot)
		var portable := get_node_or_null("PortableProgress")
		if portable:
			panel.portable_requested.connect(func():
				panel.queue_free()
				portable.open_from_manager(panel.current_replaced)
			, CONNECT_ONE_SHOT)
		panel.slot_changed.connect(func(id: int):
			var pending: Dictionary = panel.take_pending_extras()
			panel.queue_free()
			_select_profile(id, pending)
		)
		panel.closed.connect(func():
			# Refresh cached progress and opening rules after replacing the active profile.
			var imported := {}
			var problem := Slots.import_profiles(imported)
			problem = _apply_transfer_extras(panel.take_pending_extras(), imported, problem)
			if not problem.is_empty(): get_tree().set_meta(&"load_error",problem)
			if panel.current_replaced or imported or not problem.is_empty():
				if get_tree().reload_current_scene() != OK: $Menu.show()
				return
			$Menu.show()
			transfer.grab_focus()
		)
		$Menu.hide()
		add_child(panel)
	)
	$Menu.add_child(transfer)
	utility_controls.append(transfer)
	utility_controls.append_array([$Menu/Catalog,$Menu/Help,$Menu/Audio,$Menu/MapMarker,$Menu/OverheadStanding])
	if debug_button: utility_controls.append(debug_button)
	if $Menu/Resolution.visible: utility_controls.append($Menu/Resolution)
	utility_controls.append(back_button)
	for button: Button in [more,back_button]:
		button.add_theme_font_override("font",$Menu/Location.get_theme_font("font"))
		button.add_theme_font_size_override("font_size",22)
		_style_button(button,false)
		$Menu.add_child(button)
	more.name = "More"
	more.text = "菜单"
	more.draw.connect(func():
		for y in [29,36,43]:
			more.draw_line(Vector2(20,y),Vector2(40,y),Finish.Highlight,2,true)
	)
	more.pressed.connect(_show_utilities.bind(true))
	back_button.name = "Return"
	back_button.text = "返回"
	back_button.position = Vector2(76,426)
	back_button.size = Vector2(200,64)
	back_button.draw.connect(func():
		back_button.draw_polyline(PackedVector2Array([Vector2(28,24),Vector2(20,32),Vector2(28,40)]),Night.Gold,2,true)
	)
	back_button.pressed.connect(_show_utilities.bind(false))
	_show_utilities(false)

func _show_utilities(open: bool) -> void:
	for control in [start_button,$Menu/Load,more]: control.visible = not open
	for control in utility_controls: control.visible = open
	if open: $Menu/Catalog.grab_focus()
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
	if conversion_close:
		if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
			get_viewport().set_input_as_handled()
			conversion_close.pressed.emit()
		return
	if not credits_view.visible and not ($Menu.visible and back_button.visible): return
	var secondary: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	if secondary and $Menu/Medal.is_visible_in_tree() and $Menu/Medal.get_global_rect().has_point(event.position): return
	var cancel: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if secondary or cancel or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if credits_view.visible: _close_credits()
		else: _show_utilities(false)

func _fit_captions() -> void:
	var sizing := preload("res://factory/key_bindings.gd")
	for spec in [[$Menu/Location,308,24],[$Menu/TitleTop,514,121],[$Menu/TitleBottom,580,139]]:
		var label: Label = spec[0]
		var points := sizing.fit_key(label.get_theme_font("font"),tr(label.text),spec[1],spec[2])
		label.add_theme_font_size_override("font_size",points)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size.y = 177 if label == $Menu/TitleTop else (207 if label == $Menu/TitleBottom else 36)
	$Menu.queue_redraw()
	$Menu/Profile.text = "%s    Lv.%d" % [Build.Progress.active_name(),profile_level]
	# Fit from the original row on every language change, never from the previous locale.
	var row: Rect2 = $Menu/Actions.get_rect()
	var load_button: Button = $Menu/Load
	var load_font := load_button.get_theme_font("font")
	var load_text := load_font.get_string_size(tr(load_button.text),HORIZONTAL_ALIGNMENT_LEFT,-1,18)
	more.size = Vector2(144,row.size.y)
	more.position = Vector2(row.end.x-more.size.x,row.position.y)
	load_button.size = Vector2(clampf(ceilf(load_text.x)+64,144,224),row.size.y)
	load_button.position = more.position - Vector2(load_button.size.x+16,0)
	start_button.size.x = load_button.position.x-row.position.x-16
	for button: Button in [start_button,load_button,more,back_button,$Menu/Audio,$Menu/Help,$Menu/Catalog]:
		var points := 28 if button == start_button else 22
		var span := button.size.x - (64 if button == load_button else 54)
		if button == start_button:
			span = button.get_node("Arrow").position.x - button.get_theme_stylebox("normal").content_margin_left - 5
		var font := button.get_theme_font("font")
		button.add_theme_font_size_override("font_size",sizing.fit_key(font,tr(button.text),span,points))

func _process(_delta: float) -> void:
	if medal_profile: medal_profile.check_balance()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fit_captions()
		_refresh_medal($Menu/Medal,medal_profile,medal_hard)
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if $Menu.visible and not back_button.visible:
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

func _refresh_cover() -> void:
	character.flip_h = not DisplayOptions.healthy
	if DisplayOptions.healthy:
		character.material = null
		character.texture = DisplayOptions.health_art()
	else:
		character.texture = Portrait
		character.material = ShaderMaterial.new()
		character.material.shader = Matte
		character.material.set_shader_parameter("outfit", DisplayOptions.fabric(Portrait.resource_path))

func _add_health_switch() -> void:
	var button := CheckButton.new()
	button.name = "HealthMode"
	button.text = "健康模式"
	button.size = Vector2(128,50)
	button.add_theme_font_size_override("font_size",18)
	_style_button(button,false)
	button.button_pressed = DisplayOptions.healthy
	button.toggled.connect(func(enabled: bool):
		if not DisplayOptions.store_option("interface","healthy",enabled):
			push_warning("Could not save health mode.")
		_refresh_cover()
		_layout_cover()
	)
	$Menu.add_child(button)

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

func _open_saves(creating := false) -> void:
	$Menu.hide()
	var menu := preload("res://factory/save_menu.gd").new()
	menu.creating = creating
	menu.saving = creating
	menu.closed.connect(func():
		$Menu.show()
		if creating: start_button.grab_focus()
		else: $Menu/Load.grab_focus()
	)
	add_child(menu)
	if get_tree().has_meta(&"load_error"):
		menu.message.text = get_tree().get_meta(&"load_error")
		get_tree().remove_meta(&"load_error")

func _open_history(origin: Button) -> void:
	$Menu.hide()
	var history := preload("res://factory/run_history.gd").new()
	history.closed.connect(func(): $Menu.show(); origin.grab_focus())
	add_child(history)

func _launch(scene: String) -> void:
	if scene != DebugScene or not BuildMode.allows_tools(): return
	if Build.new().can_save():
		get_tree().change_scene_to_file(scene)
		return
	$Menu.hide()
	var window := preload("res://factory/talent_menu.gd").new()
	window.launch_after_save = true
	window.closed.connect(func(): $Menu.show(); debug_button.grab_focus())
	window.saved.connect(get_tree().change_scene_to_file.bind(scene),CONNECT_DEFERRED)
	add_child(window)

func _guide_link(caption: String, x: int, help: bool) -> void:
	var button := Button.new()
	button.name = "Help" if help else "Catalog"
	button.text = caption
	button.position = Vector2(x,LinksY)
	button.size = Vector2(200,56)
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
	$Menu/DevicePair.position = top_right - Vector2($Menu/DevicePair.size.x,0)
	$Menu/HealthMode.position = top_right - Vector2($Menu/HealthMode.size.x,-$Menu/DevicePair.size.y-10)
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
	if DisplayOptions.healthy: art_scale = minf(size.y*.96/character.texture.get_height(),size.x*.42/character.texture.get_width())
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
	var right: float = $Menu/Location.position.x + $Menu/Location.get_minimum_size().x + 14
	if right < 444: Night.line(menu, Vector2(right,55), Vector2(462,55),Color("#c9bafb"))
	menu.draw_set_transform(Vector2(364,233), -.29, Vector2(1,.36))
	menu.draw_arc(Vector2.ZERO,325,0,TAU,150,Color("#ddd6ff40"),1.4,true)
	menu.draw_arc(Vector2.ZERO,338,3.4,5.7,90,Color("#ffe6af61"),2,true)
	menu.draw_set_transform(Vector2.ZERO)
	Finish.spark(menu,Vector2(589,131),24,Night.Gold)
	Finish.spark(menu,Vector2(616,106),9,Finish.Paper)
	Finish.spark(menu,Vector2(565,161),6,Finish.Paper)
	Night.line(menu,Vector2(76,395),Vector2(704,395),Color("#b9b3e194"))
	if not back_button.visible: return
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
