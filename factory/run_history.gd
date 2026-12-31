extends ColorRect

const Terms := preload("res://factory/terms.gd")

signal closed

const Profile := preload("res://player/escape_progress.gd")
const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Device := preload("res://factory/input_device.gd")
const Scroll := preload("res://factory/touch_scroll.gd")
const PageSize := 6
var settlement_text := preload("res://factory/settlement_text.gd").new()
var profile := Profile.new()
var ids := profile.settled_runs()
var frame := PanelContainer.new()
var list: VBoxContainer
var info: VBoxContainer
var scroll: Scroll
var count: Label
var counter: Label
var prev: Button
var next: Button
var back := Button.new()
var page := 0

func _button(b: Button, words: String, callback: Callable) -> void:
	b.text = words
	b.custom_minimum_size = Vector2(90,46)
	b.pressed.connect(callback)
	Night.action(b)
	Device.bind_menu_accept(b)

func _ready() -> void:
	name = "RunHistory"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("#06091bd9")
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),19)
	add_child(frame)
	Night.frame(frame)
	var column := VBoxContainer.new()
	frame.add_child(column)
	column.add_theme_constant_override("separation",18)
	var top := HBoxContainer.new()
	column.add_child(top)
	top.add_child(Style.label("历史记录",32,Night.Gold,true))
	count = Style.label(tr("　%d 次撤离") % ids.size(),18,Style.Quiet)
	count.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(count)
	_button(back,"返回",_close)
	top.add_child(back)
	resized.connect(_layout)
	_layout()
	if ids.is_empty():
		var empty := Style.label("暂无撤离记录" if profile.readable else "无法读取撤离记录",24,Style.Quiet)
		empty.size_flags_vertical = SIZE_EXPAND_FILL
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(empty)
		back.grab_focus()
		return
	list = VBoxContainer.new()
	info = VBoxContainer.new()
	scroll = Scroll.new()
	counter = Style.label("",18,Style.Quiet)
	prev = Button.new()
	next = Button.new()
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",24)
	column.add_child(body)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 302
	side.add_theme_constant_override("separation",12)
	body.add_child(side)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	side.add_child(list)
	var pager := HBoxContainer.new()
	side.add_child(pager)
	_button(prev,"上一页",_show_page.bind(-1))
	_button(next,"下一页",_show_page.bind(1))
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	counter.size_flags_horizontal = SIZE_EXPAND_FILL
	for node in [prev,counter,next]: pager.add_child(node)
	pager.visible = ids.size() > PageSize
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Style.box(Color("#191f38"),Color("#363d60"),20,14,8))
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(panel)
	panel.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right",12)
	scroll.add_child(margin)
	margin.add_child(info)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation",9)
	_show_page(0)

func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready(): return
	count.text = tr("　%d 次撤离") % ids.size()
	if not list: return
	var selected := 0
	for button in list.get_children():
		if button.button_pressed: selected = button.get_index()
	_show_page.call_deferred(0,selected)

func _layout() -> void:
	frame.size = (size - Vector2(64,60)).min(Vector2(1160,774))
	frame.position = ((size-frame.size)*.5).round()

func _show_page(delta: int, selected := 0) -> void:
	page += delta
	for child in list.get_children(): child.free()
	var start := page * PageSize
	for i in range(start,mini(start + PageSize,ids.size())):
		var data := profile.settlement(ids[i])
		var button := Button.new()
		var stamp := str(data.get("date","旧记录")).left(19)
		var mode := tr("硬核" if data.get("hard",false) else "普通模式")
		var title := "%s    %s" % [stamp,mode] if data.has("date") else tr("旧记录  ·  %d") % (ids.size()-i)
		var sub := tr("经验 +%s") % Profile.format_credit(data.xp)
		if data.has("coins"): sub += tr("      魔法币 +%d") % data.coins
		_button(button,title+"\n"+sub,_select.bind(i))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var points := 18
		var font := theme.default_font
		while points > 14 and maxf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x,font.get_string_size(sub,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x) > 278:
			points -= 1
		button.add_theme_font_size_override("font_size",points)
		button.custom_minimum_size.y = 76
		button.toggle_mode = true
		button.add_theme_stylebox_override("pressed",Style.box(Color("#383856"),Night.Gold,12,5,6))
		button.add_theme_color_override("font_pressed_color",Night.Gold)
		list.add_child(button)
	prev.disabled = page == 0
	next.disabled = start + PageSize >= ids.size()
	counter.text = "%d / %d" % [page+1,ceili(float(ids.size())/PageSize)]
	_select(start+selected)
	list.get_child(selected).grab_focus()

func _section(title: String) -> void:
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel",Style.box(Color("#272e4b"),Color("#323957"),10,5,4))
	band.add_child(Style.label(title,19,Night.Violet))
	info.add_child(band)

func _line(caption: String, result: String, ink := Style.Paper) -> void:
	var line := HBoxContainer.new()
	var left := Style.label(caption,18,Style.Quiet)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.size_flags_stretch_ratio = 0.9
	var right := Style.label(result,18,ink)
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(left)
	line.add_child(right)
	info.add_child(line)

