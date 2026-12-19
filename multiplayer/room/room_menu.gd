extends Control
# One room-local menu. Reuse the real controls so hotkeys and taps use
# exactly the same permission checks and dialogs.
const Field = preload("res://factory/playfield.gd")
const PAGE_W = 336.
const KEY_TINT = "b4c6e6"
const GOLD = "ffda9f"
const MINT = "8ce0ce"
var room
var entry
var shortcut
var card
var shade
var opened = false
var primary = {}
var items = {}
var titles = {}
var notes = {}
var badges = {}
var mobile = false
var attention = ""
var was_chat = false
var last_screen = Vector2.ZERO
var last_status = []
var unit = 1.
var base_width = 0.
var menu_height = 0.
const EditGuard = preload("res://multiplayer/room/room_input.gd")
var renaming = false
var name_card
var name_hint
var name_count
var name_field
var name_apply
var name_cancel
var name_caption
var name_current
var name_wait = 0


static func style(fill, edge, width, radius):
	var box = StyleBoxFlat.new()
	box.bg_color = Color(fill)
	box.border_color = Color(edge)
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	return box


class Glyph:
	extends Control
	var icon = ""
	var tone = Color.WHITE
	var flagged = false

	func _init(symbol, color):
		icon = symbol
		tone = Color(color)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _line(a, b, w = 1.8):
		draw_line(a, b, tone, w, true)

	func _path(points):
		draw_polyline(PackedVector2Array(points), tone, 1.8, true)

	func _ring(at, r):
		draw_arc(at, r, 0., TAU, 28, tone, 1.8, true)

	func _draw():
		draw_set_transform((size * .5).round() - Vector2(12, 12))
		match icon:
			"menu":
				for y in [5, 12, 19]:
					_line(Vector2(1, y), Vector2(23, y), 2.4)
				if flagged:
					draw_circle(Vector2(26, 0), 5.5, Color("172439"))
					draw_circle(Vector2(26, 0), 3.9, Color("ffbd66"))
			"close":
				_line(Vector2(4, 4), Vector2(20, 20), 2.2)
				_line(Vector2(4, 20), Vector2(20, 4), 2.2)
			"factory":
				_ring(Vector2(12, 12), 8.)
				for v in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
					_line(Vector2(12, 12) + v * 6., Vector2(12, 12) + v * 12.)
				draw_circle(Vector2(12, 12), 1.9, tone)
			"cards":
				draw_rect(Rect2(8, 5, 13, 17), tone, false, 1.8, true)
				_path([Vector2(5, 17), Vector2(2, 3), Vector2(14, 1), Vector2(15, 3)])
				_path([Vector2(14, 9), Vector2(17, 13), Vector2(14, 17), Vector2(11, 13), Vector2(14, 9)])
			"arena":
				_ring(Vector2(12, 12), 8.)
				_ring(Vector2(12, 12), 3.)
				_line(Vector2(12, 12), Vector2(23, 1))
			"wolf":
				_path(
					[
						Vector2(2, 3),
						Vector2(8, 7),
						Vector2(16, 7),
						Vector2(22, 3),
						Vector2(20, 15),
						Vector2(12, 22),
						Vector2(4, 15),
						Vector2(2, 3)
					]
				)
				_line(Vector2(6, 11), Vector2(10, 13))
				_line(Vector2(18, 11), Vector2(14, 13))
				_line(Vector2(10, 17), Vector2(14, 17))
			"race":
				_line(Vector2(4, 2), Vector2(4, 23))
				_path(
					[
						Vector2(4, 4),
						Vector2(10, 2),
						Vector2(16, 5),
						Vector2(22, 3),
						Vector2(22, 14),
						Vector2(16, 16),
						Vector2(10, 13),
						Vector2(4, 15)
					]
				)
			"coop":
				_ring(Vector2(9, 7), 4.)
				draw_arc(Vector2(9, 22), 7.5, PI, TAU, 22, tone, 1.9, true)
				draw_arc(Vector2(16, 7), 4., -1.5, 1.5, 18, tone, 1.9, true)
				draw_arc(Vector2(16, 22), 7., -1.32, 0., 18, tone, 1.9, true)
			"tether":
				_ring(Vector2(5.5, 17.5), 3.5)
				_ring(Vector2(18.5, 6.5), 3.5)
				_path([Vector2(8, 15), Vector2(8, 10), Vector2(10, 8), Vector2(15, 8)])
				_path([Vector2(9, 18), Vector2(13, 18), Vector2(17, 14), Vector2(17, 10)])
			"config":
				for y in [5, 12, 19]:
					var x = 15 if y == 12 else 8
					_line(Vector2(1, y), Vector2(x - 2.6, y))
					_line(Vector2(x + 2.6, y), Vector2(23, y))
					_ring(Vector2(x, y), 2.6)
			"rename":
				_path(
					[Vector2(3, 21), Vector2(4, 15), Vector2(16, 3), Vector2(21, 8), Vector2(9, 20), Vector2(3, 21)]
				)
				_line(Vector2(13, 6), Vector2(18, 11))
				_line(Vector2(14, 21), Vector2(22, 21))
			"admin":
				_path(
					[
						Vector2(4, 17),
						Vector2(1.5, 6),
						Vector2(7.4, 10),
						Vector2(12, 3),
						Vector2(16.6, 10),
						Vector2(22.5, 6),
						Vector2(20, 17),
						Vector2(4, 17)
					]
				)
				_line(Vector2(4, 21), Vector2(20, 21))
			"exit":
				_path([Vector2(11, 3), Vector2(3, 3), Vector2(3, 21), Vector2(11, 21)])
				_line(Vector2(8, 12), Vector2(22, 12))
				_path([Vector2(16, 6), Vector2(22, 12), Vector2(16, 18)])


