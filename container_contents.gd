extends PanelContainer

const ListSwipe=preload("res://factory/list_swipe.gd")
const RowHeight=44
const Gap=4
const Item=preload("res://items/item.gd")
const Fixture=preload("res://search_fixture.gd")
const Style=preload("res://factory/interface_finish.gd")
const DetailWindow=preload("res://factory/detail_window.gd")
const Meter=preload("res://factory/vital_meter.gd")
signal cycle_requested
signal inspect_requested(box:Fixture,item:Fixture.Actor.Item)
signal take_requested(box:Fixture,item:Fixture.Actor.Item)
var source:Fixture
var drag_item:Callable
var buttons: Dictionary[Fixture.Actor.Item, Button] = {}
var rows:=VBoxContainer.new()
var scroll:=ScrollContainer.new()
var swipe:=ListSwipe.new()
var reject_tap:=false
var title:=Style.label("",18,Style.Paper)
var count_badge:=Style.label("",15,Style.Mint)
var full_hint:=Style.label("道具栏已满",14,Style.Gold)
var shortcut:=Button.new()
var skip:=Button.new()
var _badge_tween: Tween
var _blocked_tween: Tween
var _blocked_item: Item
var _blocked_light:=0.0
var merge_labels:Dictionary[Fixture.Actor.Item,MergeHint]={}
var selected:Fixture.Actor.Item
var progress:=-1.0
var _focus_flash := 0.0
var _focus_tween: Tween
var clear_style := StyleBoxEmpty.new()
var selected_skin := Style.pickup_skin(true)
var hover_skin := Style.pickup_skin(false)

