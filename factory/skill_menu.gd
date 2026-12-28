extends Control

const Build := preload("res://player/talent_build.gd")
const Skills := Build.Skills
const Strip := preload("res://factory/status_strip.gd")
const GuideFont := preload("res://factory/art/fonts/body.otf")
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Art := preload("res://factory/talent_art.gd")
const Categories := ["普通", "罕见", "稀有"]
const RowStep := 55
const ListTop := 180
const DetailX := 712
const DetailRuleY := 286
const RankTop := DetailRuleY + 10
const RankStep := 100
var build: Build
var menu
var ids: Array[StringName] = []
var choice := 0
var group_line := Art.TabLine.new()
var rows: Array[Button] = []
var switches: Array[Button] = []
var tabs: Array[Button] = []
var shortcuts: Array[Button] = []
var icons: Array[Texture2D] = []
var levels: Array[int] = []
var remembered: Array[int] = []
var row_names: Array[Label] = []
var glyphs: Array[TextureRect] = []
var capacity: Label
var minus: Button
var plus: Button
var next_button: Button
var title: Label
var icon: TextureRect
var status: Label
var tape: TextureRect
var progress: Label
var goal: Label
var detail_action: Button
var rank_buttons: Array[Button] = []
var row_ranks := {}
var descriptions: Array[Label] = []
var note: Label
var compare: Button
var summary: Label
var inherited_effects: Label
const Stacking := Skills.STACKING
var empty: Label
var used := 0

func _ready() -> void:
	menu = get_parent()
	build = menu.build
	draw.connect(_paint)
	var header: Label = menu._label(self, Rect2(816, 16, 160, 42), "技能栏", 20, Style.Print)
	capacity = menu._label(self, Rect2(958, 12, 150, 50), "", 30, Style.Mint, HORIZONTAL_ALIGNMENT_RIGHT)
	minus = menu._button(self, Rect2(1144, 26, 54, 52), "−", _adjust.bind(-1))
	plus = menu._button(self, Rect2(1208, 26, 54, 52), "＋", _adjust.bind(1))
	minus.accessibility_name = "退回一个空闲的额外技能栏"
	plus.accessibility_name = "用一点天赋增加一个技能栏"
	for group in Skills.GROUPS:
		_make_group(group, tabs.size())
	if levels.max() == 0 and not build.extra_slots:
		header.text = "已解锁"
		minus.hide()
		plus.hide()
	_make_detail()
	menu._label(self, Rect2(38, 749, 116, 60), "当前技能", 21, Style.Mint)
	empty = menu._label(self, Rect2(160, 749, 740, 60), "未装备技能", 20, Style.Quiet)
	menu._button(self, Rect2(924, 750, 108, 58), "取消", menu._close)
	next_button = menu._button(self, Rect2(1046, 750, 218, 58), "天赋与法术　→", menu._close_skills, true)
	_refresh_loadout()
	var first := ids.find(build.skills.keys()[0]) if not build.skills.is_empty() else levels.find_custom(func(level): return level > 0)
	_select(menu.last_skill if menu.last_skill >= 0 else maxi(first, 0))

func _row_step(group: Array) -> int:
	return mini(RowStep, (740 - ListTop) / group.size())

