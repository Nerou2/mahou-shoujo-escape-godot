extends RefCounted
# Council owns invitation, membership, reconnect grace, deadlines and return.
# Match state below belongs to the host. Display state comes from game.data.
const NAMES = ["", "四队对抗  3v3v3v3", "双队对抗  5v5"]
const COUNT = [0, 12, 10]
const TINT = ["c6cbda", "ff9693", "83caff", "91e6b8", "ffda85"]
const TEAM = ["观战", "红队", "蓝队", "绿队", "金队"]
const MAG = 8
const RELOAD = 1900
const INTERVAL = 390
const LIFE = 860
const PROTECT = 2500
const SPEED = 295.
var game
var room
var ui
var peers = {}
var choices = []
var teams = {}
var spawns = {}
var hits = {}
var magazines = {}
var reloads = {}
var cooldown = {}
var shields = {}
var freeing = {}
var captures = {}
var serial = 0
var shots = {}
var watched = 0
var focus_id = 0
var last_press = 0
var old_speed
var old_smoothing
var frozen = {}
var started = false


class Bolt:
	extends Node2D
	var tint: Color
	var source: int
	var born: int
	var at: Vector2
	var speed: Vector2
	var limit: float

	func _draw():
		draw_line(Vector2(-13, 0), Vector2.ZERO, Color(tint, .5), 2.6, true)
		draw_circle(Vector2.ZERO, 4., Color(tint, .42))
		draw_circle(Vector2.ZERO, 2.6, tint)
		draw_circle(Vector2.ZERO, 1.3, Color.WHITE)


func setup(source):
	game = source
	room = game.room
	ui = game.ui


func allowed(kind):
	if not room.host or kind not in [1, 2] or room.net.profiles.size() < COUNT[kind] or game.unavailable() != "":
		return false
	for id in room.peers:
		if peers.get(id) != room.peers[id].get_instance_id():
			return false
	return true


func menu():
	ui.panel(672, 375, "对抗赛")
	ui.preview = true
	choices.clear()
	for i in range(1, NAMES.size()):
		var y = 86 + 69 * (i - 1)
		choices.append(ui.btn(ui.card, 26, y, 252, 56, NAMES[i], invite.bind(i), true, 20))
		ui.label(ui.card, 301, y, 346, 56, "%d 人参战，累计中 5 发被捆" % COUNT[i], 18)
	ui.status = ui.label(ui.card, 28, 227, 620, 37, "", 17, ui.MINT)
	ui.label(ui.card, 28, 264, 620, 35, "按房间编号取前排玩家随机分队，其余观战。被捆后可挣扎。", 16)
	ui.btn(ui.card, 26, 312, 620, 42, "返回大厅", game.close_view)
	preview()


func preview():
	if not ui.preview:
		return
	if ui.get_viewport().get_visible_rect().size != ui.last_size:
		ui.fit()
	var n = room.net.profiles.size()
	ui.clock_label.text = "%d / %d 人" % [n, room.net.rules[0]]
	var hint = "由房主发起邀请"
	if room.host:
		hint = game.unavailable()
		if n < 10:
			hint = "双队需要 10 人，四队需要 12 人"
		elif not hint and not allowed(2):
			hint = "请全员使用联机版 0.3.6 或更新版本"
		elif not hint:
			hint = "选择玩法发起全房邀请，所有人准备后开始"
		if room.net.rules[0] < 12:
			hint += " · 当前房间上限 %d 人" % room.net.rules[0]
	ui.status.text = hint
	for i in choices.size():
		choices[i].disabled = not allowed(i + 1)


func invite(kind):
	if not game.opened or game.active or not allowed(kind):
		return
	game.close_view()
	game.server.start(kind)


func team(id):
	return game.data.get("teams", {}).get(id, 0)


func color(id):
	return Color(TINT[team(id)])


func title(t):
	return TEAM[t]


func tag(id):
	var d = game.data
	var name_ = title(team(id))
	if id in d.public_out:
		return name_ + (" · 挣扎中" if d.freeing.has(id) else " · 被捆")
	if d.shields.get(id, 0) > Time.get_ticks_msec() - game.received:
		return name_ + " · 保护"
	return name_ + "  %d/%d" % [d.hits.get(id, 0), 5]


