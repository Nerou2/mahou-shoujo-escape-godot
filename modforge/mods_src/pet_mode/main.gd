extends Node
# 宠物模式
# 敌人发现你后启动；趴在地方能动；胸部/下身玩具塞满、上锁、耐久 9999。
# 站起来 -> 绳索+眼罩+口球（最严格绳索组合）并强制趴下。
# 启动后敌人不抓你。

var api
var status: Label
var on_box: CheckBox
var active := false
var detected := false
var last_player
var tick := 0.0
var stood_recently := false

const TOYS := [
	["nipples", 25, 0, 0],
	["egg_1", 20, 0, 0],
	["egg_2", 20, 1, 0],
	["egg_3", 20, 1, 0],
	["vagina_outer", 28, 0, 0]
]
const PUNISH := [
	["upper_rope", 24, 0, 0],
	["eyes", 3, 0, 0],
	["mouth", 2, 0, 0],
	["wrist_rope", 18, 0, 0],
	["mid_thigh", 18, 0, 0],
	["above_knee", 18, 0, 0],
	["below_knee", 18, 0, 0],
	["ankle", 18, 0, 0]
]

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		active = bool(saved.get("active", false))
	api.add_tab("宠物模式", func(p): _build(p))
	set_process(true)
	api.log("pet_mode loaded")

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "宠物模式"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "敌人发现你后启动：趴地爬行，胸部/下身玩具锁满、最高难度。站起来会被绳索+眼罩+口球强制趴下；启动后敌人不会抓你。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	on_box = CheckBox.new()
	on_box.text = "启用宠物模式"
	on_box.set_pressed_no_signal(active)
	on_box.toggled.connect(_on_toggle)
	p.add_child(on_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var start := Button.new()
	start.text = "立即进入宠物模式"
	start.custom_minimum_size = Vector2(220, 52)
	start.pressed.connect(_force_start)
	row.add_child(start)
	var clear := Button.new()
	clear.text = "解除宠物模式"
	clear.custom_minimum_size = Vector2(180, 52)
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
	detected = false
	_save()
	_update_status()

func _save() -> void:
	api.save_json("settings", {"active": active})

func _force_start() -> void:
	active = true
	detected = true
	if on_box != null:
		on_box.set_pressed_no_signal(true)
	_save()
	_apply_pet()
	_update_status()
	api.notify("宠物模式已启动（测试）")

func _clear_all() -> void:
	active = false
	detected = false
	if on_box != null:
		on_box.set_pressed_no_signal(false)
	_save()
	var b = api.body()
	if b == null:
		return
	var slots := []
	for row in TOYS:
		slots.append(StringName(row[0]))
	for row in PUNISH:
		slots.append(StringName(row[0]))
	for s in slots:
		if b.has_method("release_by_ally"):
			b.call("release_by_ally", s)
		var w = b.get("_worn")
		if w is Dictionary and w.has(s):
			w.erase(s)
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	var p = api.player()
	if p != null and p.has_method("apply_fitted_posture"):
		p.call("apply_fitted_posture", p.Posture.STANDING, p.global_position)
	_update_status()
	api.notify("宠物模式已解除")

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		detected = false
		stood_recently = false
	if not active:
		return
	tick += dt
	if tick < 0.25:
		return
	tick = 0.0
	if not detected:
		# 敌人发现前不启动、也不清警戒
		if _enemy_found():
			detected = true
			api.notify("敌人发现了你：宠物模式启动")
			api.log("pet detected")
			_apply_pet()
			_update_status()
		return
	_pacify()
	_apply_pet()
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

func _apply_pet() -> void:
	var p = api.player()
	var b = api.body()
	if p == null or b == null:
		return
	# 站起来就惩罚（只提示一次，防止刷屏）
	var posture = p.get("posture")
	var supine = p.Posture.SUPINE
	if posture != null and int(posture) != int(supine):
		_apply_punish()
		if not stood_recently:
			stood_recently = true
			api.notify("站起来被发现了：绳索+眼罩+口球，趴下")
			api.log("pet punished for standing")
		# 普通角色没有 enter_crawl，直接用原生姿势接口
		if p.has_method("apply_fitted_posture"):
			p.call("apply_fitted_posture", supine, p.global_position)
		elif p.has_method("enter_crawl"):
			p.call("enter_crawl")
	else:
		stood_recently = false
	# 玩具：全身衣会盖住玩具槽，先暂时收起全身衣，塞好玩具再穿回
	var suit_was_present := false
	var w0 = b.get("_worn")
	if w0 is Dictionary and w0.has(&"suit"):
		for row in TOYS:
			if not _has(b, StringName(row[0])):
				suit_was_present = true
				w0.erase(&"suit")
				if b.has_method("_refresh_equipment"):
					b.call("_refresh_equipment")
				api.log("pet suit stashed for toys")
				break
	for row in TOYS:
		var slot := StringName(row[0])
		if not _has(b, slot):
			var ok := _equip(b, slot, int(row[1]), 0, 0)
			if not ok:
				api.log("pet toy fail slot=%s kind=%d" % [str(slot), int(row[1])])
		_lock(b, slot)
	if suit_was_present:
		_equip(b, &"suit", 15, 0, 0)
		_lock(b, &"suit")
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")

func _apply_punish() -> void:
	var b = api.body()
	if b == null:
		return
	for row in PUNISH:
		var slot := StringName(row[0])
		if not _has(b, slot):
			_equip(b, slot, int(row[1]), 0, 0)
		_lock(b, slot)
	stood_recently = true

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

func _has(b: Node, slot: StringName) -> bool:
	var w = b.get("_worn")
	if not (w is Dictionary):
		return false
	if slot == &"upper_rope":
		for k in w:
			if w[k] != null and int(w[k].get("kind")) == 24:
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
		var site := 1 if slot == &"egg_2" or slot == &"egg_3" else 0
		var key = b.call("equip_egg", &"vagina_inner" if site == 1 else &"anus_inner")
		var w = b.get("_worn")
		if w is Dictionary and key != null and str(key) != "" and key != slot:
			if w.has(key):
				w[slot] = w[key]
				w.erase(key)
				b.call("_refresh_equipment")
	elif b.has_method("equip_binding"):
		b.call("equip_binding", slot, kind, false, false, bool(adv), bool(navy), 0.8)
	else:
		return false
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	return _has(b, slot)

func _lock(b: Node, slot: StringName) -> void:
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
	var pose := str(p.get("posture"))
	var state := "关"
	if active:
		state = "已启动" if detected else "等待敌人发现"
	status.text = "宠物模式：%s　姿势：%s　拘束：%d 件%s" % [
		state, pose, n,
		"（刚站起来被惩罚）" if stood_recently else ""]