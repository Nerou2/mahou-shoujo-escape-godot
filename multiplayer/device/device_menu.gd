extends CanvasLayer
# Lives with the autoload, independent of title, lobby and match scene lifetimes.
const Net = preload("res://multiplayer/device/device_link.gd")
const Code = preload("res://multiplayer/third_party/qr/device_qr.gd")
const Chat = preload("res://multiplayer/room/room_input.gd")
const W = 688
const H = 548
const TEXT = "edf3ff"
const MUTED = "b4c6e1"
const MINT = "85e8d2"
const GOLD = "f7d598"
const RED = "ffaca3"
const SAFETY = [
	[
		"先确认是否适合使用",
		"电刺激可能导致疼痛、皮肤刺激或灼伤。装有心脏起搏器等植入式电子设备时，请勿使用。",
		"只限成年人本人自愿操作。请先阅读设备说明书，如有健康疑问，请先咨询医生。",
		"我已成年，已阅读说明并了解使用风险"
	],
	[
		"始终能自行停止",
		"不要在头部、颈部、胸部或受损皮肤上使用。请保持双手可自由操作，随时可以关停设备。",
		"感到不适立即在实体设备上停止使用，必要时就医。退出游戏、断网或取消配对都不能代替停机。",
		"我能随时自行关停设备，了解紧急停止方法"
	],
	[
		"确认配对范围",
		"连接后，本机会访问郊狼官方服务，读取 App 上报的状态。请只用自己的 App 扫码，勿直播或分享二维码。",
		"联机遥控和临时升档只改变游戏数值。游戏不发送强度或波形，实体输出由你本人在 App 中决定。",
		"我已读完并同意本次连接及只读配对"
	]
]
var net = Net.new()
var play = preload("res://multiplayer/device/device_play.gd").new()
var room
var opened = false
var trigger
var shade
var panel
var page
var buttons = {}
var labels = {}
var code
var checked = false
var reading = false
var version = 4
var held_scene
var suspended = false
var paused_here = false
var use_scene
var player
var stale_phase = -1
var next_ui = 0
var last_size = Vector2.ZERO
var status_text = ""
var status_until = 0
var mobile = false
var compact_header = false
var header_pending = false
var paint_state = -1


func setup(r):
	room = r
	name = "DeviceMenu"
	layer = 216
	process_mode = Node.PROCESS_MODE_ALWAYS
	mobile = room.touch_ui
	# Kept below modal overlays in the room, within the native side panel header.
	var dock = CanvasLayer.new()
	dock.layer = 113
	add_child(dock)
	trigger = room.button(dock, 0, 0, 144, 42, "郊狼", open_view)
	trigger.name = "DeviceStatus"
	trigger.tooltip_text = "本机设备与游戏档位" if mobile else "本机设备与游戏档位  ·  F10"
	_paint(trigger, "normal")
	trigger.hide()
	shade = ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("030916c7")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.hide()
	panel = Panel.new()
	shade.add_child(panel)
	panel.size = Vector2(W, H)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _style("111c30", "657fa4", 14))
	_position()
	get_tree().scene_changed.connect(_scene_changed)


func _scene_changed():
	if opened:
		close_view()
	play.clear()
	use_scene = get_tree().current_scene
	header_pending = true
	compact_header = false
	last_size = Vector2.ZERO
	player = null
	trigger.hide()
	next_ui = 0


func _live_player():
	if room.loading:
		return null
	var sc = get_tree().current_scene
	if not is_instance_valid(sc):
		return null
	if sc != use_scene or not is_instance_valid(player):
		use_scene = sc
		if not ("player" in sc):
			return null
		var p = sc.player
		if not is_instance_valid(p) or not ("pleasure" in p) or not ("body" in p):
			return null
		if not is_instance_valid(p.body) or not is_instance_valid(p.pleasure):
			return null
		player = p
	return player


func _style(fill, edge, radius = 8):
	var s = StyleBoxFlat.new()
	s.bg_color = Color(fill)
	s.border_color = Color(edge)
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	return s


