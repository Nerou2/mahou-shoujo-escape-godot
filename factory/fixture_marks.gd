extends VBoxContainer

const Style := preload("res://factory/interface_finish.gd")
const Gold := Color("#ffcc82")
const States := {&"locked":"已上锁", &"closed":"未上锁", &"held":"已握住", &"card":"需要钥匙卡",
	&"open":"已打开", &"empty":"已搜空", &"closer":"再靠近些", &"turn":"调整姿势或朝向", &"around":"绕到正面"}

const Contents := preload("res://container_contents.gd")
const HeightBadge := preload("res://factory/height_badge.gd")
const MaxRows := 5

var facts := HBoxContainer.new()
var contents := PanelContainer.new()
var heading := Style.label("箱内物品",15,Style.Highlight)
var listed: Array = []
var listed_box: Contents.Fixture
var scroll := preload("res://factory/touch_scroll.gd").new()
var sensed := VBoxContainer.new()
var note := Label.new()
var previous: Dictionary = {}
var _door_type := ""
var _height: HeightBadge

func _init() -> void:
	hide()
	custom_minimum_size.x = 172
	size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(facts)
	note.add_theme_font_size_override("font_size", 13)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.hide()
	add_child(note)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		previous = {}

func mount(preview: HBoxContainer, column: VBoxContainer) -> void:
	preview.add_child(self)
	column.add_child(contents)
	contents.name = "SensedContents"
	sensed.visibility_changed.connect(_reveal_if_visible, CONNECT_DEFERRED)
	contents.hide()
	contents.add_theme_stylebox_override("panel", Style.box(Color("#0e182b"), Style.Rim, 9, 6))
	var list := VBoxContainer.new()
	contents.add_child(list)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",7)
	list.add_child(header)
	var eye := TextureRect.new()
	eye.texture = preload("res://factory/art/commands/perception.png")
	eye.custom_minimum_size = Vector2(22,22)
	eye.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	eye.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(eye)
	header.add_child(heading)
	header.tooltip_text = "已感知的物品"
	var line := HSeparator.new()
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(line)
	list.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	sensed.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(sensed)

func _reveal_if_visible() -> void:
	if is_instance_valid(listed_box):
		Contents.reveal(listed_box,sensed,listed)

func _show_items(stacks: Array) -> void:
	_clear(sensed)
	scroll.scroll_vertical = 0
	for stack: Dictionary in stacks:
		var row := Contents.item_row(stack.label, stack.icon, stack.rarity, true)
		row.focus_mode = FOCUS_ALL
		row.mouse_filter = MOUSE_FILTER_PASS
		row.accessibility_name = "%s，%s" % [stack.label,Contents.Item.RARITY_NAMES[stack.rarity]]
		row.tooltip_text = stack.label
		row.focus_entered.connect(row.queue_redraw)
		row.focus_exited.connect(row.queue_redraw)
		row.draw.connect(func():
			if row.has_focus(): row.draw_rect(Rect2(Vector2.ZERO,row.size).grow(-1),Style.Mint,false,2)
		)
		sensed.add_child(row)
	if not stacks.is_empty():
		var rows := mini(MaxRows, stacks.size())
		scroll.custom_minimum_size.y = rows * sensed.get_child(0).get_combined_minimum_size().y + (rows-1)*sensed.get_theme_constant("separation")

# Reuse controls across frames until the visible door state or sensed stacks change.
func present(info: Array) -> bool:
	var data: Dictionary = info.back() if not info.is_empty() and info.back() is Dictionary else {}
	visible = data.has("state")
	var stacks: Array = data.get("cargo",data.get("items",[]))
	contents.visible = not stacks.is_empty()
	if contents.visible:
		heading.text = "携带物品" if data.has("cargo") else "箱内物品"
		if listed != stacks or listed_box != data.get("container"):
			listed_box = data.get("container")
			_show_items(stacks)
			listed = stacks
			_reveal_if_visible()
	if not visible:
		return false
	if previous == data and _door_type == info[3]:
		return true
	# Keep keyboard focus on the unchanged row when a lock opens or loot is taken.
	var rebuild: bool = previous.is_empty() or previous.kind != data.kind or previous.tier != data.tier or _door_type != info[3]
	if rebuild:
		_door_type = info[3]
		_clear(facts)
		if data.tier:
			_add(facts, "tier", tr("%d级") % data.tier, data.tier)
		_add(facts, data.kind, info[3])
		_height = HeightBadge.new()
		facts.add_child(_height)
		_height.focus_entered.connect(func():
			note.text = _height.tooltip_text
			note.show()
		)
		_height.focus_exited.connect(note.hide)
	# Boxes of the same kind can be on the floor or on a table.
	_height.present(info)
	if _height.has_focus(): note.text = _height.tooltip_text
	if rebuild or previous.state != data.state or previous.hint != data.hint:
		if not rebuild:
			_remove(facts.get_child(-1))
		var label: String = States[data.state]
		_add(facts, data.state, tr(data.hint) if data.hint.begins_with(label) else tr(label) + "\n" + tr(data.hint))
	previous = data
	return true

func _clear(row: Container) -> void:
	for chip in row.get_children():
		_remove(chip)

func _remove(chip: Control) -> void:
	chip.get_parent().remove_child(chip)
	chip.queue_free()

