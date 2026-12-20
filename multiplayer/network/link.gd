extends RefCounted
const PROTOCOL = "house-14"
const COLORS = ["ffda85", "78ddff", "fb94ae", "80e0ba", "bea3ff", "ffa877", "a8d57d", "d3dff5"]
const GRACE = 300000
var r
var profiles = {}
var rules = [8, true, 0]
const Wire = preload("res://multiplayer/network/motion.gd")
var scope = preload("res://multiplayer/network/wolf_scope.gd").new()
const Stream34 = preload("res://multiplayer/network/wire.gd")
var wolf_scores = {}
var updated41 = {}
var card_due = {}
var updated40 = {}
var updated39 = {}
var updated37 = {}
var updated36 = {}
var updated35 = {}
var efficient = {}
var modern = {}
var pending = []
var last_seen = {}
var first = {}
var saved = {}
var secrets = {}
var last_frame = {}
var reconnect = []
var key = ""
var identity = ""
var my_name = ""
var my_color = 0
var ping = -1
var last_reply = 0
var heartbeat = 0
var sent_bytes = 0
var sent_frames = 0
var seed_key = ""
var chat_time = {}
var extras = {}
var lounge_cache = {}


func _init(room):
	r = room


func default_name(id):
	return "性奴%d号" % id


func nickname(id):
	var name_ = profiles.get(id, ["", 0])[0]
	return default_name(id) if name_ == "" else name_


func name_error(id, candidate):
	for seat in range(1, 17):
		if seat != id and candidate == default_name(seat):
			return "这个编号留给对应的玩家，请换个昵称"
	for other in profiles:
		if other != id and nickname(other) == candidate:
			return "昵称已被使用，请换一个"
	return ""


func supports_rename():
	return r.host or updated40.has(1)


# A room nickname is a display label. Keep the original local profile for
# re-entry, including returning to the title screen after a disconnect.
var room_address = ""
var profile_slot = ""
var session_aliases = {}


func _slot(label):
	return (room_address + "|" + label).sha256_text().left(24)


func _local_profile(label):
	var slot = _slot(label)
	if session_aliases.has(slot):
		return session_aliases[slot]
	var path = "user://house6-" + slot
	if not FileAccess.file_exists(path + ".key") and FileAccess.file_exists(path + ".alias"):
		var original = FileAccess.get_file_as_string(path + ".alias")
		if (
			original.length() == 24
			and original.is_valid_hex_number(false)
			and FileAccess.file_exists("user://house6-" + original + ".key")
		):
			return original
	return slot


func _remember_label(display):
	my_name = "" if display == default_name(r.me) else display
	r.nickname_cache = my_name
	if r.host or not profile_slot:
		return
	var slot = _slot(my_name)
	session_aliases[slot] = profile_slot
	# Never replace a distinct profile that used this name on this device.
	var path = "user://house6-" + slot
	if slot == profile_slot or FileAccess.file_exists(path + ".key") or FileAccess.file_exists(path + ".alias"):
		return
	var ref = FileAccess.open(path + ".alias", FileAccess.WRITE)
	if ref:
		ref.store_string(profile_slot)


func request_rename(label):
	if not supports_rename():
		return "房主需更新到 0.3.16 才能改名"
	if r.host:
		_rename(r.me, label)
	elif not send(1, ["rename40", label]):
		return "发送失败，请检查连接"
	return ""


func _rename_failed(id, reason):
	if id == r.me:
		r.rename_error(reason)
	else:
		send(id, ["rename_error40", reason])


func _rename(id, label):
	if not r.host or not profiles.has(id) or (id != r.me and not updated40.has(id)):
		return
	if r.dungeon or r.in_shadow() or r.loading or r.at_table(id):
		_rename_failed(id, "请回到联机大厅后再改名")
		return
	if not label is String or label.length() > 10:
		_rename_failed(id, "昵称最多 10 个字")
		return
	var candidate = clean(label)
	if candidate == "":
		if not label.strip_edges().is_empty():
			_rename_failed(id, "请输入可见的昵称")
			return
		candidate = default_name(id)
	var old = nickname(id)
	var problem = name_error(id, candidate)
	if old == candidate:
		problem = "昵称没有变化"
	if problem:
		_rename_failed(id, problem)
		return
	_named(id, old, candidate)
	for peer in r.peers:
		if updated40.has(peer):
			send(peer, ["named40", id, old, candidate])
		else:
			send(peer, ["names", profiles])
			send(peer, ["note", r.rename_text(old, candidate)])


