extends RefCounted

# The room keeps the original match epoch and lobby snapshot until the vote ends.
var peers = {}
var enabled = false
var full_room = false
var winners = []
var targets = []
var agreed = {}
var withdrawn = {}
var cooldown = {}
var strip
var title
var hint
var use
var back
var count
var leave
var pending_exit = false
var next_use = 0
var remote
var board
var scoreboard
var targets_menu
var motor_menu
var motor_buttons = []
var last_people = []
var last_command = {}
var choice = 0
var personal
var panel_mode = ""
const WRAPPED = [
	"swap",
	"do",
	"cancel",
	"cantfit",
	"bar",
	"finish",
	"equip",
	"release",
	"outfit",
	"wear",
	"busy",
	"coop13_req",
	"coop13_notice"
]


func supported(room):
	for id in room.net.profiles:
		if id != room.me and (not room.peers.has(id) or peers.get(id) != room.peers[id].get_instance_id()):
			return false
	return true


func reset():
	enabled = false
	full_room = false
	winners.clear()
	targets.clear()
	agreed.clear()
	withdrawn.clear()
	cooldown.clear()
	pending_exit = false
	next_use = 0
	choice = 0
	last_people = []
	last_command.clear()
	motor_buttons.clear()
	panel_mode = ""
	if is_instance_valid(board):
		board.queue_free()
	board = null
	if is_instance_valid(strip):
		strip.hide()
		strip.queue_free()
	strip = null


func begin(c, wolves):
	enabled = true
	full_room = c.room.peers.keys().all(func(peer): return c.room.net.updated37.has(peer))
	for id in c.roster:
		if (id in c.impostors) == wolves:
			winners.append(id)
		elif wolves or id in c.bound:
			targets.append(id)
	targets.append_array(c.spectators)
	c.fault = -1
	c.reports.clear()
	c.bound = targets.filter(func(id): return id in c.roster)
	c.voted_out = c.bound.duplicate()


func winner_names(game):
	var d = game.data
	if not d.has("champions"):
		return "绑匪   " + "、".join(d.friends.map(func(n): return game.room.nickname(n)))
	var list = PackedStringArray()
	for id in d.champions:
		var label = "P%d" % id
		var nick = game.room.nickname(id)
		list.append(label + (" " + nick if nick != label else ""))
	return "胜方  " + "、".join(list)


func online(c, id):
	return (
		(id in c.roster or id in c.spectators) and not c.away.has(id) and (id == c.room.me or c.room.peers.has(id))
	)


func pending(c):
	var left = []
	for id in winners:
		if online(c, id) and not agreed.has(id):
			left.append(id)
	return left


func decorate(c, d, id):
	d.after = true
	d.after_room = full_room
	d.winner = id in winners
	d.agreed = agreed.has(id)
	d.withdrawn = withdrawn.keys()
	d.pending = pending(c)
	d.voters = winners.filter(func(j): return online(c, j)).size()
	d.recipients = targets.filter(func(j): return online(c, j) and not withdrawn.has(j))
	d.out = id in d.recipients
	d.public_out = d.recipients.duplicate()
	d.cooldown = maxi(0, cooldown.get(id, 0) - Time.get_ticks_msec())
	d.calls = false
	d.jobs = []


func command(c, id, op, x, now):
	if not online(c, id) or withdrawn.has(id):
		return
	if op == "after_leave" or (op == "after_ready" and id in winners):
		if id in winners:
			agreed[id] = true
		withdrawn[id] = true
		for src in c.room.channels.keys():
			if src == id or c.room.channels[src][0] == id:
				c.room.interrupt(src, "已离开互动")
		c.dirty = true
		return
	if full_room:
		if (
			op == "after_device"
			and c.wolves_won
			and id in winners
			and x >= 0
			and x < 85
			and now >= last_command.get(id, 0)
		):
			var dst = x / 5
			var level = x % 5
			if dst and dst not in targets:
				return
			last_command[id] = now + 450
			var attempted = 0
			for target in targets:
				if (
					(dst and dst != target)
					or not online(c, target)
					or withdrawn.has(target)
					or not c.room.states.has(target)
				):
					continue
				if not c.room.states[target][4].any(func(row): return row[1] in [17, 20]):
					continue
				if target == c.room.me:
					switch_devices(c.mode, level)
				else:
					c.room.send(target, ["shadow21", c.epoch, "device_setting", level])
				attempted += 1
			c.room.action_note(id, "已向 %d 人发送遥控指令" % attempted if attempted else "没有可用的设备")
		return
	if op != "after_use" or not id in winners or not x in targets:
		return
	if not online(c, x) or withdrawn.has(x) or now < cooldown.get(id, 0):
		return
	if not c.room.near(id, x, 42.) or not c.mode.clear_path(c.room.position_of(id), c.room.position_of(x), 42.):
		return
	cooldown[id] = now + c.room.comforts.TOUCH_DELAY
	c.dirty = true
	if x == c.room.me:
		apply(c.mode, id)
	else:
		c.room.send(x, ["shadow21", c.epoch, "after_effect", id])
	if id == c.room.me:
		c.room.interaction_voice(true, true)
	else:
		c.room.send(id, ["shadow21", c.epoch, "after_sound", 0])


