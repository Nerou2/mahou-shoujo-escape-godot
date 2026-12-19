extends Node
const Field = preload("res://factory/playfield.gd")
const Council = preload("res://multiplayer/deception/council.gd")
const Repair = preload("res://multiplayer/deception/repair.gd")
const GOLD = "f4d299"
const MINT = "8ee8d4"
const ROSE = "ff96a2"
const PALE = "c1cfe6"
var game
var meeting
var room
var bar
var menu_layer
var shade
var card
var clock_label
var live
var start
var status
var actions = []
var role
var nav
var job
var strike
var power_btn
var meeting_map_btn
var guest_button
var next_camera
var home_camera
var camera_status
var ally_btn
var report
var fault
var timer
var guide
var meter
var nav_due = 0
var asking = false
var preview = false
var modal_key = ""
var repairs
var mobile = false
var camera_bias = Vector2.ZERO
var sight_backup = []
var sight_limits
var sight_offset
var sight_drag
var sight_rim
var saved_log_inset = 0
var field_radius = 96.
var shield
var last_size = Vector2.ZERO
var last_nav = -2
var vote_rows = []
var action_mode = ""
var judge_target = 0
var abort_btn
var log_label
var time_rows = []
var count_row = []
var variants = []
var job_page = false
var role_choices = {}
var variant_hint
var variant_state = -1
var role_skill
var power_glow
var vent
var vent_site = -1
var mask_menu = false
var face_buttons = {}
var vent_buttons = {}


# A local outline behind the player. It uses only room geometry, so a hidden
# actor never changes the line. Its width stays constant as the camera zooms.
class SightRim:
	extends Node2D
	const HALF = PI * .5
	const STEPS = 48
	var last_origin = Vector2.ZERO
	var last_forward = Vector2.ZERO
	var last_reach = -1.
	var last_zoom = 1.
	var outline = PackedVector2Array()

	func trace(origin: Vector2, forward: Vector2, reach: float, zoom: float, floor_map):
		if (
			visible
			and last_forward.is_equal_approx(forward)
			and last_reach == reach
			and last_zoom == zoom
			and origin.distance_squared_to(last_origin) < .04
		):
			return
		last_origin = origin
		last_forward = forward
		last_reach = reach
		last_zoom = maxf(.1, zoom)
		var angles = PackedFloat32Array()
		for i in STEPS + 1:
			angles.append(-HALF + PI * i / STEPS)
		var walls = []
		for wall in floor_map.nearby_sight_walls(origin, reach):
			var lo = Vector2(wall.position.x, wall.position.z) - origin
			var hi = Vector2(wall.end.x, wall.end.z) - origin
			if lo.x > reach or hi.x < -reach or lo.y > reach or hi.y < -reach:
				continue
			walls.append(wall)
			# Sample both sides of corners to follow narrow doors and wall shadows.
			for corner in [lo, Vector2(lo.x, hi.y), hi, Vector2(hi.x, lo.y)]:
				if corner.length_squared() > reach * reach:
					continue
				var angle = forward.angle_to(corner)
				if absf(angle) < HALF:
					angles.append(maxf(-HALF, angle - .0004))
					angles.append(minf(HALF, angle + .0004))
		if not walls.is_empty():
			angles.sort()
		var start = Vector3(origin.x, 0., origin.y)
		outline.clear()
		for angle in angles:
			var ray = forward.rotated(angle) * reach
			var tip = start + Vector3(ray.x, 0., ray.y)
			for wall in walls:
				var hit = wall.intersects_segment(start, tip)
				if hit != null:
					tip = hit
			var point = Vector2(tip.x, tip.z) - origin
			if outline.is_empty():
				outline.append(point.limit_length(11.))
			if outline[outline.size() - 1].distance_squared_to(point) > .0001:
				outline.append(point)
		var tail = outline[outline.size() - 1]
		if tail.length_squared() > 121.:
			outline.append(tail.limit_length(11.))
		show()
		queue_redraw()

	func _draw():
		if outline.size() < 2:
			return
		draw_polyline(outline, Color("10273582"), 3.0 / last_zoom, true)
		draw_polyline(outline, Color("9af2dfd9"), 1.55 / last_zoom, true)