# The cover never moves the live controls or intercepts input.
class Unveil extends Node2D:
	var elapsed := 0.0
	const Cues := {
		Item.Rarity.COMMON: preload("res://factory/audio/reveal_common.wav"),
		Item.Rarity.UNCOMMON: preload("res://factory/audio/reveal_uncommon.wav"),
		Item.Rarity.RARE: preload("res://factory/audio/reveal_rare.wav"),
	}
	# Seconds from the start of each cue to its impact transient.
	const Hit := [0.0,.23,.55,1.0]
	const Gap := .16
	const Mix := preload("res://factory/audio_mix.gd")
	var grade: int
	var box: Fixture
	var pending: Array

	func _draw() -> void:
		var size: Vector2 = get_parent().size
		if size.x <= 0 or size.y <= 0: return
		var center := size * .5
		var ink: Color = Style.QualityEdge[grade]
		var t: float = elapsed - Hit[grade]
		if t < 0:
			draw_rect(Rect2(Vector2.ZERO,size),Style.Ocean)
			if elapsed == 0:
				draw_rect(Rect2(10,center.y-8,16,16),Style.Rim,false,1)
				draw_rect(Rect2(34,center.y-2,size.x*.27,4),Style.Rim)
			else:
				_charge(center,ink,elapsed / Hit[grade])
			return
		_burst(center,ink,t)

	func _charge(c: Vector2, ink: Color, k: float) -> void:
		var power := k*k
		var radius := c.y*(.38+.39*sin(PI*k))
		var glow := Color(ink,.08+.14*power)
		draw_circle(c,radius*1.3,glow,true,-1,true)
		for side: int in [-1,1]:
			var axis := Vector2.RIGHT*side
			var tip := c+axis*radius
			draw_line(tip,c+axis*c.x,Color(ink,.28),1,true)
			for i in grade*2:
				var f := fmod(k*1.5+i*.37,1.0)
				var p := c + axis*lerpf(c.x-5,radius,f)
				p.y += (1-f)*sin(i*4.0+side)*c.y*.78
				draw_line(p,p+axis*minf(12,c.x-absf(p.x-c.x)),Color(ink,sin(PI*f)),1.4,true)
			for y in [-1,1]:
				draw_line(tip,c+Vector2(0,y*radius),ink,1.6,true)
		if grade == Item.Rarity.RARE:
			for i in 4:
				var angle := k*TAU+i*PI*.5
				draw_arc(c,minf(c.y-2,radius+4),angle,angle+.92,12,ink,1.4,true)
		Style.spark(self,c,radius*(.36+.6*power),Style.Paper)

	func _burst(c: Vector2, ink: Color, t: float) -> void:
		var fade := 1.0-smoothstep(0.0,.21,t)
		var reach := 1.0-pow(1.0-minf(t/.22,1.0),3)
		var light := 1.0-smoothstep(.08,Cues[grade].get_length()-Hit[grade],t)
		if fade > 0:
			draw_rect(Rect2(Vector2.ZERO,c*2), Color(ink,fade*(.16+.07*grade)))
			var flash := 1.0-smoothstep(.012,.095,t)
			var ray := Vector2.RIGHT*c.x*.6*flash
			if flash > 0:
				draw_line(c-ray,c+ray,Color(Style.Paper,flash),1+4*flash,true)
			for r in [1.0,.7,.38]:
				draw_circle(c,c.y*r,Color(ink,fade*.22),true,-1,true)
			Style.spark(self,c,c.y*fade,Style.Paper)
		for side: int in [-1,1]:
			var edge := c.y+side*(c.y-2)
			draw_line(Vector2(c.x*(1-reach),edge),Vector2(c.x*(1+reach),edge),Color(ink,light*.82),1.5,true)
			if reach < 1:
				var x := c.x*(1+side*reach)
				draw_rect(Rect2(minf(x,c.x*(1+side)),0,c.x*(1-reach),c.y*2),Style.Ocean)
				draw_line(Vector2(x,0),Vector2(x,c.y*2),ink,3,true)
			for i in grade*3:
				var f := minf(1,t*(2.3+.55*(i%4)))
				var dx := (c.x-5)*(.4+.6*fmod(i*.618+.23,1.0))
				var p := c+Vector2(side*dx*f*(2-f),sin(i*7.1+side)*(c.y-4)*f)
				p.y = lerpf(p.y,edge,smoothstep(.07,.31,t))
				if f < 1:
					draw_line(p,p.lerp(c,.17*(1-f)),Color(ink,1-f),2,true)
				if grade > 1 and i%2 == 0:
					Style.spark(self,p,light*(3+sin(24*t+i)),ink)

	func sound(view: ScrollContainer) -> void:
		if not is_visible_in_tree() or not view.get_global_rect().intersects(get_parent().get_global_rect()): return
		var player := AudioStreamPlayer.new()
		player.bus = Mix.route(&"Interface")
		player.volume_db = -7.0
		player.stream = Cues[grade]
		add_child(player)
		player.play()

	func advance(t: float) -> void:
		elapsed = t
		if t >= Hit[grade] and not pending.is_empty() and is_visible_in_tree():
			remember()
		queue_redraw()

	# Hiding the list cancels animation without revealing the pending rows.
	func remember() -> void:
		for item in pending: box.seen_loot[item] = true
		pending = []

	func uncover() -> void:
		remember()
		finish()

	func finish() -> void:
		hide()
		queue_free()

static func reveal(box: Fixture, list: VBoxContainer, entries: Array) -> void:
	if not box or box.contents_seen or entries.is_empty() or not list.is_visible_in_tree(): return
	var delay := 0.0
	for i in entries.size():
		var row := list.get_child(i) as Control
		var sources: Array = entries[i].sources if entries[i] is Dictionary else [entries[i]]
		if sources.all(box.has_seen): continue
		var previous := row.get_node_or_null("Unveil")
		if previous:
			if not previous.is_queued_for_deletion(): continue
			row.remove_child(previous)
		var grade: int = entries[i].rarity
		var duration: float = Unveil.Cues[grade].get_length()
		var cover := Unveil.new()
		cover.grade = grade
		cover.box = box
		cover.pending = sources
		cover.name = "Unveil"
		row.add_child(cover,false,Node.INTERNAL_MODE_BACK)
		row.resized.connect(cover.queue_redraw)
		row.visibility_changed.connect(cover.finish,CONNECT_ONE_SHOT)
		var tween := cover.create_tween()
		tween.tween_callback(cover.sound.bind(list.get_parent())).set_delay(delay)
		tween.tween_method(cover.advance,0.0,duration,duration)
		tween.tween_callback(cover.finish)
		delay += duration + Unveil.Gap


