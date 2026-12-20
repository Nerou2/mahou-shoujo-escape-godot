extends RefCounted
# In-game motors only. No external I/O, socket reference or physical output.
const LABELS = ["低档", "中档", "高档", "随机"]
const HIGH = 2
var saved = {}
var in_animation = false
var enabled = true
var remote_blocked = false
var last_body = 0


func _motor(body, slot):
	var item = body._worn.get(slot)
	return item.motor if item and is_instance_valid(item.motor) else null


func _undo(key):
	var record = saved[key]
	saved.erase(key)
	var m = record[0].get_ref()
	if is_instance_valid(m) and m.mode == HIGH:
		var off = m.switched_off or m.charge <= 0.
		m.switch_mode(record[1])
		if off:
			m.switched_off = true


func clear():
	for key in saved.keys():
		_undo(key)
	in_animation = false
	last_body = 0


func refresh(p, active):
	if not is_instance_valid(p) or not is_instance_valid(p.body):
		clear()
		return
	var identity = p.body.get_instance_id()
	if last_body != identity:
		clear()
		last_body = identity
	if not enabled or remote_blocked or not active:
		if in_animation or not saved.is_empty():
			clear()
		return
	in_animation = true
	for slot in p.MOTOR_SLOTS:
		var m = _motor(p.body, slot)
		if saved.has(slot) and (saved[slot][0].get_ref() != m or not m or m.switched_off or m.charge <= 0.):
			_undo(slot)
		if not m or m.switched_off or m.charge <= 0.:
			continue
		if m.mode != HIGH:
			saved[slot] = [weakref(m), m.mode]
			m.switch_mode(HIGH)


func change(m, slot, gear):
	if gear == 0:
		if saved.has(slot):
			_undo(slot)
		m.respond_to_remote(true)
		m.switched_off = true
		return true
	if remote_blocked or m.charge <= 0. or gear < 1 or gear > 4:
		return false
	# A deliberate remote choice during a temporary boost changes the return gear.
	saved.erase(slot)
	m.switched_off = false
	m.switch_mode(gear - 1)
	if in_animation and enabled and m.mode != HIGH:
		saved[slot] = [weakref(m), m.mode]
		m.switch_mode(HIGH)
	return true


func stop(p):
	remote_blocked = true
	clear()
	if not is_instance_valid(p):
		return
	for slot in p.MOTOR_SLOTS:
		var m = _motor(p.body, slot)
		if m:
			m.respond_to_remote(true)
			m.switched_off = true


func line(p):
	if remote_blocked:
		return "游戏内遥控已暂停"
	if not is_instance_valid(p):
		return "进入游戏后显示玩具档位"
	var seen = 0
	var levels = PackedStringArray()
	for slot in p.MOTOR_SLOTS:
		var m = _motor(p.body, slot)
		if not m:
			continue
		seen += 1
		var idx = int(m.mode)
		var label = "没电" if m.charge <= 0. else ("关" if m.switched_off else LABELS[clampi(idx, 0, 3)])
		levels.append(("胸" if slot == &"nipples" else str(slot).right(1)) + " · " + label)
	if not seen:
		return "未装备游戏玩具"
	return "     ".join(levels)