func _named(id, old, candidate):
	profiles[id][0] = candidate
	if id == r.me:
		_remember_label(candidate)
	r.renamed(id, old, candidate)


func tint(id):
	return Color(COLORS[profiles.get(id, ["", (int(id) - 1) % 8])[1]])


func clean(s):
	var out = ""
	for ch in s.strip_edges():
		var cp = ch.unicode_at(0)
		if (
			cp < 32
			or (cp >= 127 and cp <= 160)
			or (cp >= 8203 and cp <= 8207)
			or (cp >= 8232 and cp <= 8238)
			or (cp >= 8288 and cp <= 8297)
			or cp in [173, 1564, 12288, 65279]
		):
			continue
		out += ch
	return out.left(10).strip_edges()


func prepare(create, nick, hue, password, address, options):
	reset()
	my_name = clean(nick)
	my_color = clampi(hue, 0, 7)
	rules = options
	key = password.sha256_text()
	if create:
		profiles[1] = [my_name if my_name else default_name(1), my_color]
		return
	room_address = address
	profile_slot = _local_profile(my_name)
	var path = "user://house6-" + profile_slot + ".key"
	if FileAccess.file_exists(path):
		seed_key = FileAccess.get_file_as_string(path)
	if seed_key.length() != 64:
		seed_key = Crypto.new().generate_random_bytes(32).hex_encode()
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(seed_key)
	identity = seed_key.sha256_text()


func reset():
	scope.clear()
	for u in pending:
		u[0].stream_peer.disconnect_from_host()
	pending.clear()
	for d in [
		wolf_scores,
		card_due,
		updated41,
		updated40,
		updated39,
		updated37,
		updated36,
		updated35,
		efficient,
		modern,
		profiles,
		last_seen,
		first,
		saved,
		secrets,
		last_frame,
		chat_time,
		extras,
		lounge_cache
	]:
		d.clear()
	reconnect = []
	ping = -1
	last_reply = 0
	heartbeat = 0
	sent_bytes = 0
	sent_frames = 0
	key = ""
	identity = ""
	seed_key = ""
	room_address = ""
	profile_slot = ""


func write(a, buf):
	if buf.size() > 45000:
		return false
	if a.put_packet(buf) == OK:
		sent_bytes += buf.size() + 4
		sent_frames += 1
		return true
	return false


func _legacy_cloth(rows):
	var result = rows
	for i in rows.size():
		if r.gear.cloth_row(rows[i]):
			result = rows.duplicate(true)
			result[i][4] = 0
			break
	return result


func _legacy_view(msg):
	# Avoid modifying authoritative snapshots or a newer peer's cached frame.
	if msg[0] == "batch":
		var group = msg[1].duplicate()
		for who in group:
			var frame_ = group[who]
			if frame_.size() != 3 or not frame_[1] is Array:
				continue
			var rows = _legacy_cloth(frame_[1])
			if not is_same(rows, frame_[1]):
				group[who] = [frame_[0], rows, frame_[2]]
		return ["batch", group]
	if msg[0] == "restore" and msg[1].size() == 2:
		var state = msg[1][0].duplicate()
		state[4] = _legacy_cloth(state[4])
		return ["restore", [state, msg[1][1]]]
	if msg[0] == "finish" and msg.size() == 4 and msg[2] == "release" and r.gear.cloth_row(msg[3]):
		var legacy = msg.duplicate(true)
		legacy[3][4] = 0
		return legacy
	return msg


func send(id, msg):
	if not r.peers.has(id):
		return false
	return write(r.peers[id], _packet(id, msg))


func _packet(id, msg):
	if r.host and not updated35.has(id):
		msg = _legacy_view(msg)
	var buf = var_to_bytes(msg)
	if (
		r.host
		and efficient.has(id)
		and buf.size() >= 320
		and msg[0] in ["d14units", "d14team", "batch", "shadow21"]
	):
		buf = Stream34.pack(buf)
	return buf


func fail(s):
	if r.peers.has(1):
		r.peers[1].stream_peer.disconnect_from_host()
	r.peers.clear()
	r.waiting = false
	r.status.text = s


