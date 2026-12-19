extends Node
# ============================================================================
# 月光工坊 ModForge v1.0.0
# 逃出地上工厂 0.3.18 联机版 · PC / Android 通用内置 Mod 框架
#
# 设计目标：
#   1. 一个总面板，触屏可滚动，按钮 >= 48px，不再有小箭头点不到的问题。
#   2. 修改器 31 项全部保留，并修复 0.3.18 的字段/API 兼容。
#   3. 拘束工坊直接读取角色 body 的真实目录（sample_options），
#      不再使用 0.3.2 的残缺 40 部位硬编码表。
#   4. 一键全解锁写入 0.3.18 真正的 user://g2_ 前缀，修复旧工具无效。
#   5. 市场：HTTP 拉取目录、下载 .mfmod、安装/启用/卸载。
#   6. 外部 Mod 加载器：.mfmod（zip）或文件夹，运行时编译，热重载。
# ============================================================================

const VERSION := "1.0.0-0318"
const API_VERSION := 1
const LOG_PATH := "user://modforge.log"
const CFG_PATH := "user://modforge/config.json"
const ENABLED_PATH := "user://modforge/enabled.json"
const MODS_DIR := "user://modforge/mods"
const CACHE_DIR := "user://modforge/cache"
const DATA_DIR := "user://modforge/data"
const DOWNLOAD_DIR := "user://modforge/downloads"

const SKILL_IDS := ["affinity", "balance", "blade", "breath", "contortion", "current", "endurance",
	"eye", "focus", "home", "lucid", "luck", "patience", "power", "pyramid",
	"reserve", "sense", "stride", "swift", "toes", "wave"]
const SPELLS := ["res://player/muscle_spell.tres", "res://player/decoy_spell.tres",
	"res://player/invisible_spell.tres", "res://player/calm_spell.tres",
	"res://player/remote_spell.tres", "res://player/burst_spell.tres",
	"res://player/blade_spell.tres", "res://player/teleport_spell.tres"]
const KIND_NAMES := ["皮带", "细皮带", "口球", "眼罩", "股间皮带", "手铐", "口枷", "项圈", "皮革踝铐", "趾铐",
	"高跟鞋", "单手套", "肩带", "加固单手套", "加固带", "全身拘束衣", "口衔", "震动乳环", "绳索", "细绳",
	"跳蛋", "手指铐", "踝短镣", "踝镣铐", "上身绳缚", "张力环", "胶带(分开)", "胶带(缠一起)", "股绳", "腿环"]

const W_GROUPS := [
	[&"eyes", &"mouth", &"neck"],
	[&"upper_rope", &"armbinder", &"suit", &"mid_upper_arm", &"above_elbow", &"below_elbow",
		&"mid_forearm", &"wrist", &"palm", &"fingers", &"tape_left", &"tape_together",
		&"nipples_outer", &"tape_right", &"shoulder_left", &"shoulder_right", &"wrist_rope",
		&"rope_shoulder_left", &"rope_shoulder_right", &"armbinder_upper_band", &"armbinder_wrist_band"],
	[&"thigh_root", &"mid_thigh", &"above_knee", &"below_knee", &"mid_calf", &"ankle",
		&"sole", &"toes", &"footwear"],
	[&"nipples", &"vagina_outer", &"egg_1", &"egg_2", &"egg_3"]
]
const STRICT_PRESET := [
	["footwear",10,0,0,0,true],
	["tape_right",26,0,0,0,false],
	["tape_left",26,0,0,0,false],
	["tape_together",27,0,0,0,false],
	["nipples",17,0,0,0,true],
	["egg_1",20,0,0,0,true],
	["egg_2",20,1,0,0,true],
	["egg_3",20,1,0,0,true],
	["mouth",6,0,0,1,true],
	["wrist",5,0,0,0,true],
	["ankle",8,0,1,0,true],
	["vagina_outer",4,0,1,0,true],
	["anus",4,0,1,0,true],
	["nipples_outer",0,0,1,0,true],
	["eyes",3,0,0,0,true],
	["neck",7,0,1,0,true],
	["mid_upper_arm",0,0,1,0,true],
	["above_elbow",0,0,1,0,true],
	["below_elbow",0,0,1,0,true],
	["mid_forearm",0,0,1,0,true],
	["thigh_root",0,0,1,0,true],
	["mid_thigh",0,0,1,0,true],
	["above_knee",0,0,1,0,true],
	["below_knee",0,0,1,0,true],
	["mid_calf",0,0,1,0,true],
	["sole",1,0,1,0,true],
	["armbinder_upper_band",14,0,0,0,true],
	["armbinder_wrist_band",14,0,0,0,true],
	["shoulder_left",12,0,0,0,true],
	["shoulder_right",12,0,0,0,true],
	["armbinder",13,0,0,0,true],
	["suit",15,0,0,0,true]
]

const W_CATS := ["头颈", "手胸", "臀腿", "敏感部位"]
const W_NAMES := {
	&"eyes": "眼部", &"mouth": "口部", &"neck": "颈部", &"upper_rope": "上身绳缚",
	&"armbinder": "单手套", &"suit": "全身拘束衣", &"mid_upper_arm": "大臂",
	&"above_elbow": "肘上", &"below_elbow": "肘下", &"mid_forearm": "小臂",
	&"wrist": "手腕", &"palm": "手掌", &"fingers": "手指", &"tape_left": "左手胶带",
	&"tape_together": "双手胶带", &"nipples_outer": "胸部", &"tape_right": "右手胶带",
	&"shoulder_left": "左肩", &"shoulder_right": "右肩", &"wrist_rope": "腕绳",
	&"rope_shoulder_left": "左肩绳", &"rope_shoulder_right": "右肩绳",
	&"armbinder_upper_band": "大臂加固带", &"armbinder_wrist_band": "腕加固带",
	&"thigh_root": "大腿根", &"mid_thigh": "大腿", &"above_knee": "膝上",
	&"below_knee": "膝下", &"mid_calf": "小腿", &"ankle": "脚踝",
	&"sole": "脚掌", &"toes": "脚趾", &"footwear": "鞋履",
	&"nipples": "胸部环", &"vagina_outer": "股间", &"egg_1": "跳蛋1",
	&"egg_2": "跳蛋2", &"egg_3": "跳蛋3"
}

const TR := [
	{"n": "无限体力", "d": "体力保持在当前上限", "g": 0, "one": false},
	{"n": "无限魔力", "d": "魔力保持在当前上限", "g": 0, "one": false},
	{"n": "储存回满", "d": "魔力储存回满", "g": 0, "one": false},
	{"n": "属性拉满", "d": "力量 / 灵巧 20 点", "g": 0, "one": false},
	{"n": "移动加速 x2.5", "d": "速度 64 → 160", "g": 0, "one": false},
	{"n": "隐身", "d": "隐身时间锁定 9999 秒", "g": 0, "one": false},
	{"n": "巡逻暂停", "d": "冻结巡逻单位", "g": 0, "one": false},
	{"n": "法术无冷却", "d": "持续清空法术冷却", "g": 0, "one": false},
	{"n": "快感清零", "d": "快感值归零", "g": 0, "one": false},
	{"n": "不会摔倒", "d": "平衡值归零", "g": 0, "one": false},
	{"n": "拘束自动脱落", "d": "持续清空拘束耐久", "g": 0, "one": false},
	{"n": "强制取下拘束", "d": "直接解锁并脱掉全身拘束", "g": 0, "one": false},
	{"n": "警戒清零锁定", "d": "警戒值持续压到 0", "g": 0, "one": false},
	{"n": "敌人失能", "d": "巡逻不再追击", "g": 0, "one": false},
	{"n": "秒开所有门柜", "d": "移除门柜锁", "g": 0, "one": false},
	{"n": "补门禁卡", "d": "补满当前区域门禁卡", "g": 0, "one": true},
	{"n": "解除押送", "d": "清除押送 / 禁锢状态", "g": 0, "one": false},
	{"n": "传送出口", "d": "传送到关卡出口", "g": 0, "one": true},
	{"n": "传送箱柜", "d": "传送到最近箱柜", "g": 0, "one": true},
	{"n": "一秒脱缚", "d": "耐久清零并强制取下", "g": 0, "one": true},
	{"n": "立即力竭", "d": "体力归零", "g": 1, "one": false},
	{"n": "快感拉满", "d": "快感直接到上限", "g": 1, "one": false},
	{"n": "立刻摔倒", "d": "平衡值拉满", "g": 1, "one": false},
	{"n": "警戒拉满", "d": "警戒压到最高", "g": 1, "one": false},
	{"n": "全图警报", "d": "敌人立刻来抓你", "g": 1, "one": true},
	{"n": "强制收押", "d": "力竭 + 负伤 + 警报 + 送到拘束盒", "g": 1, "one": true},
	{"n": "引来拘束盒", "d": "传送到最近巡逻 / 拘束盒", "g": 1, "one": true},
	{"n": "加固全身拘束", "d": "已有拘束全部加固并上锁", "g": 1, "one": false},
	{"n": "拘束全部上锁", "d": "身上每一件都上锁", "g": 1, "one": false},
	{"n": "锁住行动", "d": "禁止自救 / 移动", "g": 1, "one": false},
	{"n": "耐久拉满", "d": "身上拘束耐久 9999", "g": 1, "one": false},
]

var font: Font
var layer: CanvasLayer
var ui_root: Control
var panel: PanelContainer
var main_vb: VBoxContainer
var head_bar: HBoxContainer
var foot_bar: HBoxContainer
var tab_scroll: ScrollContainer
var tab_bar: HBoxContainer
var nav_scroll: ScrollContainer
var nav_box: VBoxContainer
var nav_wrap: PanelContainer
var body_h: HBoxContainer
var is_pc_ui := false
var content: ScrollContainer
var page_box: VBoxContainer
var status_label: Label
var fab: Button
var toast_label: Label
var tabs_data: Array = []
var current_page := 0
var ui_built := false
var _last_win := Vector2i.ZERO
var _scroll_state := {}
var _touch_active := false
var _touch_pos := Vector2.ZERO
var _touch_scrolling := false
var _touch_accum := 0.0
var wardrobe_scroll: ScrollContainer
var market_scroll: ScrollContainer
var mods_scroll: ScrollContainer
var option_scroll: ScrollContainer

var _prop_cache := {}
var _log_mutex := false

# ---------------- 修改器状态 ----------------
var trainer_on: Array = []
var trainer_buttons: Array = []
var trainer_status: Label
var trainer_head: Label
var sv := {}
var trainer_a := 0.0
var trainer_b := 0.0

# ---------------- 拘束工坊状态 ----------------
var all_slots: Array = []
var wardrobe_catalog: Dictionary = {}
var wardrobe_list: VBoxContainer
var wardrobe_info: Label
var wardrobe_cat := 0
var wardrobe_cat_buttons: Array = []
var option_popup: PopupPanel
var option_rows: Array = []
var option_owner_slot := &""

# ---------------- 市场状态 ----------------
var market_url := ""
var market_http: HTTPRequest
var market_box: VBoxContainer
var market_info: Label
var market_action := ""
var market_busy := false
var market_pending: Dictionary = {}
var market_list: Array = []

# ---------------- Mod 加载器 ----------------
var mods: Array = []
var installed_mods: Array = []
var external_nodes: Array = []
var external_refs: Array = []
var enabled_map: Dictionary = {}
var mods_box: VBoxContainer
var mods_info: Label

# ============================================================================
# 启动
# ============================================================================
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	trainer_on.resize(TR.size())
	for i in TR.size():
		trainer_on[i] = false
	font = load("res://factory/art/fonts/body.otf")
	if font == null:
		font = ThemeDB.fallback_font
	_setup_dirs()
	_build_ui()
	_load_cfg()
	_install_builtin_mods()
	_build_tabs()
	_scan_and_load_mods()
	_select_page(0)
	_log("v%s ready · platform=%s · viewport=%s · api=%d" % [
		VERSION, OS.get_name(), str(get_viewport().get_visible_rect().size), API_VERSION])
	call_deferred("_startup_diag")

func _setup_dirs() -> void:
	for d in [MODS_DIR, CACHE_DIR, DATA_DIR, DOWNLOAD_DIR, "user://modforge"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))

