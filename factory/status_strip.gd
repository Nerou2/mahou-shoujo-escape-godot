extends Control

signal count_changed
signal contact_changed(slot: StringName)

const Catalog := preload("res://player/status_effect.gd")
const Id := Catalog.Id
const Atlas := preload("res://factory/art/commands/status_atlas.png")
const Buffs := preload("res://factory/art/commands/buff_symbols.svg")
const CommandFace := preload("res://factory/command_face.gd")
const Build := preload("res://player/talent_build.gd")
static var SpellBuffs: Array = Build.SPELLS.filter(func(spell): return not spell.status_text.is_empty())
static var first_trait := Catalog.NAMES.size()
static var first_spell := first_trait + Build.TRAITS.size()
static var first_skill := first_spell + SpellBuffs.size()
const Skills := Build.Skills
static var skill_ids := Skills.NAMES.keys()
static var skill_bits: Dictionary[StringName, int] = {}

const Firearms := preload("res://factory/art/commands/firearms.svg")
const SkillIcons := preload("res://factory/art/commands/skills.svg")
const Style := preload("res://factory/interface_finish.gd")
const SidebarIconSize := 42
const SheetIconSize := 46
const IconGap := 6
const RailIconSize := 36
const RailMinSize := 32
const RailGap := 3
const ToleranceInk := Color("#9edfff")
const ToleranceRanks := ["", "Ⅰ", "Ⅱ", "Ⅲ"]
var rail_edge := RailIconSize
var effect_count := 0
var buttons: Array[Button] = []
var icons := FlowContainer.new()
const Mirror := preload("res://items/catalog.gd").MIRROR
var mirror := Button.new()
var caption := Label.new()
var selected := -1
var hovered := -1
var named := -1
var shown_count := -1
var caption_width := 0
var active_mask := -1
var active_skills := 0
var equipment_mask := 0
var contact_marks: Dictionary[StringName, Vector2i] = {}
var _occupied: Array[StringName] = []
var _wet_times: Dictionary[StringName, int] = {}
var _wet_seconds := 0
var _contact_mask := 0
var _contact_delay := 0.0
var _points := Vector3i(-1,-1,-1)
var _traits := 0
var _skill_revision := -1
var _skill_count := -1
var _equipped := 0
var sidebar := false
var sheet
var actor

static func _static_init() -> void:
	SpellBuffs.make_read_only()
	for i in skill_ids.size():
		skill_bits[skill_ids[i]] = 1 << i

# Equipment and penalties keep their illustrated atlas. The new atlas starts
# with environmental effects in Id order, followed by the six build traits.
static func status_icon(index: int) -> AtlasTexture:
	if index >= first_skill or index == Id.SAGE:
		if index >= first_skill and skill_ids[index-first_skill] == &"projection": return CommandFace.spell_texture(Build.DECOY)
		if index >= first_skill and skill_ids[index-first_skill] == &"bolt_mastery": return CommandFace.spell_texture(Build.BOLT)
		if index >= first_skill and skill_ids[index-first_skill] == &"miracle":
			var star := AtlasTexture.new()
			star.atlas = preload("res://factory/art/miracle_icon.svg")
			star.region = Rect2(0,0,96,96)
			return star
		if index >= first_skill and skill_ids[index-first_skill] == &"firearms":
			var badge := AtlasTexture.new()
			badge.atlas = Firearms
			badge.region = Rect2(768,0,128,128)
			return badge
		var cell_index := 25 if index == Id.SAGE else index-first_skill
		var icon := AtlasTexture.new()
		icon.atlas = SkillIcons
		icon.region = Rect2(cell_index*64,0,64,64)
		icon.filter_clip = true
		return icon
	if index >= first_spell:
		return CommandFace.spell_texture(SpellBuffs[index - first_spell])
	var atlas := AtlasTexture.new()
	if index >= Catalog.FIRST_EFFECT and index < first_trait:
		var id: StringName = Catalog.effect_ids[index - Catalog.FIRST_EFFECT]
		if id == &"mana_strong": id = &"mana"
		atlas.atlas = load("res://mods/hypnosis/icons/%s.svg" % id)
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index == Id.HYPNOSIS:
		atlas.atlas = preload("res://mods/hypnosis/spiral.svg")
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index == Id.ENERGY:
		atlas.atlas = preload("res://items/catalog.gd").make(&"energy_pouch").icon
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index >= Id.ROUGH and index <= Id.WET:
		atlas.atlas = preload("res://factory/art/commands/environment_support.svg")
		atlas.region = Rect2((index-Id.ROUGH)*64,0,64,64)
		atlas.filter_clip = true
		return atlas
	if index == Id.NECK_PRESSURE:
		atlas.atlas = preload("res://factory/art/commands/neck_pressure.svg")
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index == Id.BREATHLESS:
		atlas.atlas = preload("res://factory/art/commands/breathless.svg")
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index == Id.OVERDRIVE:
		atlas.atlas = preload("res://factory/art/commands/overdrive.svg")
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index == Id.TINGLE:
		atlas.atlas = preload("res://items/vibration_ring.svg")
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index == Id.MARK:
		atlas.atlas = preload("res://factory/art/commands/trap_mark.svg")
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	if index == Id.THIN_HOOK:
		atlas.atlas = preload("res://factory/art/commands/thin_hook_buff.svg")
		atlas.region = Rect2(Vector2.ZERO, atlas.atlas.get_size())
		return atlas
	var buff := index >= Id.CORNER
	atlas.atlas = Buffs if buff else Atlas
	var columns := 5 if buff else 7
	var cell := index - Id.CORNER if buff else index
	if index >= first_trait: cell -= first_trait - Id.THIN_HOOK
	var tile := atlas.atlas.get_width() / float(columns)
	atlas.region = Rect2((cell % columns) * tile, floorf(cell / float(columns)) * tile, tile, tile)
	atlas.filter_clip = true
	return atlas

