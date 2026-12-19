extends RefCounted

const NAMES = {
	"mouth": "嘴部",
	"wrist": "手腕",
	"wrist_rope": "腕绳",
	"tape_together": "双手胶带",
	"tape_left": "左手胶带",
	"tape_right": "右手胶带",
	"palm": "手掌",
	"fingers": "手指",
	"eyes": "眼罩",
	"neck": "颈部",
	"suit": "全身衣",
	"armbinder": "单手套",
	"armbinder_upper_band": "大臂加固带",
	"armbinder_wrist_band": "腕部加固带",
	"shoulder_left": "左肩",
	"shoulder_right": "右肩",
	"rope_shoulder_left": "左肩绳",
	"rope_shoulder_right": "右肩绳",
	"mid_upper_arm": "大臂",
	"above_elbow": "肘上",
	"below_elbow": "肘下",
	"mid_forearm": "小臂",
	"thigh_root": "腿根",
	"mid_thigh": "大腿",
	"above_knee": "膝上",
	"below_knee": "膝下",
	"mid_calf": "小腿",
	"ankle": "脚踝",
	"sole": "脚掌",
	"toes": "脚趾",
	"footwear": "鞋履",
	"nipples": "胸部",
	"nipples_outer": "胸部外层",
	"anus": "后庭",
	"anus_inner": "后庭内",
	"vagina_outer": "股间",
	"vagina_inner": "股间内",
	"egg_1": "跳蛋 1",
	"egg_2": "跳蛋 2",
	"egg_3": "跳蛋 3"
}
const HANDS = [
	"wrist", "wrist_rope", "palm", "fingers", "armbinder", "suit", "tape_left", "tape_right", "tape_together"
]
const MOUTH = 1
const MANUAL = 2
const RECOVERY = 6500
const NUDGE = .05
const COUNT = 12
const SIZE = Vector2(538, 431)
const REPLIES = [
	"已解除",
	"有锁，请先开锁。若未显示锁，请房主和队友更新至 0.3.6。",
	"先解除覆盖它的外层装备。",
	"队友已离开、已撤离或隔着障碍物。",
	"装备已变化，请重新选择。",
	"队友正被押送或正在操作这件装备。",
	"请先恢复体力、结束当前动作，并确保嘴部自由。",
	"该道具需要按原版规则解除。",
	"已帮助松动，口部帮助冷却 6.5 秒。",
	"已帮助解开，口部帮助冷却 6.5 秒。",
	"口部帮助还在冷却。",
	"先开同组肩带或加固带的锁，再拆下装备。"
]

var locks = {}
var rescue = preload("res://multiplayer/expedition/expedition_locks.gd").new()
var room
var opened = false
var shade
var panel
var header
var detail
var notice
var page_label
var cells = []
var previous
var following
var prev_person
var next_person
var people = []
var selected = 0
var visible_parts = []
var page = 0
var refresh_at = 0
var wake_buttons = 0
var last_mode = 0
var next_click = 0
var throttle = {}
var recovery = {}
var local_until = 0
var await_reply = 0
var pending = {}
var serial = 0
var received = 0


# Send the real slot only once for equipment covering several points.
static func parts(body) -> Array:
	var found = []
	if not is_instance_valid(body):
		return found
	for slot in body._worn:
		var item = body._worn[slot]
		if not item or str(slot) not in NAMES:
			continue
		if item.gear and not item.gear.covered.is_empty() and item.gear.covered[0] != slot:
			continue
		if item.kind == body.Binding.Kind.GARTER:
			continue
		found.append(str(slot))
	return found


static func mode(player) -> int:
	if not is_instance_valid(player) or not is_instance_valid(player.body):
		return 0
	if (
		player.stamina <= 0.
		or player.exhausted
		or player.busy_for_spell()
		or player.qte_interrupt_left > 0.
		or player.being_escorted
	):
		return 0
	var body = player.body
	if body.is_worn(&"mouth"):
		return 0
	if body.hands_bound or body.hand_capacity < 2:
		return MOUTH
	for slot in HANDS:
		if body.is_worn(StringName(slot)):
			return MOUTH
	return MANUAL


