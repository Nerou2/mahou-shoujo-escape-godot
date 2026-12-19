extends Control

# Only accepted steps go to the host. Gestures and animations stay local.
enum { WIRE, DIAL, FADER, FILTER, SIGNAL, PATTERN, CARD, COOLANT, PIPES, PAIRS, WAVE, SORT }
const WHITE = Color("eaf5ff")
const INK = Color("0a1424")
const MINT = Color("83ebcb")
const GOLD = Color("ffd298")
const PINK = Color("ff9c9b")
const COLORS = [MINT, GOLD, Color("9fb8ff"), Color("f7a4c3")]
const HEADINGS = ["接通线路", "校准仪表", "平衡滑杆", "清理滤网", "消除干扰", "复原灯序", "刷卡验证", "补充冷却液", "接通管道", "符文翻牌", "波形调谐", "能量分流"]
const TIPS = [
	"拖动接线，或依次点选两侧相同的图形",
	"指针进入亮区时，点仪表或「校准」",
	"把每个滑杆移到双箭头之间的亮带",
	"把叶片拖进右侧回收口，也可分两次点选",
	"点中移动的闪电光圈，消除干扰",
	"先看亮灯，再按相同顺序轻点图形",
	"按住左侧通行卡，向右匀速拉到底",
	"按住液罐加注，液面进入亮带时松手",
	"轻点方块转动管道，连通两侧接口",
	"翻开两张卡，找出三对相同符文",
	"拖动旋钮使两条波形重合，再点右侧对勾",
	"点选下方同图形的出口，引导能量球入槽"
]
const READY = [
	"选任意一端开始",
	"等待指针进入亮区",
	"拖动滑杆或轻点亮带",
	"选取任意一片叶子",
	"瞄准闪电光圈",
	"按亮灯顺序点按",
	"从左向右刷一次，约用 1 秒",
	"任选一罐，按住加注",
	"每次顺时针转动 90°，接通后自动锁定",
	"每次翻开两张，配对成功会保留",
	"青色是当前波形，金色是目标波形",
	"能量球到达前可以切换出口"
]
const OK_TEXT = [
	"接通成功", "校准成功", "校准成功", "叶片已回收", "干扰已清除", "顺序正确", "刷卡成功，正在验证…", "冷却液已加满", "管道已锁定", "符文配对成功", "频率已锁定", "分流成功"
]
const BIN = Vector2(537, 183)
const LEAVES = [Vector2(114, 137), Vector2(226, 230), Vector2(351, 133)]
const LEAVES4 = [Vector2(110, 134), Vector2(193, 228), Vector2(280, 132), Vector2(360, 230)]
const PULSE = .58
const START = -2.87
const SPAN = 2.6
const WINDOW = .144
const DIAL_ORIGIN = Vector2(330, 252)
const BASE = Rect2(26, 55, 608, 256)
const NONE = -9
const CARD_START = Vector2(150, 184)
const CARD_TRAVEL = 360.
const CARD_END = .89
const CARD_MIN = .27
const CARD_MAX = 2.3
const FILL_BAND = .117
const TURN_SECONDS = .14

var ui
var kind = 0
var count = 0
var seq = []
var completed = []
var order = []
var targets = []
var levels = []
var panel
var status
var confirm
var dial_hint
var time = 0.
var beat = 0.
var needle = .02
var waiting = -1
var selected = -1
var side = 0
var pointer = NONE
var cursor = Vector2.ZERO
var dragging = false
var ready_at = 0.
var alert_until = 0.
var alert_text = ""
var flash = -1
var started = 0.
var canceled = false
var impact = Vector2.ZERO
var demo_until = 0.
var hint_at = 0.
var keys = []
var swipe = 0.
var swipe_origin = 0.
var swipe_at = 0.
var scanned = false
var turns_at = []
var pipe_path = []
var extra


func setup(source, site: int, code: Array, emergency: bool, variant: int = -1):
	ui = source
	kind = variant if variant >= 0 and variant < HEADINGS.size() else posmod(site - 1, 6)
	seq = code.duplicate()
	count = seq.size()
	mouse_filter = MOUSE_FILTER_STOP
	panel = ui.style("0d192b", "39526f", 12)
	var hue = "ffae91" if emergency else "8ee8d4"
	ui.label(self, 26, 1, 154, 51, HEADINGS[kind], 21, hue)
	var tip = ui.label(self, 168, 1, 466, 51, TIPS[kind], 17, "d0dcef")
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ui.btn(self, 26, 332, 111, 50, "取消", _cancel)
	status = ui.label(self, 162, 323, 241 if kind in [DIAL, PATTERN] else 446, 32, "", 17)
	# Rotate matching terminals and vary the cue positions without using global RNG.
	var offset = 1 + posmod(site + seq[0], maxi(1, count - 1))
	for i in count:
		order.append((i + offset) % count)
		var band = (i + int(seq[i]) + site) % 3
		if i > 0 and absf(targets.back() - (.22 + .28 * band)) < .01:
			band = (band + 1) % 3
		targets.append(.22 + .28 * band)
		levels.append(.07 if band > 0 else .93)
	if kind == WIRE and count == 4 and offset == 2:
		order.reverse()
	if kind >= PAIRS:
		extra = preload("res://multiplayer/expedition/workshop.gd").new()
		extra.setup(self, site)
		extra.tick(self)
	elif kind == DIAL:
		dial_hint = ui.label(self, 151, 269, 358, 30, "", 17)
		dial_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		confirm = ui.btn(self, 417, 332, 217, 50, "校准", _calibrate, true, 21)
		confirm.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	elif kind == PATTERN:
		var pool = [0, 1, 2, 3]
		for i in count:
			order[i] = pool.pop_at(posmod(seq[i] + i + offset, pool.size()))
		keys = [ui.style("1c2d47", "435b79", 14), ui.style("14283a", "458f86", 14)]
		for col in COLORS:
			keys.append(ui.style(col, col.lightened(.53), 14))
		confirm = ui.btn(self, 433, 332, 201, 50, "再看一次", _preview)
		_preview()
	elif kind == CARD:
		keys = [
			ui.style("172c43", "405979", 16), ui.style("b4e7f5", "effdff", 10), ui.style("1d344c", "698da7", 10)
		]
	elif kind == COOLANT:
		keys = [ui.style("162b41", "45637e", 14), ui.style("1d3f50", "8ce9d6", 14)]
		for i in count:
			levels[i] = 0.
			targets[i] = .38 + .20 * roundi((targets[i] - .22) / .28)
	elif kind == PIPES:
		keys = [ui.style("192e46", "4c6684", 11), ui.style("163a43", "64afaf", 11)]
		# Some routes have a single straight segment, the rest are elbows.
		pipe_path = (
			[Vector2(224, 236), Vector2(330, 236), Vector2(330, 130)]
			if count == 3
			else [Vector2(277, 236), Vector2(277, 130), Vector2(383, 130), Vector2(383, 236)]
		)
		for i in count:
			turns_at.append(-1.)
			levels[i] = 1 if i == 0 and count == 3 else 1 + posmod(site + i + seq[i], 3)
	_update_display()


