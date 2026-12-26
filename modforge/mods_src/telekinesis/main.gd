extends Node
# 念动力 · 熟练度阶梯
# Lv0 初识：和旧版一样，只远程抓地面物品
# Lv1 牵引：远程搜未上锁的箱柜
# Lv2 巧手：远程解锁门/箱柜（高级开锁术）
# Lv3 代手：双手被绑也能搜上锁箱柜，范围提升
# Lv4 分神：一次搜多件，范围再提升
# Lv5 念动大师：全场景范围，开锁不需要视线
# 所有操作只作用于地面/箱柜/门，不会解开自己身上的拘束。

var api
var status: Label
var lv_label: Label
var ability_label: Label
var xp_bar: ProgressBar
var btn_box: Button
var btn_unlock: Button
var active := true
var auto_unlock := true
var xp := 0
var level := 0
var tick := 0.0
var last_player

const XP_LEVELS := [0, 4, 10, 22, 40, 65]
const LEVEL_NAMES := ["初识", "牵引", "巧手", "代手", "分神", "念动大师"]
const RANGES := [4096.0, 1800.0, 2200.0, 2800.0, 3400.0, 4096.0]

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		active = bool(saved.get("active", true))
		auto_unlock = bool(saved.get("auto_unlock", true))
		xp = int(saved.get("xp", 0))
	level = _level_for_xp(xp)
	api.add_tab("念动力", func(p): _build(p))
	set_process(true)
	api.log("telekinesis loaded xp=%d level=%d" % [xp, level])

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "念动力 · 熟练度"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "前期和旧版一样，只能远程抓地面物品。每次成功使用增加熟练度，逐步解锁搜箱、开锁、代手、分神、大师。所有操作只作用于地面/箱柜/门，不会解开自己身上的拘束。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)

	lv_label = Label.new()
	lv_label.text = "Lv0 初识 · 熟练度 0/4"
	lv_label.add_theme_font_size_override("font_size", 19)
	lv_label.add_theme_color_override("font_color", Color("ffd36b"))
	p.add_child(lv_label)
	xp_bar = ProgressBar.new()
	xp_bar.custom_minimum_size = Vector2(0, 14)
	xp_bar.show_percentage = false
	xp_bar.max_value = 4
	xp_bar.value = 0
	p.add_child(xp_bar)

	var on := CheckBox.new()
	on.text = "启用念动力（自动补控制器）"
	on.set_pressed_no_signal(active)
	on.toggled.connect(_on_active)
	p.add_child(on)
	var unlock := CheckBox.new()
	unlock.text = "自动解锁全部法术（含高级开锁术）"
	unlock.set_pressed_no_signal(auto_unlock)
	unlock.toggled.connect(_on_unlock)
	p.add_child(unlock)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	p.add_child(row1)
	var grab := Button.new()
	grab.text = "抓取最近物品"
	grab.custom_minimum_size = Vector2(160, 50)
	grab.pressed.connect(_grab_nearest)
	row1.add_child(grab)
	btn_box = Button.new()
	btn_box.text = "远程搜箱"
	btn_box.custom_minimum_size = Vector2(140, 50)
	btn_box.pressed.connect(_loot_nearest)
	row1.add_child(btn_box)
	btn_unlock = Button.new()
	btn_unlock.text = "远程开锁"
	btn_unlock.custom_minimum_size = Vector2(140, 50)
	btn_unlock.pressed.connect(_unlock_nearest)
	row1.add_child(btn_unlock)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	p.add_child(row2)
	var any := Button.new()
	any.text = "远程交互（自动）"
	any.custom_minimum_size = Vector2(180, 50)
	any.pressed.connect(_remote_interact)
	row2.add_child(any)
	var reset := Button.new()
	reset.text = "重置熟练度"
	reset.custom_minimum_size = Vector2(130, 50)
	reset.pressed.connect(_reset_xp)
	row2.add_child(reset)
	var save := Button.new()
	save.text = "保存"
	save.custom_minimum_size = Vector2(100, 50)
	save.pressed.connect(_save)
	row2.add_child(save)

	ability_label = Label.new()
	ability_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(ability_label)
	status = Label.new()
	status.text = "等待进入游戏……"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_refresh_ui()