static func menu_button(source, parent, x, y, w, h, cb, hint):
	var b = source.button(parent, x, y, w, h, "", cb)
	b.name = "RoomMenuButton"
	b.tooltip_text = hint
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", style("253552", "6d83a8", 1, 8))
	b.add_theme_stylebox_override("hover", style("34496d", "9bb9e1", 1, 8))
	b.add_theme_stylebox_override("pressed", style("1b2a43", "e8c58e", 1, 8))
	var bars = Glyph.new("menu", "f6dfb6")
	bars.name = "Bars"
	b.add_child(bars)
	bars.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return b


func setup(source):
	room = source
	mobile = is_instance_valid(room.get("mobile"))
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_primary("factory", "搜打撤", room.button(self, 0, 0, 0, 0, "", _factory), GOLD)
	_primary("wolf", "狼人杀", room.button(self, 0, 0, 0, 0, "", _wolf), MINT)
	_primary("config", "设置", room.config_btn, "bcd2ff")
	primary.wolf.tooltip_text = "查看玩法，房主可邀请全房玩家"
	primary.config.tooltip_text = "个人装备预设与技能" if mobile else "个人装备预设与技能  ·  F7"
	shade = ColorRect.new()
	add_child(shade)
	shade.color = Color("070d193b")
	shade.mouse_filter = MOUSE_FILTER_STOP
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.gui_input.connect(_outside)
	shade.hide()
	card = Panel.new()
	shade.add_child(card)
	card.mouse_filter = MOUSE_FILTER_STOP
	var bg = style("131d30", "687c9d", 1, 12)
	bg.shadow_size = 9
	bg.shadow_color = Color("050b1766")
	bg.shadow_offset = Vector2(0, 3)
	card.add_theme_stylebox_override("panel", bg)
	room.widget(card, Label.new(), 20, 5, 182, 48, "更多功能", 21, GOLD)
	var place = room.widget(card, Label.new(), 170, 6, 143, 46, room.LEVELS[room.net.rules[3]], 16, KEY_TINT)
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var y = 57
	_rule(y - 2)
	y += 10
	if not mobile:
		_tool("interact", room.toggle, 16, y)
		_tool("self", room.self_open, 172, y)
		y += 50
	_tool("chat", room.chatkey, 16, y)
	_tool("map", room.atlas.entry, 172, y)
	y += 54
	_rule(y - 2)
	_row("cards", room.button(room.layer, 0, 0, 48, 36, "", _cards), y + 4, "棋牌", "斗地主 · 彩牌接龙 · 21 点", "", GOLD)
	y += 64
	_row(
		"arena",
		room.button(room.layer, 0, 0, 48, 36, "", _arena),
		y + 4,
		"对抗赛",
		"四队 3v3v3v3 · 双队 5v5",
		"",
		"a1dbff"
	)
	y += 64
	_row("race", room.race_btn, y + 4, "脱困比赛", "单挑或邀请多人参赛", "F5", GOLD)
	y += 64
	_row("coop", room.coop_btn, y + 4, "协作与遥控", "集合、求助、补给和授权", "F9", MINT)
	y += 64
	var lead = room.button(room.layer, 0, 0, 48, 36, "", room.open_tether)
	_row("tether", lead, y + 4, "牵引玩家", "选择身边已戴项圈的玩家", "", "eabd9e")
	y += 64
	if room.host:
		_row("admin", room.admin_btn, y + 4, "房主管理", "房间活动、发言与玩家装备", "F8", GOLD)
		y += 64
	else:
		room.admin_btn.hide()
	_rule(y + 6)
	_row("rename", room.button(room.layer, 0, 0, 48, 36, "", _begin_name), y + 10, "修改昵称", "", "", MINT)
	titles.rename.size.x = 86
	name_caption = room.widget(items.rename, Label.new(), 141, 0, 169, 46, "", 16, KEY_TINT)
	name_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_caption.clip_text = true
	name_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	y += 51
	_rule(y + 8)
	_row("exit", room.exitbutton, y + 14, "解散房间" if room.host else "退出房间", "", "", "ffa8a2")
	menu_height = y + 69
	card.size = Vector2(PAGE_W, menu_height)
	shortcut = room.button(self, 0, 0, 116, 40, "", _respond)
	shortcut.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	room.paint_button(shortcut, true)
	shortcut.add_theme_font_size_override("font_size", 19 if mobile else 16)
	shortcut.hide()
	shade.move_to_front()
	entry = menu_button(room, self, 0, 0, 60 if mobile else 50, 48 if mobile else 40, _toggle, "更多功能")
	_layout()
	refresh()