# APK 内置扩展：assets/modforge_builtin.json 里是 {id: base64(mfmod)}。
# 启动时把内置包同步到 user://modforge/mods；内容不同就覆盖（随 APK 升级）。
func _install_builtin_mods() -> void:
	var src := "res://modforge_builtin.json"
	if not FileAccess.file_exists(src):
		return
	var f := FileAccess.open(src, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return
	var changed := false
	for id in parsed:
		var key := str(id)
		if key.is_empty():
			continue
		var dst := MODS_DIR.path_join(key + ".mfmod")
		var raw := Marshalls.base64_to_raw(str(parsed[id]))
		var same := false
		if FileAccess.file_exists(dst):
			var old := FileAccess.get_file_as_bytes(dst)
			same = old.size() == raw.size() and old == raw
		if not same:
			var w := FileAccess.open(dst, FileAccess.WRITE)
			if w != null:
				w.store_buffer(raw)
				w.close()
				changed = true
		if not enabled_map.has(key):
			enabled_map[key] = true
			changed = true
	if changed:
		_save_enabled()
		_log("builtin mods installed")

func _startup_diag() -> void:
	var o := _online()
	_log("diag online=%s stage=%s player=%s body=%s" % [
		str(o != null), str(_stage() != null), str(_player() != null), str(_body() != null)])
	_log("diag prefix=%s" % _profile_prefix())
	_log("diag builtin trainer_items=%d wardrobe_slots=%d" % [TR.size(), all_slots.size()])

# ============================================================================
# 通用工具
# ============================================================================
func _log(msg: String) -> void:
	var line := "[%s] %s" % [Time.get_datetime_string_from_system(), msg]
	print("[ModForge] ", msg)
	if _log_mutex:
		return
	_log_mutex = true
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	else:
		f.seek_end()
	if f != null:
		f.store_line(line)
		f.close()
	_log_mutex = false

func _toast(msg: String) -> void:
	_log(msg)
	if toast_label != null and is_instance_valid(toast_label):
		toast_label.text = msg
		toast_label.visible = true
		var t := get_tree().create_timer(3.2)
		t.timeout.connect(_hide_toast)

func _hide_toast() -> void:
	if toast_label != null and is_instance_valid(toast_label):
		toast_label.visible = false

func _has_prop(o: Object, n: String) -> bool:
	if o == null:
		return false
	var key := o.get_instance_id()
	var d: Variant = _prop_cache.get(key)
	if d == null:
		d = {}
		for p in o.get_property_list():
			d[str(p.get("name", ""))] = true
		_prop_cache[key] = d
	return d.has(n)

func _put(o: Object, n: String, v: Variant) -> void:
	if o != null and _has_prop(o, n):
		o.set(n, v)

func _fmt_num(v: Variant) -> String:
	# Godot 官方 String.num：1 位小数、四舍五入、去掉多余的 .0
	if v is float:
		return String.num(v, 1)
	return str(v)

func _getv(o: Object, n: String, def: Variant = null) -> Variant:
	if o != null and _has_prop(o, n):
		return o.get(n)
	return def

func _fa(suffix: String, r: Node = null, out: Array = []) -> Array:
	if r == null:
		r = get_tree().root
	for c in r.get_children():
		var s = c.get_script()
		if s != null and str(s.resource_path).ends_with(suffix):
			out.append(c)
		_fa(suffix, c, out)
	return out

func _f1(suffix: String) -> Node:
	var a := _fa(suffix)
	return a[0] if a.size() > 0 else null

func _online() -> Node:
	return _f1("online.gd")

func _stage() -> Node:
	var o := _online()
	if o != null:
		var st = o.get("stage")
		if st is Node and is_instance_valid(st):
			return st
	return _f1("pixel_top/stage.gd")

func _player() -> Node:
	var o := _online()
	if o != null:
		var st = o.get("stage")
		if st is Node and is_instance_valid(st):
			var p = st.get("player")
			if p is Node and is_instance_valid(p):
				return p
	var s := _stage()
	if s != null:
		var p2 = s.get("player")
		if p2 is Node and is_instance_valid(p2):
			return p2
	return null

func _body() -> Node:
	# 优先玩家自己的 body；online.body 可能是房间里的预览/他人副本。
	var p := _player()
	if p != null:
		var b2 = p.get("body")
		if b2 is Node and is_instance_valid(b2):
			return b2
	var o := _online()
	if o != null:
		var b = o.get("body")
		if b is Node and is_instance_valid(b):
			return b
	return null

func _enc() -> Node:
	return _f1("factory/patrol_encounter.gd")

func _visible_size() -> Vector2:
	return get_viewport().get_visible_rect().size

func _columns() -> int:
	# PC 侧栏布局用单列清单，避免 3 列在窄窗口被裁切；更像 KD 的列表
	if is_pc_ui:
		return 1
	return 3 if _visible_size().x >= 1500.0 else 2

# ============================================================================
# UI 基础
# ============================================================================
func _panel_style(bg: Color, border: Color, radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb

func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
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

func _lbl(text: String, size: int = 17, color: Color = Color("e8eefc")) -> Label:
	var l := Label.new()
	l.text = text
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _lbl_no_wrap(text: String, size: int = 17, color: Color = Color("e8eefc")) -> Label:
	var l := _lbl(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

func _btn(text: String, size: int = 18, h: int = 48) -> Button:
	var b := Button.new()
	b.text = text
	if font != null:
		b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_color_override("font_color", Color("e8eefc"))
	b.add_theme_color_override("font_hover_color", Color("ffffff"))
	b.add_theme_color_override("font_pressed_color", Color("ffe6a6"))
	b.add_theme_color_override("font_disabled_color", Color("7e8aa5"))
	b.add_theme_stylebox_override("normal", _btn_style(Color("1a2a44"), Color("3c5b86")))
	b.add_theme_stylebox_override("hover", _btn_style(Color("244066"), Color("6a94c8")))
	b.add_theme_stylebox_override("pressed", _btn_style(Color("355c8e"), Color("9fc3ff")))
	b.add_theme_stylebox_override("disabled", _btn_style(Color("1a2130"), Color("2e3b52")))
	return b

func _spacer(h: int = 8) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

func _build_ui() -> void:
	is_pc_ui = OS.get_name() != "Android"
	layer = CanvasLayer.new()
	layer.name = "ModForgeLayer"
	layer.layer = 128
	add_child(layer)

	ui_root = Control.new()
	ui_root.name = "ModForgeRoot"
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui_root)

	fab = _btn("月光工坊", 19, 52)
	fab.name = "ModForgeFab"
	fab.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fab.offset_left = -152
	fab.offset_top = 12
	fab.offset_right = -12
	fab.offset_bottom = 64
	fab.add_theme_stylebox_override("normal", _btn_style(Color("2b3f63"), Color("8db4ff")))
	fab.pressed.connect(toggle_panel)
	ui_root.add_child(fab)

	panel = PanelContainer.new()
	panel.name = "ModForgePanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_pc_ui:
		# PC：留出桌面边距，左侧导航 + 右侧内容
		panel.offset_left = 54
		panel.offset_top = 26
		panel.offset_right = -54
		panel.offset_bottom = -26
	else:
		panel.offset_left = 10
		panel.offset_top = 10
		panel.offset_right = -10
		panel.offset_bottom = -10
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.045, 0.06, 0.09, 0.985), Color("4e6f9e"), 12))
	panel.visible = false
	ui_root.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	main_vb = VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 8)
	main_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(main_vb)

	head_bar = HBoxContainer.new()
	head_bar.add_theme_constant_override("separation", 10)
	head_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	main_vb.add_child(head_bar)
	var title := _lbl_no_wrap("月光工坊 · ModForge", 25, Color("ffd36b"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_bar.add_child(title)
	var ver := _lbl_no_wrap("v" + VERSION + " · 0.3.18", 15, Color("9fb2d0"))
	ver.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_bar.add_child(ver)
	var close := _btn("关闭  ✕", 18, 48)
	close.custom_minimum_size = Vector2(132, 48)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.add_theme_stylebox_override("normal", _btn_style(Color("5a2630"), Color("c76b78")))
	close.pressed.connect(close_panel)
	head_bar.add_child(close)

	if is_pc_ui:
		var sep := HSeparator.new()
		sep.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		main_vb.add_child(sep)

	if is_pc_ui:
		# PC：左侧分组导航 + 右侧内容（参考 KD 面板的紧凑卡片布局）
		body_h = HBoxContainer.new()
		body_h.add_theme_constant_override("separation", 12)
		body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		main_vb.add_child(body_h)

		nav_wrap = PanelContainer.new()
		nav_wrap.custom_minimum_size = Vector2(236, 0)
		nav_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		nav_wrap.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.045, 0.07, 0.72), Color("24344d"), 10))
		body_h.add_child(nav_wrap)
		var nav_margin := MarginContainer.new()
		nav_margin.add_theme_constant_override("margin_left", 6)
		nav_margin.add_theme_constant_override("margin_right", 6)
		nav_margin.add_theme_constant_override("margin_top", 8)
		nav_margin.add_theme_constant_override("margin_bottom", 8)
		nav_wrap.add_child(nav_margin)
		nav_scroll = ScrollContainer.new()
		nav_scroll.custom_minimum_size = Vector2(0, 0)
		nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		nav_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		nav_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		nav_margin.add_child(nav_scroll)
		nav_box = VBoxContainer.new()
		nav_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav_box.add_theme_constant_override("separation", 4)
		nav_scroll.add_child(nav_box)
	else:
		tab_scroll = ScrollContainer.new()
		tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tab_scroll.custom_minimum_size = Vector2(0, 56)
		tab_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		main_vb.add_child(tab_scroll)
		tab_bar = HBoxContainer.new()
		tab_bar.add_theme_constant_override("separation", 6)
		tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_scroll.add_child(tab_bar)

	content = ScrollContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.custom_minimum_size = Vector2(0, 220)
	content.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if is_pc_ui:
		body_h.add_child(content)
	else:
		main_vb.add_child(content)
	_enable_touch_scroll(content)
	page_box = VBoxContainer.new()
	page_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	page_box.add_theme_constant_override("separation", 6)
	content.add_child(page_box)

	foot_bar = HBoxContainer.new()
	foot_bar.add_theme_constant_override("separation", 8)
	foot_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	main_vb.add_child(foot_bar)
	status_label = _lbl_no_wrap("就绪", 15, Color("8fd6a8"))
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot_bar.add_child(status_label)
	var hint := _lbl_no_wrap("F10 开关 · F3 换页 · Esc 关闭", 14, Color("8ea3c2"))
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.custom_minimum_size = Vector2(300, 0)
	foot_bar.add_child(hint)

	toast_label = _lbl_no_wrap("", 17, Color("ffe6a6"))
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -320
	toast_label.offset_right = 320
	toast_label.offset_top = 74
	toast_label.offset_bottom = 122
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.add_theme_stylebox_override("normal", _btn_style(Color(0.08, 0.08, 0.12, 0.92), Color("c9a953")))
	toast_label.visible = false
	ui_root.add_child(toast_label)

	ui_built = true
	_init_slots()
	call_deferred("_fit_overlay")

func _scroll_at(pos: Vector2) -> ScrollContainer:
	if option_popup != null and is_instance_valid(option_popup) and option_popup.visible:
		if option_scroll != null and is_instance_valid(option_scroll):
			return option_scroll
	for sc in [wardrobe_scroll, market_scroll, mods_scroll]:
		if sc != null and is_instance_valid(sc) and sc.is_visible_in_tree():
			if sc.get_global_rect().has_point(pos):
				return sc
	return content

func _enable_touch_scroll(sc: ScrollContainer) -> void:
	if sc == null:
		return
	sc.gui_input.connect(_on_scroll_input.bind(sc))

func _on_scroll_input(e: InputEvent, sc: ScrollContainer) -> void:
	var id := sc.get_instance_id()
	if e is InputEventScreenTouch:
		_scroll_state[id] = {"down": e.pressed, "y": e.position.y}
	elif e is InputEventScreenDrag:
		var st = _scroll_state.get(id)
		if st is Dictionary and bool(st.get("down", false)):
			# 触摸拖动直接改 scroll_vertical，兼容 Godot 4 的触摸事件。
			sc.scroll_vertical -= int(e.relative.y)
			st["y"] = e.position.y
			sc.accept_event()

func _fit_overlay() -> void:
	if ui_root == null:
		return
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0 or win == _last_win:
		return
	_last_win = win
	_log("probe win=%s deco=%s screen_scale=%.2f wsize=%s vp=%s css=%s csm=%d csf=%.2f" % [
		str(win), str(DisplayServer.window_get_size_with_decorations()), DisplayServer.screen_get_scale(),
		str(get_window().size), str(get_viewport().get_visible_rect().size),
		str(get_window().content_scale_size), int(get_window().content_scale_mode), get_window().content_scale_factor])
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0 or vp.y <= 0:
		return
	var s := minf(float(win.x) / vp.x, float(win.y) / vp.y)
	if s >= 0.999:
		ui_root.scale = Vector2.ONE
		ui_root.position = Vector2.ZERO
	else:
		ui_root.scale = Vector2(s, s)
		ui_root.position = Vector2((float(win.x) - vp.x * s) * 0.5, (float(win.y) - vp.y * s) * 0.5)
		_log("overlay fit win=%s vp=%s scale=%.3f" % [str(win), str(vp), s])