static func _state_mode(state):
	if not state[3] or "mouth" in state[4] or state[6] <= 0 or state[8]:
		return 0
	for key in HANDS:
		if key in state[4]:
			return MOUTH
	return state[3]


func _identity(src):
	return "host" if src == room.me else room.net.secrets.get(src, str(src))


func _cooldown(now):
	if mode(room.stage.player) != MOUTH:
		return 0
	return maxi(0, local_until - now)


func _hint(now):
	var hint_mode = mode(room.stage.player)
	var remaining = _cooldown(now)
	if hint_mode == MOUTH:
		detail.text = "口部帮助  ·  每次最多松动 5%  ·  冷却 6.5 秒"
		if remaining:
			detail.text = "口部帮助  ·  还需等待 %.1f 秒" % (ceilf(remaining / 100.) * .1)
	else:
		detail.text = "双手帮助  ·  选择部位  ·  共 %d 处" % visible_parts.size()
	if rescue.casting:
		detail.text = "施法中，请保持在队友附近。"
	elif hint_mode == MANUAL and not locks.get(selected, {}).is_empty():
		detail.text = "金色部位有锁  ·  " + ("使用开锁术" if rescue.spell_mode else "优先用手持普通钥匙，其次用万能钥匙")
	# Refresh precisely when the interaction guard expires. The general
	# 160 ms proximity scan must not keep a valid second click disabled.
	wake_buttons = maxi(next_click, await_reply)
	if remaining:
		wake_buttons = maxi(wake_buttons, now + remaining)
	if wake_buttons <= now:
		wake_buttons = 0
	var busy = wake_buttons > 0 or not rescue.pending.is_empty()
	for btn in cells:
		btn.disabled = busy
		btn.modulate = Color("8894a9") if busy else Color.WHITE
	for btn in rescue.buttons:
		btn.disabled = busy


func setup(source):
	room = source
	rescue.setup(self)


func _label(x, y, w, h, text, size, color):
	var label = room.widget(panel, Label.new(), x, y, w, h, text, size, color)
	label.add_theme_constant_override("outline_size", 0)
	label.clip_text = true
	return label


func _button(x, y, w, h, text, action):
	var btn = room.button(panel, x, y, w, h, text, action)
	btn.add_theme_font_size_override("font_size", 17)
	room.paint_button(btn, false)
	return btn


func _build():
	shade = ColorRect.new()
	room.layer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("060b1880")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	panel = Panel.new()
	shade.add_child(panel)
	panel.size = SIZE
	var style = StyleBoxFlat.new()
	style.bg_color = Color("141e30fc")
	style.border_color = Color("caab7e")
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", style)
	_label(24, 12, 148, 40, "帮助队友", 23, "ffe0ad")
	rescue.build()
	_button(432, 15, 82, 36, "关闭", close_view)
	prev_person = _button(24, 65, 86, 41, "上一位", _person.bind(-1))
	next_person = _button(428, 65, 86, 41, "下一位", _person.bind(1))
	header = _label(114, 61, 310, 46, "", 20, "a6eadc")
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail = _label(24, 113, 490, 32, "", 16, "c9def5")
	for i in COUNT:
		cells.append(_button(24 + 166 * (i % 3), 151 + 48 * (i / 3), 158, 41, "", _choose.bind(i)))
	previous = _button(24, 348, 90, 34, "上一页", _page.bind(-1))
	following = _button(424, 348, 90, 34, "下一页", _page.bind(1))
	page_label = _label(117, 348, 304, 34, "", 16, "c9def5")
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice = _label(24, 386, 490, 39, "", 15, "ffdc9c")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _present(id) -> bool:
	if not room.states.has(id):
		return false
	if room.host and id != room.me and not room.peers.has(id):
		return false
	var state = room.states[id]
	return state is Array and state.size() >= 9 and state[4] is Array and not state[8]


func _near(src, dst) -> bool:
	return src != dst and _present(src) and _present(dst) and room.near(src, dst, 65.)