func refresh_name():
	var enabled = room.net.supports_rename()
	items.rename.disabled = not enabled
	name_caption.text = room.nickname(room.me) if enabled else "房主需更新到 0.3.16"
	items.rename.tooltip_text = name_caption.text
	if renaming:
		_name_changed(name_field.text)


func _name_label(x, y, w, h, text, fs, tint):
	var line = room.widget(name_card, Label.new(), x, y, w, h, text, fs, tint)
	line.add_theme_constant_override("outline_size", 0)
	return line


func _build_name():
	name_card = Panel.new()
	shade.add_child(name_card)
	name_card.mouse_filter = MOUSE_FILTER_STOP
	name_card.size = Vector2(454, 244)
	var skin = style("131d30", "738bad", 1, 12)
	skin.shadow_color = Color("060b1675")
	skin.shadow_size = 12
	name_card.add_theme_stylebox_override("panel", skin)
	_name_label(24, 12, 218, 36, "修改昵称", 23, GOLD)
	name_count = _name_label(308, 14, 122, 32, "", 16, KEY_TINT)
	name_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_current = _name_label(24, 49, 406, 26, "", 16, KEY_TINT)
	name_field = room.widget(name_card, LineEdit.new(), 24, 82, 406, 48, "", 20)
	name_field.max_length = 10
	name_field.keep_editing_on_text_submit = true
	name_field.add_theme_stylebox_override("normal", style("0d1526", "657c9d", 1, 7))
	name_field.add_theme_stylebox_override("focus", style("101b2e", MINT, 2, 7))
	name_field.add_theme_constant_override("outline_size", 0)
	for state in ["normal", "focus"]:
		var box = name_field.get_theme_stylebox(state)
		box.content_margin_left = 12
		box.content_margin_right = 12
	name_field.text_changed.connect(_name_changed)
	name_field.text_submitted.connect(func(_text): _submit_name())
	name_hint = _name_label(24, 135, 406, 32, "", 16, KEY_TINT)
	name_cancel = room.button(name_card, 24, 179, 132, 44, "取消", _cancel_name)
	name_apply = room.button(name_card, 168, 179, 262, 44, "确认改名", _submit_name)
	room.paint_button(name_cancel, false)
	room.paint_button(name_apply, true)
	name_apply.add_theme_color_override("font_disabled_color", Color("94a3bf"))
	name_apply.add_theme_stylebox_override("disabled", style("29354e", "40506c", 1, 6))


func _name_layout():
	var screen = get_viewport().get_visible_rect().size
	var top = room.call("_mobile_keyboard_top") if mobile else -1.
	var height = top if top > 0. else screen.y
	var zoom = minf(
		1.24 if mobile else 1., minf((screen.x - 20.) / name_card.size.x, (height - 16.) / name_card.size.y)
	)
	name_card.scale = Vector2.ONE * maxf(.45, zoom)
	name_card.position = ((Vector2(screen.x, height) - name_card.size * name_card.scale) * .5).round()