func _init_slots() -> void:
	all_slots.clear()
	for g in W_GROUPS:
		for s in g:
			all_slots.append(s)

func toggle_panel() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		_select_page(current_page)

func close_panel() -> void:
	panel.visible = false

func _input(e: InputEvent) -> void:
	if panel != null and panel.visible:
		if e is InputEventScreenTouch:
			if e.pressed:
				_touch_active = true
				_touch_pos = e.position
				_touch_accum = 0.0
				_touch_scrolling = false
			else:
				if _touch_scrolling:
					get_viewport().set_input_as_handled()
				_touch_active = false
				_touch_scrolling = false
				_touch_accum = 0.0
			# 不 return：触摸释放仍要让按钮收到。
			if e is InputEventScreenTouch and not e.pressed:
				return
		elif e is InputEventScreenDrag and _touch_active:
			# 顶部标签栏：横向拖动切换可见标签。
			if tab_scroll != null and tab_scroll.is_visible_in_tree() and tab_scroll.get_global_rect().has_point(_touch_pos):
				if absf(e.relative.x) > 2.0:
					tab_scroll.scroll_horizontal -= int(e.relative.x)
					_touch_scrolling = true
					get_viewport().set_input_as_handled()
				return
			_touch_accum += e.relative.y
			if not _touch_scrolling and absf(_touch_accum) > 10.0:
				_touch_scrolling = true
			if _touch_scrolling:
				var sc := _scroll_at(_touch_pos)
				if sc != null:
					sc.scroll_vertical -= int(e.relative.y)
				get_viewport().set_input_as_handled()
			return
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if e.keycode == KEY_F10:
		toggle_panel()
		get_viewport().set_input_as_handled()
	elif e.keycode == KEY_F3 and panel.visible:
		_select_page((current_page + 1) % maxi(1, tabs_data.size()))
		get_viewport().set_input_as_handled()
	elif e.keycode == KEY_ESCAPE and panel.visible:
		close_panel()
		get_viewport().set_input_as_handled()

func _build_tabs() -> void:
	tabs_data.clear()
	_add_tab("修改器 · 31", _page_trainer, false, "工具")
	_add_tab("拘束工坊", _page_wardrobe, false, "工具")
	_add_tab("一键解锁", _page_unlock, false, "工具")
	_add_tab("模组市场", _page_market, false, "市场与插件")
	_add_tab("已安装 Mod", _page_mods, false, "市场与插件")
	_rebuild_tab_bar()

func _add_tab(title: String, builder: Callable, external: bool = false, group: String = "") -> void:
	if group.is_empty():
		group = "扩展" if external else "工具"
	tabs_data.append({"title": title, "builder": builder, "external": external, "group": group})

func _rebuild_tab_bar() -> void:
	if is_pc_ui:
		if nav_box == null:
			return
		for c in nav_box.get_children():
			c.queue_free()
		var last_group := ""
		for i in tabs_data.size():
			var g := str(tabs_data[i].get("group", "扩展"))
			if g != last_group:
				last_group = g
				var gl := _lbl_no_wrap(g, 13, Color("7f93b3"))
				gl.custom_minimum_size = Vector2(0, 30)
				gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				nav_box.add_child(gl)
			var b := _btn(str(tabs_data[i]["title"]), 16, 42)
			b.toggle_mode = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(0, 42)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_stylebox_override("normal", _btn_style(Color("101827"), Color("26364d")))
			b.add_theme_stylebox_override("hover", _btn_style(Color("17243a"), Color("4d6f9f")))
			b.add_theme_stylebox_override("pressed", _btn_style(Color("20375c"), Color("7fb0ff")))
			b.set_meta("page", i)
			b.set_pressed_no_signal(i == current_page)
			b.pressed.connect(_select_page.bind(i))
			nav_box.add_child(b)
		return
	if tab_bar == null:
		return
	for c in tab_bar.get_children():
		c.queue_free()
	for i in tabs_data.size():
		var b := _btn(str(tabs_data[i]["title"]), 17, 46)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(maxi(120, 30 + str(tabs_data[i]["title"]).length() * 18), 46)
		b.set_pressed_no_signal(i == current_page)
		b.pressed.connect(_select_page.bind(i))
		tab_bar.add_child(b)

func _select_page(i: int) -> void:
	if tabs_data.is_empty():
		return
	current_page = clampi(i, 0, tabs_data.size() - 1)
	if is_pc_ui:
		if nav_box != null:
			for b in nav_box.get_children():
				if b is Button and b.has_meta("page"):
					b.set_pressed_no_signal(int(b.get_meta("page")) == current_page)
	else:
		if tab_bar != null:
			for j in tab_bar.get_child_count():
				var b = tab_bar.get_child(j)
				if b is Button:
					b.set_pressed_no_signal(j == current_page)
	for c in page_box.get_children():
		c.queue_free()
	wardrobe_scroll = null
	market_scroll = null
	mods_scroll = null
	option_scroll = null
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	page.add_theme_constant_override("separation", 6)
	page_box.add_child(page)
	var cb: Callable = tabs_data[current_page]["builder"]
	cb.call(page)
	if content != null:
		content.scroll_vertical = 0
	call_deferred("_reset_page_scroll")
	call_deferred("_dump_layout")

func _reset_page_scroll() -> void:
	if content != null:
		content.scroll_vertical = 0

func _dump_layout() -> void:
	if panel == null or not panel.visible:
		return
	var pg_size := Vector2.ZERO
	var pg_min := Vector2.ZERO
	var pg_n := 0
	if page_box.get_child_count() > 0:
		var pg := page_box.get_child(0)
		pg_size = pg.size
		pg_min = pg.get_combined_minimum_size()
		pg_n = pg.get_child_count()
	var tabs_size := Vector2.ZERO
	if tab_scroll != null:
		tabs_size = tab_scroll.size
	_log("layout panel=%s main=%s head=%s tabs=%s content=%s pagebox=%s page=%s min=%s children=%d" % [
		str(panel.size), str(main_vb.size), str(head_bar.size), str(tabs_size),
		str(content.size), str(page_box.size), str(pg_size), str(pg_min), pg_n])

# ============================================================================
# 页面 1：修改器
# ============================================================================
func _page_trainer(page: VBoxContainer) -> void:
	trainer_buttons.clear()
	trainer_status = null
	page.add_child(_lbl("风灵月影 · 31 项", 24, Color("ffd36b")))
	page.add_child(_lbl("正向 20 项帮玩家，战败向 11 项自己吃苦。开关每 0.2 秒自动维持；标记「执行」的是一次性动作。", 15, Color("a9bdd9")))
	page.add_child(_spacer(2))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	page.add_child(bar)
	var all_on := _btn("全部开启（正向）", 17, 48)
	all_on.pressed.connect(_trainer_all.bind(true))
	bar.add_child(all_on)
	var all_off := _btn("全部关闭", 17, 48)
	all_off.pressed.connect(_trainer_all.bind(false))
	bar.add_child(all_off)
	var selftest := _btn("状态自检", 17, 48)
	selftest.pressed.connect(_trainer_diag)
	bar.add_child(selftest)

	page.add_child(_spacer(4))
	page.add_child(_lbl("① 正向 20 项", 19, Color("8fe0b0")))
	var g1 := GridContainer.new()
	g1.columns = _columns()
	g1.add_theme_constant_override("h_separation", 8)
	g1.add_theme_constant_override("v_separation", 8)
	g1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(g1)
	for i in 20:
		_add_trainer_button(g1, i)
	page.add_child(_spacer(6))
	page.add_child(_lbl("② 战败向 11 项", 19, Color("ff9b9b")))
	var g2 := GridContainer.new()
	g2.columns = _columns()
	g2.add_theme_constant_override("h_separation", 8)
	g2.add_theme_constant_override("v_separation", 8)
	g2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(g2)
	for i in range(20, TR.size()):
		_add_trainer_button(g2, i)
	page.add_child(_spacer(6))
	trainer_status = _lbl("等待进入游戏……", 16, Color("8fd6a8"))
	page.add_child(trainer_status)
	_trainer_update_status()

func _add_trainer_button(parent: Node, i: int) -> void:
	var d: Dictionary = TR[i]
	var b := _btn("", 16, 52)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.tooltip_text = str(d["d"])
	b.set_meta("idx", i)
	if bool(d["one"]):
		b.text = "▶  " + str(d["n"])
		b.pressed.connect(_trainer_fire.bind(i))
		b.add_theme_stylebox_override("normal", _btn_style(Color("26314a"), Color("5a739a")))
	else:
		b.toggle_mode = true
		b.toggled.connect(_trainer_toggle.bind(i))
		b.set_pressed_no_signal(bool(trainer_on[i]) if i < trainer_on.size() else false)
		b.text = ("■ " if (i < trainer_on.size() and trainer_on[i]) else "□ ") + str(d["n"])
		if int(d["g"]) == 1:
			b.add_theme_stylebox_override("normal", _btn_style(Color("3a2430"), Color("8d5360")))
			b.add_theme_stylebox_override("pressed", _btn_style(Color("652f3f"), Color("e08a9a")))
	trainer_buttons.append(b)
	parent.add_child(b)

func _trainer_fire(i: int) -> void:
	_trainer_apply(i, true)
	_toast("已执行：" + str(TR[i]["n"]))
	_trainer_update_status()

func _trainer_toggle(on: bool, i: int) -> void:
	if i >= trainer_on.size():
		return
	trainer_on[i] = on
	if on:
		_trainer_grab(i)
		_trainer_apply(i, true)
	else:
		_trainer_restore(i)
	var b = trainer_buttons[i] if i < trainer_buttons.size() else null
	if b is Button:
		b.text = ("■ " if on else "□ ") + str(TR[i]["n"])
	_trainer_update_status()

func _trainer_all(on: bool) -> void:
	for i in TR.size():
		var b = trainer_buttons[i] if i < trainer_buttons.size() else null
		if b is Button and b.toggle_mode and b.button_pressed != on:
			b.set_pressed_no_signal(on)
			if i < trainer_on.size():
				trainer_on[i] = on
				if on:
					_trainer_grab(i)
					_trainer_apply(i, true)
				else:
					_trainer_restore(i)
			b.text = ("■ " if on else "□ ") + str(TR[i]["n"])
	_trainer_update_status()

func _trainer_grab(i: int) -> void:
	var p := _player()
	if p == null:
		return
	if i == 3:
		sv["str"] = _getv(p, "strength", 10)
		sv["dex"] = _getv(p, "dexterity", 10)
	elif i == 4:
		sv["speed"] = _getv(p, "speed", 64.0)
	elif i == 14:
		var st := _stage()
		if st != null:
			var a = st.get("openables")
			var locks := []
			if a is Array:
				for o in a:
					if o != null and _has_prop(o, "has_lock"):
						locks.append([o, o.get("has_lock"), _getv(o, "starts_locked", false)])
			sv["locks"] = locks

func _trainer_restore(i: int) -> void:
	var p := _player()
	if p == null:
		return
	if i == 4 and sv.has("speed"):
		_put(p, "speed", sv["speed"])
	elif i == 3:
		if sv.has("str"):
			_put(p, "strength", sv["str"])
			_put(p, "current_strength", sv["str"])
		if sv.has("dex"):
			_put(p, "dexterity", sv["dex"])
			_put(p, "current_dexterity", sv["dex"])
	elif i == 5:
		_put(p, "invisible_left", 0.0)
	elif i == 6:
		for u in _fa("factory/patrol.gd"):
			u.set_process(true)
			u.set_physics_process(true)
	elif i == 14 and sv.has("locks"):
		for rec in sv["locks"]:
			if rec[0] != null and is_instance_valid(rec[0]):
				rec[0].set("has_lock", rec[1])
				rec[0].set("starts_locked", rec[2])
	elif i == 29:
		if not _on(9) and not _on(16):
			_put(p, "movement_locked", false)
			_put(p, "locked", false)
			_put(p, "restraint_controls", false)

func _on(i: int) -> bool:
	return i < trainer_on.size() and bool(trainer_on[i])