class MergeHint extends Label:
	var pocket := false
	var inset := StyleBoxEmpty.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		add_theme_font_size_override("font_size",15)
		add_theme_stylebox_override("normal",inset)
		hide()

	func present(amount: String, from_pocket: bool) -> void:
		if text == amount and pocket == from_pocket: return
		text = amount
		pocket = from_pocket
		tooltip_text = ("魔力 " if pocket else "数量 ") + text
		inset.content_margin_left = 22 if pocket else 0
		add_theme_color_override("font_color",Style.Highlight if pocket else Style.Mint)

	func _draw() -> void:
		if pocket: Meter.mana_symbol(self,Vector2(10,roundf(size.y*.5)),18,Style.Highlight)

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel",Style.box(Color("#111b2bf9"),Style.Edge,6,8,7))
	rows.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation",Gap)
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var stack:=VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation",Gap)
	custom_minimum_size.x=340
	var header:=HBoxContainer.new()
	header.mouse_filter=Control.MOUSE_FILTER_IGNORE
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override("separation",7)
	header.add_child(title)
	count_badge.add_theme_stylebox_override("normal",Style.box(Style.Ocean,Style.Rim,6,1,5))
	header.add_child(count_badge)
	header.add_child(full_hint)
	full_hint.hide()
	header.custom_minimum_size.y=32
	for button in [skip,shortcut]:
		header.add_child(button)
		button.custom_minimum_size=Vector2(44,32)
		button.focus_mode=Control.FOCUS_NONE
		button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		button.add_theme_stylebox_override("normal",Style.box(Style.Inset,Style.Edge,2,1,4))
		button.add_theme_stylebox_override("hover",Style.box(Style.Ocean,Style.Mint,2,1,4))
		button.add_theme_stylebox_override("pressed",Style.box(Style.Rim,Style.Mint,2,1,4))
		button.hide()
	skip.accessibility_name="立即显示全部物品"
	skip.tooltip_text=skip.accessibility_name
	skip.draw.connect(func():
		for x in [12,23]:
			var at:=Vector2(x,skip.size.y*.5)
			skip.draw_colored_polygon(PackedVector2Array([at+Vector2(0,-7),at+Vector2(10,0),at+Vector2(0,7)]),Style.Gold))
	skip.pressed.connect(_skip_reveal)
	shortcut.accessibility_name="切换物品"
	shortcut.tooltip_text=shortcut.accessibility_name
	shortcut.add_theme_font_size_override("font_size",16)
	shortcut.pressed.connect(cycle_requested.emit)
	stack.add_child(header)
	stack.add_child(HSeparator.new())
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ListSwipe.style(scroll.get_v_scroll_bar())
	scroll.add_child(rows)
	stack.add_child(scroll)
	add_child(stack)
	hide()

func display(box:Fixture, header:Rect2)->void:
	if source != box:
		if source:
			source.item_taken.disconnect(_remove_item)
			source.restocked.disconnect(_rebuild)
		source = box
		if source:
			source.item_taken.connect(_remove_item)
			source.restocked.connect(_rebuild)
			show()
			_rebuild()
		else:
			_clear_rows()
			hide()
	if source:
		position=header.end+Vector2(-size.x,6)

func _sync_skip() -> void:
	for button in buttons.values():
		if button.has_node("Unveil"):return
	skip.hide()

func _skip_reveal() -> void:
	skip.hide()
	for button in buttons.values():
		var cover:=button.get_node_or_null("Unveil") as Unveil
		if cover:cover.uncover()

func _clear_rows() -> void:
	skip.hide()
	if _blocked_tween:_blocked_tween.kill()
	_blocked_item=null
	if _badge_tween:_badge_tween.kill()
	count_badge.modulate=Color.WHITE
	mark(null,-1.0,false)
	full_hint.hide()
	buttons.clear()
	merge_labels.clear()
	swipe.start=Vector2.INF
	scroll.scroll_vertical=0
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()

func _rebuild() -> void:
	_clear_rows()
	for item in source.loot:
		_add_item(item)
	_resize_list()
	reveal(source,rows,source.loot)
	for button in buttons.values():
		var cover:Node=button.get_node_or_null("Unveil")
		if cover:
			skip.show()
			cover.tree_exited.connect(_sync_skip,CONNECT_DEFERRED|CONNECT_ONE_SHOT)

