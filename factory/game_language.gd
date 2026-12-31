extends Node

const Style := preload("res://factory/interface_finish.gd")
const Options := preload("res://factory/display_options.gd")
const Rooms := preload("res://factory/rooms.gd")
const Codes := ["zh_CN", "en", "ja"]
const Names := ["简体中文", "English", "日本語"]
static var _loaded := {}

func _enter_tree() -> void:
	restore()

static func restore() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Options.settings_path)
	var saved = cfg.get_value("interface", "language", Codes[0])
	apply(saved if saved in Codes else Codes[0])

static func _read(table: Translation, path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_warning("Missing translation table " + path)
		return
	var header := file.get_line().split("\t")
	var column := header.find(table.locale)
	var note := header.find("note")
	if column < 1: return
	while file.get_position() < file.get_length():
		var row := file.get_line().split("\t")
		if row.size() <= column or row[0].is_empty() or row[column].strip_edges().is_empty(): continue
		if note >= 0 and row.size() > note and row[note] == "SKIP": continue
		table.add_message(row[0].replace("\\n","\n"), row[column].replace("\\n","\n"))

static func apply(code: String) -> void:
	if code != Codes[0] and not _loaded.has(code):
		var table := Translation.new()
		table.locale = code
		# Full message translations take precedence over glossary entries.
		_read(table, "res://contrib/l10n/data/terms.tsv")
		_read(table, "res://factory/menu.tsv")
		_read(table, "res://contrib/l10n/data/zh-%s.tsv" % code)
		# Keys and cards retain the room's source name in saved runs.
		for room: String in Rooms.with("stock") + [Rooms.GATE]:
			var translated := String(table.get_message(room))
			if translated.is_empty(): continue
			for pattern in ["%s钥匙","%s钥匙卡","%s密码卡","%s电子保险箱"]:
				var key: String = pattern % room
				if table.get_message(key) == &"":
					table.add_message(key, String(table.get_message(pattern)) % translated)
		TranslationServer.add_translation(table)
		_loaded[code] = table
	TranslationServer.set_locale(code)

static func picker() -> OptionButton:
	var button := OptionButton.new()
	button.name = "Language"
	button.process_mode = Node.PROCESS_MODE_ALWAYS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 44
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 20)
	var popup := button.get_popup()
	popup.add_theme_stylebox_override("panel", Style.box(Style.Inset, Style.Edge, 10, 6))
	popup.add_theme_stylebox_override("hover", Style.box(Style.Plate, Style.Highlight, 6, 4))
	popup.add_theme_color_override("font_color", Style.Print)
	popup.add_theme_color_override("font_hover_color", Style.Gold)
	popup.add_theme_constant_override("h_separation", 10)
	popup.add_theme_font_override("font", preload("res://factory/art/fonts/body.otf"))
	popup.add_theme_font_size_override("font_size", 20)
	popup.add_theme_constant_override("v_separation", 18)
	for label in Names: button.add_item(label)
	button.select(Codes.find(TranslationServer.get_locale()))
	button.item_selected.connect(func(index: int):
		var code: String = Codes[index]
		apply(code)
		if not Options.store_option("interface", "language", code):
			push_warning("Could not save language preference.")
	)
	button.draw.connect(func():
		var center := Vector2(23, button.size.y * .5)
		var ink := Style.Highlight
		button.draw_arc(center, 10, 0, TAU, 32, ink, 1.5, true)
		button.draw_line(center - Vector2(10, 0), center + Vector2(10, 0), ink, 1.5, true)
		button.draw_set_transform(center, 0, Vector2(.45, 1))
		button.draw_arc(Vector2.ZERO, 10, 0, TAU, 32, ink, 2, true)
		button.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	)
	return button
