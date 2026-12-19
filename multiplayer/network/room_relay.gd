extends RefCounted
# A game host dials out over a single Sakura TCP tunnel. Standby sockets
# become regular game connections after pairing, without a local listener.
var active = false
var ready = false
var online = false
var endpoint = ""
var ip = ""
var port = 0
var secret = PackedByteArray()
var waiting = []
var next_try = 0
var started = 0
var last_ok = 0
var retry = 0


static func normalize(text):
	return (
		text
		. strip_edges()
		. trim_prefix("tcp://")
		. replace("：", ":")
		. replace("。", ".")
		. replace("．", ".")
		. replace("－", "-")
		. trim_suffix("/")
	)


static func local_info(port_text):
	var found = []
	for value in IP.get_local_addresses():
		if not value.is_valid_ip_address() or ":" in value:
			continue
		if value.begins_with("192.168."):
			found.push_front(value)
		elif (
			value.begins_with("10.")
			or (value.begins_with("172.") and value.get_slice(".", 1).to_int() in range(16, 32))
		):
			found.append(value)
	if not found:
		return "本机监听 TCP " + port_text + "  ·  异地房主可选择电脑中转"
	var lines = []
	for v in found.slice(0, 2):
		lines.append(v + ":" + port_text)
	return "局域网  " + "  /  ".join(lines)


func stop():
	for row in waiting:
		row.peer.stream_peer.disconnect_from_host()
	waiting.clear()
	active = false
	ready = false
	online = false
	secret.clear()
	endpoint = ""
	next_try = 0
	retry = 0


static func pairing_key(code):
	return code.strip_edges().replace("-", "").replace(" ", "").to_upper()


static func validate(addr, code):
	var target = normalize(addr)
	var name_ = target.get_slice(":", 0).strip_edges()
	var n = target.get_slice(":", 1).strip_edges()
	if (
		not name_
		or target.count(":") != 1
		or not n.is_valid_int()
		or n.to_int() < 1
		or n.to_int() > 65535
		or "/" in name_
		or " " in name_
	):
		return "请填写樱花公网地址，格式为 域名:外网端口"
	var key = pairing_key(code)
	if key.length() != 12 or not key.is_valid_hex_number(false):
		return "请填写中转工具显示的 12 位配对码"
	return ""


func begin(room, addr, code):
	stop()
	var invalid = validate(addr, code)
	if invalid:
		room.status.text = invalid
		return
	var target = normalize(addr)
	ip = target.get_slice(":", 0).strip_edges()
	port = target.get_slice(":", 1).strip_edges().to_int()
	endpoint = ip + ":" + str(port)
	secret = pairing_key(code).to_ascii_buffer()
	active = true
	room.submit_btn.disabled = true
	room.relay_switch.disabled = true
	room.status.text = "正在连接电脑中转 …"
	started = Time.get_ticks_msec()
	last_ok = started


func problem(room, why):
	stop()
	room.host = false
	room.net.reset()
	if is_instance_valid(room.status):
		room.status.text = why
	if is_instance_valid(room.submit_btn):
		room.submit_btn.disabled = false
	if is_instance_valid(room.relay_more):
		room.relay_more.disabled = false
	if is_instance_valid(room.relay_switch):
		room.relay_switch.disabled = false


func _retry(now):
	retry = mini(6, retry + 1)
	next_try = now + mini(10000, 400 * retry * retry)


func _request(room, now):
	var sock = StreamPeerTCP.new()
	if sock.connect_to_host(ip, port) != OK:
		_retry(now)
		return
	waiting.append({"peer": room.stream(sock), "phase": 0, "at": now, "ping": now})
	next_try = now + 180


static func guest(room, peer, buf):
	if buf.size() < 6 or buf.size() > 120 or buf[0] not in [69, 82]:
		return false
	var line = buf.get_string_from_ascii()
	if line.begins_with("ROOM21 "):
		peer.put_packet("JOIN21".to_ascii_buffer())
		return true
	if line.begins_with("ERR21 "):
		room.net.fail("电脑中转已连接，房主还未上线或房间已满")
		return true
	return false


func tick(room, now):
	if not active:
		return
	if not ready and now - started > 13000:
		problem(room, "未连上中转。请核对樱花外网地址、TCP 隧道和电脑中转工具。")
		return
	for row in waiting.duplicate():
		var peer = row.peer
		var sock = peer.stream_peer
		sock.poll()
		if (
			sock.get_status() in [StreamPeerTCP.STATUS_NONE, StreamPeerTCP.STATUS_ERROR]
			or (row.phase < 2 and now - row.at > 8500)
		):
			sock.disconnect_from_host()
			waiting.erase(row)
			_retry(now)
			continue
		if sock.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			continue
		if row.phase == 2:
			if now >= row.ping:
				row.ping = now + 3000
				peer.put_packet("PING21".to_ascii_buffer())
			last_ok = now
		if peer.get_available_packet_count() <= 0:
			continue
		var packet = peer.get_packet()
		var line = packet.get_string_from_ascii() if packet.size() < 128 else ""
		if row.phase == 0 and line.begins_with("ROOM21 ") and line.length() == 39:
			sock.set_no_delay(true)
			var sign = Crypto.new().hmac_digest(
				HashingContext.HASH_SHA256, secret, line.substr(7).to_ascii_buffer()
			)
			peer.put_packet(("HOST21 " + sign.hex_encode()).to_ascii_buffer())
			row.phase = 1
		elif row.phase == 1 and line == "OK21":
			row.phase = 2
			last_ok = now
			row.ping = now + 3000
			retry = 0
			if not ready:
				ready = true
				online = true
				room.enter(1)
			elif not online:
				online = true
				room.message("已重新连上电脑中转")
		elif row.phase == 2 and line == "START21":
			waiting.erase(row)
			if room.me and not room.loading:
				room.net.challenge(sock, now)
			else:
				sock.disconnect_from_host()
		else:
			waiting.erase(row)
			sock.disconnect_from_host()
			var why = "地址不是房间中转，请检查樱花 TCP 隧道的本地端口。"
			if line == "ERR21 code":
				why = "电脑配对码不正确或已更换，请重新输入。"
			elif line == "ERR21 busy":
				why = "中转已被占用，请先关闭之前的房间。"
			if not ready:
				problem(room, why)
				return
			if line == "ERR21 code":
				room.saved = "电脑配对码已更换，请用新码重新建房。"
				room.exit_room()
				return
			_retry(now)
	if online and now - last_ok > 5800:
		online = false
		room.message("中转连接中断，正在自动重连")
	if now >= next_try and waiting.size() < (2 if ready else 1):
		_request(room, now)
