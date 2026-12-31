extends Control

const Keys := preload("res://factory/key_bindings.gd")

const Actor := preload("res://player/player.gd")
const Binding := Actor.Body.Binding
const Kind := Binding.Kind
const Playfield := preload("res://factory/playfield.gd")
const Style := preload("res://factory/interface_finish.gd")
const Gear := preload("res://factory/gear_marks.gd")
const Command := preload("res://factory/command_face.gd")
const Face := preload("res://factory/art/fonts/body.otf")
const Handle := preload("res://factory/art/brass_handle.webp")
const ActionSymbols := {&"stand": &"stand", &"sit": &"sit", &"lie": &"lie", &"unlock": &"unlock"}
const Width := 342.0
const ToggleSize := 32.0
const Header := 38.0
const TabHeight := 44.0
const Track := Rect2(46,Header+TabHeight,Width-92,42)
enum Topic { ALL, ITEMS, GEAR, MAGIC, ALERT }
const TopicNames := ["全部","物品","装备","施法","警报"]
const Arrival := 0.34
const LiveRows := 2
const ReviewRows := 8
const Capacity := 60
const Linger := 7.0
const Fade := 1.3
const Ink := Color("#101426")
const Blue := Color("#b7d9ff")
const Lilac := Color("#d5c4ff")
const Amber := Color("#ffcf90")
const Coral := Color("#ffaba0")

const TopicColors := [Style.Paper,Blue,Style.Mint,Lilac,Coral]

