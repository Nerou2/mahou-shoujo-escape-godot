extends Node
# 挑战模式：警戒钉在 20/40/70；可选巡逻加速；记录时长。

var api
var status: Label
var active := false
var target := 40
var speed_up := true
var seconds := 0.0
var tick := 0.0
var last_player

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		active = bool(saved.get("active", false))
		target = int(saved.get("target", 40))
		speed_up = bool(saved.get("speed_up", true))
	api.add_tab("挑战模式", func(p): _build(p))
	set_process(true)
	api.log("challenge_plus loaded")

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "挑战模式"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "挑战期间警戒不会低于设定值；可选让巡逻更快。关掉后不再抬警戒，但不会自动清空。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var opt := OptionButton.new()
	opt.add_item("警戒 ≥ 20（注意）", 20)
	opt.add_item("警戒 ≥ 40（危险）", 40)
	opt.add_item("警戒 ≥ 70（追捕）", 70)
	opt.selected = 0 if target <= 20 else (1 if target <= 40 else 2)
	opt.item_selected.connect(_on_target)
	row.add_child(opt)
	var on := CheckBox.new()
	on.text = "启用挑战"
	on.set_pressed_no_signal(active)
	on.toggled.connect(_on_active)
	row.add_child(on)
	var sp := CheckBox.new()
	sp.text = "巡逻加速 1.25×"
	sp.set_pressed_no_signal(speed_up)
	sp.toggled.connect(_on_speed)
	p.add_child(sp)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	p.add_child(btns)
	var start := Button.new()
	start.text = "开始 / 应用"
	start.custom_minimum_size = Vector2(150, 52)
	start.pressed.connect(_start)
	btns.add_child(start)
	var stop := Button.new()
	stop.text = "停止挑战"
	stop.custom_minimum_size = Vector2(130, 52)
	stop.pressed.connect(_stop)
	btns.add_child(stop)
	var save := Button.new()
	save.text = "保存"
	save.custom_minimum_size = Vector2(100, 52)
	save.pressed.connect(_save)
	btns.add_child(save)
	status = Label.new()
	status.text = "等待进入游戏……"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_update_status()

func _on_target(idx: int) -> void:
	target = [20, 40, 70][idx]
	_save()
	if active:
		_apply_alert()

func _on_active(v: bool) -> void:
	active = v
	if active:
		seconds = 0.0
		_apply_alert()
		_apply_speed()
	_save()
	_update_status()

func _on_speed(v: bool) -> void:
	speed_up = v
	_save()
	if active:
		_apply_speed()

func _save() -> void:
	api.save_json("settings", {"active": active, "target": target, "speed_up": speed_up})

func _start() -> void:
	active = true
	seconds = 0.0
	_apply_alert()
	_apply_speed()
	_update_status()
	api.notify("挑战模式：警戒 ≥ %d" % target)

func _stop() -> void:
	active = false
	_save()
	_update_status()
	api.notify("挑战模式已停止")

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		seconds = 0.0
	if not active:
		return
	seconds += dt
	tick += dt
	if tick < 1.0:
		return
	tick = 0.0
	_apply_alert()
	_update_status()

func _apply_alert() -> void:
	var enc = api.find_one("factory/patrol_encounter.gd")
	if enc == null:
		return
	var alert = enc.get("alert")
	if alert == null:
		return
	var v := float(alert.get("value")) if alert.get("value") != null else 0.0
	if v < float(target) and enc.has_method("change_alert"):
		enc.call("change_alert", float(target) - v)

func _apply_speed() -> void:
	if not speed_up:
		return
	for u in api.find_all("factory/patrol.gd"):
		for prop in ["speed", "move_speed", "walk_speed", "chase_speed"]:
			var v = u.get(prop)
			if v != null and v is float or v is int:
				u.set(prop, float(v) * 1.25)

func _update_status() -> void:
	if status == null:
		return
	var enc = api.find_one("factory/patrol_encounter.gd")
	var v := 0.0
	if enc != null:
		var alert = enc.get("alert")
		if alert != null and alert.get("value") != null:
			v = float(alert.get("value"))
	var m := int(seconds) / 60
	var s := int(seconds) % 60
	status.text = "挑战：%s　目标 ≥ %d　当前警戒 %d　时长 %02d:%02d" % [
		"进行中" if active else "停止", target, int(v), m, s]