func setup(inspector: Control) -> void:
	sheet = inspector
	actor = sheet.actor
	process_priority = -1
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icons)
	icons.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	icons.minimum_size_changed.connect(update_minimum_size)
	resized.connect(_fit_icons)
	var overlay := Node2D.new()
	add_child(overlay)
	overlay.z_index = 2
	caption.add_theme_color_override("font_color",Style.Paper)
	caption.add_theme_font_size_override("font_size",15)
	caption.add_theme_stylebox_override("normal",Style.box(Style.Inset,Style.Edge,8,5,4))
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(caption)
	overlay.add_child(mirror)
	mirror.hide()
	mirror.custom_minimum_size.y = 40
	mirror.add_theme_font_size_override("font_size", 15)
	mirror.add_theme_stylebox_override("normal", Style.box(Color("#214467"), Color("#73cbff"), 6, 4, 5))
	mirror.add_theme_stylebox_override("hover", Style.box(Color("#30628c"), Color("#9be6ff"), 6, 4, 5))
	mirror.add_theme_stylebox_override("disabled", Style.box(Style.Inset, Style.Edge, 6, 4, 5))
	mirror.pressed.connect(_use_mirror)
	actor.inventory.changed.connect(_sync_mirror)
	caption.hide()
	icons.add_theme_constant_override("h_separation",IconGap)
	icons.add_theme_constant_override("v_separation",IconGap)
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var names: Array = Catalog.NAMES + Build.TRAITS
	for spell in SpellBuffs:
		names.append(spell.resource_name)
	names.append_array(Skills.NAMES.values())
	var illustration := StyleBoxEmpty.new()
	var environment := Style.box(Color("#24334e"),Color("#48658a"),4,4,7)
	var boon := Style.box(Color("#2d2b4c"),Color("#565580"),4,4,7)
	var hover := Style.box(Color("#39435d"),Color("#91a8d9"),4,4,7)
	var on := Style.box(Color("#444264"),Style.Highlight,4,4,7)
	for i in names.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2.ONE * SheetIconSize
		b.toggle_mode = true
		b.icon = status_icon(i)
		b.expand_icon = true
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var base: StyleBox = illustration
		if i >= Id.CORNER:
			base = environment if i < first_trait and i != Id.SAGE else boon
		b.add_theme_stylebox_override("normal",base)
		b.add_theme_stylebox_override("hover",hover)
		b.add_theme_stylebox_override("pressed",on)
		b.add_theme_stylebox_override("hover_pressed",on)
		b.accessibility_name = names[i]
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(_choose.bind(i))
		b.mouse_entered.connect(_hover.bind(i, true))
		b.mouse_exited.connect(_hover.bind(i, false))
		b.focus_entered.connect(_show_name)
		b.focus_exited.connect(_show_name, CONNECT_DEFERRED)
		if i == Id.THIN_HOOK: b.draw.connect(_draw_hook_wear.bind(b))
		if i == Id.AFTERGLOW: b.draw.connect(_draw_tolerance.bind(b))
		if i in [Id.CORNER,Id.SCREW,Id.ROUGH,Id.FRICTION,Id.LIP,Id.WET]:
			b.draw.connect(_draw_contact.bind(b,i))
		icons.add_child(b)
		buttons.append(b)
	actor.body.equipment_changed.connect(_equipment_changed)
	_equipment_changed()