func deny(a, s):
	write(a, var_to_bytes(["no", s]))


func challenge(sock, now):
	if pending.size() >= 16:
		sock.disconnect_from_host()
		return
	sock.set_no_delay(true)
	var a = r.stream(sock)
	var nonce = Crypto.new().generate_random_bytes(18).hex_encode() + "-41-40-39-37-36-35-34-31-30"
	pending.append([a, now, nonce])
	write(a, var_to_bytes([PROTOCOL, nonce]))


func on_wait(msg):
	if msg.is_empty():
		return
	if msg[0] == "no" and msg.size() == 2 and msg[1] is String:
		fail(msg[1].left(45))
	elif msg[0] == PROTOCOL and msg.size() == 2 and msg[1] is String:
		var nonce = msg[1]
		var op = "login30" if nonce.ends_with("-30") else "login"
		if nonce.ends_with("-31-30"):
			modern[1] = true
			op = "login31"
			if nonce.ends_with("-34-31-30"):
				efficient[1] = true
				op = "login34"
				if nonce.ends_with("-35-34-31-30"):
					updated35[1] = true
					op = "login35"
					if nonce.ends_with("-36-35-34-31-30"):
						updated36[1] = true
						op = "login36"
						if nonce.ends_with("-37-36-35-34-31-30"):
							updated37[1] = true
							op = "login37"
							if nonce.ends_with("-39-37-36-35-34-31-30"):
								updated39[1] = true
								op = "login39"
								if nonce.ends_with("-40-39-37-36-35-34-31-30"):
									updated40[1] = true
									op = "login40"
									if nonce.ends_with("-41-40-39-37-36-35-34-31-30"):
										updated41[1] = true
										op = "login41"
		send(1, [op, (nonce + key).sha256_text(), my_name, my_color, identity])
	elif msg[0] == "restore" and msg.size() == 2 and msg[1] is Array:
		reconnect = msg[1]
	elif (
		msg[0] in ["ok5", "ok26"]
		and msg.size() in [5, 6]
		and msg[4] is int
		and msg[1] is int
		and msg[1] in range(2, 17)
		and msg[2] is Dictionary
		and msg[3] is Array
		and msg[3].size() == 5
	):
		# Lounge snapshots still match 0.3.1. New trap IDs, vault state and
		# enemy indexing require a fix2 peer when loading an active factory.
		if msg[0] == "ok5":
			if msg.size() != 5 or msg[4] != -1:
				fail("房主的副本版本较旧，请统一更新到 0.3.6。")
				return
		elif (
			msg.size() != 6
			or not msg[5] is bool
			or msg[4] not in preload("res://multiplayer/expedition/dungeon_loadout.gd").ALERTS
			or (msg[5] and msg[4] < 40)
		):
			fail("副本版本不匹配，请使用相同的联机版。")
			return
		if not msg[3][3] is int or msg[3][3] < 0 or msg[3][3] >= r.LEVELS.size() or not msg[3][4] is int:
			fail("地图版本不同，请使用联机版 0.3.6")
			return
		set_profiles(msg[2])
		rules = msg[3]
		r.coop_started = msg[4] >= 0
		if r.coop_started:
			r.coop_difficulty = msg[4]
			r.coop_hardcore = msg[5]
		r.enter(msg[1])
	else:
		fail("版本不一致，请使用相同的联机版。")


func _refresh_editor():
	if r.editing_name():
		r.quick_menu.refresh_name()


func set_profiles(d):
	var next = {}
	for id in d:
		var v = d[id]
		if id is int and id in range(1, 17) and v is Array and v.size() == 2 and v[0] is String and v[1] is int:
			next[id] = [clean(v[0]), clampi(v[1], 0, 7)]
	profiles = next
	_refresh_editor()


