extends CanvasLayer
const Rules = preload("res://multiplayer/cards/card_round.gd")
const Art = preload("res://multiplayer/cards/card_art.gd")
const W = 1080.
const H = 634.
const GOLD = "f1cf8a"
const MINT = "8de2c8"
const SOFT = "a8bfd5"
const LIGHT = "f2f4ff"
const RED = "ffacaa"
const INK = "142137"
const GAMES = ["", "斗地主", "彩牌接龙", "21 点"]
const NOTES = ["", "叫地主，和另两家对抗", "接同色或同点数，先出完获胜", "要牌或停牌，最接近 21 点获胜"]
const RULES = [
	"",
	"每人 17 张，先叫者拿 3 张底牌先出。无人叫时由首家当地主。\n按同类同张数压牌。支持单张、对子、三张、三带一或一对、顺子、连对、飞机带单或对、四带二或两对。顺子最少 5 张，连对最少 3 对，顺牌不含 2 和王。\n两家不出后重新领出。炸弹压普通牌，王炸最大。农民任一人出完，两人都赢。任一人选择加倍，全桌翻倍一次。",
	"每人 5 张。跟同色、同点数或同功能牌。无牌可接就摸一张，轮到下家。\n跳过让下家停一轮。反向改变顺序，双人局可再出一次。+2 让下家摸两张并跳过。换色可以指定下一种颜色。\n先出完获胜。无牌可摸时回收旧牌，若全桌都无法接牌或达到 240 手，手牌最少者胜，并列者和局。",
	"每人先发两张，其他人只能看到你的首张。轮到你时可继续要牌，或停牌保留当前点数。\nJ、Q、K 各算 10 点。A 自动取 1 或 11。达到 21 点或爆点自动停牌。\n不超过 21 点且点数最高者获胜。并列最高者和局，其余玩家判负。全员爆点时全桌和局。"
]
var hub
var room
var shade
var panel
var art = Art.new()
var mobile = false
var page = ""
var last_size = Vector2.ZERO
var buttons = {}
var selected = []
var faces = {}
var mark_key = ""
var action_label
var timer
var toast
var until = 0
var page_index = 0
var dialog
var dialog_block
var picking = false
var chooser
var box_mode = 1
var target = -1
var help_kind = 0


func setup(source):
	hub = source
	room = hub.room
	layer = 177
	mobile = is_instance_valid(room.get("mobile"))
	shade = ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("070c18ab")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	panel = Panel.new()
	shade.add_child(panel)
	panel.size = Vector2(W, H)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()


func _layout():
	var screen = get_viewport().get_visible_rect().size
	if screen == last_size:
		return
	last_size = screen
	var sc = minf(1.36 if mobile else 1.12, minf((screen.x - 28.) / W, (screen.y - 24.) / H))
	panel.scale = Vector2.ONE * sc
	panel.position = ((screen - panel.size * sc) * .5).round()


func tick(now):
	_layout()
	if is_instance_valid(toast):
		toast.visible = now < until
	if is_instance_valid(timer) and hub.view:
		var secs = ceili(maxi(0, hub.due - now) / 1000.)
		var line = ("%d 秒后回大厅" % secs) if hub.view.phase == "result" else ("%d 秒" % secs)
		if timer.text != line:
			timer.text = line
			timer.add_theme_color_override("font_color", Color(GOLD if secs > 7 else RED))


func shutdown():
	hide()
	_dismiss()
	mark_key = ""
	selected.clear()
	if is_instance_valid(chooser):
		chooser.hide()
	picking = false
	_page("")
	art.cache.clear()


func _style(bg, border = "", radius = 10, width = 1):
	var s = StyleBoxFlat.new()
	s.bg_color = Color(bg)
	if border:
		s.border_color = Color(border)
		s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	return s


func _box(x, y, w, h, bg, border = "", radius = 10, parent = null):
	var item = Panel.new()
	(panel if parent == null else parent).add_child(item)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.position = Vector2(x, y)
	item.size = Vector2(w, h)
	item.add_theme_stylebox_override("panel", _style(bg, border, radius))
	return item


func _text(x, y, w, h, words, size = 20, tone = LIGHT, align = 0, parent = null):
	var t = room.widget(panel if parent == null else parent, Label.new(), x, y, w, h, words, size, tone)
	t.horizontal_alignment = align
	t.add_theme_constant_override("outline_size", 0)
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return t