func _begin_name():
	if not opened or renaming or room.typing or not room.net.supports_rename():
		return
	if not is_instance_valid(name_card):
		_build_name()
	EditGuard.pause_chat(room, room.guard)
	renaming = true
	name_wait = 0
	card.hide()
	name_card.show()
	shade.color = Color("070d198c")
	var current = room.nickname(room.me)
	var fallback = room.net.default_name(room.me)
	name_current.text = "当前昵称   " + current
	name_field.editable = true
	name_field.placeholder_text = "留空使用「" + fallback + "」"
	name_field.text = "" if current == fallback else current
	_name_layout()
	_name_changed(name_field.text)
	name_field.grab_focus()
	name_field.edit()
	name_field.select_all()


func _stop_name():
	if not renaming:
		return
	renaming = false
	name_wait = 0
	name_field.release_focus()
	if mobile:
		DisplayServer.virtual_keyboard_hide()
	name_card.hide()
	card.show()
	shade.color = Color("070d193b")
	EditGuard.resume_chat(room)
	if is_instance_valid(room.stage):
		room.stage.player.chat_active = true


func _cancel_name():
	if not renaming:
		return
	_stop_name()
	refresh_name()


func name_input(e):
	if not e is InputEventKey:
		return false
	if e.keycode == KEY_ESCAPE:
		if e.pressed and not e.echo:
			if name_field.has_ime_text():
				name_field.cancel_ime()
			else:
				_cancel_name()
		return true
	return not name_field.has_focus()


func _name_changed(value):
	if name_wait:
		return
	name_count.text = "%d / 10" % value.length()
	var desired = room.net.clean(value)
	var fallback = room.net.default_name(room.me)
	var problem = ""
	if not desired:
		desired = fallback
		if not value.strip_edges().is_empty():
			problem = "请输入可见的昵称"
	if not problem:
		problem = room.net.name_error(room.me, desired)
	var same = desired == room.nickname(room.me)
	name_apply.text = "恢复默认昵称" if desired == fallback and not same else "确认改名"
	name_apply.disabled = same or problem != ""
	name_hint.text = problem if problem else ("留空恢复默认昵称，修改后全房可见" if same else "全房将看到你改名为「%s」" % desired)
	name_hint.add_theme_color_override("font_color", Color("ffafac" if problem else KEY_TINT))


func rename_error(reason):
	if not renaming:
		return
	name_wait = 0
	name_field.editable = true
	_name_changed(name_field.text)
	name_hint.text = reason
	name_hint.add_theme_color_override("font_color", Color("ffafac"))
	name_field.grab_focus()
	name_field.edit()


func _submit_name():
	if not renaming or name_wait or name_field.has_ime_text():
		return
	_name_changed(name_field.text)
	if name_apply.disabled:
		return
	name_wait = Time.get_ticks_msec() + 6000
	name_apply.disabled = true
	name_apply.text = "正在修改…"
	name_field.editable = false
	var error = room.net.request_rename(name_field.text)
	if error:
		rename_error(error)


func _factory():
	room.open_extension(room.expedition)


func _cards():
	room.open_extension(room.cards)


func _arena():
	room.open_extension(room.shadow, false, true)


func _wolf():
	room.open_extension(room.shadow)


func _primary(id, caption, b, tone):
	primary[id] = b
	if b.get_parent() != self:
		b.reparent(self, false)
	b.text = caption
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 21 if mobile else 18)
	for state in ["normal", "hover", "pressed"]:
		var fill = {"normal": "22324e", "hover": "34496d", "pressed": "1b2a43"}[state]
		var box = style(fill, "647da3" if state == "normal" else "a3bfdf", 1, 8)
		box.content_margin_left = 32
		box.content_margin_right = 4
		b.add_theme_stylebox_override(state, box)
	var icon = Glyph.new(id, tone)
	icon.name = "Icon"
	b.add_child(icon)
	icon.size = Vector2(28, 28)


func _tool(id, b, x, y):
	items[id] = b
	b.reparent(card, false)
	b.position = Vector2(x, y)
	b.size = Vector2(148, 42)
	b.add_theme_font_size_override("font_size", 18)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for con in b.pressed.get_connections():
		b.pressed.disconnect(con.callable)
	b.pressed.connect(_use_tool.bind(id))


func _use_tool(id):
	close_view()
	match id:
		"interact":
			room.show_actions(false)
		"self":
			room.show_actions(true)
		"chat":
			room.open_chat()
		"map":
			room.atlas.toggle()


