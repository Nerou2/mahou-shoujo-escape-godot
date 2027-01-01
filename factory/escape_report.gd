extends ColorRect

const Passage := preload("res://factory/scene_passage.gd")
const Terms := preload("res://factory/terms.gd")
const Medal := preload("res://factory/medal_art.gd")
var new_medal := 0.0
var medal_aura := Medal.new()
var medal_message := ""

const Keys := preload("res://factory/key_bindings.gd")

const Progress := preload("res://player/escape_progress.gd")
const Style := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")
const Body := preload("res://factory/art/fonts/body.otf")
const Loot := preload("res://factory_loot.gd")
const Night := preload("res://factory/night_ui.gd")
const Catalog := preload("res://items/catalog.gd")
const Papers := Catalog.Papers
const Alert := preload("res://factory/alert_rules.gd")
const Tones := preload("res://factory/shift_strip.gd").Tones
const EntryHeight := 54
const PageRows := 6
const SummarySize := Vector2(432,52)
signal map_requested
var page := Control.new()
var restart := Button.new()
var home := Button.new()
var retry := Button.new()
var map := Button.new()
var cargo: Progress.Cargo
var alert := 0
var searched := 0
var preview := false
var progress: Progress
var exit_line := ""
var at_home := false
var tape_scroll := preload("res://factory/touch_scroll.gd").new()
var tapes := HFlowContainer.new()
var detail := Button.new()
var bound_button := Button.new()
var showing_bonus := false
var item_rows := 0
var paid_bonus := 0
var previous := Button.new()
var following := Button.new()
var expanded := false
var compact_offset := 0
var scroll_motion: Tween
var scroll_target := 0
const TallyTime := 1.92
var tally := 0.0
var settled := 0.0
var gain: Tween
var pulse: Tween
var light := 0.0
var spare := [0,0,0]
var coins := 0
var alert_bonus := 0
var before := 0
var target := 0
var shown_xp := 0
var saved := false
var error := ""
var pending_exit := -1
var summary := {}
var _quoted := {}
var _shown_balance := -1
var settlement_text := preload("res://factory/settlement_text.gd").new()
var entries := []

func _check_quote() -> void:
	if _quoted.is_empty(): return
	progress.check_balance()
	if _shown_balance != progress.archive.coins:
		_shown_balance = progress.archive.coins
		page.queue_redraw()
	progress.check_bonus(cargo.bonus)
	if coins != _quoted.coins or paid_bonus != _quoted.bound or alert_bonus != _quoted.alert_bonus:
		coins = progress.checked_coins(coins,_quoted.coins)
		paid_bonus = progress.checked_coins(paid_bonus,_quoted.bound)
		alert_bonus = progress.checked_coins(alert_bonus,_quoted.alert_bonus)
		page.queue_redraw()
	progress.check_reward(summary,_quoted)

func _process(_delta: float) -> void:
	_check_quote()

func _exit_tree() -> void:
	_check_quote()