func _block(x, y, w, h, words, size = 19, tone = SOFT, parent = null):
	var t = _text(x, y, w, h, words, size, tone, 0, parent)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_constant_override("line_spacing", 5)
	t.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return t


func _btn(id, x, y, w, h, caption, action, fill = "243a56", size = 19, parent = null):
	var b = room.button(panel if parent == null else parent, x, y, w, h, caption, action)
	b.add_theme_font_size_override("font_size", size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.clip_text = true
	var accent = fill in [GOLD, MINT, "f0bb97", "aac5ff", Art.PALETTE[3]]
	for state in ["normal", "hover", "pressed", "disabled"]:
		var color = Color(fill)
		if state == "hover":
			color = color.lightened(.1)
		if state == "pressed":
			color = color.darkened(.09)
		if state == "disabled":
			color = Color("263b4f")
		var rim = "" if accent or state == "disabled" else "45617d"
		b.add_theme_stylebox_override(state, _style(color.to_html(), rim, 9))
		b.add_theme_color_override(
			"font_color" if state == "normal" else "font_" + state + "_color",
			Color("8096ad" if state == "disabled" else (INK if accent else LIGHT))
		)
	buttons[id] = b
	return b


func _line(y):
	_box(26, y, W - 52, 1, "304662", "", 0)


func _page(key):
	_dismiss()
	page = key
	for child in panel.get_children():
		child.hide()
		child.queue_free()
	timer = null
	action_label = null
	toast = null
	buttons.clear()
	faces.clear()
	var skin = _style("112239" if key != "play" else "102638", "48647e", 18)
	skin.shadow_size = 16
	skin.shadow_color = Color("02071077")
	skin.shadow_offset = Vector2(0, 5)
	panel.add_theme_stylebox_override("panel", skin)


func _heading(title, sub = ""):
	_text(30, 12, 362, 54, title, 27)
	if sub:
		_text(248, 15, 420, 48, sub, 18, SOFT)
	_line(78)


func _close_button(caption = "关闭"):
	_btn("close", 934, 17, 118, 44, caption, back)


func note(text):
	if not visible:
		return
	if not is_instance_valid(toast):
		toast = (
			_text(403, 16, 513, 47, "", 17, GOLD, 1) if page == "skin" else _text(161, 81, 758, 47, "", 19, GOLD, 1)
		)
		toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		toast.add_theme_stylebox_override("normal", _style("172639fa", "ad8755", 8))
		toast.z_index = 32
	toast.text = text
	toast.show()
	until = Time.get_ticks_msec() + 2700


func _user(id):
	if hub.view and hub.view.get("names", {}).has(id):
		return hub.view.names[id]
	return room.nickname(id)


func _me(id):
	return _user(id) + ("（我）" if id == room.me else "")


func show_current():
	if room.me in hub.desk.users:
		if hub.view:
			show_hand()
		else:
			waiting()
	else:
		home()


func changed():
	if page == "home":
		home()
	elif page == "board":
		board()


func back():
	if picking:
		return
	if is_instance_valid(dialog_block):
		_dismiss()
		return
	match page:
		"skin", "board":
			show_current()
		"wait":
			hub.request("leave")
		"play":
			_confirm()
		"result":
			hub.request("back")
		_:
			hub.close_view()


func _stack(kind, x, y, values):
	for i in values.size():
		var t = art.face(panel, room.font, kind, values[i], x + (i - 1) * 52, y + (8 if i != 1 else 0), 91, 126)
		t.pivot_offset = Vector2(45, 113)
		t.rotation = (i - 1) * .21


func home():
	_page("home")
	_heading("棋牌室", "本房积分  %d" % hub.desk.scores.get(room.me, 0))
	_btn("board", 638, 17, 130, 44, "积分榜", board)
	_btn("skin", 786, 17, 130, 44, "牌面设置", skin_menu)
	_close_button()
	var existing = hub.desk.mode
	for kind in range(1, 4):
		var x = 28 + (kind - 1) * 346
		var available = existing == kind and hub.available()
		var hue = ["", GOLD, MINT, "aac5ff"][kind]
		_box(x, 104, 332, 399, ["", "2d3042", "183e43", "203858"][kind], hue if available else "415a71", 14)
		_text(x + 22, 119, 201, 48, GAMES[kind], 26, hue)
		_text(x + 203, 121, 109, 44, "3 人" if kind == 1 else "2 – 6 人", 17, SOFT, 2)
		var demo = [[], [32, 37, 40], [2, 24, 52], [41, 44]][kind]
		if kind == 3:
			var a = art.face(panel, room.font, kind, demo[0], x + 82, 188, 100, 137)
			a.pivot_offset = Vector2(50, 117)
			a.rotation = -.16
			var b = art.face(panel, room.font, kind, demo[1], x + 149, 188, 100, 137)
			b.pivot_offset = Vector2(50, 117)
			b.rotation = .14
		else:
			_stack(kind, x + 120, 181, demo)
		var detail = NOTES[kind]
		if existing == kind:
			detail = "  ·  ".join(
				["等待入座" if hub.desk.stage == "waiting" else "本局进行中", "%d 人在桌" % hub.desk.users.size()]
			)
		_text(x + 11, 329, 310, 43, detail, 17, LIGHT, 1)
		_btn("rules%d" % kind, x + 21, 373, 290, 42, "查看玩法", rules.bind(kind), "243a56", 17)
		var label = (
			"开桌"
			if not existing
			else ("加入牌桌" if available else ("已满座" if existing == kind and hub.desk.stage == "waiting" else "已有牌局"))
		)
		var go = _btn(
			"open%d" % kind,
			x + 21,
			427,
			290,
			54,
			label,
			hub.request.bind("join") if available else hub.request.bind("open", kind),
			hue,
			21
		)
		go.disabled = (existing > 0 and not available) or (not existing and room.net.rules[0] < Rules.minimum(kind))
		if not existing and go.disabled:
			go.text = "房间人数上限不足"
	_text(35, 518, 1010, 44, "胜 +40 分       负 −20 分       和局 0 分       斗地主可全桌加倍", 21, GOLD, 1)
	_text(20, 562, 1040, 39, "输家返回大厅时换上蓝色绳缚。与狼人杀共用本房积分，房间解散后清零。", 17, SOFT, 1)


func board():
	_page("board")
	_heading("本房积分榜", "棋牌与狼人杀共用")
	_close_button("返回")
	var scores = hub.desk.scores
	var people = scores.keys()
	people.sort_custom(func(a, b): return scores[a] > scores[b] if scores[a] != scores[b] else a < b)
	if not people:
		_text(0, 273, W, 42, "正在获取积分…", 21, SOFT, 1)
	for i in people.size():
		var id = people[i]
		var x = 30 + int(i / 8) * 517
		var y = 105 + (i % 8) * 58
		var rank = i + 1
		while rank > 1 and scores[people[rank - 2]] == scores[id]:
			rank -= 1
		_box(x, y, 500, 50, "234655" if room.me == id else "1b304a", "456986" if room.me == id else "", 7)
		_text(x + 15, y + 2, 49, 46, "%02d" % rank, 18, GOLD if rank <= 3 else SOFT, 1)
		_text(x + 78, y + 2, 290, 46, _me(id), 19, room.player_color(id))
		_text(x + 363, y + 2, 114, 46, "%d 分" % scores[id], 20, MINT if scores[id] >= 0 else RED, 2)
	_text(28, 577, 1024, 40, "只计本房在线玩家  ·  断线重连保留积分", 17, SOFT, 1)


func waiting():
	_page("wait")
	var d = hub.desk
	var kind = d.mode
	var seated = d.users
	if not seated:
		return
	var owner = room.me == seated[0]
	var need = Rules.minimum(kind)
	var maxui = mini(room.net.rules[0], Rules.capacity(kind))
	_heading(GAMES[kind], "等待入座     %d / %d" % [seated.size(), maxui])
	_btn("rules", 786, 17, 130, 44, "玩法", rules.bind(kind))
	_close_button("离桌")
	_text(35, 109, 1010, 51, "让朋友点大厅上方的「加入牌桌」" if seated.size() < maxui else "玩家已到齐", 24, LIGHT, 1)
	var cols = mini(3, maxui)
	var width = 304
	for i in maxui:
		var x = (W - (width + 14) * cols + 14) * .5 + (i % cols) * (width + 14)
		var y = (243 if maxui <= 3 else 184) + int(i / cols) * 125
		var ready = seated.size() > i
		_box(x, y, width, 111, "203b50" if ready else "1a2d43", "51768a" if ready else "314860", 12)
		_text(
			x + 12,
			y + 12,
			width - 24,
			35,
			"开桌者" if i == 0 else ("已入座" if ready else "第 %d 席" % (i + 1)),
			16,
			GOLD if i == 0 else SOFT,
			1
		)
		_text(
			x + 10,
			y + 50,
			width - 20,
			44,
			_me(seated[i]) if ready else "等待加入",
			20,
			room.player_color(seated[i]) if ready else "7590a8",
			1
		)
	_text(36, 446, W - 72, 43, "获胜 +40 分    输 −20 分    和局不变    输家回大厅换上蓝色绳缚", 18, SOFT, 1)
	var action = "开始发牌" if owner else "等待开桌者开始"
	if seated.size() < need:
		action = "还差 %d 人" % (need - seated.size())
	var start = _btn("start", 354, 514, 372, 69, action, hub.request.bind("start"), GOLD, 22)
	start.disabled = not owner or seated.size() < need


func _dialog(h, width = 728):
	_dismiss()
	if is_instance_valid(toast):
		until = 0
		toast.hide()
	dialog_block = ColorRect.new()
	panel.add_child(dialog_block)
	dialog_block.size = panel.size
	dialog_block.color = Color("071421ce")
	dialog_block.mouse_filter = Control.MOUSE_FILTER_STOP
	dialog_block.z_index = 22
	dialog = _box((W - width) * .5, (H - h) * .5, width, h, "14273e", "68869f", 16, dialog_block)
	dialog.mouse_filter = Control.MOUSE_FILTER_STOP


func _dismiss():
	if is_instance_valid(dialog_block):
		dialog_block.hide()
		dialog_block.queue_free()
	dialog_block = null
	dialog = null


func rules(kind):
	_dialog(446)
	_text(28, 15, 640, 52, GAMES[kind] + "  ·  玩法", 24, GOLD, 0, dialog)
	_block(28, 79, 670, 225, RULES[kind], 19, LIGHT, dialog)
	_text(28, 301, 670, 44, "获胜 +40 分    输 −20 分    和局 0 分    输家回厅换上蓝色绳缚", 17, SOFT, 0, dialog)
	_btn("dismiss", 226, 364, 276, 55, "知道了", _dismiss, MINT, 20, dialog)


func _confirm():
	if not hub.view or hub.view.get("offline", []):
		return
	_dialog(264)
	var d = hub.view
	_text(24, 15, 680, 60, "确定认输？", 25, GOLD, 0, dialog)
	var msg = "本局将结束，你会扣 %d 分，回大厅时换上蓝色绳缚。" % (20 * d.mult)
	if d.mode == 1 and d.boss:
		msg += " 同阵营的玩家也会判负。"
	elif d.seats.size() > 2:
		msg += " 其余玩家按和局结算。"
	_block(24, 83, 680, 74, msg, 19, LIGHT, dialog)
	_btn("cancel", 24, 183, 329, 56, "继续打牌", _dismiss, MINT, 20, dialog)
	_btn("fold", 371, 183, 329, 56, "确认认输", hub.request.bind("fold"), "663748", 20, dialog)


func _seat_row(d):
	var step = 1032. / d.seats.size()
	for i in d.seats.size():
		var id = d.seats[i]
		var x = 27 + i * step
		var lit = d.turn == id
		_box(x, 85, step - 7, 74, "294c50" if lit else "18364a", GOLD if lit else "365366", 9)
		_text(x + 6, 87, step - 19, 36, _me(id), 17 if step < 200 else 19, GOLD if lit else LIGHT, 1).tooltip_text = _me(
			id
		)
		var line = "%d 张" % d.counts[id]
		if id in d.offline:
			line = "掉线 · 等待重连"
		elif d.mode == Rules.LAND and d.boss:
			line = ("地主" if d.boss == id else "农民") + "  ·  " + line
		elif d.mode == Rules.POINTS:
			line = ("已停牌" if id in d.held else "明牌 " + Rules.PIPS[Rules.Land.rank_of(d.up[id])]) + " · " + line
		elif d.mode == Rules.COLORS and d.counts[id] == 1:
			line = "只剩 1 张"
		_text(x + 6, 121, step - 19, 31, line, 16, RED if id in d.offline else MINT, 1)


func _table_strip(kind, values, center, y, w, h, available):
	var count = values.size()
	if count == 0:
		return
	var spacing = minf(w + 6., (available - w) / maxi(1, count - 1))
	var left = center - (w + spacing * (count - 1)) * .5
	for i in count:
		var face = art.face(panel, room.font, kind, values[i], roundf(left + spacing * i), y, w, h)
		face.enlarge_index = spacing < w or w <= 56


func _middle(d):
	_box(26, 172, 1028, 188, "113d40", "37615e", 14)
	if d.offline:
		_text(64, 204, 952, 54, "等待 " + _user(d.offline[0]) + " 重连", 25, GOLD, 1)
		_text(64, 269, 952, 46, "已暂停计时，30 秒内没有返回将按认输处理", 19, SOFT, 1)
		return
	if d.mode == Rules.LAND:
		_text(43, 197, 194, 31, "底牌", 17, SOFT, 1)
		_table_strip(d.mode, d.base if d.base else [-1, -1, -1], 140, 240, 49, 72, 185)
		_box(249, 199, 1, 130, "416164", "", 0)
		if d.table:
			_text(263, 180, 779, 39, _user(d.leader) + "    " + d.status, 19, GOLD, 1)
			_table_strip(d.mode, d.table, 650, 224, 79, 114, 747)
		else:
			var caption = "轮流叫地主" if d.phase == "bid" else ("选择是否加倍" if d.phase == "double" else "自由出牌")
			_text(256, 205, 792, 60, caption, 29, LIGHT, 1)
			_text(256, 268, 792, 42, d.status, 19, MINT, 1)
	elif d.mode == Rules.COLORS:
		art.face(panel, room.font, d.mode, d.table[0], 350, 189, 106, 153)
		_text(
			487,
			195,
			518,
			46,
			"接 " + Rules.INKS[d.ink] + "  ·  " + (Rules.FACES[d.table[0] % 13] if d.table[0] < 52 else "换色"),
			25,
			LIGHT
		)
		_box(488, 245, 90, 6, Art.PALETTE[d.ink], "", 3)
		var detail = "顺时针" if d.order > 0 else "逆时针"
		_text(487, 260, 540, 38, detail + "    剩余牌堆 %d 张" % d.remaining, 17, SOFT)
		_text(487, 299, 547, 39, d.status, 18, MINT)
	else:
		var score = Rules.points(d.hand)
		_text(45, 192, 986, 45, "你的点数", 19, SOFT, 1)
		_text(45, 225, 986, 71, str(score), 49, RED if score > 21 else GOLD, 1)
		var hint = (
			"爆点 · 等待其他人" if score > 21 else ("已停牌 · 等待其他人" if room.me in d.held else "A 自动算 1 或 11  ·  超过 21 点即爆点")
		)
		_text(45, 296, 986, 44, hint, 18, MINT, 1)


func _hand(d):
	var cards = d.hand
	var limit = 20
	page_index = clampi(page_index, 0, maxi(0, int((cards.size() - 1) / limit)))
	var chunk = cards.slice(page_index * limit, (page_index + 1) * limit)
	var points = d.mode == Rules.POINTS
	var width = 111. if points else 89.
	var step = minf(width + 16., (1010. - width) / maxi(1, chunk.size() - 1))
	var x = (W - width - (chunk.size() - 1) * step) * .5
	var mine = room.me == d.turn and d.phase == "play" and not d.offline
	for i in chunk.size():
		var id = chunk[i]
		var can = mine and d.mode != Rules.POINTS
		var f = art.face(
			panel,
			room.font,
			d.mode,
			id,
			roundf(x + i * step),
			376 if points else 399,
			width,
			156 if points else 124,
			can
		)
		f.enlarge_index = step < width
		if can:
			if d.mode == Rules.COLORS:
				f.playable = Rules.fits(id, d.table[0], d.ink)
			f.pressed.connect(pick.bind(id))
			f.chosen = id in selected
			if f.chosen:
				f.position.y -= 19
		faces[id] = f
	if cards.size() > limit:
		_btn("prev", 28, 535, 83, 37, "上一页", _flip.bind(-1), "243a56", 15).disabled = page_index == 0
		_btn("next", 28, 577, 83, 37, "下一页", _flip.bind(1), "243a56", 15).disabled = (
			(page_index + 1) * limit >= cards.size()
		)
		_text(125, 546, 155, 48, "%d / %d 页" % [page_index + 1, ceili(cards.size() / float(limit))], 16, SOFT)


func _flip(dir):
	page_index += dir
	show_hand()


func _footer(d):
	var mine = room.me == d.turn
	var awaiting = d.phase == "double" and not d.answered
	var left = 245. if d.hand.size() > 20 else 35.
	if d.offline:
		_text(220, 545, 640, 56, "重连后自动继续", 19, SOFT, 1)
		return
	if not mine and not awaiting:
		var status = "等待其他人选择倍率" if d.phase == "double" else "等待 " + _user(d.turn) + " 操作"
		_text(216, 545, 648, 57, status, 21, SOFT, 1)
		return
	if d.phase in ["bid", "double"]:
		var call = d.phase == "bid"
		_btn("no", 287, 546, 244, 61, "不叫" if call else "不加倍", hub.play.bind("yield" if call else "normal"))
		_btn(
			"yes",
			550,
			546,
			244,
			61,
			"叫地主" if call else "全桌加倍 ×2",
			hub.play.bind("bid" if call else "double"),
			GOLD,
			21
		)
		return
	if d.mode == Rules.POINTS:
		_btn("hold", 287, 546, 244, 61, "停牌", hub.play.bind("hold"))
		_btn("take", 550, 546, 244, 61, "要牌", hub.play.bind("take"), GOLD, 21).disabled = d.remaining == 0
		return
	action_label = _text(left, 545, 322, 61, "", 18, MINT)
	if d.mode == Rules.LAND:
		_btn("reset", 379, 546, 125, 61, "重选", _select.bind([]))
		_btn("hint", 515, 546, 140, 61, "提示", hint)
		_btn("pass", 666, 546, 145, 61, "不出", hub.play.bind("pass")).disabled = not d.combo
	else:
		_btn("draw", 623, 546, 188, 61, "摸一张", hub.play.bind("draw")).disabled = d.hand.any(
			func(c): return Rules.fits(c, d.table[0], d.ink)
		)
	_btn("play", 823, 546, 228, 61, "出牌", play_selection, GOLD, 22)
	_refresh_buttons()


func _refresh_buttons():
	if not is_instance_valid(action_label) or not buttons.has("play"):
		return
	var d = hub.view
	var valid = false
	var label = "出牌"
	if d.mode == Rules.LAND:
		var combo = Rules.Land.classify(selected)
		valid = Rules.Land.beats(combo, d.combo)
		action_label.text = (
			"点选手牌，可多选" if not selected else (("已选 %d 张  ·  " % selected.size() + combo[0]) if combo else "牌型不成立")
		)
		if not valid and combo:
			action_label.text = "请出更大的同类牌"
		buttons.reset.disabled = not selected
	else:
		valid = selected.size() == 1 and Rules.fits(selected[0], d.table[0], d.ink)
		if valid and selected[0] >= 52:
			label = "选择颜色"
		action_label.text = (
			("点击亮牌，再点出牌" if buttons.draw.disabled else "无牌可接，请摸一张")
			if not selected
			else Rules.label(d.mode, selected[0])
		)
	buttons.play.disabled = not valid
	buttons.play.text = label


func _select(ids):
	selected = ids.duplicate()
	for id in faces:
		var item = faces[id]
		item.chosen = id in selected
		item.position.y = 380 if item.chosen else 399
		item.queue_redraw()
	_refresh_buttons()


func pick(id):
	if is_instance_valid(dialog) or not faces.has(id) or hub.now_wait:
		return
	if not faces[id].playable:
		note("接同色、同点数或换色牌")
		return
	var copy = selected.duplicate()
	if id in copy:
		copy.erase(id)
	elif hub.view.mode == Rules.COLORS:
		copy = [id]
	else:
		copy.append(id)
	_select(copy)


func hint():
	var guess = Rules.Land.suggest(hub.view.hand, hub.view.combo)
	_select(guess)
	if not guess:
		note("没有能压过的牌，可以点「不出」")


func play_selection():
	if not selected or hub.now_wait:
		return
	if hub.view.mode == Rules.LAND:
		hub.play("play", selected.duplicate())
	elif selected[0] >= 52:
		_dialog(246)
		_text(34, 18, 508, 52, "选择下一种颜色", 24, GOLD, 0, dialog)
		_btn("cancel", 578, 20, 119, 48, "取消", _dismiss, "243a56", 18, dialog)
		for k in 4:
			_btn(
				"color%d" % k, 26 + 171 * k, 99, 157, 106, Rules.INKS[k], _color.bind(k), Art.PALETTE[k], 22, dialog
			)
	else:
		hub.play("play", [selected[0], -1])


func _color(k):
	_dismiss()
	hub.play("play", [selected[0], k])


func show_hand():
	var d = hub.view
	if not d:
		return
	if d.phase == "result":
		_results(d)
		return
	var key = "%d/%d" % [hub.epoch, d.step]
	if mark_key != key:
		mark_key = key
		selected.clear()
		page_index = 0
	_page("play")
	_text(28, 9, 248, 58, GAMES[d.mode] + ("    ×%d" % d.mult if d.mode == 1 else ""), 25, GOLD)
	var title = "轮到你" if room.me == d.turn else (_user(d.turn) + " 的回合" if d.turn else "选择倍率")
	if d.offline:
		title = "牌局暂停"
	_text(239, 12, 450, 53, title, 22, MINT if room.me == d.turn else LIGHT, 1)
	timer = _text(692, 12, 104, 53, "", 22, GOLD, 1)
	_btn("rules", 820, 15, 106, 47, "玩法", rules.bind(d.mode))
	_btn("giveup", 938, 15, 115, 47, "认输", _confirm, "29394d", 18).disabled = not d.offline.is_empty()
	_seat_row(d)
	_middle(d)
	_hand(d)
	_footer(d)
	tick(Time.get_ticks_msec())


func _results(d):
	_page("result")
	_heading(GAMES[d.mode] + " · 结算", "全桌加倍 ×2" if d.mult == 2 else "")
	timer = _text(777, 10, 273, 56, "", 17, SOFT, 2)
	var delta = d.delta[room.me]
	var verdict = "胜利" if delta > 0 else ("失利" if delta < 0 else "和局")
	_text(
		30,
		86,
		1020,
		65,
		"%s    %+d 分" % [verdict, delta] if delta else "和局     0 分",
		32,
		MINT if delta > 0 else (RED if delta < 0 else LIGHT),
		1
	)
	_text(40, 147, 1000, 38, d.summary, 19, GOLD, 1)
	var ids = d.seats.duplicate()
	ids.sort_custom(func(a, b): return d.delta[a] > d.delta[b])
	var base_y = 191 + (6 - ids.size()) * 20
	for i in ids.size():
		var id = ids[i]
		var x = 136
		var y = base_y + i * 44
		var data = d.delta[id]
		var what = "剩 %d 张" % d.counts[id]
		if d.mode == Rules.POINTS:
			var pts = d.totals[id]
			what = ("%d 点" % pts) + (" · 爆点" if pts > 21 else "")
		elif d.mode == Rules.LAND:
			what = ("地主" if id == d.boss else "农民") + " · " + what
		_box(x, y, 808, 40, "274754" if id == room.me else "1b334c", "", 6)
		_text(x + 21, y, 296, 40, _me(id), 18)
		_text(x + 329, y, 183, 40, what, 17, SOFT)
		_text(
			x + 516,
			y,
			99,
			40,
			"%+d" % data if data else "0",
			20,
			MINT if data > 0 else (RED if data < 0 else SOFT),
			1
		)
		_text(x + 632, y, 150, 40, "本房 %d 分" % d.scores[id], 18, LIGHT, 2)
	var hint = "返回大厅时将换上蓝色绳缚" if delta < 0 else "你的大厅装备保持不变"
	_text(35, 465, 1010, 46, hint, 19, GOLD if delta < 0 else SOFT, 1)
	_btn("return", 345, 529, 390, 70, "返回大厅", hub.request.bind("back"), GOLD, 23)
	tick(Time.get_ticks_msec())


func _skin_game(kind):
	box_mode = kind
	target = -1
	skin_menu()


func _target_selected(id):
	target = id
	skin_menu()


func _grid_face(id, x, y):
	# Always show the source artwork in this selector. Even a shared custom
	# picture should never make different physical cards hard to recognize.
	var card = art.face(dialog, room.font, box_mode, id, x, y, 62, 88, true, false, true)
	card.enlarge_index = box_mode != Rules.COLORS
	card.chosen = target == id
	card.pressed.connect(_target_selected.bind(id))
	buttons["face%d" % id] = card
	if art.saved(box_mode, id):
		_box(x + 47, y - 3, 15, 15, MINT, "112239", 8, dialog)


func _choose_card():
	var colored = box_mode == Rules.COLORS
	var last = Rules.size_of(box_mode) - 52
	_dialog(576 if last else 484, 1020)
	_text(22, 12, 268, 53, GAMES[box_mode] + "  ·  选择牌面", 23, GOLD, 0, dialog)
	_box(298, 32, 12, 12, MINT, "", 6, dialog)
	_text(319, 14, 229, 49, "已单独换过图", 17, SOFT, 0, dialog)
	_btn(
		"all_cards",
		588,
		15,
		265,
		49,
		"整副共用一张图",
		_target_selected.bind(-1),
		MINT if target < 0 else "27425b",
		18,
		dialog
	)
	_btn("cancel_grid", 869, 15, 128, 49, "取消", _dismiss, "243a56", 18, dialog)
	for row in 4:
		var y = 80 + 98 * row
		var name_ = Rules.INKS[row] if colored else ["黑桃", "红心", "梅花", "方块"][row]
		var tint = ["ff8588", "78c8ff", "8cdd89", "ffe272"][row] if colored else (RED if row % 2 else LIGHT)
		_text(12, y, 74, 88, name_, 18, tint, 1, dialog)
		for col in 13:
			var id = row * 13 + col if colored else [11, 12, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10][col] * 4 + row
			_grid_face(id, 93 + 70 * col, y)
	if last:
		_text(12, 472, 74, 88, "换色" if colored else "双王", 18, GOLD, 1, dialog)
		for i in last:
			var x = 93 + i * 168
			_grid_face(52 + i, x, 472)
			_text(x + 68, 472, 88, 88, Rules.label(box_mode, 52 + i), 17, SOFT, 1, dialog)


func skin_menu():
	_page("skin")
	_heading("牌面设置", "仅在本机显示")
	_close_button("返回")
	for i in range(1, 4):
		_btn(
			"tab%d" % i,
			30 + 344 * (i - 1),
			98,
			332,
			56,
			GAMES[i],
			_skin_game.bind(i),
			MINT if i == box_mode else "233751",
			20
		)
	_box(30, 177, 405, 423, "12383f", "365862", 12)
	var example = [0, 41, 16, 44][box_mode] if target < 0 else target
	art.face(panel, room.font, box_mode, example, 123, 210, 218, 307, false, target < 0)
	var caption = "整副牌预览" if target < 0 else Rules.label(box_mode, target)
	var credit = not art.saved(box_mode, target) and not art.saved(box_mode, -1)
	_text(44, 523 if credit else 534, 376, 46, caption, 19, LIGHT, 1)
	if credit:
		_text(
			44,
			564,
			376,
			26,
			("VerzatileDev" if box_mode == Rules.COLORS else "Austin Gabriel") + "   ·   CC0",
			15,
			SOFT,
			1
		)
	_text(475, 185, 538, 44, "选择要修改的牌", 21, GOLD)
	var scope = "整副共用一张图" if target < 0 else Rules.label(box_mode, target)
	_btn("scope", 475, 241, 553, 56, scope + "    ·    更改范围", _choose_card, "25405e", 19)
	var single = target >= 0
	var saved = art.saved(box_mode, target)
	var line = "已使用单张图片" if single and saved else ("使用整副共用图" if art.saved(box_mode, -1) else "使用默认牌面")
	_text(476, 313, 548, 38, line, 18, MINT)
	_block(
		476, 363, 550, 91, "单张设置优先于整副设置，点数和花色始终保留。\\n支持 PNG、JPG、WebP，建议竖图，最大 16 MB。".replace("\\n", "\n"), 17, SOFT
	)
	_btn("picture", 475, 465, 554, 62, "选择图片", _select_file, GOLD, 21)
	_btn("reset_art", 475, 540, 554, 53, "移除单张图片" if single else "移除整副共用图", _reset_art).disabled = not saved


func _reset_art():
	var ok = art.clear_art(box_mode, target)
	skin_menu()
	note("已移除本机设置" if ok else "无法移除图片")


func _select_file():
	if picking:
		return
	picking = true
	var filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;图片;image/png,image/jpeg,image/webp"])
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var err = DisplayServer.file_dialog_show(
			"选择牌面图片", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, filters, _from_native
		)
		if err == OK:
			return
	if not is_instance_valid(chooser):
		chooser = FileDialog.new()
		add_child(chooser)
		chooser.access = FileDialog.ACCESS_FILESYSTEM
		chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		chooser.title = "选择牌面图片"
		chooser.filters = filters
		chooser.file_selected.connect(_apply_file)
		chooser.canceled.connect(func(): picking = false)
	chooser.popup_centered_ratio(.85)


func _from_native(ok, paths, _filter):
	if ok and paths.size() > 0:
		_apply_file(paths[0])
	else:
		picking = false


func _apply_file(path):
	picking = false
	if not hub.opened or page != "skin":
		return
	var message = art.put(box_mode, target, path)
	skin_menu()
	note(message if message else "已保存到本机")