func _trainer_apply(i: int, force: bool) -> void:
	var p := _player()
	if p == null:
		return
	var b := _body()
	match i:
		0:
			_put(p, "stamina", _getv(p, "stamina_limit", 100.0))
		1:
			_put(p, "mana", _getv(p, "mana_limit", 100.0))
		2:
			_put(p, "mana_stored", _getv(p, "mana_storage_capacity", 100.0))
		3:
			_put(p, "strength", 20)
			_put(p, "current_strength", 20)
			_put(p, "dexterity", 20)
			_put(p, "current_dexterity", 20)
		4:
			_put(p, "speed", 160.0)
		5:
			_put(p, "invisible_left", 9999.0)
			_put(p, "invisible_cooldown", 0.0)
		6:
			for u in _fa("factory/patrol.gd"):
				u.set_process(false)
				u.set_physics_process(false)
		7:
			var cd = p.get("spell_cooldowns")
			if cd is Dictionary:
				cd.clear()
		8:
			_pleasure_zero(p)
		9:
			_balance_zero(p)
			_put(p, "movement_locked", false)
		10:
			_strip(false)
		11:
			_strip(true)
		12:
			var e := _enc()
			if e != null and e.has_method("change_alert"):
				e.call("change_alert", -1000)
		13:
			for u in _fa("factory/patrol.gd"):
				for m in ["disengage", "lose_actor"]:
					if u.has_method(m):
						u.call(m)
				_put(u, "provoked_chase", false)
		14:
			_open_all()
		15:
			var e2 := _enc()
			if e2 != null and e2.has_method("renew_vault_cards"):
				e2.call("renew_vault_cards")
		16:
			for f in ["being_escorted", "restraint_controls", "restraint_moving", "locked", "movement_locked"]:
				_put(p, f, false)
		17:
			_teleport(0)
		18:
			_teleport(1)
		19:
			_strip(false)
			_strip(true)
		20:
			_put(p, "stamina", 0.0)
			_put(p, "previous_stamina", 0.0)
		21:
			_pleasure_max(p)
		22:
			var bal = p.get("balance")
			if bal != null and _has_prop(bal, "added"):
				bal.set("added", 99.0)
		23:
			var e3 := _enc()
			if e3 != null and e3.has_method("change_alert"):
				e3.call("change_alert", 1000)
		24:
			var e4 := _enc()
			if e4 != null and e4.has_method("trigger_alarm") and p is Node2D:
				e4.call("trigger_alarm", p.global_position, 100)
			for u in _fa("factory/patrol.gd"):
				if u.has_method("show_contact"):
					u.call("show_contact", true)
		25:
			_put(p, "stamina", 0.0)
			var e5 := _enc()
			if e5 != null:
				if e5.has_method("damage_player"):
					e5.call("damage_player", 999.0)
				if e5.has_method("trigger_alarm") and p is Node2D:
					e5.call("trigger_alarm", p.global_position, 100)
			_teleport(2)
			var u3 := _nearest_patrol()
			if u3 != null and u3.has_method("show_contact"):
				u3.call("show_contact", true)
		26:
			var u2 := _nearest_patrol()
			if u2 != null:
				_teleport(2)
				if u2.has_method("show_contact"):
					u2.call("show_contact", true)
				if u2.has_method("begin_chase"):
					u2.call("begin_chase")
				if u2.has_method("investigate") and p is Node2D:
					u2.call("investigate", p.global_position)
		27:
			if b != null and b.has_method("reinforce_all"):
				b.call("reinforce_all")
			_lock_all(true)
		28:
			_lock_all(true)
		29:
			_put(p, "movement_locked", true)
			_put(p, "locked", true)
			_put(p, "restraint_controls", true)
		30:
			var b2 := _body()
			var w = b2.get("_worn") if b2 != null else null
			if w is Dictionary:
				for k in w.keys():
					var it = w[k]
					if it != null:
						_put(it, "durability", 9999.0)
						_put(it, "max_durability", 9999.0)

func _pleasure_zero(p: Node) -> void:
	var pl = p.get("pleasure")
	if pl != null:
		_put(pl, "value", 0.0)
		_put(pl, "lock_left", 0.0)

func _pleasure_max(p: Node) -> void:
	var pl = p.get("pleasure")
	if pl != null:
		_put(pl, "value", _getv(pl, "maximum", 100.0))
		_put(pl, "lock_left", 0.0)

func _balance_zero(p: Node) -> void:
	var bal = p.get("balance")
	if bal != null:
		_put(bal, "added", 0.0)
		_put(bal, "value", 0.0)

func _refresh_body(b: Node) -> void:
	if b == null:
		return
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	if b.has_signal("durability_changed"):
		b.emit_signal("durability_changed")

func _force_remove(b: Node, k) -> bool:
	if b == null:
		return false
	var w0 = b.get("_worn")
	if not (w0 is Dictionary):
		return false
	if not w0.has(k):
		return true
	# 1) 游戏自带的强制取下路径（房主/队友解除也用它）
	if b.has_method("release_by_ally"):
		b.call("release_by_ally", k)
	var w1 = b.get("_worn")
	if w1 is Dictionary and not w1.has(k):
		return true
	# 2) 清锁 + unlock + take_off
	var it = w0.get(k)
	if it != null:
		_put(it, "has_lock", false)
	if b.has_method("unlock"):
		b.call("unlock", k)
	if b.has_method("take_off"):
		b.call("take_off", k)
	var w2 = b.get("_worn")
	if not (w2 is Dictionary) or not w2.has(k):
		return true
	# 3) 兜底：直接从 _worn 删除并刷新装备（游戏自己的 restore 也这么做）
	w2.erase(k)
	_refresh_body(b)
	var w3 = b.get("_worn")
	return not (w3 is Dictionary) or not w3.has(k)

func _strip(force: bool) -> void:
	var b := _body()
	if b == null:
		return
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	for k in w.keys().duplicate():
		if force:
			_force_remove(b, k)
		else:
			var it = w[k]
			if it != null:
				_put(it, "durability", 0.0)
				_put(it, "slip_durability", 0.0)

func _lock_all(on: bool) -> void:
	var b := _body()
	if b == null:
		return
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	for k in w.keys():
		if on:
			if b.has_method("add_lock"):
				b.call("add_lock", k)
		else:
			if b.has_method("unlock"):
				b.call("unlock", k)
		var it = w[k]
		if it != null:
			_put(it, "has_lock", on)

func _open_all() -> void:
	var st := _stage()
	if st == null:
		return
	var a = st.get("openables")
	if a is Array:
		for o in a:
			if o != null:
				_put(o, "has_lock", false)
				_put(o, "starts_locked", false)
	elif a is Dictionary:
		for k in a:
			var o = a[k]
			if o != null:
				_put(o, "has_lock", false)
				_put(o, "starts_locked", false)

func _teleport(mode: int) -> void:
	var st := _stage()
	var p := _player()
	if st == null or p == null or not (p is Node2D):
		return
	if mode == 0:
		var g = st.get("exit_gate")
		if g is Node2D:
			p.global_position = g.global_position + Vector2(0, -48)
	elif mode == 1:
		var a = st.get("containers")
		if a is Array:
			var best: Node2D = null
			var bd := 1.0e18
			for c in a:
				if c is Node2D:
					var d: float = c.global_position.distance_squared_to(p.global_position)
					if d < bd:
						bd = d
						best = c
			if best != null:
				p.global_position = best.global_position + Vector2(0, 40)
	else:
		var u := _nearest_patrol()
		if u is Node2D:
			p.global_position = u.global_position + Vector2(0, 40)
	var cam = st.get("camera")
	if cam != null and cam.has_method("reset_smoothing"):
		cam.call("reset_smoothing")

func _nearest_patrol() -> Node2D:
	var p := _player()
	if p == null or not (p is Node2D):
		return null
	var best: Node2D = null
	var bd := 1.0e18
	for u in _fa("factory/patrol.gd") + _fa("factory/patrol_contact.gd") + _fa("factory/patrol_encounter.gd"):
		if u is Node2D:
			var d: float = u.global_position.distance_squared_to(p.global_position)
			if d < bd:
				bd = d
				best = u
	return best

func _trainer_update_status() -> void:
	if trainer_status == null or not is_instance_valid(trainer_status):
		return
	var p := _player()
	if p == null:
		trainer_status.text = "等待进入游戏……（标题界面不生效）"
		return
	var n := 0
	var nb := 0
	for i in trainer_on.size():
		if trainer_on[i]:
			n += 1
			if i >= 20:
				nb += 1
	var pl = p.get("pleasure")
	var pv = _getv(pl, "value", "?") if pl != null else "?"
	var e := _enc()
	var al := ""
	if e != null:
		var ao = e.get("alert")
		if ao != null:
			al = "  警戒 %s" % _fmt_num(_getv(ao, "value", "?"))
	trainer_status.text = "体力 %s/%s  魔力 %s  快感 %s  已开 %d 项（战败向 %d）%s" % [
		_fmt_num(_getv(p, "stamina", "?")), _fmt_num(_getv(p, "stamina_limit", "?")),
		_fmt_num(_getv(p, "mana", "?")), _fmt_num(pv), n, nb, al]

func _trainer_diag() -> void:
	var p := _player()
	var b := _body()
	var lines := []
	lines.append("player=%s body=%s" % [str(p != null), str(b != null)])
	if p != null:
		for f in ["stamina", "stamina_limit", "mana", "mana_limit", "speed", "strength", "dexterity", "movement_locked", "being_escorted"]:
			lines.append("%s=%s" % [f, str(_getv(p, f, "无"))])
	if b != null:
		var w = b.get("_worn")
		lines.append("worn=%d" % (w.size() if w is Dictionary else -1))
		lines.append("equip_binding=%s take_off=%s unlock=%s" % [
			str(b.has_method("equip_binding")), str(b.has_method("take_off")), str(b.has_method("unlock"))])
	var s := " | ".join(lines)
	_log("trainer diag: " + s)
	_toast(s)

func _process(delta: float) -> void:
	_fit_overlay()
	trainer_a += delta
	trainer_b += delta
	if trainer_a >= 0.2:
		trainer_a = 0.0
		if panel.visible and _player() != null:
			var any_on := false
			for v in trainer_on:
				if v:
					any_on = true
					break
			if any_on:
				for i in trainer_on.size():
					if trainer_on[i]:
						_trainer_apply(i, false)
	if trainer_b >= 0.5:
		trainer_b = 0.0
		if panel.visible and current_page == 0:
			_trainer_update_status()

# ============================================================================
# 页面 2：拘束工坊
# ============================================================================
func _page_wardrobe(page: VBoxContainer) -> void:
	page.add_child(_lbl("拘束工坊 · 真实目录版", 24, Color("8fd6ff")))
	page.add_child(_lbl("直接读取角色 body 的全部可用种类；大按钮 + 弹窗选择，手机不再点不到。", 15, Color("a9bdd9")))
	page.add_child(_spacer(2))

	var suits := GridContainer.new()
	suits.columns = 3
	suits.add_theme_constant_override("h_separation", 8)
	suits.add_theme_constant_override("v_separation", 8)
	suits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(suits)
	for i in 6:
		var b := _btn("套装 %d" % (i + 1), 16, 46)
		b.pressed.connect(_apply_suit.bind(i))
		suits.add_child(b)
	var alloff := _btn("全部脱下", 16, 46)
	alloff.pressed.connect(_wardrobe_all_off)
	suits.add_child(alloff)
	var lockall := _btn("全部上锁", 16, 46)
	lockall.pressed.connect(_wardrobe_lock_all.bind(true))
	suits.add_child(lockall)
	var unlockall := _btn("全部解锁", 16, 46)
	unlockall.pressed.connect(_wardrobe_lock_all.bind(false))
	suits.add_child(unlockall)
	var savea := _btn("保存预设 A", 16, 46)
	savea.pressed.connect(_save_preset.bind("A"))
	suits.add_child(savea)
	var loada := _btn("读取预设 A", 16, 46)
	loada.pressed.connect(_load_preset.bind("A"))
	suits.add_child(loada)
	var saveb := _btn("保存预设 B", 16, 46)
	saveb.pressed.connect(_save_preset.bind("B"))
	suits.add_child(saveb)
	var loadb := _btn("读取预设 B", 16, 46)
	loadb.pressed.connect(_load_preset.bind("B"))
	suits.add_child(loadb)
	var overstrict := _btn("覆盖最严格拘束", 14, 46)
	overstrict.pressed.connect(_save_preset.bind("最严格拘束"))
	suits.add_child(overstrict)
	var loadstrict := _btn("最严格拘束", 15, 46)
	loadstrict.pressed.connect(_load_preset.bind("最严格拘束"))
	suits.add_child(loadstrict)

	page.add_child(_spacer(4))
	wardrobe_cat_buttons.clear()
	var cats := HBoxContainer.new()
	cats.add_theme_constant_override("separation", 6)
	page.add_child(cats)
	for i in W_CATS.size():
		var cb := _btn(W_CATS[i], 17, 46)
		cb.toggle_mode = true
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.set_pressed_no_signal(i == wardrobe_cat)
		cb.pressed.connect(_set_wardrobe_cat.bind(i))
		cats.add_child(cb)
		wardrobe_cat_buttons.append(cb)
	wardrobe_info = _lbl("", 15, Color("9fb2d0"))
	page.add_child(wardrobe_info)
	page.add_child(_spacer(2))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, maxf(260, _visible_size().y * 0.46))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_enable_touch_scroll(scroll)
	wardrobe_scroll = scroll
	wardrobe_list = VBoxContainer.new()
	wardrobe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wardrobe_list.add_theme_constant_override("separation", 5)
	scroll.add_child(wardrobe_list)
	_wardrobe_refresh_catalog()
	_render_wardrobe()