func set_sidebar(enabled: bool, rail := false) -> void:
	sidebar = enabled
	icons.vertical = rail
	icons.layout_direction = Control.LAYOUT_DIRECTION_RTL if rail else Control.LAYOUT_DIRECTION_INHERITED
	icons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT if rail else Control.PRESET_TOP_WIDE)
	icons.add_theme_constant_override("v_separation",RailGap if rail else IconGap)
	size_flags_vertical = Control.SIZE_FILL
	if not enabled: custom_minimum_size.y = 0.0
	visible = sidebar or active_mask != 0 or active_skills != 0
	update_minimum_size()
	_fit_icons()

func _get_minimum_size() -> Vector2:
	if sidebar or not is_instance_valid(icons):
		return Vector2.ZERO
	return icons.get_combined_minimum_size()

# Use full-size icons unless a small reduction saves a whole column.
func rail_size(height: float) -> Vector2:
	var capacity := maxi(1,floori((height + RailGap) / (RailMinSize + RailGap)))
	var columns := ceili(float(effect_count) / capacity)
	var rows := ceili(float(effect_count) / columns)
	var step := clampi(floori((height + RailGap) / rows), RailMinSize + RailGap, RailIconSize + RailGap)
	rail_edge = step - RailGap
	return Vector2(columns,rows)*step - Vector2.ONE*RailGap

func _fit_icons() -> void:
	var edge := SheetIconSize
	var gap := IconGap
	if icons.vertical:
		edge = rail_edge
		gap = RailGap
	elif sidebar:
		var count := effect_count
		if count == 0 or size.x < 1 or size.y < 1:
			return
		# Fit whole columns to the sidebar before choosing the largest usable square.
		var width := floori(size.x)
		var full_row := ceili(float(width + IconGap) / (SidebarIconSize + IconGap))
		var used_columns := mini(count, full_row)
		edge = 0
		for columns in range(used_columns, count + 1):
			var rows := ceili(float(count) / columns)
			var w := (float(width) - (columns - 1) * IconGap) / columns
			var h := (size.y - (rows - 1) * IconGap) / rows
			var candidate := mini(SidebarIconSize, floori(minf(w, h)))
			if candidate > edge:
				edge = candidate
				used_columns = columns
		edge = maxi(1, edge)
		if used_columns >= full_row and used_columns > 1:
			gap = maxi(IconGap, floori(float(width - used_columns * edge) / (used_columns - 1)))
	icons.add_theme_constant_override("h_separation", gap)
	for button in buttons:
		button.custom_minimum_size = Vector2.ONE * edge

func _equipment_changed() -> void:
	shown_count = -1
	equipment_mask = 0
	_occupied.clear()
	for slot: StringName in sheet.points:
		if actor.body.effective_binding_at(slot): _occupied.append(slot)
	for id in actor.body.active_effects:
		equipment_mask |= 1 << id
	_refresh()

func _process(delta: float) -> void:
	_contact_delay -= delta
	_refresh(_contact_delay <= 0.0)
	if caption.visible:
		_place_name()

# The grid and the strip share a visual sample. Actions still test contact live.
func _sample_contacts() -> void:
	_contact_delay = .08
	var nearby: bool = not _occupied.is_empty() and actor.surface_source != null and actor.surface_source.has_surface_nearby()
	var wet: bool = actor.body.has_wet_ropes()
	if not nearby and not wet and not _contact_mask: return
	var marks: Dictionary[StringName,Vector2i] = {}
	var timers: Dictionary[StringName,int] = {}
	var longest := 0
	_contact_mask = 0
	for slot in _occupied:
		if wet:
			var piece = actor.body.binding_at(slot)
			if piece and piece.wet_left > 0.0:
				timers[slot] = ceili(piece.wet_left)
				longest = maxi(longest,timers[slot])
				_contact_mask |= 1 << Id.WET
		if not nearby: continue
		var bonus: Vector2i = actor.surface_bonus_at(slot)
		if bonus == Vector2i.ZERO: continue
		marks[slot] = bonus
		if bonus.x: _contact_mask |= 1 << (Id.ROUGH if bonus.x == 3 else Id.CORNER)
		if bonus.y: _contact_mask |= 1 << (Id.LIP if bonus.y == 3 else Id.FRICTION)
	if longest != _wet_seconds:
		_wet_seconds = longest
		buttons[Id.WET].queue_redraw()
	if timers != _wet_times:
		_wet_times = timers
		if named == Id.WET: shown_count = -1
	if marks == contact_marks: return
	var previous := contact_marks
	contact_marks = marks
	for slot in previous:
		if not marks.has(slot): contact_changed.emit(slot)
	for slot in marks:
		if previous.get(slot) != marks[slot]: contact_changed.emit(slot)
	if named in [Id.CORNER,Id.ROUGH,Id.FRICTION,Id.LIP]: shown_count = -1

