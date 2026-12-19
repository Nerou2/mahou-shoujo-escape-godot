extends Node
const Council = preload("res://multiplayer/deception/council.gd")
var server
var arena = preload("res://multiplayer/arena/arena.gd").new()
var choosing = false
var room
var active = false
var opened = false
var map = preload("res://multiplayer/deception/stations.gd").new()
var crawl = preload("res://multiplayer/deception/crawl.gd").new()
var ui
var epoch = 0
var data = {}
var received = 0
var target = -1
var stopped = false
var old_near = false
var old_buttons = []
var last_grant = 0
var was_walking = false
var next_update = 0
var disguise = preload("res://multiplayer/deception/disguise.gd").new()
var want_roles = true
var enabled_jobs = Council.CREW_JOBS + Council.ENEMY_JOBS
var role_peers = {}
var post = preload("res://multiplayer/deception/postgame.gd").new()
var vent_wait = 0
var watched = 0
var saved_smoothing = true


func spectator(id):
	return active and id in data.get("spectators", [])


func reason(id):
	return data.get("out_causes", {}).get(id, "") if active else ""


func global_view():
	return (
		active
		and data.get("global_view", false)
		and data.out
		and not data.has("arena")
		and data.phase in ["play", "talk", "vote"]
	)


func visible_on_map(id):
	return (
		global_view()
		and room.net.profiles.has(id)
		and id != data.get("hidden", 0)
		and room.net.scope.permits(room, id)
		and (not room.host or (id != server.concealed and not server.arriving.has(id)))
	)


func next_view():
	if not global_view() or data.phase != "play" or room.atlas.opened or room.typing or data.puzzle:
		return
	var ids = []
	for id in room.actors:
		if visible_on_map(id) and not spectator(id):
			ids.append(id)
	ids.sort()
	if not ids:
		home_view()
		return
	if not watched:
		saved_smoothing = room.stage.camera.position_smoothing_enabled
	watched = ids[(ids.find(watched) + 1) % ids.size()]
	room.stage.camera.position_smoothing_enabled = false
	room.stage.player._release_controls()
	_follow_view()
	room.stage.camera.reset_smoothing()
	next_update = 0


func _follow_view():
	if not watched:
		return
	if not visible_on_map(watched) or not room.actors.has(watched) or data.phase != "play":
		home_view()
		return
	var camera = room.stage.camera
	camera.global_position = room.actors[watched].global_position + ui.camera_bias
	camera.force_update_scroll()


func home_view():
	if not watched:
		return
	room.viewer.reset_follow()
	watched = 0
	next_update = 0
	if not is_instance_valid(room.stage):
		return
	var camera = room.stage.camera
	camera.position_smoothing_enabled = saved_smoothing
	camera.position = ui.camera_bias
	camera.reset_smoothing()
	camera.force_update_scroll()
	room.stage.player._release_controls()


func nearby_guest():
	if not room.in_live_room() or data.out or data.puzzle or room.atlas.opened:
		return 0
	var best = 0
	var gap = INF
	for id in data.get("live_targets", []):
		if not seen(id) or not post.room_pair(self, room.me, id):
			continue
		var dist = room.stage.player.position.distance_squared_to(room.position_of(id))
		if dist < gap or (is_equal_approx(dist, gap) and id < best):
			gap = dist
			best = id
	return best


func interact_guest():
	if not room.in_live_room():
		return
	if room.panel.visible:
		room.panel.hide()
		return
	if not can_walk() or data.out:
		return
	var id = nearby_guest()
	if id:
		room.show_actions(false, id)
	else:
		room.message("请靠近已公布出局的玩家或观战者")


func _clear_panel():
	room.panel.hide()
	room.progress.hide()
	room.channels.clear()
	room.awaiting_gear.clear()
	room.comforts._clear_touch()
	room.comforts.pending_touches.clear()


func _panel_hud(now):
	if not room.in_live_room():
		return
	if room.panel.visible:
		if not post.room_pair(self, room.me, room.picked) or room.atlas.opened or ui.asking:
			room.panel.hide()
		else:
			room.update_hud(now)
	if room.progress.visible:
		room.wheel_tick(now)


const SIGHT_NORMAL = 96.
const DISCOVERY = 42.
const SIGHT_OUTAGE = 54.
var sight_radius = SIGHT_NORMAL


func setup(source):
	room = source
	process_mode = Node.PROCESS_MODE_ALWAYS
	if room.host:
		server = Council.new()
		server.setup(self)
	else:
		room.send(1, ["shadow21", 0, "feature27", 1])
		room.send(1, ["shadow21", 0, "feature33", 1])
	crawl.setup(room)
	ui = load("res://multiplayer/deception/shadow_ui.gd").new()
	add_child(ui)
	ui.setup(self)
	arena.setup(self)
	if not room.host:
		room.send(1, ["arena30", 0, "version", 1])


func open_menu(contest = false):
	if active:
		return
	opened = true
	choosing = contest
	if contest:
		arena.menu()
	else:
		ui.menu()
	set_process(true)


func close_view():
	if not opened:
		return
	opened = false
	ui.close_modal()


func _process(_dt):
	if opened:
		if choosing:
			arena.preview()
		else:
			ui.preview_tick()


func unavailable():
	if room.card_table():
		return "请先结束当前牌桌"
	if (
		room.expedition.active
		or room.activities.mode != 0
		or room.activities.offer_owner
		or room.activities.event_choice
	):
		return "请先结束搜打撤组队、房间活动或比赛邀请"
	if room.net.profiles.size() < 4:
		return "还差 %d 人，需 4 至 16 人" % [4 - room.net.profiles.size()]
	if room.channels or room.comforts.sessions:
		return "请先结束玩家互动或遥控"
	for id in room.net.profiles:
		if not room.states.has(id):
			return "正在等待玩家进入房间"
		if room.down_now(id) or room.states[id][9] != -1:
			return "请等所有人恢复行动"
	return ""


