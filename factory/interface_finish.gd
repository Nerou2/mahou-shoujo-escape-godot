extends RefCounted

const LockIcon := preload("res://factory/art/commands/locked_slot.svg")
const WornIcon := preload("res://factory/art/commands/worn_buckle.svg")
const Display := preload("res://factory/art/fonts/display.otf")
const Gold := Color("#f3d39a")
const GoldWash := Color("#493b32")
const Midnight := Color("#101722")
const Ocean := Color("#17212f")
const Rim := Color("#303e50")
const Accent := Color("#594f99")
const Highlight := Color("#b2b9fa")
const Mint := Color("#91d6c6")
const Ink := Color("#0e1520")
const Edge := Color("#3a475a")
const Paper := Color("#edf1f7")

const Enamel := Color("#1b2636")
const Inset := Color("#121c2a")
const Quiet := Color("#aebed0")
const Plate := Color("#202c3c")
const Print := Color("#e2e9f4")
const PrintedGreen := Color("#83d4bc")
const Item := preload("res://items/item.gd")
const Height := Item.Height
const HeightColors := {Height.LOW: Color("#78d2ff"), Height.MEDIUM: Color("#c1a6ff"), Height.HIGH: Color("#ffa6c5")}

# Indexed by Item.Rarity. Selection and wear use mint independently.
const QualityInk := [Quiet, Color("#f2f6ff"), Color("#8bd5ff"), Color("#ffda80")]
const QualityBase := [Inset, Color("#303a50"), Color("#16385d"), Color("#473521")]
const QualityEdge := [Edge, Color("#bac8de"), Color("#46afff"), Color("#ffbf46")]

# Show the best document on top of a mixed stack without changing its contents.
static func stack_face(item: Item) -> Item:
	if not item or not item.document_id: return item
	var face := item
	for file: Item in item.stack_members:
		if file.rarity > face.rarity: face = file
		if face.rarity == Item.Rarity.RARE: break
	return face

static func quality_band(c: Control, grade: int, compact := false) -> void:
	var area := Rect2(Vector2.ZERO, c.size)
	var edge: Color = QualityEdge[grade]
	var base: Color = QualityBase[grade]
	var left := base.lerp(edge, 0.21)
	var right := base.lerp(Ink, 0.36)
	var b := area.end
	c.draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(b.x,0),b,Vector2(0,b.y)]),
		PackedColorArray([left,right,right,left]))
	c.draw_rect(area.grow(-0.5), Color(edge,0.38), false, 1)
	var w := 29.0 if compact else 48.0
	c.draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w+9,0),Vector2(w,b.y),Vector2(0,b.y)]),Color(Ink,0.4))
	if not compact:
		for i in grade:
			var y := roundf((b.y-6*grade)*0.5)+6*i
			c.draw_rect(Rect2(4,y,3,4),edge)

static func quality_tile(grade: int) -> StyleBoxFlat:
	return box(QualityBase[grade],QualityEdge[grade],4,2)

static func quality_list(list: ItemList, row: int, grade: int) -> void:
	list.set_item_custom_fg_color(row,QualityInk[grade])
	list.set_item_custom_bg_color(row,Color(QualityBase[grade],0.78))

static func merge_hint(stack: Item, incoming: Item, cost: int) -> String:
	return "−%d" % cost if cost else "%d → %d" % [stack.quantity, stack.quantity + incoming.quantity]

static func pickup_skin(selected: bool) -> StyleBoxFlat:
	return box(Color("#204347"),Color(Mint,.65),0,0) if selected else box(Color("#26354c"),Color.TRANSPARENT,0,0)

static func pickup_pointer(canvas: Control, x: float, y: float) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(x,y-7),Vector2(x+8,y),Vector2(x,y+7)]), Mint)

static func pickup_wear(canvas: Control, font: Font, item: Item, origin: Vector2, width: float) -> void:
	wear_marks(canvas, Rect2(origin + Vector2(0,7),Vector2(width,5)), item, 2)
	canvas.draw_string(font,origin + Vector2.DOWN,item.wear_label(),HORIZONTAL_ALIGNMENT_RIGHT,width,15,wear_color(item))