func login(a, m, nonce, now):
	if (
		not m is Array
		or m.size() != 5
		or (
			m[0]
			not in [
				"login",
				"login30",
				"login31",
				"login34",
				"login35",
				"login36",
				"login37",
				"login39",
				"login40",
				"login41"
			]
		)
		or not m[2] is String
		or not m[3] is int
		or not m[4] is String
		or m[4].length() != 64
	):
		return
	if rules[0] > 8 and m[0] == "login":
		deny(a, "大房间需要联机版 0.3.6，请先更新")
		return
	if m[1] != (nonce + key).sha256_text():
		deny(a, "房间密码不正确")
		return
	if r.dungeon and is_instance_valid(r.expedition) and (r.expedition.settled or r.expedition.returning):
		deny(a, "队伍正在结算，请等房主回房后再加入。")
		return
	var ticket = m[4]
	if ticket in secrets.values():
		var live = secrets.find_key(ticket)
		if now - last_seen.get(live, now) < 5000:
			deny(a, "此身份已在线，请更改昵称或稍后重试")
			return
		r.disconnect_id(live)
	var council = r.shadow.server if r.in_shadow() else null
	var returning = council != null and council.allow_ticket(ticket)
	if council and not returning:
		if not council.accepts_spectators():
			deny(a, "当前阶段无法加入，请稍后再试")
			return
		if m[0] not in ["login39", "login40", "login41"]:
			deny(a, "中途观战需要联机版 0.3.15，请先更新")
			return
		if council.roster.size() + council.spectators.size() >= rules[0]:
			deny(a, "房间已满，包含暂留的重连席位" if council.away else "房间已满，请稍后重试")
			return
	var held = r.cards.away if is_instance_valid(r.cards) and r.cards.mode else {}
	var reserved = r.cards.reserve_for(ticket) if held else 0
	if reserved and m[0] != "login41":
		deny(a, "回到牌桌需要更新到 0.3.17")
		return
	if r.peers.size() + 1 + (held.size() if not reserved else 0) >= rules[0]:
		deny(a, "房间已满，请稍后重试")
		return
	var back = saved.get(ticket, [])
	# A new spectator must never take the seat of a reconnecting participant.
	var id = council.tokens.find_key(ticket) if returning else reserved
	if (
		not id
		and back
		and not held.has(back[0])
		and not r.peers.has(back[0])
		and (not council or back[0] not in council.roster)
	):
		id = back[0]
	for j in range(2, 17):
		if not id and not held.has(j) and not r.peers.has(j) and (not council or j not in council.roster):
			id = j
	if not id or r.peers.has(id):
		deny(a, "暂无可用席位，请稍后再试")
		return
	var nickname_ = clean(m[2])
	if not nickname_:
		nickname_ = default_name(id)
	var problem = name_error(id, nickname_)
	if problem:
		deny(a, problem)
		return
	profiles[id] = [nickname_, clampi(m[3], 0, 7)]
	secrets[id] = ticket
	r.peers[id] = a
	if m[0] in ["login31", "login34", "login35", "login36", "login37", "login39", "login40", "login41"]:
		modern[id] = true
	if m[0] in ["login34", "login35", "login36", "login37", "login39", "login40", "login41"]:
		efficient[id] = true
	if m[0] in ["login35", "login36", "login37", "login39", "login40", "login41"]:
		updated35[id] = true
	if m[0] in ["login36", "login37", "login39", "login40", "login41"]:
		updated36[id] = true
	if m[0] in ["login37", "login39", "login40", "login41"]:
		updated37[id] = true
	if m[0] in ["login39", "login40", "login41"]:
		updated39[id] = true
	if m[0] in ["login40", "login41"]:
		updated40[id] = true
	if m[0] == "login41":
		updated41[id] = true
	first[id] = true
	last_seen[id] = now
	if back:
		send(id, ["restore", [back[2], back[3]]])
		if r.dungeon or r.in_shadow():
			lounge_cache[ticket] = [back[2], back[3]]
		saved.erase(ticket)
	if r.dungeon:
		send(id, ["ok26", id, profiles, rules, r.coop_difficulty, r.coop_hardcore])
	else:
		send(id, ["ok5", id, profiles, rules, -1])
	for j in r.peers:
		if j != id:
			send(j, ["names", profiles])
	r.player_joined(id)
	_refresh_editor()
	if council and id in council.spectators:
		r.room_note("【观战】" + nickname(id) + " 加入观战")
	else:
		r.room_note(nickname(id) + (" 已重连" if back or returning else " 加入房间"))


func store_lounge():
	for id in r.peers:
		if r.states.has(id) and secrets.has(id):
			lounge_cache[secrets[id]] = [r.states[id].duplicate(true), extras.get(id, [])]