func roles_available():
	if not room.host:
		return false
	for id in room.net.profiles:
		if id != room.me and (not room.peers.has(id) or role_peers.get(id) != room.peers[id].get_instance_id()):
			return false
	return true


func roles_enabled():
	return want_roles and roles_available()


func invite():
	if not room.host or active or not opened or unavailable() != "":
		return
	close_view()
	server.start()


func _busy():
	return (
		room.leaving.visible
		or room.stage.player.menu_paused
		or room.orig.trying
		or get_tree().paused
		or room.home.hooking()
		or room.progress.visible
		or room.stage.player.balance.checking()
	)


func receive(id, m):
	if m[0] == "arena30":
		arena.receive(id, m)
		return true
	if m[0] != "shadow21":
		return false
	if m.size() != 4 or not m[1] is int or not m[2] is String:
		return true
	if m[1] == epoch and m[2] == "live_panel":
		var body = m[3]
		if room.in_live_room() and body is Array and body.size() == 2 and body[0] == data.panel_turn:
			post.panel_packet(self, id, body[1])
		return true
	if m[1] == epoch and m[2] == "after_panel":
		if room.in_after_room():
			post.panel_packet(self, id, m[3])
		return true
	if room.host:
		if room.peers.has(id):
			if m[1] == 0 and m[2] == "feature27" and m[3] is int and m[3] == 1:
				role_peers[id] = room.peers[id].get_instance_id()
			elif m[1] == 0 and m[2] == "feature33" and m[3] == 1:
				post.peers[id] = room.peers[id].get_instance_id()
			elif active:
				server.command(id, m[1], m[2], m[3])
	elif id == 1 and m[1] >= epoch:
		if m[2] == "view" and m[3] is Dictionary:
			if not active and _busy():
				room.send(1, ["shadow21", m[1], "decline", 0])
			else:
				adopt(m[1], m[3])
		elif m[2] == "patch34" and active and m[1] == epoch and room.net.efficient.has(1):
			var view = preload("res://multiplayer/network/wire.gd").merge(data, m[3])
			if view:
				adopt(epoch, view)
		elif m[2] == "stop" and m[3] is String:
			leave(m[3].left(80))
		elif m[1] == epoch and m[2] == "device_setting" and m[3] is int:
			post.switch_devices(self, m[3])
		elif m[1] == epoch and m[2] == "after_effect" and m[3] is int:
			post.apply(self, m[3])
		elif m[1] == epoch and m[2] == "after_sound" and active and data.get("winner", false):
			room.interaction_voice(true, true)
		elif m[1] == epoch and m[2] == "strike_sound":
			strike_sound()
		elif m[1] == epoch and m[2] == "land" and m[3] is int:
			arrive(m[3])
	return true


func strike_sound():
	if not active or (not data.get("enemy", false) and data.get("job_name", "") != Council.SHERIFF):
		return
	room.play_cuff()
	room.interaction_voice(false, true)


func adopt(key, state):
	if state.has("arena") and state.arena not in [1, 2]:
		if not room.host and state.get("phase", "") == "ready":
			room.send(1, ["shadow21", key, "decline", 0])
			room.message("本版本不支持该对抗模式")
		return
	var prev = data.get("phase", "") if active else ""
	var old_fault = data.get("fault", -1)
	var was_out = data.get("out", false)
	var old_jobs = data.get("tasks_left", -1)
	epoch = key
	data = state
	received = Time.get_ticks_msec()
	next_update = 0
	if not active:
		if room.typing:
			room.close_chat()
		room.close_extensions()
		room.quick_menu.suppress()
		room.tether.reset_links()
		if room.atlas.opened:
			room.atlas.close_view()
		if room.viewer.opened:
			room.viewer.close_view()
		room.panel.hide()
		room.wheel.hide()
		room.holding = 0
		room.bolt_guard.cancel(room.stage.player)
		room.stage.player._release_controls()
		room.stage.player.techniques.cancel_input()
		old_near = room.nearby_chat
		old_buttons.clear()
		for btn in [room.chatkey]:
			old_buttons.append([btn, btn.position, btn.size, btn.scale, btn.text])
		room.chat_until = 0
		room.info = ""
		room.actionbar.hide()
		room.home.hint.hide()
		map.setup(room)
		active = true
		ui.enter()
	if prev != state.phase or was_out != state.out:
		room.viewer.reset_follow()
		home_view()
		if prev == "play" and not state.has("arena") and prev != state.phase:
			_clear_panel()
		if room.atlas.opened:
			room.atlas.close_view()
		if room.typing and not (prev == "talk" and state.phase == "vote"):
			room.close_chat()
		ui.asking = false
		ui.mask_menu = false
		ui.vent_site = -1
		vent_wait = 0
		room.stage.player._release_controls()
		room.stage.player.techniques.cancel_input()
		room.bubbles.clear()
	if data.phase != "ready" and not crawl.active:
		if data.get("compact", false):
			map.compact(room, data.get("large_map", false))
		room.stage.player.wolf_walk_only = not data.has("arena")
		crawl.begin()
		room.stage.player.position = data.return_pos if data.return_pos is Vector2 else map.layout.spawn_at(room.me)
		ui.start_sight()
		room.stage.camera.reset_smoothing()
		room.sent = -1000
		room.last_gather = 0
	if data.has("arena"):
		arena.adopt()
	if data.get("after", false):
		if prev != "end":
			post.enter(self)
		if room.me in data.withdrawn and crawl.restricted:
			crawl.free_in_round()
	if data.out and not crawl.restricted:
		crawl.restrict_player()
		if spectator(room.me):
			room.message("观战中 · 可爬行、打开全局地图或切换视角")
		elif data.get("after_room", false):
			room.message("已进入赛后互动，可随时选择离开互动")
		elif not data.has("arena") and data.phase != "end":
			room.message("已被捆住 · 仍能爬行" + ("破坏设施" if data.enemy else "完成任务"))
		room.sent = -1000
		room.last_gather = 0
	if data.phase != "end" and data.out and (spectator(room.me) or reason(room.me) != ""):
		crawl.allow_equipment(data.get("restore_round", []))
	if data.get("after_room", false) and data.out:
		crawl.settle(data.get("wolves_won", false) and not spectator(room.me))
	if data.out and not was_out:
		room.panel.hide()
		room.progress.hide()
	if data.out and not was_out:
		room.play_cuff()
	if prev == "verdict" and data.phase == "play" and not data.enemy and old_jobs >= 0:
		var difference = data.get("tasks_left", 0) - old_jobs
		if difference > 0:
			room.message("接手 %d 项任务，个人剩余 %d 项" % [difference, data.tasks_left])
		elif data.out and difference < 0:
			room.message("剩余 %d 项任务已转交给幸存队员" % -difference)
	if prev == "ready" and data.phase != "ready":
		target = -1
	if data.fault > 0 and old_fault != data.fault and not data.enemy and not power_blocked():
		target = data.fault
	if data.jobs and old_jobs != data.get("tasks_left", -1) and (data.enemy or data.fault < 0):
		target = data.jobs[0]
		ui.nav_due = 0
	var list = targets()
	if target not in list:
		target = list.front() if list else -1
	var playing = data.phase == "play"
	map.update(
		list if playing else [],
		data.fault if playing and not power_blocked() else -1,
		playing and not data.out and data.calls
	)
	room.stage.player.chat_active = not can_walk()
	disguise.sync(self)
	ui.refresh()


