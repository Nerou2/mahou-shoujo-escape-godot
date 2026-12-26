extends Node
# 堵嘴/黑暗训练
# 用原版口球（马具口球 kind6）和眼罩（kind3），锁住、9999 耐久。
# 训练时间只用于展示，不做假的属性奖励。

var api
var status: Label
var gag_box: CheckBox
var eye_box: CheckBox
var active := false
var gag_on := true
var eye_on := true
var seconds := 0.0
var tick := 0.0
var last_player

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		active = bool(saved.get("active", false))
		gag_on = bool(saved.get("gag", true))
		eye_on = bool(saved.get("eye", true))
	api.add_tab("感官训练", func(p): _build(p))
	set_process(true)
	api.log("sensory_training loaded")

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "堵嘴 / 黑暗训练"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "锁住口球和眼罩；只训练感官，不额外绑手脚。关掉训练会解除本 mod 加的口球/眼罩。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	gag_box = CheckBox.new()
	gag_box.text = "堵嘴训练（马具口球）"
	gag_box.set_pressed_no_signal(gag_on)
	gag_box.toggled.connect(_on_gag)
	p.add_child(gag_box)
	eye_box = CheckBox.new()
	eye_box.text = "黑暗训练（皮革眼罩）"
	eye_box.set_pressed_no_signal(eye_on)
	eye_box.toggled.connect(_on_eye)
	p.add_child(eye_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var start := Button.new()
	start.text = "开始训练"
	start.custom_minimum_size = Vector2(150, 52)
	start.pressed.connect(_start)
	row.add_child(start)
	var stop := Button.new()
	stop.text = "结束并解除"
	stop.custom_minimum_size = Vector2(160, 52)
	stop.pressed.connect(_stop)
	row.add_child(stop)
	var save := Button.new()
	save.text = "保存开关"
	save.custom_minimum_size = Vector2(130, 52)
	save.pressed.connect(_save)
	row.add_child(save)
	status = Label.new()
	status.text = "等待进入游戏……"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_update_status()

func _on_gag(v: bool) -> void:
	gag_on = v
	if active:
		_apply()
	_save()
	_update_status()

func _on_eye(v: bool) -> void:
	eye_on = v
	if active:
		_apply()
	_save()
	_update_status()

func _save() -> void:
	api.save_json("settings", {"active": active, "gag": gag_on, "eye": eye_on})

func _start() -> void:
	active = true
	seconds = 0.0
	_apply()
	_save()
	_update_status()
	api.notify("感官训练开始")

func _stop() -> void:
	active = false
	var b = api.body()
	if b != null:
		for slot in [&"mouth", &"eyes"]:
			if b.has_method("release_by_ally"):
				b.call("release_by_ally", slot)
			var w = b.get("_worn")
			if w is Dictionary and w.has(slot):
				w.erase(slot)
		if b.has_method("_refresh_equipment"):
			b.call("_refresh_equipment")
	_save()
	_update_status()
	api.notify("感官训练结束，口球/眼罩已解除")

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		seconds = 0.0
	if not active:
		return
	tick += dt
	seconds += dt
	if tick < 0.5:
		return
	tick = 0.0
	_apply()
	_update_status()

func _apply() -> void:
	var b = api.body()
	if b == null:
		return
	if gag_on:
		_ensure(b, &"mouth", 6, true)
	if eye_on:
		_ensure(b, &"eyes", 3, false)
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")

func _ensure(b: Node, slot: StringName, kind: int, dildo: bool) -> void:
	var w = b.get("_worn")
	if w is Dictionary:
		var it = w.get(slot)
		if it != null and int(it.get("kind")) == kind:
			_lock(it, b, slot)
			return
	if b.has_method("equip_binding"):
		if b.get("primary_family") != null:
			b.set("primary_family", 1)
		b.call("equip_binding", slot, kind, dildo, false, false, false, 0.8)
	w = b.get("_worn")
	if w is Dictionary and w.has(slot):
		_lock(w[slot], b, slot)

func _lock(it, b: Node, slot: StringName) -> void:
	if it == null:
		return
	if b.has_method("add_lock"):
		b.call("add_lock", slot)
	it.set("has_lock", true)
	it.set("durability", 9999.0)
	it.set("max_durability", 9999.0)

func _update_status() -> void:
	if status == null:
		return
	var p = api.player()
	if p == null:
		status.text = "等待进入游戏……"
		return
	var m := int(seconds) / 60
	var s := int(seconds) % 60
	status.text = "训练：%s　堵嘴：%s　黑暗：%s　时长：%02d:%02d" % [
		"进行中" if active else "未开始",
		"开" if gag_on else "关",
		"开" if eye_on else "关", m, s]