func _contact_detail(index: int) -> String:
	var names := PackedStringArray()
	for slot in _occupied:
		var value := contact_marks.get(slot,Vector2i.ZERO) as Vector2i
		match index:
			Id.ROUGH:
				if value.x != 3: continue
			Id.FRICTION:
				if value.y != 2: continue
			Id.LIP:
				if value.y != 3: continue
			Id.CORNER:
				if value.x != 2 and not actor.has_sharp_corner(slot): continue
			Id.SCREW:
				if not actor.has_protruding_screw(slot): continue
			Id.WET:
				if not _wet_times.has(slot): continue
		var label := tr(sheet.names_by_point.get(slot,""))
		if index == Id.WET: label += tr(" %d 秒") % _wet_times[slot]
		names.append(label)
	return tr("、").join(names)

func _draw_contact(button: Button, index: int) -> void:
	var edge := minf(button.size.x,button.size.y)
	if edge < 22: return
	var ink := Style.Mint if index in [Id.FRICTION,Id.LIP] else Style.Gold
	var number := "+2" if index in [Id.FRICTION,Id.CORNER] else "+3"
	if index == Id.WET:
		ink = ToleranceInk
		number = str(_wet_seconds)
	var font := button.get_theme_font("font")
	var height := roundi(edge * .35)
	var width := ceili(font.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,height).x) + 5
	var badge := Rect2(button.size-Vector2(width,height+3), Vector2(width,height+3))
	button.draw_rect(badge,Style.Ink)
	button.draw_string(font,badge.position+Vector2(0,height),number,HORIZONTAL_ALIGNMENT_CENTER,width,height,ink)