func modal():
	var d = game.data
	match d.phase:
		"ready":
			ui.panel(674, 380, NAMES[d.arena])
			var seat = room.me in d.seats
			ui.label(ui.card, 27, 83, 618, 42, "本局参战 · 随机分配阵营" if seat else "本局观战 · 可切换视角", 21, ui.MINT)
			var lines = ["左键瞄准发射，F 辅助瞄准。8 发打空自动装填，也能提前装填。", "累计中 5 发被捆。仅剩一队能行动时，该队获胜。"]
			if ui.mobile:
				lines[0] = "点发射瞄准最近的对手。8 发打空自动装填，也能提前装填。"
			lines.append("点挣扎自救，首次 11 秒，再次延长 3 秒，最多延长 9 秒。")
			for i in 3:
				ui.label(ui.card, 27, 132 + 34 * i, 620, 34, lines[i], 17)
			ui.live = ui.label(ui.card, 27, 251, 620, 37, "", 18, ui.MINT)
			ui.btn(ui.card, 27, 302, 180, 50, "取消邀请" if room.host else "不参加", game.act.bind("decline"))
			ui.start = ui.btn(
				ui.card,
				221,
				302,
				426,
				50,
				"等待其他人" if d.confirmed else ("准备参战" if seat else "准备观战"),
				game.act.bind("ready"),
				true
			)
			ui.start.disabled = d.confirmed
		"brief", "end":
			var show_result = d.phase == "end"
			ui.panel(622, 234, "本局结算" if show_result else NAMES[d.arena])
			var t = team(room.me)
			ui.label(ui.card, 26, 84, 570, 57, d.result if show_result else title(t), 29, TINT[t])
			var names = PackedStringArray()
			for id in d.teams:
				if t and team(id) == t:
					names.append("P%d" % id)
			ui.label(
				ui.card,
				26,
				149,
				570,
				48,
				"即将返回原房间" if show_result else ("同阵营  " + "   ".join(names) if t else "点击上一位或下一位切换视角"),
				19
			)
		_:
			ui.close_modal()


func deal(c):
	var bag = c.roster.slice(0, COUNT[c.contest])
	var sites = [3, 4, 5, 2 if room.net.rules[3] == 0 else 6]
	if c.contest == 2:
		sites = [sites[0], sites[3]]
	var taken = []
	for j in bag.size():
		var id = c._pick(bag)
		var t = j % sites.size() + 1
		var site = sites[t - 1]
		teams[id] = t
		var at = game.map.points[site]
		var spot = at
		for i in 33:
			var p = at if i == 0 else at + Vector2.from_angle(i * PI / 4.) * (20. + 16. * floori((i - 1) / 8.))
			if game.map._clear(at, p, game.map.clearance) and taken.all(func(v): return v.distance_to(p) > 15.):
				spot = p
				break
		taken.append(spot)
		spawns[id] = spot
		hits[id] = 0
		magazines[id] = MAG


func left_times(source, now):
	var result = {}
	for id in source:
		if source[id] > now:
			result[id] = source[id] - now
	return result


func decorate(c, d, id, now):
	d.arena = c.contest
	d.seats = c.roster.slice(0, COUNT[c.contest])
	d.teams = teams.duplicate()
	d.hits = hits.duplicate()
	d.calls = false
	d.freeing = left_times(freeing, now)
	d.shields = left_times(shields, now)
	if id != room.me and not room.net.efficient.has(id):
		# Pre-0.3.10 clients still expect these fields even in team matches.
		d.stun = 0
		d.boards = []
		d.dropped = {}
	d.ammo = magazines.get(id, 0)
	d.load_ms = maxi(0, reloads.get(id, 0) - now)
	d.wait_ms = maxi(0, cooldown.get(id, 0) - now)
	d.roster = c.roster.duplicate()
	# The ready check is published before the arena map exists.
	if d.return_pos == null and not game.map.points.is_empty():
		d.return_pos = spawns.get(id, game.map.points[0])


func adopt():
	var d = game.data
	if d.phase == "ready":
		return
	if not started:
		started = true
		old_speed = room.stage.player.speed
		if team(room.me):
			room.stage.player.speed = old_speed * 74. / maxf(1., room.stage.player.base_move_speed())
		old_smoothing = room.stage.camera.position_smoothing_enabled
		room.stage.player.visible = team(room.me) != 0
		if not team(room.me):
			room.stage.camera.position_smoothing_enabled = false
		for id in room.identity_marks:
			game.disguise._tint(room, id, id)
	if not d.out and game.crawl.restricted:
		game.crawl.free_in_round()
		room.message("脱身成功 · 短暂保护")


