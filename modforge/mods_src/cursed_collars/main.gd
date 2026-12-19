extends Node
# 诅咒活体项圈
# 规则：
#   - 开局休眠；敌人发现你后才开始计数
#   - 每个项圈按“行动次数”逐件生成对应拘束
#   - 身上已有同类拘束越多，生成越快
#   - 生成的拘束默认上锁、耐久 9999
#   - 不同项圈可以同时生效；UI 里可逐个开关
#   - 关掉项圈不会自动脱掉已经生成的拘束；用“解除全部诅咒”清

var api
var page: VBoxContainer
var status: Label
var boxes := {}
var detected := false
var last_player
var last_pos := Vector2.ZERO
var has_last := false
var step_accum := 0.0
var counters := {}
var applied := {}
var elapsed := 0.0
var settings := {}

const TYPES := {
	"metal": {
		"name": "金属",
		"base": 16,
		"items": [["wrist", 5], ["fingers", 21], ["ankle", 23], ["toes", 9]]
	},
	"leather": {
		"name": "皮革",
		"base": 14,
		"items": [["wrist", 0], ["ankle", 8], ["footwear", 10], ["mid_thigh", 0]]
	},
	"advanced": {
		"name": "高级皮革",
		"base": 12,
		"items": [["wrist", 0, 1, 0], ["ankle", 8, 0, 1], ["footwear", 10], ["mid_thigh", 0, 1, 0]]
	},
	"rope": {
		"name": "绳",
		"base": 10,
		"items": [["upper_rope", 24], ["wrist_rope", 18], ["thigh_root", 28], ["vagina_outer", 28], ["mid_thigh", 18], ["above_knee", 18], ["below_knee", 18], ["mid_calf", 18], ["ankle", 18], ["palm", 19], ["fingers", 19], ["sole", 19], ["toes", 19]]
	},
	"latex": {
		"name": "乳胶",
		"base": 8,
		"items": [["suit", 15], ["armbinder", 13]]
	}
}

func mod_init(a) -> void:
	api = a
	for key in TYPES:
		settings[key] = true
		counters[key] = 0
		applied[key] = []
	var saved = api.load_json("settings")
	if saved is Dictionary:
		for key in TYPES:
			settings[key] = bool(saved.get(key, true))
	api.add_tab("诅咒项圈", func(p): _build(p))
	set_process(true)
	api.log("cursed_collars loaded")

func _build(p: VBoxContainer) -> void:
	page = p
	var title := Label.new()
	title.text = "诅咒活体项圈"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "敌人发现你后才开始生长；每个项圈按行动次数逐件加对应拘束，同类拘束越多越快。不同项圈可叠加。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	p.add_child(grid)
	boxes.clear()
	for key in TYPES:
		var cb := CheckBox.new()
		cb.text = "%s项圈" % str(TYPES[key]["name"])
		cb.set_pressed_no_signal(bool(settings.get(key, true)))
		cb.toggled.connect(_on_toggle.bind(key))
		grid.add_child(cb)
		boxes[key] = cb
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var test := Button.new()
	test.text = "测试触发一次"
	test.custom_minimum_size = Vector2(170, 52)
	test.pressed.connect(_test_trigger)
	row.add_child(test)
	var clear := Button.new()
	clear.text = "解除全部诅咒"
	clear.custom_minimum_size = Vector2(170, 52)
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

func _on_toggle(on: bool, key: String) -> void:
	settings[key] = on
	_save()
	_update_status()

func _save() -> void:
	api.save_json("settings", settings)

func _test_trigger() -> void:
	detected = true
	for key in TYPES:
		if bool(settings.get(key, true)):
			_apply_one(key)
	_update_status()
	api.notify("诅咒项圈：测试触发")

func _clear_all() -> void:
	var b = api.body()
	if b == null:
		return
	var w = b.get("_worn")
	if w is Dictionary:
		for key in applied:
			for slot in applied[key]:
				var s := StringName(slot)
				_force_remove(b, s)
		_force_remove(b, &"neck")
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	for key in TYPES:
		applied[key] = []
		counters[key] = 0
		settings[key] = false
		if boxes.get(key) is CheckBox:
			boxes[key].set_pressed_no_signal(false)
	_save()
	detected = false
	has_last = false
	step_accum = 0.0
	_update_status()
	api.notify("已解除全部诅咒项圈")

func _force_remove(b: Node, slot: StringName) -> void:
	if b == null:
		return
	var w = b.get("_worn")
	if not (w is Dictionary) or not w.has(slot):
		return
	if b.has_method("release_by_ally"):
		b.call("release_by_ally", slot)
	w = b.get("_worn")
	if w is Dictionary and w.has(slot):
		w.erase(slot)
		if b.has_method("_refresh_equipment"):
			b.call("_refresh_equipment")

func _on_player(p) -> void:
	last_player = p
	detected = false
	has_last = false
	step_accum = 0.0
	for key in TYPES:
		counters[key] = 0
		applied[key] = []

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		_on_player(p)
	var b = api.body()
	if b == null:
		return
	if not detected:
		if _enemy_found():
			detected = true
			api.notify("敌人发现了你：诅咒项圈开始生长")
			api.log("cursed_collars detected")
		else:
			return
	# 位置采样：移动约 48px 算 1 次行动；传送跳变按 2 次封顶
	if p is Node2D:
		var pos: Vector2 = p.global_position
		if has_last:
			var d := pos.distance_to(last_pos)
			if d < 400.0:
				step_accum += d
				var steps := int(step_accum / 48.0)
				if steps > 0:
					step_accum -= steps * 48.0
					_advance(steps)
		last_pos = pos
		has_last = true
	elapsed += dt
	if elapsed >= 0.6:
		elapsed = 0.0
		_enforce(p, b)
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
		if u.get("chasing") != null and bool(u.get("chasing")):
			return true
	return false