func leave(text):
	if not active:
		return
	room.viewer.reset_follow()
	home_view()
	if not data.has("arena"):
		_clear_panel()
		room.comforts.touch_next = 0
		room.comforts.throttle.clear()
	active = false
	post.reset()
	if data.has("arena"):
		arena.clear()
	disguise.clear(self)
	vent_wait = 0
	if room.typing:
		room.close_chat()
	if room.atlas.opened:
		room.atlas.close_view()
	ui.exit()
	map.clear()
	for row in old_buttons:
		row[0].position = row[1]
		row[0].size = row[2]
		row[0].scale = row[3]
		row[0].text = row[4]
	old_buttons.clear()
	for actor in room.actors.values():
		if is_instance_valid(actor):
			actor.modulate.a = 1.
			actor.show()
	room.stage.player.chat_active = false
	room.stage.player._release_controls()
	room.stage.player.wolf_walk_only = false
	if crawl.active:
		crawl.finish()
	room.exhausted_now = false
	room.nearby_chat = old_near
	room.actionbar.show()
	room.notice.position.y = 112. if ui.mobile else 105.
	room.notice.show()
	room.net.scope.clear()
	room.net.last_frame.clear()
	if room.host:
		room.net.lounge_cache.clear()
	room.sent = -1000
	room.last_gather = 0
	room.states[room.me] = room.snapshot()
	room.chat_until = 0
	room.message(text)
	room.update_hud(Time.get_ticks_msec())
	room.update_controls()
	data = {}
	target = -1
	was_walking = false


func remaining(field):
	if not active:
		return 0
	var n = data.get(field, 0)
	return ceili(maxi(0, n + received - Time.get_ticks_msec()) * .001)


func chat_allowed():
	if room.panel.visible or room.progress.visible:
		return false
	if data.has("arena") and arena.team(room.me) == 0:
		return false
	return (
		active
		and (data.get("after", false) or data.phase in ["play", "talk", "vote"])
		and not data.puzzle
		and not ui.asking
		and not ui.mask_menu
		and ui.vent_site < 0
	)


func map_allowed():
	return (
		active
		and data.phase in ["play", "talk", "vote"]
		and not room.typing
		and not data.puzzle
		and not ui.asking
		and not ui.mask_menu
		and ui.vent_site < 0
	)


func can_walk():
	if room.device.opened:
		return false
	if active and data.get("after", false):
		return (
			room.me not in data.withdrawn
			and not post.pending_exit
			and not room.typing
			and not room.leaving.visible
			and not room.panel.visible
			and not room.progress.visible
			and not post.panel_mode
		)
	if watched or room.panel.visible or room.progress.visible:
		return false
	if data.has("arena") and not arena.mobile_player():
		return false
	return data.phase == "play" and map_allowed() and not room.atlas.opened and not room.leaving.visible


func is_bound(id):
	return active and (id in data.public_out or data.marks.has(id) or (id == room.me and data.out))


func power_blocked():
	return active and data.out and not data.enemy and data.fault == 1


func targets():
	var list = []
	if not active or spectator(room.me):
		return list
	if data.enemy:
		list = data.jobs.duplicate() + ([2] if remote_power() else [1, 2])
	else:
		var skip_power = power_blocked()
		if data.fault > 0 and not skip_power:
			list.append(data.fault)
		for id in data.jobs:
			if skip_power and id == 1:
				continue
			if id not in list:
				list.append(id)
	if data.calls and not data.out:
		list.append(0)
	return list


func cycle():
	if data.has("arena"):
		return arena.cycle()
	var list = targets()
	if list:
		target = list[(list.find(target) + 1) % list.size()]
		ui.nav_due = 0
		next_update = 0


func clear_path(a, b, distance):
	return a.distance_squared_to(b) <= distance * distance and map._clear(a, b, map.obstacles)


