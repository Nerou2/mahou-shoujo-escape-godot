extends Node
# 高级特质面板：直接改 player.build 的 skills / loadout / sensitivity / points。
# 原版数据来自 talent_build.gd；这里不写存档文件，只改当前局。

var api
var status: Label
var skill_boxes := {}
var spell_boxes := {}
var all_spells: CheckBox
var extra_points: CheckBox
var sens_full: CheckBox
var auto_apply := true
var last_player
var applied_for = null

const SKILL_IDS := ["affinity", "balance", "blade", "breath", "contortion", "current", "endurance",
	"eye", "focus", "home", "lucid", "luck", "patience", "power", "pyramid",
	"reserve", "sense", "stride", "swift", "toes", "wave"]
const SKILL_NAMES := {
	"affinity": "亲和", "balance": "平衡", "blade": "刃术", "breath": "呼吸",
	"contortion": "柔术", "current": "魔流", "endurance": "耐力", "eye": "眼力",
	"focus": "专注", "home": "归途", "lucid": "清醒", "luck": "幸运",
	"patience": "忍耐", "power": "力量", "pyramid": "金字塔", "reserve": "储备",
	"sense": "感知", "stride": "步幅", "swift": "迅捷", "toes": "脚趾", "wave": "波动"
}
const SPELLS := ["res://player/muscle_spell.tres", "res://player/decoy_spell.tres",
	"res://player/invisible_spell.tres", "res://player/calm_spell.tres",
	"res://player/remote_spell.tres", "res://player/burst_spell.tres",
	"res://player/blade_spell.tres", "res://player/teleport_spell.tres"]
const SENS := ["nipples", "vagina", "anus", "thigh_root", "sole"]
const SENS_NAMES := {"nipples": "乳头", "vagina": "小穴", "anus": "后庭", "thigh_root": "腿根", "sole": "足底"}

var checked_skills := {}
var checked_spells := {}

func mod_init(a) -> void:
	api = a
	for id in SKILL_IDS:
		checked_skills[id] = true
	for sp in SPELLS:
		checked_spells[sp] = true
	var saved = api.load_json("settings")
	if saved is Dictionary:
		auto_apply = bool(saved.get("auto", true))
		all_spells = null
		if saved.get("skills") is Dictionary:
			for id in SKILL_IDS:
				checked_skills[id] = bool(saved["skills"].get(id, true))
		if saved.get("spells") is Array:
			for sp in SPELLS:
				checked_spells[sp] = sp in saved["spells"]
	api.add_tab("高级特质", func(p): _build(p))
	set_process(true)
	api.log("advanced_traits loaded")

