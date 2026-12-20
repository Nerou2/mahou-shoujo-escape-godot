extends Node

# Read-only local HUD. Only the existing room snapshot and avatar are used.
const FIGURE = preload("res://factory/portrait_panel.gd")
const BG = Color("10192b")
const FG = Color("e8edfa")
const SUB = Color("a6b4ce")
const RULE = Color("35445e")
const GOLD = Color("f4d293")
const ENERGY = Color("74e2c5")
var room
var opened := false
var target := 0
var followed = 0
var manual = false
var lens = preload("res://multiplayer/network/watch_detail.gd").new()
var resources
var last_origin = Vector2.ZERO
var last_locks = {}
var waiting_detail = false
var command
var holder
var card
var portrait
var heading
var number
var badge
var bar
var hp
var posture
var action
var count_text
var equipment
var close_button
var turn_button
var facing_back = false
var list
var empty
var cached_rows := []
var last_gear := []
var last_size := Vector2.ZERO
var next_sync := 0
var flip := false
var own_foot
var other_foot
var foot_pending = false


# Reuse the native front mesh, UVs and live leg material in both views.
# There is no separate rear foot layer in the original back illustrations.
class FootDetail:
	extends Button
	static var variants = {}
	var art
	var expanded = false
	var crop
	var zoom
	var summary
	var caption
	var rows = []

	func attach(room, source):
		art = source
		art.add_child(self)
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		z_index = 4
		add_theme_font_override("font", room.font)
		add_theme_font_size_override("font_size", 16)
		room.paint_button(self, false)
		for state in ["normal", "hover", "pressed"]:
			get_theme_stylebox(state).border_color = Color("cfa476")
		caption = room.widget(self, Label.new(), 0, 0, 1, 1, "足部正面   ×", 17, "ffdfa8")
		summary = room.widget(self, Label.new(), 0, 0, 1, 1, "", 16, "f1f5ff")
		for c in [caption, summary]:
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c.add_theme_constant_override("outline_size", 0)
			c.clip_text = true
		crop = Control.new()
		crop.clip_contents = true
		crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(crop)
		zoom = MeshInstance2D.new()
		zoom.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		crop.add_child(zoom)
		art.resized.connect(layout)
		pressed.connect(toggle_focus)
		hide()

	# Increase only the visible difference between the original painted straps
	# and the underlying outfit. Keep the outline, shoes and base art intact.
	func enhance():
		var mat = art.leg_material
		var original = mat.shader
		if not original or original.has_meta("detail13"):
			return
		if not variants.has(original):
			var code = original.code
			var end = code.rfind("}")
			if end < 0 or not code.contains("void fragment() {") or not code.contains("rope_slots"):
				return
			var shader = Shader.new()
			shader.code = (
				code.left(end).replace("void fragment() {", "void fragment() {\n vec4 under_foot = COLOR;")
				+ """
				if (row >= 2180.0 && !wearing_heels && (worn_slots & (row < 2320.0 ? 64 : 128)) != 0
									&& !spread_legs() && COLOR.a > 0.92 && under_foot.a > 0.92) {
								vec3 ink = COLOR.rgb - under_foot.rgb;
								float detail = smoothstep(0.035, 0.13, length(ink));
								COLOR.rgb = clamp(COLOR.rgb + ink * detail * (row < 2320.0 ? 0.48 : 0.85), 0.0, 1.0);
				}
}"""
			)
			if shader.get_shader_uniform_list().is_empty():
				return
			shader.set_meta("detail13", true)
			variants[original] = shader
		var values = {}
		for u in original.get_shader_uniform_list():
			var current = mat.get_shader_parameter(u.name)
			if current != null:
				values[u.name] = current
		mat.shader = variants[original]
		for key in values:
			mat.set_shader_parameter(key, values[key])

	func garment(item):
		if item.kind == 9:
			return "趾铐"
		var rope = item.kind == 19
		var dye = (
			("蓝" if item.navy else ("红" if item.advanced else "浅棕"))
			if rope
			else ("蓝" if item.navy else ("黑" if item.advanced else "红"))
		)
		return dye + ("绳" if rope else "色皮带")

	func refresh(part):
		rows.clear()
		for slot in [&"sole", &"toes"]:
			var it = part.binding_at(slot)
			if it:
				rows.append(["脚掌" if slot == &"sole" else "脚趾", garment(it)])
		if rows.is_empty() or part.is_worn(&"suit"):
			expanded = false
			hide()
			return
		enhance()
		show()
		layout()

	func toggle_focus():
		expanded = not expanded
		layout()

	func layout():
		if not visible or rows.is_empty():
			return
		var frame = art.size
		var labels = []
		var lines = []
		for row in rows:
			labels.append(row[0])
			lines.append("    ".join(row))
		tooltip_text = "" if expanded else "点击放大足部正面"
		text = "" if expanded else "\n".join(labels + ["＋"])
		summary.text = "\n".join(lines)
		for layer_ in [caption, crop, summary]:
			layer_.visible = expanded
		if expanded:
			var w = maxf(80., frame.x - 14.)
			var ratio = maxf(.01, minf((w - 8.) / 270., (frame.y - 110.) / 240.))
			size = Vector2(w, 42. + 240. * ratio + 24. * rows.size())
			position = Vector2(7., frame.y - size.y - 7.)
			caption.position = Vector2(0, 1)
			caption.size = Vector2(w, 34)
			crop.size = Vector2(270., 240.) * ratio
			crop.position = Vector2((w - crop.size.x) * .5, 35.)
			var source = art.figure.surface
			zoom.mesh = source.mesh
			zoom.texture = source.texture
			zoom.material = art.leg_material
			zoom.scale = Vector2.ONE * ratio
			zoom.position = -Vector2(195., 2170.) * ratio
			summary.position = Vector2(0, crop.position.y + crop.size.y)
			summary.size = Vector2(w, 24. * rows.size())
		else:
			size = Vector2(50, 26 + 23 * rows.size())
			position = Vector2(frame.x - size.x - 6., frame.y - size.y - 10.)