func _refresh(sample := true) -> void:
	var build: Build = actor.build
	if _points != build.points:
		_points = build.points
		_traits = 0
		for i in 3:
			for tier in 2:
				if _points[i] >= 5*(tier+1): _traits |= 1 << (first_trait+i*2+tier)
	var mask := equipment_mask | _traits
	# Replacing the saved loadout also bumps the revision, even at equal size.
	if _skill_revision != build.skill_revision or _skill_count != build.skills.size():
		_skill_revision = build.skill_revision
		_skill_count = build.skills.size()
		_equipped = 0
		for id in build.skills:
			if build.skills[id]: _equipped |= skill_bits.get(id, 0)
	var skills := _equipped
	if not actor.focus_active: skills &= ~skill_bits[&"focus"]
	if not actor.home_rank: skills &= ~skill_bits[&"home"]
	if skills & skill_bits[&"breath"] and actor.breathing_bonus() <= 0: skills &= ~skill_bits[&"breath"]
	if actor.techniques.gun_rank: skills &= ~skill_bits[&"wave"]
	else: skills &= ~skill_bits[&"firearms"]
	if actor.sage_ready: mask |= 1 << Id.SAGE
	if actor.exhausted: mask |= 1 << Id.EXHAUSTED
	if actor.pleasure.penalty()>0: mask |= 1 << Id.AROUSAL
	if actor.pleasure.lock_left>0: mask |= 1 << Id.CLIMAX
	if actor.pleasure.after_left>0: mask |= 1 << Id.AFTERGLOW
	if actor.pleasure.tolerance_level or _tolerance_level: _sync_tolerance()
	var item = actor.body.effective_binding_at(sheet.selected)
	if item and item.oiled_slips>0: mask |= 1 << Id.OIL
	if actor.is_inside_tree() and actor.has_back_support(): mask |= 1 << Id.BRACED
	if actor.has_protruding_screw(): mask |= 1 << Id.SCREW
	if actor.has_sharp_corner(): mask |= 1 << Id.CORNER
	if sample: _sample_contacts()
	mask |= _contact_mask
	if actor.pleasure.marked: mask |= 1 << Id.MARK
	if actor.overdrive_left > 0.0: mask |= 1 << Id.OVERDRIVE
	if actor.hypnosis.value > 0: mask |= 1 << Id.HYPNOSIS
	for i in Catalog.effect_ids.size():
		if actor.hypnosis.has_effect(Catalog.effect_ids[i]): mask |= 1 << (Catalog.FIRST_EFFECT + i)
	if actor.energy_left > 0.0: mask |= 1 << Id.ENERGY
	var hook = _active_hook()
	if hook:
		mask |= 1 << Id.THIN_HOOK
		var ratio: float = hook.remaining / hook.CAPACITY[hook.quality]
		if _hook_ratio != ratio:
			_hook_ratio = ratio
			buttons[Id.THIN_HOOK].queue_redraw()
	for i in SpellBuffs.size():
		var spell = SpellBuffs[i]
		if _spell_count(spell) > 0 or (spell == Build.MUSCLE and actor.muscle_active):
			mask |= 1 << (first_spell + i)
	if mask == active_mask and skills == active_skills:
		if named == Id.HYPNOSIS or named >= first_spell or named in [Id.NECK_PRESSURE, Id.INTERFERENCE, Id.EXHAUSTED, Id.AROUSAL, Id.CLIMAX, Id.OIL, Id.THIN_HOOK, Id.MARK, Id.AFTERGLOW, Id.TINGLE, Id.OVERDRIVE, Id.ENERGY, Id.CORNER, Id.SCREW, Id.ROUGH, Id.FRICTION, Id.LIP, Id.WET]:
			_update_caption()
		return
	if mask != active_mask:
		for i in first_skill:
			if active_mask == -1 or (mask ^ active_mask) & (1 << i):
				buttons[i].visible = (mask & (1 << i)) != 0
	if skills != active_skills or active_mask == -1:
		for i in skill_ids.size():
			if active_mask == -1 or (skills ^ active_skills) & (1 << i):
				buttons[first_skill+i].visible = (skills & (1 << i)) != 0
	active_mask = mask
	active_skills = skills
	var count := 0
	for button in buttons:
		if button.visible: count += 1
	if effect_count != count:
		effect_count = count
		count_changed.emit()
	if selected >= 0 and not buttons[selected].visible:
		buttons[selected].set_pressed_no_signal(false)
		selected = -1
	if hovered >= 0 and not buttons[hovered].visible:
		hovered = -1
	visible = sidebar or mask != 0 or skills != 0
	_fit_icons()
	_show_name()

func clear_selection() -> void:
	if selected >= 0:
		buttons[selected].set_pressed_no_signal(false)
		buttons[selected].release_focus()
		selected = -1
	hovered = -1
	_show_name()

func _choose(i: int) -> void:
	if selected >= 0 and selected != i:
		buttons[selected].set_pressed_no_signal(false)
	selected = i if buttons[i].button_pressed else -1
	_show_name()

func _hover(i: int, entered: bool) -> void:
	if entered:
		hovered = i
	elif hovered == i:
		hovered = -1
	_show_name()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and named >= 0:
		_show_name()

func mirror_hit(point: Vector2) -> bool:
	return mirror.is_visible_in_tree() and mirror.get_global_rect().has_point(point)

func _sync_mirror() -> void:
	mirror.visible = named == selected and named >= Catalog.FIRST_EFFECT and named < first_trait
	if not mirror.visible: return
	mirror.disabled = actor.inventory.find_supply(Mirror) < 0
	mirror.text = tr("未携带清醒之镜" if mirror.disabled else "使用清醒之镜")

func _use_mirror() -> void:
	if not mirror.is_visible_in_tree() or selected != named or named < Catalog.FIRST_EFFECT or named >= first_trait: return
	var id: StringName = Catalog.effect_ids[named - Catalog.FIRST_EFFECT]
	if not actor.hypnosis.has_effect(id) or not actor.inventory.consume_supply(Mirror): return
	actor.hypnosis.remove_effect(id)
	clear_selection()
	_refresh(false)

func _show_name() -> void:
	named = hovered
	if named < 0:
		named = buttons.find(get_viewport().gui_get_focus_owner() as Button)
	if named < 0 or not buttons[named].visible:
		named = selected
	_sync_mirror()
	caption.visible = named >= 0
	if caption.visible:
		shown_count = -1
		_update_caption()
		_place_name()

func _spell_count(spell: Resource) -> int:
	if spell == Build.MUSCLE: return actor.muscle_uses
	if spell == Build.INVISIBLE: return ceili(actor.invisible_left)
	if spell == Build.CALM: return ceili(actor.pleasure.calm_left)
	return 0