func forget(id):
	if is_instance_valid(r.viewer):
		r.viewer.lens.forget(id)
	scope.forget(id)
	if r.host:
		var ticket = secrets.get(id, "")
		if ticket:
			var back = lounge_cache.get(ticket, [])
			if not r.dungeon and (not r.in_shadow() or r.shadow.server.phase == "ready") and r.states.has(id):
				back = [r.states[id].duplicate(true), extras.get(id, [])]
			if back:
				saved[ticket] = [id, Time.get_ticks_msec() + GRACE, back[0], back[1]]
				if saved.size() > 32:
					saved.erase(saved.keys()[0])
			lounge_cache.erase(ticket)
		for d in [
			updated41,
			updated40,
			updated39,
			updated37,
			updated36,
			updated35,
			efficient,
			modern,
			profiles,
			first,
			secrets,
			last_frame,
			extras,
			chat_time
		]:
			d.erase(id)
		for j in r.peers:
			if j != id:
				send(j, ["gone", id])
		_refresh_editor()
	last_seen.erase(id)


func poll(now):
	if r.host:
		if r.server.is_listening() and r.server.is_connection_available():
			challenge(r.server.take_connection(), now)
		for u in pending.duplicate():
			var a = u[0]
			a.stream_peer.poll()
			if now - u[1] > 9000 or a.stream_peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				pending.erase(u)
			elif a.get_available_packet_count() > 0:
				var buf = a.get_packet()
				pending.erase(u)
				if buf.size() < 1200:
					login(a, bytes_to_var(buf), u[2], now)
		for k in saved.keys():
			if saved[k][1] < now:
				saved.erase(k)
	elif not r.waiting and r.me and now >= heartbeat:
		heartbeat = now + 2000
		send(1, ["ping", now])
	for id in r.peers.keys():
		if not r.peers.has(id):
			continue
		var a = r.peers[id]
		var sock = a.stream_peer
		sock.poll()
		if (r.waiting and now - r.timer > 12000) or now - last_seen.get(id, now) > 16000:
			r.disconnect_id(id)
			if r.host and not r.loading:
				continue
			return
		if sock.get_status() == StreamPeerTCP.STATUS_CONNECTING:
			continue
		if sock.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			r.disconnect_id(id)
			continue
		if not last_seen.has(id):
			sock.set_no_delay(true)
			last_seen[id] = now
		for k in 24:
			if a.get_available_packet_count() < 1:
				break
			var buf = a.get_packet()
			if buf.size() > 45000:
				continue
			if r.waiting and preload("res://multiplayer/network/room_relay.gd").guest(r, a, buf):
				if not r.waiting:
					return
				continue
			if buf.size() > 0 and buf[0] in [Wire.TAG, Wire.TEAM, Wire.WEAR]:
				if r.waiting or not modern.has(id):
					continue
				if buf[0] == Wire.WEAR and not updated36.has(id):
					continue
				if buf[0] != Wire.TEAM and not r.dungeon:
					Wire.read(r, id, buf)
				elif (
					buf[0] == Wire.TEAM
					and r.dungeon
					and is_instance_valid(r.expedition)
					and not r.expedition.returning
				):
					Wire.read_team(r.expedition, id, buf)
				last_seen[id] = now
				continue
			if buf.size() > 0 and buf[0] == MAGIC and not r.waiting:
				if r.dungeon:
					continue
				last_seen[id] = now
				read_motion(id, buf)
				continue
			if buf.size() > 0 and buf[0] == Stream34.COMPRESSED:
				if r.host or id != 1 or not efficient.has(1) or r.waiting:
					continue
				buf = Stream34.unpack(buf)
				if buf.is_empty():
					continue
			var msg = bytes_to_var(buf)
			if not msg is Array or msg.is_empty():
				continue
			last_seen[id] = now
			if r.waiting:
				on_wait(msg)
			elif not handle(id, msg, now):
				r.receive(id, msg)
			if r.loading or not r.peers.has(id):
				return