const ClothLayer = preload("res://multiplayer/display/cloth_portrait.gd")


func setup(source):
	room = source
	lens.setup(room)
	command = room.stage.get_node("Overlay/Location/CommandPanel")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if room.dungeon:
		return
	own_foot = FootDetail.new()
	own_foot.attach(room, command.portrait)
	room.body.equipment_changed.connect(_queue_foot)
	_foot_changed()


func _queue_foot():
	if foot_pending:
		return
	foot_pending = true
	_foot_changed.call_deferred()


func _foot_changed():
	foot_pending = false
	if is_instance_valid(own_foot) and is_instance_valid(room.body):
		own_foot.refresh(room.body)
		ClothLayer.sync_local(command, room.body)


func contains_point(point: Vector2) -> bool:
	return opened and is_instance_valid(card) and card.get_global_rect().has_point(point)


func follow(id):
	if followed != id:
		followed = id
		manual = false
		if not id:
			close_view()
			return
	if not id or (manual and opened) or (opened and id == target):
		return
	if room.leaving.visible or room.typing or get_tree().paused:
		return
	open_player(id, true)


func back():
	if not opened:
		return
	if manual and followed and followed != target:
		manual = false
		follow(followed)
	elif room.dungeon:
		room.expedition.watch._toggle()
	elif room.in_shadow() and not manual and room.shadow.data.has("arena"):
		room.shadow.arena.watch(1)
		follow(room.shadow.arena.watched)
	elif room.in_shadow() and room.shadow.watched:
		room.shadow.home_view()
	else:
		close_view()


func reset_follow():
	followed = 0
	close_view()


