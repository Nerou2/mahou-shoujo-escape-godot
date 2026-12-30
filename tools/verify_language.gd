extends "res://tools/verify_touch.gd"

const Language := preload("res://factory/game_language.gd")
const Settings := Language.Options

func choose(picker: OptionButton, index: int) -> void:
	tap(picker)
	await process_frame
	var popup := picker.get_popup()
	check(popup.visible, "language list opens from tap")
	popup.index_pressed.emit(index)
	popup.hide()
	await process_frame
	check(picker.selected == index and TranslationServer.get_locale() == Language.Codes[index], "select " + Language.Names[index])

func check_guide_text(value: Variant, han: RegEx, missing: Dictionary) -> void:
	if value is Dictionary:
		for key in value:
			check_guide_text(key, han, missing)
			check_guide_text(value[key], han, missing)
	elif value is Array or value is PackedStringArray:
		for part in value:
			check_guide_text(part, han, missing)
	elif value is String or value is StringName:
		if han.search(tr(value)): missing[value] = true

func check_english_guide() -> void:
	var han := RegEx.create_from_string("[一-鿿]")
	var missing := {}
	for page in Guide.Page.size():
		for touch in [false, true]:
			for row in Guide.entries(page, touch):
				for key in ["title", "group", "sections", "facts", "bands"]:
					check_guide_text(row.get(key), han, missing)
	check(missing.is_empty(), "untranslated English guide entries: " + str(missing.keys().slice(0, 5)))

func run() -> void:
	var file := "user://test_language_%d.cfg" % OS.get_process_id()
	Settings.settings_path = file
	Language.restore()
	check(TranslationServer.get_locale() == "zh_CN", "first start uses Chinese")
	check(Settings.store_option("map", "pixel_actor", false), "seed marker option")
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	var title := current_scene
	var picker := title.get_node("Menu/Language") as OptionButton
	check(picker.selected == 0 and picker.item_count == 3, "three native labels")
	check(not picker.get_global_rect().intersects(title.more.get_global_rect()), "language clear of menu")
	await choose(picker, 1)
	check(title.get_node("Menu/Profile").text.begins_with("Personal") and tr("收押徽章")=="Detention medals", "English profile and medals")
	check(tr("开始白给") == "Start" and tr("读档") == "Load" and tr("魔力") == "Mana", "English menu, messages and glossary")
	check(title.start_button.text == "开始游戏", "keep Chinese source intact")
	check(not title.has_node("Menu/MediaBonus"), "departure bonus stays off title")
	check(str(Guide.entries(Guide.Page.SPELLS)).contains("pts"), "formatted spell facts")
	check_english_guide()
	check(not Settings.pixel_enabled(), "preserve other settings")
	Language.apply("zh_CN")
	Language.restore()
	check(tr("读档") == "Load", "saved locale restored")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var controls = current_scene.get_node("Overlay/Location/PostureControls")
	check(controls.mode_button.tr(controls.mode_button.text).ends_with("Jump"), "English action label with shortcut")
	var pause = current_scene.get_node("Overlay/Location/PauseMenu")
	check(pause.open_menu(), "open pause")
	await process_frame
	await process_frame
	var menu := pause.home.get_node("Language") as OptionButton
	check(menu.selected == 1, "pause follows title")
	var english_only := Translation.new()
	english_only.locale = "en"
	english_only.add_message("只在英文词表中", "English only")
	TranslationServer.add_translation(english_only)
	check(tr("只在英文词表中") == "English only", "English-only sample installed")
	await choose(menu, 2)
	check(controls.mode_button.tr(controls.mode_button.text).ends_with("ジャンプ"), "refresh the action label while paused: " + controls.mode_button.text)
	check(tr("预设档")=="プリセット" and tr("收押徽章")=="収容勲章","Japanese profile and medals")
	check(paused and pause.visible and tr("读档") == "ロード" and tr("魔力") == "マナ", "change to Japanese without resuming")
	check(tr("只在英文词表中") == "只在英文词表中", "missing Japanese stays Chinese")
	check(tr("尚未翻译的中文") == "尚未翻译的中文", "unknown message stays Chinese")
	TranslationServer.remove_translation(english_only)
	await choose(menu, 0)
	check(paused and tr("读档") == "读档" and tr("魔力") == "魔力", "switch back to source")
	pause._resume()
	unload_current_scene()
	await create_timer(0.6).timeout
	Settings.store_option("interface", "language", "unknown")
	Language.apply("ja")
	Language.restore()
	check(TranslationServer.get_locale() == "zh_CN", "invalid locale defaults to Chinese")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("LANGUAGE ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