func _nearby():
	var nearby = []
	if not _present(room.me):
		return nearby
	for id in room.states:
		if _near(room.me, id) and not room.states[id][4].is_empty():
			nearby.append(id)
	nearby.sort_custom(
		func(a, b):
			return (
				room.position_of(room.me).distance_squared_to(room.position_of(a))
				< room.position_of(room.me).distance_squared_to(room.position_of(b))
			)
	)
	return nearby


func open_menu():
	if opened or not _present(room.me):
		return
	if not mode(room.stage.player):
		room.message(REPLIES[6])
		return
	people = _nearby()
	if people.is_empty():
		room.message("靠近需要帮助的队友，中间不能隔着墙或门。")
		return
	if not is_instance_valid(shade):
		_build()
	opened = true
	selected = people[0]
	page = 0
	refresh_at = 0
	rescue.spell_mode = not rescue._hand()
	shade.move_to_front()
	shade.show()
	_layout()
	_refresh()


func close_view():
	opened = false
	if is_instance_valid(shade):
		shade.hide()


func _layout():
	var viewport = shade.get_viewport_rect().size
	panel.scale = Vector2.ONE * minf(1., minf((viewport.x - 20.) / SIZE.x, (viewport.y - 20.) / SIZE.y))
	panel.position = ((viewport - SIZE * panel.scale) * .5).round()


func part_name(point, locked = true):
	if point == "mouth" and is_instance_valid(room.expedition) and room.expedition.field.cloth_users.has(selected):
		return "白布口塞"
	if point == "suit_back":
		return "后颈拉链"
	if locked and point == "suit":
		return "前颈拉链"
	return NAMES.get(point, "装备")


func _refresh(keep_notice = false):
	visible_parts.clear()
	var outer = [
		"suit",
		"armbinder_upper_band",
		"armbinder_wrist_band",
		"shoulder_left",
		"shoulder_right",
		"armbinder",
		"tape_together"
	]
	for slot in outer + NAMES.keys():
		if slot in visible_parts:
			continue
		if slot not in room.states[selected][4]:
			continue
		visible_parts.append(slot)
		if slot == "suit" and locks.get(selected, {}).has("suit_back"):
			visible_parts.append("suit_back")
	header.text = room.nickname(selected) + "   %d / %d" % [people.find(selected) + 1, people.size()]
	prev_person.disabled = people.size() < 2
	next_person.disabled = people.size() < 2
	last_mode = mode(room.stage.player)
	rescue.options()
	_hint(Time.get_ticks_msec())
	if not keep_notice:
		notice.text = "选择要帮助的部位。"
		if not locks.get(selected, {}).is_empty():
			notice.text = "铐具开锁即脱落，其他装备开锁后可再点一次解除。" if mode(room.stage.player) == MANUAL else "开锁需要先解开自己的双手。"
	_page(0)


func _page(step):
	var count = maxi(1, ceili(visible_parts.size() / float(COUNT)))
	page = clampi(page + step, 0, count - 1)
	for i in COUNT:
		var index = page * COUNT + i
		cells[i].visible = index < visible_parts.size()
		if cells[i].visible:
			var slot = visible_parts[index]
			var locked = locks.get(selected, {}).has(slot)
			cells[i].text = (part_name(slot) + " · 开锁") if locked else part_name(slot, false)
			cells[i].add_theme_font_size_override("font_size", 15 if cells[i].text.length() > 8 else 17)
			room.paint_button(cells[i], locked)
	previous.visible = count > 1
	following.visible = count > 1
	previous.disabled = page <= 0
	following.disabled = page >= count - 1
	page_label.text = "第 %d / %d 页" % [page + 1, count] if count > 1 else ""


func _person(step):
	if not opened or people.is_empty() or not rescue.pending.is_empty() or await_reply > Time.get_ticks_msec():
		return
	selected = people[posmod(people.find(selected) + step, people.size())]
	page = 0
	_refresh()


