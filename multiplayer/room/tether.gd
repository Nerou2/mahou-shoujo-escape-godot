extends Node2D

# The host owns the links. Each follower moves its own character and all
# clients see the resulting motion in the existing room snapshots.
const Motion = preload("res://multiplayer/room/tether_motion.gd")
const Binding = preload("res://player/restraint.gd")
const UI = preload("res://multiplayer/room/room_menu.gd")
const OP = "lead23"
const MAX_SPAN = 160.
const REACH = 66.
const WIDTH = 548.
var room
# Each follower has a single parent. Only the root may manage the group.
var links = {}
var group_mask = 0
var relay_mask = 0
var expected = {}
var handoff = {}
var release_all
var lane = -1
var lane_count = 0
var capable = {}
var requests = {}
var motion = Motion.new()
var paths = {}
var opened = false
var shade
var card
var rows = []
var page = 0
var flip
var title
var hint
var empty
var names = []
var actions = []
var next_refresh = 0
var retry_at = 0
var drop_at = {}
var have_host = false
var expedition_mode = false
# The old follower checks its own collar before moving. Negotiate this
# per player, so a legacy observer never holds back an updated pair.
var arm_mode = 0
var neck = -1
var last_info = ""
var info_until = 0


func setup(source):
	room = source
	expedition_mode = room.dungeon
	neck = room.slots.find(&"neck")
	z_index = 5
	room.stage.player.lead_control = self
	get_viewport().size_changed.connect(_fit)
	capable[1] = true
	have_host = room.host
	if room.host:
		group_mask = 1
		if expedition_mode:
			arm_mode = 1
	else:
		room.send(1, [OP, "group27"])
		room.send(1, [OP, "ready"])
		if expedition_mode:
			room.send(1, [OP, "arms25", room.stage.coop_seed])


func _supports_arms(id):
	return id in range(1, 17) and (arm_mode & (1 << (id - 1))) != 0


func _publish_arms():
	for id in room.peers:
		if _supports_arms(id):
			room.send(id, [OP, "arms25", room.stage.coop_seed, arm_mode])
	next_refresh = 0


func _supports_group(id):
	return id in range(1, 17) and (group_mask & (1 << (id - 1))) != 0


func leader_of(id):
	return links.get(id, 0)


func following(id):
	return links.has(id)


func _below(edges, src, dst):
	var current = dst
	for step in 16:
		if not edges.has(current):
			return false
		current = edges[current]
		if current == src:
			return true
	return false


func _owns(id, dst):
	return not following(id) and _below(links, id, dst)


func follower_count(id):
	var total = 0
	for dst in links:
		if _below(links, id, dst):
			total += 1
	return total


func can_release(id):
	return not following(id) and links.find_key(id) != null


func button_title(default_text = "牵引玩家"):
	if following(room.me):
		return "跟随中"
	var n = follower_count(room.me)
	return "牵引 %d 人" % n if n else default_text


func other(id):
	if following(id):
		return links[id]
	var dst = links.find_key(id)
	return dst if dst != null else 0


func description():
	if following(room.me):
		return "跟随 " + room.nickname(links[room.me]) + " · 由领队松开"
	if can_release(room.me):
		return "继续选人、单独松开或全部松开"
	return "选择手臂受限的队友" if expedition_mode else "选择戴项圈且手臂受限的玩家"


func _actor(id):
	return room.stage.player if id == room.me else room.actors.get(id)


func _arms(id):
	if not room.states.has(id):
		return false
	if expedition_mode:
		for slot in room.states[id][4]:
			if (
				slot
				in [
					"wrist",
					"wrist_rope",
					"tape_together",
					"tape_left",
					"tape_right",
					"armbinder",
					"suit",
					"mid_forearm",
					"below_elbow",
					"palm",
					"fingers"
				]
			):
				return true
		return false
	if room.states[id][3]:
		return true
	# A forearm restraint can block manual untying even without a wrist cuff.
	var actor = _actor(id)
	return is_instance_valid(actor) and actor.body.arm_grade > 1


func _collar(id):
	if not room.states.has(id):
		return false
	if expedition_mode:
		return "neck" in room.states[id][4]
	for piece in room.states[id][4]:
		if piece[0] == neck and piece[1] == Binding.Kind.COLLAR:
			return true
	return false