func _row(id, b, y, title, subtitle, key, color):
	items[id] = b
	b.reparent(card, false)
	b.text = ""
	b.tooltip_text = ""
	b.position = Vector2(8, y)
	b.size = Vector2(PAGE_W - 16, 60 if subtitle else 46)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.show()
	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill = "00000000"
		if state == "hover":
			fill = "3e2939" if id == "exit" else "273955"
		elif state == "pressed":
			fill = "4f303e" if id == "exit" else "304567"
		b.add_theme_stylebox_override(state, style(fill, "00000000", 0, 7))
	var icon = Glyph.new(id, color)
	b.add_child(icon)
	icon.position = Vector2(11, b.size.y * .5 - 15)
	icon.size = Vector2(30, 30)
	titles[id] = room.widget(
		b,
		Label.new(),
		53,
		4 if subtitle else 0,
		240,
		28 if subtitle else b.size.y,
		title,
		19,
		"f2f5ff" if subtitle else color
	)
	if not subtitle:
		return
	notes[id] = room.widget(b, Label.new(), 53, 30, 260, 25, subtitle, 15, "adbfda")
	if not mobile and key:
		var tag = room.widget(b, Label.new(), 267, 8, 42, 23, key, 14, KEY_TINT)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.add_theme_stylebox_override("normal", style("22324d", "475b7c", 1, 5))
		badges[id] = tag


func _rule(y):
	var strip = ColorRect.new()
	card.add_child(strip)
	strip.position = Vector2(18, y)
	strip.size = Vector2(PAGE_W - 36, 1)
	strip.color = Color("344461")
	strip.mouse_filter = MOUSE_FILTER_IGNORE


func _layout():
	var screen = get_viewport().get_visible_rect().size
	if last_screen == screen:
		return
	last_screen = screen
	if renaming:
		_name_layout()
	var field = Field.rect(screen)
	var right = floorf(field.end.x - 12.)
	# Keep the permanent controls on a single line inside the playable area.
	var group = [
		[primary.factory, 168 if mobile else 148],
		[primary.wolf, 144 if mobile else 126],
		[primary.config, 121 if mobile else 105]
	]
	base_width = 0.
	for part in group:
		base_width += part[1] + 8
	var latency_width = 142 if mobile else 126
	var hint_width = 121 if mobile else 104
	unit = minf(1., (right - 12.) / (base_width + latency_width + hint_width + entry.size.x + 14.))
	var x = 12.
	for part in group:
		var btn = part[0]
		btn.get_node("Icon").position = Vector2(9, entry.size.y * .5 - 14)
		btn.position = Vector2(roundf(x), 68)
		btn.size = Vector2(part[1], entry.size.y)
		btn.scale = Vector2.ONE * unit
		x += (part[1] + 8) * unit
	entry.position = Vector2(roundf(right - entry.size.x * unit), 68)
	entry.scale = Vector2.ONE * unit
	shortcut.position = Vector2(roundf(entry.position.x - (hint_width + 7) * unit), 68)
	shortcut.size = Vector2(hint_width, entry.size.y)
	shortcut.scale = Vector2.ONE * unit
	var panel_scale = minf(
		1.26 if mobile else 1.,
		minf((screen.y - entry.position.y - entry.size.y * unit - 24.) / menu_height, (right - 10.) / PAGE_W)
	)
	card.scale = Vector2.ONE * panel_scale
	card.position = Vector2(roundf(right - PAGE_W * panel_scale), roundf(68. + entry.size.y * unit + 8.))
	room.info_ping.size = Vector2(latency_width, entry.size.y)
	room.info_ping.add_theme_font_size_override("font_size", 19 if mobile else 16)
	room.info_ping.scale = Vector2.ONE * unit
	room.info_ping.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _toggle():
	if opened:
		close_view()
	else:
		open_view()


func open_view():
	if (
		opened
		or not entry.is_visible_in_tree()
		or room.loading
		or room.dungeon
		or room.in_shadow()
		or room.typing
		or room.extension_open()
	):
		return
	if get_tree().paused or room.orig.trying or room.leaving.visible or room.home.hooking():
		return
	room.holding = 0
	if room.viewer.opened:
		room.viewer.close_view()
	if room.atlas.opened:
		room.atlas.close_view()
	room.panel.hide()
	room.wheel.hide()
	var actor = room.stage.player
	was_chat = actor.chat_active
	actor._release_controls()
	actor.techniques.cancel_input()
	actor.chat_active = true
	for button in items.values():
		button.show()
	refresh_name()
	opened = true
	move_to_front()
	shade.show()
	_icon()
	refresh()