static func shows_wear(item: Item) -> bool:
	return item != null and item.maximum_uses > 1 and not item.reusable and not item.stackable()

static func wear_color(item: Item) -> Color:
	var left := item.remaining_uses
	return Color("#ffac94") if left * 4 <= item.maximum_uses or (left == 1 and item.maximum_uses > 1) else Mint

static func wear_marks(canvas: Control, area: Rect2, item: Item, gap := 4.0) -> void:
	var count := maxi(1, item.maximum_uses)
	var left := item.remaining_uses
	var ink := wear_color(item)
	var pitch := (area.size.x + gap) / count
	canvas.draw_rect(area, Midnight)
	if pitch < gap + 2:
		area.size.x = roundf(area.size.x * left / count)
		canvas.draw_rect(area, ink)
		return
	for i in count:
		var start := roundf(i * pitch)
		var width := roundf((i + 1) * pitch) - start - gap
		var mark := Rect2(area.position + Vector2(start, 0), Vector2(width, area.size.y))
		canvas.draw_rect(mark, ink if i < left else Edge)

static func removal_action(button: Button) -> void:
	for state in ["normal", "hover", "pressed"]:
		var tint := Gold if state == "normal" else (Color("#ffe7b3") if state == "hover" else Color("#dfb478"))
		button.add_theme_stylebox_override(state, box(tint, Gold, 8, 4, 4))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, Midnight)
	button.add_theme_color_override("font_focus_color", Midnight)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func tamper_marker(c: Control) -> void:
	var point := Vector2(c.size.x - 1, c.size.y - 3)
	c.draw_colored_polygon(PackedVector2Array([point, point + Vector2(-13,0), point + Vector2(0,-13)]), Color("#ff9647"))
	c.draw_circle(point - Vector2(3,3), 1.6, Color("#442213"), true, -1, true)