func _make_group(group: Array, category: int) -> void:
	var learned := 0
	var start := ids.size()
	var step := _row_step(group)
	for j in group.size():
		var id: StringName = group[j]
		var i := ids.size()
		ids.append(id)
		var rank := build.progress.skill_level(id)
		levels.append(rank)
		if rank:
			if not learned: start = i
			learned += 1
		var y := ListTop + j * step
		var row: Button = menu._button(self, Rect2(30, y, 652, step - 1), "", _select.bind(i), false, true)
		row.toggle_mode = true
		row.focus_entered.connect(_select.bind(i))
		var active := Style.box(Color("#263b3b"), Color.TRANSPARENT, 0, 0)
		active.set_border_width_all(0)
		active.border_color = Style.Gold
		active.border_width_left = 2
		for state in ["pressed", "hover_pressed"]: row.add_theme_stylebox_override(state, active)
		rows.append(row)
		icons.append(Strip.status_icon(Strip.first_skill + Skills.NAMES.keys().find(id)))
		var glyph: TextureRect = menu._icon(row, Vector2(17, (step - 45) * .5), icons[i], 44)
		glyphs.append(glyph)
		row_names.append(menu._label(row, Rect2(78, 0, 228, step - 1), Skills.NAMES[id], 22))
		if rank:
			row_ranks[id] = menu._label(row, Rect2(315, 0, 74, step - 1), tr("%d 级") % rank, 19, Style.Mint)
		row.draw.connect(_draw_cost.bind(row,id,rank))
		var button: Button = menu._button(self, Rect2(548, y + 3, 120, step - 7), "", _toggle.bind(i))
		button.focus_neighbor_left = button.get_path_to(row)
		button.focus_entered.connect(_select.bind(i))
		button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		button.add_theme_color_override("font_disabled_color", Style.Gold)
		switches.append(button)
		button.mouse_entered.connect(_action_caption.bind(i))
		button.mouse_exited.connect(_action_caption.bind(i))
		row.mouse_entered.connect(_action_caption.bind(i))
		row.mouse_exited.connect(_action_caption.bind(i))
		var jump: Button = menu._button(self, Rect2(0, 753, 46, 52), "", _jump.bind(i))
		jump.toggle_mode = true
		jump.icon = icons[i]
		jump.add_theme_constant_override("icon_max_width", 36)
		jump.add_theme_constant_override("h_separation", 7)
		jump.accessibility_name = "查看" + Skills.NAMES[id]
		shortcuts.append(jump)
	remembered.append(start)
	var tab: Button = menu._button(self, Rect2(30 + category * 220, 114, 212, 52), Categories[category], _open_group.bind(category), false, true)
	tab.tooltip_text = tr("已解锁 %d / %d") % [learned,group.size()]
	tab.accessibility_name = tr(Categories[category]) + "　" + tab.tooltip_text
	if learned > 0 and learned < group.size():
		tab.text = tr(Categories[category]) + "  %d/%d" % [learned,group.size()]
	elif not learned:
		tab.add_theme_color_override("font_color", Style.Quiet)
	tab.toggle_mode = true
	tab.add_theme_font_size_override("font_size", 21)
	for state in ["pressed", "hover_pressed"]:
		tab.add_theme_color_override("font_" + state + "_color", Art.Jade)
	tabs.append(tab)

func _draw_cost(row: Button, id: StringName, rank: int) -> void:
	if rank:
		var ink := Style.Mint if build.skills.has(id) else Night.Gold
		for j in Skills.COST[id]:
			var at := Vector2(409+19*j,row.size.y * .5)
			Art.diamond(row,at,6,ink,false)
			Art.diamond(row,at,3,ink)
	else:
		var need: int = Skills.thresholds(id)[0]
		var have: int = build.progress.tapes.get(id,0)
		if have:
			_meter(Rect2(532,43,102,4),have,need,Style.Gold,row)
			row.draw_string(GuideFont,Vector2(532,33),"%d / %d" % [have,need],HORIZONTAL_ALIGNMENT_CENTER,102,17,Style.Print)


