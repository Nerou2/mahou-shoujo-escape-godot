extends "res://pixel_top/thin_hook.gd"

# Reuse the game's hook trial at the edge of whichever wardrobe is in reach.
# There is one local fixture per player and no per-frame network traffic.
const Trial = preload("res://factory/hook_trial.gd")
const ZIP_SLOTS = [&"suit", &"suit_back", &"armbinder"]
var session
var wearer
var trial
var room_layer
var saved_input = false
var saved_guard = false
var tracking = false
var prompt_after = 0


func setup(room):
	session = room
	wearer = room.stage.player
	room_layer = room.layer
	hide()
	remove_from_group("survey_fixtures")
	set_process(false)


func in_trial() -> bool:
	return is_instance_valid(trial) and not trial.finished


func available(player, slot: StringName) -> bool:
	return slot in ZIP_SLOTS and super.available(player, slot)


func _status(item):
	if not item.key.ends_with("Chest"):
		return ""
	if wearer.zipper_hook == self:
		return "attached"
	var suit = wearer.body._worn.get(&"suit")
	var sleeve = wearer.body._worn.get(&"armbinder")
	if not suit and (not sleeve or not sleeve.can_unzip(&"armbinder")):
		return ""
	if wearer.posture not in [1, 3]:
		return "stand"
	var pos = wearer.global_position
	var edge = pos.clamp(item.rect.position, item.rect.end)
	var away = pos - edge
	if away.length_squared() > .0:
		inward = away.normalized()
	global_position = edge
	mount_height = Height.LOW if wearer.posture == 1 else Height.MEDIUM
	if pos.distance_to(interaction_point()) > wearer.Footprint.CONTACT_REACH:
		return "far"
	if first_available(wearer) in ZIP_SLOTS:
		return "ready"
	return "facing" if suit else "back"


func station_hint(item) -> String:
	match _status(item):
		"attached":
			return "已勾住拉链 · 起身拉开 · 点「家具」松开" if session.touch_ui else "已勾住拉链 · F1 起身拉开 · Y 松开"
		"stand":
			return "家具 · 整理衣物   ·   蹲下可用衣柜挂钩" if session.touch_ui else "Y   整理衣物   ·   按 F4 蹲下可用衣柜挂钩"
		"far":
			return "再靠近衣柜一点即可使用挂钩"
		"ready":
			return "家具 · 使用衣柜挂钩   ·   对准拉链后向下套入" if session.touch_ui else "Y   使用衣柜挂钩   ·   对准拉链后向下套入"
		"back":
			return "背对衣柜，再点「家具」 使用挂钩" if session.touch_ui else "背对衣柜，再按 Y 使用挂钩"
		"facing":
			return "正对或背对衣柜，再点「家具」 使用挂钩" if session.touch_ui else "正对或背对衣柜，再按 Y 使用挂钩"
	return ""


func use_station(item) -> bool:
	var status = _status(item)
	if status in ["", "stand"]:
		return false
	if status == "attached":
		release()
		session.message("已松开挂钩")
		return true
	if status != "ready":
		session.message(station_hint(item))
		return true
	var hud = wearer.get_node("../Overlay/Location")
	if is_instance_valid(hud.hook_trial) or in_trial():
		return true
	var attempt = Trial.new()
	if not attempt.begin(wearer, self):
		attempt.free()
		session.message("请先停稳，面向合适的方向后再点「家具」" if session.touch_ui else "请先停稳，面向合适的方向后再按 Y")
		return true
	trial = attempt
	tracking = true
	session.holding = 0
	saved_input = session.is_processing_input()
	saved_guard = is_instance_valid(session.guard) and session.guard.is_processing_input()
	if saved_guard:
		session.guard.set_process_input(false)
	session.set_process_input(false)
	room_layer.hide()
	show()
	set_process(true)
	return true


func _restore():
	if not tracking:
		return
	tracking = false
	if is_instance_valid(room_layer):
		room_layer.show()
	if is_instance_valid(session):
		if saved_input:
			session.set_process_input(true)
		if saved_guard and is_instance_valid(session.guard):
			session.guard.set_process_input(true)
		session.sent = -1000
	trial = null


func _process(_delta):
	if not is_instance_valid(wearer) or not is_instance_valid(session):
		return
	if in_trial():
		if wearer.room_down or not session.me:
			trial._close()
		else:
			return
	_restore()
	if wearer.zipper_hook == self:
		if wearer.room_down:
			release()
		elif Time.get_ticks_msec() >= prompt_after:
			prompt_after = Time.get_ticks_msec() + 3600
			session.message("已勾住拉链，起身拉开" if session.touch_ui else "已勾住拉链，按 F1 起身拉开")
		return
	prompt_after = 0
	hide()
	set_process(false)


func _exit_tree():
	_restore()
	if is_instance_valid(wearer) and wearer.zipper_hook == self:
		release()