func update_code(code: Array):
	if code.size() >= seq.size():
		return
	# A repeated state packet does not acknowledge a pending step.
	if waiting >= 0:
		completed.append(waiting)
		flash = waiting
		started = time
	waiting = -1
	seq = code.duplicate()
	ready_at = time + .11
	if kind == PATTERN:
		hint_at = time + 2.2
	alert_until = 0.
	selected = -1
	pointer = NONE
	dragging = false
	_update_display()
	queue_redraw()


func _cancel():
	if canceled:
		return
	canceled = true
	ui.game.act("cancel")


func _process(dt):
	if not is_visible_in_tree() or canceled or seq.is_empty():
		return
	time += dt
	if waiting < 0 and time >= ready_at:
		if extra:
			extra.tick(self)
		beat += dt * .47
		needle = 1. - absf(fmod(beat, 2.) - 1.)
		if kind == CARD and scanned and ui.room.stage.player.pleasure.lock_left <= 0.:
			# One successful swipe starts the read. Advance only after the host
			# acknowledges the preceding block, even with a high-latency tunnel.
			_submit(count - seq.size())
		elif kind == COOLANT and selected >= 0:
			levels[selected] = minf(1., levels[selected] + dt * .50)
	_update_display()
	queue_redraw()


func _on_target():
	return not seq.is_empty() and absf(needle - targets[count - seq.size()]) <= WINDOW


func _preview():
	if canceled or waiting >= 0 or seq.is_empty():
		return
	demo_until = time + .15 + seq.size() * PULSE
	ready_at = demo_until
	hint_at = demo_until + 2.2
	alert_until = 0.
	_update_display()


func _cue():
	if not seq or waiting >= 0:
		return -1
	if time < demo_until:
		var elapsed = seq.size() * PULSE - (demo_until - time)
		if elapsed < 0. or fmod(elapsed, PULSE) > .48:
			return -1
		return order[clampi(count - seq.size() + floori(elapsed / PULSE), 0, count - 1)]
	if time >= hint_at:
		return order[count - seq.size()]
	return -1


func _update_display():
	var text = READY[kind]
	var tint = Color("bed0e9")
	if kind == DIAL:
		var lit = _on_target()
		dial_hint.text = "已对准" if lit else "观察指针"
		dial_hint.modulate = MINT if lit else Color("acbfdc")
		confirm.disabled = waiting >= 0
		if lit:
			text = "现在点校准"
			tint = MINT
	if selected >= 0 and kind == WIRE:
		text = "连接另一侧的相同图形"
	if selected >= 0 and kind == FILTER:
		text = "放入右侧回收口"
	if kind == CARD:
		if scanned:
			text = "恢复行动后继续验证" if ui.room.stage.player.pleasure.lock_left > 0. else OK_TEXT[kind]
		elif selected >= 0:
			if time - swipe_at > CARD_MAX:
				text = "松手重试，刷得稍快一点"
			elif swipe < CARD_END:
				text = "继续向右滑动"
			elif time - swipe_at < CARD_MIN:
				text = "请稍等一下再松手"
			else:
				text = "到达终点，松手读卡"
	if kind == COOLANT and selected >= 0:
		var diff = levels[selected] - targets[selected]
		if absf(diff) <= FILL_BAND:
			text = "现在松手"
			tint = MINT
		elif diff > FILL_BAND:
			text = "已超过刻度，松手重新加注"
			tint = PINK
		else:
			text = "继续按住，液面到达亮带后松手"
	if kind == PATTERN:
		confirm.disabled = waiting >= 0 or time < demo_until or not seq
		if time < demo_until:
			text = "记住亮灯的顺序"
			tint = GOLD
		elif time >= hint_at:
			text = "轻点亮起的图形"
	if waiting >= 0 or seq.is_empty():
		text = OK_TEXT[kind]
		tint = MINT
		if waiting >= 0 and time - started > .65:
			text = "等待房主确认…"
			tint = GOLD
	elif time < alert_until:
		text = alert_text
		tint = PINK
	elif flash >= 0 and time - started < .4 and selected < 0:
		text = OK_TEXT[kind]
		tint = MINT
	if status.text != text:
		status.text = text
		status.add_theme_color_override("font_color", tint)