func win(c):
	if c.phase not in ["brief", "play"]:
		return
	var alive = []
	for id in c.roster:
		if teams.has(id) and id not in c.bound and teams[id] not in alive:
			alive.append(teams[id])
	if alive.size() == 1:
		c._end(title(alive[0]) + "胜利")
	elif alive.is_empty():
		c._end("平局")


func notify_all(event):
	var msg = ["arena30", game.epoch, "event", event]
	var buf = var_to_bytes(msg)
	for peer in room.peers.values():
		room.net.write(peer, buf)
	handle(event)


func receive(id, m):
	if m.size() != 4 or not m[1] is int or not m[2] is String:
		return
	if room.host and room.peers.has(id) and m[2] == "version":
		peers[id] = room.peers[id].get_instance_id()
		return
	if not game.active or m[1] != game.epoch or not game.data.has("arena") or game.data.phase != "play":
		return
	if room.host:
		if room.peers.has(id):
			command(id, m[2], m[3])
	elif id == 1 and m[2] == "event" and m[3] is Array:
		handle(m[3])


func handle(e):
	if not e:
		return
	var now = Time.get_ticks_msec()
	var d = game.data
	if e[0] == "shot" and e.size() == 8:
		var b = Bolt.new()
		b.source = e[2]
		b.born = now
		b.at = e[3]
		b.position = b.at
		b.speed = e[4]
		b.limit = e[5]
		b.rotation = b.speed.angle()
		b.tint = color(b.source)
		b.z_index = 54
		shots[e[1]] = b
		room.stage.add_child(b)
		if b.source == room.me:
			d.ammo = e[6]
			d.wait_ms = now - game.received + INTERVAL
			d.load_ms = now - game.received + e[7]
	elif e[0] == "hit" and e.size() == 5:
		erase_shot(e[1])
		d.hits[e[3]] = e[4]
		room.hit_until[e[3]] = now + 190
		if e[2] == room.me and e[4] >= (5):
			room.play_cuff()
			room.interaction_voice(false, true)
	elif e[0] == "ammo" and e.size() == 4 and e[1] == room.me:
		d.ammo = e[2]
		d.load_ms = now - game.received + e[3]


func erase_shot(n):
	if shots.has(n):
		shots[n].queue_free()
		shots.erase(n)


func send_action(op, val = 0):
	var now = Time.get_ticks_msec()
	if (
		not game.active
		or game.data.phase != "play"
		or room.typing
		or ui.asking
		or room.atlas.opened
		or room.leaving.visible
		or now < last_press
	):
		return
	last_press = now + 105
	room.states[room.me] = room.snapshot()
	if room.host:
		command(room.me, op, val)
	else:
		room.net.sync()
		room.send(1, ["arena30", game.epoch, op, val])


func command(id, op, val):
	var c = game.server
	var now = Time.get_ticks_msec()
	if (
		not c.contest
		or c.phase != "play"
		or id not in c.roster
		or id in c.away
		or not teams.has(id)
		or not room.states.has(id)
	):
		return
	if c.deadline and now >= c.deadline:
		return
	if id in c.bound:
		if op == "free" and not freeing.has(id):
			freeing[id] = now + 11000 + mini(3, captures[id] - 1) * 3000
			c.dirty = true
		return
	if now < cooldown.get(id, 0) or now < reloads.get(id, 0):
		return
	var at = room.position_of(id)
	if op == "reload" and magazines[id] < MAG:
		reloads[id] = now + RELOAD
		notify_all(["ammo", id, magazines[id], RELOAD])
		return
	if (
		op != "fire"
		or not val is Vector2
		or not val.is_finite()
		or val.length_squared() < .01
		or val.length_squared() > 4.
		or magazines[id] <= 0
	):
		return
	var dir = val.normalized()
	magazines[id] -= 1
	cooldown[id] = now + INTERVAL
	if magazines[id] == 0:
		reloads[id] = now + RELOAD
	serial += 1
	# Clip once per shot. No collision queries against the full floor per frame.
	var reach = SPEED * LIFE * .001
	var a = Vector3(at.x, 0, at.y)
	var to = a + Vector3(dir.x, 0, dir.y) * reach
	for wall in game.map.obstacles:
		var crossing = wall.intersects_segment(a, to)
		if crossing != null:
			reach = minf(reach, a.distance_to(crossing))
	notify_all(["shot", serial, id, at, dir * SPEED, reach, magazines[id], RELOAD if magazines[id] == 0 else 0])