func _remove_item(item: Fixture.Actor.Item) -> void:
	if item==selected:mark(null,-1.0,false)
	var button := buttons[item]
	swipe.start=Vector2.INF
	buttons.erase(item)
	merge_labels.erase(item)
	rows.remove_child(button)
	button.queue_free()
	_resize_list()
	if _badge_tween:_badge_tween.kill()
	_badge_tween=create_tween()
	_badge_tween.tween_property(count_badge,"modulate",Color.WHITE,.36).from(Color(1.9,1.6,1.35))

func _resize_list() -> void:
	title.text=source.title()
	count_badge.text=str(source.loot.size())
	if source.loot.is_empty():
		var empty := Style.label("空",16,Style.Quiet)
		empty.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y=RowHeight
		rows.add_child(empty)
	var count:=clampi(buttons.size(),1,ListSwipe.MaxRows)
	scroll.custom_minimum_size.y=count*(RowHeight+Gap)-Gap
	reset_size()

func show_slot(item:Fixture.Actor.Item,available:bool,bag:Fixture.Actor.Inventory,slot:int)->void:
	var button:=buttons[item]
	# Keep unavailable rows interactive for the reason on tap and for remote use.
	var tint:=Color.WHITE if available else Color(1,1,1,0.58)
	if button.self_modulate!=tint:
		button.self_modulate=tint
		for part in button.get_child(0).get_children():
			if not part is Button:part.modulate=tint
	if not item.stackable():return
	var label:=merge_labels[item]
	if label.visible!=(slot>=0):
		label.visible=slot>=0
		if slot<0:button.accessibility_description=""
	if slot<0:return
	var pocket:=slot>=Fixture.Actor.Inventory.Slot.size()
	var stack:=bag.drag_item(slot)
	var text:=Style.merge_hint(stack,item,Fixture.Actor.pocket_cost() if pocket else 0)
	label.present(text,pocket)
	button.accessibility_description=label.tooltip_text

func mark(item:Fixture.Actor.Item,fraction:float,show_cycle:bool,keyboard:=true)->void:
	shortcut.visible=show_cycle
	var caption:="Z ›" if keyboard else "切换"
	if shortcut.text!=caption:shortcut.text=caption
	if item==selected and progress==fraction:return
	if item != selected:
		if _focus_tween: _focus_tween.kill()
		_focus_flash = 0.0
		if selected: buttons[selected].queue_redraw()
		if selected and item:
			_focus_tween = create_tween()
			_focus_tween.tween_method(_flash_row,1.0,0.0,.2)
	if item and (item!=selected or (progress<0 and fraction>=0)):
		scroll.ensure_control_visible(buttons[item])
		if selected or fraction >= 0:
			var cover := buttons[item].get_node_or_null("Unveil")
			if cover: cover.uncover()
	selected=item
	progress=fraction
	if selected:buttons[selected].queue_redraw()

func _flash_row(light: float) -> void:
	_focus_flash = light
	buttons[selected].queue_redraw()

func pickup_origin(item: Item, fallback: Vector2) -> Vector2:
	var button := buttons[item]
	var icon := button.get_node("ItemRow/Icon") as TextureRect
	var center := icon.get_global_rect().get_center()
	return center if button.is_visible_in_tree() and scroll.get_global_rect().has_point(center) else fallback