func open_player(id: int, automatic = false):
	if not room.states.has(id) or room.me == 0 or get_tree().paused:
		return
	if id != room.me and not room.actors.has(id):
		return
	if room.in_shadow() and not room.shadow.may_view(id, automatic):
		return
	if not is_instance_valid(card):
		_build()
	holder.layer = 112 if room.in_shadow() or room.dungeon else 103
	manual = not automatic
	close_button.text = ("返回" if room.touch_ui else "返回   Esc")
	if followed:
		if manual and followed != id:
			close_button.text = "回到观战"
		elif room.dungeon:
			close_button.text = "回到出口"
		elif room.in_shadow() and room.shadow.data.has("arena"):
			close_button.text = "下一位"
		else:
			close_button.text = "回到自己"
	if target != id:
		other_foot.expanded = false
	lens.select(id)
	last_locks = {}
	waiting_detail = false
	target = id
	facing_back = false
	last_gear = []
	flip = true
	last_size = Vector2.ZERO
	opened = true
	holder.visible = true
	portrait.process_mode = Node.PROCESS_MODE_INHERIT
	_layout()
	_update()
	next_sync = Time.get_ticks_msec() + 100
	set_process(true)


func close_view():
	if not opened:
		return
	opened = false
	manual = false
	target = 0
	lens.select(0)
	holder.visible = false
	portrait.process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)


func _process(_delta):
	if (
		not is_instance_valid(command)
		or not room.states.has(target)
		or (target != room.me and not room.actors.has(target))
	):
		close_view()
		return
	if room.in_shadow() and not room.shadow.may_view(target, not manual):
		close_view()
		return
	if get_tree().paused or not command.is_visible_in_tree() or room.orig.trying or room.leaving.visible:
		close_view()
		return
	if Time.get_ticks_msec() >= next_sync:
		next_sync = Time.get_ticks_msec() + 100
		if command.side.size != last_size or command.side.get_global_rect().position != last_origin:
			_layout()
		_update()


func _block(parent, col):
	var c = ColorRect.new()
	c.color = col
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func _rect(c, x, y, w, h):
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)
	return c