func present(profile: Progress, carried: Progress.Cargo, alert_value: int, boxes: int, debug: bool, seconds := 0.0, initial := 0, hard := false, rules := Terms.active, former := Terms.old_run()) -> void:
	_check_quote()
	if gain: gain.kill()
	if pulse: pulse.kill()
	light = 0.0
	expanded = false
	showing_bonus = false
	compact_offset = 0
	progress = profile
	cargo = carried
	alert = alert_value
	searched = boxes
	preview = debug
	before = progress.credit
	target = mini(Progress.LIMIT, before + progress.unclaimed(cargo.earned(alert)))
	for entry in tapes.get_children(): entry.free()
	entries = []
	var reward := progress.coin_reward(cargo,alert)
	# The shipment is credited before the tally animation. Repricing it later would return zero.
	_quoted = Progress.coin_fields(cargo,reward)
	_quoted.make_read_only()
	spare = reward.spare
	alert_bonus = reward.alert
	coins = reward.total
	for key in cargo.supplies:
		var item: Loot.Item = cargo.supply_samples[key]
		var suffix := " ×%d" % cargo.supplies[key] if preview or progress.new_cargo() else " 已结算"
		var wear := "耐久　%d / %d" % [item.remaining_uses,item.maximum_uses] if item.maximum_uses > 1 else ""
		_entry(item.icon,item.display_name,suffix,wear,Style.Mint)
	for item in cargo.relics:
		var payout := " +%d 魔法币" % Progress.Pool.RATES[2] if preview or progress.new_cargo() else " 已结算"
		_entry(item.icon,item.display_name,payout,"",Style.Gold)
	tape_scroll.visible = not cargo.recordings.is_empty() or not cargo.supplies.is_empty() or not cargo.relics.is_empty()
	tape_scroll.scroll_vertical = 0
	var added := progress.gains(cargo.recordings)
	for id in cargo.recordings:
		var count: int = added.get(id,0)
		var rank := Progress.Skills.level(count+progress.tapes.get(id,0),id)
		var label := ""
		if preview: label += " ×%d" % cargo.recordings[id]
		elif not count: label += " 已结算"
		elif rank>progress.skill_level(id): label += " 升至%d级" % rank if rank>1 else " 已学会"
		elif progress.skill_level(id)<3: label += " +%d" % count
		if not preview and count > 0:
			var surplus := maxi(0,progress.tapes.get(id,0)+count-Progress.Skills.thresholds(id).back())
			if surplus: label += " %s映片 +%d" % [Progress.Inventory.Item.RARITY_NAMES[Progress.Skills.group(id)+1],surplus]
		var total: int = progress.tapes.get(id,0)+count
		var group := Progress.Skills.group(id)
		var info := "" if preview else Progress.Skills.progress(total,id)
		if not preview and rank < 3: info = "进度　" + info
		_entry(Catalog.Tapes[group],Progress.Skills.NAMES[id],label,info,Style.QualityInk[group+1])
	item_rows = tapes.get_child_count()
	paid_bonus = reward.bound
	bound_button.text = tr("紧缚奖励　+%d  ›") % paid_bonus if preview or progress.new_cargo() else tr("紧缚奖励　已结算")
	if cargo.bonus and (preview or progress.new_cargo()): _bonus_entries(cargo.bonus)
	detail.visible = tape_scroll.visible
	shown_xp = before
	summary = {"date":Time.get_datetime_string_from_system(false,true),"seconds":int(seconds),
		"term_revision":0 if former else Terms.REVISION,"terms":rules.duplicate(),"alert_danger":Terms.alert_points(initial),"initial":initial,"alert":alert,"hard":hard,"searched":searched,"before":before,"target":target,
		"tiers":cargo.tiers.duplicate(),"custody_count":cargo.custody_count,"spare":spare.duplicate(),
		"items":entries.slice(0,item_rows),"bonus":entries.slice(item_rows)}
	summary.merge(_quoted)
	_save()
	_layout_entries()
	show()
	tally = 0.0
	settled = 0.0
	gain = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	gain.tween_method(_tally_frame,0.0,TallyTime,TallyTime)
	var from := before
	var levels := Progress.level_at(target)-Progress.level_at(before)
	for step in mini(levels,4):
		var threshold := (Progress.level_at(before)+step)*Progress.PER_LEVEL
		gain.tween_method(_show_xp,from,threshold,.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		gain.tween_interval(.16)
		from = threshold
	if target > from:
		gain.tween_method(_show_xp,from,target,.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	gain.tween_method(_settled_frame,0.0,1.0,.34)
	(retry if retry.visible else home).grab_focus()
	Style.reveal(page)

func _tally_frame(value: float) -> void:
	tally = value
	page.queue_redraw()

func _settled_frame(value: float) -> void:
	settled = value
	page.queue_redraw()

func _finish_gain() -> void:
	if settled >= 1.0: return
	gain.kill()
	tally = TallyTime
	_show_xp(target)
	_settled_frame(1.0)

func _show_xp(value: int) -> void:
	var up := Progress.level_at(value) > Progress.level_at(shown_xp)
	shown_xp = value
	if up:
		if pulse: pulse.kill()
		pulse = create_tween()
		pulse.tween_method(_glow,1.0,0.0,.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	page.queue_redraw()

func _glow(amount: float) -> void:
	light = amount
	page.queue_redraw()

func _save() -> void:
	_check_quote()
	pending_exit = -1
	new_medal = 0
	var hard: bool = summary.get("hard",false)==true
	var previous_best := progress.best_danger(hard)
	var previous_tier := progress.medal_limit(hard)
	saved = not preview and progress.bank(target,cargo.recordings,cargo,alert,summary)
	if saved:
		var best := progress.best_danger(hard)
		var tier := Progress.medal_tier(best)
		if tier>previous_tier:
			new_medal = progress.medal_number(tier,hard)
			medal_message = tr("获得徽章　%s") % tr(Medal.Titles[Progress.MEDALS.find(tier)])
		elif tier==Progress.MEDALS.back() and best>previous_best:
			new_medal = best
			medal_message = tr("徽章新纪录　%s") % Terms.score_text(best)
	medal_aura.show_score(new_medal,hard)
	retry.visible = not preview and not saved
	error = "进度保存失败，请重试。" if retry.visible else ""
	if is_visible_in_tree(): (retry if retry.visible else home).grab_focus()
	page.queue_redraw()

func _entry(icon: Texture2D, title: String, result: String, info: String, tone: Color) -> void:
	entries.append([title,result.strip_edges(),info])
	title = settlement_text.render(title)
	result = settlement_text.render(result.strip_edges())
	info = settlement_text.render(info)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",8)
	var picture := TextureRect.new()
	picture.texture = icon
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(picture)
	var caption := Style.label(title.replace(" · ","\n") if not icon else title,16,tone)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	row.add_child(Style.label(result.strip_edges(),16,Style.Print))
	var meter := Style.label(info,17,Style.Quiet)
	meter.custom_minimum_size.x = 140 if icon else 85
	meter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(meter)
	row.draw.connect(func():
		if not expanded: return
		row.draw_rect(Rect2(Vector2.ZERO,row.size),Color(tone,.05))
		row.draw_rect(Rect2(0,6,3,row.size.y-12),tone)
	)
	tapes.add_child(row)

func _bonus_entries(bonus: Progress.Bonus) -> void:
	var scale := "警戒 %d ×%s" % [alert,String.num(bonus.multiplier,2)]
	if bonus.hardcore: scale += "　硬核 ×1.5"
	_entry(null,"%d 件拘束具　%s 分" % [bonus.rows.size(),String.num(bonus.subtotal,3)],scale,"+%d 魔法币" % paid_bonus,Style.Gold)
	_entry(null,"加成后 %s 分" % String.num(bonus.gross,3),"前 10 分全额　接下来 20 分折半　其余按 25%","",Style.Quiet)
	for row in bonus.rows:
		var name_text: String = row.title + ("　%d级" % row.level if row.level else "")
		var formula := "%s　%s ×%s" % [String.num(row.base,2),Progress.Bonus.Binding.STATE_NAMES[row.state],String.num(Progress.Bonus.FIT[row.state],2)]
		if row.lock > 1: formula += "　上锁 ×" + String.num(row.lock,2)
		if row.scale != 1: formula += "　类型 ×%s" % String.num(row.scale,2)
		_entry(null,name_text,formula,String.num(row.amount,4),Style.Paper)

func _layout_entries() -> void:
	if scroll_motion: scroll_motion.kill()
	tape_scroll.position = Vector2(44,127) if expanded else Vector2(352,49)
	tapes.alignment = FlowContainer.ALIGNMENT_BEGIN if expanded else FlowContainer.ALIGNMENT_END
	bound_button.visible = not expanded and cargo.bonus != null and tapes.get_child_count() > item_rows
	detail.visible = expanded or item_rows > 0
	tape_scroll.visible = detail.visible
	for row in tapes.get_children():
		row.visible = (row.get_index() >= item_rows) == showing_bonus
		if not row.visible: continue
		row.custom_minimum_size = Vector2(856,EntryHeight-2) if expanded else Vector2.ZERO
		row.get_child(0).custom_minimum_size.x = (8 if showing_bonus else 56) if expanded else 23
		row.get_child(1).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if expanded else TextServer.OVERRUN_NO_TRIMMING
		row.get_child(1).tooltip_text = tr(row.get_child(1).text) if expanded else ""
		row.get_child(1).add_theme_font_size_override("font_size",(16 if showing_bonus else 20) if expanded else 16)
		row.get_child(2).add_theme_font_size_override("font_size",18 if expanded else 16)
		row.get_child(3).visible = expanded
		row.queue_redraw()
	tape_scroll.size = Vector2(892,EntryHeight*PageRows) if expanded else SummarySize
	detail.text = tr("收起") if expanded else tr("带回　%d") % item_rows
	home.visible = not expanded
	for button in [map,restart]: button.visible = not expanded and not at_home
	retry.visible = not expanded and not preview and not saved
	previous.visible = expanded
	following.visible = expanded
	tape_scroll.scroll_vertical = 0 if expanded else compact_offset
	if not expanded: _fit_summary.call_deferred()
	_scroll_state()
	page.queue_redraw()

func _fit_summary() -> void:
	if expanded: return
	# The previous flow minimum is released after container sorting.
	tape_scroll.size = SummarySize
	tape_scroll.scroll_vertical = compact_offset

func _toggle_entries(bonus := false) -> void:
	if not expanded:
		_clear_exit()
		_finish_gain()
		compact_offset = tape_scroll.scroll_vertical
	var return_to_bonus := showing_bonus
	expanded = not expanded
	showing_bonus = expanded and bonus
	_layout_entries()
	(bound_button if return_to_bonus else detail).grab_focus()
	Style.reveal(tape_scroll)

func _limit() -> int:
	var bar := tape_scroll.get_v_scroll_bar()
	return maxi(0,ceili(bar.max_value-bar.page))

func _scroll_state() -> void:
	if not expanded: return
	var focus := get_viewport().gui_get_focus_owner()
	previous.disabled = tape_scroll.scroll_vertical <= 0
	following.disabled = tape_scroll.scroll_vertical >= _limit()
	if (focus == previous and previous.disabled) or (focus == following and following.disabled):
		detail.grab_focus()
	page.queue_redraw()

func _turn(direction: int) -> void:
	var origin := tape_scroll.scroll_vertical
	var base := origin
	if scroll_motion and scroll_motion.is_running():
		scroll_motion.kill()
		base = scroll_target
	scroll_target = clampi(base + direction*EntryHeight*(PageRows-1),0,_limit())
	scroll_motion = create_tween()
	scroll_motion.tween_property(tape_scroll,"scroll_vertical",scroll_target,.18).from(origin).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	color = Color("#080e1bf0")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Style.make_theme(Body, 19)
	add_child(page)
	page.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	page.set_anchors_preset(Control.PRESET_CENTER)
	page.size = Vector2(980,560)
	page.position = (size - page.size) * .5
	page.draw.connect(_draw_page)
	medal_aura.attach(page,Vector2(77,56),112)
	tape_scroll.get_v_scroll_bar().changed.connect(_scroll_state)
	tape_scroll.get_v_scroll_bar().value_changed.connect(func(_value): _scroll_state())
	tape_scroll.scroll_deadzone = 8
	tape_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(tape_scroll)
	tapes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tapes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tapes.alignment = FlowContainer.ALIGNMENT_END
	tapes.add_theme_constant_override("h_separation",16)
	tapes.add_theme_constant_override("v_separation",2)
	tape_scroll.add_child(tapes)
	_action(detail,"带回",804,132,_toggle_entries)
	detail.position.y = 52
	_action(previous,"上一页",640,140,_turn.bind(-1))
	_action(following,"下一页",796,140,_turn.bind(1))
	_action(bound_button,"紧缚奖励",350,216,_toggle_entries.bind(true))
	_action(map, "查看地图", 44, 136, _open_map)
	_action(retry, "重试保存", 196, 140, _save)
	_action(restart, "再来一局" if OS.has_feature("mobile") else tr("再来一局　") + tr(Keys.label(&"restart")), 582, 166, _leave.bind(true))
	_action(home, "返回住宅", 766, 170, _leave.bind(false))
	restart.clip_text = true
	restart.tooltip_text = restart.text
	hide()

func _action(button: Button, title: String, x: float, width: float, callback: Callable) -> void:
	page.add_child(button)
	button.text = title
	Night.action(button,button == home,6)
	button.add_theme_font_size_override("font_size",17)
	button.position = Vector2(x,478)
	button.size = Vector2(width,48)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	Device.bind_menu_accept(button)

func _open_map() -> void:
	_clear_exit()
	_finish_gain()
	map_requested.emit()

func _clear_exit() -> void:
	if pending_exit < 0: return
	pending_exit = -1
	error = "进度保存失败，请重试。"
	retry.grab_focus()
	page.queue_redraw()

func present_return(trip: Dictionary) -> void:
	at_home = true
	home.text = tr("关闭")
	exit_line = tr("空间背包遗失 %d 格物品") % trip.cargo.lost_pockets if trip.cargo.lost_pockets else "魔法阵撤离"
	present(trip.profile,trip.cargo,trip.alert,trip.boxes,trip.debug,trip.seconds,trip.initial,trip.hard,trip.terms,trip.get("term_revision",0)==0)

func _leave(again: bool) -> void:
	if retry.visible and pending_exit != int(again):
		pending_exit = int(again)
		error = tr("奖励未保存，再选「%s」将放弃奖励。") % (tr("再来一局") if again else tr(home.text))
		retry.grab_focus()
		page.queue_redraw()
		return
	pending_exit = -1
	_check_quote()
	var tree := get_tree()
	if at_home:
		hide()
		queue_free()
		tree.paused = false
		return
	var draft := {}
	# Fixed openings and debug previews must not overwrite the player's choices.
	if again and not preview and not progress.opening_locked():
		draft = {"selected":Terms.for_new_run(summary.terms,summary.term_revision==0),"alert":summary.initial,"hardcore":summary.hard}
	var trip := [] if preview else Passage.Journey.RETURN
	if await Passage.change(tree,Passage.HOME,trip) != OK:
		error = "场景加载失败，请重试。"
		page.queue_redraw()
		return
	if again: tree.set_meta(Passage.REPLAY,draft)
	tree.paused = false

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not page.visible: return
	var mouse := event as InputEventMouseButton
	var back: bool = event.is_action_pressed("ui_cancel") or (mouse and mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT)
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B: back = true
	if expanded:
		if mouse and mouse.pressed and scroll_motion and tape_scroll.get_global_rect().has_point(mouse.position):
			scroll_motion.kill()
		if back: _toggle_entries()
		elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			_turn(-1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
		elif event.is_action_pressed("ui_page_up"): _turn(-1)
		elif event.is_action_pressed("ui_page_down"): _turn(1)
		elif event is InputEventKey and event.pressed and event.keycode in [KEY_HOME,KEY_END]:
			if scroll_motion: scroll_motion.kill()
			tape_scroll.scroll_vertical = 0 if event.keycode == KEY_HOME else _limit()
		elif not (event is InputEventKey and Keys.matches(event,&"restart")): return
		get_viewport().set_input_as_handled()
		return
	if at_home and back and pending_exit < 0:
		get_viewport().set_input_as_handled()
		_leave(false)
		return
	if back and pending_exit >= 0:
		_clear_exit()
		get_viewport().set_input_as_handled()
		return
	var summary := Rect2(page.global_position + Vector2(0,112),Vector2(980,336))
	var skip: bool = mouse and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT and summary.has_point(mouse.position)
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE and not Keys.matches(event,&"restart"):
		skip = true
	if settled < 1.0 and skip:
		_finish_gain()
		get_viewport().set_input_as_handled()
		return
	if not at_home and event is InputEventKey and event.pressed and not event.echo and Keys.matches(event, &"restart"):
		get_viewport().set_input_as_handled()
		_leave(true)

func _text(x: float, y: float, words: String, points: int, ink: Color, width := -1.0, heading := false, limit := -1.0) -> void:
	var align := HORIZONTAL_ALIGNMENT_RIGHT if width > 0 else HORIZONTAL_ALIGNMENT_LEFT
	var font := Style.Display if heading else Body
	var caption := tr(words)
	var available := maxf(width,limit)
	if available > 0:
		var measured := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
		if measured > available: points = floori(points * available / measured)
	page.draw_string(font,Vector2(x,y),caption,align,width,points,ink)

# Mask only the current row, leaving buttons and save errors interactive throughout.
func _stage(rect: Rect2, start: float, color: Color, clock: float) -> void:
	var t := smoothstep(start,start+.31,clock)
	if t >= 1.0: return
	page.draw_rect(rect,Color(Style.Inset,1.0-t))
	if t <= 0.0: return
	var strength := sin(t*PI)
	var sweep := Rect2(rect.position,Vector2(rect.size.x*t,rect.size.y))
	Night.wash(page,sweep,Color(color,0),Color(color,.16*strength))
	var tip := Vector2(sweep.end.x,sweep.get_center().y)
	page.draw_line(tip-Vector2(0,10),tip+Vector2(0,10),Color(color,strength*.66),1.5,true)
	Style.spark(page,tip,5*strength,Color(color,strength))

func _draw_page() -> void:
	page.draw_style_box(Style.box(Style.Inset, Style.Edge, 0,0,8), Rect2(Vector2.ZERO,page.size))
	page.draw_rect(Rect2(1,1,978,110),Style.Plate)
	page.draw_line(Vector2(0,111),Vector2(980,111),Style.Edge)
	var crest := Vector2(77,56)
	if new_medal:
		_text(352,42,medal_message,19,Style.Gold,-1,false,335)
	else:
		page.draw_circle(crest,33,Style.Gold,false,1.5,true)
		page.draw_arc(crest,39,.22,PI-.22,48,Style.Gold,1,true)
		page.draw_arc(crest,39,PI+.22,TAU-.22,48,Style.Gold,1,true)
		Style.draw_key(page,crest+Vector2(-10,8),10,-.65,Style.Gold)
		for side in [-1,1]: Style.spark(page,crest+Vector2(39*side,0),6,Style.Gold)
	_text(141,62 if exit_line else 71,"撤离成功",40,Style.Gold,-1,true,200)
	if exit_line: _text(143,92,exit_line,16,Style.Paper,-1,false,201)
	_text(450,42 if tape_scroll.visible else 64,tr("已打开 %d 个箱柜") % searched,19,Style.Quiet,486)
	if expanded:
		var count := tapes.get_child_count()-item_rows if showing_bonus else item_rows
		_text(352,84,"紧缚奖励" if showing_bonus else tr("带回物品　%d") % count,22,Style.Paper)
		var y := tape_scroll.scroll_vertical
		var last := mini(count,ceili((y+tape_scroll.size.y)/float(EntryHeight)))
		_text(44,509,"%d – %d  /  %d" % [1+floori(y/float(EntryHeight)),last,count],18,Style.Quiet)
		return
	_text(44,166,"带回资料",26,Style.Paper,-1,true,200)
	_text(250,164,tr("%d 份") % cargo.count,22,Style.Mint,181)
	_stage(Rect2(36,123,404,56),.14,Style.Mint,tally)
	for i in 3:
		var y := 209 + i * 40
		var tone: Color = Style.QualityInk[i+1]
		page.draw_texture_rect(Papers[i], Rect2(44,y-22,26,26),false)
		_text(81,y,tr("%s资料") % tr(Progress.Inventory.Item.RARITY_NAMES[i+1]),19,tone,-1,false,116)
		_text(202,y,"× %d" % cargo.tiers[i],19,Style.Quiet)
		var value := tr("%d 点经验") % (cargo.tiers[i]*(i+1))
		if target == Progress.LIMIT:
			value = tr("+%d 魔法币") % (spare[i]*Progress.Pool.RATES[i]) if spare[i] else "—"
		_text(280,y,value,19,Style.Gold if spare[i] else Style.Paper,151)
		_stage(Rect2(36,y-29,404,40),.38+i*.22,tone,tally)
	page.draw_line(Vector2(44,309),Vector2(431,309),Style.Edge)
	_text(44,342,"撤离奖励",19,Style.Paper)
	_text(280,342,"已满级" if before == Progress.LIMIT else tr("%d 点经验") % Progress.ESCAPE_XP,19,Style.Paper,151)
	_stage(Rect2(36,301,404,53),1.06,Style.Paper,tally)
	var rank := Alert.tier_for(alert)
	_text(44,379,"%s　%d" % [tr(Alert.NAMES[rank]),alert],19,Tones[rank])
	if alert_bonus: _text(189,379,tr("+%d 魔法币") % alert_bonus,19,Style.Gold,-1,false,109)
	if before < Progress.LIMIT: _text(300,379,tr("经验 +%d%%") % alert,18,Tones[rank],131)
	_stage(Rect2(36,354,404,39),1.27,Tones[rank],tally)
	var replay := not preview and target - before < cargo.earned(alert) and target < Progress.LIMIT
	_text(44,428,"补发经验" if replay else "本局经验",20,Style.Paper)
	_text(213,428,"+%s" % Progress.format_credit(target - before),32,Style.Gold,218)
	_stage(Rect2(36,393,404,51),1.52,Style.Gold,tally)
	page.draw_line(Vector2(477,148),Vector2(477,429),Style.Edge)
	_draw_reward()
	_stage(Rect2(515,121,432,279),1.61,Style.Highlight,tally)
	_stage(Rect2(515,400,432,68),0,Style.Gold,settled*.34)
	if not error.is_empty(): _text(44,461,error,16,Color("#ffac94"),-1,false,390)

func _draw_reward() -> void:
	var old := Progress.level_at(before)
	var level := Progress.level_at(shown_xp)
	var full := level == Progress.MAX_LEVEL
	_text(525,166,"角色等级",26,Style.Paper,-1,true,166)
	if preview: _text(693,164,"调试预览 · 不保存",17,Style.Quiet,243)
	elif level > old and saved: _text(734,164,tr("天赋点 +%d") % (level-old),22,Style.Mint,202)
	elif Progress.Session.current:
		_text(693,164,Progress.active_name(),17,Style.Quiet,243)
	elif progress.slot != 0:
		var profile_label: String = tr("预设局 · 独立进度") if progress.slot == 1 else tr("槽位 %d · 独立进度") % progress.slot
		_text(693,164,profile_label,17,Style.Quiet,243)
	if level > old:
		_text(527,252,str(old),52,Style.Quiet)
		page.draw_line(Vector2(620,234),Vector2(689,234),Style.Edge,2)
		page.draw_polyline(PackedVector2Array([Vector2(676,225),Vector2(689,234),Vector2(676,243)]),Style.Highlight,2,true)
		_text(718,253,str(level),62,Style.Gold)
		Style.spark(page,Vector2(811,215),9,Style.Gold)
	else:
		_text(527,253,str(level),62,Style.Gold)
	_text(525,312,"经验",18,Style.Quiet)
	_text(676,312,Progress.xp_label(shown_xp),19,Style.Paper,260)
	var left := shown_xp % Progress.PER_LEVEL
	var fill := 1.0 if full else float(left) / Progress.PER_LEVEL
	page.draw_rect(Rect2(525,330,409,11),Style.Edge)
	page.draw_rect(Rect2(525,330,409*fill,11),Style.Gold if full else Style.Mint)
	if level == old and shown_xp > before:
		var base := float(before % Progress.PER_LEVEL) / Progress.PER_LEVEL
		page.draw_rect(Rect2(525,330,409*base,11),Color("#548698"))
	if tally >= TallyTime and shown_xp < target:
		Style.spark(page,Vector2(525+409*fill,335),9,Style.Paper)
	if light > 0:
		var c := Vector2(811,215)
		for i in 8:
			var ray := Vector2.from_angle(i*TAU/8)
			page.draw_line(c+ray*(26-16*light),c+ray*(33-15*light),Color(Style.Gold,light),2,true)
		page.draw_rect(Rect2(525,330-5*light,409,11+10*light),Color(Style.Gold,.23*light))
	for i in range(1,10): page.draw_rect(Rect2(525+roundi(i*40.9),330,2,11),Style.Inset)
	_text(525,386,"天赋点上限",19,Style.Paper,-1,false,186)
	var points := str(Progress.capacity(shown_xp))
	if level > old: points = "%d  →  %s" % [Progress.capacity(before),points]
	_text(716,386,points,22,Style.Mint,220)
	if shown_xp != target: return
	var gross: int = summary.gross_coins
	if gross > 0 and (preview or saved):
		var label := tr("奖励折算")
		if cargo.custody_count:
			label = tr("收押 %d 次 ×%.1f") % [cargo.custody_count,Progress.custody_percent(cargo.custody_count)/100.0]
		_text(525,457,label,16,Style.Quiet,-1,false,133)
		_text(660,457,Progress.income_formula(summary),17,Style.Gold,276)
	if preview:
		_text(525,426,"预计获得魔法币",19,Style.Paper)
		_text(715,426,"+%d" % coins,22,Style.Gold,221)
		return
	if not saved: return
	if full or gross:
		_text(525,426,"魔法币余额",19,Style.Paper)
		_text(715,426,"%d  ( +%d )" % [progress.archive.coins,coins],22,Style.Gold,221)
	elif level <= old:
		_text(525,426,tr("还差 %s 点经验升级") % Progress.format_credit(Progress.PER_LEVEL - left),18,Style.Quiet,-1,false,410)