func _set_wardrobe_cat(i: int) -> void:
	wardrobe_cat = i
	for j in wardrobe_cat_buttons.size():
		var b = wardrobe_cat_buttons[j]
		if b is Button:
			b.set_pressed_no_signal(j == i)
	_render_wardrobe()

func _wardrobe_refresh_catalog() -> void:
	wardrobe_catalog.clear()
	var b := _body()
	if b == null:
		return
	var prev = b.get("primary_family")
	for gi in W_GROUPS.size():
		for slot in W_GROUPS[gi]:
			var idx := all_slots.find(slot)
			var arr: Array = []
			if slot == &"upper_rope":
				for front in 2:
					for back in 3:
						for grade in range(2, 5):
							arr.append([[idx, 24, front, back, grade], "绳缚组合 前%d/后%d/等级%d" % [front, back, grade]])
			elif slot in [&"egg_1", &"egg_2", &"egg_3"]:
				arr.append([[idx, 20, 0, 0, 0], "跳蛋 · 后庭内"])
				arr.append([[idx, 20, 1, 0, 0], "跳蛋 · 小穴内"])
			else:
				if b.has_method("sample_options"):
					b.set("primary_family", 1)
					var opts = b.call("sample_options", slot, true)
					if opts is Array:
						for opt in opts:
							var k := int(opt.get("kind"))
							if slot == &"nipples" and k not in [17, 25]:
								continue
							if slot == &"nipples_outer" and k in [17, 25]:
								continue
							var adv := int(opt.get("advanced"))
							var dd := int(opt.get("dildo_gag"))
							arr.append([[idx, k, adv, 0, dd], str(opt.get("name"))])
				if slot == &"mouth":
					arr.append([[idx, 16, 0, 0, 2], "白布口塞"])
				if slot == &"thigh_root":
					arr.append([[idx, 29, 0, 0, 0], "腿环 · 两格收纳"])
				var extra := -1
				if slot == &"vagina_outer":
					extra = 28
				elif slot in [&"palm", &"fingers", &"sole", &"toes"]:
					extra = 19
				elif slot == &"nipples_outer":
					extra = 18
				if extra >= 0:
					for i in 3:
						arr.append([[idx, extra, (1 if i == 1 else 0), (1 if i == 2 else 0), 0], "绳 · " + ["浅棕", "红色", "蓝色"][i]])
			wardrobe_catalog[slot] = arr
	if prev != null:
		b.set("primary_family", prev)

func _render_wardrobe() -> void:
	if wardrobe_list == null or not is_instance_valid(wardrobe_list):
		return
	for c in wardrobe_list.get_children():
		c.queue_free()
	var b := _body()
	if b == null:
		wardrobe_list.add_child(_lbl("还没有进入游戏或房间。进入「开始白给」或联机房间后，这里会列出全部部位与种类。", 17, Color("ffb3b3")))
		if wardrobe_info != null:
			wardrobe_info.text = "未找到角色 body"
		return
	var group: Array = W_GROUPS[wardrobe_cat]
	wardrobe_info.text = "分类：%s · %d 个部位 · 已穿戴 %d 件" % [W_CATS[wardrobe_cat], group.size(), _worn_count()]
	for slot in group:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		wardrobe_list.add_child(row)
		var name_lbl := _lbl_no_wrap(str(W_NAMES.get(slot, str(slot))), 17, Color("dbe8ff"))
		name_lbl.custom_minimum_size = Vector2(130, 0)
		row.add_child(name_lbl)
		var item = _worn_item(slot)
		var title := "空"
		if item != null:
			title = _item_title(item)
		var item_lbl := _lbl_no_wrap(title, 16, Color("ffe6a6") if item != null else Color("8496b3"))
		item_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_lbl.clip_text = true
		row.add_child(item_lbl)
		var act := _btn("取下" if item != null else "穿上", 16, 46)
		act.custom_minimum_size = Vector2(92, 46)
		act.pressed.connect(_wardrobe_toggle.bind(slot))
		row.add_child(act)
		var pick := _btn("选择", 16, 46)
		pick.custom_minimum_size = Vector2(92, 46)
		pick.pressed.connect(_open_options.bind(slot))
		row.add_child(pick)

func _worn_count() -> int:
	var b := _body()
	if b == null:
		return 0
	var w = b.get("_worn")
	return w.size() if w is Dictionary else 0

func _worn_item(slot: StringName) -> Variant:
	var b := _body()
	if b == null:
		return null
	var w = b.get("_worn")
	if not (w is Dictionary):
		return null
	if slot == &"upper_rope":
		for k in w.keys():
			var it = w[k]
			if it != null and int(_getv(it, "kind", -1)) == 24:
				return it
		return null
	if w.has(slot):
		return w[slot]
	if slot == &"nipples_outer":
		for k in w.keys():
			var it = w[k]
			if it != null:
				var kd := int(_getv(it, "kind", -1))
				if kd not in [17, 25] and str(k) in ["nipples", "nipples_outer"]:
					return it
	return null

func _item_title(it: Variant) -> String:
	if it == null:
		return "空"
	var k := int(_getv(it, "kind", -1))
	var nm := str(_getv(it, "display_name", ""))
	if nm.is_empty():
		nm = KIND_NAMES[k] if k >= 0 and k < KIND_NAMES.size() else "种类%d" % k
	if bool(_getv(it, "has_lock", false)):
		nm += " [锁]"
	return nm

func _wardrobe_toggle(slot: StringName) -> void:
	var it = _worn_item(slot)
	if it != null:
		_remove_slot(slot)
	else:
		_open_options(slot)
	call_deferred("_render_wardrobe")

func _open_options(slot: StringName) -> void:
	var arr = wardrobe_catalog.get(slot, [])
	if not (arr is Array) or arr.is_empty():
		_toast("该部位没有可用选项（可能被外层装备覆盖）")
		return
	option_owner_slot = slot
	option_rows.clear()
	if option_popup != null and is_instance_valid(option_popup):
		option_popup.queue_free()
	option_popup = PopupPanel.new()
	option_popup.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.055, 0.085, 0.99), Color("6d93c4"), 12))
	ui_root.add_child(option_popup)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	option_popup.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var tl := _lbl_no_wrap("选择：%s（%d 项）" % [str(W_NAMES.get(slot, str(slot))), arr.size()], 21, Color("ffd36b"))
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tl)
	var x := _btn("关闭", 17, 46)
	x.custom_minimum_size = Vector2(96, 46)
	x.pressed.connect(func(): option_popup.hide())
	head.add_child(x)
	var scroll := ScrollContainer.new()
	var opt_h := 110.0 + float(arr.size()) * 56.0
	scroll.custom_minimum_size = Vector2(minf(_visible_size().x * 0.86, 820), minf(_visible_size().y * 0.66, opt_h))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_enable_touch_scroll(scroll)
	option_scroll = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)
	var cur = _worn_item(slot)
	var curk := int(_getv(cur, "kind", -1)) if cur != null else -1
	for pair in arr:
		var row: Array = pair[0]
		var b := _btn(("✓ " if int(row[1]) == curk and cur != null else "") + str(pair[1]), 17, 50)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_pick_option.bind(row))
		list.add_child(b)
	option_popup.popup_centered()
	_log("wardrobe open %s options=%d" % [str(slot), arr.size()])

func _pick_option(row: Array) -> void:
	if option_popup != null and is_instance_valid(option_popup):
		option_popup.hide()
	_equip_row(row)
	call_deferred("_render_wardrobe")

func _slot_of(row: Array) -> StringName:
	if row[0] is String or row[0] is StringName:
		return StringName(row[0])
	var idx := int(row[0])
	return all_slots[idx] if idx >= 0 and idx < all_slots.size() else &""

func _fits(row: Array) -> bool:
	var b := _body()
	if b == null:
		return false
	var slot: StringName = _slot_of(row)
	var kind := int(row[1])
	if _worn_item(slot) != null:
		return false
	if slot == &"upper_rope":
		if _worn_item(&"armbinder") != null or _worn_item(&"suit") != null:
			return false
		for key in [&"rope_shoulder_left", &"rope_shoulder_right", &"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm", &"wrist_rope"]:
			if _worn_item(key) != null:
				return false
		var wr = _worn_item(&"wrist")
		return wr == null or int(_getv(wr, "kind", -1)) == 5
	if slot == &"wrist" and _worn_item(&"wrist_rope") != null and kind != 5:
		return false
	if slot == &"nipples_outer" and kind == 18 and b.has_method("can_equip_chest_rope") and not bool(b.call("can_equip_chest_rope")):
		return false
	if slot == &"footwear" and (_worn_item(&"sole") != null or _worn_item(&"toes") != null):
		return false
	if slot == &"toes" and _worn_item(&"footwear") != null:
		return false
	if slot in [&"tape_left", &"tape_right"] and (_worn_item(&"tape_left") != null or _worn_item(&"tape_right") != null):
		return false
	if b.has_method("covered_by_suit") and bool(b.call("covered_by_suit", slot)):
		return false
	if b.has_method("covered_by_armbinder") and bool(b.call("covered_by_armbinder", slot)):
		return false
	return true

func _equip_row(row: Array) -> void:
	var b := _body()
	if b == null:
		_toast("还没有进入游戏")
		return
	var slot0: StringName = _slot_of(row)
	if _worn_item(slot0) != null:
		# 「选择」即替换：先取下同部位旧装备，避免用户再点一次「取下」。
		_remove_slot(slot0)
	if not _fits(row):
		_toast("该位置被外层装备覆盖，或该组合不兼容")
		return
	var slot: StringName = _slot_of(row)
	var kind := int(row[1])
	if kind == 24 and b.has_method("equip_upper_rope"):
		b.call("equip_upper_rope", int(row[2]), int(row[3]), int(row[4]), 0.8, false)
	elif kind == 29 and b.has_method("wear_garter"):
		b.call("wear_garter")
	elif kind == 20 and b.has_method("equip_egg"):
		b.call("equip_egg", &"vagina_inner" if int(row[2]) == 1 else &"anus_inner")
	elif b.has_method("equip_binding"):
		b.call("equip_binding", slot, kind, bool(row[4]), false, bool(row[2]), bool(row[3]), 0.8)
	else:
		_toast("游戏版本缺少 equip_binding")
		return
	var it = _worn_item(slot)
	if it != null and kind == 16:
		it.set_meta(&"white_cloth35", true)
	if it != null:
		_toast("已穿戴：%s → %s" % [str(W_NAMES.get(slot, str(slot))), _item_title(it)])
		_log("wardrobe equip ok %s kind=%d" % [str(slot), kind])
	else:
		_toast("穿戴失败：该组合需要前置装备，或被外层覆盖")
		_log("wardrobe equip FAIL %s kind=%d row=%s" % [str(slot), kind, str(row)])

func _equip_raw(row: Array) -> void:
	var b := _body()
	if b == null:
		return
	var slot: StringName = _slot_of(row)
	var kind := int(row[1])
	if kind == 24 and b.has_method("equip_upper_rope"):
		b.call("equip_upper_rope", int(row[2]), int(row[3]), int(row[4]), 0.8, false)
	elif kind == 29 and b.has_method("wear_garter"):
		b.call("wear_garter")
	elif kind == 20 and b.has_method("equip_egg"):
		var key = b.call("equip_egg", &"vagina_inner" if int(row[2]) == 1 else &"anus_inner")
		var w = b.get("_worn")
		if w is Dictionary and key != null and str(key) != "" and key != slot:
			if w.has(key):
				w[slot] = w[key]
				w.erase(key)
				b.call("_refresh_equipment")
	elif b.has_method("equip_binding"):
		b.call("equip_binding", slot, kind, bool(row[4]), false, bool(row[2]), bool(row[3]), 0.8)
	else:
		return
	var it = _worn_item(slot)
	if it == null and kind == 24:
		it = _worn_item(&"upper_rope")
	if it != null and kind == 16:
		it.set_meta(&"white_cloth35", true)
	if row.size() >= 6 and bool(row[5]):
		if b.has_method("add_lock"):
			b.call("add_lock", slot)
		if it != null:
			_put(it, "has_lock", true)

