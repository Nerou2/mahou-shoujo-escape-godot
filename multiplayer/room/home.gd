extends Node

# Furniture uses the same footprints as the level. Effects are local.
const EFFECTS = {
	"Bed": ["床 · 休息恢复体力", 24, 10, 0, false],
	"Chest": ["衣柜 · 整理衣物", 20, 2, 4, true],
	"Shelves": ["货架 · 取魔力补给", 24, 0, 20, false],
	"Box": ["木箱 · 寻找点心", 24, 4, 0, false],
	"Rest": ["坐下休息 · 缓解摔倒积蓄", 18, 2, 0, true],
	"Tea": ["茶桌 · 喝下午茶", 26, 5, 10, false],
	"Lamp": ["小柜 · 静心", 18, 0, 8, false],
	"Bath": ["沐浴用品 · 恢复体力和魔力", 25, 4, 9, false],
	"Sink": ["洗手台 · 洗脸提神", 18, 0, 5, true],
	"Dining": ["餐桌 · 享用餐点", 30, 9, 5, false],
	"Tray": ["餐边柜 · 取点心", 20, 3, 0, false],
	"Meal": ["料理台 · 准备热食", 28, 8, 6, false],
	"Towel": ["叠好的织物 · 整理仪容", 22, 3, 7, false],
	"Books": ["书架 · 翻阅魔法书", 28, 0, 18, false],
	"Desk": ["书桌 · 写笔记", 22, 0, 10, true],
	"Seat": ["圆凳 · 小憩", 22, 6, 0, true]
}
var session
var actor
var plan
var hint
var cooldowns = {}
var next_scan = 0
var points = []
var hook


func hooking() -> bool:
	return is_instance_valid(hook) and hook.in_trial()


func setup(room):
	session = room
	actor = room.stage.player
	plan = room.stage.get_node("Floor")
	for entry in plan.furniture:
		if not EFFECTS.has(entry.key):
			continue
		var settings = EFFECTS[entry.key]
		var p = entry.duplicate()
		p.text = settings[0]
		p.reuse = settings[1]
		p.action = settings
		p.key = p.room + p.key
		points.append(p)
	hint = room.widget(room.layer, Label.new(), 0, 0, 405, 34, "", 17, "ffe2b0")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.hide()
	hook = preload("res://multiplayer/room/hooks.gd").new()
	add_child(hook)
	hook.setup(room)


func _occupied():
	if not is_instance_valid(actor) or not session.me or get_tree().paused:
		return true
	if hooking():
		return true
	if session.has_method("busy_ui") and session.busy_ui():
		return true
	if session.typing or session.panel.visible or session.leaving.visible or session.orig.trying:
		return true
	if actor.room_down or actor.chat_active or actor.casting or actor.escape.target != null:
		return true
	return actor.balance.checking()


func _nearest():
	var at = actor.position
	var here = plan.location_at(at)
	var best = 31. * 31.
	var index = -1
	for i in points.size():
		var item = points[i]
		if item.room != here:
			continue
		var r = item.rect
		var dist = at.distance_squared_to(at.clamp(r.position, r.end))
		if dist < best:
			best = dist
			index = i
	return index


func _process(_delta):
	if not is_instance_valid(hint):
		return
	var now = Time.get_ticks_msec()
	if now < next_scan:
		return
	next_scan = now + 150
	if _occupied():
		hint.hide()
		return
	var i = _nearest()
	if i < 0:
		hint.hide()
		return
	var item = points[i]
	var remain = cooldowns.get(item.key, 0) - now
	var caption = (
		("家具 · " if session.touch_ui else "Y   ")
		+ item.text
		+ ("    %d 秒" % ceili(remain / 1000.) if remain > 0 else "")
	)
	var zipper = hook.station_hint(item)
	if zipper:
		caption = zipper
	if is_instance_valid(session.get("activities")):
		var special = session.activities.station_hint(item)
		if special:
			caption = ("家具 · " if session.touch_ui else "Y   ") + special
	if hint.text != caption:
		hint.text = caption
	var area = get_viewport().get_visible_rect().size
	hint.position = Vector2(maxf(12, (area.x - 565 - hint.size.x) * .5), area.y - 158)
	hint.show()


func _input(e):
	if not (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_Y):
		return
	if _occupied():
		return
	var i = _nearest()
	if i < 0:
		return
	get_viewport().set_input_as_handled()
	var item = points[i]
	if is_instance_valid(session.get("activities")) and session.activities.use_station(item):
		return
	if hook.use_station(item):
		hint.hide()
		next_scan = 0
		return
	var now = Time.get_ticks_msec()
	if now < cooldowns.get(item.key, 0):
		return
	var old_stamina = actor.stamina
	var old_mana = actor.mana
	var old_fall = actor.balance.added
	if item.action[2] > 0:
		actor.recover_from_furniture(item.action[2])
	if item.action[3] > 0:
		actor.recover_mana(item.action[3])
	if item.action[4]:
		actor.balance.clear_accumulation()
	var gains = []
	if actor.stamina > old_stamina:
		gains.append("体力 +%d" % ceili(actor.stamina - old_stamina))
	if actor.mana > old_mana:
		gains.append("魔力 +%d" % ceili(actor.mana - old_mana))
	if actor.balance.added < old_fall:
		gains.append("摔倒积蓄清零")
	if gains.is_empty():
		session.message("当前无需补给")
		return
	cooldowns[item.key] = now + 1000 * item.reuse
	next_scan = 0
	session.message(item.room + " · " + "   ".join(gains))