class Entry:
	var stamp := ""
	var topics := 1
	var words: String
	var cue: StringName
	var count := 1
	var layout := TextParagraph.new()
	var height := 0.0
	var ink_width := 0.0
	var icon: Texture2D
	var brief := ""
	var brief_width := 0.0
	var count_width := 0.0
	var locked := false

	func _init(text: String, kind: StringName, label := "", mark: Texture2D = null, lock_mark := false) -> void:
		words = text
		cue = kind
		brief = label
		icon = mark
		locked = lock_mark
		typeset()

	func short_text() -> String:
		return brief if count == 1 else "%s ×%d" % [brief,count]

	func typeset() -> void:
		layout.clear()
		layout.width = Width - 44.0
		layout.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		layout.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		layout.add_string(words if count == 1 else "%s  ×%d" % [words, count], Face, 17)
		height = maxf(32.0, ceilf(layout.get_size().y) + 8.0)
		ink_width = 0.0
		for i in layout.get_line_count():
			ink_width = maxf(ink_width, layout.get_line_width(i))
		if icon:
			if count>1: count_width = ceilf(Face.get_string_size("×%d" % count,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x)
			brief_width = ceilf(Face.get_string_size(short_text(),HORIZONTAL_ALIGNMENT_LEFT,-1,17).x)

	func compact() -> bool:
		# Preserve the full wrapped message when an item name or repeat count is long.
		return icon != null and brief_width > 0 and brief_width <= Width - 72

	func row_height(review: bool) -> float:
		return 32.0 if not review and compact() else height

var entries: Array[Entry] = []
var run_clock: Label
var review: Array[Entry] = entries
var tabs: Array[Button] = []
var topic := Topic.ALL
var _positions := {}
var _context_from := -1
var _focus_entry: Entry
var _pressed_entry: Entry
var _hover_entry: Entry
var _return := Button.new()
var _bookmark := Button.new()
var _swipe := 0.0
var unread := 0
var last_unread := {}
var underline := 0.0
var tab_slide: Tween
var seek_bias := 0.0
var pending: Entry
var expanded := false
var offset := 0
var unseen := 0
var latest := Button.new()
var older := Button.new()
var newer := Button.new()
var close := Button.new()
var seeking := false
var reveal: Tween
var page_flash := 0.0
var page_tween: Tween
var dragging := false
var drag_y := 0.0
var drag_start := Vector2.ZERO
var drag_axis := Vector2.ZERO
var age := 0.0
var live_count := 0
var outgoing: Entry
var travel := 0.0
var last_arrival := Arrival
var hold_progress: Callable
var toggle := Button.new()
var list := Control.new()
var play_inset := 0.0:
	set(value):
		play_inset = value
		_place()
var _trial_top := 0.0
var _trial_dock: Control
var map_header: Control
var sidebar_tab: Control
var contents: Control

func _ready() -> void:
	name = "EventLog"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(list)
	list.clip_contents = true
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.draw.connect(_paint)
	list.gui_input.connect(_drag_history)
	list.mouse_exited.connect(_hover_row.bind(null))
	for button in [_return,_bookmark]:
		list.add_child(button)
		button.flat = true
		button.size = Vector2(94,Header-2)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", Face)
		button.add_theme_font_size_override("font_size",16)
		button.add_theme_color_override("font_color",Style.Gold)
		button.hide()
	_return.pressed.connect(_back)
	_bookmark.position.x = 100
	_bookmark.tooltip_text = "定位选中记录"
	_bookmark.pressed.connect(func(): _scroll_to(_offset_for(_focus_entry)))
	list.add_child(latest)
	latest.flat = true
	latest.position = Vector2(Width - 136, 0)
	latest.size = Vector2(94, Header - 3)
	latest.focus_mode = Control.FOCUS_NONE
	latest.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	latest.accessibility_name = "回到最新记录"
	latest.add_theme_font_override("font", Face)
	latest.add_theme_font_size_override("font_size", 16)
	latest.add_theme_color_override("font_color", Blue)
	latest.pressed.connect(_scroll_to.bind(0))
	latest.hide()
	_nav_button(close, Vector2(Width-42,0), "收起", _review, 0)
	_nav_button(older, Vector2(0,Track.position.y), "上一页", _page_by.bind(1), -1)
	_nav_button(newer, Vector2(Width-42,Track.position.y), "下一页", _page_by.bind(-1), 1)
	for i in TopicNames.size():
		var tab := Button.new()
		tabs.append(tab)
		list.add_child(tab)
		tab.flat = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.accessibility_name = TopicNames[i]
		tab.position = Vector2(1+68*i,Header)
		tab.size = Vector2(68,TabHeight)
		tab.pressed.connect(_select_topic.bind(i))
		tab.draw.connect(_draw_tab.bind(tab,i))
		tab.hide()
	list.hide()
	add_child(toggle)
	toggle.flat = true
	toggle.size = Vector2.ONE * ToggleSize
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_key_hint()
	get_node("/root/KeyboardBindings").changed.connect(_key_hint)
	toggle.accessibility_name = "事件记录"
	toggle.draw.connect(_clock)
	toggle.pressed.connect(_review)
	toggle.hide()
	resized.connect(_place)
	set_process(false)
	_place()

func _nav_button(button: Button, at: Vector2, label: String, callback: Callable, direction: int) -> void:
	list.add_child(button)
	button.position = at
	button.size = Vector2(42,Header if not direction else Track.size.y)
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.accessibility_name = label
	button.tooltip_text = label
	button.pressed.connect(callback)
	button.draw.connect(func():
		var c := button.size * .5
		var tone := Style.Edge if button.disabled else (Style.Gold if button.is_hovered() else Blue)
		if direction:
			button.draw_polyline(PackedVector2Array([c+Vector2(-4*direction,-7),c+Vector2(3*direction,0),c+Vector2(-4*direction,7)]),tone,2,true)
		else:
			for d in [-6,6]: button.draw_line(c-Vector2(6,d),c+Vector2(6,d),tone,2,true)
	)
	button.hide()

func _draw_tab(tab: Button, index: int) -> void:
	var color: Color = TopicColors[index]
	if topic==index:
		tab.draw_rect(Rect2(1,2,66,TabHeight-6),Color(color,.12))
	tab.draw_string(Face,Vector2(0,27),tr(TopicNames[index]),HORIZONTAL_ALIGNMENT_CENTER,68,17,color if topic==index or tab.is_hovered() else Style.Print)
	if unread & (1<<index):
		tab.draw_circle(Vector2(57,10),3,color,true,-1,true)

func _row_at(at: Vector2) -> Entry:
	var y := _header_height()
	if at.y<y or at.x<0 or at.x>=Width: return null
	for row in _page():
		y += row.height
		if at.y<y: return row
	return null

func _hover_row(row: Entry) -> void:
	if row==_hover_entry: return
	_hover_entry = row
	list.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if row else Control.CURSOR_ARROW
	list.queue_redraw()

func _back() -> void:
	if _context_from>=0: _select_topic(_context_from)
	else: _review()

func _inspect(row: Entry) -> void:
	if topic!=Topic.ALL:
		_select_topic(Topic.ALL,row)
	else:
		_focus_entry = null if row==_focus_entry else row
		_refresh()

func _offset_for(row: Entry) -> int:
	return clampi(review.size()-1-review.find(row)-ReviewRows/2,0,maxi(0,review.size()-ReviewRows))

func _select_topic(index: int, context: Entry = null) -> void:
	if index==topic:
		_scroll_to(0)
		return
	# The temporary all-events view leaves the user's own All bookmark intact.
	if _context_from<0:
		if offset:
			_positions[topic] = [review[-1-offset],review[-1-unseen]]
		else:
			_positions.erase(topic)
	_context_from = topic if context else -1
	_focus_entry = context
	_return.visible = context!=null
	if context:
		_return.text = "‹ " + tr(TopicNames[topic])
		_return.accessibility_name = "返回" + TopicNames[topic]
	topic = index
	review = entries if index==Topic.ALL else entries.filter(func(row: Entry): return row.topics & (1<<index))
	if index==Topic.ALL and not context:
		last_unread.clear()
		unread = 0
	else:
		last_unread.erase(index)
		unread &= ~(1<<index)
	offset = 0
	unseen = 0
	var limit := maxi(0,review.size()-ReviewRows)
	if context:
		offset = _offset_for(context)
	elif limit and _positions.has(index):
		var saved: Array = _positions[index]
		offset = mini(limit,review.size()-1-review.find(saved[0]))
		unseen = mini(offset,review.size()-1-review.find(saved[1]))
	_hover_row(null)
	_pressed_entry = null
	dragging = false
	_swipe = 0
	seeking = false
	if page_tween: page_tween.kill()
	page_flash = 0
	if tab_slide: tab_slide.kill()
	tab_slide = list.create_tween()
	tab_slide.tween_method(func(x: float):
		underline = x
		list.queue_redraw(),underline,float(index),.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for tab in tabs: tab.queue_redraw()
	_refresh()

func _page_by(direction: int) -> void:
	_scroll_to(offset + direction * (ReviewRows - 1))

func _header_height() -> float:
	return Track.end.y if review.size() > ReviewRows else Header+TabHeight

func _seek(x: float) -> void:
	var unit := Track.size.x/review.size()
	var center := (x-Track.position.x)/unit-seek_bias
	_scroll_to(roundi(review.size()-ReviewRows*.5-center))

const EquipmentEvents := {
	&"equipped": ["戴上了%s", &"equip"],
	&"restored": ["补回了%s", &"equip"],
	&"locked": ["给%s上了锁", &"equip"],
	&"unlocked": ["打开了%s的锁", &"unlock"],
	&"unlocked_removed": ["%s解锁后自动脱落", &"unequip"],
	&"untied": ["解开了%s", &"unequip"],
	&"detached": ["%s随之脱落", &"unequip"],
	&"removed": ["取下了%s", &"unequip"],
	&"escaped": ["挣脱了%s", &"unequip"],
	&"slipped": ["从%s中滑脱", &"unequip"],
	&"severed": ["切断了%s", &"unequip"],
	&"cut": ["切割了%s", &"tool"],
	&"oiled": ["给%s涂了润滑油", &"tool"],
}

# 穿戴提示的用语，没列的种类用默认句；NAME_HAS_SITE 里的名字自带部位，不再加部位前缀。
const PUT_ON := {
	Kind.LATEX_SUIT: "穿上了%s",
	Kind.LATEX_SUIT_II: "穿上了%s",
	Kind.HIGH_HEELS: "穿上了%s",
	Kind.ARMBINDER: "套上了%s",
	Kind.REINFORCED_ARMBINDER: "套上了%s",
	Kind.PRAYER_ARMBINDER: "套上了%s",
	Kind.PRAYER_BAG: "套上了%s",
	Kind.ROPE: "绑上了%s",
	Kind.FINE_ROPE: "绑上了%s",
	Kind.UPPER_ROPE: "绑上了%s",
	Kind.CROTCH_ROPE: "绑上了%s",
	Kind.BELT: "系上了%s",
	Kind.FINE_BELT: "系上了%s",
	Kind.CROTCH_BELT: "系上了%s",
	Kind.CHASTITY_BELT: "系上了%s",
	Kind.SHOULDER_STRAP: "系上了%s",
	Kind.REINFORCEMENT_BELT: "系上了%s",
	Kind.VIBRATION_EGG: "放入了%s",
}
const NAME_HAS_SITE := {Kind.LATEX_SUIT: true, Kind.SHOULDER_STRAP: true, Kind.REINFORCEMENT_BELT: true}

func _equipment_notice(point: StringName, item: Binding, event: StringName, names: Dictionary) -> void:
	# The hook's action report includes both the pull and the final state of the garment.
	if event == &"unzipped": return
	if event == &"punctured":
		record("拘束衣漏气，已可挣扎", &"tool", "拘束衣漏气", Gear.texture(Gear.Mark.HARNESS), false)
		return
	var details: Array = EquipmentEvents[event]
	var site: String = names.get(point, "")
	var target := item.target_name(point, site)
	var template: String = details[0]
	if item.kind == Kind.LATEX_SUIT and event in [&"locked", &"unlocked"]:
		target = Binding.zipper_label(point)
	elif item.upper_rope and point == &"":
		target = tr("上身绳缚（%s）") % tr(item.display_name)
	elif event == &"detached" and item.is_chest_rope:
		template = "%s随大臂绳一起脱落"
	if event == &"equipped":
		if item.kind == Kind.TAPE_SEPARATE:
			record("双手分别缠上了胶带", &"equip", "双手分别缠上胶带", Gear.texture(Gear.Mark.TAPE), item.has_lock)
			return
		if item.kind == Kind.TAPE_TOGETHER:
			record("双手被胶带缠在一起", &"equip", "双手缠在一起", Gear.texture(Gear.Mark.TAPE), item.has_lock)
			return
		template = PUT_ON.get(item.kind, template)
	elif event == &"removed" and (item.trait_of("full_suit") or item.kind == Kind.HIGH_HEELS):
		template = "脱下了%s"
	var words := tr(template) % tr(target)
	if event == &"equipped" and item.has_lock: words = tr("%s并上锁") % words
	if not site.is_empty() and not item.gear and not item.upper_rope and not item.trait_of("tape") and not item.is_chest_rope and not item.trait_of("sleeve") \
			and not NAME_HAS_SITE.get(item.kind, false):
		words = "%s · %s" % [tr(site), words]
	# Keep the full sentence in history. Only the live strip uses a compact site and state.
	if not site.is_empty() and event in [&"equipped",&"locked",&"unlocked",&"untied",&"removed",&"escaped",&"slipped",&"severed",&"unlocked_removed"]:
		var locked := event == &"locked" or (event == &"equipped" and item.has_lock)
		record(words, details[1], tr(site), Gear.texture(Gear.ByKind[item.kind]), locked,Topic.GEAR)
	else:
		var label := words
		if not site.is_empty():
			match event:
				&"cut": label = tr(site) + tr(" · 已切割")
				&"oiled": label = tr(site) + tr(" · 已涂油")
				&"detached": label = tr(site) + tr(" · 已脱落")
				&"restored": label = tr(site) + tr(" · 已补回")
		var locked := event in [&"equipped", &"restored"] and item.has_lock
		record(words, details[1], label, Gear.texture(Gear.ByKind[item.kind]), locked)

func _action(words: String, cue: StringName, actor: Actor) -> void:
	var subject := actor.action_subject
	var brief := actor.action_brief
	var icon: Texture2D
	if subject is Actor.Item:
		icon = Style.stack_face(subject).icon
	elif subject is Actor.Spell:
		icon = Command.spell_texture(subject)
	elif subject is Binding:
		icon = Gear.texture(Gear.ByKind[subject.kind])
	elif subject is Texture2D:
		icon = subject
	elif ActionSymbols.has(cue):
		icon = Command.symbol_texture(ActionSymbols[cue])
	elif cue in [&"grip", &"release"]:
		icon = Handle
	record(words, cue, brief if not brief.is_empty() else words, icon, false, _subject_topic(subject))

func spell_blocked(spell: Actor.Spell, reason: String) -> void:
	record("%s · %s" % [tr(spell.resource_name), tr(reason)], &"blocked", reason, Command.spell_texture(spell),false,Topic.MAGIC)

func spell_result(spell: Actor.Spell, result: int, _method: int) -> void:
	var reason: String
	match result:
		Actor.Spell.Result.SUCCESS:
			# Perception reports the scan result in place of a second success line.
			if spell.effect != Actor.Spell.Effect.PERCEPTION:
				record(tr("施放了%s") % tr(spell.resource_name), &"spell", tr(spell.resource_name), Command.spell_texture(spell))
			return
		Actor.Spell.Result.FAILED: reason = "施法失败"
		Actor.Spell.Result.NO_MANA: reason = "魔力不足"
		Actor.Spell.Result.NO_METHOD: reason = tr("无法用%s施法") % tr(spell.required_parts_text())
		Actor.Spell.Result.NO_TARGET:
			match spell.effect:
				Actor.Spell.Effect.UNLOCK: reason = "没有可开的锁"
				Actor.Spell.Effect.DECOY, Actor.Spell.Effect.TELEPORT, Actor.Spell.Effect.BLINK: reason = "没有合适的落点"
				_: reason = "没有可用目标"
		Actor.Spell.Result.INTERRUPTED: reason = "施法中断"
		_: return
	spell_blocked(spell, reason)

func _physical(cue: Actor.PhysicalCue) -> void:
	match cue:
		Actor.PhysicalCue.FELL: record("摔倒了", &"blocked")
		Actor.PhysicalCue.STEADIED: record("稳住了身体", &"info")

func bind(actor: Actor, speech: Control, progress: Callable, names: Dictionary, clock: Label) -> void:
	run_clock = clock
	hold_progress = progress
	actor.action_reported.connect(_action.bind(actor))
	actor.spell_cast.connect(spell_result)
	actor.physical_reaction.connect(_physical)
	actor.body.binding_notice.connect(_equipment_notice.bind(names))
	actor.stamina_depleted.connect(func(): record("体力耗尽", &"exhausted"))
	actor.fall_item_dropped.connect(func(item: Actor.Item): record(tr("摔落了%s") % item.inventory_label(), &"discard", tr("摔落 %s") % item.inventory_label(), Style.stack_face(item).icon))
	speech.visibility_changed.connect(func(): visible = speech.visible)
	visible = speech.visible
	hidden.connect(func():
		if expanded: _review())

func attach(header: Control, inventory: Control, tab: Control) -> void:
	map_header = header
	sidebar_tab = tab
	tab.item_rect_changed.connect(_place)
	contents = inventory
	map_header.item_rect_changed.connect(_place)
	if contents:
		contents.item_rect_changed.connect(_place)
		contents.visibility_changed.connect(_place)
	_place()

# Only transfer the live rows. History, radio and shortcuts belong to the HUD.
func show_over_trial(panel: Control, top: float, dock: Control = null) -> void:
	if expanded: _review()
	list.reparent(panel, false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_trial_top = top
	_trial_dock = dock
	if dock:
		dock.item_rect_changed.connect(_place)
		list.resized.connect(_place)
	_place()

func restore_from_trial(panel: Control) -> void:
	if list.get_parent() != panel: return
	if _trial_dock:
		_trial_dock.item_rect_changed.disconnect(_place)
		list.resized.disconnect(_place)
		_trial_dock = null
	list.reparent(self, false)
	process_mode = Node.PROCESS_MODE_INHERIT
	list.scale = Vector2.ONE
	_place()

func _place() -> void:
	if list.get_parent() != self:
		if _trial_dock:
			# The collapsed equipment rail leaves only the portrait beside the trial.
			var field := _trial_dock.size.x
			var right := size.x if size.x - field >= Width + 24 else field
			var y := size.y - list.size.y - 16 if right == size.x else _trial_top
			list.scale = Vector2.ONE
			list.position = Vector2(right - Width - 18,y).round()
			return
		# Keep clear of the central board and the exit button on narrow screens.
		var factor := clampf((size.x * 0.5 - 454.0) / Width, 0.72, 1.0)
		list.scale = Vector2.ONE * factor
		list.position = Vector2(size.x - Width * factor - 14.0, _trial_top).round()
		return
	var right := Playfield.rect(size).end.x - 12.0
	var top := 10.0
	if map_header:
		right = map_header.get_rect().end.x
		top = map_header.get_rect().get_center().y - toggle.size.y * 0.5
	toggle.position = Vector2(right - toggle.size.x, top).round()
	if sidebar_tab and not expanded: right = sidebar_tab.position.x-8.0
	top = (map_header.get_rect().end.y if map_header else toggle.get_rect().end.y) + 6.0
	if play_inset == 0.0 and contents and contents.visible:
		top = maxf(top, contents.position.y + contents.size.y + 7.0)
	var y := top + play_inset
	var factor := 1.0
	if expanded:
		var bottom := size.y - 8
		if contents and contents.visible and y+list.size.y>bottom and right>=Width*2+36:
			right -= contents.size.x+10
			y = toggle.get_rect().end.y+6
		var top_limit := toggle.get_rect().end.y+6
		if list.size.y>bottom-top_limit:
			factor = clampf((bottom-top_limit)/list.size.y,.1,1.0)
		y = clampf(y,top_limit,maxf(top_limit,bottom-list.size.y))
	list.scale = Vector2.ONE*factor
	list.position = Vector2(right - Width*factor, y).round()

func attempt(words: String) -> void:
	pending = null if words.is_empty() else Entry.new(words, &"pending")
	if pending:
		travel = 0.0
	_refresh()

func _set_unread(mask: int) -> void:
	if mask==unread: return
	unread = mask
	for tab in tabs: tab.queue_redraw()

func _subject_topic(subject: Variant) -> int:
	if subject is Actor.Spell: return Topic.MAGIC
	if subject is Actor.Item: return Topic.ITEMS
	if subject is Binding: return Topic.GEAR
	return Topic.ALL

func _topics(cue: StringName, subject: int) -> int:
	var mask := 1 | (1<<subject)
	match cue:
		&"take", &"take_foot", &"retrieve", &"discard", &"card": mask |= 1<<Topic.ITEMS
		&"equip", &"unequip", &"tool": mask |= 1<<Topic.GEAR
		&"spell": mask |= 1<<Topic.MAGIC
		&"enemy", &"exhausted", &"blocked": mask |= 1<<Topic.ALERT
	return mask

func record(words: String, cue: StringName, brief := "", icon: Texture2D = null, locked := false, subject := Topic.ALL) -> void:
	if words.is_empty() or cue in [&"walk", &"scoot", &"hop"]: return
	words = tr(words)
	brief = tr(brief)
	var topics := _topics(cue,subject)
	var matches := (topics & (1<<topic))!=0
	var previous: Entry = entries.back() if not entries.is_empty() else null
	if live_count > 0 and previous and previous.words == words and previous.cue == cue and age < 2.0 \
			and previous.icon == icon and previous.brief == brief and previous.locked == locked and previous.topics==topics:
		previous.count += 1
		previous.stamp = run_clock.text if run_clock else ""
		previous.typeset()
	else:
		if not expanded and not pending and live_count == LiveRows:
			outgoing = entries[entries.size() - LiveRows]
			travel = outgoing.row_height(false)
		live_count = mini(live_count + 1, LiveRows)
		var row := Entry.new(words, cue, brief, icon, locked)
		row.topics = topics
		row.stamp = run_clock.text if run_clock else ""
		entries.append(row)
		if topic!=Topic.ALL and matches: review.append(row)
		if entries.size() > Capacity:
			var expired: Entry = entries.pop_front()
			if expired==_focus_entry: _focus_entry = null
			if expired==_hover_entry: _hover_row(null)
			if topic!=Topic.ALL and expired.topics & (1<<topic): review.pop_front()
			for i in tabs.size():
				if last_unread.get(i)==expired:
					last_unread.erase(i)
					_set_unread(unread & ~(1<<i))
		# Keep the same records under the pointer while reading older events.
		if offset > 0:
			offset = mini(offset + int(matches), maxi(0,review.size()-ReviewRows))
			unseen = mini(offset, unseen + int(matches))
	if expanded and (not matches or _context_from>=0):
		for i in tabs.size():
			if topics & (1<<i): last_unread[i] = entries.back()
		_set_unread(unread | (topics & ~(1<<topic)))
	age = 0.0
	last_arrival = 0.0
	toggle.show()
	_refresh()

func _key_hint() -> void:
	toggle.tooltip_text = tr("事件记录") if OS.has_feature("mobile") else tr("事件记录  ") + Keys.label(&"history")

func _review() -> void:
	if entries.is_empty(): return
	expanded = not expanded
	_positions.clear()
	_context_from = -1
	_return.hide()
	_focus_entry = null
	_pressed_entry = null
	_hover_row(null)
	if tab_slide: tab_slide.kill()
	unread = 0
	last_unread.clear()
	topic = Topic.ALL
	underline = 0
	review = entries
	for tab in tabs:
		tab.visible = expanded
		tab.queue_redraw()
	last_arrival = Arrival
	list.mouse_filter = Control.MOUSE_FILTER_STOP if expanded else Control.MOUSE_FILTER_IGNORE
	dragging = false
	_swipe = 0
	seeking = false
	if page_tween: page_tween.kill()
	page_flash = 0.0
	if reveal: reveal.kill()
	list.self_modulate.a = 1.0
	if expanded:
		list.self_modulate.a = .48
		reveal = list.create_tween()
		reveal.tween_property(list,"self_modulate:a",1.0,.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	offset = 0
	unseen = 0
	travel = 0.0
	toggle.queue_redraw()
	_refresh()

func _scroll_to(target: int) -> void:
	var next := clampi(target, 0, maxi(0, review.size() - ReviewRows))
	if next == offset: return
	if not seeking and not dragging:
		if page_tween: page_tween.kill()
		page_flash = 1.0 if next > offset else -1.0
		page_tween = list.create_tween()
		page_tween.tween_method(_page_edge,page_flash,0.0,.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hover_row(null)
	offset = next
	unseen = mini(unseen, offset)
	_refresh()

func _page_edge(amount: float) -> void:
	page_flash = amount
	list.queue_redraw()

# Touch uses the project's emulated left mouse button. Keep partial row travel.
func _drag_history(event: InputEvent) -> void:
	if not expanded: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_entry = _row_at(event.position)
		elif dragging and not event.canceled and drag_axis==Vector2.ZERO and _pressed_entry and event.position.distance_squared_to(drag_start)<100 and _pressed_entry==_row_at(event.position):
			_inspect(_pressed_entry)
		if not event.pressed: _pressed_entry = null
		seeking = event.pressed and review.size() > ReviewRows and Track.has_point(event.position)
		if seeking:
			var center := review.size()-offset-ReviewRows*.5
			var dx: float = (event.position.x-Track.position.x)*review.size()/Track.size.x-center
			seek_bias = dx if absf(dx)<=ReviewRows*.5 else 0.0
			_seek(event.position.x)
		list.queue_redraw()
		if dragging and not event.pressed and not event.canceled and drag_axis==Vector2.RIGHT:
			var dx: float = event.position.x - drag_start.x
			if absf(dx)>=54:
				_select_topic(posmod(topic-int(signf(dx)),tabs.size()))
		_swipe = 0
		dragging = event.pressed and event.position.y >= _header_height()
		drag_axis = Vector2.ZERO
		drag_start = event.position
		drag_y = event.position.y
	elif seeking and event is InputEventMouseMotion:
		if review.size()>ReviewRows: _seek(event.position.x)
	elif dragging and event is InputEventMouseMotion:
		if drag_axis==Vector2.ZERO:
			var motion: Vector2 = (event.position-drag_start).abs()
			if motion.length_squared()<100: return
			_hover_row(null)
			drag_axis = Vector2.RIGHT if motion.x>motion.y*1.35 else Vector2.DOWN
		if drag_axis==Vector2.RIGHT:
			_swipe = clampf((event.position.x-drag_start.x)/54.0,-1,1)
			list.queue_redraw()
			return
		var dy: float = event.position.y - drag_y
		var target := offset
		while absf(dy) >= 1:
			var index := review.size() - target - (ReviewRows + 1 if dy > 0 else 0)
			if index < 0 or index >= review.size():
				drag_y = event.position.y
				break
			var step := review[index].height * signf(dy)
			if absf(dy) < absf(step): break
			target += 1 if dy > 0 else -1
			drag_y += step
			dy -= step
		_scroll_to(target)
	elif event is InputEventMouseMotion and event.device!=InputEvent.DEVICE_ID_EMULATION:
		_hover_row(_row_at(event.position))

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or entries.is_empty() or get_tree().paused: return
	var key := event as InputEventKey
	var wheel := event as InputEventMouseButton
	var step := 0
	if expanded and key and key.pressed and key.ctrl_pressed and key.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
		_select_topic(posmod(topic+(1 if key.keycode==KEY_PAGEDOWN else -1),tabs.size()))
	elif expanded and event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		_select_topic(posmod(topic+(1 if event.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1),tabs.size()))
	elif expanded and event.is_action_pressed("ui_cancel"):
		_back()
	elif key and key.pressed and not key.echo and not key.is_command_or_control_pressed() and not key.alt_pressed:
		if Keys.matches(key, &"history"):
			_review()
		elif expanded and key.keycode in [KEY_HOME, KEY_END]:
			_scroll_to(review.size() if key.keycode == KEY_HOME else 0)
		elif expanded and key.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			_page_by(1 if key.keycode == KEY_PAGEUP else -1)
		else: return
	elif wheel and wheel.pressed and list.get_parent() == self and list.visible and list.get_global_rect().has_point(wheel.position):
		if expanded and wheel.button_index == MOUSE_BUTTON_RIGHT:
			_back()
			get_viewport().set_input_as_handled()
			return
		if wheel.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: return
		if not expanded: _review()
		step = 1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if wheel.shift_pressed: step *= ReviewRows - 1
	else: return
	if step:
		_scroll_to(offset + step)
	get_viewport().set_input_as_handled()

func _refresh() -> void:
	_bookmark.visible = expanded and _focus_entry!=null
	if _bookmark.visible:
		_bookmark.text = _focus_entry.stamp if _focus_entry.stamp else "定位"
		_bookmark.accessibility_name = "定位选中记录 " + _bookmark.text
	close.visible = expanded
	older.visible = expanded and review.size() > ReviewRows
	newer.visible = older.visible
	older.disabled = offset >= review.size() - ReviewRows
	newer.disabled = offset == 0
	latest.visible = offset > 0
	if latest.visible: latest.text = tr("最新 ↓") if unseen == 0 else "+%d  ↓" % unseen
	list.visible = expanded or pending != null or live_count > 0
	set_process(live_count > 0 or pending != null)
	if not list.visible: return
	var h := _header_height() + 6.0 if expanded else 0.0
	for entry in _page(): h += entry.row_height(expanded)
	list.size = Vector2(Width, h+66 if expanded and review.is_empty() else h)
	_place()
	list.modulate.a = 1.0 if expanded or pending else 1.0 - smoothstep(Linger, Linger + Fade, age)
	list.queue_redraw()

func _page() -> Array[Entry]:
	var end := review.size() - offset
	var limit := ReviewRows if expanded else mini(live_count, LiveRows - int(pending != null))
	var page := review.slice(maxi(0, end - limit), end)
	if pending and not expanded: page.append(pending)
	return page

func _process(delta: float) -> void:
	if not list.is_visible_in_tree(): return
	age += delta
	if last_arrival < Arrival:
		last_arrival = minf(Arrival, last_arrival + delta)
		list.queue_redraw()
		toggle.queue_redraw()
	if pending and not expanded:
		list.queue_redraw()
	if travel > 0.0:
		travel = move_toward(travel, 0.0, 180.0 * delta)
		list.queue_redraw()
	if live_count > 0 and age >= Linger + Fade:
		live_count = 0
		_refresh()
	elif live_count > 0 and age >= Linger and not expanded and not pending:
		list.modulate.a = 1.0 - smoothstep(Linger, Linger + Fade, age)

func _clock() -> void:
	var tint := Style.Paper if expanded or toggle.is_hovered() else Color("#b7c8eb")
	var c := toggle.size * 0.5
	var glow := 1.0 - last_arrival / Arrival
	if glow > 0.0:
		toggle.draw_circle(c, 10.0 + 5.0 * (1.0 - glow), Color(Blue,glow), false, 1.5, true)
	toggle.draw_arc(c, 9, -PI * 0.81, PI * 0.99, 32, Ink, 4.0, true)
	toggle.draw_arc(c, 9, -PI * 0.81, PI * 0.99, 32, tint, 1.8, true)
	toggle.draw_polyline(PackedVector2Array([c + Vector2(-8,-10),c + Vector2(-8,-5),c + Vector2(-3,-5)]),tint,1.8,true)
	toggle.draw_polyline(PackedVector2Array([c + Vector2(0,-5),c,c + Vector2(4,2)]),tint,1.8,true)

func _tone(entry: Entry) -> Color:
	match entry.cue:
		&"enemy", &"exhausted", &"blocked": return Coral
		&"spell", &"equip": return Lilac
		&"card", &"unlock", &"pending", &"tool": return Amber
		&"machine", &"unequip": return Color("#93e7cc")
		&"take", &"take_foot", &"retrieve": return Blue
	return Style.Paper

func _timeline(end: int) -> void:
	var unit := Track.size.x / review.size()
	var center := Track.get_center().y
	var start := end - ReviewRows
	var span := Rect2(Track.position.x + start * unit,center-14,unit*ReviewRows,28)
	list.draw_rect(span,Color(Blue,.14))
	for i in review.size():
		var x := Track.position.x + (i+.5)*unit
		var selected := i >= start and i < end
		var fresh := i >= review.size()-unseen
		if review[i]==_focus_entry:
			Style.spark(list,Vector2(x,center-15),5,Style.Gold)
		var h := 9 if selected or fresh else 5
		var color := _tone(review[i])
		list.draw_line(Vector2(x,center-h),Vector2(x,center+h),Color(color,1 if selected or fresh else .42),minf(unit*.6,4))
	list.draw_rect(span,Style.Gold if seeking else Blue,false,1.5)
	if unseen:
		list.draw_rect(Rect2(Track.end.x-unit*unseen,center+12,unit*unseen,2),Style.Gold)

func _paint() -> void:
	var page := _page()
	var y := roundf(travel) + (_header_height() if expanded else 0.0)
	if travel > 0.0 and outgoing:
		page.push_front(outgoing)
		y -= outgoing.row_height(false)
	if expanded:
		list.draw_rect(Rect2(Vector2.ZERO, list.size), Color("#14182af7"))
		list.draw_rect(Rect2(0,0,Width,Header-3), Style.Plate)
		if not _return.visible:
			list.draw_string(Face,Vector2(12,24),tr("事件记录"),HORIZONTAL_ALIGNMENT_LEFT,86,17,Style.Paper)
		var end := review.size() - offset
		list.draw_rect(Rect2(8+68*underline,Header+TabHeight-3,54,2),TopicColors[topic])
		if not end:
			list.draw_string(Face,Vector2(0,Header+TabHeight+42),tr("暂无记录"),HORIZONTAL_ALIGNMENT_CENTER,Width,17,Style.Quiet)
			return
		var range_text := "%d – %d  /  %d" % [end - page.size() + 1, end, review.size()]
		if not _bookmark.visible:
			list.draw_string(Face,Vector2(100,23),range_text,HORIZONTAL_ALIGNMENT_RIGHT,Width-150-(92 if offset else 0),14,Style.Quiet)
		if _swipe:
			var target := posmod(topic-int(signf(_swipe)),tabs.size())
			var span := 54*absf(_swipe)
			var x: float = 8+68*target+(54-span if _swipe>0 else 0)
			list.draw_rect(Rect2(x,Header+TabHeight-4,span,3),TopicColors[target])
		if offset:
			list.draw_rect(Rect2(latest.position,latest.size),Color(Blue,0.09 + 0.18*(1-last_arrival/Arrival)))
		if review.size() > ReviewRows:
			_timeline(end)
	for i in page.size():
		var entry := page[i]
		var row_height := entry.row_height(expanded)
		var opacity := 1.0 if expanded else 1.0 - 0.10 * (page.size() - i - 1)
		var color := _tone(entry)
		var newest: bool = entry != pending and entry == entries.back()
		var arrival := smoothstep(0.0, 0.2, last_arrival) if newest else 1.0
		var flash := 1.0 - smoothstep(0.03, Arrival, last_arrival) if newest else 0.0
		var shift := 0.0 if entry.count>1 else roundf((1.0 - arrival) * 10.0)
		if expanded: shift += _swipe*8
		if not expanded:
			var content := entry.brief_width + 26.0 if entry.compact() else entry.ink_width
			var x := maxf(0.0, floorf(Width - content - 48.0)) + shift
			var bottom := y + row_height - 2
			var strip := PackedVector2Array([Vector2(x+7,y),Vector2(Width,y),Vector2(Width,bottom),Vector2(x,bottom),Vector2(x,y+7)])
			list.draw_colored_polygon(strip,Color(Ink.lerp(color,0.14*flash),opacity * (0.73 if newest or entry == pending else 0.56)))
			list.draw_rect(Rect2(Width-2,y+3,2,row_height-8),Color(color,opacity*0.86))
		elif i > 0:
			list.draw_rect(Rect2(15,y,Width-30,1),Color(Style.Edge,0.4))
		if expanded and (entry==_focus_entry or entry==_hover_entry):
			var accent := Style.Gold if entry==_focus_entry else color
			list.draw_rect(Rect2(0,y,Width,row_height),Color(accent,.14 if entry==_focus_entry else .08))
			list.draw_rect(Rect2(0,y+2,3,row_height-4),accent)
		if expanded and page_flash != 0 and i == (0 if page_flash > 0 else page.size()-1):
			list.draw_rect(Rect2(0,y,Width,row_height),Color(color,.18*absf(page_flash)))
			list.draw_rect(Rect2(0,y,3,row_height),Color(color,absf(page_flash)))
		var c := Vector2(Width - 16, y + roundf(row_height * 0.5))
		if expanded and entry.ink_width<=Width-128 and entry.stamp and (i==0 or page[i-1].stamp!=entry.stamp):
			list.draw_string(Face,Vector2(14,c.y+5),entry.stamp,HORIZONTAL_ALIGNMENT_LEFT,80,15,Style.Quiet)
		if entry.compact() and not expanded:
			var left := Width - 32 - entry.brief_width + shift
			var extent := entry.icon.get_size()
			extent *= 25.0 / maxf(extent.x, extent.y)
			var center := Vector2(left - 16, c.y)
			list.draw_texture_rect(entry.icon,Rect2((center - extent * 0.5).round(),extent),false,Color(Color.WHITE,opacity))
			list.draw_string(Face,Vector2(left,c.y+5),entry.brief,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color(color,opacity))
			if entry.count>1:
				var count := "×%d" % entry.count
				var w := entry.count_width
				var x := Width-32-w
				list.draw_rect(Rect2(x-2,c.y-12,w+5,24),Color(color,.16+.22*flash))
				list.draw_string(Face,Vector2(x,c.y+5),count,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Style.Paper)
		else:
			var at := Vector2(12 + shift, y + roundf((row_height - entry.layout.get_size().y) * 0.5) - 1)
			entry.layout.draw_outline(list.get_canvas_item(), at, 4, Color(Ink, 0.93 * opacity))
			entry.layout.draw(list.get_canvas_item(), at, Color(color, opacity))
		if expanded and unseen and i==page.size()-1 and offset==unseen:
			list.draw_rect(Rect2(10,y+row_height,Width-20,2),Color(Style.Gold,.72))
		if flash > 0.0:
			list.draw_circle(c, 6.0 + (1.0-flash)*7.0, Color(color,flash*0.75),false,1.5,true)
		var dot := Color(color, opacity)
		_mark(c, entry, dot)
		y += row_height

func _mark(c: Vector2, entry: Entry, dot: Color) -> void:
	if expanded and entry.icon:
		var extent := entry.icon.get_size()
		extent *= 23.0 / maxf(extent.x,extent.y)
		list.draw_texture_rect(entry.icon,Rect2((c-extent*.5).round(),extent),false)
		if entry.locked: list.draw_texture_rect(Style.LockIcon,Rect2(c,Vector2(12,12)),false,Style.Gold)
	elif entry == pending:
		var fraction: float = hold_progress.call()
		list.draw_circle(c,6,Color(dot,0.32),false,2,true)
		list.draw_arc(c,6,-PI/2,-PI/2 + TAU * fraction,24,dot,2,true)
	elif not expanded and entry.locked:
		list.draw_texture_rect(Style.LockIcon,Rect2(c-Vector2(9,9),Vector2(18,18)),false,Style.Gold)
	elif not expanded and entry.icon and entry.cue == &"unlock":
		list.draw_texture_rect(Command.symbol_texture(&"unlock"),Rect2(c-Vector2(10,10),Vector2(20,20)),false)
	elif entry.cue == &"unequip":
		list.draw_polyline(PackedVector2Array([c+Vector2(-6,0), c+Vector2(-2,4), c+Vector2(6,-5)]),dot,2,true)
	elif entry.cue == &"spell":
		list.draw_colored_polygon(PackedVector2Array([c+Vector2(0,-8),c+Vector2(2,-2),c+Vector2(7,0),c+Vector2(2,2),c+Vector2(0,8),c+Vector2(-2,2),c+Vector2(-7,0),c+Vector2(-2,-2)]), dot)
	elif entry.cue in [&"enemy", &"exhausted", &"blocked"]:
		list.draw_polyline(PackedVector2Array([c+Vector2(-6,4),c+Vector2(0,-6),c+Vector2(6,4),c+Vector2(-6,4)]),dot,1.8,true)
	elif entry.cue in [&"take", &"take_foot", &"retrieve", &"equip"]:
		list.draw_rect(Rect2(c-Vector2(5,1),Vector2(10,2)),dot)
		list.draw_rect(Rect2(c-Vector2(1,5),Vector2(2,10)),dot)
	else:
		list.draw_colored_polygon(PackedVector2Array([c+Vector2.UP*5,c+Vector2.RIGHT*5,c+Vector2.DOWN*5,c+Vector2.LEFT*5]),dot)
