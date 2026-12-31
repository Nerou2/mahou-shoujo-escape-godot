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

func check_map_labels(stage, locale: String) -> void:
	var floor_node = stage.get_node("Floor")
	var springs: Array = stage.get_node("ManaSprings").get_children()
	check(not springs.is_empty(),locale + " mana sources present")
	for spring in springs:
		var amount := ceili(spring.remaining)
		var caption: String = stage.describe_fixture(spring)[1]
		check(caption == tr("剩余魔力 %d") % amount and (locale == "zh_CN" or not caption.contains("剩余魔力")),locale + " mana source remaining")
	var han := RegEx.create_from_string("[一-鿿]")
	var rooms := {}
	if locale == "en":
		for room in floor_node.Rooms.with("residence"):
			check(not han.search(tr(room)), "English residence name " + room)
	for spec in floor_node.active_plan.doors:
		var key: String = floor_node.Rooms.behind(spec[3])
		var label: String = floor_node.plate_title(spec)
		check(label == tr(key) and (locale != "en" or not han.search(label)), locale + " plate " + label)
		rooms[key] = true
	check(not rooms.is_empty(), "room labels tested")
	if locale == "en":
		for door in stage.new_doors:
			var title: String = stage._door_info(door)[0]
			check(not han.search(title), "English door title " + title)

func check_visible_english(scene: Node) -> void:
	var han := RegEx.create_from_string("[一-鿿]")
	var missing := {}
	for control: Control in scene.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree(): continue
		if (control is Label or control is Button) and not control is OptionButton:
			if han.search(control.tr(control.text)): missing[control.text] = true
		if han.search(control.tr(control.tooltip_text)): missing[control.tooltip_text] = true
	check(missing.is_empty(), "English text and tooltips: " + str(missing.keys().slice(0, 5)))

func check_room_items(locale: String) -> void:
	const Rooms := preload("res://factory/rooms.gd")
	const Catalog := preload("res://items/catalog.gd")
	for room: String in Rooms.with("stock") + [Rooms.GATE]:
		var card := Catalog.access_card(room, StringName("access_" + room))
		check(card.display_name == room + "钥匙卡", "Source keycard name is stable")
		check(card.inventory_label() != card.display_name, locale + " localized keycard " + room)
		var key := Catalog.key_for(room + "2号保险柜", StringName("safe_" + room + "_2"))
		check(key.inventory_label() == tr("%s%d号保险柜钥匙") % [tr(room),2], locale + " numbered safe key " + room)
		const Vaults := preload("res://factory/vaults.gd")
		if room in Vaults.ROOMS:
			var pin := Vaults.card(room,23)
			var expected := tr(room + "电子保险箱") + "　" + Vaults.code(23,room)
			check(pin.localized_note() == expected and expected != pin.inspection_note,locale + " safe code translation")
			var bag := preload("res://player/inventory.gd").new()
			bag._merge_stack(card,pin)
			check(card.stack_summary().contains(expected),locale + " mixed stack safe code")

func check_terminal(stage, locale: String) -> void:
	var terminal := preload("res://factory/security_terminal.gd").new()
	var was_paused := paused
	terminal.security = stage.get_node("PatrolEncounter").security
	stage.ui.add_child(terminal)
	await process_frame
	await process_frame
	for i in terminal.security.ACTIONS.size():
		var button: Button = terminal.find_child("Command%d" % i,true,false)
		var row: HBoxContainer = button.get_child(0)
		var value: Label = row.get_child(-1)
		check(value.get_global_rect().end.x <= button.get_global_rect().end.x - 17,locale + " terminal value fits %d" % i)
		check(button.get_global_rect().end.x <= root.get_visible_rect().end.x,locale + " terminal button fits %d" % i)
	terminal.hide()
	terminal.queue_free()
	paused = was_paused

func check_new_content(locale: String) -> void:
	var trip := preload("res://factory/journey.gd")
	var skins := preload("res://player/skins.gd")
	var words := trip.RESCUE + trip.TELEPORT + ["撤离魔法阵浮现","自动存档","最新手动档 %02d","删除自动存档","保存并返回主页","皮肤池","拘束具柜","确认佩戴","震动打断"]
	for entry in skins.LIST.values(): words.append(entry.name)
	for source in words:
		check(tr(source) != source,locale + " missing new content: " + source)