func _paint(b, tone):
	var fill = {"normal": "22314b", "gold": "f5d295", "mint": "1c464b", "danger": "4a2938"}[tone]
	var edge = {"normal": "526b90", "gold": "ffe6b5", "mint": "478a88", "danger": "a55966"}[tone]
	var ink = {"normal": TEXT, "gold": "192337", "mint": MINT, "danger": RED}[tone]
	for state in ["normal", "pressed", "hover", "disabled"]:
		var sty = _style(fill, edge)
		if state == "hover":
			sty.bg_color = sty.bg_color.lightened(.09)
		if state == "pressed":
			sty.bg_color = sty.bg_color.darkened(.15)
		if state == "disabled":
			sty.bg_color = Color("1d283c")
			sty.border_color = Color("364860")
		b.add_theme_stylebox_override(state, sty)
		b.add_theme_color_override(
			"font_color" if state == "normal" else "font_" + state + "_color",
			Color("7688a7" if state == "disabled" else ink)
		)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _btn(key, x, y, w, h, text, cb, tone = "normal", sz = 19):
	var b = room.button(page, x, y, w, h, text, cb)
	b.name = key
	b.add_theme_font_size_override("font_size", sz)
	_paint(b, tone)
	buttons[key] = b
	return b


func _text(key, x, y, w, h, text, sz = 19, color = TEXT):
	var label = room.widget(page, Label.new(), x, y, w, h, text, sz, color)
	label.add_theme_constant_override("outline_size", 0)
	label.clip_text = true
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", 4)
	labels[key] = label
	return label


func _rule(y):
	var b = ColorRect.new()
	page.add_child(b)
	b.color = Color("314360")
	b.size = Vector2(W - 60, 1)
	b.position = Vector2(30, y)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _fit_header(p):
	if not header_pending or not is_instance_valid(p):
		return
	var cmd = use_scene.get_node_or_null("Overlay/Location/CommandPanel")
	if not is_instance_valid(cmd) or not is_instance_valid(cmd.side):
		return
	var r = cmd.side.get_global_rect()
	if r.size.x < 100.:
		return
	header_pending = false
	compact_header = not room.me or room.dungeon
	if compact_header:
		# The top-right native Control draws alert, patrol and search progress
		# within this margin. Reserve a fourth cell without covering its counters.
		for host in cmd.find_children("*", "MarginContainer", true, false):
			var box = host.get_global_rect()
			if (
				absf(box.position.x - r.position.x) < 3.
				and absf(box.size.x - r.size.x) < 4.
				and box.position.y < 6.
				and box.size.y <= 85.
			):
				host.add_theme_constant_override("margin_right", 112)
				break
	trigger.text = ""
	trigger.add_theme_font_size_override("font_size", 17 if compact_header else 19)
	trigger.size = Vector2(96 if compact_header else 144, 42)
	last_size = Vector2.ZERO


func _position():
	var screen = get_viewport().get_visible_rect().size
	if screen == last_size:
		return
	last_size = screen
	var k = minf(1.0 if not mobile else 1.28, minf((screen.x - 28) / W, (screen.y - 30) / H))
	panel.scale = Vector2.ONE * k
	panel.position = ((screen - panel.size * k) * .5).round()
	trigger.position = Vector2(screen.x - trigger.size.x - (8 if compact_header else 13), 8)


func open_view():
	if opened or room.loading or room.typing:
		return
	var scene = get_tree().current_scene
	if not is_instance_valid(scene):
		return
	if room.me:
		if not is_instance_valid(room.stage) or get_tree().paused or room.leaving.visible:
			return
		if not room.dungeon:
			if room.cards_open() or room.editing_name():
				return
			if is_instance_valid(room.quick_menu) and room.quick_menu.opened:
				room.quick_menu.close_view()
		Chat.pause_chat(room, self)
		suspended = true
	elif scene.name != "TitleScreen":
		if get_tree().paused:
			return
		get_tree().paused = true
		paused_here = true
	held_scene = scene
	opened = true
	checked = false
	reading = false
	shade.show()
	trigger.hide()
	_position()
	_rebuild()


func close_view():
	if not opened:
		return
	if net.phase != Net.PAIRED:
		net.reset()
	reading = false
	checked = false
	opened = false
	_clear_page()
	shade.hide()
	if paused_here:
		get_tree().paused = false
	if suspended and is_instance_valid(held_scene) and held_scene == room.stage:
		Chat.resume_chat(room)
	held_scene = null
	suspended = false
	paused_here = false
	next_ui = 0


func _exit_tree():
	net.reset()
	play.clear()


func _clear_page():
	if is_instance_valid(code):
		code.texture = null
	code = null
	if is_instance_valid(page):
		panel.remove_child(page)
		page.queue_free()
	page = null
	buttons.clear()
	labels.clear()


func _rebuild():
	if not opened:
		return
	_clear_page()
	page = Control.new()
	panel.add_child(page)
	page.size = panel.size
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text("title", 30, 12, 182, 54, "郊狼", 30, GOLD)
	_text("hint", 116, 17, 390, 48, "本机配对   /   只读", 18, MUTED)
	_btn("close", W - 126, 16, 96, 44, "关闭", close_view)
	_rule(75)
	stale_phase = net.phase
	if reading:
		_safety()
	elif net.phase == Net.CONNECTING or net.phase == Net.SCAN:
		_scanning()
	else:
		_dashboard()
	_refresh(Time.get_ticks_msec())


