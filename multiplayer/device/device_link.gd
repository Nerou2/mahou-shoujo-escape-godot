extends RefCounted
# Local to this client. No reference to a multiplayer peer, save file, clipboard or log.
# The only outbound application frame is a fixed V4 relay heartbeat.
const RELAY = {3: "wss://ws.dungeon-lab.cn/", 4: "wss://trex.dungeon-lab.cn/v4"}
const SAFETY_PAGES = 3
const SCAN_MS = 90000
const MAX_FRAME = 32768
const LOST = "配对已断开，请检查网络或 App 后重新扫码。"
enum { IDLE, CONNECTING, SCAN, PAIRED }
var phase = IDLE
var version = 4
var acknowledged = 0
var connection
var local_id = ""
var peer_id = ""
var notice = ""
var deadline = 0
var last_packet = 0
var next_ping = 0
var missed = 0
var devices = {}
var last_status = 0


func accept_page(page):
	if phase != IDLE or page != acknowledged or page >= SAFETY_PAGES:
		return false
	acknowledged += 1
	return true


func start(ver):
	if phase != IDLE or acknowledged != SAFETY_PAGES or not RELAY.has(ver):
		return false
	acknowledged = 0
	version = ver
	notice = ""
	connection = WebSocketPeer.new()
	connection.inbound_buffer_size = MAX_FRAME * 2
	connection.outbound_buffer_size = 4096
	connection.max_queued_packets = 24
	# Explicit default CA and hostname verification. There is no URL field or fallback to ws.
	if connection.connect_to_url(RELAY[version], TLSOptions.client()) != OK:
		reset("无法连接官方服务，请检查网络和系统日期。")
		return false
	phase = CONNECTING
	last_packet = Time.get_ticks_msec()
	deadline = last_packet + 15000
	return true


func reset(why = ""):
	if connection != null:
		if connection.get_ready_state() == WebSocketPeer.STATE_OPEN:
			connection.close(1000)
		connection = null
	phase = IDLE
	acknowledged = 0
	local_id = ""
	peer_id = ""
	deadline = 0
	last_packet = 0
	next_ping = 0
	missed = 0
	devices.clear()
	last_status = 0
	notice = why


func _valid_id(s):
	if not s is String or s.length() < 1 or s.length() > 96:
		return false
	for i in s.length():
		var n = s.unicode_at(i)
		if not ((n >= 48 and n <= 57) or (n >= 65 and n <= 90) or (n >= 97 and n <= 122) or n == 45 or n == 95):
			return false
	return true


func qr_value():
	if phase != SCAN or not _valid_id(local_id):
		return ""
	if version == 3:
		return "https://www.dungeon-lab.com/app-download.php#DGLAB-SOCKET#" + RELAY[3] + local_id
	return "https://dungeon-lab.cn/s/?v=1&action=socket&url=" + (RELAY[4] + "/?tid=" + local_id).uri_encode()


func _hello(id, now):
	if phase != CONNECTING or not _valid_id(id):
		reset("配对码无效，请检查 App 版本后再试。")
		return
	local_id = id
	phase = SCAN
	deadline = now + SCAN_MS
	next_ping = now + 2000


func _joined(id):
	if phase == PAIRED and peer_id == id:
		return
	if phase != SCAN or not _valid_id(id) or id == local_id:
		reset("检测到重复或异常配对，连接已关闭。")
		return
	peer_id = id
	phase = PAIRED
	deadline = 0


func _v3(f, now):
	var kind = f.get("type")
	var cid = f.get("clientId", "")
	var tid = f.get("targetId", "")
	var content = f.get("message", "")
	if kind in ["break", "error"]:
		reset(LOST)
	elif kind == "bind":
		if phase == CONNECTING and tid == "":
			_hello(cid, now)
		elif cid == local_id and str(content) == "200":
			_joined(tid)
		else:
			reset("App 配对失败，请重新扫码。")
	elif kind == "msg" and phase == PAIRED and content is String and content.begins_with("strength-"):
		if not ((cid == local_id and tid == peer_id) or (cid == peer_id and tid == local_id)):
			return
		var values = content.substr(9).split("+")
		if values.size() != 4:
			return
		for n in values:
			if n.length() > 3 or not n.is_valid_int() or int(n) < 0 or int(n) > 200:
				return
		devices["v3"] = {"a": int(values[0]), "b": int(values[1]), "confirmed": -1}
		last_status = now