func handle(id, msg, now):
	var op = msg[0]
	if op == "rename40":
		if r.host and msg.size() == 2:
			_rename(id, msg[1])
		return true
	if op == "named40":
		if (
			not r.host
			and id == 1
			and updated40.has(1)
			and msg.size() == 4
			and msg[1] is int
			and profiles.has(msg[1])
			and msg[2] is String
			and msg[3] is String
		):
			var display = clean(msg[3])
			if display and nickname(msg[1]) != display:
				_named(msg[1], clean(msg[2]), display)
		return true
	if op == "rename_error40":
		if not r.host and id == 1 and updated40.has(1) and msg.size() == 2 and msg[1] is String:
			r.rename_error(msg[1].left(40))
		return true
	if r.dungeon and op not in ["ping", "pong", "names", "gone"]:
		return false
	if r.host:
		if op == "ping" and msg.size() == 2 and msg[1] is int:
			send(id, ["pong", msg[1]])
		elif op == "state" and msg.size() == 2:
			var s = decode(id, msg[1])
			if s:
				r.accept_pos(id, s)
		elif op == "extra" and msg.size() == 2 and msg[1] is Array and var_to_bytes(msg[1]).size() < 4096:
			extras[id] = msg[1]
		else:
			return false
	else:
		if op == "scope31" and modern.has(1):
			scope.receive(r, msg)
		elif op == "pong" and msg.size() == 2 and msg[1] is int:
			last_reply = now
			ping = clampi(now - msg[1], 0, 9999)
		elif op == "names" and msg.size() == 2 and msg[1] is Dictionary:
			set_profiles(msg[1])
		elif op == "gone" and msg.size() == 2 and msg[1] is int and msg[1] != r.me:
			var j = msg[1]
			scope.forget(j)
			if is_instance_valid(r.viewer):
				r.viewer.lens.forget(j)
			# The host cleans up on disconnect. Observers only receive 'gone'.
			# Retire their field equipment, lock and tracking records before the
			# slot can be reused, even if the next player has the same mouth slot.
			if r.dungeon and is_instance_valid(r.expedition) and not r.expedition.returning:
				r.expedition.left(j)
			r.states.erase(j)
			r.down.erase(j)
			r.flashes.erase(j)
			r.awaiting_gear.erase(j)
			profiles.erase(j)
			_refresh_editor()
			r.bubbles.erase(j)
		elif op == "batch" and msg.size() == 2 and msg[1] is Dictionary:
			for j in msg[1]:
				if not j is int or j not in range(1, 17) or j == r.me:
					continue
				var s = decode(j, msg[1][j])
				if s:
					r.states[j] = s
					r.down[j] = s[8]
		else:
			return false
	return true


func compact(s):
	return PackedFloat32Array(
		[
			snappedf(s[0], .02),
			snappedf(s[1], .02),
			snappedf(s[2], .01),
			s[3],
			s[5],
			snappedf(s[6], .05),
			s[7],
			int(s[8]),
			s[9]
		]
	)


func frame(s):
	return [compact(s), s[4], s[10]]


func delta(id, s, wire = null):
	var v = frame(s)
	var prev = last_frame.get(id, [])
	last_frame[id] = v
	if not prev or (not is_same(v[1], prev[1]) and v[1] != prev[1]):
		return v
	if v[0][6] != prev[0][6] or (v[0][5] > 3276.75 and v[0][5] != prev[0][5]):
		return [v[0], null, v[2]]
	if not is_same(v[2], prev[2]) and v[2] != prev[2]:
		if wire != null and Wire.append_wear(wire, id, v[2], prev[2]):
			return [v[0]]
		return [v[0], null, v[2]]
	if v[0] != prev[0]:
		return [v[0]]
	return []


func decode(id, m):
	if not m is Array or m.size() not in [1, 3] or not m[0] is PackedFloat32Array or m[0].size() != 9:
		return []
	var v = m[0]
	for n in v:
		if not is_finite(n) or abs(n) > 4096:
			return []
	var prev = r.states.get(id, [])
	var full = m.size() == 3 and m[1] != null
	if not full and not prev:
		return []
	var gear = m[1] if full else prev[4]
	var wear = m[2] if m.size() == 3 else prev[10]
	if v[6] <= 0. or v[5] < 0 or v[5] > v[6] + .051 or v[8] < -1 or v[8] >= r.slots.size() or v[4] < 0 or v[4] > 3:
		return []
	var s = [v[0], v[1], v[2], int(v[3]), gear, int(v[4]), minf(v[5], v[6]), v[6], bool(v[7]), int(v[8]), wear]
	if m.size() == 3 and not r.valid_state(s):
		return []
	return s