func damage(c, n, id, victim):
	var now = Time.get_ticks_msec()
	hits[victim] += 1
	notify_all(["hit", n, id, victim, hits[victim]])
	if hits[victim] < 5:
		return
	captures[victim] = captures.get(victim, 0) + 1
	frozen[victim] = room.position_of(victim)
	c._bind(victim, true)
	win(c)


func server_tick(c, now):
	for id in reloads.keys():
		if now < reloads[id]:
			continue
		magazines[id] = MAG
		reloads.erase(id)
		notify_all(["ammo", id, MAG, 0])
	for id in freeing.keys():
		if now < freeing[id]:
			continue
		freeing.erase(id)
		frozen.erase(id)
		c.bound.erase(id)
		c.voted_out.erase(id)
		hits[id] = 0
		shields[id] = now + PROTECT
		c.dirty = true
	for n in shots.keys():
		if c.phase != "play":
			break
		var b = shots[n]
		var start = b.position
		var travel = (now - b.born) * SPEED * .001
		var end = b.at + b.speed.normalized() * minf(travel, b.limit)
		var victim = 0
		var best = INF
		for j in teams:
			if teams[j] == teams[b.source] or not c.alive(j) or not room.states.has(j) or shields.get(j, 0) > now:
				continue
			var p = room.position_of(j)
			var q = Geometry2D.get_closest_point_to_segment(p, start, end)
			if q.distance_squared_to(p) > 90.25 or start.distance_squared_to(q) >= best:
				continue
			if not game.map._clear(q, p, game.map.obstacles):
				continue
			victim = j
			best = start.distance_squared_to(q)
		b.position = end
		if victim:
			damage(c, n, b.source, victim)
		elif travel >= b.limit:
			erase_shot(n)


func accept(id, s):
	var c = game.server
	if c.phase != "play" or not room.states.has(id):
		return
	if id not in c.bound:
		return
	var at = frozen.get(id, room.position_of(id))
	s[0] = at.x
	s[1] = at.y


func ms(field):
	return maxi(0, game.data.get(field, 0) + game.received - Time.get_ticks_msec())


func mobile_player():
	var d = game.data
	return team(room.me) > 0 and not d.out


func tick(now):
	if not started:
		return
	if not room.host:
		for n in shots.keys():
			var b = shots[n]
			var t = (now - b.born) * .001
			if t * SPEED >= b.limit:
				erase_shot(n)
			else:
				b.position = b.at + b.speed * t


func sight():
	var t = team(room.me)
	for id in room.actors:
		var actor = room.actors[id]
		actor.visible = team(id) > 0
		actor.modulate.a = 1.
	if t == 0:
		var ids = watchable()
		if watched not in ids:
			watched = ids.front() if ids else 0
		if watched:
			var cam = room.stage.camera
			cam.global_position = room.actors[watched].global_position + ui.camera_bias
			cam.force_update_scroll()


func watchable():
	var ids = []
	for id in room.actors:
		if team(id):
			ids.append(id)
	ids.sort()
	return ids


func watch(step):
	var ids = watchable()
	if ids:
		watched = ids[posmod(ids.find(watched) + step, ids.size())]


func closest(limit):
	var d = game.data
	var at = room.stage.player.position
	var nearest = 0
	for id in room.actors:
		if (
			not team(id)
			or team(id) == team(room.me)
			or id in d.public_out
			or d.shields.get(id, 0) > Time.get_ticks_msec() - game.received
		):
			continue
		var pos = room.actors[id].position
		if game.clear_path(at, pos, limit):
			limit = at.distance_to(pos)
			nearest = id
	return nearest


func aim(screen):
	if (
		not game.can_walk()
		or ui.mobile
		or ui.bar.get_global_rect().has_point(screen)
		or ui.shield.get_global_rect().has_point(screen)
	):
		return false
	var box = room.stage.get_node("Overlay/Location/CommandPanel")
	if box.dock.is_visible_in_tree() and box.dock.get_global_rect().has_point(screen):
		return false
	var dir = room.stage.get_canvas_transform().affine_inverse() * screen - room.stage.player.global_position
	if not dir.is_zero_approx():
		send_action("fire", dir.normalized())
	return true