func _label(parent, sz, col = FG, align = HORIZONTAL_ALIGNMENT_LEFT):
	var l = Label.new()
	parent.add_child(l)
	l.add_theme_font_override("font", room.font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _meter(parent, col):
	var floor_ = _block(parent, RULE)
	var stripe = _block(floor_, col)
	stripe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return floor_


func _fill(gauge, ratio):
	gauge.get_child(0).anchor_right = clampf(float(ratio), 0., 1.)


func _build():
	holder = CanvasLayer.new()
	holder.layer = 103
	add_child(holder)
	card = _block(holder, BG)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.clip_contents = true
	badge = _block(card, GOLD)
	number = _label(badge, 19, BG, HORIZONTAL_ALIGNMENT_CENTER)
	heading = _label(card, 22)
	close_button = Button.new()
	card.add_child(close_button)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.text = ("返回" if room.touch_ui else "返回   Esc")
	close_button.add_theme_font_override("font", room.font)
	close_button.add_theme_font_size_override("font_size", 16)
	close_button.add_theme_color_override("font_color", FG)
	for k in ["normal", "hover", "pressed"]:
		var box = StyleBoxFlat.new()
		box.bg_color = Color("253652") if k == "normal" else Color("42597f")
		box.set_corner_radius_all(5)
		close_button.add_theme_stylebox_override(k, box)
	close_button.pressed.connect(back)
	portrait = FIGURE.new()
	card.add_child(portrait)
	portrait.framed = true
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.set_process_input(false)
	other_foot = FootDetail.new()
	other_foot.attach(room, portrait)
	turn_button = room.button(card, 0, 0, 100, 34, "看背面", _turn)
	room.paint_button(turn_button, false)
	turn_button.add_theme_font_size_override("font_size", 16)
	hp = _label(card, 18, ENERGY)
	posture = _label(card, 17, SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	bar = _meter(card, ENERGY)
	action = _label(card, 17)
	resources = _label(card, 16, ENERGY)
	count_text = _label(card, 16, GOLD)
	equipment = ScrollContainer.new()
	card.add_child(equipment)
	equipment.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	equipment.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	equipment.focus_mode = Control.FOCUS_NONE
	list = VBoxContainer.new()
	equipment.add_child(list)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	empty = _label(card, 18, SUB)


func _layout():
	var r = command.side.get_global_rect()
	last_size = r.size
	last_origin = r.position
	var inset = maxf(0., 58. - r.position.y)
	r.position.y += inset
	r.size.y -= inset
	card.position = r.position
	card.size = r.size
	var w = r.size.x
	var h = r.size.y
	_rect(badge, 14, 14, 49, 32)
	_rect(number, 0, 0, 49, 32)
	_rect(heading, 76, 7, w - 201, 46)
	_rect(close_button, w - 110, 12, 96, 36)
	var pw = minf((h - 110) * .30, w * .40)
	var ph = pw / .30
	_rect(portrait, 0, 60 + (h - 110 - ph) * .5, pw, ph)
	_rect(turn_button, 10, h - 46, maxf(80., pw - 18), 34)
	var left = ceilf(pw) + 15
	var cw = w - left - 14
	_rect(hp, left, 71, cw - 74, 32)
	_rect(posture, left + cw - 74, 71, 74, 32)
	_rect(bar, left, 110, cw, 7)
	_rect(action, left, 122, cw, 30)
	_rect(resources, left, 151, cw, 29)
	_rect(count_text, left, 181, cw, 28)
	_rect(equipment, left, 213, cw, h - 226)
	_rect(empty, left, 230, cw, 36)


func _row(slot_name, title):
	var row = Control.new()
	row.custom_minimum_size = Vector2(0, 76)
	list.add_child(row)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label = _label(row, 17)
	var pos_label = _label(row, 15, SUB)
	var value = _label(row, 15, FG, HORIZONTAL_ALIGNMENT_RIGHT)
	var thin = _meter(row, GOLD)
	name_label.text = title
	pos_label.text = slot_name
	for item in [name_label, pos_label, value, thin]:
		item.anchor_right = 1.
	name_label.offset_top = 3
	name_label.offset_bottom = 31
	pos_label.offset_top = 29
	pos_label.offset_bottom = 54
	pos_label.offset_right = -90
	value.anchor_left = 1.
	value.offset_left = -94
	value.offset_top = 29
	value.offset_bottom = 54
	thin.offset_top = 60
	thin.offset_bottom = 64
	thin.offset_right = -2
	return [value, thin]


func _turn():
	if not opened or not room.states.has(target):
		return
	var p = room.stage.player if target == room.me else room.actors.get(target)
	if not is_instance_valid(p) or not is_instance_valid(p.body):
		return
	facing_back = not facing_back
	_face(p.body)


func _face(part):
	var rear = portrait.back_slot(part)
	turn_button.visible = not rear.is_empty()
	facing_back = facing_back and turn_button.visible
	turn_button.text = "看正面" if facing_back else "看背面"
	portrait.show_facing(part, &"", FIGURE.Facing.BACK if facing_back else FIGURE.Facing.FRONT, rear)


func _rebuild(s, part):
	var keep = equipment.scroll_vertical if not flip else 0
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	cached_rows.clear()
	portrait.show_equipment(part)
	other_foot.refresh(part)
	_face(part)
	portrait.refresh_expression(part)
	ClothLayer.sync(portrait, part)
	last_gear = s[4].duplicate(true)
	flip = false
	var shared = false
	for row in last_gear:
		var idx = row[0]
		if idx < 0 or idx >= room.slots.size():
			continue
		var slot = room.slots[idx]
		if slot == &"upper_rope":
			continue
		var region = room.slot_title(slot)
		if row[1] in [4, 28]:
			if shared:
				continue
			shared = true
			region = "股间 · 联动"
		var item = room.gear.item_at(part, slot)
		var item_name = item.display_name if item else "拘束具"
		for pair in room.catalog.get(slot, []):
			if pair[0] == row.slice(1):
				item_name = pair[1]
				break
		if room.dungeon and (last_locks.has(str(slot)) or (slot == &"suit" and last_locks.has("suit_back"))):
			item_name += "  ·  有锁"
		cached_rows.append([idx, _row(region, item_name)])
	empty.visible = cached_rows.is_empty()
	empty.text = "当前未穿戴拘束具"
	count_text.text = "已穿戴  %d 件    /    耐久" % cached_rows.size()
	equipment.set_deferred("scroll_vertical", keep)


func _update():
	var s = room.states[target]
	var p = room.stage.player if target == room.me else room.actors[target]
	if not is_instance_valid(p) or not is_instance_valid(p.body):
		close_view()
		return
	var shown = room.shadow.disguise.display(target) if room.in_shadow() else target
	var color: Color = room.player_color(shown)
	if room.dungeon:
		var locks = room.expedition.help.locks.get(target, {})
		if last_locks != locks:
			last_locks = locks.duplicate(true)
			flip = true
		var basic = s
		var d = lens.detail
		var waiting = d.size() != 6
		if waiting_detail != waiting:
			waiting_detail = waiting
			flip = true
		s = [
			basic[0],
			basic[1],
			basic[2],
			(not basic[10]) if waiting else d[5],
			[] if waiting else d[2],
			basic[5],
			basic[6],
			basic[7],
			false,
			-1 if waiting else d[4],
			{} if waiting else d[3]
		]
		# Only the inert remote puppet is populated, never the local body or inventory.
		if flip or last_gear != s[4]:
			room.gear.restore(p.body, s[4])
		if flip or p.get_meta("watch_amounts", {}) != s[10]:
			room.gear.apply_wear(p.body, s[10])
			p.set_meta("watch_amounts", s[10])
		if waiting:
			var info = PackedStringArray()
			for key in basic[4]:
				info.append(room.slot_title(StringName(key)))
			empty.text = "、".join(info) if info else "暂无装备信息"
	badge.color = color
	number.add_theme_color_override("font_color", FG if color.get_luminance() < .32 else BG)
	number.text = "P%d" % shown
	heading.text = ("观战中    " if followed and not manual else "玩家状态    ") + str(room.nickname(shown))
	var stats43 = lens.detail
	if target == room.me:
		stats43 = lens._levels()
	resources.text = "魔力 %d     快感 %d" % [stats43[0], stats43[1]] if stats43.size() >= 2 else ""
	hp.text = "体力  %d / %d" % [int(s[6]), int(s[7])]
	_fill(bar, s[6] / maxf(1., s[7]))
	posture.text = (
		"倒地"
		if s[8]
		else ["站立", "坐下", "匍匐" if room.stage.player.marker.pixel_mode else "仰躺", "蹲下"][clampi(int(s[5]), 0, 3)]
	)
	var messages = []
	if room.in_shadow() and room.shadow.data.phase == "play" and room.shadow.reason(target) != "":
		messages.append(str(room.shadow.reason(target)))
	if s[8]:
		messages.append("恢复体力中")
	elif s[9] >= 0 and s[9] < room.slots.size():
		messages.append("正在挣扎 · " + room.slot_title(room.slots[s[9]]))
	if s[3]:
		messages.append("手部受限")
	if messages.is_empty():
		messages.append("手部自由")
	action.text = "    ".join(messages)
	action.add_theme_color_override("font_color", GOLD if s[8] or s[3] or s[9] >= 0 else FG)
	if waiting_detail:
		if flip:
			_rebuild(s, p.body)
			empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			empty.size.y = maxf(60., card.size.y - 248.)
		count_text.text = "等待装备详情…" if Time.get_ticks_msec() - lens.waiting_since < 2300 else "队友未提供装备详情"
		portrait.hide()
		turn_button.hide()
		return
	portrait.show()
	if flip or last_gear != s[4]:
		_rebuild(s, p.body)
	for pair in cached_rows:
		var stats = s[10].get(pair[0], [])
		if stats.size() != 2:
			continue
		pair[1][0].text = "%d / %d" % [ceili(stats[0]), ceili(stats[1])]
		_fill(pair[1][1], float(stats[0]) / maxf(1., stats[1]))