func _dashboard():
	if net.phase == Net.PAIRED:
		_text("bound", 30, 88, 600, 44, "已配对  ·  DG-LAB App %d.0" % version, 24, MINT)
		_text("reported", 30, 136, 622, 46, "", 19)
		_text("danger", 30, 181, 625, 53, "实体输出请在 App 内操作。断开配对前，请先在设备上停止输出。", 18, RED)
		_btn("again", 30, 246, 302, 50, "重新绑定", _again)
		_btn("disconnect", 348, 246, 310, 50, "断开配对", _disconnect, "danger")
	else:
		_text("choose", 30, 85, 628, 47, "选择手机上的 DG-LAB App 版本", 21)
		for ver in [4, 3]:
			_btn(
				"v" + str(ver),
				30 if ver == 4 else 348,
				141,
				302 if ver == 4 else 310,
				52,
				("已选    " if ver == version else "") + "App %d.0" % ver,
				_pick.bind(ver),
				"mint" if ver == version else "normal"
			)
		_text(
			"notice",
			30,
			201,
			628,
			38,
			net.notice if net.notice else "未连接。阅读并同意全部说明后，才会访问官方服务。",
			17,
			RED if net.notice else MUTED
		)
		_btn("read", 30, 246, 628, 50, "阅读安全说明并配对", _read, "gold")
	_rule(319)
	_text("game", 30, 330, 628, 40, "游戏内玩具", 21, GOLD)
	_text("level", 30, 370, 628, 36, "", 18)
	_text("explain", 30, 409, 628, 43, "只对已开启的游戏玩具临时升至高档，动画结束后恢复。", 17, MUTED)
	_btn("boost", 30, 468, 302, 52, "", _toggle_boost)
	_btn("stop", 348, 468, 310, 52, "", _stop, "normal" if play.remote_blocked else "danger")


func _read():
	if net.phase != Net.IDLE:
		return
	net.reset()
	reading = true
	checked = false
	_rebuild()


func _pick(ver):
	version = ver
	net.notice = ""
	_rebuild()


func _safety():
	var index = net.acknowledged
	var parts = SAFETY[index]
	_text("count", 30, 88, 628, 40, "安全说明   %d / 3       ·       App %d.0" % [index + 1, version], 18, MINT)
	_text("topic", 30, 133, 625, 46, parts[0], 25)
	_text("first", 30, 190, 625, 80, parts[1], 20)
	_text("second", 30, 274, 625, 80, parts[2], 20)
	_btn("confirm", 30, 368, 628, 56, "", _check, "normal", 18)
	_btn("cancel", 30, 468, 144, 52, "取消", _disconnect)
	_btn("continue", 190, 468, 468, 52, "同意并连接官方服务" if index == 2 else "下一页", _advance, "gold")
	_sync_check()


func _sync_check():
	buttons.confirm.text = ("已确认    " if checked else "未确认    ") + SAFETY[net.acknowledged][3]
	_paint(buttons.confirm, "mint" if checked else "normal")
	buttons["continue"].disabled = not checked


func _check():
	checked = not checked
	_sync_check()


func _advance():
	if not reading or not checked or not net.accept_page(net.acknowledged):
		return
	checked = false
	if net.acknowledged == Net.SAFETY_PAGES:
		reading = false
		net.start(version)
	_rebuild()


func _scanning():
	_text("scan", 30, 87, 628, 53, "使用 DG-LAB App %d.0 扫码" % version, 23)
	if net.phase == Net.SCAN:
		var tex = Code.new().get_texture(net.qr_value())
		code = TextureRect.new()
		page.add_child(code)
		code.texture = tex
		code.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		code.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var pixels = tex.get_width() * maxi(1, floori(286. / tex.get_width()))
		code.size = Vector2(pixels, pixels)
		code.position = Vector2(30 + (286 - pixels) * .5, 149 + (286 - pixels) * .5).round()
		_text("timer", 338, 151, 319, 53, "", 23, GOLD)
		_text("details", 338, 208, 310, 119, "请用本人的 App 扫描左侧二维码。手机运行游戏时，请用另一台设备扫码。", 19)
		_text("privacy", 338, 339, 315, 88, "本次配对专用。\n请勿转发或直播。", 18, MUTED)
	else:
		_text("wait", 30, 201, 628, 96, "正在连接郊狼官方服务…", 22, MINT)
	_btn("cancel", 30, 468, 628, 52, "取消连接", _disconnect)