func _ready_for_input():
	return not canceled and not seq.is_empty() and waiting < 0 and time >= ready_at


func _miss(text):
	alert_text = text
	alert_until = time + .65
	_update_display()
	queue_redraw()


func _submit(index):
	if not _ready_for_input() or index in completed:
		return
	if ui.room.stage.player.pleasure.lock_left > 0.:
		_miss("恢复行动后再试")
		return
	waiting = index
	flash = index
	started = time
	selected = -1
	_update_display()
	queue_redraw()
	ui.game.act("tap", seq[0])


func _calibrate():
	if not _ready_for_input():
		return
	if _on_target():
		_submit(count - seq.size())
	else:
		_miss("未对准，等下一次")


func _socket(i, s):
	var row = order[i] if s else i
	return Vector2(530 if s else 130, 183 + (row - (count - 1) * .5) * (59. if count == 4 else 76.))


func _jack(p):
	var s = int(p.x > 330)
	for i in count:
		if i in completed:
			continue
		var d = (p - _socket(i, s)).abs()
		if d.x <= 90 and d.y <= (29.5 if count == 4 else 37.):
			return i
	return -1


func _slider(i, value):
	return Vector2(330 + (i - (count - 1) * .5) * (141 if count == 4 else 174), 94 + 178. * value)


func _touch_lane(p):
	for i in count:
		if i not in completed and absf(p.x - _slider(i, 0).x) < 64:
			return i
	return -1


func _debris(i):
	var anchor = LEAVES4[i] if count == 4 else LEAVES[i]
	return anchor + Vector2(0, 2.5 * sin(time * 2.5 + i))


func _signal():
	var step = count - seq.size()
	var angle = beat * 1.68 + step * 2.04 + targets[step] * 2.
	return Vector2(330. + 202. * sin(angle), 183. + 67. * sin(angle * 1.66 + .5))


func _pad(i):
	return Vector2(126 + 136 * i, 209)


func _over_pad(p, i):
	return Rect2(_pad(i) - Vector2(62, 68), Vector2(124, 136)).has_point(p)


func _down(id, p):
	if pointer != NONE or not _ready_for_input() or not BASE.has_point(p):
		return
	if extra:
		extra.down(self, id, p)
		return
	if kind == DIAL:
		_calibrate()
		return
	alert_until = 0.
	if kind == CARD:
		if scanned:
			return
		if not Rect2(CARD_START - Vector2(96, 72), Vector2(192, 144)).has_point(p):
			_miss("按住左侧的通行卡开始")
			return
		selected = 0
		swipe_origin = p.x
		swipe_at = time
		pointer = id
		return
	if kind == COOLANT:
		for i in count:
			if i not in completed and absf(p.x - _slider(i, 0).x) < 66.:
				selected = i
				pointer = id
				return
		return
	if kind == PIPES:
		for i in count:
			if i in completed or time - turns_at[i] < TURN_SECONDS:
				continue
			if not Rect2(pipe_path[i] - Vector2(52, 52), Vector2(104, 104)).has_point(p):
				continue
			if levels[i] == 1 and ui.room.stage.player.pleasure.lock_left > 0.:
				_miss("恢复行动后再试")
				return
			turns_at[i] = time
			levels[i] -= 1
			if levels[i] == 0:
				_submit(i)
			return
		return
	if kind == SIGNAL:
		var pos = _signal()
		if p.distance_to(pos) <= 50.:
			impact = pos
			_submit(count - seq.size())
		else:
			_miss("点光圈里的闪电")
		return
	if kind == PATTERN:
		var next = order[count - seq.size()]
		if _over_pad(p, next):
			_submit(next)
		else:
			hint_at = time
			_miss("跟着亮灯继续，已点对的保留")
		return
	if kind == FILTER:
		if selected >= 0 and p.distance_to(BIN) < 82.:
			_submit(selected)
			return
		selected = -1
		for i in count:
			if i not in completed and p.distance_to(_debris(i)) <= 45.:
				selected = i
				break
		if selected < 0:
			return
	elif kind == WIRE:
		var idx = _jack(p)
		var s = int(p.x > 330)
		if idx < 0:
			selected = -1
			return
		if selected >= 0 and side != s:
			if idx == selected:
				_submit(idx)
			else:
				_miss("图形不匹配，请再试一次")
			return
		selected = idx
		side = s
	else:
		selected = _touch_lane(p)
		if selected < 0:
			return
		levels[selected] = clampf((p.y - 94) / 178., 0., 1.)
	pointer = id
	cursor = p
	dragging = false


func _move(id, p):
	if pointer != id or selected < 0:
		return
	if kind == WAVE:
		extra.tune(p)
	if kind == CARD:
		swipe = clampf((p.x - swipe_origin) / CARD_TRAVEL, 0., 1.)
	if kind == WIRE and p.distance_to(_socket(selected, side)) > 8.:
		dragging = true
	if kind == FILTER and p.distance_to(_debris(selected)) > 12.:
		dragging = true
	cursor = p
	if kind == FADER:
		levels[selected] = clampf((p.y - 94) / 178., 0., 1.)
	queue_redraw()


