extends Node
# The vote card is rebuilt on a vote or a phase change. Keep the chat panel
# alongside it, and borrow the real LineEdit (including its IME and signals).
const HISTORY = 96
const WIDTH = 390.
const HEIGHT = 390.
var ui
var room
var panel
var title
var audience
var fold
var send
var log_view
var empty
var active = false
var folded = false
var lines = []
var saved = []
var last_layout = []


func setup(source):
	ui = source
	room = source.room
	room.chatbox.focus_entered.connect(_input_focused)


func _build():
	panel = Panel.new()
	ui.menu_layer.add_child(panel)
	panel.name = "MeetingChat"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", ui.style("101b30fd", "637fa5", 12))
	title = ui.label(panel, 16, 8, 134, 40, "会议聊天", 21, ui.GOLD)
	audience = ui.label(panel, 122, 8, 160, 40, "全房可见", 15, "9db6d5")
	fold = ui.btn(panel, 0, 8, 72, 39, "收起", _fold, false, 16)
	var line = ColorRect.new()
	panel.add_child(line)
	line.color = Color("344965")
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 15
	line.offset_right = -15
	line.offset_top = 53
	line.offset_bottom = 54
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_view = RichTextLabel.new()
	panel.add_child(log_view)
	log_view.position = Vector2(16, 64)
	log_view.add_theme_font_override("normal_font", room.font)
	log_view.add_theme_font_size_override("normal_font_size", 18)
	log_view.add_theme_color_override("default_color", Color("e4efff"))
	log_view.add_theme_constant_override("line_separation", 5)
	log_view.add_theme_constant_override("paragraph_separation", 6)
	log_view.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	log_view.scroll_following = true
	log_view.focus_mode = Control.FOCUS_NONE
	empty = ui.label(panel, 16, 70, WIDTH - 32, 58, "还没有人发言", 17, "9db6d5")
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	send = ui.btn(panel, 0, 0, 78, 46, "发送", _submit, true)


func _in_meeting():
	return ui.game.active and ui.game.data.get("phase", "") in ["talk", "vote"]


func _open():
	if active:
		return
	if not is_instance_valid(panel):
		_build()
	var field = room.chatbox
	saved = [
		field.get_parent(),
		field.get_index(),
		field.position,
		field.size,
		field.placeholder_text,
		field.text,
		field.caret_column
	]
	field.reparent(panel, false)
	field.clear()
	lines.clear()
	empty.show()
	log_view.clear()
	last_layout.clear()
	folded = false
	active = true


func close():
	if not active:
		return
	active = false
	if room.typing:
		room.close_chat()
	var field = room.chatbox
	field.hide()
	field.reparent(saved[0], false)
	saved[0].move_child(field, mini(saved[1], saved[0].get_child_count() - 1))
	field.position = saved[2]
	field.size = saved[3]
	field.placeholder_text = saved[4]
	field.text = saved[5]
	field.caret_column = saved[6]
	saved.clear()
	lines.clear()
	log_view.clear()
	panel.hide()
	folded = false


func inside(point):
	return active and panel.is_visible_in_tree() and panel.get_global_rect().has_point(point)


func pointer(event):
	if not active or not panel.visible:
		return false
	var within = inside(event.position)
	# Click history to leave the input, or click directly through to a ballot.
	if room.typing and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if (
			not room.chatbox.get_global_rect().has_point(event.position)
			and not send.get_global_rect().has_point(event.position)
		):
			room.close_chat()
	return within


func _input_focused():
	if active and not room.typing and not folded:
		room.open_chat()


func reveal():
	if not _in_meeting() or ui.asking:
		return
	folded = false
	sync()


func focus_chat():
	if not _in_meeting():
		return
	room.open_chat()
	if room.typing:
		room.chatbox.grab_focus()
		room.chatbox.edit()


func _fold():
	if room.typing:
		room.close_chat()
	folded = true
	panel.hide()
	last_layout.clear()
	ui.fit()