func _on_active(v: bool) -> void:
	active = v
	_save()
	_update_status()

func _on_unlock(v: bool) -> void:
	auto_unlock = v
	_save()
	_ensure()

func _save() -> void:
	api.save_json("settings", {"active": active, "auto_unlock": auto_unlock, "xp": xp})

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		_ensure()
	if not active:
		return
	tick += dt
	if tick < 1.0:
		return
	tick = 0.0
	_ensure()

func _ensure() -> void:
	var p = api.player()
	if p == null:
		return
	if auto_unlock and not bool(p.get("debug_all_spells")):
		p.set("debug_all_spells", true)
	if level >= 2:
		_ensure_unlock_spell(p)
	var esc = p.get("escape")
	if esc == null:
		return
	if esc.get("telekinesis") != null:
		return
	var st = api.find_one("pixel_top/stage.gd")
	if st == null:
		return
	var loot = st.get("loot")
	if loot == null:
		return
	var script = load("res://shared_control.gd")
	if script == null:
		return
	var tk = script.new(st.get("perception"))
	tk.set("stock", loot)
	esc.set("telekinesis", tk)
	api.log("telekinesis controller installed")

func _ensure_unlock_spell(p) -> void:
	var build = p.get("build")
	if build == null:
		return
	var spell = load("res://player/remote_spell.tres")
	if spell == null:
		return
	var loadout = build.get("loadout")
	if loadout is Array and not loadout.has(spell):
		loadout.append(spell)
		if build.has_signal("changed"):
			build.emit_signal("changed")

func _grab_nearest() -> void:
	var p = api.player()
	if p == null:
		_notify("先进入游戏")
		return
	var st = api.find_one("pixel_top/stage.gd")
	if st == null:
		_notify("找不到工厂场景")
		return
	var holder = st.get_node_or_null("GroundItems")
	if holder == null:
		_notify("当前场景没有地面物品")
		return
	var best = null
	var best_d := _range()
	for c in holder.get_children():
		if c.get("item") == null:
			continue
		var d: float = p.global_position.distance_to(c.global_position)
		if d < best_d:
			best_d = d
			best = c
	if best == null:
		_notify("附近 %.0f 内没有可抓取物品" % _range())
		return
	var item = best.get("item")
	var loot = st.get("loot")
	var req_ok := false
	var cb := Callable(self, "_take").bind(best)
	if loot != null and loot.has_method("request"):
		req_ok = bool(loot.call("request", best, item, true, cb))
		if req_ok:
			_notify("念动力：抓取中（距离 %d）" % int(best_d))
			_update_status()
			return
	var took := _take(best)
	api.log("telekinesis request=%s take=%s" % [str(req_ok), str(took)])
	if not took:
		_notify("背包已满或该物品不可抓取")
	_update_status()

func _take(ground) -> bool:
	var p = api.player()
	if p == null or ground == null or ground.get("item") == null:
		return false
	if ground.has_method("take"):
		var r = ground.call("take")
		if bool(r) or ground.get("item") == null:
			_add_xp(1)
			return true
	if ground.has_method("finish_remote_pickup"):
		ground.call("finish_remote_pickup")
		if ground.get("item") == null:
			_add_xp(1)
			return true
	var item = ground.get("item")
	var inv = p.get("inventory")
	if inv == null or not inv.has_method("receive"):
		return false
	inv.call("receive", item)
	if not _contains(inv, item):
		return false
	ground.set("item", null)
	ground.queue_free()
	if inv.has_signal("changed"):
		inv.emit_signal("changed")
	_add_xp(1)
	return true

func _contains(inv, item) -> bool:
	if inv == null or item == null or not inv.has_method("item_at"):
		return true
	for i in 4:
		if inv.call("item_at", i) == item:
			return true
	return false