func _make_detail() -> void:
	icon = menu._icon(self, Vector2(751, 132), null, 76)
	title = menu._label(self, Rect2(862, 128, 270, 55), "", 34, Style.Paper, HORIZONTAL_ALIGNMENT_LEFT, true)
	status = menu._label(self, Rect2(862, 184, 406, 36), "", 19, Style.Mint)
	detail_action = menu._button(self, Rect2(1056,626,200,62), "", _apply_choice)
	tape = menu._icon(self, Vector2(755, 628), null, 36)
	progress = menu._label(self, Rect2(804, 626, 318, 40), "", 20, Style.Gold)
	goal = menu._label(self, Rect2(1125, 626, 130, 40), "", 20, Style.Print, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var y := RankTop + i * RankStep
		var button: Button = menu._button(self,Rect2(779,y+2,489,92),"",_choose_rank.bind(i+1),false,true)
		button.toggle_mode = true
		button.draw.connect(_draw_rank.bind(button,i+1))
		rank_buttons.append(button)
		var text: Label = menu._label(self, Rect2(857, y, 394, 96), "", 20)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		descriptions.append(text)
	compare = menu._button(self,Rect2(1132,131,132,48),"等级对比",_rank_layout)
	compare.toggle_mode = true
	summary = menu._label(self,Rect2(762,RankTop+58,480,222),"",24,Style.Paper)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	summary.add_theme_constant_override("line_spacing",7)
	inherited_effects = menu._label(self,Rect2(762,459,480,132),"",18,Style.Quiet)
	inherited_effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inherited_effects.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	inherited_effects.add_theme_constant_override("line_spacing",5)
	note = menu._label(self, Rect2(752, 218, 509, 62), "", 19, Style.Quiet)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _rank_layout() -> void:
	var expanded := compare.button_pressed
	compare.text = "收起对比" if expanded else "等级对比"
	summary.visible = not expanded
	var rank := maxi(1,build.chosen_rank(ids[choice]))
	summary.text = ("" if levels[choice] else tr("%d 级") % 1 + "　") + descriptions[rank-1].text
	var stacked := ids[choice] in Stacking
	note.visible = expanded or not stacked or ids[choice] == &"miracle"
	inherited_effects.visible = not expanded and stacked and rank > 1
	if inherited_effects.visible:
		inherited_effects.position.y = summary.position.y + 10 + summary.get_minimum_size().y
		inherited_effects.text = descriptions[0].text
		if rank == 3: inherited_effects.text += "\n" + descriptions[1].text
	for i in 3:
		var button := rank_buttons[i]
		button.visible = expanded or levels[choice] > 1
		button.position = Vector2(779,RankTop+i*RankStep+2) if expanded else Vector2(755+i*166,RankTop)
		button.size = Vector2(489,92) if expanded else Vector2(156,48)
		button.queue_redraw()
		descriptions[i].visible = expanded
	queue_redraw()

func _draw_rank(button: Button, rank: int) -> void:
	if not compare.button_pressed:
		var chosen := rank == maxi(1,build.chosen_rank(ids[choice]))
		var tone := Style.Gold if chosen else (Style.Quiet if button.disabled else Art.Jade)
		button.draw_rect(Rect2(0,46,156,2),tone if chosen else Color(tone,.16))
		button.draw_string(GuideFont,Vector2(0,31),tr("%d 级") % rank,HORIZONTAL_ALIGNMENT_CENTER,156,20,tone)
		if button.disabled:
			button.draw_texture_rect(Style.LockIcon,Rect2(111,15,16,16),false,Color.WHITE*.72)
		return
	var current := button.button_pressed
	var ink := Style.Gold if current else (Style.Quiet if button.disabled else Art.Jade)
	if current: button.draw_line(Vector2(13,65),Vector2(55,65),Color(Style.Gold,.55),1)
	button.draw_string(GuideFont,Vector2(0,53),tr("%d 级") % rank,HORIZONTAL_ALIGNMENT_CENTER,68,19,ink)

func _open_group(category: int) -> void:
	_jump(remembered[category])

func _jump(index: int) -> void:
	_select(index)
	rows[index].grab_focus()

func _adjust(delta: int) -> void:
	if build.adjust_slots(delta):
		_refresh_loadout()
		_select(choice)
		Art.replace_value(capacity,delta)

func _choose_rank(rank: int) -> void:
	if rank == build.chosen_rank(ids[choice]):
		rank_buttons[rank-1].set_pressed_no_signal(true)
		return
	if build.choose_rank(ids[choice],rank):
		Art.replace_value(descriptions[rank-1] if compare.button_pressed else summary)
		_refresh_loadout()
		_select(choice)

func _needed_slots() -> int:
	if build.skills.has(ids[choice]): return 0
	return maxi(0, used + Skills.COST[ids[choice]] - build.capacity())

func _apply_choice() -> void:
	var needed := _needed_slots()
	if needed:
		_adjust(needed)
	else:
		_toggle(choice)

func _toggle(i: int) -> void:
	var id: StringName = ids[i]
	if build.set_skill(id, not build.skills.has(id)):
		_refresh_loadout()
		_select(i)
		Art.replace_value(capacity,1 if shortcuts[i].visible else -1)

func _action_caption(i: int) -> void:
	var button := switches[i]
	if ids[i] == &"miracle":
		button.text = "自带" if levels[i] else ""
		return
	var detail := choice == i or rows[i].is_hovered() or button.is_hovered()
	if button.disabled:
		button.text = "差 %d 栏" % (used + Skills.COST[ids[i]] - build.capacity()) if detail and levels[i] else ""
		return
	detail = detail or OS.has_feature("mobile")
	var equipped := build.skills.has(ids[i])
	button.text = ("卸下" if equipped else "装上") if detail else ("✓" if equipped else "＋")
	button.add_theme_font_size_override("font_size",18 if detail else 23)

func _refresh_loadout() -> void:
	used = Skills.cost(build.skills)
	menu._update_budget()
	capacity.text = "%d / %d" % [used, build.capacity()]
	menu.skill_button.tooltip_text = "已用技能栏　" + capacity.text
	if not plus.visible: capacity.text = "0 / %d" % ids.size()
	minus.disabled = not build.can_adjust_slots(-1)
	plus.disabled = not build.can_adjust_slots(1)
	minus.tooltip_text = "退回 1 点天赋" if not minus.disabled else ("先卸下技能" if build.extra_slots else "只能退回额外技能栏")
	plus.tooltip_text = "1 点天赋兑换 1 个技能栏" if not plus.disabled else "天赋点不足"
	if build.capacity() == Skills.MAX_SLOTS: plus.tooltip_text = "技能栏已满（%d）" % Skills.MAX_SLOTS
	empty.visible = build.skills.is_empty()
	if levels.max() == 0: empty.text = "尚未解锁"
	var named := build.skills.size() <= 5
	var step := mini(178, 752 / maxi(1, build.skills.size()))
	var x := 156
	for i in ids.size():
		var id: StringName = ids[i]
		var level := build.chosen_rank(id)
		if level: row_ranks[id].text = tr("%d 级") % level
		var on := build.skills.has(id)
		rows[i].queue_redraw()
		var missing: int = used + Skills.COST[id] - build.capacity()
		var button := switches[i]
		button.disabled = id == &"miracle" or (not on and (not level or missing > 0))
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE if button.disabled else Control.MOUSE_FILTER_STOP
		# The action sits inside the row, so directional focus cannot infer its neighbor.
		rows[i].focus_neighbor_right = ^"." if button.disabled else rows[i].get_path_to(button)
		var action := "卸下" if on else ("差 %d 栏" % missing if missing > 0 else "装上")
		_action_caption(i)
		button.add_theme_color_override("font_color", Style.Mint if on else Style.Paper)
		button.accessibility_name = action + " " + Skills.NAMES[id]
		var state := "已装备" if on else (tr("%d 级") % level if level else "未解锁")
		rows[i].accessibility_name = "%s，%s，占 %d 栏" % [Skills.NAMES[id], state, Skills.COST[id]]
		if id == &"miracle":
			button.accessibility_name = "自带技能"
			rows[i].accessibility_name = "变身，%s，自带技能" % state
		elif level and button.disabled: rows[i].accessibility_name += "，" + action
		var jump := shortcuts[i]
		jump.visible = on
		if on:
			jump.text = Skills.NAMES[id] if named else ""
			jump.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if named else HORIZONTAL_ALIGNMENT_CENTER
			jump.tooltip_text = tr(Skills.NAMES[id]) + "　" + tr("%d 级") % level
			jump.position.x = x
			jump.size.x = step - 6
			x += step
	queue_redraw()

func _select(index: int) -> void:
	if choice != index:
		Art.replace_value(icon,index-choice)
		compare.set_pressed_no_signal(false)
	choice = index
	var id: StringName = ids[index]
	var category := Skills.group(id)
	remembered[category] = index
	group_line.follow(tabs[category],Art.Jade)
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == category)
	for i in ids.size():
		var show_row := Skills.group(ids[i]) == category
		rows[i].visible = show_row
		switches[i].visible = show_row and levels[i] > 0
		if switches[i].visible: _action_caption(i)
		shortcuts[i].set_pressed_no_signal(i == index and shortcuts[i].visible)
		rows[i].set_pressed_no_signal(i == index)
		glyphs[i].modulate.a = 1.0 if levels[i] or i==index else .62
		row_names[i].add_theme_color_override("font_color",Style.Gold if i==index else (Style.Paper if levels[i] else Color("#b3bed4")))
	var level := levels[index]
	icon.texture = icons[index]
	title.text = Skills.NAMES[id]
	var title_width := title.get_theme_font("font").get_string_size(tr(title.text),HORIZONTAL_ALIGNMENT_LEFT,-1,34).x
	title.add_theme_font_size_override("font_size",clampi(floori(34*256/maxf(title_width,1)),19,34))
	var selected := build.chosen_rank(id)
	var state := "已装备" if build.skills.has(id) else "未装备"
	if id == &"firearms" and build.skills.has(id) and not build.skill(id): state = "未生效"
	status.text = tr("%d 级　·　%s　·　占 %d 栏") % [selected,tr(state),Skills.COST[id]] if level else tr("未解锁　·　占 %d 栏") % Skills.COST[id]
	if id == &"miracle":
		status.text = tr("%d 级　·　自带技能") % selected if level else "未解锁　·　自带技能"
	if id == &"firearms" and level:
		var missing := build.missing_gun_slots()
		status.text += tr("　·　差 %d 格") % missing if missing else tr("　·　%d 发") % build.magazine_capacity(selected)
	status.add_theme_color_override("font_color", Style.Mint if build.skills.has(id) else Style.Quiet)
	var count: int = build.progress.tapes.get(id, 0)
	tape.texture = preload("res://items/catalog.gd").Tapes[category]
	detail_action.visible = level > 0 and id != &"miracle"
	var needed := _needed_slots()
	detail_action.disabled = needed > 0 and not build.can_adjust_slots(needed)
	if detail_action.disabled:
		detail_action.text = "先腾出 %d 栏" % needed
	elif needed:
		detail_action.text = "扩 %d 栏 · 花 %d 点" % [needed,needed]
	else:
		detail_action.text = "卸下" if build.skills.has(id) else "装上"
	detail_action.accessibility_name = detail_action.text + "　" + Skills.NAMES[id]
	detail_action.add_theme_color_override("font_color", Style.Gold if needed else Art.Jade)
	goal.position.x = 899 if detail_action.visible else 1125
	progress.size.x = 122 if detail_action.visible else 318
	progress.text = Skills.progress(count,id)
	if id == &"miracle" and level < 3: progress.text = tr("击败铁男") + "　" + progress.text
	elif not level: progress.text = tr("带出同名录像带　") + progress.text
	progress.add_theme_color_override("font_color", Style.Mint if level == 3 else Style.Gold)
	goal.text = ["→ 学会", "→ 2 级", "→ 3 级", ""][level]
	progress.accessibility_name = progress.text + " " + goal.text
	for i in 3:
		var current := i + 1 == selected
		var button := rank_buttons[i]
		button.disabled = i >= level
		button.mouse_default_cursor_shape = CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
		button.set_pressed_no_signal(current)
		button.accessibility_name = tr(Skills.NAMES[id]) + " " + tr("%d 级") % (i+1)
		button.tooltip_text = "未解锁" if button.disabled else ("已选" if current else "切换至 %d 级" % (i+1))
		var effect := tr(Skills.rank_effect(id, i + 1))
		var label := descriptions[i]
		label.accessibility_name = effect
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if id == &"current" else HORIZONTAL_ALIGNMENT_LEFT
		label.text = "%d%%" % roundi(100 * Skills.CONVERSION[i + 1]) if id == &"current" else effect
		label.add_theme_color_override("font_color", Style.Paper if current or (not level and not i) else Color("#b1bed4"))
	note.text = Skills.CONTEXT.get(id,"包含低等级效果" if id in Stacking else "")
	if id == &"charged_burst" and Build.BURST not in build.loadout and build.used_slots() + Build.BURST.slot_cost > build.spell_capacity():
		note.text = "装上后锁定「魔力爆发」。法术栏已满，将从末尾卸下法术。" if build.loadout else "装上后锁定「魔力爆发」。请在天赋与法术页增加 1 个法术栏。"
	if id == &"firearms":
		var total := build.points.z + build.extra_spell_slots
		if build.missing_gun_slots():
			note.text = "法术位不足 4 个，枪械暂时失效。"
		elif build.used_slots() > Skills.Firearm.spell_limit(total):
			note.text = "装上后从末尾卸下法术，至少留空 4 格。\n空位越多，弹量越大。"
	if id == &"current": note.text = "震动装备消耗的电量按比例转为魔力。"
	if id == &"breath": note.text = "未堵嘴时，体力恢复 +25%。"
	if id == &"blade": note.text = "携带「魔力刃」时生效"
	_rank_layout()