const MEETING_VOICES = [
	"（愤怒的呜呜）",
	"（可怜的呜呜）",
	"（娇喘的呜呜）",
	"（色情的呜呜）",
	"（无力的呜呜）",
	"（可爱的呜呜）",
	"（语无伦次的呜呜）",
	"（委屈的呜呜）",
	"（委屈巴巴的呜呜）",
	"（气鼓鼓的呜呜）",
	"（气呼呼的呜呜）",
	"（急切的呜呜）",
	"（焦急的呜呜）",
	"（着急的呜呜）",
	"（慌乱的呜呜）",
	"（慌张的呜呜）",
	"（手忙脚乱的呜呜）",
	"（迫不及待的呜呜）",
	"（焦头烂额的呜呜）",
	"（迟疑的呜呜）",
	"（惊慌的呜呜）",
	"（惊讶的呜呜）",
	"（惊喜的呜呜）",
	"（错愕的呜呜）",
	"（震惊的呜呜）",
	"（诧异的呜呜）",
	"（不可思议的呜呜）",
	"（一头雾水的呜呜）",
	"（迷茫的呜呜）",
	"（茫然的呜呜）",
	"（困惑的呜呜）",
	"（纳闷的呜呜）",
	"（怀疑的呜呜）",
	"（疑惑的呜呜）",
	"（半信半疑的呜呜）",
	"（将信将疑的呜呜）",
	"（恼火的呜呜）",
	"（暴躁的呜呜）",
	"（气愤的呜呜）",
	"（激动的呜呜）",
	"（气急败坏的呜呜）",
	"（怒气冲冲的呜呜）",
	"（怒不可遏的呜呜）",
	"（忿忿不平的呜呜）",
	"（咬牙切齿的呜呜）",
	"（忍无可忍的呜呜）",
	"（恨铁不成钢的呜呜）",
	"（不服气的呜呜）",
	"（不甘心的呜呜）",
	"（不情愿的呜呜）",
	"（心有不甘的呜呜）",
	"（闷闷不乐的呜呜）",
	"（别扭的呜呜）",
	"（赌气的呜呜）",
	"（倔强的呜呜）",
	"（顽强的呜呜）",
	"（坚定的呜呜）",
	"（斩钉截铁的呜呜）",
	"（理直气壮的呜呜）",
	"（义正词严的呜呜）",
	"（据理力争的呜呜）",
	"（极力反驳的呜呜）",
	"（拼命解释的呜呜）",
	"（有口难言的呜呜）",
	"（可怜巴巴的呜呜）",
	"（泪汪汪的呜呜）",
	"（鼻音浓重的呜呜）",
	"（带着哭腔的呜呜）",
	"（哽咽的呜呜）",
	"（抽泣的呜呜）",
	"（呜咽的呜呜）",
	"（快要哭出来的呜呜）",
	"（伤心的呜呜）",
	"（难过的呜呜）",
	"（失落的呜呜）",
	"（沮丧的呜呜）",
	"（伤感的呜呜）",
	"（悲愤的呜呜）",
	"（悲壮的呜呜）",
	"（痛心疾首的呜呜）",
	"（心碎的呜呜）",
	"（万念俱灰的呜呜）",
	"（委屈求全的呜呜）",
	"（欲哭无泪的呜呜）",
	"（有气无力的呜呜）",
	"（虚弱的呜呜）",
	"（疲惫的呜呜）",
	"（精疲力尽的呜呜）",
	"（筋疲力尽的呜呜）",
	"（垂头丧气的呜呜）",
	"（自暴自弃的呜呜）",
	"（生无可恋的呜呜）",
	"（无奈的呜呜）",
	"（无语的呜呜）",
	"（绝望的呜呜）",
	"（心累的呜呜）",
	"（认命的呜呜）",
	"（放弃挣扎的呜呜）",
	"（自我安慰的呜呜）",
	"（哭笑不得的呜呜）",
	"（强颜欢笑的呜呜）",
	"（苦笑的呜呜）",
	"（尴尬的呜呜）",
	"（难为情的呜呜）",
	"（脸红的呜呜）",
	"（害羞的呜呜）",
	"（羞怯的呜呜）",
	"（羞恼的呜呜）",
	"（局促的呜呜）",
	"（不好意思的呜呜）",
	"（欲言又止的呜呜）",
	"（支支吾吾的呜呜）",
	"（吞吞吐吐的呜呜）",
	"（小心翼翼的呜呜）",
	"（紧张的呜呜）",
	"（忐忑不安的呜呜）",
	"（战战兢兢的呜呜）",
	"（怯生生的呜呜）",
	"（胆怯的呜呜）",
	"（瑟瑟发抖的呜呜）",
	"（兴奋的呜呜）",
	"（欢快的呜呜）",
	"（欢呼雀跃的呜呜）",
	"（喜出望外的呜呜）",
	"（开心的呜呜）",
	"（乐呵呵的呜呜）",
	"（美滋滋的呜呜）",
	"（兴高采烈的呜呜）",
	"（心满意足的呜呜）",
	"（得意的呜呜）",
	"（得意洋洋的呜呜）",
	"（沾沾自喜的呜呜）",
	"（骄傲的呜呜）",
	"（自信的呜呜）",
	"（满怀期待的呜呜）",
	"（充满希望的呜呜）",
	"（如释重负的呜呜）",
	"（松了口气的呜呜）",
	"（欣慰的呜呜）",
	"（感动的呜呜）",
	"（真诚的呜呜）",
	"（郑重的呜呜）",
	"（认真的呜呜）",
	"（严肃的呜呜）",
	"（一本正经的呜呜）",
	"（庄严的呜呜）",
	"（慷慨激昂的呜呜）",
	"（铿锵有力的呜呜）",
	"（俏皮的呜呜）",
	"（调皮的呜呜）",
	"（顽皮的呜呜）",
	"（淘气的呜呜）",
	"（娇气的呜呜）",
	"（娇滴滴的呜呜）",
	"（甜甜的呜呜）",
	"（软乎乎的呜呜）",
	"（奶声奶气的呜呜）",
	"（黏糊糊的呜呜）",
	"（软绵绵的呜呜）",
	"（温柔的呜呜）",
	"（乖巧的呜呜）",
	"（撒娇的呜呜）",
	"（撒娇卖萌的呜呜）",
	"（讨好的呜呜）",
	"（讨饶的呜呜）",
	"（恳求的呜呜）",
	"（哀求的呜呜）",
	"（求助的呜呜）",
	"（祈祷的呜呜）",
	"（满怀歉意的呜呜）",
	"（可怜兮兮的呜呜）",
	"（眼巴巴的呜呜）",
	"（水汪汪的呜呜）",
	"（楚楚可怜的呜呜）",
	"（温柔安慰的呜呜）",
	"（努力鼓劲的呜呜）",
	"（幸灾乐祸的呜呜）",
	"（看热闹的呜呜）",
	"（偷笑的呜呜）",
	"（憋笑的呜呜）",
	"（忍俊不禁的呜呜）",
	"（笑出了声的呜呜）",
	"（乐不可支的呜呜）",
	"（笑到岔气的呜呜）",
	"（笑嘻嘻的呜呜）",
	"（坏笑的呜呜）",
	"（狡黠的呜呜）",
	"（神秘兮兮的呜呜）",
	"（意味深长的呜呜）",
	"（耐人寻味的呜呜）",
	"（高深莫测的呜呜）",
	"（不怀好意的呜呜）",
	"（故作镇定的呜呜）",
	"（装傻的呜呜）",
	"（装作无辜的呜呜）",
	"（无辜的呜呜）",
	"（理不直气也壮的呜呜）",
	"（阴阳怪气的呜呜）",
	"（不以为然的呜呜）",
	"（漫不经心的呜呜）",
	"（无所谓的呜呜）",
	"（冷淡的呜呜）",
	"（冷静的呜呜）",
	"（淡定的呜呜）",
	"（迷迷糊糊的呜呜）",
	"（迷糊的呜呜）",
	"（呆呆的呜呜）",
	"（呆萌的呜呜）",
	"（呆若木鸡的呜呜）",
	"（慢吞吞的呜呜）",
	"（懒洋洋的呜呜）",
	"（懒散的呜呜）",
	"（困倦的呜呜）",
	"（昏昏欲睡的呜呜）",
	"（睡眼惺忪的呜呜）",
	"（刚睡醒的呜呜）",
	"（打着哈欠的呜呜）",
	"（如梦初醒的呜呜）",
	"（恍然大悟的呜呜）",
	"（若有所思的呜呜）",
	"（陷入沉思的呜呜）",
	"（绞尽脑汁的呜呜）",
	"（纠结的呜呜）",
	"（左右为难的呜呜）",
	"（犹豫不决的呜呜）",
	"（恍惚的呜呜）",
	"（反应慢半拍的呜呜）",
	"（不在状态的呜呜）",
	"（轻轻的呜呜）",
	"（轻柔的呜呜）",
	"（细小的呜呜）",
	"（小声的呜呜）",
	"（极小声的呜呜）",
	"（微弱的呜呜）",
	"（细声细气的呜呜）",
	"（悄悄的呜呜）",
	"（低沉的呜呜）",
	"（沙哑的呜呜）",
	"（嘶哑的呜呜）",
	"（闷闷的呜呜）",
	"（瓮声瓮气的呜呜）",
	"（含糊不清的呜呜）",
	"（含含糊糊的呜呜）",
	"（模糊不清的呜呜）",
	"（颤抖的呜呜）",
	"（哆哆嗦嗦的呜呜）",
	"（带着颤音的呜呜）",
	"（破音的呜呜）",
	"（走调的呜呜）",
	"（跑调的呜呜）",
	"（忽高忽低的呜呜）",
	"（忽大忽小的呜呜）",
	"（余音绕梁的呜呜）",
	"（逐渐变小的呜呜）",
	"（渐渐消失的呜呜）",
	"（响亮的呜呜）",
	"（嘹亮的呜呜）",
	"（震耳欲聋的呜呜）",
	"（歇斯底里的呜呜）",
	"（声嘶力竭的呜呜）",
	"（高亢的呜呜）",
	"（尖细的呜呜）",
	"（尖声的呜呜）",
	"（急促的呜呜）",
	"（飞快的呜呜）",
	"（连珠炮般的呜呜）",
	"（一连串急促的呜呜）",
	"（一口气不停的呜呜）",
	"（断断续续的呜呜）",
	"（一顿一顿的呜呜）",
	"（一字一顿的呜呜）",
	"（一板一眼的呜呜）",
	"（有节奏的呜呜）",
	"（抑扬顿挫的呜呜）",
	"（先快后慢的呜呜）",
	"（越来越快的呜呜）",
	"（绵长的呜呜）",
	"（拖长尾音的呜呜）",
	"（尾音上扬的呜呜）",
	"（拐了三个弯的呜呜）",
	"（转了好几个调的呜呜）",
	"（铿锵顿挫的呜呜）",
	"（拼命点头的呜呜）",
	"（疯狂摇头的呜呜）",
	"（睁大眼睛的呜呜）",
	"（鼓着脸颊的呜呜）",
	"（瞪圆眼睛的呜呜）",
	"（皱着眉头的呜呜）",
	"（扭过头的呜呜）",
	"（垂着脑袋的呜呜）",
	"（拼命眨眼的呜呜）",
	"（挤眉弄眼的呜呜）",
	"（跺着脚的呜呜）",
	"（急得跺脚的呜呜）",
	"（深吸一口气的呜呜）",
	"（边哭边笑的呜呜）",
	"（忍着喷嚏的呜呜）",
	"（打了个嗝的呜呜）",
	"（仿佛在唱歌的呜呜）",
	"（仿佛在念咒的呜呜）",
	"（仿佛在背书的呜呜）",
	"（像猫叫的呜呜）",
	"（像小狗哼唧的呜呜）",
	"（像蚊子叫的呜呜）",
	"（像汽笛的呜呜）",
	"（像闹钟的呜呜）",
	"（像在敲暗号的呜呜）",
	"（像在讲道理的呜呜）",
	"（像在催人快点的呜呜）",
	"（像在开辩论赛的呜呜）",
	"（试图插话的呜呜）",
	"（停不下来的呜呜）",
]
var voice_bag = []
var last_voice = ""