func check_trap_messages(stage, locale: String) -> void:
	check_new_content(locale)
	check_room_items(locale)
	var knife = stage.player.make_magic_knife(4)
	check(knife.localized_note() == tr("由魔力凝成，可切割 %d 次。") % 4,locale + " blade capacity")
	var keyboard := preload("res://factory/keyboard_menu.gd").new()
	keyboard.add_child(keyboard.lookup)
	stage.ui.add_child(keyboard)
	keyboard.listen(&"move_west")
	var cap: Label = keyboard.caps[&"move_west"]
	check(cap.text == tr("请按键") and keyboard.status.text.contains(tr("向左")),locale + " waiting for key")
	check(cap.get_theme_font("font").get_string_size(cap.text,HORIZONTAL_ALIGNMENT_LEFT,-1,cap.get_theme_font_size("font_size")).x <= 94,locale + " key prompt width")
	keyboard.stop()
	keyboard.free()
	var board := preload("res://factory/struggle_board.gd").new()
	board.set_controls(true)
	check(board.keys == PackedStringArray([tr("向左"),tr("向右")]) and board.keys[0] != "向左",locale + " touch directions")
	board.set_controls(false,false,true)
	check(board.keys == PackedStringArray([tr("左键"),tr("右键")]) and board.keys[1] != "右键",locale + " mouse buttons")
	board.free()
	var help := preload("res://factory/qte_help.gd").new()
	stage.ui.add_child(help)
	for tight in [false,true]:
		help.present(false,true,tight)
		var damage := "绳索紧勒时，完成整轮才扣耐久。" if tight else "每完成一段，拘束具扣一次耐久。"
		check(help.details.text.begins_with(tr(damage)) and not help.details.text.contains(damage),locale + " struggle help")
	help.free()
	var bubble := preload("res://factory/speech_card.gd").new()
	bubble.speech = "嗯呜！（好痛！）"
	bubble.compose([],true,240.0)
	check(bubble.spoken.text != "嗯呜！" and bubble.thought.text == tr("好痛！"),locale + " localized speech and thought")
	check(bubble.timing.size() == bubble.spoken.text.length() + bubble.thought.text.length(),locale + " localized speech timing")
	bubble.free()
	var gate = stage.alarm_gates.values().front()
	for rule in gate.rules.LABELS.size():
		var source: String = gate.rules.LABELS[rule]
		var expected_label := tr(source)
		if rule == gate.rules.Rule.CUSTODY:
			expected_label = expected_label % maxi(1,gate.encounter._last_count)
		var same_text := locale == "ja" and source in ["体力 < 40%", "体力 > 80%"]
		check(gate.label(rule) == expected_label and (same_text or tr(source) != source),locale + " security rule " + source)
	check(gate.summary().begins_with(tr("通行要求")),locale + " security heading")
	var traps = stage.traps
	var log = stage.get_node("Overlay/Location").event_log
	for kind in traps.NAMES.size():
		if kind == traps.Kind.ALARM: continue
		traps._apply_effect(kind, stage.player.global_position, true)
		var entry = log.entries.back()
		var expected := tr("替身触发了%s") % tr(traps.NAMES[kind])
		check(entry.words == expected and not expected.contains("替身触发了"), locale + " decoy trap: " + entry.words)
	check(stage.counter.accessibility_name.contains(tr("已开箱")), locale + " localized shift status")

func run() -> void:
	preload("res://player/escape_progress.gd").profile_prefix = "user://language_%d_" % Time.get_ticks_usec()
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
	check(title.start_button.text == "新游戏", "keep Chinese source intact")
	check(not title.has_node("Menu/MediaBonus"), "departure bonus stays off title")
	check(str(Guide.entries(Guide.Page.SPELLS)).contains("pts"), "formatted spell facts")
	check_english_guide()
	check_visible_english(title)
	check(not Settings.pixel_enabled(), "preserve other settings")
	Language.apply("zh_CN")
	Language.restore()
	check(tr("读档") == "Load", "saved locale restored")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await check_terminal(current_scene, "en")
	var slot = current_scene.player.body.equip_egg(&"vagina_inner")
	var sheet = current_scene.get_node("Overlay/Location/BodyInspector")
	check(slot != &"" and sheet.names_by_point.get(slot,"").ends_with("Vaginal"),"English numbered equipment site")
	check_map_labels(current_scene, "en")
	check_trap_messages(current_scene, "en")
	check_visible_english(current_scene)
	check(not RegEx.create_from_string("[一-鿿]").search(current_scene.mission.accessibility_name), "English mission objective")
	for i in current_scene.overview._filters.size():
		check(not RegEx.create_from_string("[一-鿿]").search(current_scene.overview._filter_name(i)), "English map filter %d" % i)
	var controls = current_scene.get_node("Overlay/Location/PostureControls")
	var gait: String = current_scene.player.gait_label()
	check(controls.mode_button.tr(controls.mode_button.text).ends_with({"跳跃":"Jump","步行":"Walk"}[gait]), "English action label with shortcut")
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
	await check_terminal(current_scene, "ja")
	check(sheet.names_by_point.get(slot,"").ends_with("膣内"),"Japanese numbered site after switching language")
	check_map_labels(current_scene, "ja")
	check_trap_messages(current_scene, "ja")
	check(controls.mode_button.tr(controls.mode_button.text).ends_with({"跳跃":"ジャンプ","步行":"歩行"}[gait]), "refresh the action label while paused: " + controls.mode_button.text)
	check(tr("预设档")=="プリセット" and tr("收押徽章")=="収容勲章","Japanese profile and medals")
	check(paused and pause.visible and tr("读档") == "ロード" and tr("魔力") == "マナ", "change to Japanese without resuming")
	check(tr("只在英文词表中") == "只在英文词表中", "missing Japanese stays Chinese")
	check(tr("尚未翻译的中文") == "尚未翻译的中文", "unknown message stays Chinese")
	TranslationServer.remove_translation(english_only)
	await choose(menu, 0)
	check(sheet.names_by_point.get(slot,"").ends_with("小穴内"),"Chinese numbered site after switching back")
	check_map_labels(current_scene, "zh_CN")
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