func _meter(rect: Rect2, amount: int, total: int, ink: Color, canvas: CanvasItem = self) -> void:
	var gap := 3.0
	var step := (rect.size.x + gap) / total
	for i in total:
		canvas.draw_rect(Rect2(rect.position + Vector2.RIGHT * step * i, Vector2(step - gap, rect.size.y)), ink if i < amount else Style.Edge)

func _paint() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#131e22"))
	Art.wash(self, Rect2(0, 0, size.x, 106), Color("#233436"), Color("#172426"))
	Art.wash(self, Rect2(DetailX, 106, size.x - DetailX, 634), Color("#203033"), Color("#192729"))
	draw_rect(Rect2(0, 740, size.x, 80), Color("#11191c"))
	for y in [106, 740]:
		draw_line(Vector2(0, y), Vector2(size.x, y), Art.Rule)
	draw_line(Vector2(DetailX, 106), Vector2(DetailX, 740), Art.Rule)
	Art.frame(self)
	Art.header(self,Art.Jade)
	draw_line(Vector2(772,12),Vector2(772,94),Art.Rule)
	var seal := Vector2(789,170)
	var accent: Color = [Style.Highlight,Style.Mint,Style.Gold][Skills.group(ids[choice])]
	draw_circle(seal,48,Color(accent,.055),true,-1,true)
	Night.orbit(self,seal,45,accent)
	Style.spark(self,seal+Vector2(35,-35),6,accent)
	Night.line(self,Vector2(749,DetailRuleY),Vector2(1255,DetailRuleY),Color(accent,.55))
	Art.wash(self,Rect2(741,607,531,103),Color("#162124"),Color("#1b292b"))
	_meter(Rect2(816, 70, 292, 8), used, build.capacity() if plus.visible else ids.size(), Style.Mint)
	var id: StringName = ids[choice]
	var group: Array = Skills.GROUPS[Skills.group(id)]
	var row_step := _row_step(group)
	for j in group.size():
		var y: int = ListTop + j * row_step - 2
		if j: draw_line(Vector2(42, y), Vector2(670, y), Color(Art.Rule, 0.65))
	var level := levels[choice]
	var count: int = build.progress.tapes.get(id, 0)
	var goals := Skills.thresholds(id)
	var start: int = goals[level - 1] if level else 0
	var track := Rect2(755, 680, 274 if detail_action.visible else 500, 8)
	if level < 3:
		_meter(track, count - start, goals[level] - start, Style.Gold)
	else:
		_meter(track, 1, 1, Style.Mint)
	if not compare.button_pressed: return
	var active := build.chosen_rank(id) - 1
	var selected_y := RankTop + maxi(active,0)*RankStep
	var tint := Style.Gold if level else accent
	Art.wash(self,Rect2(741,selected_y,531,96),Color(tint,.095),Color(tint,0))
	var top := Vector2(762, RankTop + 48)
	draw_line(top, top + Vector2.DOWN * 2 * RankStep, Style.Edge, 2)
	for i in 3:
		var point := top + Vector2.DOWN * RankStep * i
		if id == &"current":
			var bar := Rect2(857, point.y - 6, 296, 12)
			draw_rect(bar, Style.Edge)
			bar.size.x *= Skills.CONVERSION[i + 1]
			draw_rect(bar, Style.Gold if i == active else Style.Quiet)
		draw_circle(point, 9, Color("#142e3a"), true, -1, true)
		Art.diamond(self, point, 8, Style.Gold if i == active else Style.Quiet, level > i)