func close_view():
	if not opened:
		return
	_stop_name()
	opened = false
	shade.hide()
	_icon()
	if is_instance_valid(room.stage) and is_instance_valid(room.stage.player):
		room.stage.player.chat_active = was_chat or room.typing
		room.stage.player._release_controls()


func _outside(e):
	if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		shade.accept_event()
		close_view()


func _respond():
	if attention == "cards":
		_cards()
	elif attention == "coop":
		room.open_coop()
	elif attention == "race":
		room.open_race()


func _icon():
	var bars = entry.get_node("Bars")
	bars.icon = "close" if opened else "menu"
	bars.flagged = attention != "" and not opened
	bars.queue_redraw()
	entry.tooltip_text = "关闭菜单" if opened else "更多功能"


func suppress():
	if opened:
		close_view()
	entry.hide()
	for btn in primary.values():
		btn.hide()
	shortcut.hide()


func refresh():
	if not room.hud_allowed or room.in_shadow():
		suppress()
		return
	_layout()
	if renaming:
		if mobile:
			_name_layout()
		if name_wait and Time.get_ticks_msec() > name_wait:
			rename_error("房主暂未回应，请稍后再试")
	entry.show()
	for btn in primary.values():
		btn.show()
	var prep = room.expedition.active
	var invited = room.activities.invited()
	var link = room.comforts
	var request = link.token != 0 and not link.paired and link.wearer == room.me
	var companion = room.tether.other(room.me)
	var status = [
		prep,
		room.expedition._count() if prep else 0,
		invited,
		request,
		link.paired,
		room.me in room.expedition.ready_ids,
		room.net.profiles.size(),
		prep and room.host and room.expedition._can_depart(),
		companion,
		room.tether.following(room.me),
		room.tether.follower_count(room.me)
	]
	if last_status != status:
		last_status = status
		primary.factory.text = "搜打撤 %d/%d" % [status[1], status[6]] if prep else "搜打撤"
		primary.factory.tooltip_text = (
			("全员已准备，点击出发" if status[7] else "查看准备进度与天赋") if prep else ("发起地下工厂组队" if room.host else "提前设置天赋与开局装备")
		)
		primary.factory.get_theme_stylebox("normal").border_color = Color(GOLD if prep else "647da3")
		primary.factory.add_theme_color_override("font_color", Color(GOLD if prep else "e7edff"))
		var free = room.cards.available()
		var table = room.cards.desk
		var active_game = table.mode != 0
		titles.cards.text = "加入牌桌" if free else "棋牌"
		notes.cards.text = "斗地主 · 彩牌接龙 · 21 点"
		if not room.cards.supported():
			notes.cards.text = "房主需更新到 0.3.17"
		elif active_game:
			notes.cards.text = (
				room.cards.Rules.NAMES[table.mode]
				+ " · "
				+ ("等待入座" if free else ("已满座" if table.stage == "waiting" else "本局进行中"))
			)
		attention = "cards" if free else ("coop" if request else ("race" if invited else ""))
		shortcut.text = "加入牌桌" if free else ("遥控邀请" if request else "比赛邀请")
		items.race.disabled = prep
		titles.race.text = "比赛邀请" if invited else "脱困比赛"
		notes.race.text = "搜打撤组队期间不可用" if prep else ("接受或拒绝邀请" if invited else "单挑或邀请多人参赛")
		titles.tether.text = room.tether.button_title()
		items.tether.disabled = room.tether.following(room.me)
		notes.tether.text = room.tether.description()
		titles.tether.add_theme_color_override("font_color", Color(GOLD if companion else "f2f5ff"))
		titles.coop.text = "协作与遥控"
		notes.coop.text = "收到遥控邀请 · 查看请求" if request else ("遥控已连接 · 可随时断开" if link.paired else "集合、求助、补给和授权")
		for id in ["race", "coop"]:
			var active = invited if id == "race" else (request or link.paired)
			titles[id].add_theme_color_override("font_color", Color(GOLD if active else "f2f5ff"))
		_icon()
	shortcut.visible = attention != "" and not opened
	room.info_ping.position = Vector2(
		roundf(
			(shortcut.position.x if shortcut.visible else entry.position.x) - (room.info_ping.size.x + 12) * unit
		),
		68
	)