# An escort is an automatic teardown, not a client-initiated release.
# Use the same host-accepted carry record as the factory custody checks.
func _escorted(id):
	if id == room.me:
		return room.stage.player.being_escorted
	if not room.host:
		return false
	var units = room.expedition.units
	for k in units.leases:
		var lease = units.leases[k]
		if lease[0] == id and lease[7] == units.ROLE_CARRY:
			return true
	return false


func _relay(id):
	return (relay_mask & (1 << (id - 1))) != 0


func _reason(src, dst, adding, chain = false):
	if room.at_table(src) or room.at_table(dst):
		return "打牌中无法牵引"
	if src == dst or not room.states.has(src) or not room.states.has(dst):
		return "玩家已离开"
	if room.loading or room.in_shadow():
		return "当前模式无法牵引"
	if expedition_mode:
		if room.states[src][8] or room.states[dst][8]:
			return "队友已撤离"
		if _escorted(src) or _escorted(dst):
			return "队友正被押送"
		if room.states[src][6] <= 0.:
			return "请先恢复体力"
	if not have_host:
		return "请房主更新联机版"
	if room.host and (not capable.has(src) or not capable.has(dst)):
		return "请对方更新联机版"
	if adding:
		if following(src) or following(dst) or (can_release(dst) and not chain):
			return "已在牵引中"
		if can_release(src) or chain:
			if not _supports_group(1):
				return "多人牵引需要房主更新"
			if not _supports_group(src) or not _supports_group(dst):
				return "多人牵引需要更新"
			for user in links:
				if (_below(links, src, user) or (chain and _below(links, dst, user))) and not _supports_group(user):
					return "请先松开旧版队友"
	if not following(src):
		if room.down_now(src):
			return "起身后才能牵引"
		if _arms(src):
			return "先解开自己的手臂"
	if not expedition_mode and not chain and not _relay(dst) and not _collar(dst):
		return "未佩戴项圈"
	if not _arms(dst):
		return "双手仍可自行解缚"
	if expedition_mode and not _collar(dst):
		if not _supports_arms(1):
			return "旧版房主仍需项圈"
		if not _supports_arms(src) or not _supports_arms(dst):
			return "旧版队友仍需项圈"
	if not expedition_mode and not room.allow_action(src, dst, "equip", []):
		return "当前房间规则限制"
	if adding and not room.near(src, dst, REACH):
		return "请靠近对方"
	return ""


# The room host registers an accepted interaction, then the recipient confirms
# the equipment change. Factory item use already has a host-verified receipt.
func expect_bind(src, dst):
	if not room.host or src == dst or not can_release(dst) or following(src):
		return
	if not room.near(src, dst, REACH) or not _supports_group(src) or not _supports_group(dst):
		return
	if expedition_mode:
		handoff[dst] = [src, Time.get_ticks_msec() + 1100]
	else:
		expected[dst] = [src, Time.get_ticks_msec() + 3500]


func bound_by(src):
	if expedition_mode or not can_release(room.me) or not _arms(room.me) or src == room.me:
		return
	if room.host:
		_confirm_bind(src, room.me)
	elif _supports_group(1):
		room.send(1, [OP, "bound27", src])


func _confirm_bind(src, dst):
	if not expected.has(dst) or expected[dst][0] != src:
		return
	if Time.get_ticks_msec() < expected[dst][1]:
		handoff[dst] = [src, Time.get_ticks_msec() + 1100]
	expected.erase(dst)


func _join_groups(now):
	if not expected.is_empty():
		for dst in expected.keys():
			if now >= expected[dst][1]:
				expected.erase(dst)
	if handoff.is_empty():
		return
	for dst in handoff.keys():
		if not handoff.has(dst):
			continue
		var src = handoff[dst][0]
		if now >= handoff[dst][1] or not can_release(dst):
			handoff.erase(dst)
			continue
		if not _arms(dst):
			continue
		handoff.erase(dst)
		if _reason(src, dst, true, true) != "" or _below(links, dst, src):
			continue
		var next = links.duplicate()
		next[dst] = src
		if not expedition_mode and not _collar(dst):
			relay_mask |= 1 << (dst - 1)
		_publish(next)


func _sync(id, why = ""):
	if _supports_group(id):
		room.send(id, [OP, "groups27", links, group_mask, why, relay_mask])
		return
	# Previous clients only understand non-overlapping leader -> follower pairs.
	# Old participants remain singletons. Old spectators see one line per group.
	var pairs = {}
	for dst in links:
		var leader = links[dst]
		if not following(leader) and not pairs.has(leader):
			pairs[leader] = dst
	room.send(id, [OP, "pairs", pairs, why])