func _loot_nearest() -> void:
	if level < 1:
		_notify("熟练度不足：Lv1「牵引」才能远程搜箱")
		return
	var p = api.player()
	var st = api.find_one("pixel_top/stage.gd")
	var box = _find_box(p, st)
	if box == null:
		_notify("附近没有可远程搜的箱柜")
		return
	var arr = box.get("loot")
	if not (arr is Array) or arr.is_empty():
		_notify("这个箱柜已经空了")
		return
	var max_take := 5 if level >= 4 else 1
	var moved := 0
	var dropped := 0
	while moved < max_take and not arr.is_empty():
		var item = arr[0]
		if item == null:
			break
		if _give_item(p, st, item):
			arr.pop_front()
			moved += 1
			if not _contains(p.get("inventory"), item):
				dropped += 1
		else:
			break
	if moved <= 0:
		_notify("背包已满，且脚下无法放置")
		return
	box.set("searched", arr.is_empty())
	if st.has_method("_refresh_counter"):
		st.call("_refresh_counter")
	var perc = st.get("perception")
	if perc != null and perc.has_method("contents_changed"):
		perc.call("contents_changed", box)
	_add_xp(moved * 2)
	_notify("远程搜箱：%d 件%s" % [moved, "（%d 件放在脚下）" % dropped if dropped > 0 else ""])
	api.log("telekinesis loot box moved=%d dropped=%d" % [moved, dropped])

func _find_box(p, st):
	if p == null or st == null:
		return null
	var list = st.get("containers")
	if not (list is Array):
		return null
	var best = null
	var best_d := _range()
	for box in list:
		if box == null or not (box is Node2D):
			continue
		var arr = box.get("loot")
		if not (arr is Array) or arr.is_empty():
			continue
		var door = box.get("door")
		if level < 3 and door != null and bool(door.get("has_lock")):
			continue
		var d: float = p.global_position.distance_to(box.global_position)
		if d < best_d:
			best_d = d
			best = box
	return best

func _give_item(p, st, item) -> bool:
	var inv = p.get("inventory") if p != null else null
	if inv != null and inv.has_method("receive"):
		inv.call("receive", item)
		if _contains(inv, item):
			if inv.has_signal("changed"):
				inv.emit_signal("changed")
			return true
	if st != null and st.has_method("_spawn"):
		var node = st.call("_spawn", item, p.global_position)
		if node != null:
			return true
	return _drop_ground(st, p, item)

func _drop_ground(st, p, item) -> bool:
	if st == null or p == null:
		return false
	var holder = st.get_node_or_null("GroundItems")
	if holder == null:
		return false
	var script = load("res://factory/ground_pickup.gd")
	if script == null:
		return false
	var g = script.new()
	holder.add_child(g)
	g.global_position = p.global_position
	g.set("item", item)
	if p.has_method("support_height_at"):
		g.set("_support_height", Callable(p, "support_height_at"))
	if g.has_method("_settle"):
		g.call("_settle")
	g.set("patrol_delay", 2.0)
	if st.has_method("_register_ground"):
		st.call("_register_ground", g)
	return true

func _unlock_nearest() -> void:
	if level < 2:
		_notify("熟练度不足：Lv2「巧手」才能远程开锁")
		return
	var p = api.player()
	var target = _find_door(p)
	if target == null:
		_notify("附近没有可远程解锁的门/箱柜")
		return
	var spell = load("res://player/remote_spell.tres")
	if spell != null and p.has_method("cast_spell"):
		p.call("cast_spell", spell, &"", target, &"", Vector2.INF)
		if bool(p.get("casting")) or not bool(target.get("has_lock")):
			_add_xp(5)
			_notify("远程开锁：正在施放高级开锁术")
			return
	if target.has_method("unlock") and bool(target.call("unlock", "")):
		_add_xp(5)
		_notify("远程开锁：已打开")
		return
	_notify("开锁失败：需要高级开锁术/魔力，或目标需要密码")