func _entries(title: String, rows: Array) -> void:
	if rows.is_empty(): return
	_section(title)
	for entry in rows:
		if entry is Array and entry.size() == 3:
			var caption := settlement_text.render(str(entry[0]))
			var result := settlement_text.render(str(entry[1]))
			var amount := settlement_text.render(str(entry[2]))
			var font := theme.default_font
			if font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x > 310:
				caption = caption.replace(" · ","\n")
			var combined := (result + "   " + amount).strip_edges()
			if amount and result and font.get_string_size(combined,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x > 340:
				combined = result + "\n" + amount
			_line(caption,combined)

func _tapes(totals: Dictionary) -> void:
	for id in totals:
		_line(str(Profile.Skills.NAMES.get(id,id)), "×%d" % totals[id],Style.Mint)

func _select(index: int) -> void:
	for b in list.get_children(): b.set_pressed_no_signal(b.get_index() == index % PageSize)
	for child in info.get_children(): child.free()
	scroll.scroll_vertical = 0
	var row := profile.settlement(ids[index])
	var heading := tr("第 %d 次撤离") % row.order if row.has("order") else tr("旧记录  ·  %d") % (ids.size()-index)
	info.add_child(Style.label(heading,25,Night.Gold,true))
	if not row.has_all(["date","seconds","initial","alert","hard","searched","before","target","tiers","coins","alert_bonus","bound","spare","relic_coins","items","bonus"]):
		_line("经验","+%s" % Profile.format_credit(row.xp),Style.Mint)
		if row.tapes:
			_section("录像带")
			_tapes(row.tapes)
		info.add_child(Style.label("旧记录仅保留经验和录像带。",17,Style.Quiet))
		return
	var seconds: int = row.seconds
	var duration := "%02d:%02d:%02d" % [seconds/3600,seconds/60%60,seconds%60]
	_line(row.date,tr("硬核" if row.hard else "普通模式")+tr("   ·   用时 ")+duration)
	_line(tr("警戒  %d → %d") % [row.initial,row.alert],tr("打开箱柜  %d") % row.searched)
	if row.has("terms") and (row.terms or row.get("alert_danger",0)) and Terms.valid(row.terms,row.get("term_revision",0)==0):
		_section(tr("特别收押条例　危险值 %s")%Terms.score_text(Terms.settlement_danger(row)))
		for key in row.terms:
			var rule := Terms.rule_for(key,row.get("term_revision",0)==0)
			_line(rule[1],Terms.description(key,row.terms[key],row.get("term_revision",0)==0))
	var old := Profile.level_at(row.before)
	var level := Profile.level_at(row.target)
	_section("撤离收益")
	_line(tr("经验  +%s") % Profile.format_credit(row.xp),tr("等级  %d → %d") % [old,level] if old != level else tr("等级  %d") % level,Style.Mint)
	if row.get("extras",[]): _line("首次撤离经验","+%s" % Profile.format_credit(row.target-row.before))
	if level > old: _line("天赋点","+%d" % (level-old),Style.Mint)
	_line("魔法币","+%d" % row.coins,Night.Gold)
	var breakdown := tr("警戒 +%d    紧缚奖励 +%d") % [row.alert_bonus,row.bound]
	if row.relic_coins: breakdown += tr("    道具 +%d") % row.relic_coins
	var custody_bonus: int = row.get("custody_bonus",0)
	var gross: int = row.get("gross_coins",row.coins)
	var files: int = gross-row.alert_bonus-row.bound-row.relic_coins-custody_bonus
	if files: breakdown += tr("    资料 +%d") % files
	var summary := Style.label(breakdown,16,Style.Quiet)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(summary)
	if row.get("custody_count",0):
		_line(tr("收押 %d 次") % row.custody_count,tr("额外 +%d 魔法币") % custody_bonus,Night.Gold)
	if row.has("base_coins") and gross > 0:
		_line("奖励折算",Profile.income_formula(row),Night.Gold)
	elif gross > row.coins:
		_line("奖励折算",tr("%d → %d 魔法币") % [gross,row.coins],Night.Gold)
	var tiers: Array = row.tiers
	_section(tr("带回资料   ·   %d 份") % (tiers[0]+tiers[1]+tiers[2]))
	var names := ["普通","罕见","稀有"]
	var docs := HFlowContainer.new()
	for i in 3:
		var label := Style.label("%s  ×%d" % [tr(names[i]),tiers[i]],18,Style.QualityInk[i+1])
		var icon := TextureRect.new()
		icon.texture = preload("res://items/catalog.gd").Papers[i]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(26,26)
		var tier := HBoxContainer.new()
		tier.size_flags_horizontal = SIZE_EXPAND_FILL
		tier.add_child(icon)
		tier.add_child(label)
		docs.add_child(tier)
	info.add_child(docs)
	var sold := []
	for i in 3:
		if row.spare[i]: sold.append("%s ×%d" % [tr(names[i]),row.spare[i]])
	if sold: _line("已兑换魔法币","   ".join(sold),Night.Gold)
	_entries("带回物品",row.items)
	if row.bonus.size() > 2: _entries("紧缚奖励",row.bonus)
	for extra in row.get("extras",[]):
		_section(tr("补发   ")+extra[0])
		if extra[1]: _line("经验","+%s" % Profile.format_credit(extra[1]),Style.Mint)
		_tapes(extra[2])

func _close() -> void:
	closed.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_close()