func _up(id, p):
	if pointer != id or selected < 0:
		return
	pointer = NONE
	if kind == WAVE:
		extra.tune(p)
		selected = -1
		return
	if kind == CARD:
		selected = -1
		swipe = 0.
		# Use the final position even if a slow device skipped intermediate drags.
		if p.x - swipe_origin < CARD_TRAVEL * CARD_END:
			_miss("读卡未完成，请拉到最右端")
		elif time - swipe_at < CARD_MIN:
			_miss("刷得太快，慢一点再试")
		elif time - swipe_at > CARD_MAX:
			_miss("刷得太慢，快一点再试")
		else:
			_submit(0)
			scanned = waiting >= 0 or not completed.is_empty()
			if scanned:
				swipe = 1.
		return
	if kind == COOLANT:
		var idx = selected
		selected = -1
		var diff = levels[idx] - targets[idx]
		if diff > FILL_BAND:
			levels[idx] = 0.
			_miss("已超过刻度，再试一次")
		elif diff < -FILL_BAND:
			_miss("还差一点，按住继续加注")
		else:
			levels[idx] = targets[idx]
			_submit(idx)
		return
	if kind == FILTER:
		if p.distance_to(BIN) <= 82.:
			_submit(selected)
		elif dragging:
			selected = -1
			_miss("拖进右侧圆形回收口")
		dragging = false
		return
	dragging = false
	if kind == WIRE:
		var idx = _jack(p)
		if side == int(p.x > 330):
			return
		if idx == selected:
			_submit(idx)
		else:
			_miss("接到对面相同的图形")
	elif kind == FADER:
		var idx = selected
		selected = -1
		levels[idx] = clampf((p.y - 94) / 178., 0., 1.)
		if absf(levels[idx] - targets[idx]) <= .125:
			levels[idx] = targets[idx]
			_submit(idx)
		else:
			_miss("向双箭头中间移动")


func _drop_pointer():
	if pointer == NONE:
		return
	if kind == CARD:
		swipe = 0.
	if kind == COOLANT and selected >= 0 and levels[selected] > targets[selected] + FILL_BAND:
		levels[selected] = 0.
	pointer = NONE
	selected = -1
	dragging = false


func _notification(what):
	if (
		what
		in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]
	):
		_drop_pointer()


func _gui_input(e):
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.canceled:
			if pointer == -1:
				_drop_pointer()
		elif e.pressed:
			_down(-1, e.position)
		else:
			_up(-1, e.position)
	elif e is InputEventMouseMotion:
		_move(-1, e.position)
	elif e is InputEventScreenTouch:
		if e.canceled:
			if e.index == pointer:
				_drop_pointer()
		elif e.pressed:
			_down(e.index, e.position)
		else:
			_up(e.index, e.position)
	elif e is InputEventScreenDrag:
		_move(e.index, e.position)
	else:
		return
	accept_event()


func _line(a, b, c, w = 2.):
	draw_line(a, b, c, w, true)


func _arc(p, r, c, w = 2., a = 0., b = TAU):
	draw_arc(p, r, a, b, 48, c, w, true)


func _dot(p, r, c):
	draw_circle(p, r, c, true, -1., true)


func _strip(a, b, c, w):
	_line(a, b, c, w)
	_dot(a, w * .5, c)
	_dot(b, w * .5, c)


func _tick(p, col):
	draw_polyline(PackedVector2Array([p + Vector2(-9, 0), p + Vector2(-3, 6), p + Vector2(10, -7)]), col, 3.4, true)


func _shape(p, idx, col):
	match idx:
		0:
			_arc(p, 8., col, 3.6)
		1:
			draw_polyline(
				PackedVector2Array(
					[p + Vector2(0, -10), p + Vector2(10, 8), p + Vector2(-10, 8), p + Vector2(0, -10)]
				),
				col,
				3.,
				true
			)
		2:
			_line(p - Vector2(10, 0), p + Vector2(10, 0), col, 4.)
			_line(p - Vector2(0, 10), p + Vector2(0, 10), col, 4.)
		3:
			draw_rect(Rect2(p - Vector2(8, 8), Vector2(16, 16)), col, false, 3., true)


func _spark(p, col):
	var k = (time - started) / .48
	if k < 0 or k > 1:
		return
	for i in 8:
		var v = Vector2.from_angle(i * PI * .25 + .16)
		_line(p + v * (17 + 16 * k), p + v * (31 + 7 * k), Color(col, 1. - k), 2.6)


func _draw():
	if not panel or seq.is_empty():
		return
	draw_style_box(panel, BASE)
	for x in [40, 620]:
		for y in [69, 297]:
			var p = Vector2(x, y)
			_dot(p, 4., Color("4c6382"))
			_line(p - Vector2(2, 1), p + Vector2(2, 1), INK, 1.6)
	var width = (217. if kind in [DIAL, PATTERN] else 463.) / count
	for i in count:
		var col = (
			MINT
			if i < count - seq.size()
			else (GOLD if i == count - seq.size() and waiting >= 0 else Color("364861"))
		)
		_strip(Vector2(166 + i * width, 369), Vector2(155 + (i + 1) * width, 369), col, 7.)
	match kind:
		WIRE:
			_draw_wires()
		DIAL:
			_draw_dial()
		FADER:
			_draw_faders()
		FILTER:
			_draw_filter()
		SIGNAL:
			_draw_signal()
		PATTERN:
			_draw_pattern()
		CARD:
			_draw_card()
		COOLANT:
			_draw_coolant()
		PIPES:
			_draw_pipes()
		PAIRS, WAVE, SORT:
			extra.draw(self)