func meeting_voice():
	if voice_bag.is_empty():
		voice_bag = MEETING_VOICES.duplicate()
		voice_bag.shuffle()
		if voice_bag.back() == last_voice:
			voice_bag[-1] = voice_bag[0]
			voice_bag[0] = last_voice
	last_voice = voice_bag.pop_back()
	return last_voice


func council_rules36():
	return room.host or room.net.updated36.has(1)


func chat(id, line):
	if not room.host or (server.phase not in ["play", "vote", "talk"] and not post.enabled):
		return
	if server.contest and not arena.team(id):
		return
	if (id in server.bound or id in server.spectators) and not post.withdrawn.has(id):
		# Select once on the host. A speaker never gets to supply a substitute.
		line = (
			meeting_voice()
			if not server.contest and server.phase in ["talk", "vote"]
			else "呜".repeat(line.length())
		)
	var local = server.phase == "play"
	for j in server.roster + server.spectators:
		if j != id and id == server.concealed:
			continue
		if j != id and local:
			if not server.contest and not room.net.scope.in_front(room, j, id):
				continue
			if not server.contest and server.watching(id) and not server.close_to(j, id):
				continue
			if not room.near(id, j, 165.):
				continue
			if (
				not server.contest
				and not map.sees(
					room.position_of(j),
					room.position_of(id),
					SIGHT_OUTAGE if server.fault == 1 and j not in server.impostors else SIGHT_NORMAL
				)
			):
				continue
		if j == room.me:
			room.display_chat(id, line, local)
		else:
			room.send(j, ["said", id, line, local])