const MAGIC = 249
const STRIDE = 13


func motion(buf, id, v):
	var b = buf.size()
	buf.resize(b + STRIDE)
	buf[b] = id
	buf.encode_s16(b + 1, roundi(v[0] * 8))
	buf.encode_s16(b + 3, roundi(v[1] * 8))
	buf.encode_s16(b + 5, roundi(wrapf(v[2], -PI, PI) * 8192))
	buf.encode_float(b + 7, v[5])
	buf[b + 11] = (int(v[3]) & 1) | ((int(v[4]) & 3) << 1) | ((int(v[7]) & 1) << 3)
	buf[b + 12] = int(v[8]) + 1


func read_motion(id, buf):
	if (buf.size() - 1) % STRIDE != 0 or buf.size() > STRIDE * 16 + 1 or (r.host and buf.size() != STRIDE + 1):
		return
	for b in range(1, buf.size(), STRIDE):
		var j = id if r.host else int(buf[b])
		if j == r.me or not r.states.has(j):
			continue
		var s = r.states[j].duplicate()
		var stam = buf.decode_float(b + 7)
		var f = buf[b + 11]
		var idx = int(buf[b + 12]) - 1
		if not is_finite(stam) or stam < 0 or stam > s[7] + .051 or idx >= r.slots.size():
			continue
		s[0] = buf.decode_s16(b + 1) / 8.
		s[1] = buf.decode_s16(b + 3) / 8.
		s[2] = buf.decode_s16(b + 5) / 8192.
		s[3] = f & 1
		s[5] = (f >> 1) & 3
		s[6] = minf(stam, s[7])
		s[8] = bool(f & 8)
		s[9] = idx
		if r.host:
			r.accept_pos(j, s)
		else:
			r.states[j] = s
			r.down[j] = s[8]


func sync():
	if not r.host:
		var previous = last_frame.get(r.me)
		var packed = PackedByteArray([Wire.TAG if modern.has(1) else MAGIC])
		var diff = delta(r.me, r.states[r.me], packed if updated36.has(1) else null)
		if diff.size() == 1:
			if modern.has(1):
				Wire.append(packed, r.me, diff[0], previous[0])
			else:
				motion(packed, r.me, diff[0])
			if not write(r.peers[1], packed):
				last_frame.erase(r.me)
		elif diff and not send(1, ["state", diff]):
			last_frame.erase(r.me)
		return
	if r.peers.is_empty():
		return
	var change = {}
	var legacy = PackedByteArray([MAGIC])
	var fast = PackedByteArray([Wire.TAG])
	var needs_legacy = modern.size() < r.peers.size()
	var single = 0
	var restricted = scope.filtering(r)
	var wear_buf = fast if not restricted and updated36.size() == r.peers.size() else null
	var parts = {}
	for j in r.states:
		var previous = last_frame.get(j)
		var d = delta(j, r.states[j], wear_buf)
		if d.size() == 1:
			if needs_legacy:
				motion(legacy, j, d[0])
			if modern:
				if restricted:
					var fragment = PackedByteArray()
					Wire.append(fragment, j, d[0], previous[0])
					parts[j] = fragment
				else:
					Wire.append(fast, j, d[0], previous[0])
			single = j if single == 0 else -1
		elif d:
			change[j] = d
	if not restricted and not change and not single and not first:
		return
	var shared = {}
	for id in r.peers:
		if restricted and modern.has(id):
			scope.send_view(self, id, change, parts)
			continue
		var batch = {}
		if first.has(id):
			for j in r.states:
				if j != id:
					batch[j] = last_frame[j]
			first.erase(id)
		else:
			if single and single != id and not write(r.peers[id], fast if modern.has(id) else legacy):
				first[id] = true
				continue
			if change and not change.has(id):
				# Only share a public batch when every field is identical. Reconnects
				# and per-player hidden views always take their private paths above.
				var flavor = int(efficient.has(id)) | int(updated35.has(id)) << 1
				if not shared.has(flavor):
					shared[flavor] = _packet(id, ["batch", change])
				if not write(r.peers[id], shared[flavor]):
					first[id] = true
				continue
			if change.size() > 1:
				batch = change.duplicate()
				batch.erase(id)
		if batch and not send(id, ["batch", batch]):
			first[id] = true
