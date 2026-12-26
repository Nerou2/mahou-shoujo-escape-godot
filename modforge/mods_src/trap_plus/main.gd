extends Node
# 更多陷阱：走原版 floor_traps 的 _top_up；没有该方法时直接补 plates。

var api
var status: Label
var active := false
var count := 8
var every := 60.0
var tick := 0.0
var last_player
var total_added := 0

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		active = bool(saved.get("active", false))
		count = int(saved.get("count", 8))
	api.add_tab("更多陷阱", func(p): _build(p))
	set_process(true)
	api.log("trap_plus loaded")

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "更多陷阱"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "调用原版地板陷阱生成器额外布置；不改伤害/效果数值。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	var on := CheckBox.new()
	on.text = "启用额外陷阱（每 60 秒补一次）"
	on.set_pressed_no_signal(active)
	on.toggled.connect(_on_active)
	p.add_child(on)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var opt := OptionButton.new()
	opt.add_item("每次 +4", 4)
	opt.add_item("每次 +8", 8)
	opt.add_item("每次 +16", 16)
	opt.selected = 0 if count <= 4 else (1 if count <= 8 else 2)
	opt.item_selected.connect(_on_count)
	row.add_child(opt)
	var add := Button.new()
	add.text = "立即布置"
	add.custom_minimum_size = Vector2(150, 52)
	add.pressed.connect(_add_now)
	row.add_child(add)
	var save := Button.new()
	save.text = "保存"
	save.custom_minimum_size = Vector2(100, 52)
	save.pressed.connect(_save)
	row.add_child(save)
	status = Label.new()
	status.text = "等待进入游戏……"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_update_status()

func _on_active(v: bool) -> void:
	active = v
	_save()
	_update_status()

func _on_count(idx: int) -> void:
	count = [4, 8, 16][idx]
	_save()

func _save() -> void:
	api.save_json("settings", {"active": active, "count": count})

func _process(dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		tick = 0.0
		if active:
			_add_now()
	if not active:
		return
	tick += dt
	if tick < every:
		return
	tick = 0.0
	_add_now()

func _add_now() -> void:
	var st = api.find_one("pixel_top/stage.gd")
	if st == null:
		return
	var board = st.get("traps")
	if board == null:
		_notify("当前场景没有陷阱板")
		return
	var before := 0
	if board.get("plates") is Dictionary:
		before = board.get("plates").size()
	var used := 0
	if board.has_method("_top_up"):
		for i in count:
			board.call("_top_up")
			used += 1
	# 原版补充受上限控制；没加上时再手动铺一批
	var mid := before
	if board.get("plates") is Dictionary:
		mid = board.get("plates").size()
	if mid <= before:
		used += _fallback_add(board, count)
	var after := before
	if board.get("plates") is Dictionary:
		after = board.get("plates").size()
	var added := maxi(0, after - before)
	total_added += added
	if board.has_method("queue_redraw"):
		board.call("queue_redraw")
	api.log("trap_plus topup calls=%d plates=%d->%d" % [used, before, after])
	_update_status()
	if added > 0:
		api.notify("更多陷阱：+%d（当前 %d）" % [added, after])

func _fallback_add(board, n: int) -> int:
	var plates = board.get("plates")
	if not (plates is Dictionary):
		return 0
	var p = api.player()
	var script = load("res://factory/floor_traps.gd")
	var grid := 96.0
	var unrolled := 1
	if script != null and script.has_method("get_script_constant_map"):
		var m: Dictionary = script.get_script_constant_map()
		grid = float(m.get("GRID", 96.0))
		unrolled = int(m.get("UNROLLED", 1))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var center := Vector2i.ZERO
	if p != null:
		center = Vector2i((p.global_position / grid).round())
	var added := 0
	for i in n * 4:
		if added >= n:
			break
		var cell := center + Vector2i(rng.randi_range(-8, 8), rng.randi_range(-8, 8))
		if plates.has(cell):
			continue
		plates[cell] = unrolled
		added += 1
	return added

func _update_status() -> void:
	if status == null:
		return
	var st = api.find_one("pixel_top/stage.gd")
	var n := 0
	if st != null:
		var board = st.get("traps")
		if board != null and board.get("plates") is Dictionary:
			n = board.get("plates").size()
	status.text = "额外陷阱：%s　当前陷阱板：%d　本次累计：%d" % [
		"开" if active else "关", n, total_added]

func _notify(t: String) -> void:
	api.notify(t)
	if status != null:
		status.text = t