func _broadcast(why = ""):
	for id in room.peers:
		if capable.has(id):
			_sync(id, why)


func _install(next, why = ""):
	var leader = leader_of(room.me)
	var old_count = follower_count(room.me)
	for dst in paths.keys():
		if next.get(dst) != links.get(dst):
			paths.erase(dst)
	for dst in drop_at.keys():
		if next.get(dst) != links.get(dst):
			drop_at.erase(dst)
	var retained = 0
	for dst in next:
		retained |= 1 << (dst - 1)
	relay_mask &= retained
	links = next
	var current = leader_of(room.me)
	var n = follower_count(room.me)
	if current != leader:
		motion.clear()
		if room.was_down:
			room.anchor[room.me] = room.stage.player.position
		if current:
			if opened:
				close_view()
			room.message("正在跟随 " + room.nickname(current) + " · 由领队松开，手臂恢复自由后自动结束")
		else:
			room.message(why if why else "牵引已松开")
	if current:
		# Stable order across clients and late arrivals, independent of packet order.
		lane = 0
		lane_count = 0
		for dst in links:
			if links[dst] != current:
				continue
			if dst < room.me:
				lane += 1
			lane_count += 1
	else:
		lane = -1
		lane_count = 0
	if room.host:
		for table in [expected, handoff]:
			for dst in table.keys():
				if not can_release(dst):
					table.erase(dst)
	if n != old_count and not current:
		if n == 0:
			if opened:
				close_view()
			room.message(why if why else "牵引已松开")
		elif opened and room.states.size() <= 2:
			close_view()
			room.message("正在牵引 1 人 · 再点牵引可管理")
		elif not opened:
			room.message("正在牵引 %d 人" % n)
		info_until = 0
	next_refresh = 0
	queue_redraw()


func _publish(next, why = ""):
	_install(next, why)
	_broadcast(why)


func reset_links():
	if opened:
		close_view()
	links.clear()
	relay_mask = 0
	expected.clear()
	handoff.clear()
	lane = -1
	lane_count = 0
	motion.clear()
	paths.clear()
	drop_at.clear()
	queue_redraw()


# Host-only state transitions remove one follower or a leader's entire group.
func _stop(id, why = ""):
	if not room.host or not other(id):
		return
	var next = links.duplicate()
	for dst in links:
		if dst == id or _below(links, id, dst):
			next.erase(dst)
	_publish(next, why)


func left(id):
	if not room.host:
		return
	capable.erase(id)
	requests.erase(id)
	for table in [expected, handoff]:
		for dst in table.keys():
			if dst == id or table[dst][0] == id:
				table.erase(dst)
	var changed = _supports_group(id)
	if changed:
		group_mask &= ~(1 << (id - 1))
	if expedition_mode and _supports_arms(id):
		arm_mode &= ~(1 << (id - 1))
		_publish_arms()
	if other(id):
		_stop(id, "对方离开了房间，牵引已松开")
	elif changed:
		_broadcast()


func _command(id, dst):
	if not room.host:
		return
	if dst == 0:
		# Older clients offer the same button to both participants. Only a
		# leader can end their own pair through a manual network request.
		if can_release(id):
			_stop(id)
		elif following(id) and id != room.me and Time.get_ticks_msec() >= requests.get(id, 0):
			requests[id] = Time.get_ticks_msec() + 800
			room.send(id, [OP, "denied", "只能由牵引方主动松开"])
		return
	var now = Time.get_ticks_msec()
	if now < requests.get(id, 0):
		return
	requests[id] = now + 110
	var reason = _reason(id, dst, true)
	if reason:
		if id == room.me:
			_feedback(reason)
		else:
			room.send(id, [OP, "denied", reason])
		return
	var next = links.duplicate()
	next[dst] = id
	_publish(next)