var _hook_ratio := -1.0
var _tolerance_level := 0
var _tolerance_tick := 0

func _sync_tolerance() -> void:
	# Keep the ring independent of the longer, variable afterglow timer.
	var level: int = actor.pleasure.tolerance_level
	var tick := ceili(actor.pleasure.tolerance_left * 10.0)
	if level == _tolerance_level and tick == _tolerance_tick: return
	if named == Id.AFTERGLOW and (level != _tolerance_level or ceili(tick / 10.0) != ceili(_tolerance_tick / 10.0)):
		shown_count = -1
	_tolerance_level = level
	_tolerance_tick = tick
	buttons[Id.AFTERGLOW].queue_redraw()

func _draw_tolerance(button: Button) -> void:
	if not _tolerance_level: return
	var center := button.size * 0.5
	var radius := minf(center.x, center.y) - 2.0
	if radius < 1.0: return
	var duration: float = actor.pleasure.TOLERANCE_SECONDS[_tolerance_level]
	var fraction := clampf(_tolerance_tick / (10.0 * duration), 0.0, 1.0)
	button.draw_arc(center, radius, -PI/2, TAU-PI/2, 48, Style.Ink, 3, true)
	button.draw_arc(center, radius, -PI/2, TAU*fraction-PI/2, 48, ToleranceInk, 2, true)
	var badge := minf(9.0, radius * 0.46)
	var at := button.size - Vector2.ONE * badge
	button.draw_circle(at, badge, Style.Ink, true, -1, true)
	button.draw_circle(at, badge - 1, ToleranceInk, true, -1, true)
	for i in _tolerance_level:
		var x := at.x + (i - (_tolerance_level - 1) * 0.5) * badge * 0.39
		button.draw_line(Vector2(x, at.y - badge * 0.5), Vector2(x, at.y + badge * 0.5), Style.Ink, badge * 0.2, true)

func _active_hook():
	if actor.zipper_hook: return actor.zipper_hook
	var part = actor.body.binding_at(_assisted_slot())
	return part.assist_hook if part else null

func _draw_hook_wear(button: Button) -> void:
	var hook = _active_hook()
	if not hook: return
	var at := button.size * 0.5
	var radius := minf(at.x,at.y) - 2.0
	if radius < 1: return
	button.draw_arc(at,radius,-PI/2,TAU-PI/2,48,Color("#151c2f"),3,true)
	button.draw_arc(at,radius,-PI/2,TAU*_hook_ratio-PI/2,48,hook.wear_color(),2,true)

func _assisted_slot() -> StringName:
	for slot in actor.body.Binding.HOOK_ASSISTS:
		var strap = actor.body.effective_binding_at(slot)
		if strap and strap.hook_assisted:
			return slot
	return &""