func blocked(item:Item)->void:
	if _blocked_tween:_blocked_tween.kill()
	if buttons.has(_blocked_item):buttons[_blocked_item].queue_redraw()
	_blocked_item=item
	_blocked_tween=buttons[item].create_tween()
	_blocked_tween.tween_method(func(t:float):
		_blocked_light=t
		buttons[item].queue_redraw(),1.0,0.0,.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _draw_selection(button:Button,item:Fixture.Actor.Item)->void:
	var bounds:=Rect2(15,0,button.size.x-15,button.size.y)
	if selected==item:
		button.draw_style_box(selected_skin,bounds)
		if _focus_flash > 0:
			var glow := bounds.grow(-2)
			glow.size.x *= 1.0-_focus_flash*.75
			preload("res://factory/night_ui.gd").wash(button,glow,Color(Style.Mint,.26*_focus_flash),Color(Style.Mint,0))
		Style.pickup_pointer(button,2+4*_focus_flash,button.size.y*.5)
	elif button.is_hovered() or button.button_pressed:
		button.draw_style_box(hover_skin,bounds)
	if item==_blocked_item and _blocked_light>0:
		button.draw_rect(bounds.grow(-1),Color("#ff907a",.19*_blocked_light))
		button.draw_rect(bounds.grow(-1),Color("#ff907a",_blocked_light),false,2)
	if selected!=item:return
	if progress>=0:
		button.draw_rect(Rect2(18,button.size.y-5,button.size.x-21,4),Style.Ink)
		var width := (button.size.x-21)*progress
		if width > 0:
			button.draw_rect(Rect2(18,2,width,button.size.y-7),Color(Style.Mint,.11))
			button.draw_rect(Rect2(18,button.size.y-5,width,4),Style.Mint)
			Style.spark(button,Vector2(18+width,button.size.y-4),4,Style.Paper)

func _row_input(event:InputEvent,button:Button,item:Item)->void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		button.accept_event()
		if event.pressed: inspect_requested.emit(source,item)
		return
	var tap:=swipe.tap(button,scroll.get_v_scroll_bar(),event)
	# BaseButton still emits pressed after gui_input accepts an emulated mouse release.
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		reject_tap=event.device==InputEvent.DEVICE_ID_EMULATION and not event.pressed and not tap.is_finite()

func _add_item(item: Fixture.Actor.Item) -> void:
	var button:=Button.new()
	button.flat=true
	button.focus_mode=Control.FOCUS_NONE
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var caption:=item.inventory_label() if item.quantity>1 else item.display_name
	button.tooltip_text="%s · %s · %s" % [caption,item.category_label(),item.rarity_label()]
	button.accessibility_name="拿取"+button.tooltip_text
	button.add_theme_stylebox_override("hover",clear_style)
	button.add_theme_stylebox_override("pressed",clear_style)
	button.draw.connect(_draw_selection.bind(button,item))
	button.gui_input.connect(_row_input.bind(button,item))
	button.pressed.connect(func():
		if not reject_tap:take_requested.emit(source,item))
	if drag_item.is_valid():
		button.set_drag_forwarding(drag_item.bind(button,source,item),Callable(),Callable())
	rows.add_child(button)
	buttons[item] = button
	var row := item_row(caption,item.icon,item.rarity)
	row.name="ItemRow"
	var grade:=row.get_child(-1) as Label
	grade.hide()
	row.get_child(1).text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if item.stackable():
		var merge:=MergeHint.new()
		row.add_child(merge)
		row.move_child(merge,row.get_child_count()-2)
		merge_labels[item]=merge
	elif Style.shows_wear(item):
		var uses:=Control.new()
		uses.mouse_filter=Control.MOUSE_FILTER_IGNORE
		uses.custom_minimum_size.x=58
		uses.draw.connect(func():
			Style.pickup_wear(uses,uses.get_theme_default_font(),item,Vector2(0,uses.size.y*.5),uses.size.x))
		row.add_child(uses)
		row.move_child(uses,row.get_child_count()-2)
	var lens:=DetailWindow.mount_lens(row,func():
		if not reject_tap:inspect_requested.emit(source,item),true)
	lens.name="Inspect"
	lens.accessibility_name="查看"+caption
	lens.gui_input.connect(_row_input.bind(lens,item))
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left=20
	# Leave no pickup strip beyond the inspection button.
	button.custom_minimum_size=Vector2(row.get_combined_minimum_size().x+row.offset_left,RowHeight)

static func item_row(caption: String, art: Texture2D, rarity: int, compact := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",8)
	var icon:=TextureRect.new()
	icon.name="Icon"
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icon.texture=art
	icon.custom_minimum_size=Vector2(28,28) if compact else Vector2(34,34)
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var tint:Color=Style.QualityInk[rarity]
	var name_label:=Style.label(caption,15 if compact else 17,tint)
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if compact: name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	if compact: row.draw.connect(Style.quality_band.bind(row,rarity,true))
	var grade:=Style.label(Item.RARITY_NAMES[rarity],14,tint)
	grade.custom_minimum_size.x=34
	row.add_child(grade)
	return row