func apply(game, id):
	if not game.active or not game.data.get("after", false) or not game.data.out or pending_exit:
		return
	game.room.comforts._apply_touch(id, 0)


func enter(game):
	var r = game.room
	var p = r.stage.player
	if not game.data.out:
		game.crawl.free_in_round()
	p._release_controls()
	p.techniques.cancel_input()
	p.pleasure.lock_left = 0.
	var center = game.map.points[0]
	var at = center + Vector2.from_angle(TAU * (r.me - 1) / 16.) * 18.
	p.position = at if game.clear_path(center, at, 22.) else center
	r.stage.camera.reset_smoothing()
	r.states[r.me] = r.snapshot()
	r.sent = -1000
	r.last_gather = 0
	r.chat_until = 0
	r.until = 0
	game.ui._restore_sight()
	game.ui.close_modal()
	game.ui.bar.hide()
	var ui = game.ui
	strip = Panel.new()
	r.layer.add_child(strip)
	strip.position = ui.bar.position
	strip.size = Vector2(902, 136)
	strip.add_theme_stylebox_override("panel", ui.style("101b30f5", "445975", 9))
	title = ui.label(strip, 15, 4, 417, 39, game.data.result, 20, ui.GOLD)
	hint = ui.label(strip, 15, 44, 875, 36, winner_names(game), 18, ui.MINT)
	hint.tooltip_text = hint.text
	personal = ui.label(strip, 15, 88, 380, 36, "", 17, ui.PALE)
	use = ui.btn(strip, 430, 6, 152, 39, "互动", interact.bind(game), true, 17)
	back = ui.btn(strip, 590, 6, 157, 39, "同意返回", withdraw.bind(game), true, 17)
	leave = ui.btn(strip, 755, 6, 131, 39, "退出房间", r.ask_exit, false, 17)
	count = ui.label(strip, 398, 87, 224, 38, "", 16, ui.MINT)
	remote = ui.btn(strip, 626, 83, 129, 42, "遥控器", toggle_board.bind(game, "remote"), false, 17)
	scoreboard = ui.btn(strip, 763, 83, 123, 42, "积分榜", toggle_board.bind(game, "scores"), false, 17)
	if game.data.get("after_room", false):
		r.comforts.touch_next = 0
	hud(game, Time.get_ticks_msec())


func room_pair(game, src, dst):
	var r = game.room
	var d = game.data
	if r.in_live_room():
		if src == dst or dst not in d.get("live_targets", []):
			return false
		if r.host:
			return game.server.live_pair(src, dst)
		# The recipient may be facing away and have no copy of the sender.
		# Only host-approved, turn-scoped packets reach this receive path.
		if dst == r.me:
			return d.out and r.net.profiles.has(src) and src not in d.public_out
		return (
			src == r.me
			and not d.out
			and not d.puzzle
			and game.seen(dst)
			and r.near(src, dst, game.DISCOVERY)
			and game.clear_path(r.position_of(src), r.position_of(dst), game.DISCOVERY)
			and r.net.scope.in_front(r, src, dst)
		)
	if not d.get("after_room", false) or src == dst or src not in d.champions or dst not in d.recipients:
		return false
	if src in d.withdrawn or dst in d.withdrawn or (pending_exit and r.me in [src, dst]):
		return false
	if r.host and (withdrawn.has(src) or withdrawn.has(dst)):
		return false
	return r.near(src, dst) and game.clear_path(r.position_of(src), r.position_of(dst), 66.)