func _remove_slot(slot: StringName) -> void:
	var b := _body()
	if b == null:
		return
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	for pass_i in 6:
		var found := false
		for k in w.keys().duplicate():
			var it = w[k]
			var hit := str(k) == str(slot)
			if slot == &"upper_rope" and it != null and int(_getv(it, "kind", -1)) == 24:
				hit = true
			if slot == &"nipples_outer" and it != null:
				var kd := int(_getv(it, "kind", -1))
				if kd not in [17, 25] and str(k) in ["nipples", "nipples_outer"]:
					hit = true
			if hit:
				found = true
				_force_remove(b, k)
		if not found:
			break
	if _worn_item(slot) != null:
		_toast("未能取下：%s（可能被锁或被外层覆盖）" % str(W_NAMES.get(slot, str(slot))))
	else:
		_toast("已取下：%s" % str(W_NAMES.get(slot, str(slot))))
	_log("wardrobe remove %s worn=%d" % [str(slot), w.size()])

func _wardrobe_all_off() -> void:
	var b := _body()
	if b == null:
		return
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	var before: int = w.size()
	var last := -1
	for pass_i in 8:
		if w.size() == 0 or w.size() == last:
			break
		last = w.size()
		for k in w.keys().duplicate():
			_force_remove(b, k)
	if w.size() == 0:
		var p := _player()
		if p != null:
			for f in ["being_escorted", "restraint_controls", "restraint_moving", "locked", "movement_locked"]:
				_put(p, f, false)
	if w.size() == before:
		_toast("全部脱下失败：%d 件未取下（可能被锁）" % before)
	else:
		_toast("全部脱下：%d → %d 件" % [before, w.size()])
	_log("wardrobe all off %d -> %d" % [before, w.size()])
	call_deferred("_render_wardrobe")

func _wardrobe_lock_all(on: bool) -> void:
	var b := _body()
	if b == null:
		return
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	for k in w.keys():
		if on and b.has_method("add_lock"):
			b.call("add_lock", k)
		elif not on and b.has_method("unlock"):
			b.call("unlock", k)
		var it = w[k]
		if it != null:
			_put(it, "has_lock", on)
	_toast("已全部%s" % ("上锁" if on else "解锁"))
	call_deferred("_render_wardrobe")

func _apply_suit(index: int) -> void:
	var o := _online()
	if o == null or _body() == null:
		_toast("还没有进入游戏或房间")
		return
	var outfits = o.get("outfits")
	if outfits is Array and outfits.size() > index and o.has_method("apply_outfit"):
		o.call("apply_outfit", int(_getv(o, "me", 1)), index, true)
		_toast("已应用游戏原生套装 %d" % (index + 1))
		_log("suit native %d" % index)
		call_deferred("_render_wardrobe")
		return
	_suit_fallback(index)

func _row_for(slot: StringName, kind: int) -> Array:
	if wardrobe_catalog.is_empty():
		_wardrobe_refresh_catalog()
	var idx := all_slots.find(slot)
	if idx < 0:
		return []
	if slot == &"upper_rope":
		return [idx, 24, 1, 1, 3]
	var arr = wardrobe_catalog.get(slot, [])
	if arr is Array:
		for pair in arr:
			if int(pair[0][1]) == kind:
				return pair[0]
	return [idx, kind, 0, 0, 0]

func _suit_fallback(index: int) -> void:
	# 游戏原生 outfits 未就绪时的兜底：先清空，再按兼容顺序穿戴。
	_wardrobe_all_off()
	var lists := [
		[[&"suit", 15], [&"eyes", 3], [&"mouth", 2], [&"neck", 7], [&"ankle", 8], [&"footwear", 10], [&"nipples", 17]],
		[[&"upper_rope", 24], [&"eyes", 3], [&"mouth", 2], [&"nipples_outer", 18], [&"thigh_root", 28], [&"mid_thigh", 18], [&"above_knee", 18], [&"below_knee", 18], [&"mid_calf", 18], [&"ankle", 18]],
		[[&"mouth", 2], [&"neck", 7], [&"wrist", 5], [&"fingers", 21], [&"ankle", 23], [&"toes", 9], [&"nipples", 25]]
	]
	var list: Array = lists[index % lists.size()]
	var n := 0
	for pair in list:
		var row := _row_for(pair[0], int(pair[1]))
		if row.is_empty():
			continue
		if _fits(row):
			_equip_row(row)
			n += 1
	_toast("内置套装 %d：已穿戴 %d 件" % [(index % lists.size()) + 1, n])
	_log("suit fallback %d items=%d" % [index, n])
	call_deferred("_render_wardrobe")

func _save_preset(name: String) -> void:
	var b := _body()
	if b == null:
		return
	var w = b.get("_worn")
	if not (w is Dictionary):
		return
	var rows := []
	var rope_saved := false
	for k in w.keys():
		var it = w[k]
		if it == null:
			continue
		var kd := int(_getv(it, "kind", -1))
		var lock := bool(_getv(it, "has_lock", false))
		if kd == 24:
			# 上身绳缚是一整套，只存一次
			if rope_saved:
				continue
			rope_saved = true
			var set_ = it.get("upper_rope")
			if set_ != null:
				rows.append([str(k), 24, int(_getv(set_, "front", 0)), int(_getv(set_, "back", 0)), int(_getv(set_, "grade", 2)), lock])
				continue
		var site := 0
		if kd == 20:
			site = 1 if str(it.get("egg_site")) == "vagina_inner" else 0
		rows.append([str(k), kd, site if kd == 20 else int(_getv(it, "advanced", 0)), int(_getv(it, "navy", 0)), int(_getv(it, "dildo_gag", 0)), lock])
	var data := {}
	var f := FileAccess.open("user://modforge/presets.json", FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			data = parsed
		f.close()
	data[name] = rows
	var out := FileAccess.open("user://modforge/presets.json", FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(data, "  "))
		out.close()
	if name == "最严格拘束":
		_toast("已覆盖最严格拘束（%d 件）" % rows.size())
	else:
		_toast("预设 %s 已保存（%d 件）" % [name, rows.size()])
	_log("preset save %s rows=%d" % [name, rows.size()])

func _load_preset(name: String) -> void:
	var strict := name == "最严格拘束"
	var rows = null
	if strict:
		# 先用「覆盖最严格拘束」写进 presets.json 的最新数据；没有才用内置预载。
		var sf := FileAccess.open("user://modforge/presets.json", FileAccess.READ)
		if sf != null:
			var sp = JSON.parse_string(sf.get_as_text())
			sf.close()
			if sp is Dictionary and sp.get(name) is Array and sp[name].size() >= STRICT_PRESET.size():
				rows = sp[name]
		if rows == null:
			rows = STRICT_PRESET
	else:
		var f := FileAccess.open("user://modforge/presets.json", FileAccess.READ)
		if f == null:
			_toast("还没有预设文件")
			return
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if not (parsed is Dictionary) or not parsed.has(name):
			_toast("预设 %s 不存在" % name)
			return
		rows = parsed[name]
	_wardrobe_all_off()
	var n := 0
	for row in rows:
		if row is Array and row.size() >= 5:
			if strict:
				_equip_raw(row)
			else:
				_equip_row(row)
			n += 1
	if strict:
		_refresh_body(_body())
	_toast("已读取预设 %s（%d 项，当前 %d 件）" % [name, n, _worn_count()])
	_log("preset load %s rows=%d worn=%d" % [name, n, _worn_count()])
	call_deferred("_render_wardrobe")

# ============================================================================
# 页面 3：一键解锁（修复 0.3.18 g2_ 前缀）
# ============================================================================
func _page_unlock(page: VBoxContainer) -> void:
	page.add_child(_lbl("一键全解锁 · 0.3.18 修复版", 24, Color("ffb86b")))
	page.add_child(_lbl("旧工具写的是 user://escape_progress.cfg，但 0.3.18 已经迁移到 user://g2_ 前缀，所以看起来“用了没用”。本页直接写真正的文件。", 16, Color("ffd9a8")))
	page.add_child(_spacer(4))
	var b1 := _btn("① 持久全解锁（技能 21×3 级 / 录像带 / 8 法术 / 团队熟练度）", 18, 58)
	b1.pressed.connect(_persist_unlock)
	page.add_child(b1)
	var b2 := _btn("② 本局技能与法术拉满（当前局立即生效）", 18, 58)
	b2.pressed.connect(_live_unlock)
	page.add_child(b2)
	var b3 := _btn("③ 体检：检查 g2_ 文件 / 旧文件 / 前缀", 18, 58)
	b3.pressed.connect(_diagnose_unlock)
	page.add_child(b3)
	page.add_child(_spacer(6))
	page.add_child(_lbl("说明：", 18, Color("8fd6ff")))
	page.add_child(_lbl("· 持久解锁会先备份原 cfg 到 user://modforge/backup_unlock/。", 16, Color("b9c9e2")))
	page.add_child(_lbl("· 写完后回标题界面再进游戏；如果游戏正在运行且准备退出，退出时可能覆盖，建议写完直接重启游戏。", 16, Color("b9c9e2")))
	page.add_child(_lbl("· 装扮没有“解锁”门槛，所有可用组合都在「拘束工坊」页；本页不再清空 awards。", 16, Color("b9c9e2")))
	page.add_child(_spacer(6))
	var info := _lbl("", 16, Color("8fd6a8"))
	info.name = "UnlockInfo"
	page.add_child(info)

func _profile_prefix() -> String:
	var s := load("res://player/escape_progress.gd")
	if s != null and s.has_method("get_script_constant_map"):
		var m: Dictionary = s.get_script_constant_map()
		if m.has("PROFILE_PREFIX"):
			return str(m["PROFILE_PREFIX"])
	return "user://g2_"

func _backup_unlock(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace(" ", "_")
	var dir := "user://modforge/backup_unlock/" + stamp
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var dst := dir + "/" + path.get_file()
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(dst))
	_log("backup %s -> %s" % [path, dst])

func _persist_unlock() -> void:
	var prefix := _profile_prefix()
	var ep := prefix + "escape_progress.cfg"
	var tp := prefix + "talents.cfg"
	_backup_unlock(ep)
	_backup_unlock(tp)

	var cfg := ConfigFile.new()
	cfg.load(ep)
	cfg.set_value("escape", "credit", 30000)
	var tapes = cfg.get_value("escape", "tapes", {})
	if not (tapes is Dictionary):
		tapes = {}
	for id in SKILL_IDS:
		tapes[StringName(id)] = 40
	cfg.set_value("escape", "tapes", tapes)
	if not cfg.has_section_key("escape", "awards"):
		cfg.set_value("escape", "awards", {})
	if not cfg.has_section_key("escape", "tape_awards"):
		cfg.set_value("escape", "tape_awards", {})
	var e1 := cfg.save(ep)

	var tcfg := ConfigFile.new()
	tcfg.load(tp)
	var skills := {}
	for id in SKILL_IDS:
		skills[StringName(id)] = 3
	tcfg.set_value("build", "points", Vector3i(10, 10, 10))
	tcfg.set_value("build", "skills", skills)
	tcfg.set_value("build", "exchanged", 0)
	tcfg.set_value("build", "spells", SPELLS)
	var sens = tcfg.get_value("build", "sensitivity", {})
	if not (sens is Dictionary):
		sens = {}
	for k in ["nipples", "vagina", "anus", "thigh_root", "sole"]:
		sens[k] = 3
	tcfg.set_value("build", "sensitivity", sens)
	# 游戏实际读取的是独立的 [sensitivity] 段（旧解锁脚本也是这么写的）。
	for k in ["nipples", "vagina", "anus", "thigh_root", "sole"]:
		tcfg.set_value("sensitivity", k, 3)
	var e2 := tcfg.save(tp)

	var team := ConfigFile.new()
	team.set_value("factory", "points", Vector3i(10, 10, 10))
	team.set_value("factory", "skills", skills)
	team.set_value("factory", "spells", SPELLS)
	var e3 := team.save("user://factory_team_talents_v1.cfg")

	var practice := "[wear]\n"
	var lines := []
	for kind in range(30):
		for adv in 2:
			for navy in 2:
				for dildo in 2:
					lines.append("%d_%d_%d_%d=3.2" % [kind, adv, navy, dildo])
	for front in 2:
		for back in 2:
			for grade in range(5):
				lines.append("24_%d_%d_%d=3.2" % [front, back, grade])
	practice += "\n".join(lines) + "\n"
	var pf := FileAccess.open("user://house_coop_practice_v1.cfg", FileAccess.WRITE)
	if pf != null:
		pf.store_string(practice)
		pf.close()
	var e4 := OK if pf != null else FAILED

	_apply_loadout_skills()
	_apply_team_runs(skills)

	var info := _find_page_label("UnlockInfo")
	var msg := "完成：%s | %s | 团队 %s | 熟练度 %s" % [
		"OK" if e1 == OK else str(e1), "OK" if e2 == OK else str(e2),
		"OK" if e3 == OK else str(e3), "OK" if e4 == OK else str(e4)]
	if info != null:
		info.text = msg
	_toast("持久全解锁完成，建议重启游戏")
	_log("persist unlock prefix=%s ep=%s tp=%s practice=%d" % [prefix, str(e1), str(e2), lines.size()])

func _apply_loadout_skills() -> void:
	var path := "user://house_coop_loadout_v1.cfg"
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var re := RegEx.new()
	re.compile('&"([a-z_]+)":\\s*\\d+')
	var out := re.sub(text, '&"$1": 3', true)
	var w := FileAccess.open(path, FileAccess.WRITE)
	if w != null:
		w.store_string(out)
		w.close()

func _apply_team_runs(skills: Dictionary) -> void:
	var path := "user://factory_team_runs_v1.cfg"
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var secs := []
	for line in text.split("\n"):
		var t := line.strip_edges()
		if t.begins_with("[") and t.ends_with("]"):
			secs.append(t.substr(1, t.length() - 2))
	if secs.is_empty():
		return
	var parts := []
	for s in secs:
		parts.append("[%s]\n\npoints=Vector3i(10, 10, 10)\nskills=%s\nspells=%s\nrope=true\n" % [s, var_to_str(skills), var_to_str(SPELLS)])
	var w := FileAccess.open(path, FileAccess.WRITE)
	if w != null:
		w.store_string("\n".join(parts))
		w.close()

func _live_unlock() -> void:
	var p := _player()
	if p == null:
		_toast("还没有进入游戏")
		return
	var build = p.get("build")
	if build == null:
		_toast("找不到 player.build")
		return
	var skills := {}
	for id in SKILL_IDS:
		skills[StringName(id)] = 3
	_put(build, "skills", skills)
	_put(build, "points", Vector3i(10, 10, 10))
	var spells := []
	for sp in SPELLS:
		var r = load(sp)
		if r != null:
			spells.append(r)
	if not spells.is_empty():
		_put(build, "spells", spells)
	var sens = build.get("sensitivity")
	if sens is Dictionary:
		for k in ["nipples", "vagina", "anus", "thigh_root", "sole"]:
			sens[k] = 3
	var info := _find_page_label("UnlockInfo")
	if info != null:
		info.text = "本局已拉满：21 技能 3 级、8 法术、点数 (10,10,10)。"
	_toast("本局技能/法术已拉满")
	_log("live unlock skills=%d spells=%d" % [skills.size(), spells.size()])

func _diagnose_unlock() -> void:
	var prefix := _profile_prefix()
	var ep := prefix + "escape_progress.cfg"
	var tp := prefix + "talents.cfg"
	var lines := []
	lines.append("prefix=" + prefix)
	lines.append("g2_progress=" + str(FileAccess.file_exists(ep)))
	lines.append("g2_talents=" + str(FileAccess.file_exists(tp)))
	lines.append("old_progress=" + str(FileAccess.file_exists("user://escape_progress.cfg")))
	lines.append("team=" + str(FileAccess.file_exists("user://factory_team_talents_v1.cfg")))
	lines.append("practice=" + str(FileAccess.file_exists("user://house_coop_practice_v1.cfg")))
	if FileAccess.file_exists(ep):
		var c := ConfigFile.new()
		c.load(ep)
		lines.append("credit=" + str(c.get_value("escape", "credit", "?")))
		var t = c.get_value("escape", "tapes", {})
		lines.append("tapes=" + str(t.size() if t is Dictionary else "?"))
	if FileAccess.file_exists(tp):
		var c2 := ConfigFile.new()
		c2.load(tp)
		var sk = c2.get_value("build", "skills", {})
		lines.append("skills=" + str(sk.size() if sk is Dictionary else "?"))
		var sn = c2.get_value("build", "sensitivity", {})
		lines.append("sens=" + str(sn))
	var s := " | ".join(lines)
	var info := _find_page_label("UnlockInfo")
	if info != null:
		info.text = s
	_log("unlock diag: " + s)
	_toast("体检结果已写入日志")

func _find_page_label(n: String) -> Label:
	var l := page_box.find_child(n, true, false)
	return l if l is Label else null

# ============================================================================
# 页面 4：模组市场
# ============================================================================
func _page_market(page: VBoxContainer) -> void:
	page.add_child(_lbl("模组市场 · 插件上传 / 下载 / 安装", 24, Color("b9a7ff")))
	page.add_child(_lbl("在电脑上启动市场服务器，浏览器上传 .mfmod；游戏里刷新即可安装。Android 默认连 10.0.2.2:8899（雷电/模拟器宿主）。", 15, Color("a9bdd9")))
	page.add_child(_spacer(2))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	var edit := LineEdit.new()
	edit.text = market_url
	edit.placeholder_text = "http://127.0.0.1:8899"
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size = Vector2(0, 48)
	if font != null:
		edit.add_theme_font_override("font", font)
	edit.add_theme_font_size_override("font_size", 17)
	edit.name = "MarketUrl"
	row.add_child(edit)
	var save := _btn("保存", 17, 48)
	save.custom_minimum_size = Vector2(88, 48)
	save.pressed.connect(_save_market_url.bind(edit))
	row.add_child(save)
	var refresh := _btn("刷新市场", 17, 48)
	refresh.custom_minimum_size = Vector2(132, 48)
	refresh.pressed.connect(_market_fetch)
	row.add_child(refresh)
	var openweb := _btn("打开网页", 17, 48)
	openweb.custom_minimum_size = Vector2(120, 48)
	openweb.pressed.connect(_open_market_web)
	row.add_child(openweb)
	market_info = _lbl("", 16, Color("9fb2d0"))
	page.add_child(market_info)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, maxf(300, _visible_size().y * 0.55))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_enable_touch_scroll(scroll)
	market_scroll = scroll
	market_box = VBoxContainer.new()
	market_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	market_box.add_theme_constant_override("separation", 8)
	scroll.add_child(market_box)
	_market_render()

