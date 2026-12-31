extends ColorRect

const Build := preload("res://player/talent_build.gd")
const PresetList := preload("res://factory/preset_list.gd")
const Style := preload("res://factory/interface_finish.gd")
const CommandFace := preload("res://factory/command_face.gd")
const StatusStrip := preload("res://factory/status_strip.gd")
const Device := preload("res://factory/input_device.gd")
const Binding := preload("res://player/restraint.gd")
const Sheet := Vector2(1296, 820)
const Art := preload("res://factory/talent_art.gd")
const Tones := Art.Tones
const Rule := Art.Rule
signal closed
signal saved
var launch_after_save := false
var build := Build.new()
var allocation := Control.new()
var skill_panel: Control
var last_skill := -1
var distribute: Button
var preview_spell := -1
var repeat_timer := Timer.new()
var held_step: Button
var page_tabs := Control.new()
var page_line := Art.TabLine.new()
var skill_button: Button
var allocation_button: Button
var preset_button: Button
var preset_panel: Control
var preset_list: PresetList
var from_skills := false
var meters := Control.new()
var pool: Label
var slots: Label
var spell_plus: Button
var spell_minus: Button
var spell_count: Label
var notice: Label
var save_button: Button
var sensitive_pool: Label
var site_controls := Control.new()
var site_hint: Label
var exchange_count: Label
var exchange_minus: Button
var exchange_plus: Button
var sensitive_minus: Dictionary[StringName, Button] = {}
var sensitive_plus: Dictionary[StringName, Button] = {}
var sensitive_values: Dictionary[StringName, Label] = {}
var spell_buttons: Array[Button] = []
var numbers: Array[Label] = []
var steps: Array[Button] = []
var minus: Array[Button] = []
var plus: Array[Button] = []
var perks: Array[Label] = []
var perk_icons: Array[TextureRect] = []
var previews: Array[Label] = []
var details_buttons: Array[Button] = []
var summaries: Array[Label] = []
var detail_stat := -1
var hint_panel := Control.new()
var hint_title: Label
var hint_icon: TextureRect
var hint_text: Label
var hovered: Button
var focused: Button
var perk_buttons: Array[Button] = []
var spell_icons: Array[TextureRect] = []
var spell_names: Array[Label] = []
var base_buttons: Array[Button] = []
var base_names: Array[Label] = []
var base_icons: Array[TextureRect] = []

const Keys := preload("res://factory/key_bindings.gd")

func _fit_line(control: Control, text: String, width: float, points: int) -> void:
	var font := control.get_theme_font("font")
	var fitted := Keys.fit_key(font,tr(text),width,points)
	if control.get_theme_font_size("font_size") != fitted:
		control.add_theme_font_size_override("font_size",fitted)

func _place(parent: Control, node: Control, rect: Rect2) -> void:
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size

func _label(parent: Control, rect: Rect2, value: String, pts := 18, ink := Style.Paper, align := HORIZONTAL_ALIGNMENT_LEFT, heading := false) -> Label:
	var label := Style.label(value, pts, ink, heading)
	if not heading: label.add_theme_font_override("font", CommandFace.BodyFont)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if value and "\n" not in value: _fit_line(label,value,rect.size.x,pts)
	_place(parent, label, rect)
	return label

func _icon(parent: Control, pos: Vector2, art: Texture2D, side: int) -> TextureRect:
	var glyph := TextureRect.new()
	glyph.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	glyph.texture = art
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(parent, glyph, Rect2(pos, Vector2.ONE * side))
	return glyph

func _button(parent: Control, rect: Rect2, value: String, callback: Callable, primary := false, flat := false, repeat := true) -> Button:
	var button := Button.new()
	button.text = value
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", CommandFace.BodyFont)
	button.add_theme_font_size_override("font_size", 23 if value in ["−","＋"] else 18)
	var ink := Style.Ink if primary else Style.Print
	var accent := Art.Jade if parent == skill_panel else Art.Lilac
	var normal := Color("#e1c698") if primary else (Color.TRANSPARENT if flat else Color(accent,.09))
	var hover := Color("#f1dbb1") if primary else Color(accent,.16)
	var down := Color("#c7ad82") if primary else (Color.TRANSPARENT if flat else Color(accent,.24))
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		var fill := normal
		if state == "hover": fill = hover
		elif state == "pressed" or state == "hover_pressed": fill = down
		elif state == "disabled": fill = Color.TRANSPARENT if flat else Color(accent,.028)
		var box := Style.box(fill, Color.TRANSPARENT, 0, 0, 2)
		box.set_border_width_all(0)
		button.add_theme_stylebox_override(state, box)
		button.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Color("#808cab") if state == "disabled" else ink)
	var focus := Style.box(Color.TRANSPARENT, Style.Gold, 0, 0, 4)
	focus.draw_center = false
	focus.set_expand_margin_all(2)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_color_override("font_focus_color", ink)
	if value and value not in ["−","＋"]: _fit_line(button,value,rect.size.x-6,18)
	_place(parent, button, rect)
	if callback.is_valid(): button.pressed.connect(callback)
	if repeat and value in ["−","＋"]:
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.button_down.connect(_start_repeat.bind(button))
		button.button_up.connect(_stop_repeat.bind(button))
		button.visibility_changed.connect(_stop_repeat.bind(button))
	Device.bind_menu_accept(button)
	return button