func _add(row: Container, glyph: String, hint: String, value := 0) -> void:
	var chip := Control.new()
	chip.custom_minimum_size = Vector2(40,36)
	chip.tooltip_text = hint
	chip.accessibility_name = hint
	chip.focus_mode = FOCUS_ALL
	chip.mouse_filter = MOUSE_FILTER_PASS
	chip.mouse_entered.connect(chip.queue_redraw)
	chip.mouse_exited.connect(chip.queue_redraw)
	chip.focus_entered.connect(func():
		note.text = hint
		note.show()
		chip.queue_redraw()
	)
	chip.focus_exited.connect(func():
		note.hide()
		chip.queue_redraw()
	)
	chip.draw.connect(_paint.bind(chip, glyph, value))
	row.add_child(chip)

static func draw_grade(c: Control, rank: int) -> void:
	for i in 3:
		var x := 5 + i * 9
		var y := floorf(c.size.y * .5) - 7
		c.draw_colored_polygon(PackedVector2Array([Vector2(x, y + 14), Vector2(x + 5, y),
			Vector2(x + 11, y), Vector2(x + 6, y + 14)]), Style.QualityEdge[rank] if i < rank else Style.Rim)

func _paint(c: Control, glyph: String, value: int) -> void:
	var active := c.has_focus() or c == get_viewport().gui_get_hovered_control()
	var ink := Style.Paper if active else Color("#c8d2f3")
	var edge := Style.Highlight if active else Style.Edge
	c.draw_style_box(Style.box(Style.Plate if active else Style.Inset, edge, 0, 0, 4), Rect2(Vector2.ZERO, c.size))
	if glyph == "tier":
		draw_grade(c, value)
		return
	c.draw_set_transform(Vector2(1,0), 0.0, Vector2(1.2,1.2))
	match glyph:
		"toolbox":
			_line(c,[6,15,6,5,26,5,26,15],ink)
			c.draw_rect(Rect2(12,7,8,2),ink)
			_line(c,[4,17,7,11,25,11,28,17],Style.Highlight)
			c.draw_rect(Rect2(4,17,24,7),Style.Highlight)
			c.draw_rect(Rect2(12,19,8,2),Style.Ink)
		"locker-low","slide":
			c.draw_rect(Rect2(5,6,22,18), ink,false,1.7)
			c.draw_rect(Rect2(6,7,9,16), Style.Edge)
			_line(c,[10,15,23,15],Style.Mint)
			_line(c,[19,11,23,15,19,19],Style.Mint)
		"locker-tall","hinge","open":
			var tone := Style.Mint if glyph == "open" else ink
			_line(c,[6,24,6,6,22,6,22,23,6,23],tone)
			c.draw_colored_polygon(PackedVector2Array([Vector2(16,9),Vector2(25,5),Vector2(25,25),Vector2(16,21)]), tone)
			c.draw_circle(Vector2(19,16),1.6,Style.Ink)
		"crate":
			_line(c,[6,24,6,6,26,6,26,24],ink)
			for y in [9,12,15,18]:
				c.draw_rect(Rect2(8,y,16,2), Style.Highlight)
			c.draw_rect(Rect2(13,20,6,2),ink)
		"keypad":
			c.draw_rect(Rect2(6,4,20,23),ink,false,2)
			c.draw_rect(Rect2(10,8,12,3),Gold)
			for i in 9: c.draw_rect(Rect2(10+(i%3)*5,13+4*floori(i/3.0),3,2),Style.Mint)
		"safe":
			c.draw_rect(Rect2(6,5,20,20), ink,false,2)
			c.draw_arc(Vector2(15,15),5,0,TAU,20,Gold,2,true)
			_line(c,[15,15,18,12],Gold)
			c.draw_rect(Rect2(23,11,2,8),ink)
		"reader":
			c.draw_rect(Rect2(10,4,12,22),ink,false,2)
			c.draw_rect(Rect2(13,7,6,3),Style.Mint)
			for i in 3:
				c.draw_rect(Rect2(13,13+3*i,6,1),Style.Highlight)
		"card":
			c.draw_rect(Rect2(5,7,22,16), ink,false,2)
			c.draw_rect(Rect2(6,10,20,4),Style.Highlight)
			c.draw_rect(Rect2(9,17,6,3),Gold)
		"locked","closed":
			var locked := glyph == "locked"
			var tone := Gold if locked else Style.Mint
			var x := 16 if locked else 21
			c.draw_arc(Vector2(x,10),5,PI,TAU,18,tone,2,true)
			_line(c,[x-5,10,x-5,15],tone)
			_line(c,[x+5,10,x+5,14 if locked else 11],tone)
			c.draw_rect(Rect2(8,13,16,11),tone)
			c.draw_circle(Vector2(16,17),2,Style.Ink)
			c.draw_rect(Rect2(15,18,2,3),Style.Ink)
		"empty":
			_line(c,[5,15,9,7,23,7,27,15,27,23,5,23,5,15,12,15,13,18,19,18,20,15,27,15],Style.Quiet)
		"held":
			_line(c,[6,15,13,22,26,8],Style.Mint)
		"closer":
			for x in [6,15]:_line(c,[x,8,x+7,15,x,22],Gold)
		"turn","around":
			c.draw_arc(Vector2(16,15),9,-PI*.9,PI*.67,24,Gold,2,true)
			_line(c,[6,6,7,13,14,11],Gold)
			if glyph == "turn":c.draw_circle(Vector2(16,15),2.5,Gold)

func _line(c: Control, coords: Array, tone: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i],coords[i+1]))
	c.draw_polyline(points,tone,2,true)