func _setup_market() -> void:
	market_http = HTTPRequest.new()
	market_http.timeout = 15.0
	market_http.request_completed.connect(_on_http_completed)
	add_child(market_http)

func _default_market_url() -> String:
	if OS.get_name() == "Android":
		return "http://10.0.2.2:8899"
	return "http://127.0.0.1:8899"

func _load_cfg() -> void:
	market_url = _default_market_url()
	var f := FileAccess.open(CFG_PATH, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary and parsed.has("market_url"):
			market_url = _normalize_url(str(parsed["market_url"]))
	_setup_market()
	var ef := FileAccess.open(ENABLED_PATH, FileAccess.READ)
	if ef != null:
		var em = JSON.parse_string(ef.get_as_text())
		ef.close()
		if em is Dictionary:
			enabled_map = em

func _normalize_url(u: String) -> String:
	var s := u.strip_edges().rstrip("/")
	if s.begins_with("ttp://"):
		s = "h" + s
	if not s.is_empty() and not s.contains("://"):
		s = "http://" + s
	return s

func _save_market_url(edit: LineEdit) -> void:
	market_url = _normalize_url(edit.text)
	var f := FileAccess.open(CFG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"market_url": market_url}, "  "))
		f.close()
	_toast("市场地址已保存：" + market_url)
	_log("market url=" + market_url)

func _open_market_web() -> void:
	if market_url.is_empty():
		return
	OS.shell_open(market_url)

func _market_fetch() -> void:
	if market_http == null:
		return
	if market_busy:
		_toast("上一次请求还没完成")
		return
	market_url = _normalize_url(market_url)
	if market_url.is_empty():
		_toast("请先填写市场地址")
		return
	market_busy = true
	market_action = "catalog"
	if market_info != null:
		market_info.text = "正在连接 %s ..." % market_url
	var err := market_http.request(market_url.rstrip("/") + "/api/mods")
	if err != OK:
		market_busy = false
		market_info.text = "请求失败：%s" % str(err)
		_log("market request error %s" % str(err))

func _on_http_completed(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	market_busy = false
	if market_action == "catalog":
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			# 雷电/模拟器里 10.0.2.2 不一定通；自动回退到本机局域网地址。
			if OS.get_name() == "Android" and market_url.contains("10.0.2.2") and not bool(market_pending.get("lan_tried", false)):
				market_pending["lan_tried"] = true
				market_url = "http://192.168.2.7:8899"
				if market_info != null:
					market_info.text = "10.0.2.2 不通，自动尝试局域网 %s ..." % market_url
				_log("market fallback -> " + market_url)
				market_action = ""
				_market_fetch()
				return
			if market_info != null:
				market_info.text = "市场连接失败（result=%d code=%d）。先启动 04_市场服务器/启动市场.bat。" % [result, code]
			_log("market catalog fail result=%d code=%d" % [result, code])
			return
		var text := body.get_string_from_utf8()
		var parsed = JSON.parse_string(text)
		market_list.clear()
		if parsed is Array:
			market_list = parsed
		elif parsed is Dictionary and parsed.get("mods") is Array:
			market_list = parsed["mods"]
		if market_info != null:
			market_info.text = "市场已连接：%d 个插件" % market_list.size()
		_log("market catalog ok mods=%d" % market_list.size())
		_market_render()
	elif market_action == "install":
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			_install_downloaded()
		else:
			if market_info != null:
				market_info.text = "下载失败（result=%d code=%d）" % [result, code]
			_log("market download fail result=%d code=%d" % [result, code])
		market_action = ""
		market_http.download_file = ""
	elif market_action == "upload_ping":
		pass
	market_action = ""

func _market_render() -> void:
	if market_box == null or not is_instance_valid(market_box):
		return
	for c in market_box.get_children():
		c.queue_free()
	if market_list.is_empty():
		var tips := _lbl("还没有目录。点「刷新市场」；如果失败，先运行市场服务器（04_市场服务器/启动市场.bat），再填对地址。", 17, Color("ffb3b3"))
		market_box.add_child(tips)
		var built := _lbl("内置插件（已随游戏加载）：修改器 31 项 · 拘束工坊 · 一键解锁 · Mod 加载器", 16, Color("8fd6a8"))
		market_box.add_child(built)
		return
	for m in market_list:
		if not (m is Dictionary):
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style(Color("121d30"), Color("3c5b86"), 10))
		market_box.add_child(card)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)
		var h := HBoxContainer.new()
		vb.add_child(h)
		var name_lbl := _lbl_no_wrap("%s  v%s" % [str(m.get("name", m.get("id", "?"))), str(m.get("version", "?"))], 20, Color("ffd36b"))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name_lbl)
		var installed := _is_mod_installed(str(m.get("id", "")))
		var act := _btn("已安装" if installed else "安装", 17, 46)
		act.custom_minimum_size = Vector2(110, 46)
		act.disabled = installed
		act.pressed.connect(_market_install.bind(m))
		h.add_child(act)
		vb.add_child(_lbl("作者：%s · %s" % [str(m.get("author", "未知")), str(m.get("game", "0.3.18"))], 15, Color("9fb2d0")))
		var desc := _lbl(str(m.get("description", "")), 16, Color("c9d6ea"))
		vb.add_child(desc)
		var tags = m.get("tags", [])
		if tags is Array and not tags.is_empty():
			vb.add_child(_lbl("标签：" + ", ".join(tags), 14, Color("8ea3c2")))

func _is_mod_installed(id: String) -> bool:
	for m in installed_mods:
		if str(m.get("meta", {}).get("id", "")) == id:
			return true
	return false

func _market_install(m: Dictionary) -> void:
	var id := str(m.get("id", ""))
	var ver := str(m.get("version", "1.0.0"))
	if id.is_empty():
		_toast("插件缺少 id")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOWNLOAD_DIR))
	var path := "%s/%s-%s.mfmod" % [DOWNLOAD_DIR, id, ver]
	market_pending = {"id": id, "version": ver, "path": path}
	market_action = "install"
	market_busy = true
	market_http.download_file = ProjectSettings.globalize_path(path)
	var url := "%s/api/mods/%s/download?version=%s" % [market_url.rstrip("/"), id.uri_encode(), ver.uri_encode()]
	if market_info != null:
		market_info.text = "正在下载 %s v%s ..." % [id, ver]
	var err := market_http.request(url)
	if err != OK:
		market_busy = false
		market_action = ""
		market_http.download_file = ""
		market_info.text = "下载请求失败：%s" % str(err)

func _install_downloaded() -> void:
	var id := str(market_pending.get("id", "mod"))
	var src := str(market_pending.get("path", ""))
	if not FileAccess.file_exists(src):
		_toast("下载文件不存在：" + src)
		return
	var dst := "%s/%s.mfmod" % [MODS_DIR, id]
	DirAccess.copy_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(dst))
	enabled_map[id] = true
	_save_enabled()
	_log("market installed %s -> %s" % [id, dst])
	_toast("插件 %s 已安装，正在热加载" % id)
	_reload_external_mods()
	if market_info != null:
		market_info.text = "已安装 %s。可在「已安装 Mod」查看开关。" % id