func _find_door(p):
	if p == null:
		return null
	var f = api.find_one("factory.gd")
	if f == null:
		f = api.find_one("factory/factory.gd")
	if f == null:
		return null
	var list = f.get("openables")
	if not (list is Array):
		return null
	var best = null
	var best_d := _range()
	for t in list:
		if t == null or not (t is Node2D):
			continue
		if not bool(t.get("has_lock")):
			continue
		var magic = t.get("allows_magic")
		if magic != null and not bool(magic):
			continue
		var d: float = p.global_position.distance_to(t.global_position)
		if d >= best_d:
			continue
		if level < 5 and f.has_method("lock_visible") and not bool(f.call("lock_visible", t)):
			continue
		best_d = d
		best = t
	return best

func _remote_interact() -> void:
	if level >= 2 and _find_door(api.player()) != null:
		_unlock_nearest()
		return
	if level >= 1 and _find_box(api.player(), api.find_one("pixel_top/stage.gd")) != null:
		_loot_nearest()
		return
	_grab_nearest()

func _level_for_xp(v: int) -> int:
	var lv := 0
	for i in XP_LEVELS.size():
		if v >= int(XP_LEVELS[i]):
			lv = i
	return lv

func _xp_next() -> int:
	if level >= XP_LEVELS.size() - 1:
		return int(XP_LEVELS[XP_LEVELS.size() - 1])
	return int(XP_LEVELS[level + 1])

func _range() -> float:
	return float(RANGES[clampi(level, 0, RANGES.size() - 1)])

func _add_xp(n: int) -> void:
	if n <= 0:
		return
	var old := level
	xp += n
	level = _level_for_xp(xp)
	_save()
	if level > old:
		api.notify("念动力熟练度提升：Lv%d %s" % [level, LEVEL_NAMES[level]])
		api.log("telekinesis level up %d xp=%d" % [level, xp])
	_update_status()

func _reset_xp() -> void:
	xp = 0
	level = 0
	_save()
	_refresh_ui()
	_notify("念动力熟练度已重置")

func _refresh_ui() -> void:
	if lv_label != null:
		lv_label.text = "Lv%d %s · 熟练度 %d/%d" % [level, LEVEL_NAMES[level], xp, _xp_next()]
	if xp_bar != null:
		xp_bar.max_value = _xp_next()
		xp_bar.value = xp
	if btn_box != null:
		btn_box.disabled = level < 1
		btn_box.tooltip_text = "Lv1 牵引解锁"
	if btn_unlock != null:
		btn_unlock.disabled = level < 2
		btn_unlock.tooltip_text = "Lv2 巧手解锁"
	if ability_label != null:
		var lines := []
		for i in LEVEL_NAMES.size():
			var state := "已解锁" if level >= i else "未解锁"
			lines.append("Lv%d %s：%s" % [i, LEVEL_NAMES[i], state])
		ability_label.text = "\n".join(lines)
		ability_label.add_theme_font_size_override("font_size", 13)
		ability_label.add_theme_color_override("font_color", Color("9fb2d0"))

func _update_status() -> void:
	_refresh_ui()
	if status == null:
		return
	var p = api.player()
	if p == null:
		status.text = "等待进入游戏……"
		return
	var esc = p.get("escape")
	var has_tk := esc != null and esc.get("telekinesis") != null
	var b = api.body()
	var bound := false
	var carea = b.get("hands_bound") if b != null else null
	if carea != null:
		bound = bool(carea)
	status.text = "Lv%d %s　熟练度 %d/%d　控制器：%s　双手：%s" % [
		level, LEVEL_NAMES[level], xp, _xp_next(),
		"就绪" if has_tk else "缺失",
		"被绑（Lv3 可代手）" if bound and level < 3 else ("被绑·代手中" if bound else "自由")]

func _notify(t: String) -> void:
	api.notify(t)
	if status != null:
		status.text = t