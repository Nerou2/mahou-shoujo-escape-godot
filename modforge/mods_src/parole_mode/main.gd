extends Node
# 假释模式
# 敌人不会抓你；一旦被敌人发现，就把“最严格拘束”缺的补齐并全部上锁。
# 关掉本 mod 或点解除按钮才会停止。

var api
var status: Label
var on_box: CheckBox
var active := true
var found := false
var last_player
var tick := 0.0
var did_fill := false
var added := []
var fails := {}
var strict := [
	["footwear", 10, 0, 0, 0, true], ["tape_right", 26, 0, 0, 0, false], ["tape_left", 26, 0, 0, 0, false],
	["tape_together", 27, 0, 0, 0, false], ["nipples", 17, 0, 0, 0, true], ["egg_1", 20, 0, 0, 0, true],
	["egg_2", 20, 1, 0, 0, true], ["egg_3", 20, 1, 0, 0, true], ["mouth", 6, 0, 0, 1, true],
	["wrist", 5, 0, 0, 0, true], ["ankle", 8, 0, 1, 0, true], ["vagina_outer", 4, 0, 1, 0, true],
	["anus", 4, 0, 1, 0, true], ["nipples_outer", 0, 0, 1, 0, true], ["eyes", 3, 0, 0, 0, true],
	["neck", 7, 0, 1, 0, true], ["mid_upper_arm", 0, 0, 1, 0, true], ["above_elbow", 0, 0, 1, 0, true],
	["below_elbow", 0, 0, 1, 0, true], ["mid_forearm", 0, 0, 1, 0, true], ["thigh_root", 0, 0, 1, 0, true],
	["mid_thigh", 0, 0, 1, 0, true], ["above_knee", 0, 0, 1, 0, true], ["below_knee", 0, 0, 1, 0, true],
	["mid_calf", 0, 0, 1, 0, true], ["sole", 1, 0, 1, 0, true], ["armbinder_upper_band", 14, 0, 0, 0, true],
	["armbinder_wrist_band", 14, 0, 0, 0, true], ["shoulder_left", 12, 0, 0, 0, true],
	["shoulder_right", 12, 0, 0, 0, true], ["armbinder", 13, 0, 0, 0, true], ["suit", 15, 0, 0, 0, true]
]

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		active = bool(saved.get("active", true))
	api.add_tab("假释模式", func(p): _build(p))
	set_process(true)
	api.log("parole_mode loaded")

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "假释模式"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "敌人不会抓你；被发现后自动把最严格拘束补齐并上锁。想解除就关掉开关并点解除。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	on_box = CheckBox.new()
	on_box.text = "启用假释模式"
	on_box.set_pressed_no_signal(active)
	on_box.toggled.connect(_on_toggle)
	p.add_child(on_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var test := Button.new()
	test.text = "立即补齐并上锁"
	test.custom_minimum_size = Vector2(200, 52)
	test.pressed.connect(_force_fill)
	row.add_child(test)
	var clear := Button.new()
	clear.text = "解除假释并脱下"
	clear.custom_minimum_size = Vector2(200, 52)
	clear.pressed.connect(_clear_all)
	row.add_child(clear)
	var save := Button.new()
	save.text = "保存开关"
	save.custom_minimum_size = Vector2(120, 52)
	save.pressed.connect(_save)
	row.add_child(save)
	status = Label.new()
	status.text = "等待进入游戏……"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_update_status()

func _on_toggle(v: bool) -> void:
	active = v
	_save()
	_update_status()

func _save() -> void:
	api.save_json("settings", {"active": active})

func _force_fill() -> void:
	active = true
	if on_box != null:
		on_box.set_pressed_no_signal(true)
	found = true
	did_fill = false
	fails.clear()
	_fill()
	_pacify()
	_update_status()
	api.notify("假释：已补齐并上锁")

func _clear_all() -> void:
	active = false
	if on_box != null:
		on_box.set_pressed_no_signal(false)
	_save()
	var b = api.body()
	if b == null:
		return
	var w = b.get("_worn")
	if w is Dictionary:
		for k in w.keys().duplicate():
			if b.has_method("release_by_ally"):
				b.call("release_by_ally", k)
			w = b.get("_worn")
			if w is Dictionary and w.has(k):
				w.erase(k)
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	found = false
	did_fill = false
	added.clear()
	fails.clear()
	_update_status()
	api.notify("假释模式已解除")

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		found = false
	if not active:
		return
	if not found and _enemy_found():
		found = true
		api.notify("假释：敌人发现你，开始补齐最严格拘束")
		api.log("parole found")
	tick += dt
	if tick < 0.5:
		return
	tick = 0.0
	if found:
		_fill()
		_pacify()
	else:
		_prevent_capture()
	_update_status()

func _enemy_found() -> bool:
	var enc = api.find_one("factory/patrol_encounter.gd")
	if enc != null:
		var alert = enc.get("alert")
		if alert != null:
			var v := float(alert.get("value")) if alert.get("value") != null else 0.0
			var tier := int(alert.get("tier")) if alert.get("tier") != null else 0
			if v >= 20.0 or tier > 0:
				return true
	for u in api.find_all("factory/patrol.gd"):
		if u.get("provoked_chase") != null and bool(u.get("provoked_chase")):
			return true
	return false

func _prevent_capture() -> void:
	# 被发现前不清警戒：允许敌人发现你，只是抓不住你。
	var p = api.player()
	if p != null:
		for f in ["being_escorted", "restraint_moving"]:
			if p.get(f) != null:
				p.set(f, false)

func _pacify() -> void:
	var enc = api.find_one("factory/patrol_encounter.gd")
	if enc != null and enc.has_method("change_alert"):
		enc.call("change_alert", -1000)
	for u in api.find_all("factory/patrol.gd"):
		for m in ["disengage", "lose_actor"]:
			if u.has_method(m):
				u.call(m)
		if u.get("provoked_chase") != null:
			u.set("provoked_chase", false)
	var p = api.player()
	if p != null:
		for f in ["being_escorted", "restraint_moving"]:
			if p.get(f) != null:
				p.set(f, false)

func _fill() -> void:
	var b = api.body()
	if b == null:
		return
	if did_fill:
		# 已补齐过：只检查是否缺件；缺了就用原版衣柜恢复整套
		for row in strict:
			if str(row[0]) == "anus":
				continue
			if not _has(b, StringName(row[0])):
				did_fill = false
				break
		if did_fill:
			_lock_all(b)
			return
	# 原版 Wardrobe.restore：按套装行 restore，内部 restoring=true 会绕过
	# “全身衣盖住/前后绳冲突”等 fits 限制，最后再把全身衣穿回去。
	var data = _make_wardrobe()
	if data == null:
		api.log("parole wardrobe unavailable")
		return
	var w = data["w"]
	var slots: Array = data["slots"]
	var rows := []
	for r in strict:
		var idx: int = slots.find(StringName(r[0]))
		if idx < 0:
			continue
		rows.append([idx, int(r[1]), int(r[2]), int(r[3]), int(r[4])])
	w.call("restore", b, rows)
	_lock_all(b)
	did_fill = true
	var worn = b.get("_worn")
	var n: int = worn.size() if worn is Dictionary else 0
	api.log("parole restore rows=%d worn=%d" % [rows.size(), n])

func _make_wardrobe():
	var W = load("res://wardrobe.gd")
	if W == null:
		return null
	var w = W.new()
	var cm = W.get_script_constant_map()
	var slots := []
	for g in cm.get("GROUPS", []):
		for s in g:
			slots.append(s)
	w.set("slots", slots)
	return {"w": w, "slots": slots}

func _lock_all(b: Node) -> void:
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	for k in w.keys():
		if b.has_method("add_lock"):
			b.call("add_lock", k)
		var it = w[k]
		if it != null:
			it.set("has_lock", true)
			it.set("durability", 9999.0)
			it.set("max_durability", 9999.0)

func _has(b: Node, slot: StringName) -> bool:
	var w = b.get("_worn")
	if not (w is Dictionary):
		return false
	if slot == &"upper_rope":
		for k in w:
			if w[k] != null and int(w[k].get("kind")) == 24:
				return true
		return false
	if w.has(slot):
		return true
	if slot == &"nipples_outer":
		for k in w:
			var it = w[k]
			if it != null and int(it.get("kind")) not in [17, 25] and str(k) in ["nipples", "nipples_outer"]:
				return true
	return false

func _equip(b: Node, slot: StringName, kind: int, adv: int, navy: int) -> bool:
	# 与原版工坊一致：先切材质，否则绳/皮革混穿会被身体拒绝
	if b.get("primary_family") != null:
		b.set("primary_family", 4 if kind in [18, 19, 24, 28] else 1)
	if kind == 24 and b.has_method("equip_upper_rope"):
		b.call("equip_upper_rope", 0, 0, 2, 0.8, false)
	elif kind == 20 and b.has_method("equip_egg"):
		var site := 1 if slot == &"egg_2" or slot == &"egg_3" else 0
		var key = b.call("equip_egg", &"vagina_inner" if site == 1 else &"anus_inner")
		var w = b.get("_worn")
		if w is Dictionary and key != null and str(key) != "" and key != slot:
			if w.has(key):
				w[slot] = w[key]
				w.erase(key)
				b.call("_refresh_equipment")
	elif kind == 29 and b.has_method("wear_garter"):
		b.call("wear_garter")
	elif b.has_method("equip_binding"):
		b.call("equip_binding", slot, kind, false, false, bool(adv), bool(navy), 0.8)
	else:
		return false
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	return _has(b, slot)

func _update_status() -> void:
	if status == null:
		return
	var p = api.player()
	if p == null:
		status.text = "等待进入游戏……"
		return
	var b = api.body()
	var n := 0
	if b != null:
		var w = b.get("_worn")
		if w is Dictionary:
			n = w.size()
	status.text = "%s　被敌人发现：%s　当前拘束：%d 件" % [
		"已启用" if active else "已关闭", "是" if found else "否", n]