func _update_slot(d, now, create):
	if not d is Dictionary:
		return
	var slot = d.get("slotId")
	if not slot is String or slot.is_empty() or slot.length() > 96:
		return
	if create:
		if not d.get("type") in ["COYOTE_020", "COYOTE_030"]:
			devices.erase(slot)
			return
		if devices.size() >= 16:
			return
		devices[slot] = {"a": -1, "b": -1, "confirmed": -1}
	if not devices.has(slot):
		return
	var row = devices[slot]
	var props = d.get("props", {})
	var state = d.get("slotState", {})
	if props is Dictionary:
		for key in ["a", "b"]:
			var n = props.get("intensity" + key.to_upper())
			if (n is int or n is float) and n >= 0 and n <= 200:
				row[key] = int(n)
		if props.get("connectState") in ["connected", "disconnected"]:
			row.confirmed = int(props.connectState == "connected")
	if state is Dictionary and state.get("hasDevice") is bool:
		row.confirmed = int(state.hasDevice)
	if row.confirmed == 0:
		row.a = -1
		row.b = -1
	last_status = now


func _v4(f, now):
	var id = f.get("clientId", "")
	match f.get("type"):
		"hello":
			_hello(id, now)
		"client_attached":
			_joined(id)
		"client_disconnected", "error", "idle_timeout":
			reset(LOST)
		"pong":
			missed = 0
		"message":
			if phase != PAIRED or id != peer_id:
				return
			var d = f.get("data")
			if not d is Dictionary or d.get("t") != "ev":
				return
			var event = d.get("ev")
			if not event in ["devices.snapshot", "devices.patch", "slots.patch"]:
				return
			var rows = d.get(
				{"devices.snapshot": "devices", "devices.patch": "added", "slots.patch": "slots"}[event], []
			)
			if not rows is Array or rows.size() > 64:
				return
			if event == "devices.snapshot":
				devices.clear()
				last_status = now
			elif event == "devices.patch":
				var gone = d.get("removed", [])
				if gone is Array and gone.size() <= 64:
					for slot in gone:
						if slot is String:
							devices.erase(slot)
			for row in rows:
				_update_slot(row, now, event != "slots.patch")


func receive_frame(raw, now):
	if phase == IDLE or raw.size() > MAX_FRAME:
		return
	var parsed = JSON.new()
	if parsed.parse(raw.get_string_from_utf8()) != OK:
		return
	var f = parsed.data
	if not f is Dictionary or not f.get("type") is String:
		return
	last_packet = now
	if version == 3:
		_v3(f, now)
	else:
		_v4(f, now)


func expired(now):
	if phase == SCAN and now >= deadline:
		reset("二维码已过期，请重新阅读提示后连接。")
	elif phase == CONNECTING and now >= deadline:
		reset("连接超时，请检查网络、时间和 App 版本。")
	elif phase == PAIRED and version == 3 and now - last_packet > 135000:
		reset(LOST)
	elif phase in [SCAN, PAIRED] and version == 4 and now >= next_ping and missed >= 3:
		reset(LOST)
	return phase == IDLE


func poll(now):
	if phase == IDLE or expired(now) or connection == null:
		return
	connection.poll()
	var ready = connection.get_ready_state()
	if ready == WebSocketPeer.STATE_CONNECTING:
		return
	if ready != WebSocketPeer.STATE_OPEN:
		reset("连接失败，请检查网络和系统时间。" if phase == CONNECTING else LOST)
		return
	for i in mini(connection.get_available_packet_count(), 12):
		var packet = connection.get_packet()
		if connection.was_string_packet():
			receive_frame(packet, now)
		if phase == IDLE:
			return
	if version == 4 and phase in [SCAN, PAIRED] and now >= next_ping:
		if connection.send_text('{"type":"ping"}') != OK:
			reset(LOST)
			return
		missed += 1
		next_ping = now + 2000


func summary():
	if phase != PAIRED:
		return ""
	if devices.is_empty():
		return "App 未上报郊狼设备" if last_status else "等待 App 上报设备状态"
	var active = 0
	for row in devices.values():
		if row.confirmed == 1:
			active += 1
	if devices.size() > 1:
		return "郊狼设备 %d 台，已确认连接 %d 台" % [devices.size(), active]
	var d = devices.values()[0]
	if d.confirmed == 0:
		return "设备未连接，请检查 App 和蓝牙"
	var label = "设备已连接" if active else "设备连接请在 App 内确认"
	if d.a >= 0 and d.b >= 0:
		label += "    上次读数  A %d  /  B %d" % [d.a, d.b]
	return label