func _choose(i):
	var index = page * COUNT + i
	var now = Time.get_ticks_msec()
	if (
		not opened
		or not rescue.pending.is_empty()
		or index >= visible_parts.size()
		or now < next_click
		or now < await_reply
		or _cooldown(now) > 0
	):
		return
	if not _near(room.me, selected) or not mode(room.stage.player):
		close_view()
		room.message("救援条件已变化，请重新靠近队友。")
		return
	var slot = visible_parts[index]
	var lock_row = locks.get(selected, {}).get(slot, [])
	if lock_row:
		next_click = now + 400
		rescue.begin(selected, slot, lock_row)
		_hint(now)
		return
	if slot not in room.states[selected][4]:
		_refresh()
		return
	next_click = now + 400
	await_reply = now + 3700
	notice.text = "正在帮助 " + room.nickname(selected) + " · " + part_name(slot, false)
	_hint(now)
	if room.host:
		_request(room.me, selected, slot, now)
	else:
		if mode(room.stage.player) != room.states[room.me][3]:
			room.send(1, ["d14frame", room.expedition._snapshot()])
		room.send(1, ["d14help", "request", selected, slot])


func _result(src, dst, slot, status):
	var now = Time.get_ticks_msec()
	if status in [8, 9]:
		if room.host:
			recovery[_identity(src)] = now + RECOVERY
		if src == room.me:
			local_until = now + RECOVERY
	if src != room.me:
		if room.host and room.peers.has(src):
			room.send(src, ["d14help", "result", dst, slot, status])
		return
	await_reply = 0
	var text = REPLIES[status] if status else "已帮助 " + room.nickname(dst) + " 解除" + NAMES[slot]
	if opened:
		notice.text = text
		_hint(now)
	room.message(text)


# The helper never sets its own sender ID. Only the host can route an action
# to the wearer, who checks current position, equipment and locks again.
func _request(src, dst, slot, now):
	if not room.host or now < throttle.get(src, 0) or pending.has(src):
		return
	throttle[src] = now + 350
	if not _near(src, dst):
		return _result(src, dst, slot, 3)
	var how = mode(room.stage.player) if src == room.me else _state_mode(room.states[src])
	if not how:
		return _result(src, dst, slot, 6)
	if how == MOUTH and now < recovery.get(_identity(src), 0):
		return _result(src, dst, slot, 10)
	if slot not in room.states[dst][4]:
		return _result(src, dst, slot, 4)
	if dst == room.me:
		_result(src, dst, slot, _release(src, slot, how))
		return
	serial += 1
	pending[src] = [dst, serial, slot, now + 3500, how]
	room.send(dst, ["d14help", "apply", src, slot, serial, how])


func _release(src, slot, how) -> int:
	if not _near(src, room.me):
		return 3
	if not how:
		return 6
	var b = room.body
	var key = StringName(slot)
	var item = b._worn.get(key)
	if not item or slot not in parts(b):
		return 4
	var player = room.stage.player
	if player.being_escorted or player.escape.target == item:
		return 5
	if slot == "suit":
		if item.locked_at(key):
			key = b.Binding.SUIT_BACK
		if item.locked_at(key):
			return 1
	elif item.has_lock or item.locked_at(key):
		return 1
	if b.covered_for_tools(key) or b.egg_blocked(key):
		return 2
	# Mirror _erase_equipment. The two shoulder straps detach together,
	# while an upper band only releases the sleeve if it was unzipped.
	var sleeve = b.binding_at(&"armbinder")
	var related = []
	if slot in ["shoulder_left", "shoulder_right"]:
		related = ["shoulder_left", "shoulder_right"]
	if item.is_sleeve or (slot == "armbinder_upper_band" and sleeve and sleeve.zipper_open):
		related = ["shoulder_left", "shoulder_right", "armbinder", "armbinder_upper_band", "armbinder_wrist_band"]
	for other in related:
		var linked = b.binding_at(StringName(other))
		if linked and linked.has_lock:
			return 11
	var before = item.durability
	if how == MOUTH:
		if item.is_shackle or item.is_chest_rope or item.max_durability <= 0 or before <= 0:
			return 7
		if item.is_sleeve and b.is_worn(&"armbinder_upper_band"):
			return 2
		var amount = minf(item.max_durability, item.initial_for(b.Binding.Method.STRUGGLE)) * NUDGE
		if amount <= 0:
			return 7
		if before > amount + .000001:
			item.durability = before - amount
			b.durability_changed.emit()
			room.message(
				(
					room.nickname(src)
					+ " 帮你松动了"
					+ NAMES[slot]
					+ "，剩余 %d%%" % ceili(100. * item.durability / item.max_durability)
				)
			)
			return 8
	var done = false
	if item.is_tape:
		done = b._remove_binding(key, &"removed")
	elif slot == "suit" or item.is_sleeve:
		if item.is_sleeve and b.is_worn(&"armbinder_upper_band"):
			return 2
		done = b.open_zipper(key)
	else:
		done = b.take_off(key)
	if not done:
		return 7
	room.message(room.nickname(src) + " 帮你解除了" + NAMES[slot])
	return 9 if how == MOUTH else 0


