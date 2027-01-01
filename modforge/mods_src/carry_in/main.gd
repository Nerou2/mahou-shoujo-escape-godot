extends Node
# 携带外部道具：复用原版 field_items.make 生成原生道具，优先放背包，否则放附近箱子。

var api
var status: Label
var counts := [1, 1, 1, 0, 0]
var active := false
var last_player
var given := false

const LABELS := ["绳子", "皮革束带", "口球", "玩具", "白布口塞"]

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		var c = saved.get("counts")
		if c is Array and c.size() == 5:
			for i in 5:
				counts[i] = int(c[i])
		active = bool(saved.get("active", false))
	api.add_tab("携带道具", func(p): _build(p))
	set_process(true)
	api.log("carry_in loaded")

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "携带外部道具"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "用原版野外补给生成道具；背包有空位就进背包，否则放进附近箱子。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	p.add_child(grid)
	for k in 5:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := Label.new()
		lbl.text = LABELS[k]
		lbl.custom_minimum_size = Vector2(120, 0)
		row.add_child(lbl)
		var sp := SpinBox.new()
		sp.min_value = 0
		sp.max_value = 10
		sp.value = counts[k]
		sp.custom_minimum_size = Vector2(120, 0)
		sp.value_changed.connect(_on_count.bind(k))
		row.add_child(sp)
		grid.add_child(row)
	var on := CheckBox.new()
	on.text = "进入游戏自动发放一次"
	on.set_pressed_no_signal(active)
	on.toggled.connect(_on_active)
	p.add_child(on)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	p.add_child(row2)
	var give := Button.new()
	give.text = "立即发放"
	give.custom_minimum_size = Vector2(150, 52)
	give.pressed.connect(_give)
	row2.add_child(give)
	var save := Button.new()
	save.text = "保存"
	save.custom_minimum_size = Vector2(100, 52)
	save.pressed.connect(_save)
	row2.add_child(save)
	status = Label.new()
	status.text = "等待进入游戏……"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_update_status()

func _on_count(v: float, k: int) -> void:
	counts[k] = int(v)
	_save()

func _on_active(v: bool) -> void:
	active = v
	_save()

func _save() -> void:
	api.save_json("settings", {"active": active, "counts": counts})

func _process(_dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		given = false
	if active and not given:
		given = true
		_give()

func _give() -> void:
	var p = api.player()
	if p == null:
		return
	var FI = load("res://field_items.gd")
	if FI == null:
		_notify("找不到 field_items.gd")
		return
	var st = api.find_one("pixel_top/stage.gd")
	var inv = p.get("inventory")
	var n := 0
	var ground_n := 0
	var box_n := 0
	for k in 5:
		for i in counts[k]:
			var item = FI.make(k)
			if item == null:
				continue
			if _to_inventory(inv, item):
				n += 1
			elif _to_ground(st, p, item):
				ground_n += 1
			elif _to_box(st, item):
				box_n += 1
	if n + ground_n + box_n == 0:
		_notify("没有可发放的道具（数量为 0，或背包/箱子都满）")
		return
	api.notify("携带道具：背包 +%d，地面 +%d，箱子 +%d" % [n, ground_n, box_n])
	api.log("carry_in give inv=%d ground=%d box=%d" % [n, ground_n, box_n])
	_update_status()

func _to_inventory(inv, item) -> bool:
	if inv == null or not inv.has_method("receive"):
		return false
	if inv.has_method("can_receive") and not bool(inv.call("can_receive", item)):
		return false
	inv.call("receive", item)
	if inv.has_signal("changed"):
		inv.emit_signal("changed")
	return true

func _to_ground(st, p, item) -> bool:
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

func _to_box(st, item) -> bool:
	if st == null:
		return false
	var list = st.get("containers")
	if not (list is Array):
		return false
	for box in list:
		if box == null:
			continue
		var loot = box.get("loot")
		if loot is Array:
			loot.append(item)
			if st.has_method("_refresh_counter"):
				st.call("_refresh_counter")
			var perc = st.get("perception")
			if perc != null and perc.has_method("contents_changed"):
				perc.call("contents_changed", box)
			return true
	return false

func _update_status() -> void:
	if status == null:
		return
	var p = api.player()
	if p == null:
		status.text = "等待进入游戏……"
		return
	var inv = p.get("inventory")
	var free := false
	if inv != null and inv.has_method("has_empty_slot"):
		free = bool(inv.call("has_empty_slot"))
	status.text = "自动发放：%s　背包空位：%s　配置：%d/%d/%d/%d/%d" % [
		"开" if active else "关", "有" if free else "满",
		counts[0], counts[1], counts[2], counts[3], counts[4]]

func _notify(t: String) -> void:
	api.notify(t)
	if status != null:
		status.text = t