func _update_caption() -> void:
	var count := 0
	var skill: StringName = skill_ids[named-first_skill] if named>=first_skill else &""
	if skill:
		count = actor.build.skill(skill)
		if skill == &"firearms": count = actor.techniques.rounds
		if skill == &"focus": count = int(actor.dodge_ready)
		if skill == &"breath": count = roundi(actor.breathing_bonus()*1000)
		if skill == &"blade": count = actor.blade_uses_left()
	elif named >= first_spell:
		count = _spell_count(SpellBuffs[named - first_spell])
	elif named == Id.HYPNOSIS:
		count = actor.hypnosis.value
	elif named == Id.INTERFERENCE:
		var gag = actor.body.effective_gag()
		if not gag: return
		count = roundi(100 * gag.gag_cast_chance())
	elif named == Id.NECK_PRESSURE:
		count = roundi(100 * (actor.body.stamina_cost_factor - 1.0))
	elif named == Id.EXHAUSTED:
		if not actor.exhausted: return
		count = actor.recovery_stage()
	elif named == Id.AROUSAL:
		count = actor.pleasure.penalty()
	elif named == Id.CLIMAX:
		count = ceili(actor.pleasure.lock_left)
	elif named == Id.TINGLE:
		count = 10 * actor.body.sensitivity(&"nipples")
	elif named == Id.AFTERGLOW:
		count = ceili(actor.pleasure.after_left)
	elif named == Id.MARK:
		count = 0 if actor.pleasure.permanent_mark else ceili(actor.pleasure.mark_left)
	elif named == Id.OVERDRIVE:
		count = ceili(actor.overdrive_left)
	elif named == Id.ENERGY:
		count = ceili(actor.energy_left)
	elif named == Id.OIL:
		var item = actor.body.effective_binding_at(sheet.selected)
		if not item:
			return
		count = item.oiled_slips
	if named not in [Id.THIN_HOOK,Id.CORNER,Id.SCREW] and count == shown_count:
		return
	shown_count = count
	var detail := tr(Catalog.detail(named))
	if named == Id.NECK_PRESSURE: detail = tr("行动体力消耗 +%d%%") % count
	if named == Id.EXHAUSTED: detail = tr(Catalog.NEXT_RECOVERY[count])
	if skill:
		var rank: int = actor.build.skill(skill)
		detail = tr("%d 级") % rank + " · "
		if skill == &"breath": detail += tr("体力恢复 +%s%%") % String.num(count/10.0,1).trim_suffix(".0")
		elif skill == &"blade" and count: detail += tr("魔力切割剩余 %d 次") % count
		elif skill == &"focus":
			detail += tr("战斗中体力恢复不中断，速度为平时的 %d%%") % roundi(Skills.FOCUS_RECOVERY[rank] * 100)
			if rank >= 3: detail += tr("　闪避 1 次") if count else tr("　闪避已用")
		elif skill == &"firearms":
			detail += tr("%s　%d / %d 发") % [tr(Skills.Firearm.NAMES[rank]),count,actor.build.magazine_capacity()]
		elif skill == &"ecstasy":
			detail += tr("快感低于一半时施法成功率下降")
			if rank >= 2: detail += tr("，高潮时魔力损失减半")
			if rank >= 3: detail += tr("。高潮后获得「大贤者」，下次施法冷却翻倍")
		elif skill == &"affinity":
			detail += tr("魔力漩涡吸收速度 ×2")
			if rank >= 3: detail += tr("，所有魔力恢复量 +20%")
		elif skill == &"toes":
			detail += tr("脚趾敏感度 +%d") % Skills.TOE_BONUS[rank]
			if rank >= 3: detail += tr(" · 脚趾自由时可施法")
			elif rank == 2: detail += tr(" · 脚趾自由且能碰到手部时，可辅助挣扎")
			else: detail += tr(" · 脚趾可用工具解开能碰到的手部拘束")
		elif skill == &"luck":
			detail += tr(Skills.rank_effect(skill, rank))
		elif skill == &"wave":
			detail += tr("远程波动拳冷却 %s 秒") % str(actor.skill_cooldown(actor.Techniques.WAVE_COOLDOWN))
			if rank >= 2: detail += tr(" · 近战击退")
			if rank >= 3: detail += tr(" · 强化波动拳消耗 %d 魔力") % int(actor.Techniques.WAVE_MANA)
		elif skill == &"eye":
			detail += tr("背后的挂钩可见")
			if rank >= 3: detail += tr("，显示视野内的墙缝和敌人的随身物品")
			elif rank >= 2: detail += tr("，显示视野内的墙缝")
		elif skill == &"sense":
			detail += tr("感知术指向视野外最近的未知魔力漩涡和保险柜") if rank >= 3 else tr("感知术指向视野外最近的未知魔力漩涡")
			if rank >= 2: detail += tr("，追踪视野外最近的敌人 10 秒")
		elif skill == &"projection":
			detail += actor.build.spell_hint(Build.DECOY)
		else: detail += Skills.description(skill,rank)
	elif named >= first_spell:
		var spell = SpellBuffs[named - first_spell]
		var left := str(count)
		if spell == Build.MUSCLE: left = tr("剩余 %d 次") % count if count > 0 else tr("本次生效")
		detail = spell.text(spell.status_text, {"left": left})
	elif named >= first_trait:
		detail = Build.trait_detail(named - first_trait)
	elif named == Id.INTERFERENCE:
		var gag = actor.body.effective_gag()
		detail = tr("%s · 口部施法基础成功率 %d%%") % [tr(gag.display_name), count] if count else tr("%s阻止口部施法") % tr(gag.display_name)
	elif named == Id.AROUSAL:
		detail = tr("力量、灵巧各 −%d") % count
		if not actor.build.skill(&"ecstasy"): detail += tr("，施法成功率下降")
	elif named == Id.CLIMAX:
		detail = tr("暂时无法行动 · %d 秒") % count
	elif named == Id.CORNER:
		detail = tr("接触部位挣扎力量 +%d") % actor.CORNER_STRENGTH
	elif named == Id.SCREW:
		detail = tr("低处接触部位挣扎力量 +%d") % actor.SCREW_STRENGTH
	elif named == Id.THIN_HOOK and actor.zipper_hook:
		detail = actor.zipper_hook.latch_hint()
	elif named == Id.THIN_HOOK:
		var part = actor.body.binding_at(_assisted_slot())
		var actions: String = "挣扎和滑脱" if part.allows(part.Method.STRUGGLE) and part.trait_of("slip_track") > 0 else ("挣扎" if not part.trait_of("slip_track") else "滑脱")
		detail = tr("%s · %s伤害 ×2") % [tr(sheet.names_by_point.get(_assisted_slot(), "")), tr(actions)]
	elif named == Id.TINGLE:
		detail = tr("快感自然消退速度 -%d%%") % count if count else tr("乳头敏感度每 +1，快感自然消退速度 −10%")
	elif named == Id.AFTERGLOW:
		detail = tr("%02d:%02d\n快感获取、体力上限、移速 -50%%\n体术伤害 -50%%，攻击间隔 +50%%") % [count/60,count%60]
		if _tolerance_level:
			var percent := roundi(actor.pleasure.TOLERANCE_REDUCTION[_tolerance_level] * 100)
			detail += tr("\n临时耐受 %s · %02d 秒\n快感获取额外 -%d%%") % [ToleranceRanks[_tolerance_level], ceili(_tolerance_tick / 10.0), percent]
	elif named == Id.MARK:
		detail = tr("快感增量 ×1.5　整局") if count == 0 else tr("快感增量 ×1.5　%02d:%02d") % [count/60,count%60]
	elif named == Id.OVERDRIVE:
		detail = tr("所有震动装备高档运行，不耗电　%02d:%02d") % [count/60,count%60]
	elif named == Id.ENERGY:
		detail += "　%02d:%02d" % [count/60,count%60]
	elif named == Id.OIL:
		detail = tr("滑脱伤害 ×2 · 剩余 %d 次") % count
	if named == Id.THIN_HOOK and _active_hook(): detail += " · " + _active_hook().condition()
	if named in [Id.CORNER,Id.SCREW,Id.ROUGH,Id.FRICTION,Id.LIP,Id.WET]:
		var parts := _contact_detail(named)
		if parts: detail += "\n" + parts
	var button := buttons[named]
	var message: String = detail if named == Id.BRACED else tr(button.accessibility_name) + (" · " + detail if detail else "")
	if named == Id.HYPNOSIS: message = tr("催眠（%d）") % count + " · " + detail
	if caption.text != message:
		button.accessibility_description = detail
		caption.text = message
		caption_width = 0