func _cord(a, b, col, moving = false):
	var bend = Vector2((b.x - a.x) * .48, 22)
	var path = PackedVector2Array()
	for i in 31:
		path.append(a.bezier_interpolate(a + bend, b + Vector2(-bend.x, bend.y), b, i / 30.))
	draw_polyline(path, INK, 13., true)
	draw_polyline(path, col.darkened(.42), 8., true)
	draw_polyline(path, col, 5., true)
	if moving:
		var spark = a.bezier_interpolate(a + bend, b + Vector2(-bend.x, bend.y), b, fmod(time * .83, 1.))
		_dot(spark, 9., Color(col, .3))
		_dot(spark, 4., WHITE)


func _draw_wires():
	for i in count:
		var a = _socket(i, 0)
		var b = _socket(i, 1)
		var col = COLORS[i]
		for x in [70, 590]:
			var p = Vector2(x, b.y if x == 590 else a.y)
			var end = b if x == 590 else a
			_strip(p, end, Color("32455f"), 7.)
			_strip(p, end, Color(col, .64), 2.)
			_dot(p, 7., Color("283c58"))
			_dot(p, 4., col if i in completed or i == waiting else Color(col, .5))
		if i in completed or i == waiting:
			_cord(a, b, col, true)
	if selected >= 0 and dragging:
		var end = cursor.clamp(BASE.position + Vector2(9, 9), BASE.end - Vector2(9, 9))
		_cord(_socket(selected, side), end, COLORS[selected])
	for i in count:
		for s in 2:
			var p = _socket(i, s)
			var col = COLORS[i]
			var linked = i in completed or i == waiting
			if selected == i:
				_dot(p, 28. + sin(time * 7.) * 2., Color(col, .17))
				_arc(p, 26., col, 1.8)
			_dot(p, 24., INK)
			_dot(p, 20., col if not linked else col.darkened(.68))
			_arc(p, 21., col, 1.6)
			if linked:
				_tick(p, col)
			else:
				_shape(p, i, INK)
			if flash == i:
				_spark(p, col)
	if selected < 0 and waiting < 0 and completed.is_empty():
		var tint = Color("6989aa", .54 + .16 * sin(time * 3.))
		for offset in [-12., 0., 12.]:
			var p = Vector2(330 + offset + sin(time * 2.) * 4., 183)
			_line(p + Vector2(-5, -7), p + Vector2(2, 0), tint, 2.5)
			_line(p + Vector2(-5, 7), p + Vector2(2, 0), tint, 2.5)


func _draw_dial():
	var aim = targets[count - seq.size()]
	var light = _on_target()
	var face = DIAL_ORIGIN
	var col = MINT if light else (PINK if time < alert_until else GOLD)
	for s in [-1, 1]:
		var x = 330. + 247. * s
		for i in 10:
			var y = 243. - 13 * i
			var on = i < roundi(needle * 10.)
			_strip(Vector2(x - 12, y), Vector2(x + 12, y), col if on else Color("253a55"), 6.)
	_arc(face, 170, Color("1f344e"), 30., START, START + SPAN)
	_arc(face, 187, Color("45607c"), 1.4, START, START + SPAN)
	_arc(
		face,
		170,
		Color(MINT, .28 if not light else .54),
		29.,
		START + (aim - WINDOW) * SPAN,
		START + (aim + WINDOW) * SPAN
	)
	_arc(face, 184, MINT, 3.4, START + (aim - WINDOW) * SPAN, START + (aim + WINDOW) * SPAN)
	for i in 41:
		var direction = Vector2.from_angle(START + SPAN * (i / 40.))
		var major = i % 5 == 0
		var tick = MINT if absf(i / 40. - aim) <= WINDOW else Color("7896b9")
		_line(face + direction * (157 if major else 167), face + direction * 181., tick, 3. if major else 1.4)
	var center = Vector2.from_angle(START + SPAN * aim)
	var tangent = center.orthogonal()
	draw_colored_polygon(
		PackedVector2Array(
			[face + center * 152., face + center * 136. + tangent * 10., face + center * 136. - tangent * 10.]
		),
		MINT
	)
	var direction = Vector2.from_angle(START + SPAN * needle)
	var tip = face + direction * 178.
	_strip(face + Vector2(3, 6), tip + Vector2(3, 6), Color("040a1599"), 7.)
	_strip(face, tip, col, 4.)
	_dot(tip, 7., Color(col, .21))
	_dot(tip, 3., WHITE)
	_dot(face, 17., Color("30455f"))
	_arc(face, 16., col, 2.6)
	_dot(face, 7., col)
	if flash >= 0:
		_spark(face, col)


func _draw_faders():
	for i in count:
		var p = _slider(i, levels[i])
		var mark = _slider(i, targets[i])
		var linked = i in completed or i == waiting
		var col = COLORS[i]
		var lit = absf(p.y - mark.y) <= 22.25
		var x = p.x
		var upper = Vector2(x, 89)
		var lower = Vector2(x, 277)
		for j in 11:
			var y = 94 + 17.8 * j
			for s in [-1, 1]:
				_line(Vector2(x + 15 * s, y), Vector2(x + (31 if j % 5 == 0 else 23) * s, y), Color("355273"), 1.6)
		_strip(upper, lower, Color("344c67"), 16.)
		_strip(upper, lower, INK, 12.)
		_strip(p, lower, col.darkened(.28), 5.)
		draw_rect(Rect2(mark - Vector2(45, 22), Vector2(90, 44)), Color(col, .16 if not lit else .35))
		for s in [-1, 1]:
			_line(mark + Vector2(-45, 22 * s), mark + Vector2(45, 22 * s), col, 1.8)
			var arrow = mark + Vector2(50 * s, 0)
			var corner = arrow + Vector2((12. + sin(time * 4.) * 1.8) * s, 0)
			draw_colored_polygon(PackedVector2Array([arrow, corner + Vector2(0, 9), corner - Vector2(0, 9)]), col)
		_strip(p + Vector2(-23, 4), p + Vector2(23, 4), INK, 38.)
		_strip(p - Vector2(23, 0), p + Vector2(23, 0), col, 37.)
		if not lit:
			_strip(p - Vector2(23, 0), p + Vector2(23, 0), Color("213554"), 32.)
		for j in [-28, -22, 22, 28]:
			_line(p + Vector2(j, -6), p + Vector2(j, 6), Color(INK if lit else col, .52), 1.8)
		if linked:
			_tick(p, INK)
		else:
			_shape(p, i, INK if lit else col)
		if flash == i:
			_spark(p, col)


