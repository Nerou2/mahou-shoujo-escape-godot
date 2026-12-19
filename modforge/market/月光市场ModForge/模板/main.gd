extends Node
# ============================================================================
# 月光工坊 Mod 模板
#
# 用法：
#   1. 复制整个 _模板 文件夹为 02_源码/mods/你的id
#   2. 改 mod.json 的 id / name / version / author / description
#   3. 改下面的 main.gd
#   4. 打包：node 03_工具/make_mfmod.mjs 02_源码/mods/你的id 市场/插件/你的id.mfmod
#
# 生命周期：
#   mod_init(api)  ← 加载时调用一次，保存 api，注册标签页
#   _build(page)   ← 玩家点你注册的标签页时调用，往 page 里加控件
#   _process(dt)   ← 可选，每帧跑；只在你需要持续维持状态时用
# ============================================================================

var api
var page: VBoxContainer
var status: Label
var speed_btn: Button
var speed_on := false
var settings := {"speed_on": false}
var tick := 0.0

func mod_init(a) -> void:
	api = a
	api.log("my_mod loaded")

	# 读取上次保存的设置（没有文件时会返回 null）
	var saved = api.load_json("settings")
	if saved is Dictionary:
		settings = saved
		speed_on = bool(settings.get("speed_on", false))

	# 在顶部注册一个标签页；builder 接收一个 VBoxContainer
	api.add_tab("我的插件", func(p): _build(p))

func _build(p: VBoxContainer) -> void:
	page = p

	var title := Label.new()
	title.text = "我的插件"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)

	var desc := Label.new()
	desc.text = "这是模板页。改 mod.json 和 main.gd，打包成 .mfmod 就能安装。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	p.add_child(grid)

	var state_btn := _btn("查看状态")
	state_btn.pressed.connect(_show_state)
	grid.add_child(state_btn)

	speed_btn = _btn("加速：关")
	speed_btn.pressed.connect(_toggle_speed)
	grid.add_child(speed_btn)

	var save_btn := _btn("保存设置")
	save_btn.pressed.connect(_save_settings)
	grid.add_child(save_btn)

	var reset_btn := _btn("恢复 64")
	reset_btn.pressed.connect(_reset_speed)
	grid.add_child(reset_btn)

	status = Label.new()
	status.text = "就绪。进入游戏后点「查看状态」。"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)

	_update_speed_btn()

# 一个简单的按钮工厂：统一高度/配色，手机上也好点
func _btn(text: String, w: float = 150.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 52)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color("e8eefc"))
	b.add_theme_color_override("font_pressed_color", Color("ffe6a6"))
	var normal := _box(Color("1a2a44"), Color("3c5b86"))
	b.add_theme_stylebox_override("normal", normal)
	var hover := _box(Color("244066"), Color("6a94c8"))
	b.add_theme_stylebox_override("hover", hover)
	var pressed := _box(Color("355c8e"), Color("9fc3ff"))
	b.add_theme_stylebox_override("pressed", pressed)
	return b

func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _show_state() -> void:
	var p = api.player()
	if p == null:
		status.text = "还没有进入游戏：先「开始白给」或进联机房间。"
		return
	var b = api.body()
	var worn := 0
	if b != null:
		var w = b.get("_worn")
		if w is Dictionary:
			worn = w.size()
	status.text = "体力 %s/%s  魔力 %s  速度 %s  拘束 %d 件" % [
		str(p.get("stamina")), str(p.get("stamina_limit")),
		str(p.get("mana")), str(p.get("speed")), worn]
	api.log(status.text)

func _toggle_speed() -> void:
	var p = api.player()
	if p == null:
		api.notify("先进入游戏再开加速")
		return
	speed_on = not speed_on
	p.set("speed", 160.0 if speed_on else 64.0)
	settings["speed_on"] = speed_on
	_update_speed_btn()
	api.notify("加速：" + ("开" if speed_on else "关"))

func _reset_speed() -> void:
	var p = api.player()
	if p != null:
		p.set("speed", 64.0)
	speed_on = false
	settings["speed_on"] = false
	_update_speed_btn()
	api.notify("速度已恢复 64")

func _update_speed_btn() -> void:
	if speed_btn != null and is_instance_valid(speed_btn):
		speed_btn.text = "加速：开" if speed_on else "加速：关"

func _save_settings() -> void:
	api.save_json("settings", settings)
	status.text = "设置已保存：user://modforge/data/my_mod/settings.json"
	api.notify("设置已保存")

# 可选：让加速持续生效（游戏某些状态会重置 speed）。
# 不需要就删掉这个函数。
func _process(dt: float) -> void:
	if not speed_on:
		return
	tick += dt
	if tick < 0.2:
		return
	tick = 0.0
	var p = api.player()
	if p != null:
		p.set("speed", 160.0)

# ----------------------------------------------------------------------------
# 更多写法（取消注释后自己改）：
#
# 1) 找游戏节点（脚本路径以 .gd 结尾）：
#    var patrols = api.find_all("factory/patrol.gd")
#    var stage = api.find_one("pixel_top/stage.gd")
#
# 2) 给角色戴眼罩（需要进入游戏/房间，kind 3 = 眼罩）：
#    var b = api.body()
#    if b != null:
#        b.call("equip_binding", &"eyes", 3, false, false, false, false, 0.8)
#
# 3) 取下某部位：
#    b.call("unlock", &"eyes")
#    b.call("take_off", &"eyes")
#
# 4) 读取拘束：
#    var w = b.get("_worn")
#    if w is Dictionary: print(w.keys())
# ----------------------------------------------------------------------------