# ============================================================================
# 页面 5：已安装 Mod / 加载器
# ============================================================================
func _page_mods(page: VBoxContainer) -> void:
	page.add_child(_lbl("已安装 Mod · 内置与外部插件", 24, Color("8fe0b0")))
	page.add_child(_lbl("外部插件格式 .mfmod（zip：mod.json + main.gd）。PC 也可以直接放 <游戏目录>/mods/。", 15, Color("a9bdd9")))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	page.add_child(bar)
	var reload := _btn("重新扫描 / 热加载", 17, 48)
	reload.pressed.connect(_reload_external_mods)
	bar.add_child(reload)
	var selftest := _btn("运行自检", 17, 48)
	selftest.pressed.connect(run_selftest)
	bar.add_child(selftest)
	var openlog := _btn("打开日志目录", 17, 48)
	openlog.pressed.connect(_open_user_dir)
	bar.add_child(openlog)
	mods_info = _lbl("", 15, Color("9fb2d0"))
	page.add_child(mods_info)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, maxf(300, _visible_size().y * 0.55))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_enable_touch_scroll(scroll)
	mods_scroll = scroll
	mods_box = VBoxContainer.new()
	mods_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mods_box.add_theme_constant_override("separation", 6)
	scroll.add_child(mods_box)
	_render_mods()

func _open_user_dir() -> void:
	var p := ProjectSettings.globalize_path("user://")
	OS.shell_open(p)

func _render_mods() -> void:
	if mods_box == null or not is_instance_valid(mods_box):
		return
	for c in mods_box.get_children():
		c.queue_free()
	var builtins := [
		{"id": "trainer", "name": "风灵月影 31 项", "version": VERSION, "desc": "内置 · 修改器页"},
		{"id": "wardrobe", "name": "拘束工坊 真实目录", "version": VERSION, "desc": "内置 · 全部部位/种类"},
		{"id": "unlock", "name": "一键全解锁 g2_ 修复", "version": VERSION, "desc": "内置 · 持久/本局解锁"},
		{"id": "loader", "name": "Mod 加载器", "version": VERSION, "desc": "内置 · .mfmod / 文件夹"}
	]
	for b in builtins:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _panel_style(Color("10251c"), Color("3c7a5b"), 8))
		mods_box.add_child(row)
		var h := HBoxContainer.new()
		row.add_child(h)
		var l := _lbl_no_wrap("%s  v%s" % [b["name"], b["version"]], 18, Color("9ff0bd"))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
		var tag := _lbl_no_wrap("内置", 16, Color("77c99a"))
		tag.custom_minimum_size = Vector2(64, 0)
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(tag)
	mods_box.add_child(_spacer(4))
	mods_box.add_child(_lbl("外部插件（%d）" % installed_mods.size(), 18, Color("ffd36b")))
	if installed_mods.is_empty():
		mods_box.add_child(_lbl("还没有外部插件。去「模组市场」安装，或把 .mfmod 放进 user://modforge/mods/。", 16, Color("9fb2d0")))
	for m in installed_mods:
		var meta: Dictionary = m.get("meta", {})
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _panel_style(Color("141c2e"), Color("4e6f9e"), 8))
		mods_box.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		row.add_child(h)
		var info := _lbl_no_wrap("%s  v%s  ·  %s" % [str(meta.get("name", meta.get("id", "?"))), str(meta.get("version", "?")), str(meta.get("author", ""))], 17, Color("e8eefc"))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		var id := str(meta.get("id", ""))
		var on := bool(m.get("enabled", enabled_map.get(id, true)))
		var toggle := _btn("已启用" if on else "已禁用", 16, 44)
		toggle.toggle_mode = true
		toggle.set_pressed_no_signal(on)
		toggle.toggled.connect(_toggle_mod.bind(id, m))
		h.add_child(toggle)
		var del := _btn("卸载", 16, 44)
		del.add_theme_stylebox_override("normal", _btn_style(Color("4a2228"), Color("a85663")))
		del.pressed.connect(_uninstall_mod.bind(id, m))
		h.add_child(del)
	if mods_info != null:
		mods_info.text = "内置 4 个 · 外部 %d 个（已加载 %d）· 日志：user://modforge.log" % [installed_mods.size(), mods.size()]

func _toggle_mod(on: bool, id: String, m: Dictionary) -> void:
	enabled_map[id] = on
	m["enabled"] = on
	_save_enabled()
	_log("mod toggle %s -> %s" % [id, str(on)])
	_reload_external_mods()

func _uninstall_mod(id: String, m: Dictionary) -> void:
	var path := str(m.get("path", ""))
	if path.begins_with(MODS_DIR):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		elif DirAccess.open(path) != null:
			_remove_dir_recursive(path)
	enabled_map.erase(id)
	_save_enabled()
	_log("mod uninstall %s" % id)
	_reload_external_mods()

func _mod_cache_dir(id: String) -> String:
	return CACHE_DIR.path_join(id)

func _mod_data_dir(id: String) -> String:
	return DATA_DIR.path_join(id)

func _save_enabled() -> void:
	var f := FileAccess.open(ENABLED_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(enabled_map, "  "))
		f.close()

func _scan_and_load_mods() -> void:
	mods.clear()
	installed_mods.clear()
	external_nodes.clear()
	external_refs.clear()
	var dirs := [MODS_DIR]
	if OS.get_name() != "Android":
		var exe := OS.get_executable_path()
		if not exe.is_empty():
			dirs.append(exe.get_base_dir().path_join("mods"))
	for dir in dirs:
		var da := DirAccess.open(dir)
		if da == null:
			continue
		for f in da.get_files():
			if not (f.ends_with(".mfmod") or f.ends_with(".zip")):
				continue
			var path: String = dir.path_join(f)
			_load_mod_file(path)
		for sub in da.get_directories():
			var p2: String = dir.path_join(sub)
			if FileAccess.file_exists(p2.path_join("mod.json")):
				_load_mod_file(p2)
	_render_mods()

func _id_from_path(path: String) -> String:
	var f := path.get_file()
	if f.ends_with(".mfmod"):
		f = f.substr(0, f.length() - 6)
	elif f.ends_with(".zip"):
		f = f.substr(0, f.length() - 4)
	return f

func _read_manifest(path: String) -> Dictionary:
	var txt := ""
	if DirAccess.open(path) != null:
		var f := FileAccess.open(path.path_join("mod.json"), FileAccess.READ)
		if f != null:
			txt = f.get_as_text()
			f.close()
	else:
		var z := ZIPReader.new()
		if z.open(path) != OK:
			return {}
		var b := z.read_file("mod.json")
		z.close()
		txt = b.get_string_from_utf8()
	if txt.is_empty():
		return {}
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}

func _extract_package(path: String, dest: String) -> bool:
	_remove_dir_recursive(dest)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dest))
	if DirAccess.open(path) != null and not FileAccess.file_exists(path):
		var da := DirAccess.open(path)
		if da == null:
			return false
		for f in da.get_files():
			_copy_file(path.path_join(f), dest.path_join(f))
		for d in da.get_directories():
			_copy_dir(path.path_join(d), dest.path_join(d))
		return true
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return false
	var files := z.get_files()
	for f in files:
		if f.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dest.path_join(f)))
			continue
		var data := z.read_file(f)
		var out := dest.path_join(f)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
		var w := FileAccess.open(out, FileAccess.WRITE)
		if w != null:
			w.store_buffer(data)
			w.close()
	z.close()
	return true

func _copy_file(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst.get_base_dir()))
	DirAccess.copy_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(dst))

func _copy_dir(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst))
	var da := DirAccess.open(src)
	if da == null:
		return
	for f in da.get_files():
		_copy_file(src.path_join(f), dst.path_join(f))
	for d in da.get_directories():
		_copy_dir(src.path_join(d), dst.path_join(d))

func _remove_dir_recursive(path: String) -> void:
	var da := DirAccess.open(path)
	if da == null:
		return
	if da == null:
		return
	for f in da.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path.path_join(f)))
	for d in da.get_directories():
		_remove_dir_recursive(path.path_join(d))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _load_mod_file(path: String) -> void:
	var meta := _read_manifest(path)
	if meta.is_empty():
		_log("mod manifest missing: " + path)
		return
	var id := str(meta.get("id", _id_from_path(path)))
	if id.is_empty():
		return
	meta["id"] = id
	var rec := {"meta": meta, "path": path, "enabled": bool(enabled_map.get(id, true)), "node": null}
	installed_mods.append(rec)
	if not bool(rec["enabled"]):
		return
	var cache := CACHE_DIR.path_join(id)
	if not _extract_package(path, cache):
		_log("mod extract failed: " + path)
		return
	var entry_file := str(meta.get("entry", "main.gd"))
	var src_path := cache.path_join(entry_file)
	var f := FileAccess.open(src_path, FileAccess.READ)
	if f == null:
		_log("mod entry missing: " + src_path)
		return
	var src := f.get_as_text()
	f.close()
	var g := GDScript.new()
	g.source_code = src
	var err := g.reload()
	if err != OK:
		_log("mod compile failed %s err=%d" % [id, err])
		return
	var inst = g.new()
	if inst == null:
		_log("mod instantiate failed: " + id)
		return
	if inst is Node:
		inst.name = "Mod_" + id
		add_child(inst)
		external_nodes.append(inst)
	else:
		external_refs.append(inst)
	if inst.has_method("mod_init"):
		inst.call("mod_init", ModAPI.new(self, meta))
	rec["node"] = inst
	mods.append(rec)
	_log("mod loaded %s v%s entry=%s" % [id, str(meta.get("version", "?")), entry_file])

func _reload_external_mods() -> void:
	for n in external_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	external_nodes.clear()
	external_refs.clear()
	var keep := []
	for t in tabs_data:
		if not bool(t.get("external", false)):
			keep.append(t)
	tabs_data = keep
	_scan_and_load_mods()
	_rebuild_tab_bar()
	if current_page >= tabs_data.size():
		current_page = 0
	_select_page(current_page)
	_toast("Mod 已重新加载")

# ============================================================================
# 自检
# ============================================================================
func run_selftest() -> void:
	_log("===== SELFTEST BEGIN =====")
	_log("version=%s platform=%s viewport=%s" % [VERSION, OS.get_name(), str(_visible_size())])
	_log("online=%s stage=%s player=%s body=%s" % [
		str(_online() != null), str(_stage() != null), str(_player() != null), str(_body() != null)])
	_log("profile_prefix=%s" % _profile_prefix())
	_log("trainer_items=%d trainer_on=%d" % [TR.size(), trainer_on.size()])
	var b := _body()
	if b != null:
		var w = b.get("_worn")
		_log("body worn=%d equip_binding=%s unlock=%s take_off=%s" % [
			(w.size() if w is Dictionary else -1), str(b.has_method("equip_binding")),
			str(b.has_method("unlock")), str(b.has_method("take_off"))])
		_wardrobe_refresh_catalog()
		var total := 0
		for k in wardrobe_catalog:
			total += (wardrobe_catalog[k] as Array).size()
		_log("wardrobe slots=%d options=%d" % [wardrobe_catalog.size(), total])
	else:
		_log("wardrobe: no body (title screen)")
	_log("mods external=%d builtin=4" % mods.size())
	_log("market_url=%s" % market_url)
	_log("===== SELFTEST END =====")
	_toast("自检完成，详情见 user://modforge.log")

# ============================================================================
# 外部 Mod API
# ============================================================================
class ModAPI extends RefCounted:
	var forge
	var meta: Dictionary

	func _init(f, m: Dictionary):
		forge = f
		meta = m

	func log(msg: String) -> void:
		forge._log("[mod:%s] %s" % [str(meta.get("id", "?")), msg])

	func notify(msg: String) -> void:
		forge._toast(str(msg))

	func player() -> Node:
		return forge._player()

	func body() -> Node:
		return forge._body()

	func online() -> Node:
		return forge._online()

	func find_all(suffix: String) -> Array:
		return forge._fa(suffix)

	func find_one(suffix: String) -> Node:
		return forge._f1(suffix)

	func add_tab(title: String, builder: Callable) -> void:
		forge._add_tab(str(title), builder, true)
		forge._rebuild_tab_bar()

	func cache_dir() -> String:
		return forge._mod_cache_dir(str(meta.get("id", "mod")))

	func save_json(name: String, data: Variant) -> void:
		var dir: String = forge._mod_data_dir(str(meta.get("id", "mod")))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var f := FileAccess.open(dir.path_join(name + ".json"), FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(data, "  "))
			f.close()

	func load_json(name: String) -> Variant:
		var p: String = forge._mod_data_dir(str(meta.get("id", "mod"))).path_join(name + ".json")
		var f := FileAccess.open(p, FileAccess.READ)
		if f == null:
			return null
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		return parsed