func _leaf(p, i):
	var color = [Color("ffce80"), Color("95e8b6"), Color("ff9b8e"), Color("c4b2ff")][i]
	var axis = Vector2.from_angle(-.67 + 1.39 * i + .08 * sin(time * 2. + i))
	var cross = axis.orthogonal()
	var a = p - axis * 26.
	var b = p + axis * 29.
	var edge = PackedVector2Array()
	for j in 13:
		edge.append(a.bezier_interpolate(a + cross * 20., p + cross * 27., b, j / 12.))
	for j in 13:
		edge.append(b.bezier_interpolate(p - cross * 26., a - cross * 16., a, j / 12.))
	_dot(p, 37., Color(color, .15 + .04 * sin(time * 3. + i)))
	_arc(p, 35., color if selected == i else Color(color, .46), 2.)
	draw_colored_polygon(edge, color)
	var dark = color.darkened(.5)
	_strip(a - axis * 7., b - axis * 6., dark, 2.6)
	for j in [-9., 2.]:
		var t = p + axis * j
		for sign_ in [-1, 1]:
			_line(t, t + axis * 9. + cross * sign_ * 9., dark, 2.)


func _draw_filter():
	# Perforated screen, intake vanes and a separate glowing drop target.
	draw_rect(Rect2(56, 82, 360, 202), Color("0a1422"))
	for i in 20:
		var x = 65. + i * 18.
		_line(Vector2(x, 83), Vector2(x, 283), Color("233952"), 2.)
	for i in 11:
		var y = 93. + i * 18.
		_line(Vector2(56, y), Vector2(416, y), Color("233952"), 2.)
	draw_rect(Rect2(56, 82, 360, 202), Color("435b79"), false, 3.)
	var lit = selected >= 0 and (not dragging or cursor.distance_to(BIN) <= 82.)
	var color = MINT if lit else Color("7cc8dc")
	for j in 3:
		var phase = fmod(time * 1.65 + j / 3., 1.)
		var tint = Color(color, sin(PI * phase))
		var tip = Vector2(426 + 43 * phase, 183)
		draw_polyline(PackedVector2Array([tip + Vector2(-7, -10), tip, tip + Vector2(-7, 10)]), tint, 3., true)
	_dot(BIN, 72., Color(color, .12 if not lit else .35))
	_arc(BIN, 66., color, 2.6)
	_dot(BIN, 59., INK)
	for j in 8:
		var angle = time * 1.7 + TAU * j / 8.
		var a = Vector2.from_angle(angle)
		var b = Vector2.from_angle(angle + .55)
		draw_colored_polygon(
			PackedVector2Array(
				[
					BIN + a * 18.,
					BIN + b * 54.,
					BIN + b * 54. + b.orthogonal() * 19.,
					BIN + a * 18. + a.orthogonal() * 6.
				]
			),
			Color(color, .44)
		)
	_dot(BIN, 27., Color("162e42"))
	_arc(BIN, 26., color, 2.)
	if flash >= 0 and time - started < .5:
		_tick(BIN, MINT)
		_spark(BIN, MINT)
	else:
		_line(BIN - Vector2(10, 0), BIN + Vector2(9, 0), color, 3.)
		for j in [-1, 1]:
			_line(BIN + Vector2(1, 9 * j), BIN + Vector2(10, 0), color, 3.)
	for i in count:
		if i in completed or i == waiting or (i == selected and dragging):
			continue
		_leaf(_debris(i), i)
	if selected >= 0 and dragging:
		_leaf(cursor.clamp(BASE.position + Vector2(36, 36), BASE.end - Vector2(36, 36)), selected)


func _draw_signal():
	var ink = Color("203c55")
	for i in 15:
		var x = 64. + 38 * i
		_line(Vector2(x, 84), Vector2(x, 282), ink, 1.2)
	for i in 7:
		var y = 84. + 33 * i
		_line(Vector2(64, y), Vector2(596, y), ink, 1.2)
	var sweep = 64. + 532. * fmod(.33 * time, 1.)
	_line(Vector2(sweep, 84), Vector2(sweep, 282), Color(MINT, .3), 2.)
	var wave = PackedVector2Array()
	for i in 134:
		var t = i * .22 - time * 4.
		wave.append(Vector2(64 + i * 4, 183 + sin(t) * 18. * sin(t * .33)))
	draw_polyline(wave, Color(MINT, .36), 2., true)
	if flash >= 0:
		_spark(impact, GOLD)
	if waiting >= 0:
		return
	var p = _signal()
	var col = GOLD if time >= alert_until else PINK
	var x = p.x
	var y = p.y
	_line(Vector2(64, y), Vector2(596, y), Color(col, .28), 1.5)
	_line(Vector2(x, 84), Vector2(x, 282), Color(col, .28), 1.5)
	_dot(p, 47. + 2.5 * sin(time * 5.), Color(col, .17))
	_dot(p, 35., Color("2c2532"))
	_arc(p, 34., col, 2.4)
	for j in 4:
		var angle = PI * .5 * j + time * .75
		_arc(p, 43., col, 3.4, angle, angle + .91)
	draw_colored_polygon(
		PackedVector2Array(
			[
				p + Vector2(5, -22),
				p + Vector2(-14, 3),
				p + Vector2(-3, 3),
				p + Vector2(-7, 22),
				p + Vector2(14, -4),
				p + Vector2(3, -4)
			]
		),
		col
	)