func _start_repeat(button: Button) -> void:
	held_step = button
	repeat_timer.start(.42)

func _stop_repeat(button: Button) -> void:
	if held_step == button:
		repeat_timer.stop()
		held_step = null

func _repeat_step() -> void:
	var button := held_step
	if not is_instance_valid(button) or button.disabled or not button.is_visible_in_tree() or not button.is_pressed():
		held_step = null
		return
	if button == minus[2] and build.spell_capacity(-1) < build.used_slots():
		_stop_repeat(button)
		return
	button.pressed.emit()
	if held_step == button and not button.disabled:
		repeat_timer.start(.105)

func _ready() -> void:
	add_child(repeat_timer)
	repeat_timer.one_shot = true
	repeat_timer.timeout.connect(_repeat_step)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#080e20df")
	# The project expands its 1440 × 900 logical canvas on wider or taller screens.
	_place(self, allocation, Rect2(Vector2.ZERO, Sheet))
	allocation.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	var backdrop := Control.new()
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	_place(allocation, backdrop, Rect2(Vector2.ZERO, Sheet))
	backdrop.draw.connect(Art.sheet.bind(backdrop))
	meters.mouse_filter = MOUSE_FILTER_IGNORE
	_place(allocation, meters, Rect2(Vector2.ZERO, Sheet))
	meters.draw.connect(_draw_meters.bind(meters))
	_place(self, page_tabs, Rect2(Vector2.ZERO, Sheet))
	page_tabs.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	page_tabs.mouse_filter = MOUSE_FILTER_IGNORE
	skill_button = _button(page_tabs, Rect2(96,24,126,58), "被动技能", _open_skills,false,true)
	allocation_button = _button(page_tabs, Rect2(226,24,142,58), "天赋与法术", _close_skills,false,true)
	preset_button = _button(page_tabs,Rect2(372,24,80,58),"预设",_open_presets,false,true)
	var pages := ButtonGroup.new()
	for tab: Button in [skill_button, allocation_button, preset_button]:
		tab.toggle_mode = true
		tab.button_group = pages
		var width := CommandFace.BodyFont.get_string_size(tr(tab.text),HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
		var pts := clampi(floori(22*(tab.size.x-10)/width),16,22)
		tab.add_theme_font_size_override("font_size",pts)
		tab.add_theme_color_override("font_color", Style.Quiet)
		for state in ["pressed", "hover_pressed"]:
			var accent := Art.Gold if tab == preset_button else (Art.Jade if tab == skill_button else Art.Lilac)
			tab.add_theme_color_override("font_" + state + "_color", accent)
	var progress := build.progress
	var hint := tr("%d 级　%s") % [progress.level, (tr("已满级") if progress.level == Build.Progress.MAX_LEVEL else tr("经验 ") + Build.Progress.xp_label(progress.credit))]
	var emblem := _label(page_tabs,Rect2(18,15,74,74),"",17,Style.Quiet)
	emblem.mouse_filter = Control.MOUSE_FILTER_PASS
	emblem.tooltip_text = hint
	emblem.accessibility_name = hint
	if OS.has_feature("mobile"):
		_label(page_tabs,Rect2(100,79,340,25),hint,16,Style.Quiet,HORIZONTAL_ALIGNMENT_CENTER)
	_label(page_tabs, Rect2(492,18,124,44), "可用天赋点", 19, Style.Print)
	pool = _label(page_tabs, Rect2(604,10,132,56), "", 32, Style.Gold, HORIZONTAL_ALIGNMENT_RIGHT)
	page_tabs.draw.connect(func():
		var pitch := 244.0 / build.budget()
		for i in build.budget():
			page_tabs.draw_rect(Rect2(492 + pitch*i,72,pitch-2,4), Style.Gold if i < build.remaining() else Rule)
	)
	for i in 3: _make_stat(i)
	_make_sites()
	_make_spells()
	notice = _label(allocation, Rect2(36, 752, 860, 54), "", 18, Style.Gold)
	_button(allocation, Rect2(924, 750, 108, 58), "取消", _close)
	save_button = _button(allocation, Rect2(1046, 750, 218, 58), "下一步" if launch_after_save else "保存天赋", _save, true)
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(allocation, hint_panel, Rect2(32, 741, 890, 78))
	hint_icon = _icon(hint_panel, Vector2(0,15), null, 48)
	hint_title = _label(hint_panel, Rect2(66,5,820,32), "", 19, Style.Gold)
	hint_text = _label(hint_panel, Rect2(66,33,812,44), "", 17, Style.Print)
	hint_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sync()
	_open_skills()

func _open_presets() -> void:
	if preset_panel: return
	from_skills = skill_panel != null
	if skill_panel: _close_skills()
	allocation.hide()
	allocation_button.set_pressed_no_signal(false)
	preset_button.set_pressed_no_signal(true)
	page_line.follow(preset_button,Art.Gold)
	preset_panel = Panel.new()
	preset_panel.theme = Style.make_theme(CommandFace.BodyFont,19)
	preset_panel.add_theme_stylebox_override("panel",Style.box(Color("#11192e"),Art.Night.Rim,0,0,8))
	_place(self,preset_panel,Rect2(Vector2.ZERO,Sheet))
	preset_panel.set_anchors_and_offsets_preset(PRESET_CENTER,PRESET_MODE_KEEP_SIZE)
	move_child(page_tabs,-1)
	preset_panel.draw.connect(_draw_presets)
	_label(preset_panel,Rect2(976,22,280,60),Build.Progress.active_name()+"　Lv.%d"%build.progress.level,21,Style.Print,HORIZONTAL_ALIGNMENT_RIGHT)
	_label(preset_panel,Rect2(32,115,400,60),"天赋预设",29,Art.Gold,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label(preset_panel,Rect2(976,115,280,60),"当前配点",25,Art.Jade)
	preset_list = PresetList.new()
	_place(preset_panel,preset_list,Rect2(32,190,916,520))
	var slots_file := PresetList.Presets.new(build.preset_path(),"talents")
	slots_file.encode = Build.portable
	# Normalise 0.04 path slots first: the list compares each slot with the current build to mark it saved.
	for key in slots_file.entries: slots_file.entries[key] = Build.preset_data(slots_file.entries[key])
	preset_list.setup(slots_file,_describe_preset)
	preset_list.applied.connect(_apply_preset)
	preset_list.refresh(build.snapshot(),build.can_save())
	for i in 3:
		var y := 190+i*85
		_label(preset_panel,Rect2(976,y,140,44),Build.NAMES[i],22,Tones[i])
		_label(preset_panel,Rect2(1120,y,138,44),str(build.points[i]),28,Tones[i],HORIZONTAL_ALIGNMENT_RIGHT)
	var totals := ["技能栏","法术栏","敏感度"]
	var values := [Build.Skills.cost(build.skills),build.used_slots(),build.sensitivity_budget()-build.sensitivity_remaining()]
	var limits := [build.capacity(),build.spell_capacity(),build.sensitivity_budget()]
	for i in 3:
		_label(preset_panel,Rect2(976,458+i*65,132,44),totals[i],21,Style.Print)
		_label(preset_panel,Rect2(1108,458+i*65,150,44),"%d / %d"%[values[i],limits[i]],22,Style.Paper,HORIZONTAL_ALIGNMENT_RIGHT)
	if not build.can_save():
		_label(preset_panel,Rect2(36,750,850,58),"敏感度分配完成后可保存预设",19,Style.Gold)
	_button(preset_panel,Rect2(1046,750,218,58),"返回",_return_from_presets)
	var first := preset_list.preset_rows[0]
	(first.apply if not first.apply.disabled else first.save if not first.save.disabled else preset_button).grab_focus()

func _draw_presets() -> void:
	Art.header(preset_panel,Art.Gold)
	Art.frame(preset_panel)
	for y in [106,740]:
		preset_panel.draw_line(Vector2(12,y),Vector2(1284,y),Art.Night.Rim)
	for i in 3:
		for j in Build.Progress.ATTRIBUTE_CAP:
			preset_panel.draw_rect(Rect2(976+j*28,243+i*85,25,8),Tones[i] if j<build.points[i] else Rule)

func _describe_preset(row: Dictionary, data: Dictionary) -> String:
	var draft: Build = build.preset_draft(data)
	if not draft:
		row.stats.text = "当前进度无法使用这套预设"
		return "不可用"
	var p := draft.points
	row.stats.text = tr("力量 %d　 灵巧 %d　 法力 %d　　 技能 %d　 法术 %d")%[p.x,p.y,p.z,draft.skills.size(),draft.loadout.size()]
	var count := draft.skills.size()+draft.loadout.size()
	if count==0: return ""
	var step := mini(46,550/count)
	var side := mini(36,step-2)
	var x := 0
	var summary := PackedStringArray()
	for id in draft.skills:
		var index := StatusStrip.first_skill+Build.Skills.NAMES.keys().find(id)
		_icon(row.names,Vector2(x,16-side/2),StatusStrip.status_icon(index),side)
		summary.append(tr("%s %d 级")%[tr(Build.Skills.NAMES[id]),draft.skills[id]])
		x += step
	if x > 0 and draft.loadout:
		var line := ColorRect.new()
		line.color = Art.Night.Rim
		line.mouse_filter = MOUSE_FILTER_IGNORE
		_place(row.names,line,Rect2(x+4,2,1,28))
		x += 18
	for spell in draft.loadout:
		_icon(row.names,Vector2(x,16-side/2),CommandFace.spell_texture(spell),side)
		summary.append(tr(spell.resource_name))
		x += step
	var lines := PackedStringArray()
	for i in range(0,count,4): lines.append(tr("、").join(summary.slice(i,i+4)))
	row.names.tooltip_text = "\n".join(lines)
	row.apply.accessibility_description = row.stats.text+"　"+row.names.tooltip_text
	return ""

func _apply_preset(data: Dictionary) -> void:
	build = build.preset_draft(data)
	_close_skills()

func _return_from_presets() -> void:
	if from_skills: _open_skills()
	else: _close_skills()

func _dismiss_presets() -> void:
	preset_panel.hide()
	preset_panel.queue_free()
	preset_panel = null
	preset_list = null
	preset_button.set_pressed_no_signal(false)

func _open_skills() -> void:
	if skill_panel: return
	if preset_panel: _dismiss_presets()
	allocation.hide()
	allocation_button.set_pressed_no_signal(false)
	skill_button.set_pressed_no_signal(true)
	skill_panel = preload("res://factory/skill_menu.gd").new()
	_place(self,skill_panel,Rect2(Vector2.ZERO,Sheet))
	skill_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	move_child(page_tabs, -1)
	page_line.follow(skill_button,Art.Jade)
	skill_panel.rows[skill_panel.choice].grab_focus()

func _close_skills() -> void:
	if preset_panel:
		_dismiss_presets()
	elif skill_panel:
		last_skill = skill_panel.choice if skill_panel.levels.max() else -1
		skill_panel.hide()
		skill_panel.queue_free()
		skill_panel = null
	else: return
	skill_button.set_pressed_no_signal(false)
	allocation_button.set_pressed_no_signal(true)
	allocation.show()
	page_line.follow(allocation_button,Art.Lilac)
	_sync()
	(details_buttons[0] if plus[0].disabled else plus[0]).grab_focus()

func _make_stat(i: int) -> void:
	var y := 114 + i * 148
	_label(allocation, Rect2(86,y+5,90,48), Build.NAMES[i], 28, Tones[i], HORIZONTAL_ALIGNMENT_LEFT, true)
	var more := _button(allocation, Rect2(172,y+10,36,38), "?", _open_detail.bind(i), false, true)
	more.draw.connect(func(): more.draw_arc(Vector2(18,19), 12, 0, TAU, 32, Style.Highlight, 1.4, true))
	more.accessibility_name = tr(Build.NAMES[i]) + " · " + tr("说明")
	more.toggle_mode = true
	details_buttons.append(more)
	previews.append(_label(allocation, Rect2(214,y+5,330,48), "", 19, Style.Print))
	var summary := _label(allocation, Rect2(214,y+29,330,29), Build.NOTES[i], 16, Tones[i])
	summary.hide()
	summaries.append(summary)
	var dec := _button(allocation, Rect2(550,y+4,52,50), "−", _adjust.bind(i, -1))
	var inc := _button(allocation, Rect2(684,y+4,52,50), "＋", _adjust.bind(i, 1))
	dec.accessibility_name = tr("减少") + " " + tr(Build.NAMES[i])
	inc.accessibility_name = tr("增加") + " " + tr(Build.NAMES[i])
	minus.append(dec)
	plus.append(inc)
	numbers.append(_label(allocation, Rect2(602,y+1,82,56), "", 34, Tones[i], HORIZONTAL_ALIGNMENT_CENTER))
	for j in Build.Progress.ATTRIBUTE_CAP:
		var step := Button.new()
		step.flat = true
		step.focus_mode = Control.FOCUS_NONE
		step.accessibility_name = tr("%s %d 点") % [tr(Build.NAMES[i]),j+1]
		step.tooltip_text = step.accessibility_name
		step.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var hover := Style.box(Color(Tones[i],.14),Color.TRANSPARENT,0,0,2)
		hover.set_border_width_all(0)
		step.add_theme_stylebox_override("hover",hover)
		step.add_theme_stylebox_override("pressed",hover)
		_place(allocation,step,Rect2(Art.step_x(j)-2,y+54,70,26))
		step.pressed.connect(_set_step.bind(i,j+1))
		step.mouse_entered.connect(_preview_stat.bind(i))
		step.mouse_exited.connect(_preview_stat.bind(i))
		steps.append(step)
	for tier in 2:
		var idx := i*2+tier
		var x := 36 + tier * 355
		var perk := _button(allocation, Rect2(x,y+80,345,48), "", Callable(), false, true)
		perk.pressed.connect(_inspect.bind(perk))
		perk_buttons.append(perk)
		perk.accessibility_name = Build.TRAITS[idx]
		perk_icons.append(_icon(perk, Vector2(8,7), StatusStrip.status_icon(StatusStrip.first_trait + idx), 34))
		perks.append(_label(perk, Rect2(54,0,291,48), "", 18))
		_watch_hint(perk)

func _make_sites() -> void:
	var sensitivity := _label(allocation, Rect2(36,568,120,40), "敏感度", 25, Style.Paper, HORIZONTAL_ALIGNMENT_LEFT, true)
	sensitivity.mouse_filter = Control.MOUSE_FILTER_PASS
	sensitivity.tooltip_text = "每用 2 点天赋，敏感度 +1。兑换点数除外。"
	distribute = _button(allocation, Rect2(515,568,80,40), "均分", _distribute)
	distribute.tooltip_text = "优先补最低项"
	sensitive_pool = _label(allocation, Rect2(598,568,138,40), "", 19, Style.Highlight, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(allocation, Rect2(165,568,196,40), "额外天赋点", 18, Style.Quiet)
	exchange_minus = _button(allocation, Rect2(339,568,40,40), "−", _exchange.bind(-1))
	exchange_count = _label(allocation, Rect2(379,568,82,40), "", 21, Style.Gold, HORIZONTAL_ALIGNMENT_CENTER)
	exchange_plus = _button(allocation, Rect2(461,568,40,40), "＋", _exchange.bind(1))
	exchange_minus.accessibility_name = "退回兑换的天赋点"
	exchange_plus.accessibility_name = "增加 1 点敏感度，换取 1 点天赋"
	exchange_plus.tooltip_text = "每换 1 点天赋，敏感度 +1。"
	site_hint = _label(allocation,Rect2(36,636,694,46),"普通天赋每用 2 点，敏感度 +1",19,Style.Quiet)
	site_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(allocation,site_controls,Rect2(0,614,754,116))
	var x := 36
	for site: StringName in Build.SENSITIVE_SITES:
		var title: String = Build.SENSITIVE_SITES[site]
		_label(site_controls, Rect2(x,3,124,37), title, 20, Style.Print, HORIZONTAL_ALIGNMENT_CENTER)
		sensitive_minus[site] = _button(site_controls, Rect2(x,46,39,39), "−", _adjust_sensitive.bind(site, -1))
		sensitive_values[site] = _label(site_controls, Rect2(x+39,46,46,39), "", 23, Style.Paper, HORIZONTAL_ALIGNMENT_CENTER)
		sensitive_plus[site] = _button(site_controls, Rect2(x+85,46,39,39), "＋", _adjust_sensitive.bind(site, 1))
		for button: Button in [sensitive_minus[site], sensitive_plus[site]]:
			button.accessibility_name = tr("增加" if button == sensitive_plus[site] else "减少") + " " + tr(title) + " · " + tr("敏感度")
			if site in [&"thigh_root", &"sole"]:
				button.tooltip_text = tr("加点后，%s的拘束具也会触发股间皮带的效果。") % tr(title)
		x += 144

func _make_spells() -> void:
	_label(allocation, Rect2(884,16,154,46), "可选法术", 28, Style.Paper, HORIZONTAL_ALIGNMENT_LEFT, true)
	slots = _label(allocation, Rect2(1050,22,210,40), "", 20, Style.Highlight, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in Build.OPTIONS.size():
		var spell = Build.OPTIONS[i]
		var button := _button(allocation, Rect2(Art.spell_position(i),Art.SpellSize), "", _toggle_spell.bind(i), false, true)
		spell_icons.append(_icon(button, Vector2(54,5), CommandFace.spell_texture(spell), 46))
		spell_names.append(_label(button, Rect2(0,51,154,38), spell.resource_name, 20, Style.Print, HORIZONTAL_ALIGNMENT_CENTER))
		button.draw.connect(Art.spell_row.bind(button,spell.slot_cost))
		_watch_hint(button)
		spell_buttons.append(button)
	_label(allocation,Rect2(970,484,140,40),"额外法术栏",21,Style.Highlight)
	_label(allocation,Rect2(1120,484,140,40),tr("%d 点天赋 / 栏") % Build.Progress.SPELL_SLOT_PRICE,17,Style.Quiet,HORIZONTAL_ALIGNMENT_RIGHT)
	spell_minus = _button(allocation,Rect2(970,532,64,52),"−",_change_spell_slots.bind(-1),false,false,false)
	spell_count = _label(allocation,Rect2(1034,532,162,52),"",25,Style.Gold,HORIZONTAL_ALIGNMENT_CENTER)
	spell_plus = _button(allocation,Rect2(1196,532,64,52),"＋",_change_spell_slots.bind(1),false,false,false)
	spell_minus.accessibility_name = "退回一个额外法术栏"
	spell_plus.accessibility_name = "兑换一个额外法术栏"
	_label(allocation,Rect2(805,634,110,68),"基础法术",19,Style.Quiet)
	var base := [Build.BOLT,Build.UNLOCK,Build.PERCEPTION]
	for i in 4:
		var button := _button(allocation,Rect2(906+92*i,619,90,103),"",Callable(),false,true)
		var caption: String = base[i].resource_name if i < base.size() else "魔力控物"
		var texture := CommandFace.spell_texture(base[i]) if i < base.size() else CommandFace.symbol_texture(&"telekinesis")
		base_buttons.append(button)
		base_icons.append(_icon(button,Vector2(28,21),texture,34))
		base_names.append(_label(button,Rect2(0,53,90,35),caption,17,Style.Print,HORIZONTAL_ALIGNMENT_CENTER))
		button.accessibility_name = caption
		button.pressed.connect(_inspect.bind(button))
		_watch_hint(button)

func _target_value(i: int) -> int:
	for j in Build.Progress.ATTRIBUTE_CAP:
		var mark := steps[i*Build.Progress.ATTRIBUTE_CAP+j]
		if not mark.disabled and mark.is_hovered(): return j+1
	return build.points[i]

func _preview_stat(i: int) -> void:
	var value := build.points[i]
	var target := _target_value(i)
	var next := target
	if next == value and i == detail_stat and value < Build.Progress.ATTRIBUTE_CAP and build.remaining() > 0: next += 1
	match i:
		0:
			previews[i].text = tr("体力上限　") + _pair(Build.stamina_capacity(value), Build.stamina_capacity(next))
		1:
			previews[i].text = tr("滑脱门槛　") + _pair(roundi(100 * Binding.slip_threshold(value)), roundi(100 * Binding.slip_threshold(next)), "%")
		2:
			previews[i].text = tr("魔力与储存上限　") + _pair(Build.mana_capacity(value), Build.mana_capacity(next))
	if target != value: previews[i].text = tr("%d 点　") % target + previews[i].text
	_fit_line(previews[i],previews[i].text,330,19)
	meters.queue_redraw()

func _draw_meters(c: Control) -> void:
	for i in 3:
		Art.track(c,i,build.points[i],_target_value(i))
	var x_site := 36
	for site: StringName in Build.SENSITIVE_SITES:
		for j in (Build.SENSITIVITY_CAP if site_controls.visible else 0):
			c.draw_rect(Rect2(x_site+j*12.5,710,11,5), Color("#eeaaca") if j < build.sensitivity.get(site,0) else Rule)
		x_site += 144
	var total := build.points.z + build.extra_spell_slots
	if total:
		var available := build.spell_capacity()
		var used := build.used_slots()
		var step := 374.0 / total
		var projected := used
		if preview_spell >= 0:
			var spell = Build.OPTIONS[preview_spell]
			projected += -spell.slot_cost if build.loadout.has(spell) else spell.slot_cost
		var height := 8 if available < total else 4
		for i in total:
			var cell := Rect2(886+i*step,75-height*0.5,step-4,height)
			if i >= available:
				c.draw_rect(cell,Style.Mint)
				var stripes := floori(cell.size.x / 8)
				var inset := (cell.size.x - stripes * 8) * 0.5
				for j in stripes:
					var start := cell.position + Vector2(inset + j*8 + 1.5,7)
					c.draw_line(start,start+Vector2(5,-6),Color("#37777a"),2,true)
			else:
				var ink := Style.Highlight if i < used else Color("#50587f")
				if i >= used and i < projected: ink = Style.Gold
				if i >= projected and i < used: ink = Color(Style.Highlight,.48)
				c.draw_rect(cell,ink)
			if i >= build.points.z: c.draw_rect(Rect2(cell.position.x,82,cell.size.x,2),Style.Gold)
	else:
		c.draw_rect(Rect2(886,75,370,2),Rule)
	var left := build.sensitivity_remaining()
	if left:
		c.draw_rect(Rect2(18,560,3,166),Style.Gold)
		Art.wash(c,Rect2(21,560,724,50),Color(Style.Gold,.09),Color(Style.Gold,0))

func _watch_hint(button: Button) -> void:
	button.mouse_entered.connect(func(): hovered = button; _show_hint())
	button.mouse_exited.connect(func():
		if hovered == button: hovered = null
		_show_hint()
	)
	button.focus_entered.connect(func():
		focused = button
		if hovered != button: hovered = null
		_show_hint()
	)
	button.focus_exited.connect(func(): focused = null; _show_hint())

func _inspect(button: Button) -> void:
	button.grab_focus()
	focused = button
	_show_hint()

func _show_hint() -> void:
	var target := hovered if hovered else focused
	preview_spell = spell_buttons.find(target)
	var used := build.used_slots()
	slots.text = tr("法术栏　%d / %d") % [used, build.spell_capacity()] if build.spell_capacity() else "每点法力 +1 栏"
	if build.skill(&"firearms"):
		slots.text = tr("%d / %d 栏　弹匣 %d 发") % [used,build.spell_capacity(),build.magazine_capacity()]
	elif build.skills.has(&"firearms"):
		slots.text = tr("%d / %d 栏　枪械未生效") % [used,build.spell_capacity()]
	var shortfall := preview_spell >= 0 and not target.toggle_mode
	if shortfall:
		slots.text = tr("差 %d 栏　%d / %d") % [used + Build.OPTIONS[preview_spell].slot_cost - build.spell_capacity(), used, build.spell_capacity()]
	_fit_line(slots,slots.text,210,20)
	slots.add_theme_color_override("font_color", Style.Gold if shortfall else Style.Highlight)
	meters.queue_redraw()
	for i in perks.size():
		var stat := i >> 1
		var show_name := i%2 == 0 or build.points[stat] >= 5 or detail_stat == stat or target == perk_buttons[i] or OS.has_feature("mobile")
		var caption := tr("%d 点") % (5*(1+i%2))
		if show_name: caption += "　" + tr(Build.TRAITS[i])
		perks[i].text = caption
		_fit_line(perks[i],caption,290,18)
	for i in base_buttons.size():
		base_names[i].visible = OS.has_feature("mobile") or base_buttons[i] == target
	if target in base_buttons: target = null
	notice.visible = target == null
	var left := build.sensitivity_remaining()
	var total := build.sensitivity_budget()
	site_controls.visible = total > 0 or left < 0
	site_hint.visible = not site_controls.visible
	distribute.visible = left > 0
	sensitive_pool.visible = site_controls.visible
	sensitive_pool.text = tr("已分配 %d / %d") % [total - left, total]
	if left > 0: sensitive_pool.text = tr("待分配 %d 点") % left
	if left < 0: sensitive_pool.text = tr("需收回 %d 点") % -left
	_fit_line(sensitive_pool,sensitive_pool.text,138,19)
	if not target:
		hint_panel.hide()
		return
	var lines := target.accessibility_description.split("\n",true,1)
	hint_title.text = lines[0]
	hint_text.text = lines[1]
	_fit_line(hint_title,hint_title.text,820,19)
	var perk := perk_buttons.find(target)
	hint_icon.texture = perk_icons[perk].texture if perk >= 0 else CommandFace.spell_texture(Build.OPTIONS[spell_buttons.find(target)])
	hint_panel.show()

func _open_detail(i: int) -> void:
	detail_stat = -1 if i == detail_stat else i
	for stat in 3:
		var expanded := stat == detail_stat
		details_buttons[stat].set_pressed_no_signal(expanded)
		details_buttons[stat].text = "×" if expanded else "?"
		summaries[stat].visible = expanded
		previews[stat].position = Vector2(214, 114 + stat * 148 + (-9 if expanded else 5))
	_sync()

func _change_spell_slots(delta: int) -> void:
	var activating := build.spell_capacity(delta) < build.used_slots()
	if build.adjust_spell_slots(delta):
		_sync()
		if activating: notice.text = "魔法枪械生效，超出栏位的法术已卸下。"
		Art.replace_value(spell_count,delta)

func _toggle_spell(i: int) -> void:
	var button := spell_buttons[i]
	if not button.toggle_mode:
		_inspect(button)
		return
	build.equip(Build.OPTIONS[i], button.button_pressed)
	_sync()
	Art.replace_value(spell_icons[i],1 if button.button_pressed else -1)

func _pair(value: int, next: int, unit := "") -> String:
	var current := str(value) + unit
	return current if value == next else "%s → %d%s" % [current, next, unit]

func _set_step(i: int, target: int) -> void:
	_adjust(i,target-build.points[i])

func _adjust(i: int, delta: int) -> void:
	if build.points[i]+delta < 0 or build.points[i]+delta > Build.Progress.ATTRIBUTE_CAP or delta > build.remaining():
		return
	build.points[i] += delta
	var removed := build.trim_spells()
	_sync()
	Art.replace_value(numbers[i],delta)
	if delta > 0 and build.points[i] in [5,10]:
		var milestone := 2*i + (1 if build.points[i] == 10 else 0)
		Art.replace_value(perk_icons[milestone])
	if not removed.is_empty():
		notice.text = tr("法术栏不足，已卸下「%s」") % tr("、").join(Array(removed).map(tr))

func _exchange(delta: int) -> void:
	build.exchange(delta)
	_sync()
	Art.replace_value(exchange_count,delta)

func _adjust_sensitive(site: StringName, delta: int) -> void:
	build.adjust_sensitivity(site, delta)
	_sync()
	Art.replace_value(sensitive_values[site],delta)

func _distribute() -> void:
	var left := build.sensitivity_remaining()
	for value in Build.SENSITIVITY_CAP:
		for site: StringName in Build.SENSITIVE_SITES:
			if left > 0 and build.sensitivity.get(site,0) == value:
				build.adjust_sensitivity(site,1)
				left -= 1
		if left <= 0: break
	_sync()
	if not save_button.disabled: save_button.grab_focus()

func _update_budget() -> void:
	pool.text = "%d / %d" % [build.remaining(), build.budget()]
	page_tabs.queue_redraw()

func _sync() -> void:
	skill_button.tooltip_text = tr("已用技能栏　%d / %d") % [Build.Skills.cost(build.skills),build.capacity()]
	var left := build.sensitivity_remaining()
	exchange_count.text = "%d / %d" % [build.exchanged, Build.EXCHANGE_CAP]
	exchange_plus.disabled = not build.can_exchange(1)
	exchange_minus.disabled = not build.can_exchange(-1)
	exchange_minus.tooltip_text = "先腾出 1 点天赋" if exchange_minus.disabled and build.exchanged > 0 else "天赋点 −1，敏感度 −1。"
	notice.text = ""
	save_button.disabled = left != 0
	sensitive_pool.add_theme_color_override("font_color", Style.Gold if left != 0 else Style.Highlight)
	for site: StringName in Build.SENSITIVE_SITES:
		var value: int = build.sensitivity.get(site, 0)
		sensitive_values[site].text = str(value)
		sensitive_minus[site].disabled = value == 0
		sensitive_plus[site].disabled = left <= 0 or value == Build.SENSITIVITY_CAP
	_update_budget()
	var used := build.used_slots()
	var free := build.remaining()
	spell_count.text = "%d / %d" % [build.extra_spell_slots,Build.Progress.EXTRA_SPELL_CAP]
	spell_plus.disabled = not build.can_adjust_spell_slots(1)
	spell_minus.disabled = not build.can_adjust_spell_slots(-1)
	spell_minus.tooltip_text = "先卸下法术" if spell_minus.disabled and build.extra_spell_slots else ""
	spell_plus.tooltip_text = "天赋点不足" if spell_plus.disabled and build.extra_spell_slots < Build.Progress.EXTRA_SPELL_CAP else ""
	for i in 3:
		var value := build.points[i]
		numbers[i].text = str(value)
		minus[i].disabled = value == 0
		if i == 2:
			minus[i].tooltip_text = tr("减少 1 点将卸下「%s」") % tr(build.loadout.back().resource_name) if build.spell_capacity(-1) < used and value > 0 else ""
		plus[i].disabled = value == Build.Progress.ATTRIBUTE_CAP or build.remaining() == 0
		for j in Build.Progress.ATTRIBUTE_CAP:
			var step := steps[i*Build.Progress.ATTRIBUTE_CAP+j]
			# Only deliberate minus presses may unequip a spell.
			var occupied := i == 2 and j+1 < value and build.spell_capacity(j+1-value) < used
			step.disabled = j+1 == value or j+1 > value+free or occupied
			step.tooltip_text = "先卸下法术" if occupied else ("天赋点不足" if j+1 > value+free else step.accessibility_name)
			step.mouse_default_cursor_shape = Control.CURSOR_ARROW if step.disabled else Control.CURSOR_POINTING_HAND
		_preview_stat(i)
	for i in perks.size():
		var threshold := 5*(1+i%2)
		var reached := build.points[i >> 1] >= threshold
		var upcoming := build.points[i >> 1] == threshold-1 and build.remaining() > 0
		perk_buttons[i].accessibility_description = tr("%s　·　%s %d 点\n%s") % [tr(Build.TRAITS[i]), tr(Build.NAMES[i >> 1]), threshold, Build.trait_detail(i)]
		perks[i].add_theme_color_override("font_color", Style.Gold if reached else (Tones[i >> 1] if upcoming else Style.Quiet))
		perk_icons[i].modulate = Color.WHITE if reached or upcoming else Color("#a2abca")
	for i in spell_buttons.size():
		var spell = Build.OPTIONS[i]
		var on := build.loadout.has(spell)
		var button := spell_buttons[i]
		# With too few slots, keep the row available for touch and keyboard inspection.
		var missing: int = used + spell.slot_cost - build.spell_capacity()
		button.toggle_mode = on or missing <= 0
		button.set_pressed_no_signal(on)
		button.queue_redraw()
		spell_icons[i].modulate.a = 1.0 if button.toggle_mode else .42
		spell_names[i].add_theme_color_override("font_color", Style.Gold if on else (Style.Paper if button.toggle_mode else Color("#9692aa")))
		button.accessibility_description = tr("%s　%d 个法术栏　%s 魔力　%s") % [tr(spell.resource_name), spell.slot_cost, Build.Spell.number_text(build.spell_cost(spell)), tr(spell.required_parts_text())]
		if spell in [Build.TELEPORT, Build.INVISIBLE, Build.DAZZLE, Build.BLINK, Build.CALM]:
			button.accessibility_description += tr("　%s冷却 %d 秒") % [tr(spell.cooldown_after), spell.cooldown]
		button.accessibility_description += "\n" + tr(build.spell_hint(spell))
		button.accessibility_name = tr("%s，占用 %d 个法术栏") % [tr(spell.resource_name), spell.slot_cost]
		if not button.toggle_mode: button.accessibility_name += tr("，差 %d 栏") % missing
	var upgraded := Build.REMOTE in build.loadout
	var unlock: Resource = Build.REMOTE if upgraded else Build.UNLOCK
	base_icons[1].texture = CommandFace.spell_texture(unlock)
	base_names[1].text = unlock.resource_name
	base_buttons[1].accessibility_name = base_names[1].text
	_show_hint()

func _save() -> void:
	if build.save():
		saved.emit()
		_close()
	else:
		notice.text = "天赋保存失败，请重试。"

func _close() -> void:
	closed.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if preset_panel:
			if not preset_list.cancel_edit(): _return_from_presets()
		elif skill_panel and skill_panel.compare.button_pressed:
			skill_panel.compare.set_pressed_no_signal(false)
			skill_panel._rank_layout()
			skill_panel.compare.grab_focus()
		elif not skill_panel and detail_stat >= 0:
			var index := detail_stat
			_open_detail(index)
			details_buttons[index].grab_focus()
		else:
			_close()