func action():
	var d = game.data
	if not team(room.me):
		return watch(1)
	if d.out:
		return send_action("free")
	if not game.can_walk():
		return
	var target = closest(SPEED * LIFE * .001)
	if not target:
		room.message("射程内没有可瞄准的对手")
		return
	var dir = room.actors[target].position - room.stage.player.position
	send_action("fire", dir.normalized() if dir.length_squared() > .01 else Vector2.RIGHT)


func secondary():
	if not team(room.me):
		return watch(-1)
	reload_mag()


func reload_mag():
	if game.can_walk():
		send_action("reload")


func rivals():
	var ids = []
	for id in room.actors:
		if team(id) and team(id) != team(room.me) and id not in game.data.public_out:
			ids.append(id)
	ids.sort()
	return ids


func cycle():
	if not team(room.me):
		return watch(1)
	var ids = rivals()
	if ids:
		focus_id = ids[(ids.find(focus_id) + 1) % ids.size()]


func hud(now):
	var d = game.data
	var t = team(room.me)
	ui.role.text = title(t)
	ui.role.add_theme_color_override("font_color", color(room.me))
	ui.report.hide()
	ui.strike.visible = not d.out
	ui.strike.disabled = false
	ui.job.disabled = false
	ui.guide.delta = Vector2.ZERO
	ui.guide.queue_redraw()
	ui.nav.visible = true
	ui.timer.text = "已中 %d / 5 发" % d.hits.get(room.me, 0)
	var counts = PackedStringArray()
	for side in 4 if d.arena == 1 else 2:
		var count = 0
		for id in d.roster:
			if team(id) == side + 1 and id not in d.public_out:
				count += 1
		counts.append(title(side + 1) + " " + str(count))
	ui.fault.text = "    ".join(counts)
	if not t:
		ui.role.text = "观战 P%d" % watched
		ui.timer.text = room.nickname(watched) if watched else "等待选手"
		ui.job.text = "下一位"
		ui.strike.text = "上一位"
		ui.nav.text = NAMES[d.arena]
		ui.nav.disabled = true
		return
	if d.out:
		ui.job.disabled = d.freeing.has(room.me)
		var time = maxi(0, d.freeing.get(room.me, 0) + game.received - now)
		ui.job.text = "挣扎中 %d 秒" % ceili(time * .001) if ui.job.disabled else ui.hot("F", "挣扎自救")
		ui.nav.text = "已被捆住 · 脱身后保护 2.5 秒"
		ui.nav.disabled = true
		return
	var wait = ms("wait_ms")
	var loading = ms("load_ms")
	ui.job.text = ui.hot("F", "发射  %d/%d" % [d.ammo, MAG])
	ui.job.disabled = loading > 0 or wait > 0 or not d.ammo
	ui.strike.text = "装填 %.1f 秒" % (loading * .001) if loading else ui.hot("R", "装填")
	ui.strike.disabled = loading > 0 or wait > 0 or d.ammo == MAG
	ui.meter.size.x = 125. * d.ammo / MAG
	var ids = rivals()
	if focus_id not in ids:
		focus_id = ids.front() if ids else 0
	ui.nav.disabled = not focus_id
	if focus_id:
		var delta = room.actors[focus_id].position - room.stage.player.position
		ui.guide.delta = delta
		ui.nav.text = "    " + title(team(focus_id)) + "  P%d  ·  点此切换" % focus_id
	else:
		ui.nav.text = "等待对方重新连接"
	if d.shields.get(room.me, 0) > now - game.received:
		ui.role.text += " · 保护"


func clear():
	for n in shots.keys():
		erase_shot(n)
	if started:
		room.stage.camera.position_smoothing_enabled = old_smoothing
		room.stage.player.speed = old_speed
		room.stage.player.show()
		for id in room.identity_marks:
			game.disguise._tint(room, id, id)
	for list in [teams, spawns, hits, magazines, reloads, cooldown, shields, freeing, captures, frozen, choices]:
		list.clear()
	focus_id = 0
	watched = 0
	last_press = 0
	started = false