func _draw_pattern():
	var cue = _cue()
	for i in count:
		var p = Vector2(330 + (i - (count - 1) * .5) * 51, 101)
		var tile = order[i]
		if i < count - seq.size() or tile == waiting:
			_dot(p, 16., MINT)
			_tick(p, INK)
		elif cue == tile:
			_dot(p, 18., COLORS[tile])
			_shape(p, tile, INK)
		else:
			_dot(p, 16., Color("20344b"))
			_arc(p, 15., Color("45607c"), 1.7)
	for i in 4:
		var p = _pad(i)
		var color = COLORS[i]
		var lit = cue == i
		var done = i in completed or waiting == i
		var key = Rect2(p - Vector2(60, 65), Vector2(120, 130))
		if lit:
			draw_style_box(keys[i + 2], key.grow(3.))
		else:
			draw_style_box(keys[1 if done else 0], key)
		_strip(
			p + Vector2(-19, -48), p + Vector2(19, -48), INK if lit else (MINT if done else Color(color, .69)), 5.
		)
		_dot(p, 32., Color(INK, .12 if lit else .44))
		_arc(p, 32., INK if lit else Color(color, .55), 2.)
		draw_set_transform(p, 0., Vector2.ONE * 1.75)
		if done:
			_tick(Vector2.ZERO, MINT)
		else:
			_shape(Vector2.ZERO, i, INK if lit else color)
		draw_set_transform(Vector2.ZERO)
		if i == flash:
			_spark(p, MINT)


func _chevron(p, col):
	draw_polyline(PackedVector2Array([p + Vector2(-6, -9), p + Vector2(3, 0), p + Vector2(-6, 9)]), col, 3.4, true)


func _draw_card():
	var active = selected >= 0
	var shade = MINT if scanned else (PINK if time < alert_until else GOLD)
	# The scanner, slot and moving card are drawn separately so the beam
	# reads from edge to edge while the player drags.
	draw_style_box(keys[0], Rect2(56, 87, 548, 191))
	_strip(Vector2(85, 103), Vector2(575, 103), INK, 8.)
	for i in count:
		var bulb = Vector2(330. + (i - (count - 1) * .5) * 26., 103)
		var col = MINT if i in completed else (GOLD if i == waiting else Color("3c566e"))
		_dot(bulb, 8., INK)
		_dot(bulb, 4.6, col)
	_strip(Vector2(87, 184), Vector2(573, 184), Color("091727"), 48.)
	draw_style_box(keys[2], Rect2(430, 132, 160, 104))
	for i in 5:
		var p = Vector2(267. + 31. * i, 184)
		var glow = .52 + .48 * cos(time * 6. - i * .72)
		_chevron(p, Color(MINT, .31 + .69 * glow))
	for i in [1, 2, 3]:
		_arc(Vector2(500, 184), float(i * 7), Color("aed7ea"), 3., -.82, .82)
	_strip(Vector2(150, 259), Vector2(510, 259), Color("0d1c2b"), 9.)
	var progress = CARD_START + Vector2(CARD_TRAVEL * swipe, 75)
	_strip(Vector2(150, 259), progress, shade, 5.)
	_dot(progress, 7., shade)
	var card = CARD_START + Vector2(CARD_TRAVEL * swipe, -3. if active else 0.)
	var corner = card - Vector2(80, 52)
	draw_style_box(keys[1], Rect2(corner, Vector2(160, 104)))
	draw_rect(Rect2(corner + Vector2(0, 11), Vector2(160, 18)), Color("243955"))
	var portrait = corner + Vector2(32, 64)
	var blue = Color("387599")
	_dot(portrait, 22., Color("7bbbd7"))
	_dot(portrait - Vector2(0, 7), 8., blue)
	_strip(portrait + Vector2(-6, 9), portrait + Vector2(6, 9), blue, 13.)
	for j in 2:
		_strip(corner + Vector2(66, 46 + j * 11), corner + Vector2(144 - 22 * j, 46 + j * 11), blue, 4.)
	for j in 24:
		var stripe = corner + Vector2(65 + j * 3.5, 71)
		_line(stripe, stripe + Vector2(0, 16), INK, 2.4 if j % 3 == 0 else 1.2)
	if active or scanned:
		var pos = 330. if active else card.x + sin((time - started) * 9.) * 60.
		var a = Vector2(pos, 118)
		var b = Vector2(pos, 245)
		_strip(a, b, Color(MINT, .16), 21.)
		_strip(a, b, MINT, 3.)
		_strip(a, b, WHITE, 1.)
	if scanned:
		_dot(card, 25., Color("143444"))
		_arc(card, 24., MINT, 2.6)
		_tick(card, MINT)
		_spark(card, MINT)