func _build(p: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "高级特质 · 全项目面板"
	title.add_theme_font_size_override("font_size", 24)
	p.add_child(title)
	var desc := Label.new()
	desc.text = "勾选后点「应用」；只改当前局。技能 21 项、法术 8 个、敏感 5 处、额外点数。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(desc)
	var auto := CheckBox.new()
	auto.text = "进入游戏自动应用"
	auto.set_pressed_no_signal(auto_apply)
	auto.toggled.connect(func(v): auto_apply = v; _save())
	p.add_child(auto)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	p.add_child(bar)
	for pair in [["全选技能", true], ["全不选技能", false]]:
		var btn := Button.new()
		btn.text = pair[0]
		btn.custom_minimum_size = Vector2(130, 48)
		btn.pressed.connect(_set_all_skills.bind(pair[1]))
		bar.add_child(btn)
	var apply := Button.new()
	apply.text = "应用到当前角色"
	apply.custom_minimum_size = Vector2(190, 48)
	apply.pressed.connect(_apply_now)
	bar.add_child(apply)

	p.add_child(_label("技能", 20, Color("8fd6ff")))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	p.add_child(grid)
	for id in SKILL_IDS:
		var cb := CheckBox.new()
		cb.text = "%s 3级" % str(SKILL_NAMES.get(id, id))
		cb.set_pressed_no_signal(bool(checked_skills.get(id, true)))
		cb.toggled.connect(_on_skill.bind(id))
		grid.add_child(cb)
		skill_boxes[id] = cb

	p.add_child(_label("法术", 20, Color("8fd6ff")))
	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 10)
	sgrid.add_theme_constant_override("v_separation", 4)
	p.add_child(sgrid)
	for sp in SPELLS:
		var res = load(sp)
		var nm: String = str(res.get("resource_name")) if res != null else String(sp).get_file()
		var cb := CheckBox.new()
		cb.text = nm
		cb.set_pressed_no_signal(bool(checked_spells.get(sp, true)))
		cb.toggled.connect(_on_spell.bind(sp))
		sgrid.add_child(cb)
		spell_boxes[sp] = cb

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	p.add_child(row)
	all_spells = CheckBox.new()
	all_spells.text = "全部法术直接解锁（debug_all_spells）"
	all_spells.set_pressed_no_signal(true)
	row.add_child(all_spells)
	extra_points = CheckBox.new()
	extra_points.text = "额外点数 10/10/10"
	extra_points.set_pressed_no_signal(true)
	row.add_child(extra_points)
	sens_full = CheckBox.new()
	sens_full.text = "全身敏感 5 处拉满"
	sens_full.set_pressed_no_signal(true)
	row.add_child(sens_full)

	var save := Button.new()
	save.text = "保存勾选"
	save.custom_minimum_size = Vector2(140, 48)
	save.pressed.connect(_save)
	p.add_child(save)
	status = Label.new()
	status.text = "等待进入游戏……"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(status)
	_update_status()

func _label(t: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _set_all_skills(v: bool) -> void:
	for id in SKILL_IDS:
		checked_skills[id] = v
		if skill_boxes.get(id) is CheckBox:
			skill_boxes[id].set_pressed_no_signal(v)
	_save()

func _on_skill(v: bool, id: String) -> void:
	checked_skills[id] = v
	_save()

func _on_spell(v: bool, sp: String) -> void:
	checked_spells[sp] = v
	_save()

func _save() -> void:
	api.save_json("settings", {
		"auto": auto_apply,
		"skills": checked_skills,
		"spells": SPELLS.filter(func(s): return bool(checked_spells.get(s, true)))
	})

func _process(_dt: float) -> void:
	var p = api.player()
	if p == null:
		return
	if p != last_player:
		last_player = p
		applied_for = null
	if auto_apply and applied_for != p:
		applied_for = p
		call_deferred("_apply_now")

func _apply_now() -> void:
	var p = api.player()
	if p == null:
		_notify("先进入游戏")
		return
	var build = p.get("build")
	if build == null:
		_notify("找不到 player.build")
		return
	var skills := {}
	for id in SKILL_IDS:
		skills[StringName(id)] = 3 if bool(checked_skills.get(id, true)) else 0
	build.set("skills", skills)
	var loadout := []
	for sp in SPELLS:
		if bool(checked_spells.get(sp, true)):
			var res = load(sp)
			if res != null:
				loadout.append(res)
	build.set("loadout", loadout)
	build.set("points", Vector3i(10, 10, 10) if extra_points == null or extra_points.button_pressed else Vector3i.ZERO)
	if sens_full == null or sens_full.button_pressed:
		var sens = build.get("sensitivity")
		if not (sens is Dictionary):
			sens = {}
		for k in SENS:
			sens[k] = 10
		build.set("sensitivity", sens)
	if all_spells == null or all_spells.button_pressed:
		p.set("debug_all_spells", true)
	if build.has_signal("changed"):
		build.emit_signal("changed")
	api.log("advanced_traits applied skills=%d spells=%d" % [skills.size(), loadout.size()])
	_notify("高级特质已应用：%d 技能 / %d 法术" % [skills.size(), loadout.size()])
	_update_status()

func _notify(t: String) -> void:
	api.notify(t)
	if status != null:
		status.text = t

func _update_status() -> void:
	if status == null:
		return
	var p = api.player()
	status.text = "等待进入游戏……" if p == null else "已加载高级特质面板；修改后点应用。"