func receive(id, msg):
	if msg[0] != OP:
		return false
	if msg.size() < 2 or not msg[1] is String:
		return true
	if room.host:
		if id not in room.peers or id not in range(2, 17):
			return true
		if msg[1] == "group27" and msg.size() == 2 and not _supports_group(id):
			capable[id] = true
			group_mask |= 1 << (id - 1)
			_broadcast()
			next_refresh = 0
		elif msg[1] == "ready" and msg.size() == 2 and not capable.has(id):
			capable[id] = true
			_sync(id)
		elif (
			expedition_mode
			and msg[1] == "arms25"
			and msg.size() == 3
			and msg[2] is int
			and msg[2] == room.stage.coop_seed
		):
			if id in range(2, 17) and capable.has(id) and not _supports_arms(id):
				arm_mode |= 1 << (id - 1)
				_publish_arms()
		elif (
			not room.in_shadow()
			and msg[1] == "pick"
			and msg.size() == 3
			and msg[2] is int
			and msg[2] in range(0, 17)
		):
			_command(id, msg[2])
		elif (
			not room.in_shadow() and msg[1] == "drop27" and msg.size() == 3 and msg[2] is int and _owns(id, msg[2])
		):
			_stop(msg[2])
		elif not expedition_mode and msg[1] == "bound27" and msg.size() == 3 and msg[2] is int:
			_confirm_bind(msg[2], id)
	elif id == 1:
		if (
			msg[1] == "groups27"
			and msg.size() == 6
			and msg[5] is int
			and 0 <= msg[5]
			and msg[5] <= 65535
			and msg[2] is Dictionary
			and msg[2].size() <= 15
			and msg[3] is int
			and 1 <= msg[3]
			and msg[3] <= 65535
			and (msg[3] & 1)
		):
			for dst in msg[2]:
				var src = msg[2][dst]
				if (
					not dst is int
					or dst not in range(1, 17)
					or not src is int
					or src not in range(1, 17)
					or _below(msg[2], dst, dst)
				):
					return true
			group_mask = msg[3]
			relay_mask = msg[5]
			have_host = true
			_install(msg[2], msg[4].left(54) if msg[4] is String else "")
		elif (
			not group_mask
			and msg[1] == "pairs"
			and msg.size() in [3, 4]
			and msg[2] is Dictionary
			and msg[2].size() <= 4
		):
			var used = {}
			var converted = {}
			for src in msg[2]:
				for user in [src, msg[2][src]]:
					if not user is int or user not in range(1, 17) or used.has(user):
						return true
					used[user] = true
				converted[msg[2][src]] = src
			have_host = true
			_install(converted, msg[3].left(54) if msg.size() == 4 and msg[3] is String else "")
		elif (
			expedition_mode
			and msg[1] == "arms25"
			and msg.size() == 4
			and msg[2] is int
			and msg[2] == room.stage.coop_seed
		):
			if msg[3] is int and msg[3] > 0 and msg[3] <= 65535 and (msg[3] & 1):
				arm_mode = msg[3]
				next_refresh = 0
		elif msg[1] == "denied" and msg.size() == 3 and msg[2] is String:
			_feedback(msg[2].left(54))
	return true


func release(dst = 0):
	if not can_release(room.me):
		return
	if dst and not _owns(room.me, dst):
		return
	if dst and _supports_group(1):
		if room.host:
			_stop(dst)
		else:
			room.send(1, [OP, "drop27", dst])
	elif room.host:
		_command(room.me, 0)
	else:
		room.send(1, [OP, "pick", 0])


func _select(row):
	if not opened or row.disabled:
		return
	var id = row.get_meta("player_id", 0)
	# A network update between paint and button-up must not invert an action.
	if row.get_meta("held", false) != _owns(room.me, id):
		next_refresh = 0
		return
	if _owns(room.me, id):
		release(id)
		return
	var reason = _reason(room.me, id, true)
	if reason:
		_feedback(reason)
		return
	if room.host:
		_command(room.me, id)
	elif Time.get_ticks_msec() >= retry_at:
		retry_at = Time.get_ticks_msec() + 140
		room.send(1, [OP, "pick", id])


func _feedback(s):
	if not opened:
		room.message(s)
		return
	last_info = s
	info_until = Time.get_ticks_msec() + 1900
	next_refresh = 0


func tick(now):
	if room.in_shadow():
		return
	if expedition_mode and (room.stage.coop_at_exit or room.stage.player.being_escorted):
		if opened:
			close_view()
	if opened and now >= next_refresh:
		_refresh(now)
	if not links:
		return
	if room.host:
		_join_groups(now)
		var next = null
		var why = ""
		for dst in links:
			var src = links[dst]
			var problem = _reason(src, dst, false)
			if not problem:
				if room.position_of(src).distance_to(room.position_of(dst)) > MAX_SPAN:
					if not drop_at.has(dst):
						drop_at[dst] = now + 450
					elif now >= drop_at[dst]:
						problem = "距离过远"
				else:
					drop_at.erase(dst)
			if problem:
				if next == null:
					next = links.duplicate()
				next.erase(dst)
				# A free intermediate player may resume leading. A bound intermediate
				# cannot retain or operate a group after its incoming line is removed.
				if _arms(dst):
					for child in links:
						if _below(links, dst, child):
							next.erase(child)
				why = "牵引已松开 · " + problem
		if next != null:
			_publish(next, why)
	queue_redraw()