func _draw_coolant():
	for i in count:
		var x = _slider(i, 0).x
		var full = i in completed or waiting == i
		var marker = 270. - 172. * targets[i]
		var top = 270. - 172. * levels[i]
		var aligned = absf(levels[i] - targets[i]) <= FILL_BAND
		var tint = MINT if aligned else (PINK if top < marker else GOLD)
		var active = selected == i
		draw_style_box(keys[int(active or full)], Rect2(x - 53, 79, 106, 208))
		_strip(Vector2(x - 19, 79), Vector2(x + 19, 79), Color("5f839f"), 12.)
		_strip(Vector2(x - 14, 79), Vector2(x + 14, 79), MINT if active or full else INK, 5.)
		draw_rect(Rect2(x - 39, 98, 78, 172), INK)
		if levels[i] > 0.:
			var fill = PackedVector2Array()
			for j in 21:
				var wave = sin(j * .53 + time * 4. + i) * minf((270. - top) * .5, 2.1)
				fill.append(Vector2(x - 39 + j * 3.9, top + wave))
			draw_polyline(fill, MINT if aligned else Color("93dfff"), 2.6, true)
			fill.append(Vector2(x + 39, 270))
			fill.append(Vector2(x - 39, 270))
			draw_colored_polygon(fill, Color("319884" if aligned else "337bad"))
			if top < 253.:
				for j in 6:
					var phase = fmod(time * .43 + j / 6., 1.)
					var bubble = Vector2(x + 23 * sin(j * 2. + time), lerpf(264., top + 6., phase))
					_arc(bubble, 2. + j % 3, Color(WHITE, .46 * sin(PI * phase)), 1.3)
		draw_rect(Rect2(x - 39, marker - FILL_BAND * 172., 78, 344. * FILL_BAND), Color(tint, .25))
		for s in [-1., 1.]:
			var y = marker + s * FILL_BAND * 172.
			_line(Vector2(x - 39, y), Vector2(x + 39, y), tint, 2.)
			var arrow = Vector2(x + 43 * s, marker)
			draw_colored_polygon(
				PackedVector2Array(
					[arrow - Vector2(9 * s, 0), arrow + Vector2(4 * s, -7), arrow + Vector2(4 * s, 7)]
				),
				tint
			)
		for j in 11:
			var y = 98. + 17.2 * j
			_line(Vector2(x - 39, y), Vector2(x - 39 + (11 if j % 5 == 0 else 6), y), Color(WHITE, .52), 1.6)
		if full:
			_dot(Vector2(x, marker), 16., INK)
			_tick(Vector2(x, marker), MINT)
			if i == flash:
				_spark(Vector2(x, marker), MINT)
		elif not active and levels[i] == 0.:
			var drop = Vector2(x, 236. + sin(time * 3. + i) * 3.)
			_dot(drop, 9., Color("85c7f5"))
			draw_colored_polygon(
				PackedVector2Array([drop + Vector2(-8, -4), drop + Vector2(0, -17), drop + Vector2(8, -4)]),
				Color("85c7f5")
			)


func _tube(a, b, col):
	_line(a, b, INK, 34.)
	_line(a, b, Color("526f87"), 28.)
	_line(a, b, Color("1a3449"), 20.)
	_line(a, b, col, 9.)


func _draw_pipes():
	var inlet = pipe_path.front()
	var outlet = pipe_path.back()
	var a = Vector2(93, inlet.y)
	var b = Vector2(567, outlet.y)
	_tube(a, inlet - Vector2(49, 0), MINT)
	_tube(outlet + Vector2(49, 0), b, Color("435872"))
	for end in [a, b]:
		var col = MINT if end == a else GOLD
		_dot(end, 33., Color(col, .12))
		_dot(end, 27., INK)
		_arc(end, 25., col, 3.)
		_chevron(end + Vector2(3, 0), col)
		var length = inlet.x - 105. - a.x if end == a else b.x - outlet.x - 105.
		var start_x = a.x + 41. if end == a else b.x - length - 41.
		for n in 3:
			var phase = fmod(time * .9 + n / 3., 1.)
			_dot(Vector2(start_x + length * phase, end.y), 3.4, Color(WHITE, .85 * sin(PI * phase)))
	for i in count:
		var p = pipe_path[i]
		var u = (pipe_path[i - 1] - p).normalized() if i > 0 else Vector2.LEFT
		var v = (pipe_path[i + 1] - p).normalized() if i < count - 1 else Vector2.RIGHT
		var full = levels[i] == 0
		var col = MINT if full else Color("97b8da")
		var f = clampf((time - turns_at[i]) / TURN_SECONDS, 0., 1.)
		var angle = -(levels[i] + (1. - f) * (1. - f)) * PI * .5
		draw_style_box(keys[int(full)], Rect2(p - Vector2(49, 49), Vector2(98, 98)))
		_dot(p, 43., Color("102438"))
		_arc(p, 43., Color("345773"), 2.)
		# Fixed brass collars mark the two required outlets as the rotor turns.
		for dir in [u, v]:
			var hub = p + dir * 48.
			var cross_ = dir.orthogonal() * 18.
			_line(hub - cross_, hub + cross_, MINT if full else GOLD, 7.)
			_line(hub - cross_ * .62, hub + cross_ * .62, INK, 7.)
		for dir in [u, v]:
			_tube(p, p + dir.rotated(angle) * 44., col)
		_dot(p, 19., INK)
		_arc(p, 17., col, 2.)
		if full:
			_tick(p, MINT)
			if i == flash:
				_spark(p, MINT)
		else:
			var theta = angle + .13 * sin(time * 3.)
			_arc(p, 9., GOLD, 2.4, theta, theta + PI * 1.6)
			var head = Vector2.from_angle(theta) * 9.
			draw_colored_polygon(
				PackedVector2Array(
					[p + head.orthogonal() * .28, p + head * 1.46, p + head + head.orthogonal() * .7]
				),
				GOLD
			)