# Room interactions use a round envelope so delayed packets cannot apply to
# restored inventories. Only the existing room action and touch subsets pass.
func panel_packet(game, id, msg):
	var r = game.room
	if not r.in_match_panel() or not msg is Array or msg.size() < 1 or not msg[0] is String:
		return
	var k = msg[0]
	if r.host:
		if not online(game.server, id) or withdrawn.has(id):
			return
		if k == "do":
			if (
				msg.size() != 4
				or not msg[1] is int
				or not msg[2] is String
				or msg[2] not in ["equip", "release", "outfit", "tune", "swap"]
				or not room_pair(game, id, msg[1])
			):
				return
		elif k == "coop13_req":
			if msg.size() != 5 or msg[1] not in ["touch", "touch_done"]:
				return
		elif k not in ["cantfit", "cancel"]:
			return
	else:
		if id != 1 or pending_exit or r.me in game.data.get("withdrawn", []):
			return
		if k in ["equip", "release", "outfit", "wear", "swap"]:
			if msg.size() < 3 or not msg[1] is int or not room_pair(game, msg[1], r.me):
				return
		elif k == "coop13_notice":
			if msg.size() != 5 or msg[1] not in ["touch", "touch_sound", "note"]:
				return
		elif k not in ["bar", "finish", "busy"]:
			return
	r.receive(id, msg, true)


func switch_devices(game, mode):
	var d = game.data
	if (
		not game.active
		or not d.get("after_room", false)
		or not d.get("wolves_won", false)
		or not d.out
		or pending_exit
		or mode not in [0, 1, 2, 3, 4]
	):
		return
	var a = game.room.comforts
	if mode != 0 and game.room.device.play.remote_blocked:
		game.room.message("已暂停游戏遥控")
		return
	var motors = a._devices()
	for n in motors.size():
		if motors[n]:
			a._switch(n, mode)
	game.room.message("遥控器 · " + a.MODES[mode])


func nearest(game):
	var r = game.room
	var best = 0
	var gap = 66. if game.data.get("after_room", false) else 42.
	for id in game.data.recipients:
		if not r.states.has(id) or not game.seen(id):
			continue
		var a = r.stage.player.position
		var b = r.position_of(id)
		if game.clear_path(a, b, gap) and (not best or a.distance_to(b) < gap):
			best = id
			gap = a.distance_to(b)
	return best


func interact(game):
	var d = game.data
	var r = game.room
	if not game.active or not d.get("after", false) or not d.winner or pending_exit or d.agreed:
		return
	if r.panel.visible:
		r.panel.hide()
		return
	close_board()
	if not game.can_walk():
		return
	var id = nearest(game)
	if not id:
		return
	if d.get("after_room", false):
		if room_pair(game, r.me, id):
			r.show_actions(false, id)
		return
	if Time.get_ticks_msec() < next_use or game.remaining("cooldown"):
		return
	next_use = Time.get_ticks_msec() + 250
	game.act("after_use", id)


func withdraw(game):
	if pending_exit or not game.active or not game.data.get("after", false):
		return
	pending_exit = true
	close_board()
	game.room.panel.hide()
	game.room.progress.hide()
	game.room.comforts._clear_touch()
	game.act("after_ready" if game.data.winner else "after_leave")


func close_board():
	panel_mode = ""
	if is_instance_valid(board):
		board.hide()


func named(r, id):
	var tag = "P%d" % id
	var nick = r.nickname(id)
	return tag + (" " + nick if tag != nick else "")


func toggle_board(game, which):
	if panel_mode == which:
		close_board()
		return
	var d = game.data
	var ui = game.ui
	var r = game.room
	if not d.get("after", false):
		return
	if (
		which == "remote"
		and (
			not d.winner
			or not d.get("after_room", false)
			or not d.wolves_won
			or pending_exit
			or r.me in d.withdrawn
		)
	):
		return
	r.panel.hide()
	if is_instance_valid(board):
		board.hide()
		board.queue_free()
	motor_buttons.clear()
	panel_mode = which
	board = Panel.new()
	r.layer.add_child(board)
	board.add_theme_stylebox_override("panel", ui.style("101b30fd", "c49d69", 12))
	var pts = d.get("scores", {})
	var rows = ceili(pts.size() / 2.)
	board.size = Vector2(614, 184 if which == "remote" else 106 + rows * 40)
	ui.label(board, 17, 8, 476, 42, "赛后遥控器  ·  仅游戏玩具" if which == "remote" else "本房积分  ·  未被捆的胜方每人 +1", 19, ui.GOLD)
	ui.btn(board, 517, 8, 79, 39, "关闭", close_board, false, 17)
	if which == "remote":
		targets_menu = r.widget(board, OptionButton.new(), 18, 57, 578, 42)
		targets_menu.add_item("所有仍在互动的败方玩家", 0)
		for id in d.recipients:
			targets_menu.add_item(named(r, id), id)
		last_people = d.recipients.duplicate()
		targets_menu.select(0)
		for i in 5:
			var b = ui.btn(
				board, 18 + i * 117, 113, 109, 47, r.comforts.MODES[i], operate_device.bind(game, i), i == 0, 18
			)
			motor_buttons.append(b)
	else:
		var ids = pts.keys()
		ids.sort_custom(func(a, b): return pts[a] > pts[b] if pts[a] != pts[b] else a < b)
		for j in ids.size():
			var id = ids[j]
			var x = 18. + (j % 2) * 294.
			var y = 59. + (j / 2) * 40.
			var is_winner = id in d.champions
			var who = ui.label(board, x, y, 194, 35, named(r, id), 17, ui.MINT if is_winner else ui.PALE)
			who.tooltip_text = who.text
			ui.label(board, x + 195, y, 90, 35, "%d 分" % pts[id] + ("  +1" if id in d.scored else ""), 17, ui.GOLD)
		ui.label(board, 18, 58 + rows * 40, 576, 34, "青色为本局胜方，分数按结算前的状态计算。", 16, ui.MINT)
	place_board(game)