func _submit():
	if not active or folded or not ui.game.chat_allowed():
		return
	if not room.typing:
		focus_chat()
	if room.chatbox.has_ime_text():
		room.chatbox.apply_ime()
	room.submit_chat(room.chatbox.text)


func receive(id, message):
	if not _in_meeting():
		return false
	if message.is_empty():
		return true
	_open()
	var who = "P%d" % id
	var nick = room.nickname(id)
	if nick != who:
		who += "  " + nick
	if id == room.me:
		who += " · 我"
	if lines.size() == HISTORY:
		lines.pop_front()
		log_view.remove_paragraph(0)
	if lines:
		log_view.newline()
	# add_text keeps player names and messages literal, including BBCode tags.
	log_view.push_color(ui.game.ALLY_RED if ui.game.red_name(id) else room.player_color(id).lightened(.14))
	log_view.add_text(who + "   ")
	log_view.pop()
	log_view.add_text(message)
	lines.append([id, message])
	empty.hide()
	return true


func _keyboard_height(screen):
	if not ui.mobile or not room.typing or not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return 0.
	var pixels = DisplayServer.virtual_keyboard_get_height()
	var window = DisplayServer.window_get_size()
	if pixels <= 0 or window.y <= 0:
		return 0.
	return minf(screen.y * .55, pixels * screen.y / float(window.y))


func _layout():
	var card = ui.card
	var screen = get_viewport().get_visible_rect().size
	var height = _keyboard_height(screen)
	var key = [screen, card.get_instance_id(), card.size, height]
	if key == last_layout:
		return
	last_layout = key
	var pad = clampf(minf(screen.x, screen.y) * .023, 8., 20.)
	var area = screen - Vector2(pad * 2., pad * 2. + height)
	var gap = 14.
	var stacked = area.x < area.y * 1.15
	var dim = (
		Vector2(card.size.x, clampf(area.y * card.size.x / area.x - card.size.y - gap, 238., 410.))
		if stacked
		else Vector2(WIDTH, HEIGHT)
	)
	var pair = (
		Vector2(card.size.x, card.size.y + gap + dim.y)
		if stacked
		else Vector2(card.size.x + gap + dim.x, card.size.y)
	)
	var s = minf(1.22, minf(area.x / pair.x, area.y / pair.y))
	panel.scale = Vector2.ONE * s
	panel.size = dim
	card.scale = Vector2.ONE * s
	if stacked:
		var origin = ((area - pair * s) * .5 + Vector2.ONE * pad).round()
		card.position = origin
		panel.position = origin + Vector2(0, roundf((card.size.y + gap) * s))
	else:
		panel.position = (area + Vector2.ONE * pad - dim * s).round()
		card.position = (
			Vector2(
				(panel.position.x - gap * s + pad - card.size.x * s) * .5, pad + (area.y - card.size.y * s) * .5
			)
			. round()
		)
	fold.position.x = dim.x - fold.size.x - 12
	log_view.size = Vector2(dim.x - 30., dim.y - 134.)
	empty.size.x = dim.x - 32
	send.position = dim - send.size - Vector2(12, 13)
	room.chatbox.size = Vector2(send.position.x - 21, send.size.y)


func sync():
	if not _in_meeting():
		close()
		return
	_open()
	room.chatlog.hide()
	room.chatkey.hide()
	room.chatmode.hide()
	var visible_card = (
		not ui.asking and not room.leaving.visible and not room.atlas.opened and is_instance_valid(ui.card)
	)
	panel.visible = visible_card and not folded
	if not visible_card:
		return
	ui.shade.show()
	if folded:
		return
	_layout()
	var field = room.chatbox
	field.position = Vector2(12, send.position.y)
	field.placeholder_text = (
		("发送后随机显示一种呜声" if ui.game.council_rules36() else "只能发送呜声")
		if ui.game.data.out
		else ("输入消息" if ui.mobile else "T 或点击输入 · Enter 发送")
	)
	field.show()
	send.disabled = field.text.strip_edges().is_empty() and not field.has_ime_text()