static func spark(c: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	# The last subpixel frame of a fading spark can collapse its inner vertices.
	if radius < 0.5: return
	var points := PackedVector2Array()
	for i in 8:
		var direction := Vector2.from_angle(i*PI/4.0)
		points.append(center + direction*Vector2(.79,1)*radius*(1 if i%2==0 else .26))
	c.draw_colored_polygon(points,color)

# The key is drawn in one ink, with the star punched through the bow.
static func draw_key(c: CanvasItem, center: Vector2, radius: float, angle: float, ink: Color) -> void:
	var transform := Transform2D(angle, center).scaled_local(Vector2.ONE * radius)
	var stem := PackedVector2Array([
		Vector2(0.82,-0.15), Vector2(3.37,-0.15), Vector2(3.52,0),
		Vector2(3.52,0.58), Vector2(3.24,0.58), Vector2(3.24,0.30),
		Vector2(2.99,0.30), Vector2(2.99,0.50), Vector2(2.72,0.50),
		Vector2(2.72,0.14), Vector2(0.82,0.14)])
	c.draw_colored_polygon(transform * stem, ink)
	for i in 10:
		var a := (i / 10.0) * TAU - PI / 2.0
		var b := a + TAU / 10.0
		var inner_a := Vector2.from_angle(a) * (0.57 if i % 2 == 0 else 0.28)
		var inner_b := Vector2.from_angle(b) * (0.28 if i % 2 == 0 else 0.57)
		var section := PackedVector2Array([inner_a])
		for j in 5:
			section.append(Vector2.from_angle(lerpf(a,b,j / 4.0)))
		section.append(inner_b)
		c.draw_colored_polygon(transform * section, ink)

static func box(color: Color, line: Color, x: float, y: float, radius := 5) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = color
	skin.border_color = line
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(radius)
	skin.content_margin_left = x
	skin.content_margin_right = x
	skin.content_margin_top = y
	skin.content_margin_bottom = y
	return skin

static func print_header(parent: Container) -> HBoxContainer:
	var band := PanelContainer.new()
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := box(Color.TRANSPARENT,Rim,0,0,0)
	skin.set_border_width_all(0)
	skin.border_width_bottom = 1
	skin.content_margin_bottom = 12
	band.add_theme_stylebox_override("panel",skin)
	parent.add_child(band)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",12)
	band.add_child(row)
	return row

static func window() -> StyleBox:
	return preload("res://factory/folded_page.gd").new()

static func label(caption: String, points: int, color := Paper, heading := false) -> Label:
	var node := Label.new()
	node.text = caption
	node.add_theme_font_size_override("font_size",points)
	node.add_theme_color_override("font_color",color)
	if heading: node.add_theme_font_override("font",Display)
	return node

# Finish the theme off-tree so its changes do not each invalidate the whole HUD.
static func make_theme(font: Font, points := 0) -> Theme:
	var theme := Theme.new()
	theme.default_font = font
	if points > 0: theme.default_font_size = points
	var focus := box(Color.TRANSPARENT,Highlight,1,1)
	focus.draw_center = false
	focus.set_border_width_all(2)
	for type in ["Button","CheckButton","OptionButton","MenuButton","HSlider"]:
		theme.set_stylebox("focus",type,focus)
	for type in ["Button","OptionButton","MenuButton"]:
		theme.set_stylebox("normal",type,box(Plate,Edge,10,5,3))
		theme.set_stylebox("hover",type,box(Color("#334459"),Color("#778da5"),10,5,3))
		theme.set_stylebox("pressed",type,box(Color("#364b55"),Mint,10,5,3))
		theme.set_stylebox("disabled",type,box(Inset,Rim,10,5,3))
		theme.set_color("font_color",type,Paper)
		theme.set_color("font_disabled_color",type,Color("#93a2b6"))
	theme.set_type_variation(&"PrimaryAction", &"Button")
	for state in ["normal", "hover", "pressed"]:
		var fill := Gold if state == "normal" else (Color("#ffe3b6") if state == "hover" else Color("#e3b982"))
		theme.set_stylebox(state, &"PrimaryAction", box(fill, fill, 14, 6, 3))
	for color_name in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		theme.set_color(color_name, &"PrimaryAction", Ink)
	theme.set_type_variation(&"SpellSlot", &"Button")
	var spell_skins := {
		"normal": [Color("#272942"), Color("#494d73")],
		"hover": [Color("#464c71b8"), Highlight],
		"pressed": [Color("#665e98ee"), Paper],
		"disabled": [Color("#1b2334"), Color("#343f57")],
	}
	for state in spell_skins:
		var colors: Array = spell_skins[state]
		theme.set_stylebox(state, &"SpellSlot", box(colors[0], colors[1], 3, 4, 4))
	theme.set_constant("icon_max_width", &"SpellSlot", 30)
	theme.set_color("icon_normal_color", &"SpellSlot", Color.WHITE)
	theme.set_color("icon_disabled_color", &"SpellSlot", Color("#82869d"))
	for worn in [false, true]:
		var part_type := &"WornBodySlot" if worn else &"BodySlot"
		theme.set_type_variation(part_type, &"Button")
		var sensitive_type := &"SensitiveWornBodySlot" if worn else &"SensitiveBodySlot"
		theme.set_type_variation(sensitive_type, part_type)
		if worn: theme.set_type_variation(&"ReachableSensitiveSlot", sensitive_type)
		var base := Color("#214047") if worn else Color("#192638")
		var over := Color("#305654") if worn else Color("#273f55")
		var picked := Color("#31454c") if worn else Color("#303849")
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			var selected := state == &"pressed" or state == &"hover_pressed"
			var fill := picked if selected else (over if state == &"hover" else base)
			var skin := box(fill, Gold if selected else (Color("#43706f") if worn else Rim), 4, 3, 5)
			skin.set_border_width_all(1 if selected or worn else 0)
			skin.border_width_bottom = 2 if selected else 1
			if worn:
				skin.content_margin_left = 10
			theme.set_stylebox(state, part_type, skin)
			var sensitive_skin := skin.duplicate() as StyleBoxFlat
			sensitive_skin.content_margin_right = 38
			theme.set_stylebox(state, sensitive_type, sensitive_skin)
			if worn:
				var paired := sensitive_skin.duplicate() as StyleBoxFlat
				paired.content_margin_right = 50
				theme.set_stylebox(state, &"ReachableSensitiveSlot", paired)
		theme.set_color("font_color", part_type, Print if worn else Color("#d4def2"))
		theme.set_color("font_hover_color", part_type, Print if worn else Paper)
		theme.set_color("font_focus_color", part_type, Print if worn else Paper)
		theme.set_color("font_pressed_color", part_type, Gold)
		theme.set_color("font_hover_pressed_color", part_type, Gold)
		theme.set_font_size("font_size", part_type, 17)
		theme.set_constant("h_separation", part_type, 2)
		theme.set_constant("icon_max_width",part_type,14)
	for state in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_hover_pressed_color","icon_focus_color"]:
		theme.set_color(state, &"WornBodySlot", Color.WHITE)
	for type in ["TabBar","TabContainer"]:
		var selected_tab := box(Accent, Highlight, 10, 5, 2)
		selected_tab.set_border_width_all(0)
		selected_tab.border_width_bottom = 3
		theme.set_stylebox("tab_selected", type, selected_tab)
		theme.set_stylebox("tab_unselected", type, box(Inset, Edge, 10, 5, 2))
		theme.set_stylebox("tab_hovered", type, box(Enamel, Quiet, 10, 5, 2))
		theme.set_color("font_selected_color", type, Print)
		theme.set_color("font_unselected_color", type, Quiet)
		theme.set_color("font_hovered_color", type, Paper)
	var separator := StyleBoxLine.new()
	separator.color = Color("#3c425c")
	separator.thickness = 1
	theme.set_stylebox("separator", "HSeparator", separator)
	var heart := StyleBoxTexture.new()
	heart.texture = preload("res://factory/art/commands/sensitivity_heart.svg")
	theme.set_type_variation(&"SensitivityValue", &"Label")
	theme.set_stylebox("normal", &"SensitivityValue", heart)
	theme.set_color("font_color", &"SensitivityValue", Color("#482034"))
	theme.set_font_size("font_size", &"SensitivityValue", 14)
	theme.set_stylebox("panel","PopupMenu",box(Color("#1d2236"),Edge,8,6))
	theme.set_stylebox("hover","PopupMenu",box(Color("#3b3c59"),Highlight,6,4))
	theme.set_constant("v_separation","PopupMenu",10)
	theme.set_constant("h_separation","PopupMenu",10)
	theme.set_stylebox("panel","TooltipPanel",box(Color("#1d2135fa"),Edge,10,6))
	theme.set_font_size("font_size","TooltipLabel",14)
	theme.set_stylebox("scroll","VScrollBar",box(Color("#1d2236"),Color.TRANSPARENT,2,2))
	theme.set_stylebox("grabber","VScrollBar",box(Color("#697495"),Color.TRANSPARENT,3,3))
	theme.set_stylebox("slider","HSlider",box(Color("#393e57"),Color("#57617e"),3,3))
	theme.set_stylebox("grabber_area","HSlider",box(Color("#807cc2"),Highlight,3,3))
	return theme

static func draw_book(canvas: Control, center: Vector2) -> void:
	for side in [-1,1]:
		var path := PackedVector2Array()
		for point in [Vector2(0,-7),Vector2(5,-9),Vector2(12,-9),Vector2(12,8),Vector2(5,8),Vector2(0,10),Vector2(0,-7)]:
			path.append(center + Vector2(point.x * side, point.y))
		canvas.draw_polyline(path,Highlight,1.7,true)

static func reveal(surface: Control) -> Tween:
	surface.modulate.a = 0.38
	var tween := surface.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(surface,"modulate:a",1.0,0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return tween