func place_board(game):
	if not panel_mode or not is_instance_valid(board):
		return
	var screen = game.room.get_viewport().get_visible_rect().size
	var field = preload("res://factory/playfield.gd").rect(screen)
	var top = strip.position.y + strip.size.y * strip.scale.y + 12.
	var k = minf(1.22, minf((field.size.x - 18.) / board.size.x, (screen.y - top - 14.) / board.size.y))
	board.scale = Vector2.ONE * k
	board.position = (
		Vector2(field.get_center().x - board.size.x * k * .5, top + (screen.y - top - board.size.y * k) * .39)
		. round()
	)


func operate_device(game, i):
	if panel_mode != "remote" or pending_exit or Time.get_ticks_msec() < next_use:
		return
	var who = targets_menu.get_selected_id()
	if who and who not in game.data.recipients:
		return
	next_use = Time.get_ticks_msec() + 500
	game.act("after_device", who * 5 + i)


func hud(game, now):
	if not is_instance_valid(strip):
		return
	var r = game.room
	var d = game.data
	strip.scale = game.ui.bar.scale
	strip.visible = not r.typing and not r.leaving.visible
	r.notice.position.y = strip.position.y + strip.scale.y * 140.
	r.notice.text = r.info
	r.notice.visible = strip.visible and now < r.until
	r.chatlog.visible = r.typing or now < r.chat_until
	var waiting = r.me in d.withdrawn or pending_exit
	var room_style = d.get("after_room", false)
	var earned = r.me in d.get("scored", [])
	var score = "  ·  本房 %d 分%s" % [d.scores.get(r.me, 0), "（+1）" if earned else ""] if d.has("scores") else ""
	personal.text = ("已退出互动" if waiting else ("你是胜方" if d.winner else "你是败方")) + score
	if game.spectator(r.me):
		personal.text = "观战 · 已离开互动" if waiting else "观战 · 本局不计分"
	remote.visible = room_style and d.winner and d.wolves_won and not waiting
	remote.disabled = d.recipients.is_empty()
	scoreboard.visible = d.has("scores")
	use.visible = d.winner and not waiting
	if use.visible:
		var id = nearest(game)
		var seconds = game.remaining("cooldown")
		use.disabled = (not id and not r.panel.visible) or seconds > 0 or r.progress.visible
		use.text = (
			("冷却 %d 秒" % seconds)
			if seconds
			else game.ui.hot(
				"F", "关闭互动" if r.panel.visible else (("互动" if room_style else "逗弄") + (" P%d" % id if id else ""))
			)
		)
	if room_style and r.panel.visible:
		if not room_pair(game, r.me, r.picked) or waiting:
			r.panel.hide()
		else:
			r.update_hud(now)
	if r.progress.visible:
		r.wheel_tick(now)
	if panel_mode:
		if not strip.visible or (panel_mode == "remote" and (waiting or last_people != d.recipients)):
			close_board()
		else:
			place_board(game)
			for b in motor_buttons:
				b.disabled = now < next_use
	back.disabled = waiting
	back.text = ("已同意" if d.winner else "已离开") if waiting else ("同意返回" if d.winner else "离开互动")
	count.text = "胜方同意返回  %d / %d" % [d.voters - d.pending.size(), d.voters]