func act(op, x = 0):
	if not active:
		return
	if (
		op in ["use", "tap", "sab", "strike", "bind_ally", "report", "bell", "skill", "vent"]
		and room.stage.player.pleasure.lock_left > 0
	):
		room.message("恢复行动后再试")
		return
	if op in ["after_use", "use", "sab", "strike", "bind_ally", "report", "bell", "skill", "vent"]:
		room.states[room.me] = room.snapshot()
		if not room.host:
			room.net.sync()
	if room.host:
		server.command(room.me, epoch, op, x)
	else:
		room.send(1, ["shadow21", epoch, op, x])


func nearby_site():
	if spectator(room.me) or watched:
		return -1
	var at = room.stage.player.position
	if not data.enemy and data.fault > 0 and map.near(data.fault, at):
		return data.fault
	for index in targets():
		if map.near(index, at):
			return index
	return -1


const ALLY_RED = Color("ff5050")


func red_name(id):
	return (
		active
		and not data.has("arena")
		and data.get("enemy", false)
		and id in data.friends
		and data.phase in ["brief", "play", "talk", "vote", "tally", "verdict"]
	)


func focus(protect = false, ally_only = false):
	var at = room.stage.player.position
	var best = 0
	var forward = room.net.scope.forward(room.stage.player.marker.rotation)
	var dist = map.STEP * 2. if protect and data.get("job_name", "") == Council.DETECTIVE else 42.
	if data.out or (not protect and not data.enemy):
		return 0
	for id in room.states:
		if (
			id == room.me
			or not room.net.scope.permits(room, id)
			or (not protect and (id in data.friends) != ally_only)
			or is_bound(id)
		):
			continue
		var other = room.position_of(id)
		if data.phase == "play" and not data.has("arena") and not room.net.scope.facing(forward, other - at):
			continue
		if clear_path(at, other, dist):
			if best and is_equal_approx(at.distance_to(other), dist) and id > best:
				continue
			dist = at.distance_to(other)
			best = id
	return best


func seen(id):
	return room.actors.has(id) and room.actors[id].visible


func incident():
	if data.out:
		return 0
	for id in data.marks:
		if (
			seen(id)
			and room.states.has(id)
			and clear_path(room.stage.player.position, room.position_of(id), DISCOVERY)
		):
			return id
	return 0


func remote_power():
	return active and not data.has("arena") and data.enemy and (room.host or room.net.updated37.has(1))


func cut_power():
	if not remote_power() or data.phase != "play" or not can_walk():
		return
	if data.fault > 0:
		room.message("已有故障")
	elif remaining("sab"):
		room.message("破坏冷却中")
	else:
		act("sab", 1)


func meeting_map():
	if room.typing:
		room.close_chat()
	if map_allowed() and not room.leaving.visible:
		room.atlas.toggle()


func operate():
	if room.in_live_room() and room.panel.visible:
		return interact_guest()
	if data.get("after", false):
		return post.interact(self)
	if data.has("arena"):
		return arena.action()
	if not can_walk():
		return
	var i = nearby_site()
	if i < 0 and nearby_guest():
		interact_guest()
	elif i < 0:
		room.message("靠近标记后操作，点目标名称可切换导航")
	elif i == 1 and power_blocked():
		room.message("已出局，无法抢修电力")
	elif i == 0:
		if data.fault > 0:
			room.message("先处理故障才能召集会议")
		elif remaining("bell") > 0:
			room.message("紧急会议冷却中")
		else:
			act("bell")
	elif data.enemy and i in [1, 2]:
		if data.fault > 0:
			room.message("已有故障")
		elif remaining("sab") > 0:
			room.message("破坏冷却中")
		else:
			act("sab", i)
	else:
		act("use", i)


func skill():
	if (
		not can_walk()
		or data.out
		or not data.has("job_name")
		or data.get("skill_spent", false)
		or remaining("skill_left") > 0
	):
		return
	if data.job_name == Council.MASK:
		if not data.has("faces"):
			var dst = focus()
			if dst:
				act("skill", dst)
			else:
				room.message("旧版房主需要靠近队员才能伪装")
			return
		if data.faces.is_empty():
			return
		ui.mask_menu = true
		ui.refresh()
		next_update = 0
	elif data.job_name in Council.CLOSE_JOBS:
		var dst = focus(true)
		if dst:
			act("skill", dst)
		elif data.job_name == Council.DETECTIVE:
			room.message("请面向两格内的玩家查验")
		elif data.job_name == Council.SHERIFF:
			room.message("靠近并面向要制裁的玩家")
		else:
			room.message("靠近要保护的玩家再使用护结")


func choose_face(id = 0):
	if not ui.mask_menu:
		return
	ui.mask_menu = false
	ui.refresh()
	next_update = 0
	if id and id in data.get("faces", []) and can_walk() and not remaining("skill_left"):
		act("skill", id)