func pull(player, delta):
	if not links or not room.me or room.loading or room.in_shadow():
		return
	if expedition_mode and (room.stage.coop_at_exit or player.being_escorted or player.seat):
		return
	var src = leader_of(room.me)
	if not src or not room.states.has(src):
		return
	if not expedition_mode and not _relay(room.me) and not player.body.is_worn(&"neck"):
		return
	if player.body.arm_grade <= 1 and not player.body.hands_bound and not player.body.is_worn(&"wrist"):
		return
	var actor = _actor(src)
	if not is_instance_valid(actor) or player.global_position.distance_to(actor.global_position) > MAX_SPAN:
		return
	motion.follow(player, actor.global_position, delta, lane, lane_count, actor.marker.global_rotation)
	if room.was_down:
		room.anchor[room.me] = player.position


# Downed players keep their position lock except while actually towed.
func accept_drag(id, at):
	var src = leader_of(id)
	if not src or not room.states.has(src):
		return
	if at.distance_to(room.position_of(src)) <= MAX_SPAN and at.distance_to(room.anchor[id]) <= 88.:
		room.anchor[id] = at


func _draw():
	if not links or not is_instance_valid(room.stage) or room.in_shadow() or room.loading:
		return
	for dst in links:
		var src = links[dst]
		var a = _actor(src)
		var b = _actor(dst)
		if not is_instance_valid(a) or not is_instance_valid(b) or not a.visible or not b.visible:
			continue
		var end = a.global_position
		var start = b.global_position
		var distance = start.distance_to(end)
		if distance > MAX_SPAN or distance < 3.:
			continue
		var collar = start + Vector2.UP.rotated(b.marker.global_rotation) * 3.
		var reel = end.move_toward(start, 4.)
		# Upright pixel sprites face sideways on screen. Keep the endpoints at
		# the neckline and hand instead of laying the line across both faces.
		if b.marker.pixel_mode and b.posture == 0:
			collar = start + Vector2(clampf(collar.x - start.x, -2.3, 2.3), 2.55)
		if a.marker.pixel_mode and a.posture == 0:
			reel = end + Vector2(reel.x - end.x, 3.25 + clampf(reel.y - end.y, -1., 1.))
		var rope = PackedVector2Array([to_local(collar)])
		if dst == room.me and motion.trail.size() > 2:
			for i in range(1, motion.trail.size() - 1):
				rope.append(to_local(motion.trail[i]))
		elif room.near(src, dst, MAX_SPAN):
			paths[dst] = [end]
		else:
			var history = paths.get(dst, [])
			if not history or end.distance_to(history.back()) >= 4.:
				history.append(end)
			while history.size() > 26 or (history and start.distance_to(history.front()) < 6.):
				history.pop_front()
			paths[dst] = history
			for point in history:
				rope.append(to_local(point))
		if rope.size() == 1:
			var slack = clampf(1. - distance / Motion.SLACK, 0., 1.)
			rope.append(to_local(collar.lerp(reel, .5) + (reel - collar).orthogonal().normalized() * 2.8 * slack))
		rope.append(to_local(reel))
		draw_polyline(rope, Color("302822"), 1.9, true)
		draw_polyline(rope, Color("e5bc80"), .85, true)
		draw_circle(rope[0], 1.4, Color("efe2ba"), false, .65, true)


func open_menu():
	if opened or following(room.me) or room.in_shadow() or room.loading:
		return
	if expedition_mode and (room.stage.coop_at_exit or room.stage.player.being_escorted):
		return
	if not is_instance_valid(card):
		_build()
	opened = true
	page = 0
	room.stage.player._release_controls()
	room.stage.player.techniques.cancel_input()
	room.stage.player.chat_active = true
	shade.move_to_front()
	shade.show()
	info_until = 0
	_refresh(Time.get_ticks_msec())


func close_view():
	if not opened:
		return
	opened = false
	shade.hide()
	if is_instance_valid(room.stage) and not room.typing:
		room.stage.player.chat_active = false
		room.stage.player._release_controls()