func _advance(steps: int) -> void:
	for key in TYPES:
		if not bool(settings.get(key, true)):
			continue
		var base := int(TYPES[key]["base"])
		var matching := _matching_count(key)
		var interval := maxf(3.0, float(base) / (1.0 + matching * 0.5))
		counters[key] += steps
		while float(counters[key]) >= interval:
			counters[key] = int(float(counters[key]) - interval)
			if not _apply_one(key):
				break

func _matching_count(key: String) -> int:
	var b = api.body()
	if b == null:
		return 0
	var w = b.get("_worn")
	if not (w is Dictionary):
		return 0
	var n := 0
	for pair in TYPES[key]["items"]:
		var slot := StringName(pair[0])
		var kind := int(pair[1])
		for k in w:
			var it = w[k]
			if it == null:
				continue
			if int(it.get("kind")) == kind or str(k) == str(slot):
				n += 1
				break
	return n

func _apply_one(key: String) -> bool:
	var b = api.body()
	if b == null:
		return false
	var items: Array = TYPES[key]["items"]
	for pair in items:
		var slot := StringName(pair[0])
		if _has_item(b, slot):
			continue
		var kind := int(pair[1])
		var adv := int(pair[2]) if pair.size() > 2 else 0
		var navy := int(pair[3]) if pair.size() > 3 else 0
		if _equip(b, slot, kind, adv, navy):
			_lock_slot(b, slot)
			applied[key].append(str(slot))
			api.notify("%s项圈 → %s" % [str(TYPES[key]["name"]), str(slot)])
			api.log("cursed collar %s add %s kind=%d" % [key, str(slot), kind])
			return true
	return false

func _has_item(b: Node, slot: StringName) -> bool:
	var w = b.get("_worn")
	if not (w is Dictionary):
		return false
	if slot == &"upper_rope":
		for k in w:
			var it = w[k]
			if it != null and int(it.get("kind")) == 24:
				return true
		return false
	return w.has(slot)

func _equip(b: Node, slot: StringName, kind: int, adv: int, navy: int) -> bool:
	# 与原版工坊一致：先切材质，否则绳/皮革混穿会被身体拒绝
	if b.get("primary_family") != null:
		b.set("primary_family", 4 if kind in [18, 19, 24, 28] else 1)
	if kind == 24 and b.has_method("equip_upper_rope"):
		b.call("equip_upper_rope", 0, 0, 2, 0.8, false)
	elif kind == 20 and b.has_method("equip_egg"):
		b.call("equip_egg", &"anus_inner")
	elif kind == 29 and b.has_method("wear_garter"):
		b.call("wear_garter")
	elif b.has_method("equip_binding"):
		b.call("equip_binding", slot, kind, false, false, bool(adv), bool(navy), 0.8)
	else:
		return false
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	var ok := _has_item(b, slot) or (kind == 24 and _has_item(b, &"upper_rope"))
	if not ok:
		# 全身衣/外层覆盖时，用原版衣柜的 restoring=true 强制装入
		ok = _force_install(b, slot, kind, adv, navy)
	return ok

func _force_install(b: Node, slot: StringName, kind: int, adv: int, navy: int) -> bool:
	var W = load("res://wardrobe.gd")
	if W == null:
		return false
	var w = W.new()
	var slots := []
	for g in W.get_script_constant_map().get("GROUPS", []):
		for s in g:
			slots.append(s)
	w.set("slots", slots)
	var idx: int = slots.find(slot)
	if idx < 0:
		return false
	w.call("install", b, [idx, kind, adv, navy, 0], true)
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	return _has_item(b, slot) or (kind == 24 and _has_item(b, &"upper_rope"))

func _lock_slot(b: Node, slot: StringName) -> void:
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	var it = w.get(slot)
	if it == null and slot == &"upper_rope":
		for k in w:
			if w[k] != null and int(w[k].get("kind")) == 24:
				it = w[k]
				break
	if it == null:
		return
	if b.has_method("add_lock"):
		b.call("add_lock", slot)
	it.set("has_lock", true)
	it.set("durability", 9999.0)
	it.set("max_durability", 9999.0)
	if it.get("slip_durability") != null:
		it.set("slip_durability", 9999.0)
		it.set("slip_max_durability", 9999.0)

func _enforce(p, b) -> void:
	# 项圈本身：有激活项圈时，脖子上的项圈不能被取下
	var any := false
	for key in TYPES:
		if bool(settings.get(key, true)):
			any = true
			break
	if any:
		var w = b.get("_worn")
		var neck = w.get(&"neck") if w is Dictionary else null
		var is_collar := neck != null and int(neck.get("kind")) == 7
		if neck == null:
			if b.has_method("equip_binding"):
				b.call("equip_binding", &"neck", 7, false, false, false, false, 0.8)
		elif is_collar:
			neck.set_meta(&"modforge_cursed_collar", true)
		# 已生成拘束被强行取下的，补回并重新上锁
		for key in TYPES:
			if not bool(settings.get(key, true)):
				continue
			for slot in applied[key]:
				if not _has_item(b, StringName(slot)):
					_apply_one(key)

func _update_status() -> void:
	if status == null:
		return
	var lines := []
	lines.append("状态：" + ("已发现，项圈生长中" if detected else "休眠（敌人发现后启动）"))
	for key in TYPES:
		if bool(settings.get(key, true)):
			lines.append("%s：行动 %d / 已加 %d 件" % [str(TYPES[key]["name"]), int(counters[key]), applied[key].size()])
	status.text = "\n".join(lines)