func strike():
	if data.has("arena"):
		return arena.secondary()
	if can_walk() and not data.out:
		if not data.enemy:
			if data.get("job_name", "") not in Council.CLOSE_JOBS:
				return
			skill()
			return
		var dst = focus()
		if dst and not remaining("strike"):
			act("strike", dst)
		else:
			room.message("需要靠近队员并等待冷却")


func bind_ally():
	if not can_walk() or data.has("arena") or not data.enemy or data.out or data.friends.size() < 2:
		return
	if not data.get("ally_key", false):
		room.message("请房主更新到 0.3.8 后再使用绑队友")
		return
	if remaining("strike"):
		return
	var dst = focus(false, true)
	if dst:
		act("bind_ally", dst)
	else:
		room.message("请靠近未出局的绑匪队友")


func report():
	if data.has("arena"):
		return arena.reload_mag()
	if can_walk() and incident():
		act("report", incident())


func vent_entry():
	if (
		not active
		or not data.get("compact", false)
		or data.phase != "play"
		or (not data.enemy and data.get("job_name", "") != Council.ENGINEER)
		or data.out
	):
		return -1
	return map.vent_near(room.stage.player.position)


func close_vent():
	if ui.vent_site < 0:
		return
	ui.vent_site = -1
	vent_wait = 0
	ui.refresh()
	next_update = 0


func open_vent():
	if ui.vent_site >= 0:
		close_vent()
		return
	if not can_walk() or vent_entry() < 0 or remaining("vent_left") > 0:
		return
	if room.stage.player.pleasure.lock_left > 0:
		room.message("恢复行动后再试")
		return
	room.stage.player._release_controls()
	room.stage.player.techniques.cancel_input()
	ui.vent_site = vent_entry()
	ui.refresh()
	next_update = 0


func use_vent(destination):
	if vent_wait or ui.vent_site < 0:
		return
	if (
		vent_entry() != ui.vent_site
		or destination not in map.vent_exits(ui.vent_site)
		or remaining("vent_left") > 0
	):
		close_vent()
		return
	vent_wait = Time.get_ticks_msec() + 2600
	for b in ui.vent_buttons.values():
		b.disabled = true
	act("vent", destination)


func arrive(destination):
	if (
		not active
		or not data.get("compact", false)
		or data.phase != "play"
		or (not data.enemy and data.get("job_name", "") != Council.ENGINEER)
		or data.out
	):
		return
	if not map.vent_position(destination).is_finite():
		return
	close_vent()
	map.land_vent(room, destination)
	ui.vent_transition()
	room.message("已到达 " + map.vent_name(destination))
	ui.nav_due = 0


func back():
	if not active:
		return
	if room.typing:
		room.close_chat()
	elif room.atlas.opened:
		room.atlas.close_view()
	elif room.viewer.opened and room.viewer.manual:
		room.viewer.back()
	elif watched:
		home_view()
	elif room.in_live_room() and room.progress.visible:
		if room.host:
			room.interrupt(room.me, "已取消")
		else:
			room.send(1, ["cancel"])
	elif room.in_live_room() and room.panel.visible:
		room.panel.hide()
	elif data.get("after", false):
		if room.progress.visible:
			if room.host:
				room.interrupt(room.me, "已取消")
			else:
				room.send(1, ["cancel"])
		elif room.panel.visible:
			room.panel.hide()
		elif post.panel_mode:
			post.close_board()
		else:
			room.ask_exit()
	elif ui.mask_menu:
		choose_face()
	elif ui.vent_site >= 0:
		close_vent()
	elif ui.asking:
		ui.asking = false
		ui.refresh()
	elif data.puzzle:
		act("cancel")
	elif data.phase == "ready":
		act("decline")
	elif room.host:
		ui.asking = true
		ui.refresh()
	else:
		room.ask_exit()


func may_view(id, automatic = false):
	if not active or data.phase not in ["play", "end"] or id == room.me or not room.states.has(id):
		return false
	if not room.actors.has(id) or not is_instance_valid(room.actors[id]):
		return false
	var actor = room.actors[id]
	if not actor.is_visible_in_tree() or actor.modulate.a <= .05:
		return false
	if data.has("arena"):
		return automatic and id == arena.watched and arena.team(room.me) == 0 and data.phase == "play"
	if data.get("hidden", 0) == id or not room.net.scope.permits(room, id):
		return false
	if room.host and (id == server.concealed or server.arriving.has(id)):
		return false
	if data.get("after", false) and (id in data.withdrawn or room.me in data.withdrawn):
		return false
	if automatic:
		return id == watched and visible_on_map(id) and data.phase == "play"
	var state = room.states[id]
	return data.phase == "end" or is_bound(id) or spectator(id) or bool(state[3])


func _over(c, point):
	return is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(point)


func inspect_at(point):
	if (
		not active
		or data.has("arena")
		or data.phase not in ["play", "end"]
		or room.device.opened
		or room.typing
		or room.leaving.visible
	):
		return false
	if (
		room.atlas.opened
		or room.panel.visible
		or room.wheel.visible
		or room.progress.visible
		or room.viewer.contains_point(point)
	):
		return false
	if data.puzzle or ui.asking or ui.mask_menu or ui.vent_site >= 0 or post.panel_mode:
		return false
	if _over(ui.shade, point) or _over(post.strip, point):
		return false
	if is_instance_valid(ui.bar) and ui.bar.is_visible_in_tree():
		for control in ui.bar.get_children():
			if control is Control and _over(control, point) and (control is BaseButton or control is Panel):
				return false
	var field = preload("res://factory/playfield.gd").rect(room.get_viewport().get_visible_rect().size)
	if not field.has_point(point):
		return false
	var found = 0
	var best = INF
	for id in room.actors:
		if not may_view(id):
			continue
		var actor = room.actors[id]
		var transform = actor.get_global_transform_with_canvas()
		var reach = maxf(22., 13. * absf(transform.get_scale().x))
		var dist = point.distance_squared_to(transform.origin)
		var tag = room.tags.get(id)
		var hit_tag = (
			is_instance_valid(tag)
			and tag.is_visible_in_tree()
			and Rect2(Vector2.ZERO, tag.size).has_point(
				tag.get_global_transform_with_canvas().affine_inverse() * point
			)
		)
		if (hit_tag or dist < reach * reach) and dist < best:
			found = id
			best = dist
	if not found:
		return false
	room.viewer.open_player(found)
	return room.viewer.opened