func _build():
	shade = ColorRect.new()
	room.layer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("070d1970")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(_outside)
	card = Panel.new()
	shade.add_child(card)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", UI.style("141e30", "7289a8", 1, 12))
	title = room.widget(card, Label.new(), 24, 10, 294, 48, "牵引玩家", 24, "ffdfaa")
	release_all = room.button(card, WIDTH - 211, 14, 131, 42, "全部松开", release)
	room.paint_button(release_all, false)
	room.paint_button(room.button(card, WIDTH - 70, 14, 48, 42, "×", close_view), false)
	hint = room.widget(card, Label.new(), 24, 62, WIDTH - 48, 38, "", 17, "adbfda")
	empty = room.widget(card, Label.new(), 24, 108, WIDTH - 48, 54, "暂时没有其他玩家", 19, "b6c5de")
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flip = room.button(card, 20, 110 + 62 * 7, WIDTH - 40, 42, "", _next_page)
	room.paint_button(flip, false)
	for i in 7:
		var row = room.widget(card, Button.new(), 20, 110 + 62 * i, WIDTH - 40, 54)
		row.pressed.connect(_select.bind(row))
		for key in ["normal", "hover", "pressed", "disabled"]:
			var tint = {"normal": "253e52", "hover": "34526a", "pressed": "1b3142", "disabled": "1d293e"}[key]
			row.add_theme_stylebox_override(key, UI.style(tint, "49736f" if key != "disabled" else "2d3c55", 1, 8))
		var who = room.widget(row, Label.new(), 15, 0, 255, 54, "", 18, "eef4ff")
		who.clip_text = true
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var text = room.widget(row, Label.new(), 267, 0, 225, 54, "", 17, MINT)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rows.append(row)
		names.append(who)
		actions.append(text)


const MINT = "8ce0ce"


func _outside(e):
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		shade.accept_event()
		close_view()


func _fit():
	if not opened:
		return
	var screen = get_viewport().get_visible_rect().size
	var portable = room.expedition.mobile if expedition_mode else room.quick_menu.mobile
	var zoom = minf(1.3 if portable else 1.08, minf((screen.x - 32.) / WIDTH, (screen.y - 32.) / card.size.y))
	card.scale = Vector2.ONE * zoom
	card.position = ((screen - card.size * zoom) * .5).round()


func _next_page():
	page = (page + 1) % maxi(1, ceili((room.states.size() - 1) / 7.))
	_refresh(Time.get_ticks_msec())


func _refresh(now):
	next_refresh = now + 160
	var users = room.states.keys()
	users.erase(room.me)
	users.sort()
	var guidance = "靠近戴项圈且手臂受限的玩家，点名字直接牵引。"
	if expedition_mode:
		guidance = "靠近手臂受限的队友，点名字牵引，无需项圈。"
		if have_host and not _supports_arms(1):
			guidance = "房主使用旧版，牵引仍需项圈。"
	var n = follower_count(room.me)
	title.text = "牵引玩家 · %d 人" % n if n else "牵引玩家"
	release_all.visible = n > 1
	if n:
		guidance = "点名字继续牵引。松开一组时，后面的人也会松开。"
	hint.text = last_info if now < info_until else guidance
	hint.add_theme_color_override("font_color", Color("ffb1a5" if now < info_until else "b6cbe9"))
	empty.visible = users.is_empty()
	var pages = maxi(1, ceili(users.size() / 7.))
	page = mini(page, pages - 1)
	flip.visible = pages > 1
	flip.text = "下一页    %d / %d" % [page + 1, pages]
	users = users.slice(page * 7, page * 7 + 7)
	for i in rows.size():
		var b = rows[i]
		b.visible = i < users.size()
		if not b.visible:
			b.set_meta("player_id", 0)
			b.disabled = true
			continue
		var id = users[i]
		b.set_meta("player_id", id)
		var held = _owns(room.me, id)
		b.set_meta("held", held)
		var reason = "" if held else _reason(room.me, id, true)
		b.disabled = not reason.is_empty()
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
		names[i].text = room.nickname(id)
		names[i].add_theme_color_override("font_color", room.player_color(id))
		var label = "松开这组" if held and links.find_key(id) != null else "松开"
		if held and leader_of(id) != room.me:
			label = "经 P%d · " % leader_of(id) + label
		actions[i].text = reason if reason else (label if held else "牵引  ›")
		actions[i].add_theme_color_override(
			"font_color", Color("aabbce" if reason else ("ffcc92" if held else MINT))
		)
	card.size = Vector2(WIDTH, 124 + (7 * 62 + 46 if pages > 1 else maxi(1, users.size()) * 62))
	_fit()
