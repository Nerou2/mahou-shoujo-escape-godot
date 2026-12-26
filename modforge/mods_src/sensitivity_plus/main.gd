extends Node
# 全身敏感 · 开局选点
# 5 处敏感按“特质”方式点选；开局自动把角色 build 写成所选值，并可补点数。
# 注意：这是运行时 build 覆盖；原生天赋界面里的预览仍按原配置显示。

var api
var page: VBoxContainer
var status: Label
var all_box: CheckBox
var point_box: CheckBox
var site_boxes := {}
var settings := {
	"all": true,
	"extra_points": true,
	"sites": {"nipples": true, "vagina": true, "anus": true, "thigh_root": true, "sole": true}
}
var last_player

const SITES := ["nipples", "vagina", "anus", "thigh_root", "sole"]
const SITE_NAMES := {
	"nipples": "乳头", "vagina": "小穴", "anus": "后庭",
	"thigh_root": "腿根", "sole": "足底"
}

func mod_init(a) -> void:
	api = a
	var saved = api.load_json("settings")
	if saved is Dictionary:
		settings["all"] = bool(saved.get("all", true))
		settings["extra_points"] = bool(saved.get("extra_points", true))
		if saved.get("sites") is Dictionary:
			for k in SITES:
				settings["sites"][k] = bool(saved["sites"].get(k, true))
	api.add_tab("敏感特质", func(p): _build(p))
	set_process(true)
	api.log("sensitivity_plus loaded")

func _build(p: VBoxContainer) -> void:
	page = p
	var title := Label.new()
	title.text = "全身敏感 · 开局选点"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "像特质一样点选；进入游戏后自动写入当前角色。原生天赋界面不会预览这里的选择。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)

	all_box = CheckBox.new()
	all_box.text = "全身敏感满级（5 处全点）"
	all_box.set_pressed_no_signal(bool(settings["all"]))
	all_box.toggled.connect(_on_all)
	p.add_child(all_box)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	p.add_child(grid)
	for key in SITES:
		var cb := CheckBox.new()
		cb.text = "%s 敏感满级" % SITE_NAMES[key]
		cb.set_pressed_no_signal(bool(settings["sites"].get(key, true)))
		cb.toggled.connect(_on_site.bind(key))
		grid.add_child(cb)
		site_boxes[key] = cb

	point_box = CheckBox.new()
	point_box.text = "额外天赋点（点数 10/10/10）"
	point_box.set_pressed_no_signal(bool(settings["extra_points"]))
	point_box.toggled.connect(_on_points)
	p.add_child(point_box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var apply := Button.new()
	apply.text = "应用到当前角色"
	apply.custom_minimum_size = Vector2(200, 52)
	apply.pressed.connect(_apply_now)
	row.add_child(apply)
	var save := Button.new()
	save.text = "保存设置"
	save.custom_minimum_size = Vector2(160, 52)
	save.pressed.connect(_save)
	row.add_child(save)

	status = Label.new()
	status.text = "设置会在进入游戏后自动应用。"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_refresh_enabled()

func _on_all(on: bool) -> void:
	settings["all"] = on
	_refresh_enabled()

func _on_site(on: bool, key: String) -> void:
	settings["sites"][key] = on

func _on_points(on: bool) -> void:
	settings["extra_points"] = on

func _refresh_enabled() -> void:
	for k in site_boxes:
		if site_boxes[k] is CheckBox:
			site_boxes[k].disabled = bool(settings["all"])

func _save() -> void:
	api.save_json("settings", settings)
	if status != null:
		status.text = "设置已保存。"
	api.notify("全身敏感设置已保存")

func _apply_now() -> void:
	var p = api.player()
	if p == null:
		if status != null:
			status.text = "先进入游戏。"
		return
	_apply_to(p)
	_save()

func _apply_to(p) -> void:
	var build = p.get("build")
	if build == null:
		if status != null:
			status.text = "找不到 player.build。"
		return
	var cap := 3
	var ts = load("res://player/talent_build.gd")
	if ts != null and ts.has_method("get_script_constant_map"):
		var m: Dictionary = ts.get_script_constant_map()
		cap = int(m.get("SENSITIVITY_CAP", 3))
	var sens = build.get("sensitivity")
	if not (sens is Dictionary):
		sens = {}
	for key in SITES:
		var on := bool(settings["all"]) or bool(settings["sites"].get(key, false))
		sens[key] = cap if on else 0
	build.set("sensitivity", sens)
	if bool(settings["extra_points"]):
		build.set("points", Vector3i(10, 10, 10))
	if build.has_signal("changed"):
		build.emit_signal("changed")
	if status != null:
		status.text = "已应用：%s；cap=%d；点数 10/10/10" % [
			", ".join(SITES.filter(func(k): return bool(settings["all"]) or bool(settings["sites"].get(k, false)))), cap]
	api.log(status.text if status != null else "sensitivity applied")

func _process(_dt: float) -> void:
	var p = api.player()
	if p == null or p == last_player:
		return
	last_player = p
	_apply_to(p)