# Transparent centre, no texture or gameplay traffic. Draw the rim only
# when the viewport changes; the slow pulse just modulates this one layer.
class PowerGlow:
	extends Control

	func _draw():
		var edge = Color("ff4842")
		var clear = Color(edge, 0.)
		var inset = minf(32., minf(size.x, size.y) * .034)
		var p = [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
		var q = [
			Vector2(inset, inset),
			Vector2(size.x - inset, inset),
			size - Vector2(inset, inset),
			Vector2(inset, size.y - inset)
		]
		var tones = PackedColorArray([edge, edge, clear, clear])
		for i in 4:
			var j = (i + 1) % 4
			draw_polygon(PackedVector2Array([p[i], p[j], q[j], q[i]]), tones)


class Pointer:
	extends Control
	var delta = Vector2.ZERO
	var color = Color("8ee8d4")

	func _draw():
		if delta.is_zero_approx():
			return
		var forward = delta.normalized()
		var side = Vector2(-forward.y, forward.x)
		var mid = size * .5
		draw_line(mid - forward * 9., mid + forward * 8., color, 3., true)
		draw_polyline(PackedVector2Array([mid + side * 7., mid + forward * 9., mid - side * 7.]), color, 3., true)


func setup(source):
	game = source
	room = source.room
	mobile = OS.has_feature("mobile") or room.get("mobile") != null
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 125
	add_child(menu_layer)
	shade = ColorRect.new()
	menu_layer.add_child(shade)
	shade.color = Color("070b17b9")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.hide()
	power_glow = PowerGlow.new()
	power_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer.add_child(power_glow)
	power_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	power_glow.modulate.a = .1
	power_glow.hide()
	meeting = preload("res://multiplayer/deception/meeting.gd").new()
	add_child(meeting)
	meeting.setup(self)


func style(bg, edge, r = 10):
	var s = StyleBoxFlat.new()
	s.bg_color = Color(bg)
	s.border_color = Color(edge)
	s.set_border_width_all(1)
	s.set_corner_radius_all(r)
	return s


func label(parent, x, y, w, h, text, sz = 18, col = PALE):
	var l = room.widget(parent, Label.new(), x, y, w, h, text, sz, col)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_constant_override("outline_size", 0)
	return l


func btn(parent, x, y, w, h, text, call, gold = false, sz = 18):
	var b = room.button(parent, x, y, w, h, text, call)
	room.paint_button(b, gold)
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_stylebox_override("disabled", style("222e43", "34445b", 6))
	b.add_theme_color_override("font_disabled_color", Color("96a8c1"))
	b.clip_text = true
	return b


func fit():
	var screen = get_viewport().get_visible_rect().size
	if is_instance_valid(card):
		var s = minf(1.22, minf((screen.x - 36.) / card.size.x, (screen.y - 36.) / card.size.y))
		card.scale = Vector2.ONE * s
		card.position = ((screen - card.size * s) * .5).round()
	if is_instance_valid(bar):
		var field = Field.rect(screen)
		bar.scale = Vector2.ONE * minf(1.24, (field.size.x - 20.) / 902.)
		shield.position = Vector2(field.end.x, 0.)
		shield.size = Vector2(maxf(0., screen.x - field.end.x), screen.y)
		if sight_backup:
			_fit_sight()
	last_size = screen


func close_modal():
	face_buttons.clear()
	role_choices.clear()
	job_page = false
	repairs = null
	shade.hide()
	if is_instance_valid(card):
		card.hide()
		card.queue_free()
	card = null
	preview = false
	clock_label = null
	live = null
	start = null
	status = null
	log_label = null
	vote_rows.clear()
	time_rows.clear()
	count_row.clear()
	vent_buttons.clear()
	variants.clear()
	variant_state = -1
	variant_hint = null
	modal_key = ""


func panel(w, h, title):
	close_modal()
	card = Panel.new()
	shade.add_child(card)
	card.size = Vector2(w, h)
	card.add_theme_stylebox_override("panel", style("141d30", "bc9e75", 14))
	label(card, 26, 13, w - 175, 48, title, 26, GOLD)
	clock_label = label(card, w - 150, 15, 122, 43, "", 21, MINT)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var line = ColorRect.new()
	line.color = Color("40516a")
	card.add_child(line)
	line.position = Vector2(26, 69)
	line.size = Vector2(w - 52, 1)
	shade.show()
	fit()


func rules():
	var amount = game.data.get("task_count", Council.TASKS) if game.active else Council.TASKS
	for i in 3:
		var row = [
			["队员", "每人 %d 项任务。全队做完，或投出所有绑匪即可获胜。" % amount, MINT],
			["绑匪", "红名是同伴。用「捆绑」绑队员，「绑队友」绑同伴。", ROSE],
			["出局后", "只能爬行和呜声交流。审判后，剩余任务随机转交幸存队员。" if game.council_rules36() else "只能爬行和呜声交流。可做任务或破坏，不能抢修电力。", GOLD]
		][i]
		label(card, 27, 86 + i * 53, 90, 44, row[0], 19, row[2])
		label(card, 115, 86 + i * 53, 529, 46, row[1], 17, "e2ebfc").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var after = (
		game.data.get("post_enabled", false) if game.active else (not room.host or game.post.supported(room))
	)
	var info = "胜方未被捆的玩家每人加 1 分。赛后可离开互动，在线胜方全同意后返回。" if after else "有玩家使用旧版，本局结算后自动返回。"
	label(card, 27, 249, 618, 40, info, 16, GOLD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func menu():
	var extra = 124 if room.host else 0
	panel(672, 423 + extra, "狼人杀")
	preview = true
	rules()
	if room.host:
		variants.append(btn(card, 26, 302, 128, 45, "经典模式", _choose_mode.bind(false)))
		variants.append(btn(card, 164, 302, 128, 45, "职业模式", _choose_mode.bind(true)))
		variant_hint = label(card, 139, 15, 382, 45, "", 17, PALE)
		label(card, 349, 302, 94, 45, "绑匪人数", 18)
		count_row.append(btn(card, 447, 302, 48, 45, "−", _adjust_count.bind(-1), false, 24))
		var count_label = label(card, 495, 302, 102, 45, "", 19, MINT)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count_row.append(count_label)
		count_row.append(btn(card, 597, 302, 48, 45, "+", _adjust_count.bind(1), false, 24))
		for i in 2:
			var x = 26 + i * 323
			label(card, x, 364, 94, 45, "讨论时间" if i == 0 else "投票时间", 18)
			var less = btn(card, x + 98, 364, 48, 45, "−", _adjust.bind(i, -1), false, 24)
			var value = label(card, x + 146, 364, 102, 45, "", 20, MINT)
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var more = btn(card, x + 248, 364, 48, 45, "+", _adjust.bind(i, 1), false, 24)
			time_rows.append([less, value, more])
		_show_times()
	status = label(card, 27, 296 + extra, 620, 37, "", 18, GOLD)
	btn(card, 26, 351 + extra, 116, 48, "返回", game.close_view)
	btn(card, 154, 351 + extra, 144, 48, "职业一览", _catalog)
	start = btn(card, 310, 351 + extra, 336, 48, "邀请全房玩家", game.invite, true, 19)
	preview_tick()


func _catalog():
	panel(706, 602, "职业一览")
	job_page = true
	preview = true
	label(card, 26, 76, 640, 37, "点击职业切换是否加入抽取。每种职业最多一人。" if room.host else "由房主选择本局可以抽到的职业。每种职业最多一人。", 17)
	var rows = [
		[Council.KNOT, "靠近保护一人 15 秒，能挡一次捆绑。"],
		[Council.SLEUTH, "每次会议可查一人，得知上次捆绑时他在哪。"],
		[Council.ENGINEER, "可通过管道快速移动，冷却 30 秒。"],
		[Council.KEEPER, "表决后，仅你能看到被投出者的阵营与职业。"],
		[Council.JUDGE, "完成两项任务后可裁决一次，判错自己出局。"],
		[Council.DETECTIVE, "每局一次，查两格内一人本轮是否捆过人。"],
		[Council.SHERIFF, "每局一次，制裁绑匪只捆对方，误判则双方被捆。"],
		[Council.BELL, "被捆后动手者自动报告，隐身时延至显形。"],
		[Council.MASK, "任选一名未出局队员模仿 15 秒。冷却 40 秒。"],
		[Council.COVER, "被动 · 捆绑成功后目标隐身 20 秒，冷却 35 秒。"]
	]
	for i in rows.size():
		var name_ = rows[i][0]
		var y = 116 + i * 40
		var color = MINT if name_ in Council.CREW_JOBS else ROSE
		if room.host:
			var b = btn(card, 26, y, 143, 39, "", _toggle_role.bind(name_), false, 17)
			role_choices[name_] = b
			_role_style(name_)
		else:
			label(card, 26, y, 142, 42, name_, 19, color)
		label(card, 182, y, 475, 42, rows[i][1], 17, color)
	btn(card, 26, 534, 154, 46, "返回", menu)
	label(card, 197, 535, 488, 45, "青色为队员，粉色为绑匪。人数和绑匪越多，职业名额越多。", 16)


func _toggle_role(name_):
	if not room.host or not job_page:
		return
	if name_ in game.enabled_jobs:
		game.enabled_jobs.erase(name_)
	else:
		game.enabled_jobs.append(name_)
	_role_style(name_)


func _role_style(name_):
	var b = role_choices[name_]
	var enabled = name_ in game.enabled_jobs
	room.paint_button(b, enabled)
	b.text = ("已选  " if enabled else "关闭  ") + name_


func _choose_mode(enabled):
	if not room.host or not preview or (enabled and not game.roles_available()):
		return
	game.want_roles = enabled
	_show_mode()


func _show_mode():
	var available = game.roles_available()
	var current = int(game.want_roles) if available else 2
	if current == variant_state:
		return
	variant_state = current
	room.paint_button(variants[0], current != 1)
	room.paint_button(variants[1], current == 1)
	variants[1].disabled = not available
	variant_hint.text = ["仅队员和绑匪，无职业技能", "随机抽取职业 · 已启用 %d 种" % game.enabled_jobs.size(), "有队友版本较旧，自动使用经典模式"][current]


func _show_times():
	var server = game.server
	for i in 2:
		var seconds = server.discussion_seconds if i == 0 else server.voting_seconds
		var row = time_rows[i]
		row[0].disabled = seconds <= (0 if i == 0 else 15)
		row[1].text = "%d 秒" % seconds if seconds else "跳过"
		row[2].disabled = seconds >= (120 if i == 0 else 300)


func _adjust(i, step):
	if not room.host or not preview:
		return
	game.server.adjust_timer(i == 0, step)
	_show_times()


func _adjust_count(step):
	if not room.host or not preview:
		return
	game.server.adjust_count(step)
	preview_tick()


func preview_tick():
	if not preview:
		return
	if get_viewport().get_visible_rect().size != last_size:
		fit()
	if job_page:
		return
	if room.host:
		_show_mode()
	var n = room.net.profiles.size()
	clock_label.text = "%d / 16 人" % n
	var why = game.unavailable()
	var level = room.LEVELS[room.net.rules[3]]
	if room.host:
		var count = game.server.count_for(n)
		var auto = game.server.preferred_count == 0
		var limit = Council.max_impostors(n)
		count_row[0].disabled = auto
		count_row[1].text = ("自动 %d" if auto else "%d 人") % count
		count_row[2].disabled = not auto and count >= limit
		var hint = "人数减少，本局已按人数下调" if game.server.preferred_count > limit else "全员确认后随机分配身份"
		status.text = why if why else "%s   ·   %d 名绑匪   ·   %s" % [level, count, hint]
	else:
		status.text = why if why else "%s   ·   默认 %d 名绑匪，实际人数以邀请为准" % [level, 2 if n >= 7 else 1]
	start.disabled = not room.host or why != ""
	if not room.host:
		start.text = "等待房主邀请"


func _fit_sight():
	# Keep the player inside the field, including the edges hidden behind the
	# portrait panel. The native scene recalculates its camera on resize.
	var camera = room.stage.camera
	var area = game.map.layout.art_bounds.grow(540.)
	camera.limit_left = floori(area.position.x)
	camera.limit_top = floori(area.position.y)
	camera.limit_right = ceili(area.end.x)
	camera.limit_bottom = ceili(area.end.y)
	var screen = get_viewport().get_visible_rect().size
	var field = Field.rect(screen)
	var top = bar.position.y + bar.scale.y * 95.
	var hud = room.stage.get_node("Overlay/Location")
	hud.event_log.play_inset = ceili(top - hud.console.map_header.get_global_rect().end.y)
	var bottom = field.end.y
	var console = room.stage.get_node_or_null("Overlay/Location/CommandPanel")
	if is_instance_valid(console) and console.dock.is_visible_in_tree():
		var y = console.dock.get_global_rect().position.y
		if y > top:
			bottom = minf(bottom, y)
	var center = Vector2(field.get_center().x, (top + bottom) * .5)
	var normal = field.size.y / Field.ROOM_VIEW_HEIGHT
	var fit_zoom = minf(field.size.x, bottom - top) / (2. * game.SIGHT_NORMAL)
	# The play area excludes the portrait. Match its width in screen pixels
	# without enlarging the sprites or changing the blackout radius.
	camera.zoom = Vector2.ONE * clampf(fit_zoom, normal * .79, normal)
	field_radius = game.SIGHT_NORMAL
	camera_bias = (screen * .5 - center) / camera.zoom
	camera.position = camera_bias
	camera.offset = Vector2.ZERO
	camera.drag_horizontal_enabled = false
	camera.drag_vertical_enabled = false
	camera.force_update_scroll()


func start_sight():
	if sight_backup:
		return
	if not game.data.has("arena"):
		sight_rim = SightRim.new()
		sight_rim.show_behind_parent = true
		sight_rim.hide()
		room.stage.player.add_child(sight_rim)
	saved_log_inset = room.stage.get_node("Overlay/Location").event_log.play_inset
	for name_ in ["RoomSight", "Sight"]:
		var layer = room.stage.get_node(name_)
		sight_backup.append([layer, layer.visible, layer.is_processing()])
		layer.set_process(false)
		layer.hide()
	var camera = room.stage.camera
	sight_limits = Vector4i(camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom)
	sight_offset = camera.offset
	sight_drag = [camera.drag_horizontal_enabled, camera.drag_vertical_enabled]
	_fit_sight()


func update_sight_rim(at: Vector2, forward: Vector2, reach: float):
	if not is_instance_valid(sight_rim):
		return
	if game.data.phase != "play" or game.global_view() or room.atlas.opened:
		sight_rim.hide()
		return
	sight_rim.trace(at, forward, reach, room.stage.camera.zoom.x, game.map)


func _restore_sight():
	if is_instance_valid(sight_rim):
		sight_rim.hide()
		sight_rim.queue_free()
		sight_rim = null
	if sight_backup.is_empty():
		return
	room.stage.get_node("Overlay/Location").event_log.play_inset = saved_log_inset
	for saved in sight_backup:
		saved[0].visible = saved[1]
		saved[0].set_process(saved[2])
	sight_backup.clear()
	var camera = room.stage.camera
	camera.drag_horizontal_enabled = sight_drag[0]
	camera.drag_vertical_enabled = sight_drag[1]
	room.stage._fit_camera()
	camera.limit_left = sight_limits.x
	camera.limit_top = sight_limits.y
	camera.limit_right = sight_limits.z
	camera.limit_bottom = sight_limits.w
	if not room.stage._camera_follow_started:
		camera.offset = sight_offset


func enter():
	if is_instance_valid(bar):
		return
	shield = Control.new()
	room.layer.add_child(shield)
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	bar = Control.new()
	bar.position = Vector2(10, 67)
	bar.size = Vector2(902, 138)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.layer.add_child(bar)
	var strip = Panel.new()
	bar.add_child(strip)
	strip.size = Vector2(902, 95)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_stylebox_override("panel", style("101b30ef", "445975", 9))
	role = label(bar, 6, 4, 144, 39, "", 17, MINT)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	job = btn(bar, 154, 6, 169, 43, "操作", game.operate, true)
	strike = btn(bar, 331, 6, 144, 43, "捆绑", game.strike)
	power_btn = btn(bar, 8, 101, 169, 43, hot("X", "切断电力"), game.cut_power, false, 18)
	power_btn.hide()
	power_btn.tooltip_text = "从任意位置切断电力。主控仍需靠近操作。"
	ally_btn = btn(bar, 8, 101, 189, 43, hot("G", "绑队友"), game.bind_ally, false, 18)
	ally_btn.hide()
	ally_btn.tooltip_text = "直接捆住最近的红名队友，与普通捆绑共用冷却"
	ally_btn.add_theme_color_override("font_color", game.ALLY_RED)
	ally_btn.add_theme_color_override("font_hover_color", Color("ff9393"))
	report = btn(bar, 483, 6, 107, 43, "报告", game.report)
	# Spectators have no strike or report action, so reuse those two spaces.
	next_camera = btn(bar, 331, 6, 144, 43, hot("C", "切换视角"), game.next_view, true, 17)
	home_camera = btn(bar, 483, 6, 107, 43, hot("R", "回自己"), game.home_view, false, 16)
	camera_status = label(bar, 154, 6, 169, 43, "全局视野", 17, GOLD)
	camera_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guest_button = btn(bar, 384, 101, 178, 43, "互动", game.interact_guest, true, 17)
	for control in [guest_button, next_camera, home_camera, camera_status]:
		control.hide()
	btn(bar, 598, 6, 91, 43, hot("M", "地图"), room.atlas.toggle)
	btn(bar, 697, 6, 99, 43, hot("T", "聊天"), room.open_chat)
	abort_btn = btn(bar, 804, 6, 90, 43, "结束" if room.host else "退出", game.back)
	timer = label(bar, 14, 51, 133, 34, "", 17, "e1edff")
	nav = btn(bar, 154, 54, 321, 34, "", game.cycle, false, 16)
	nav.tooltip_text = "切换导航目标"
	guide = Pointer.new()
	bar.add_child(guide)
	guide.position = Vector2(159, 54)
	guide.size = Vector2(35, 34)
	guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fault = label(bar, 490, 52, 401, 36, "", 16, GOLD)
	role_skill = btn(bar, 742, 51, 152, 39, "职业", game.skill, false, 17)
	role_skill.hide()
	vent = btn(bar, 742, 101, 152, 43, hot("C", "钻管道"), game.open_vent, true, 18)
	vent.hide()
	meter = ColorRect.new()
	bar.add_child(meter)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.color = Color(MINT)
	meter.position = Vector2(14, 86)
	meter.size = Vector2(0, 3)
	live = null
	bar.hide()
	fit()


func hot(key, s):
	return s if mobile else key + " " + s


func exit():
	mask_menu = false
	_restore_sight()
	meeting.close()
	vent_site = -1
	power_glow.hide()
	close_modal()
	asking = false
	for n in [bar, shield]:
		if is_instance_valid(n):
			n.hide()
			n.queue_free()
	bar = null
	last_nav = -2
	nav_due = 0


func _choose_action(which):
	action_mode = "" if action_mode == which else which
	judge_target = 0
	refresh()


func _confirm_target(id):
	judge_target = id
	refresh()


func _commit_judge():
	if action_mode == "judge" and judge_target in game.data.eligible:
		game.act("judge", judge_target)


func _vote():
	var d = game.data
	var running = d.phase == "vote"
	var can_act = running and d.voted < 0 and not d.out
	var judge = can_act and d.get("job_name", "") == Council.JUDGE and not d.get("judge_spent", false)
	var sleuth = d.get("case_id", 0) > 0 and d.get("clue", "").is_empty() and not d.out
	var inspecting = sleuth and (not running or action_mode == "inspect")
	var judging = judge and action_mode == "judge"
	panel(736, 526, "投票" if running else "会议讨论")
	label(card, 28, 78, 681, 40, d.brief, 19, "f8e3bc")
	var j = 0
	var roster = room.net.profiles.keys().filter(func(id): return not game.spectator(id))
	roster.sort()
	for id in roster:
		var name_ = room.nickname(id)
		if name_ != "P%d" % id:
			name_ = "P%d  " % id + name_
		if id == room.me:
			name_ += "  · 我"
		if id not in d.eligible:
			name_ += "  · " + (game.reason(id) if game.reason(id) else "爬行")
		var special = inspecting or judging
		var available = id in d.eligible and (not special or id != room.me)
		var prefix = ("调查  " if inspecting else "裁决  ") if special and available else ""
		var action = _confirm_target.bind(id) if judging else game.act.bind("inspect" if inspecting else "vote", id)
		var cols = 4 if roster.size() > 8 else 2
		var stride = 694. / cols
		var pick = btn(
			card,
			28 + (j % cols) * stride,
			128 + floori(j / float(cols)) * 53,
			stride - 12,
			45,
			prefix + name_,
			action,
			judge_target == id if judging else d.voted == id,
			15 if cols == 4 else 18
		)
		if game.red_name(id):
			for state in [
				"font_color",
				"font_hover_color",
				"font_focus_color",
				"font_pressed_color",
				"font_hover_pressed_color",
				"font_disabled_color"
			]:
				pick.add_theme_color_override(state, game.ALLY_RED)
		pick.tooltip_text = prefix + name_
		pick.disabled = not available or (not special and not can_act)
		vote_rows.append(pick)
		j += 1
	var message_w = 684
	if judge:
		var left = d.get("judge_left", 2)
		var key = btn(
			card,
			566,
			359,
			142,
			44,
			"取消裁决" if judging else ("还需 %d 项" % left if left else "裁决"),
			_choose_action.bind("judge")
		)
		key.disabled = left > 0
		message_w = 522
		if judging and judge_target:
			btn(card, 410, 359, 145, 44, "确认裁决", _commit_judge, true)
			message_w = 370
	elif sleuth and can_act:
		btn(card, 566, 359, 142, 44, "取消调查" if inspecting else "调查", _choose_action.bind("inspect"))
		message_w = 522
	log_label = label(card, 28, 344, message_w, 64, "", 16, "b6e1ff")
	log_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	log_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	live = label(card, 28, 411, 682, 37, "", 17, MINT)
	btn(card, 28, 458, 168, 45, "发送呜声" if d.out else hot("T", "会议聊天"), meeting.focus_chat, true)
	meeting_map_btn = btn(card, 206, 458, 135, 45, hot("M", "地图"), game.meeting_map)
	var skip = btn(card, 351, 458, 157, 45, "已弃票" if d.voted == 0 else "弃票", game.act.bind("vote", 0), d.voted == 0)
	skip.disabled = not can_act or judging or inspecting
	btn(card, 518, 458, 190, 45, "结束对局" if room.host else "退出房间", game.back)


# Aggregate counts only. The host never transmits the list of voters.
func _tally():
	var d = game.data
	var seats = d.seats
	var cols = 4 if seats.size() > 8 else 2
	var rows = ceili(seats.size() / float(cols))
	var w = 898 if cols == 4 else 736
	var stride = (w - 44.) / cols
	var base = 109 + rows * 86
	panel(w, base + 78, "本轮票数")
	label(
		card, 27, 72, w - 54, 33, ("调查结果  ·  " + d.clue) if d.get("clue", "") else "匿名投票  ·  稍后公布结果", 17, "b6e1ff"
	)
	for j in seats.size():
		var id = seats[j]
		var n = d.vote_counts.get(id, 0)
		var tile = Panel.new()
		tile.name = "Seat%d" % id
		card.add_child(tile)
		tile.position = Vector2(26 + (j % cols) * stride, 109 + floori(j / float(cols)) * 86)
		tile.size = Vector2(stride - 8, 78)
		tile.add_theme_stylebox_override(
			"panel", style("26364c" if id == room.me else "1c293e", "b69a66" if id == room.me else "384960", 9)
		)
		var tag = "P%d" % id
		var nick = room.nickname(id)
		var caption = tag + ("  " + nick if tag != nick else "") + ("  · 我" if id == room.me else "")
		var title = label(
			tile, 9, 5, tile.size.x - 18, 31, caption, 17, game.ALLY_RED if game.red_name(id) else PALE
		)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.tooltip_text = caption
		var count = label(
			tile,
			9,
			34,
			tile.size.x - 18,
			37,
			"%d 票" % n if id in d.eligible else (game.reason(id) if game.reason(id) else "已出局"),
			22 if id in d.eligible else 16,
			GOLD if n else "899db8"
		)
		count.name = "Count"
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if game.remaining("left") > 3:
			count.modulate.a = 0.
			var fade = count.create_tween()
			fade.tween_interval(.075 * floori(j / float(cols)))
			fade.tween_property(count, "modulate:a", 1., .22)
	var summary = "弃票  %d 人       ·       未投票  %d 人" % [d.vote_counts[0], d.vote_counts[-1]]
	var totals = label(card, 25, base + 7, w - 50, 44, summary, 19, MINT)
	totals.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	totals.name = "Totals"


func _mask_panel():
	var ids = game.data.get("faces", [])
	var cols = 3 if ids.size() > 8 else 2
	var rows = ceili(float(ids.size()) / cols)
	var size_ = 636. if cols == 3 else 568.
	panel(size_, 192 + rows * 61, "选择伪装目标")
	label(card, 26, 73, size_ - 52, 38, "点击名字立即模仿 15 秒，不限距离。", 17, MINT)
	var stride = (size_ - 40) / cols
	for i in ids.size():
		var id = ids[i]
		var name_ = room.nickname(id)
		if name_ != "P%d" % id:
			name_ = "P%d   " % id + name_
		var choice = btn(
			card,
			26 + (i % cols) * stride,
			119 + floori(float(i) / cols) * 61,
			stride - 12,
			51,
			name_,
			game.choose_face.bind(id),
			false,
			17
		)
		choice.tooltip_text = name_
		face_buttons[id] = choice
	btn(card, (size_ - 190) * .5, 128 + rows * 61, 190, 45, "取消", game.choose_face)


func _vent_panel():
	var exits = game.map.vent_exits(vent_site)
	var h = 177 + 58 * exits.size()
	panel(484, h, "管道出口")
	label(card, 26, 75, 432, 43, "入口  ·  " + game.map.vent_name(vent_site), 18, MINT)
	for i in exits.size():
		var to = exits[i]
		vent_buttons[to] = btn(
			card, 26, 119 + i * 58, 432, 49, "前往　" + game.map.vent_name(to), game.use_vent.bind(to), true, 19
		)
	btn(card, 26, h - 55, 124, 39, "返回", game.close_vent)
	label(card, 164, h - 55, 295, 39, "到达出口后冷却 15 秒", 16)


func vent_transition():
	var cover = ColorRect.new()
	cover.color = Color("0e1e32bf")
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade = cover.create_tween()
	fade.tween_property(cover, "modulate:a", 0., .24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_callback(cover.queue_free)


func _kind(site):
	var d = game.data
	if site == d.fault:
		return site - 1
	return d.get("bonus", {}).get(site, site - 1)


func _calibrate():
	var p = game.data.puzzle
	panel(660, 480, game.map.labels[p[0]])
	repairs = Repair.new()
	card.add_child(repairs)
	repairs.position = Vector2(0, 74)
	repairs.size = Vector2(660, 406)
	repairs.setup(self, p[0], p[1], game.data.fault == p[0], _kind(p[0]))


func refresh():
	var d = game.data
	if not game.active:
		return
	if d.get("after", false):
		power_glow.hide()
		close_modal()
		return
	power_glow.visible = d.phase == "play" and d.fault == 1
	if d.phase != "vote" or d.voted >= 0 or d.out or d.get("clue", "") != "":
		action_mode = ""
		judge_target = 0
	if judge_target and judge_target not in d.eligible:
		judge_target = 0
	if (
		mask_menu
		and (d.phase != "play" or d.out or d.puzzle or game.remaining("skill_left") or not d.get("faces", []))
	):
		mask_menu = false
	var key = str(
		[
			mask_menu,
			d.get("faces", []) if mask_menu else [],
			d.phase,
			d.puzzle,
			d.voted,
			d.confirmed,
			d.eligible,
			asking,
			vent_site,
			d.get("clue", ""),
			action_mode,
			judge_target
		]
	)
	if key == modal_key:
		return
	if (
		is_instance_valid(repairs)
		and d.phase == "play"
		and d.puzzle
		and not asking
		and vent_site < 0
		and d.puzzle[1].size() < repairs.seq.size()
	):
		repairs.update_code(d.puzzle[1])
		modal_key = key
		return
	if asking:
		panel(491, 214, "结束本局？")
		label(card, 27, 84, 446, 46, "全员返回原房间，恢复开局前的装备。", 18)
		btn(card, 26, 145, 207, 45, "继续游戏", game.back)
		btn(card, 249, 145, 216, 45, "结束对局", game.act.bind("abort"), true)
	elif d.has("arena"):
		game.arena.modal()
	elif d.phase == "ready":
		var mode_title = "职业模式" if d.get("roles_enabled", false) else "经典模式"
		if d.has("impostor_count"):
			mode_title += " · %d 名绑匪" % d.impostor_count
		panel(672, 405, "狼人杀邀请 · " + mode_title)
		rules()
		btn(card, 27, 330, 178, 48, "取消邀请" if room.host else "不参加", game.act.bind("decline"))
		start = btn(card, 218, 330, 427, 48, "已准备，等待队友" if d.confirmed else "准备好了", game.act.bind("ready"), true)
		start.disabled = d.confirmed
		live = label(card, 28, 288, 611, 34, "", 18, MINT)
	elif d.phase == "brief" and game.spectator(room.me):
		panel(614, 240, "中途加入 · 观战")
		label(card, 28, 82, 555, 46, "你可以爬行查看全场，或切换到其他玩家视角。", 19, MINT)
		label(card, 28, 139, 555, 48, "本局不分配身份和任务，不参与投票和计分。", 18)
	elif d.phase == "brief":
		var job_name = d.get("job_name", "")
		var extra = 46 if job_name else 0
		panel(623, 268 + extra, "你的秘密身份")
		var faction = "绑匪" if d.enemy else "队员"
		label(
			card, 26, 84, 569, 60, faction + (" · " + job_name if job_name else ""), 35, ROSE if d.enemy else MINT
		)
		var note = "个人路线共 %d 项，完成一项后导航会指向下一间房。" % d.get("tasks_left", d.jobs.size())
		if d.enemy:
			note = "靠近目标进行捆绑，或前往设施搞破坏。"
			var allies = PackedStringArray()
			for id in d.friends:
				if id == room.me:
					continue
				var nickname = room.nickname(id)
				allies.append(nickname if nickname == "P%d" % id else "P%d %s" % [id, nickname])
			if not allies.is_empty():
				note = "同伴　" + "、".join(allies)
		label(card, 26, 148, 568, 50, note, 18, "ff5050" if d.enemy and d.friends.size() > 1 else "e3eeff").autowrap_mode = (
			TextServer.AUTOWRAP_WORD_SMART
		)
		if job_name:
			var tip = ""
			match job_name:
				Council.ENGINEER:
					tip = hot("C", "钻管道") + "  进入管道，选择相邻出口。冷却 30 秒。"
				Council.KEEPER:
					tip = "每次投票结束，你可以单独查看被投出者的阵营和职业。"
				Council.JUDGE:
					tip = "完成两项任务后，可在投票时裁决一人。判错自己出局，每局一次。"
				Council.COVER:
					tip = "被动 · 捆绑成功后目标隐身 20 秒，冷却 35 秒，可重复。"
				Council.MASK:
					tip = hot("E", "伪装") + "  从名单选一人模仿 15 秒，无距离限制，冷却 40 秒。"
				Council.SLEUTH:
					tip = "讨论时点选一人，查他在最近一次捆绑发生时的位置。每场会议一次。"
				Council.DETECTIVE:
					tip = hot("Q", "查验") + "  查两格内一人本轮是否捆过人。每局一次，仅你可见。"
				Council.SHERIFF:
					tip = hot("Q", "制裁") + "  近身捆住绑匪，误判队员则双方被捆。每局一次。"
				Council.BELL:
					tip = "被动 · 被捆 1 秒后动手者自动报告。被掩盖时，显形后再报告。"
				Council.KNOT:
					tip = hot("Q", "护结") + "  靠近一人，15 秒内替对方挡一次捆绑。每局一次。"
			label(card, 26, 198, 569, 45, tip, 17, GOLD)
		var tip_line = "个人任务可连续做，全队进度在审判后公布。"
		if d.enemy:
			tip_line = "任务仅减职业冷却 5 秒，不增加队员进度。" if d.jobs else "靠近队员捆绑，或前往设施搞破坏。"
		label(card, 26, 200 + extra, 568, 42, tip_line, 17)
	elif d.phase in ["talk", "vote"]:
		_vote()
	elif d.phase == "tally":
		_tally()
	elif d.phase in ["verdict", "end"]:
		panel(615, 245, "表决结果" if d.phase == "verdict" else "本局结算")
		label(card, 26, 87, 565, 59, d.brief if d.phase == "verdict" else d.result, 24, GOLD)
		var names = PackedStringArray()
		for id in d.friends:
			names.append(room.nickname(id))
		var note = game.post.winner_names(game) if d.phase == "end" else "出局后仍能爬行，继续为自己的阵营行动。"
		if d.phase == "verdict" and game.council_rules36():
			note = "审判结束后，已出局队员的剩余任务将随机转交。"
		if d.get("clue", ""):
			note = "调查结果  ·  " + d.clue
		if d.get("grave", ""):
			note = "仅守墓人可见    " + d.grave
		label(card, 26, 145, 565, 43, note, 19, MINT)
		if d.phase == "verdict":
			label(card, 26, 190, 565, 39, "本次审判 · 全队任务 %d / %d" % [d.done, d.total], 18, GOLD)
	elif mask_menu:
		_mask_panel()
	elif vent_site >= 0:
		_vent_panel()
	elif d.puzzle:
		_calibrate()
	else:
		close_modal()
	modal_key = key
	nav_due = 0


func draw_hud(now):
	if last_size != get_viewport().get_visible_rect().size:
		fit()
	if power_glow.visible:
		power_glow.modulate.a = .125 + .065 * sin(now * TAU / 2600.)
	var d = game.data
	if d.get("after", false):
		game.post.hud(game, now)
		return
	var field = d.phase == "play"
	var playing = (
		field
		and not mask_menu
		and not room.typing
		and not asking
		and not d.puzzle
		and not room.leaving.visible
		and vent_site < 0
	)
	if room.in_live_room() and (room.panel.visible or room.progress.visible):
		playing = false
	room.chatkey.hide()
	room.notice.visible = playing and not room.atlas.opened and now < room.until
	var has_allies = playing and not d.has("arena") and d.enemy and not d.out and d.friends.size() > 1
	ally_btn.visible = has_allies
	if has_allies:
		var ally = game.focus(false, true)
		var wait_ally = game.remaining("strike")
		ally_btn.disabled = not ally or wait_ally > 0 or not d.get("ally_key", false)
		ally_btn.text = hot("G", "绑队友") + (" %ds" % wait_ally if wait_ally else (" P%d" % ally if ally else ""))
		if not d.get("ally_key", false):
			ally_btn.text = "需房主更新版本"
	power_btn.visible = playing and game.remote_power()
	if power_btn.visible:
		power_btn.position.x = 205. if has_allies else 8.
		var delay = game.remaining("sab")
		power_btn.disabled = delay > 0 or d.fault > 0 or room.atlas.opened
		power_btn.text = (
			("电力已断" if d.fault == 1 else "已有故障")
			if d.fault > 0
			else ("断电 %d 秒" % delay if delay else hot("X", "切断电力"))
		)
	var guest = game.nearby_guest() if playing and room.in_live_room() else 0
	guest_button.visible = guest != 0 and game.nearby_site() >= 0
	if guest_button.visible:
		guest_button.text = hot("H", "互动 P%d" % guest)
	room.notice.position.y = (
		bar.position.y + bar.scale.y * (150. if has_allies or power_btn.visible or guest_button.visible else 96.)
	)
	room.notice.text = room.info
	room.chatlog.visible = field and (room.typing or (playing and now < room.chat_until))
	bar.visible = playing
	if is_instance_valid(card):
		shade.visible = (not room.typing or d.phase in ["talk", "vote"]) and not room.leaving.visible
	if clock_label:
		if is_instance_valid(repairs) and d.has("repair_left"):
			clock_label.text = "%d 秒" % game.remaining("repair_left")
		else:
			clock_label.text = ("%d 秒" % game.remaining("left")) if not asking and d.phase != "play" else ""
	if d.has("arena"):
		if live:
			live.text = "已准备  %d / %d    ·    %s" % [d.ready, d.joined, room.LEVELS[room.net.rules[3]]]
		if playing:
			game.arena.hud(now)
		return
	if live:
		if d.phase == "ready":
			live.text = "已准备  %d / %d    ·    %s" % [d.ready, d.joined, room.LEVELS[room.net.rules[3]]]
			if d.has("discussion") and d.has("voting"):
				var talk = "讨论 %d 秒" % d.discussion if d.discussion else "跳过讨论"
				live.text += "    ·    %s    ·    投票 %d 秒" % [talk, d.voting]
		elif d.phase == "talk":
			live.text = "讨论结束后开放投票 · 已出局的玩家只能发送呜声"
		else:
			var status_text = (
				("观战中" if game.spectator(room.me) else "你已出局") if d.out else ("已提交" if d.voted != -1 else "点选一人投票")
			)
			if action_mode:
				status_text = "正在裁决" if action_mode == "judge" else "正在调查"
			live.text = "已投票  %d / %d   %s" % [d.votes, d.eligible.size(), status_text]
	if log_label:
		if action_mode == "judge":
			log_label.text = (
				"裁决 " + room.nickname(judge_target) + "？判错自己出局。" if judge_target else "点选一名玩家，再确认裁决。判错自己出局。"
			)
		elif (
			d.get("job_name", "") == Council.JUDGE and not d.out and not d.get("judge_spent", false) and d.voted < 0
		):
			log_label.text = "完成两项任务后可在投票前裁决一次，判错自己出局。"
		elif d.get("finding", ""):
			log_label.text = "查验结果  ·  " + d.finding
		elif d.get("case_id", 0) and d.get("clue", ""):
			log_label.text = "调查结果  ·  " + d.clue
		elif d.get("case_id", 0) and (d.phase == "talk" or action_mode == "inspect"):
			log_label.text = "调查 " + room.nickname(d.case_id) + " 被捆时的情况，点击一人查询当时所在房间。仅自己可见。"
		elif d.phase == "talk":
			log_label.text = "在右下角聊天室讨论。投票开始后仍能继续聊天。"
		else:
			log_label.text = "得票最多者出局。平票或弃票最多时无人出局。"
	if not playing:
		return
	vent.visible = game.vent_entry() >= 0
	if vent.visible:
		var wait = game.remaining("vent_left")
		vent.disabled = wait > 0
		vent.text = "管道 %d 秒" % wait if wait else hot("C", "钻管道")
	var job_name = d.get("job_name", "")
	var faction = "绑匪" if d.enemy else "队员"
	role.text = faction + " · 爬行" if d.out else (faction + " · " + job_name if job_name else faction)
	if game.spectator(room.me):
		role.text = "观战"
	elif game.reason(room.me):
		role.text = game.reason(room.me)
	next_camera.visible = game.global_view()
	home_camera.visible = next_camera.visible
	home_camera.disabled = not game.watched
	camera_status.visible = next_camera.visible and (game.watched != 0 or game.spectator(room.me))
	camera_status.text = "跟随 P%d" % game.disguise.display(game.watched) if game.watched else "全局视野"
	job.visible = not camera_status.visible
	role.add_theme_color_override("font_color", Color(ROSE if d.enemy else MINT))
	var known = d.get("progress_known", true)
	timer.text = ("上次 %d / %d" % [d.done, d.total]) if known else "审判后公布"
	meter.size.x = 125. * d.done / maxi(1, d.total) if known else 0.
	var site = game.nearby_site()
	job.disabled = (
		site < 0
		or (site == 0 and (game.remaining("bell") > 0 or d.fault > 0))
		or (site in [1, 2] and d.enemy and (game.remaining("sab") > 0 or d.fault > 0))
	)
	var use = "靠近设施"
	if site == 0:
		use = "紧急会议" if not game.remaining("bell") else "会议 %d 秒" % game.remaining("bell")
	elif site > 0:
		use = "修复故障" if site == d.fault else Repair.HEADINGS[_kind(site)]
		if d.enemy and site in [1, 2]:
			use = "切断电力" if site == 1 else "破坏主控"
		elif site == 1 and game.power_blocked():
			job.disabled = true
			use = "出局无法抢修"
	if site < 0 and guest:
		job.disabled = false
		use = "互动 P%d" % guest
	job.text = hot("F", use)
	strike.visible = (d.enemy or job_name in Council.CLOSE_JOBS) and not d.out
	if strike.visible:
		if d.enemy:
			strike.disabled = game.remaining("strike") > 0 or not game.focus()
			strike.text = hot("Q", "捆绑") if not game.remaining("strike") else "捆绑 %ds" % game.remaining("strike")
		elif job_name in [Council.DETECTIVE, Council.SHERIFF]:
			var to = game.focus(true)
			var action = "查验" if job_name == Council.DETECTIVE else "制裁"
			strike.disabled = d.skill_spent or not to
			var suffix = (
				" P%d" % game.disguise.display(to)
				if to
				else (" · 两格" if job_name == Council.DETECTIVE else " · 靠近")
			)
			strike.text = action + "已用" if d.skill_spent else hot("Q", action + suffix)
		elif job_name == Council.KNOT:
			var to = game.focus(true)
			var left = game.remaining("skill_left")
			strike.disabled = d.skill_spent or not to
			strike.text = (
				("保护 %ds" % left if left else "护结已用")
				if d.skill_spent
				else hot("Q", "护结" + (" P%d" % game.disguise.display(to) if to else ""))
			)
	role_skill.visible = job_name in Council.ENEMY_JOBS and not d.out
	fault.size.x = 246. if role_skill.visible else 401.
	if role_skill.visible and job_name == Council.COVER:
		var left = game.remaining("cover_left")
		var cd = game.remaining("skill_left")
		role_skill.disabled = true
		role_skill.add_theme_color_override("font_disabled_color", Color(GOLD if cd else MINT))
		role_skill.text = ("目标隐身 %ds" % left if left else "掩盖冷却 %ds" % cd) if cd else "被动 · 掩盖就绪"
	elif role_skill.visible and job_name == Council.MASK:
		var cd = game.remaining("skill_left")
		var left = game.remaining("mask_left")
		role_skill.disabled = cd > 0 or (d.faces.is_empty() if d.has("faces") else not game.focus())
		role_skill.text = ("伪装中 %ds" % left if left else "冷却 %ds" % cd) if cd else hot("E", "伪装")
	report.disabled = not game.incident()
	report.text = hot("R", "报告")
	report.visible = not d.out
	report.position.x = 483. if strike.visible else 331.
	report.size.x = 107. if strike.visible else 259.
	if d.get("hidden", 0) == room.me:
		fault.text = "隐身剩余 %d 秒 · 无法被发现" % game.remaining("invisible_left")
	elif game.power_blocked():
		fault.text = "电力中断 %d 秒  ·  仅未出局的队员可抢修" % game.remaining("fail")
	elif role_skill.visible and d.fault > 0:
		fault.text = ("主控故障 · %d 秒 · 超时绑匪胜" if d.fault == 2 else "电力中断 · %d 秒") % game.remaining("fail")
	elif d.fault > 0:
		fault.text = (
			"%s  ·  %d 秒  %s"
			% [game.map.labels[d.fault], game.remaining("fail"), "主控超时绑匪胜" if d.fault == 2 else "电力中断"]
		)
	elif d.enemy and game.remaining("sab") > 0:
		fault.text = "破坏冷却 %d 秒" % game.remaining("sab")
	elif game.spectator(room.me):
		fault.text = "观战中 · 不参与任务、投票和积分"
	elif game.reason(room.me):
		fault.text = "全局视野 · 手臂和口球固定保留"
	elif d.out and not d.enemy and d.jobs and game.council_rules36():
		fault.text = "剩余 %d 项  ·  审判后转交" % d.get("tasks_left", 0)
	elif d.out:
		fault.text = "绳索 9999  ·  仅呜声交流"
	elif d.get("finding", ""):
		fault.text = "查验  ·  " + d.finding
	elif role_skill.visible:
		fault.text = "靠近后捆绑，或破坏设施"
	elif d.enemy:
		fault.text = "可远程断电，破坏主控需到现场" if game.remote_power() else "前往电力或主控区破坏"
	else:
		fault.text = "个人剩余 %d 项  ·  点目标切换导航" % d.get("tasks_left", d.jobs.size()) if d.jobs else "个人任务已完成"
	if game.watched or game.spectator(room.me):
		var subject = room.nickname(game.disguise.display(game.watched)) if game.watched else ""
		nav.text = "正在观看  " + subject if game.watched else "打开地图查看全场位置"
		nav.disabled = true
		guide.delta = Vector2.ZERO
		guide.hide()
		nav_due = 0
		return
	nav.disabled = false
	guide.show()
	if now < nav_due and last_nav == game.target:
		return
	nav_due = now + 255
	last_nav = game.target
	var i = game.target
	guide.delta = Vector2.ZERO
	if i < 0:
		nav.text = "暂无目标"
	else:
		var at = room.stage.player.position
		var near = game.map.near(i, at)
		if not near:
			guide.delta = game.map.waypoint(at, i) - at
		var title = game.map.labels[i]
		if i > 0 and i in d.jobs and i != d.fault:
			title = title.get_slice("·", 0) + " · " + Repair.HEADINGS[_kind(i)]
		nav.text = "    " + title + ("  ·  已到达" if near else "  ·  切换")
	guide.queue_redraw()