func receive(id, msg):
	if not msg is Array or msg.size() < 4 or msg[0] != "d14help" or not msg[1] is String:
		return
	if not msg[2] is int or msg[2] < 1 or msg[2] > 16:
		return
	var now = Time.get_ticks_msec()
	if room.host:
		if id == room.me or not room.peers.has(id):
			return
		if msg[1] == "request" and msg.size() == 4 and msg[3] is String and NAMES.has(msg[3]):
			_request(id, msg[2], msg[3], now)
		elif (
			msg[1] == "ack"
			and msg.size() == 5
			and msg[3] is int
			and msg[4] is int
			and msg[4] >= 0
			and msg[4] < REPLIES.size()
		):
			var rec = pending.get(msg[2])
			if rec and rec[0] == id and rec[1] == msg[3] and now <= rec[3]:
				pending.erase(msg[2])
				var status = msg[4]
				if rec[4] == MOUTH and status == 0:
					status = 9
				_result(msg[2], id, rec[2], status)
		return
	if id != 1 or msg.size() not in [5, 6] or not msg[3] is String or not NAMES.has(msg[3]) or not msg[4] is int:
		return
	if msg[1] == "apply" and msg.size() == 6 and msg[5] in [MOUTH, MANUAL] and msg[4] > received:
		received = msg[4]
		var status = _release(msg[2], msg[3], msg[5])
		room.send(1, ["d14help", "ack", msg[2], received, status])
	elif msg[1] == "result" and msg[4] >= 0 and msg[4] < REPLIES.size():
		_result(room.me, msg[2], msg[3], msg[4])


func left(id):
	rescue.left(id)
	throttle.erase(id)
	pending.erase(id)
	for src in pending.keys():
		if pending[src][0] == id:
			var old = pending[src]
			pending.erase(src)
			if _present(src):
				_result(src, id, old[2], 3)


func tick(now):
	if opened and wake_buttons and now >= wake_buttons and is_instance_valid(shade):
		_hint(now)
	if now < refresh_at:
		return
	refresh_at = now + 160
	rescue.tick(now)
	if room.host and not pending.is_empty():
		for src in pending.keys():
			var rec = pending[src]
			if now > rec[3] or not _present(src) or not _present(rec[0]):
				pending.erase(src)
				if _present(src):
					_result(src, rec[0], rec[2], 3)
	if not opened:
		return
	if (
		not is_instance_valid(shade)
		or not _present(room.me)
		or (not rescue.casting and not mode(room.stage.player))
	):
		close_view()
		return
	_layout()
	_hint(now)
	var near_ids = _nearby()
	if not near_ids.has(selected):
		close_view()
		return
	var current = room.states[selected][4]
	var real_count = visible_parts.size() - int("suit_back" in visible_parts)
	if (
		(not rescue.casting and last_mode != mode(room.stage.player))
		or people != near_ids
		or current.size() != real_count
		or not current.all(func(slot): return slot in visible_parts)
	):
		people = near_ids
		_refresh(true)