func _again():
	net.reset("请选择 App 版本并重新阅读安全说明。")
	_rebuild()


func _disconnect():
	reading = false
	checked = false
	net.reset()
	_rebuild()


func _toggle_boost():
	play.enabled = not play.enabled
	if not play.enabled:
		play.clear()
	_refresh(Time.get_ticks_msec())


func _stop():
	if play.remote_blocked:
		play.remote_blocked = false
	else:
		play.stop(_live_player())
		if room.me and not room.dungeon and is_instance_valid(room.comforts):
			var c = room.comforts
			if c.token and c.wearer == room.me:
				c._end()
	_rebuild()


func _refresh(now):
	if not opened:
		return
	if labels.has("timer"):
		labels.timer.text = "还剩 %d 秒" % maxi(0, ceili((net.deadline - now) / 1000.))
	if labels.has("reported"):
		labels.reported.text = net.summary()
	if labels.has("level"):
		var owner = ""
		if room.me and not room.dungeon and is_instance_valid(room.comforts):
			var c = room.comforts
			if c.paired and c.wearer == room.me:
				owner = "    ·    " + room.nickname(c.controller).left(12) + " 正在遥控"
		labels.game.text = "游戏内玩具" + owner
		labels.level.text = play.line(_live_player())
		buttons.stop.text = "恢复游戏遥控" if play.remote_blocked else "暂停游戏遥控"
		buttons.boost.text = "动画升档    " + ("已开" if play.enabled else "已关")
		buttons.boost.disabled = play.remote_blocked
		labels.explain.text = (
			"已关闭游戏玩具。恢复遥控后也不会自动开机。"
			if play.remote_blocked
			else ("动画升档中，结束后自动恢复。手动关闭优先。" if play.in_animation else "只对已开启的游戏玩具临时升至高档，动画结束后恢复。")
		)


func _process(_dt):
	var now = Time.get_ticks_msec()
	var old = net.phase
	net.poll(now)
	if old == Net.PAIRED and net.phase == Net.IDLE:
		status_until = now + 6500
		status_text = "郊狼已断开"
	if opened and stale_phase != net.phase:
		_rebuild()
	if opened and suspended and is_instance_valid(held_scene):
		Chat.clear_movement(room)
	var p = _live_player()
	var was_boosting = play.in_animation
	if is_instance_valid(p):
		if p.pleasure.lock_left > 0. or play.in_animation:
			play.refresh(p, p.pleasure.lock_left > 0.)
	elif play.in_animation:
		play.clear()
	if was_boosting != play.in_animation and room.me and not room.dungeon and is_instance_valid(room.comforts):
		var c = room.comforts
		if c.paired and c.wearer == room.me:
			c.next_report = now + 300
	if now < next_ui:
		return
	next_ui = now + 150
	_fit_header(p)
	_position()
	var paired = net.phase == Net.PAIRED
	var show_dock = (
		is_instance_valid(p) and not opened and not get_tree().paused and not room.loading and not room.typing
	)
	if room.me and show_dock:
		if not is_instance_valid(room.leaving) or room.leaving.visible or room.cards_open() or room.editing_name():
			show_dock = false
		if (
			room.dungeon
			and (not is_instance_valid(room.expedition) or room.expedition.settled or room.expedition.returning)
		):
			show_dock = false
		if (
			not room.dungeon
			and (room.extension_open() or room.orig.trying or room.panel.visible or room.wheel.visible)
		):
			show_dock = false
	trigger.visible = show_dock
	var colour = 1 if paired else (2 if now < status_until or play.remote_blocked else 0)
	if colour != paint_state:
		_paint(trigger, ["normal", "mint", "danger"][colour])
		paint_state = colour
	if compact_header:
		trigger.text = "郊狼 已连" if paired else ("郊狼 断开" if now < status_until else "郊狼")
	else:
		trigger.text = (
			"郊狼 · 已配对"
			if paired
			else (status_text if now < status_until else ("郊狼 · 暂停" if play.remote_blocked else "郊狼"))
		)
	if is_instance_valid(room.device_entry):
		room.device_entry.text = "郊狼 ✓" if paired else "郊狼"
	if opened:
		_refresh(now)


func _input(e):
	if not e is InputEventKey:
		return
	var hit = e.pressed and not e.echo
	if opened:
		if hit and e.keycode in [KEY_ESCAPE, KEY_F10]:
			close_view()
		get_viewport().set_input_as_handled()
	elif hit and e.keycode == KEY_F10 and trigger.is_visible_in_tree():
		open_view()
		get_viewport().set_input_as_handled()