func guard(e):
	if e is InputEventAction and e.action == &"ui_cancel":
		return true
	if e is InputEventMouseButton:
		if room.atlas.opened and data.phase in ["talk", "vote"]:
			return false
		if ui.meeting.pointer(e):
			return false
		if room.typing:
			return false
		if room.viewer.contains_point(e.position):
			return false
		if e.button_index != MOUSE_BUTTON_LEFT:
			return true
		if e.pressed and inspect_at(e.position):
			return true
		if e.pressed and data.has("arena") and arena.aim(e.position):
			return true
		return false
	if not e is InputEventKey:
		return false
	if room.typing or room.leaving.visible:
		return false
	if room.atlas.opened and data.phase in ["talk", "vote"]:
		if e.pressed and not e.echo and e.keycode in [KEY_ESCAPE, KEY_M]:
			room.atlas.close_view()
		return true
	if e.keycode == KEY_T:
		return not chat_allowed()
	if e.keycode in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SHIFT]:
		return not can_walk()
	if not e.pressed or e.echo:
		return true
	if data.get("after", false):
		if e.keycode == KEY_ESCAPE:
			back()
		elif e.keycode == KEY_F:
			post.interact(self)
		elif e.keycode == KEY_F9:
			post.toggle_board(self, "remote")
		return true
	if room.in_live_room() and (room.panel.visible or room.progress.visible):
		if e.keycode == KEY_ESCAPE:
			back()
		elif not room.progress.visible and e.keycode in [KEY_F, KEY_H]:
			interact_guest()
		return true
	if e.keycode == KEY_ESCAPE:
		back()
	elif ui.mask_menu:
		if e.keycode == KEY_E:
			choose_face()
	elif e.keycode == KEY_C and global_view():
		next_view()
	elif e.keycode == KEY_R and watched:
		home_view()
	elif e.keycode == KEY_H and room.in_live_room():
		interact_guest()
	elif e.keycode == KEY_C:
		open_vent()
	elif ui.vent_site >= 0:
		return true
	elif e.keycode == KEY_M and map_allowed():
		room.atlas.toggle()
	elif e.keycode == KEY_X and remote_power():
		cut_power()
	elif e.keycode == KEY_TAB and can_walk():
		cycle()
	elif e.keycode == KEY_F or (data.has("arena") and e.keycode == KEY_SPACE):
		operate()
	elif e.keycode == KEY_Q:
		strike()
	elif e.keycode == KEY_G and not data.has("arena"):
		bind_ally()
	elif e.keycode == KEY_E and data.get("job_name", "") == Council.MASK:
		skill()
	elif e.keycode == KEY_R:
		report()
	return true


func tick(delta, now):
	if room.host:
		server.tick(now)
	if not active:
		return
	if ui.vent_site >= 0 and (ui.vent_site != vent_entry() or (vent_wait and now >= vent_wait)):
		close_vent()
		room.message("管道位置已变化，请重新选择")
	var walk = can_walk()
	var player = room.stage.player
	if was_walking and not walk:
		player._release_controls()
		player.techniques.cancel_input()
	player.chat_active = not walk
	was_walking = walk
	room.exhausted_now = false
	if player.escape.target:
		player.escape.cancel()
	if room.orig.backdrop.visible:
		room.orig._close()
	if crawl.active:
		crawl.tick(delta)
	if data.has("arena"):
		arena.tick(now)


func _sight():
	if not crawl.active:
		return
	if data.has("arena"):
		return arena.sight()
	var at = room.stage.player.position
	var hidden = data.get("hidden", 0)
	var forward = room.net.scope.forward(room.stage.player.marker.rotation)
	sight_radius = SIGHT_OUTAGE if data.fault == 1 and not data.enemy else ui.field_radius
	ui.update_sight_rim(at, forward, sight_radius)
	_follow_view()
	var observer = global_view()
	# Use the displayed position, not the last packet. Nameplates, aliases
	# and overhead messages are children of the actor and fade together.
	for id in room.actors:
		var actor = room.actors[id]
		if observer:
			actor.visible = visible_on_map(id)
			actor.modulate.a = 1.
			continue
		if room.host and (id == server.concealed or server.arriving.has(id)):
			actor.hide()
			continue
		var reach = (
			DISCOVERY
			if data.phase == "play" and (is_bound(id) or (room.host and id in server.bound))
			else sight_radius
		)
		var seen = (
			id != hidden
			and (data.phase != "play" or room.net.scope.facing(forward, actor.position - at))
			and (not data.get("after", false) or (id not in data.withdrawn and room.me not in data.withdrawn))
			and room.net.scope.permits(room, id)
			and map.sees(at, actor.position, reach)
		)
		actor.visible = seen
		if seen:
			actor.modulate.a = 1. - smoothstep(reach - 4., reach, at.distance_to(actor.position))
	if room.host and data.phase == "play" and not observer:
		data.marks = (
			room.net.scope.reports(room, room.me, room.net.scope.view(room, room.me)) if server.reports else {}
		)


func hud(now):
	if not active:
		return
	for btn in [room.toggle, room.self_open, room.info_ping, room.chatmode, room.atlas.entry]:
		btn.hide()
	room.chatkey.hide()
	if room.typing and data.out and data.phase == "play":
		room.chatbox.placeholder_text = "只能发呜声 · 字数保持一致"
	_sight()
	var focus = (arena.watched if data.has("arena") else watched) if data.phase == "play" else 0
	room.viewer.follow(focus)
	if room.viewer.opened and not may_view(room.viewer.target, not room.viewer.manual):
		room.viewer.close_view()
	_panel_hud(now)
	if now < next_update:
		return
	next_update = now + 65
	disguise.paint(self)
	ui.draw_hud(now)