func _place_name() -> void:
	var icon := buttons[named].get_global_rect()
	var bounds := get_global_rect()
	var width := 280 if icons.vertical else maxi(1, floori(bounds.size.x))
	if width != caption_width:
		caption_width = width
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		caption.custom_minimum_size.x = 0
		caption.reset_size()
		if caption.size.x > width:
			caption.custom_minimum_size.x = width
			caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			caption.reset_size()
			# Measure after applying the wrap width, before placing the first frame.
			caption.size.y = caption.get_minimum_size().y
	var height := caption.size.y
	if mirror.visible:
		mirror.size = Vector2(caption.size.x, 40)
		height += mirror.size.y + 2
	if icons.vertical:
		var left := bounds.position.x - caption.size.x - 10
		var y_center := icon.get_center().y - height * 0.5
		caption.global_position = Vector2(left, clampf(y_center, bounds.position.y, maxf(bounds.position.y, get_viewport_rect().end.y - height - 4))).round()
		_place_mirror()
		return
	var x := clampf(icon.get_center().x - caption.size.x * 0.5, bounds.position.x, maxf(bounds.position.x, bounds.end.x - caption.size.x))
	# Anchor outside the entire grid so the readout never hides adjacent effects.
	var y := bounds.position.y - height - 4
	var below := icons.get_global_rect().end.y + IconGap
	if below + height <= bounds.end.y or y < 0:
		y = below
	caption.global_position = Vector2(x, y).round()
	_place_mirror()

func _place_mirror() -> void:
	if mirror.visible:
		var screen := get_viewport_rect()
		var room := screen.end - Vector2(caption.size.x, caption.size.y + 2 + mirror.size.y)
		caption.global_position = caption.global_position.clamp(screen.position, room.max(screen.position))
		mirror.global_position = caption.global_position + Vector2(0, caption.size.y + 2)
