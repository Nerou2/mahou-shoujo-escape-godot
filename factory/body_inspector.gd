extends Control

const Body := preload("res://player/body_parts.gd")
const Actor := preload("res://player/player.gd")
const Binding := Body.Binding
const UpperRope := preload("res://factory/upper_rope.gd")
const CommandFace := preload("res://factory/command_face.gd")
const SpellReadout := preload("res://factory/spell_readout.gd")
const Gear := preload("res://factory/gear_marks.gd")
const RestraintMeter := preload("res://factory/restraint_meter.gd")
@onready var body: Body = $"../../../Player/BodyParts"
@onready var actor: Actor = body.get_parent()
@onready var encounter = actor.get_node_or_null("../PatrolEncounter")
const Device := preload("res://factory/input_device.gd")
const Preview := preload("res://factory/action_preview.gd")
@onready var device: Device = $"../../../InputDevice"

class ActionButton extends Button:
	# The shared card renders this hint together with the control's name.
	func _get_tooltip(_at: Vector2) -> String:
		return ""

const Paper := Style.Paper
const Muted := Style.Quiet
const Highlight := Style.Highlight
const Line := Style.Edge

const Style := preload("res://factory/interface_finish.gd")
const ModelPaths := {
	Binding.Kind.ARMBINDER:"res://items/models/armbinder.glb",
	Binding.Kind.REINFORCED_ARMBINDER:"res://items/models/gear/reinforced_armbinder.glb",
	Binding.Kind.PRAYER_ARMBINDER:"res://items/models/gear/prayer_armbinder.glb",
	Binding.Kind.PRAYER_BAG:"res://items/models/gear/prayer_bag.glb",
	Binding.Kind.SHOULDER_STRAP:"res://items/models/gear/shoulder_strap.glb",
	Binding.Kind.REINFORCEMENT_BELT:"res://items/models/gear/reinforcement_belt.glb",
	Binding.Kind.JACKET:"res://items/models/gear/jacket.glb",
	Binding.Kind.JACKET_BAND:"res://items/models/gear/jacket_open.glb",
	Binding.Kind.CHASTITY_BELT:"res://items/models/gear/chastity_belt.glb",
	Binding.Kind.TAPE_SEPARATE:"res://items/models/gear/tape_separate.glb",
	Binding.Kind.TAPE_TOGETHER:"res://items/models/gear/tape_together.glb",
	Binding.Kind.BEADS:"res://items/models/gear/beads.glb",
	Binding.Kind.ANAL_HOOK:"res://items/models/gear/anal_hook.glb",
	Binding.Kind.INSERT_WAND:"res://items/models/gear/insert_wand.glb",
	Binding.Kind.CLASSIC_INSERT:"res://items/models/gear/classic_insert.glb",
	Binding.Kind.WAND:"res://items/models/gear/wand.glb",
	Binding.Kind.VIBRATION_EGG:"res://items/models/gear/vibration_egg.glb",
	Binding.Kind.GARTER:"res://items/models/gear/garter.glb",
	Binding.Kind.BELL_RING:"res://items/models/gear/bell_ring.glb",
	Binding.Kind.TENSION_RING:"res://items/models/gear/tension_ring.glb",
	Binding.Kind.VIBRATION_RING:"res://items/models/gear/vibration_ring.glb",
	Binding.Kind.LATEX_SUIT_II:"res://items/models/gear/latex_suit_ii.glb",
	Binding.Kind.LATEX_SUIT:"res://items/models/gear/latex_suit.glb",
	Binding.Kind.BELT:"res://items/models/belt.glb",
	Binding.Kind.FINE_BELT:"res://items/models/fine_belt.glb",
	Binding.Kind.ROPE:"res://items/models/rope.glb",
	Binding.Kind.CROTCH_ROPE:"res://items/models/gear/crotch_rope.glb",
	Binding.Kind.UPPER_ROPE:"res://items/models/gear/upper_rope.glb",
	Binding.Kind.FINE_ROPE:"res://items/models/fine_rope.glb",
	Binding.Kind.HANDCUFFS:"res://items/models/handcuffs.glb",
	Binding.Kind.FINGER_CUFFS:"res://items/models/finger_cuffs.glb",
	Binding.Kind.HIGH_HEELS:"res://items/models/high_heels.glb",
	Binding.Kind.TOE_CUFFS:"res://items/models/toe_cuffs.glb",
	Binding.Kind.LEATHER_ANKLE_CUFFS:"res://items/models/leather_ankle_cuffs.glb",
	Binding.Kind.SHORT_ANKLE_SHACKLES:"res://items/models/short_ankle_shackles.glb",
	Binding.Kind.ANKLE_STOCKS:"res://items/models/ankle_stocks.glb",
	Binding.Kind.ANKLE_SHACKLES:"res://items/models/ankle_shackles.glb",
	Binding.Kind.HYPNO_VISOR:"res://items/models/gear/hypno_visor.tscn",
	Binding.Kind.BLINDFOLD:"res://items/models/blindfold.glb",
	Binding.Kind.BALL_GAG:"res://items/models/ball_gag.glb",
	Binding.Kind.MOUTH_PLUG:"res://items/models/gear/mouth_plug.glb",
	Binding.Kind.HARNESS_PLUG:"res://items/models/gear/harness_plug.glb",
	Binding.Kind.PLUG_CORE:"res://items/models/gear/plug_core.glb",
	Binding.Kind.CLOTH_WAD:"res://items/models/gear/cloth_wad.glb",
	Binding.Kind.MUZZLE:"res://items/models/gear/muzzle.glb",
	Binding.Kind.X_GAG:"res://items/models/gear/x_gag.glb",
	Binding.Kind.OPENER:"res://items/models/gear/opener.glb",
	Binding.Kind.HARNESS_OPENER:"res://items/models/gear/harness_opener.glb",
	Binding.Kind.CLOTH_GAG:"res://items/models/gear/cloth_gag.glb",
	Binding.Kind.BIT_GAG:"res://items/models/bit_gag.glb",
	Binding.Kind.HARNESS_BIT:"res://items/models/gear/harness_bit.glb",
	Binding.Kind.HARNESS_GAG:"res://items/models/harness_gag.glb",
	Binding.Kind.COLLAR:"res://items/models/collar.glb",
	Binding.Kind.BELL_COLLAR:"res://items/models/gear/bell_collar.glb",
	Binding.Kind.SHOCK_COLLAR:"res://items/models/gear/shock_collar.glb",
	Binding.Kind.CROTCH_BELT:"res://items/models/crotch_belt.glb"
}
static func equipment_model(kind: Binding.Kind, item: Binding, strapped := false) -> PackedScene:
	if kind == Binding.Kind.LATEX_SUIT and preload("res://factory/display_options.gd").suit_black:
		return preload("res://items/models/gear/latex_suit_black.glb")
	if kind == Binding.Kind.WAND and strapped:
		return preload("res://items/models/gear/wand_strapped.glb")
	if item and item.is_chest_rope:
		return preload("res://items/models/gear/chest_rope.glb")
	# Reuse stock previews until dedicated models are supplied.
	match kind:
		Binding.Kind.K9_FRONT: kind = Binding.Kind.ARMBINDER
		Binding.Kind.K9_HIND: kind = Binding.Kind.BELT
		Binding.Kind.K9_TAIL: kind = Binding.Kind.VIBRATION_EGG
	return load(ModelPaths[kind])

var studio := preload("res://factory/exhibit_view.gd").new()
var preview_lock := TextureRect.new()
var site_preview := Control.new()
var displayed_strength := -1
var displayed_dexterity := -1
var displayed_recovery := -1
var sheet := PanelContainer.new()
var regions: Array[VBoxContainer] = []
var region_buttons: Array[Button] = []
var occupied_regions := 0
var removable_regions := 0
var part_region: Dictionary[StringName,int] = {}
signal selection_changed
signal heights_changed
signal rope_preview_changed
var part_index := VBoxContainer.new()
const WornGrid := preload("res://factory/worn_grid.gd")
var region_tabs := VBoxContainer.new()
var all_button := Button.new()
var equipped_home := VBoxContainer.new()
var region_counts := PackedInt32Array()
var region_home := PanelContainer.new()
var selection_by_region: Dictionary[int,StringName] = {}
var launcher := Button.new()
var backdrop := ColorRect.new()
var close_button := Button.new()
var return_focus: Control
var field_read := false
var effects := preload("res://factory/status_strip.gd").new()
var points: Dictionary[StringName, Button] = {}
var point_heights: Dictionary[StringName, int] = {}
var last_support := 0
var last_on_stool := false
var sensitivity_labels: Dictionary[StringName, Label] = {}
var full_names_by_point: Dictionary[StringName, String] = {}
var names_by_point: Dictionary[StringName, String] = {}
var selected := &"ankle"
var trial: CheckButton
var rope_controls: HBoxContainer
var rope_front: OptionButton
var rope_style: OptionButton
var rope_grade: OptionButton
var rope_equip: Button
var rope_remove: Button
var rope_details: HBoxContainer
var rope_worn: Label
var rope_tape: CheckButton
var rope_chest: CheckButton
var rope_crotch: CheckButton
var rope_home: Control
var rope_preview: UpperRope
var trying: bool:
	get: return trial != null and trial.button_pressed
var selected_name := Label.new()
var detail := Label.new()
var marks := Gear.new()
var notes := Label.new()
var tracks := BoxContainer.new()
var struggle_meter := RestraintMeter.new(Binding.Method.STRUGGLE)
var slip_meter := RestraintMeter.new(Binding.Method.SLIP)
var energy := Label.new()
var dexterity := Label.new()
var proficiency := Label.new()
var strength_readout := preload("res://factory/strength_readout.gd").new(16)
var sensitivity := Label.new()
var nipple_rings: CheckButton
var motor_mode: OptionButton
var shock_mode: OptionButton
var add_egg_buttons: Dictionary[StringName, Button] = {}
var ratings := preload("res://factory/equipment_ratings.gd").new()
var motor_label := Label.new()
var hud_charge := Label.new()
var shock_meter := preload("res://factory/shock_meter.gd").new()
var effort_buttons := HBoxContainer.new()
var struggle := ActionButton.new()
var slip := ActionButton.new()
var untie := ActionButton.new()
var tool_row := HBoxContainer.new()
var lock_row := HBoxContainer.new()
var tool_buttons: Dictionary[int, Button] = {}
var removable_points: Dictionary[StringName, bool] = {}
var reachable_points: Dictionary[StringName, bool] = {}
var last_reach_dexterity := -1
const TOOL_NAMES := {Binding.Method.CUT: "切割", Binding.Method.OIL: "涂油", Binding.Method.KEY: "钥匙", Binding.Method.PICK: "撬锁"}
var finish_bar := ProgressBar.new()
var cancel := Button.new()
var equip: Button
var sample_type: OptionButton
var add_lock: Button
var unlock_spell := Button.new()
var unlock_title := Label.new()
var _unlock_icon := Rect2()
var _unlock_parts := Vector2.ZERO
var _unlock_jewel := Vector2.ZERO
var _unlock_has_state := false
var _unlock_cost := 0

func _ready() -> void:
	add_child(launcher)
	launcher.name = "OpenBody"
	launcher.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	launcher.offset_left = -149
	launcher.offset_right = -20
	launcher.offset_top = 20
	launcher.offset_bottom = 63
	_style_button(launcher)
	launcher.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	launcher.pressed.connect(_open)

	add_child(backdrop)
	backdrop.name = "BodySheet"
	backdrop.top_level = true
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("#0c1022d5")
	backdrop.hide()
	sheet.add_theme_stylebox_override("panel", Style.window())
	sheet.custom_minimum_size.x = 1032
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 16)
	preload("res://factory/modal_fit.gd").center(backdrop, spread)
	spread.add_child(sheet)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 16)
	sheet.add_child(page)

	var heading := Style.print_header(page)
	var title := _label("装备", 28, Style.Gold)
	title.add_theme_font_override("font", Style.Display)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var attributes := HBoxContainer.new()
	attributes.add_theme_constant_override("separation",20)
	attributes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(attributes)
	_attribute(attributes,"力量",&"muscle",strength_readout)
	_attribute(attributes,"灵巧",&"hands",dexterity)
	_attribute(attributes,"法力",&"magic",proficiency)
	_attribute(attributes,"体力",&"stamina",energy)
	attributes.add_child(preload("res://factory/pleasure_meter.gd").new(actor.pleasure,16))
	if preload("res://factory/build_mode.gd").allows_tools():
		_build_rope_preview(page, spread)
		trial = CheckButton.new()
		trial.text = "试装"
		var check_idle := Style.box(Style.Plate,Color.TRANSPARENT,7,4,0)
		var check_hover := Style.box(Color("#414960"),Color.TRANSPARENT,7,4,0)
		for key in ["normal","pressed"]:
			trial.add_theme_stylebox_override(key,check_idle)
		for key in ["hover","hover_pressed"]:
			trial.add_theme_stylebox_override(key,check_hover)
		for state in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color"]:
			trial.add_theme_color_override(state,Style.Print)
		heading.add_child(trial)
		trial.toggled.connect(func(enabled: bool) -> void:
			_cancel_action()
			_sync_tape_slots()
			all_button.disabled = enabled
			if enabled:
				_show_region(part_region[selected])
				_fill_sample_options(selected)
			rope_controls.visible = enabled
			_refresh_rope_preview()
			_refresh_selected()
		)
	heading.add_child(close_button)
	close_button.name = "CloseBody"
	close_button.accessibility_name = "关闭"
	close_button.custom_minimum_size.x = 46
	close_button.draw.connect(preload("res://factory/qte_instrument.gd").action.bind(close_button,&"close"))
	close_button.tooltip_text = "关闭" if OS.has_feature("mobile") else "Esc"
	_style_button(close_button)
	close_button.pressed.connect(_close)

	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	layout.custom_minimum_size.y = 566
	page.add_child(layout)
	region_tabs.add_theme_constant_override("separation",6)
	region_tabs.custom_minimum_size.x = 120
	layout.add_child(region_tabs)
	region_home.custom_minimum_size.x = 410
	region_home.add_theme_stylebox_override("panel",Style.box(Style.Inset,Line,12,12))
	layout.add_child(region_home)
	region_home.add_child(part_index)
	part_index.add_theme_constant_override("separation",10)
	part_index.add_child(equipped_home)
	equipped_home.size_flags_vertical = Control.SIZE_EXPAND_FILL
	region_counts.resize(body.REGIONS.size())
	_region_tab(all_button,-1,"已穿戴",Gear.Mark.BODY)
	all_button.pressed.connect(_show_equipped)
	for i in body.REGIONS.size():
		var tab := Button.new()
		_region_tab(tab,i,body.REGIONS[i].name,WornGrid.GroupMarks[i])
		tab.pressed.connect(_pick_region.bind(i))
		region_buttons.append(tab)
		var region_page := VBoxContainer.new()
		region_page.add_theme_constant_override("separation",7)
		part_index.add_child(region_page)
		regions.append(region_page)
		_build_region(i,region_page)
	var inspect_scroll := preload("res://factory/touch_scroll.gd").new()
	inspect_scroll.drag_surface = studio
	inspect_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inspect_scroll.follow_focus = true
	inspect_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(inspect_scroll)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation",8)
	inspect_scroll.add_child(info)
	# Keep the preview and actions together. Long explanations scroll inside this column.
	inspect_scroll.custom_minimum_size.y = 566
	selected_name.add_theme_font_size_override("font_size", 26)
	selected_name.add_theme_font_override("font",Style.Display)
	selected_name.add_theme_color_override("font_color", Style.Gold)
	selected_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(selected_name)
	studio.add_child(preview_lock)
	preview_lock.texture = Style.LockIcon
	preview_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_lock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	preview_lock.offset_left = -28
	preview_lock.offset_right = -7
	preview_lock.offset_top = 6
	preview_lock.offset_bottom = 27
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var part_facts := HBoxContainer.new()
	info.add_child(part_facts)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part_facts.add_child(detail)
	sensitivity.add_theme_color_override("font_color", Color("#edb4ca"))
	part_facts.add_child(sensitivity)
	part_facts.add_child(marks)
	studio.custom_minimum_size = Vector2(300,220)
	info.add_child(studio)
	info.add_child(ratings)
	site_preview.custom_minimum_size.y = 362
	site_preview.mouse_filter = MOUSE_FILTER_IGNORE
	site_preview.draw.connect(_draw_location)
	info.add_child(site_preview)
	tracks.vertical = true
	info.add_child(tracks)
	tracks.add_child(motor_label)
	tracks.add_child(hud_charge)
	hud_charge.custom_minimum_size = Vector2(104,22)
	hud_charge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_charge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud_charge.add_theme_font_size_override("font_size",14)
	hud_charge.add_theme_color_override("font_color",ratings.Mint)
	hud_charge.draw.connect(_draw_hud_charge)
	hud_charge.hide()
	tracks.add_child(shock_meter)
	motor_label.add_theme_font_size_override("font_size",14)
	motor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	motor_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	motor_label.add_theme_color_override("font_color",Color("#ffb1d1"))
	tracks.add_theme_constant_override("separation", 6)
	for meter in [struggle_meter, slip_meter]:
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tracks.add_child(meter)
	info.add_child(effort_buttons)
	_add_action(effort_buttons, struggle, "挣扎", func() -> void: _act(Binding.Method.STRUGGLE))
	_add_action(effort_buttons, slip, "滑脱", func() -> void: _act(Binding.Method.SLIP))
	_add_action(effort_buttons, untie, "解开", func() -> void: _act(Binding.Method.UNTIE))
	Style.removal_action(untie)
	for button in [struggle, slip, untie]:
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", 26)
		button.add_theme_color_override("icon_disabled_color", Muted)
	slip.accessibility_name = "滑脱"
	device.changed.connect(_action_faces)
	info.add_child(lock_row)
	info.add_child(tool_row)
	for source: int in Actor.EscapeActions.TOOL_SOURCES:
		var button := Button.new()
		tool_buttons[source] = button
		_add_action(tool_row, button, "", _use_tool.bind(source))
		_compact_action(button)
		button.draw.connect(_draw_tool.bind(button,source))
	_add_action(lock_row, unlock_spell, "", func(): actor.cast_spell(actor.unlock_spell(), selected))
	_compact_action(unlock_spell)
	unlock_spell.custom_minimum_size.x = 76
	unlock_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unlock_title.clip_text = true
	unlock_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	unlock_spell.add_child(unlock_title)
	unlock_spell.resized.connect(_layout_unlock_spell)
	unlock_spell.draw.connect(_draw_unlock_spell)
	unlock_spell.add_theme_stylebox_override("normal", Style.box(Color("#363358"), Color("#867cc0"), 4, 3, 4))
	unlock_spell.add_theme_color_override("font_color", Color("#e2ddff"))
	info.add_child(finish_bar)
	actor.mana_changed.connect(_refresh_spells.unbind(1))
	actor.spell_cast.connect(_cast_update)
	for button: Button in [unlock_spell, slip, untie, struggle]:
		button.gui_input.connect(_disabled_action.bind(button))
	_add_action(info, cancel, "取消", func() -> void:
		_cancel_action()
		_refresh_selected()
	)
	if trial:
		sample_type = OptionButton.new()
		equip = Button.new()
		add_lock = Button.new()
		info.add_child(sample_type)
		sample_type.item_selected.connect(func(_index): _refresh_selected())
		shock_mode = OptionButton.new()
		for label in ["一档",tr("二档"),tr("三档"),"随机"]: shock_mode.add_item(tr("电击强度 · ") + tr(label))
		shock_mode.item_selected.connect(func(index: int):
			var collar := actor.shock_collar()
			if trying and selected == &"neck" and collar:
				collar.switch_mode(index)
				_motor_readout()
		)
		info.add_child(shock_mode)
		_add_action(info, equip, "", func() -> void:
			if selected in Binding.EGG_SITES and not body.is_worn(selected):
				_add_egg(selected)
			elif sample_type.selected >= 0 and not body.is_worn(selected):
				var option: Dictionary = sample_type.get_item_metadata(sample_type.selected)
				body.set_sample_worn(selected, true, option.kind, option.dildo_gag, option.advanced)
				if selected in Binding.CHEST_SLOTS and not Binding.Traits.of(option.kind, "nipple_ring") and selected != body.chest_belt_slot():
					_select(body.chest_belt_slot())
			else:
				body.set_sample_worn(selected, not body.is_worn(selected))
		)
		_add_action(info, add_lock, "上锁", func(): body.add_lock(selected))
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.add_theme_color_override("font_color", Muted)
	info.add_child(notes)
	notes.add_theme_font_size_override("font_size",17)
	page.add_child(effects)
	effects.setup(self)
	finish_bar.show_percentage = false
	finish_bar.max_value = 1.0
	finish_bar.step = 0.001
	finish_bar.add_theme_stylebox_override("background",Style.box(Style.Ink,Line,0,0,7))
	finish_bar.add_theme_stylebox_override("fill",Style.box(Style.Mint,Style.Mint,0,0,7))
	finish_bar.custom_minimum_size.y = 16
	body.equipment_changed.connect(_refresh_equipment)
	actor.balance.threshold_reached.connect(_yield_to_balance)
	actor.posture_changed.connect(_refresh_heights.unbind(1))
	body.durability_changed.connect(_durability_changed)
	body.sensitivity_changed.connect(_refresh_sensitivity)
	_refresh_sensitivity()
	actor.pleasure.changed.connect(_condition_changed)
	actor.stamina_changed.connect(func() -> void:
		if is_visible_in_tree():
			if backdrop.visible and displayed_recovery != actor.recovery_stage():
				_refresh_selected()
			else:
				_refresh_energy()
	)
	points[selected].set_pressed_no_signal(true)
	_show_region(part_region[selected])
	_fill_sample_options(selected)
	_refresh_equipment()

func _build_rope_preview(heading: VBoxContainer, spread: HBoxContainer) -> void:
	rope_home = Control.new()
	rope_home.custom_minimum_size = Vector2(376, 720)
	rope_home.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rope_home.hide()
	spread.add_child(rope_home)
	rope_controls = HBoxContainer.new()
	rope_controls.hide()
	heading.add_child(rope_controls)
	rope_front = OptionButton.new()
	rope_front.add_item("上身绳缚预览 · 关")
	for label in UpperRope.FRONT_NAMES:
		rope_front.add_item(label)
	rope_style = OptionButton.new()
	for label in UpperRope.BACK_NAMES:
		rope_style.add_item(label)
	rope_grade = OptionButton.new()
	for i in Binding.BELT_GRADES.size():
		rope_grade.add_item(tr("%d 级 · %s") % [i + 2, tr(Binding.BELT_GRADES[i])])
	for button in [rope_front, rope_style, rope_grade]:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		rope_controls.add_child(button)
		button.item_selected.connect(_refresh_rope_preview.unbind(1))
	rope_equip = Button.new()
	rope_equip.theme_type_variation = &"PrimaryAction"
	rope_equip.text = "穿戴整套"
	rope_equip.tooltip_text = "替换对应部位的装备。胸绳、股绳和胶带开关只影响预览。"
	rope_equip.pressed.connect(_wear_rope)
	rope_remove = Button.new()
	rope_remove.text = "取下整套"
	rope_remove.tooltip_text = "取下上身绳缚和胸绳，保留手铐和其他独立装备。"
	rope_remove.pressed.connect(_remove_rope)
	for button in [rope_equip, rope_remove]:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		rope_controls.add_child(button)
	rope_details = HBoxContainer.new()
	rope_details.alignment = BoxContainer.ALIGNMENT_CENTER
	rope_worn = Style.label("", 16, Style.Paper)
	rope_worn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for row in [rope_details, rope_worn]:
		rope_home.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		row.custom_minimum_size.y = 40
	rope_chest = CheckButton.new()
	rope_chest.text = "胸绳"
	rope_chest.tooltip_text = "在正面显示对应绑法的胸绳"
	rope_crotch = CheckButton.new()
	rope_crotch.text = "股绳"
	rope_crotch.tooltip_text = "在正面显示股绳"
	rope_tape = CheckButton.new()
	rope_tape.text = "双手分别缠胶带"
	rope_tape.tooltip_text = "在背面显示双手的胶带"
	for button in [rope_chest, rope_crotch, rope_tape]:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		rope_details.add_child(button)
		button.toggled.connect(_refresh_rope_preview.unbind(1))

func _wear_rope() -> void:
	if not trying or not rope_preview or body.is_worn(&"suit"): return
	if body.equip_upper_rope(rope_preview.front, rope_preview.back, rope_preview.grade, 1.0, true):
		rope_front.select(0)
		_refresh_rope_preview()
		_select(&"mid_upper_arm")

func _remove_rope() -> void:
	if trying and body.remove_upper_rope():
		rope_front.select(0)
		_refresh_rope_preview()

func _refresh_rope_preview() -> void:
	rope_preview = UpperRope.new(rope_front.selected - 1, rope_style.selected, rope_grade.selected + 2,
		rope_tape.button_pressed, rope_chest.button_pressed, rope_crotch.button_pressed) if rope_front.selected > 0 else null
	_sync_rope_controls()
	rope_preview_changed.emit()

func _sync_rope_controls() -> void:
	var suited := body.is_worn(&"suit")
	# A covered preview can still be turned off, but cannot be started or changed.
	rope_front.disabled = suited and not rope_preview
	rope_front.tooltip_text = "先取下乳胶全身拘束衣" if suited else ""
	for index in range(1, rope_front.item_count):
		rope_front.set_item_disabled(index, suited)
	rope_style.disabled = suited or not rope_preview
	rope_grade.disabled = suited or not rope_preview
	rope_equip.visible = rope_preview != null
	rope_equip.disabled = suited or not body.can_equip_upper_rope(rope_style.selected, true)
	rope_remove.visible = body.upper_rope != null and not rope_preview
	rope_remove.disabled = suited or body.is_worn(&"armbinder")
	rope_details.visible = rope_preview != null
	rope_worn.visible = rope_remove.visible
	if rope_worn.visible:
		var worn := body.upper_rope
		rope_worn.text = tr("已穿戴　%s＋%s　%d 级 · %s") % [tr(UpperRope.FRONT_LABELS[worn.front]),
				tr(UpperRope.BACK_LABELS[worn.back]), worn.grade, tr(Binding.BELT_GRADES[worn.grade - 2])]

func _attribute(parent: HBoxContainer, label: String, glyph: StringName, value: Control) -> void:
	var cell := HBoxContainer.new()
	parent.add_child(cell)
	cell.tooltip_text = label
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.custom_minimum_size = Vector2(24,26)
	mark.draw.connect(func():
		var center := (mark.size * .5).round()
		if glyph == &"stamina":
			SpellReadout.Vital.symbol(mark,0,center,21,Style.Mint)
		elif glyph == &"magic":
			SpellReadout.Vital.mana_symbol(mark,center,21,SpellReadout.ManaInk)
		else:
			mark.draw_texture_rect(CommandFace.symbol_texture(glyph),Rect2(center - Vector2(12,12),Vector2(24,24)),false)
	)
	cell.add_child(mark)
	value.accessibility_name = label
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(value)

func _region_tab(tab: Button, index: int, label: String, mark: Gear.Mark) -> void:
	var hue: Color = Style.Gold if index < 0 else WornGrid.GroupColors[index]
	tab.text = label
	tab.accessibility_name = label
	tab.toggle_mode = true
	tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tab.custom_minimum_size = Vector2(120,90)
	tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.icon = Gear.texture(mark)
	tab.expand_icon = true
	tab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tab.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	tab.add_theme_constant_override("icon_max_width",38)
	tab.add_theme_font_size_override("font_size",18)
	for state in ["normal","hover","pressed","hover_pressed"]:
		var current: bool = state.ends_with("pressed")
		var fill := Style.Plate.lerp(hue, .17 if current else .0)
		if state.begins_with("hover"): fill = fill.lightened(.08)
		var skin := Style.box(fill, hue, 4, 10, 3)
		skin.set_border_width_all(0)
		skin.border_width_left = 3 if current else 0
		tab.add_theme_stylebox_override(state, skin)
		tab.add_theme_color_override("font_" + ("color" if state == "normal" else state+"_color"), hue if current else Style.Print)
		tab.add_theme_color_override("icon_" + state + "_color",hue)
	tab.draw.connect(_draw_region_mark.bind(tab,index))
	region_tabs.add_child(tab)

func _add_action(parent: Container, button: Button, caption: String, action: Callable) -> void:
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(button)
	button.pressed.connect(action)
	parent.add_child(button)

func _compact_action(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_constant_override("icon_max_width", 18)
	button.add_theme_constant_override("h_separation", 3)
	button.custom_minimum_size.y = 40
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled"]:
		var tint := Color("#30364e") if state == "normal" else Color("#424c68")
		if state == "disabled": tint = Style.Inset
		button.add_theme_stylebox_override(state, Style.box(tint, Line, 4, 3, 4))

func _draw_region_mark(tab: Button, index: int) -> void:
	var count := region_counts[index] if index >= 0 else 0
	if index < 0:
		for n in region_counts: count += n
	if count == 0: return
	var ready := removable_regions != 0 if index < 0 else (removable_regions & (1 << index)) != 0
	var tint := Style.Mint if ready else Style.Quiet
	tab.draw_string(tab.get_theme_default_font(),Vector2(tab.size.x-34,23),str(count),HORIZONTAL_ALIGNMENT_RIGHT,25,16,tint)
	if ready: Style.spark(tab,Vector2(16,16),5,Style.Mint)

func _hand_target() -> StringName:
	var exposed := body.exposed_tape_slot()
	if exposed != &"": return exposed
	for point: StringName in Binding.PALM_AND_FINGERS:
		if body.is_worn(point): return point
	return &"palm"

func _sync_tape_slots() -> void:
	# One add button fits both hands. The two removal buttons follow actual pieces.
	var present := false
	for slot: StringName in Binding.TAPE_SLOTS:
		var button := points[slot]
		button.visible = body.is_worn(slot) or (trying and body.can_equip_tape(body.default_kind(slot)) and slot != Binding.TAPE_HANDS[1])
		present = present or button.visible
		button.text = names_by_point[slot] if body.is_worn(slot) else ("全部包裹" if slot == Binding.TAPE_OUTER else "分别包裹")
	points[Binding.TAPE_OUTER].get_parent().get_parent().visible = present
	var region := part_region[Binding.TAPE_OUTER]
	var remembered: StringName = selection_by_region.get(region, &"")
	if remembered in Binding.TAPE_SLOTS and not points[remembered].visible:
		selection_by_region[region] = _hand_target()
	if selected in Binding.TAPE_SLOTS and not points[selected].visible:
		points[selected].set_pressed_no_signal(false)
		selected = _hand_target()
		points[selected].set_pressed_no_signal(true)
		_fill_sample_options(selected)
		selection_changed.emit()

func _refresh_egg_labels() -> void:
	for index in Binding.EGG_SLOTS.size():
		var slot: StringName = Binding.EGG_SLOTS[index]
		var item := body.binding_at(slot)
		points[slot].visible = item != null
		if item:
			var site := tr(Binding.EGG_SITES[item.egg_site])
			var label := "%d · %s" % [index+1, site]
			points[slot].text = label
			names_by_point[slot] = label
			full_names_by_point[slot] = tr("跳蛋 %d") % (index+1) + " · " + site

func _refresh_equipment() -> void:
	if trial: _sync_rope_controls()
	_sync_tape_slots()
	var suited := body.is_worn(Binding.SUIT_FRONT) and not body.sealed_suit
	points[Binding.SUIT_BACK].visible = suited
	var front_label := Binding.zipper_label(Binding.SUIT_FRONT) if suited else "全身"
	points[Binding.SUIT_FRONT].text = front_label
	names_by_point[Binding.SUIT_FRONT] = front_label
	if not suited and selection_by_region.get(part_region[Binding.SUIT_FRONT]) == Binding.SUIT_BACK:
		selection_by_region[part_region[Binding.SUIT_FRONT]] = Binding.SUIT_FRONT
	if not suited and selected == Binding.SUIT_BACK: _select(Binding.SUIT_FRONT)
	var slots := body.egg_slots()
	_refresh_egg_labels()
	points[Binding.PLUG_CORE].visible = body.is_worn(Binding.PLUG_CORE)
	if not body.is_worn(Binding.PLUG_CORE) and selection_by_region.get(part_region[Binding.PLUG_CORE]) == Binding.PLUG_CORE:
		selection_by_region[part_region[Binding.PLUG_CORE]] = &"mouth"
	points[Binding.CHASTITY].get_parent().get_parent().visible = trying or body.is_worn(Binding.CHASTITY)
	points[Binding.WAND].visible = body.is_worn(Binding.WAND)
	full_names_by_point[Binding.WAND] = "震动棒 · 小穴外部"
	points[&"egg_1"].get_parent().get_parent().visible = not slots.is_empty() or body.is_worn(Binding.WAND)
	for button in add_egg_buttons.values():
		button.disabled = body.is_worn(Binding.CHASTITY) or suited or slots.size() == Binding.EGG_SLOTS.size()
	var wrist := Body.Upper.WRIST_SLOT
	points[wrist].visible = body.is_worn(wrist)
	if not points[wrist].visible and selection_by_region.get(part_region[wrist]) == wrist:
		selection_by_region[part_region[wrist]] = &"wrist"
	var next := selected
	# Rings can move an active chest fastening. Follow the same target without cancelling its timer.
	if field_read and actor.escape.target and actor.escape.slot in Binding.CHEST_SLOTS:
		next = actor.escape.slot
	elif selected == Binding.PLUG_CORE and not body.is_worn(selected):
		next = &"mouth"
	elif selected in Binding.ChastityGear.covered and not body.is_worn(selected) and not trying:
		next = &"anus" if selected == Binding.CHASTITY_BACK else &"vagina_outer"
	elif selected == Binding.WAND and not body.is_worn(selected):
		next = &"vagina_outer"
	elif (selected in Binding.EGG_SLOTS or selected == wrist) and not body.is_worn(selected):
		next = &"wrist" if selected == wrist else (slots.front() if not slots.is_empty() else &"anus_inner")
	if next != selected:
		points[selected].set_pressed_no_signal(false)
		selected = next
		points[next].set_pressed_no_signal(true)
		selection_by_region[part_region[next]] = next
		_fill_sample_options(next)
		selection_changed.emit()
	elif trying and (selected in [&"wrist", &"palm", &"fingers"] or selected in Binding.TAPE_SLOTS or selected in Binding.CHEST_SLOTS):
		_fill_sample_options(selected)
	region_counts.fill(0)
	for point in points:
		if body.effective_binding_at(point): region_counts[part_region[point]] += 1
	for tab in region_tabs.get_children(): tab.queue_redraw()
	var reinforced := body.binding_at(&"armbinder")
	var jacket := body.wearing_jacket()
	points[Binding.JACKET_UPPER].get_parent().get_parent().visible = body.jacket_upper() or (reinforced != null and (reinforced.trait_of("sleeve") >= 2 or not reinforced.reinforcements.is_empty()))
	points[&"armbinder_wrist_band"].visible = not jacket
	points[Binding.JACKET_UPPER].text = "加固皮带" if jacket else "大臂加固带"
	points[Binding.JACKET_WRIST].text = "手腕皮带" if jacket else body.arm_cover_name()
	names_by_point[Binding.JACKET_WRIST] = "手腕皮带" if jacket else "双臂"
	names_by_point[Binding.JACKET_UPPER] = points[Binding.JACKET_UPPER].text
	_refresh_heights()
	_refresh_selected()

func _refresh_heights() -> void:
	last_support = actor.support_height()
	last_on_stool = actor.on_stool
	last_reach_dexterity = actor.dexterity
	var occupied := 0
	var removable := 0
	for slot in points:
		_refresh_slot(slot)
		var bit := 1 << part_region[slot]
		if body.effective_binding_at(slot): occupied |= bit
		if removable_points.get(slot, false): removable |= bit
	if occupied != occupied_regions or removable != removable_regions:
		occupied_regions = occupied
		removable_regions = removable
		all_button.queue_redraw()
		for i in region_buttons.size():
			var tab := region_buttons[i]
			tab.tooltip_text = "有装备" if occupied & (1 << i) else ""
			if removable & (1 << i): tab.tooltip_text = "有可解开的装备"
			tab.queue_redraw()
	heights_changed.emit()

func _refresh_slot(slot: StringName) -> void:
	var item := body.effective_binding_at(slot)
	var button := points[slot]
	var stack: Array = body.egg_slots(slot) if not body.miracle_rank and slot in Binding.EGG_SITES else []
	if not item and not stack.is_empty(): item = body.binding_at(stack.front())
	var taped := not body.miracle_rank and body.covered_by_tape(slot)
	var reachable := actor.escape.has_reach_hint(slot)
	if sensitivity_labels.has(slot) and body.sensitivity(slot) > 0:
		var heart := sensitivity_labels[slot]
		heart.offset_left = -30 if reachable else -35
		heart.offset_top = -11 if reachable else -13
		heart.offset_bottom = 11 if reachable else 13
		button.theme_type_variation = &"ReachableSensitiveSlot" if reachable else (&"SensitiveWornBodySlot" if item else &"SensitiveBodySlot")
	else:
		button.theme_type_variation = &"WornBodySlot" if item or taped else &"BodySlot"
	button.icon = (Style.LockIcon if item and item.locked_at(slot) else Style.WornIcon) if item or taped else null
	button.tooltip_text = (tr(item.display_name) + (tr(" · 已锁") if item.locked_at(slot) else "")) if item else ""
	if not stack.is_empty(): button.tooltip_text = (tr(item.display_name) + " · " if body.is_worn(slot) else "") + tr("跳蛋 ×%d") % stack.size()
	if not body.miracle_rank and body.egg_blocked(slot): button.tooltip_text += " · " + tr("先解开%s。") % tr(body.inner_cover().display_name)
	if not body.miracle_rank and body.suit_hand(slot):
		button.tooltip_text = ("用针或锋利的铁片刺破拘束衣" if encounter else "用附魔小刀刺破拘束衣") if body.needs_puncture(slot) else "切割拘束衣"
	elif not body.miracle_rank and body.covered_by_suit(slot):
		button.tooltip_text += tr(" · 拘束衣覆盖") if item else tr("拘束衣覆盖")
	elif not body.miracle_rank and body.covered_by_armbinder(slot):
		button.tooltip_text += (" · " if item else "") + tr("被%s覆盖") % tr(body.arm_cover_name())
	elif taped:
		button.tooltip_text += tr(" · 胶带覆盖") if item else tr("胶带覆盖")
	var heights := actor.part_heights(slot)
	if heights:
		if not button.tooltip_text.is_empty():
			button.tooltip_text += "\n"
		button.tooltip_text += tr("高度　") + tr(Actor.Item.format_heights(heights))
		if Body.Contact.blocks_ground(body.contact_profile(slot), actor.posture, body.upper_back_method):
			button.tooltip_text += tr(" · 无法触及地面")
	if reachable:
		button.tooltip_text += "\n" + tr(hand_hint(slot))
	if item and item.tamper_tag:
		button.tooltip_text += "\n" + tr("防拆标签 · 挣断或切断会通知巡卫")
	if reachable_points.get(slot, false) != reachable:
		reachable_points[slot] = reachable
		button.queue_redraw()
	var removable := actor.escape.can_untie(slot)
	if removable_points.get(slot, false) != removable:
		removable_points[slot] = removable
		for state in ["font_color", "font_hover_color"]:
			if removable: button.add_theme_color_override(state, Style.Gold)
			else: button.remove_theme_color_override(state)
		button.queue_redraw()
	button.accessibility_description = button.tooltip_text
	if point_heights.get(slot, -1) != heights:
		point_heights[slot] = heights
		button.queue_redraw()

func full_site_label(slot: StringName) -> String:
	var parts := full_names_by_point[slot].split(" · ")
	for i in parts.size(): parts[i] = tr(parts[i])
	return " · ".join(parts)

# 徒手取下时用“取下”的种类，其余用“解开”。
const TAKE_OFF_WORD := {Binding.Kind.COLLAR: "取下", Binding.Kind.BELL_COLLAR: "取下", Binding.Kind.SHOCK_COLLAR: "取下", Binding.Kind.VIBRATION_EGG: "取下", Binding.Kind.INSERT_WAND: "取下", Binding.Kind.CLASSIC_INSERT: "取下"}
static func take_off_word(item: Binding) -> String:
	return TAKE_OFF_WORD.get(item.kind, "解开")

func hand_hint(slot: StringName) -> String:
	if actor.escape.toe_assists(slot): return "脚趾辅助 · 基础力量、灵巧 ×2"
	if actor.escape.toes_reach(slot) and not actor.escape.hand_reaches(slot): return "脚趾可使用道具"
	if actor.escape.hand_assists(slot): return "手能碰到 · 基础力量、灵巧 ×2"
	if actor.escape.can_untie(slot):
		var item := body.binding_at(slot)
		return "手能碰到 · 可直接" + take_off_word(item)
	return "手能碰到"

func _hand_rect(slot: StringName) -> Rect2:
	var button := points[slot]
	var heart := sensitivity_labels.get(slot) as Label
	if heart and heart.visible:
		# The same reserved strip holds both icons, including two-digit values.
		return Rect2(heart.position.x - 18, floorf((button.size.y - 16) * 0.5), 16, 16)
	if button.size.x < 110:
		return Rect2(button.size.x - 17, 0, 16, 16)
	return Rect2(button.size.x - 27, floorf((button.size.y - 22) * 0.5), 22, 22)

func _draw_heights(slot: StringName) -> void:
	var button := points[slot]
	var item := body.effective_binding_at(slot)
	if item and item.tamper_tag:
		Style.tamper_marker(button)
	if removable_points.get(slot, false):
		button.draw_rect(Rect2(6, 1, button.size.x - 8, 2), Style.Gold)
	if reachable_points.get(slot, false):
		var tint := Style.Gold if removable_points.get(slot, false) else Style.Mint
		button.draw_texture_rect(CommandFace.symbol_texture(&"hands"), _hand_rect(slot), false, tint)
	var heights: int = point_heights.get(slot, 0)
	var band := floorf((button.size.y - 8.0) / 3.0)
	for i in 3:
		var level := 1 << i
		if heights & level:
			var color: Color = Style.HeightColors[level]
			var y := 4.0 + (2 - i) * band
			if heights == level and not button.button_pressed:
				button.draw_rect(Rect2(0, 0, button.size.x, button.size.y - 1), Color(color, 0.045))
			button.draw_rect(Rect2(3, y, 3, band - 1), color)

func _durability_changed() -> void:
	if not is_visible_in_tree():
		return
	if field_read and actor.escape.target:
		struggle_meter.display(actor.escape.target)
		if actor.escape.target.trait_of("slip_track"):
			slip_meter.display(actor.escape.target)
	else:
		_refresh_selected()

func _condition_changed() -> void:
	if backdrop.is_visible_in_tree():
		_refresh_selected()

func _refresh_sensitivity() -> void:
	for slot in sensitivity_labels:
		var value := body.sensitivity(slot)
		sensitivity_labels[slot].visible = value > 0
		sensitivity_labels[slot].text = str(value) if value > 0 else ""
		points[slot].accessibility_name = tr("%s，敏感度 %d") % [tr(names_by_point[slot]), value] if value > 0 else tr(names_by_point[slot])
		_refresh_slot(slot)
	if sensitivity_labels.has(selected):
		_condition_changed()

func _end_field_read() -> void:
	if field_read:
		field_read = false
		set_live_action(false)

func _yield_to_balance() -> void:
	# A shock can start a balance check inside a live escape. The fall intro owns the pause.
	_end_field_read()
	if backdrop.visible:
		backdrop.hide()
		launcher.show()
		return_focus = null

func set_live_action(active: bool) -> void:
	get_parent().set_restraint_controls(active)
	# Browsing the sheet owns a pause. Lend the world clock back for the action.
	if backdrop.visible:
		get_tree().paused = not active

func _cancel_action(manual := true) -> void:
	if actor.escape.bead_chain>0: return
	_end_field_read()
	actor.escape.cancel()
	if actor.casting_equipment_spell():
		actor.cancel_cast(manual)

func _cast_update(spell: Actor.Spell, result: int, _method: int) -> void:
	if spell == Actor.Talents.BLADE and result == Actor.Spell.Result.SUCCESS and actor.direct_blade():
		_refresh_selected()
		return
	if spell != actor.unlock_spell():
		return
	if result == Actor.Spell.Result.STARTED and backdrop.visible and actor.casting_equipment_spell():
		_dismiss_sheet()
	_refresh_selected()

func _fill_sample_options(slot: StringName) -> void:
	if not trial: return
	sample_type.clear()
	for option in body.sample_options(slot):
		var label := tr(option.name)
		if Binding.Traits.of(option.kind, "upgradable") and not Binding.Traits.of(option.kind, "graded_name"):
			if body.belt_preset.navy and option.advanced: continue
			var grade: int = Binding.ADVANCED_BELT_LEVEL if option.advanced else Binding.Traits.row(option.kind).grade
			label += tr(" · %d 级") % (4 if body.belt_preset.navy else grade)
		sample_type.add_item(label)
		sample_type.set_item_metadata(sample_type.item_count - 1, option)
		if option.advanced and body.belt_preset.black and option.kind == body.default_kind(slot):
			sample_type.select(sample_type.item_count - 1)

func _select(slot: StringName) -> void:
	if slot in Binding.TAPE_SLOTS and not points[slot].visible:
		slot = _hand_target()
	if slot in Binding.EGG_SITES and not body.is_worn(slot):
		var stack := body.egg_slots(slot)
		if not stack.is_empty():
			points[slot].set_pressed_no_signal(false)
			slot = stack.front()
	if (field_read or actor.casting_equipment_spell()) and slot != selected:
		points[slot].set_pressed_no_signal(false)
		return
	if not body.covered_by_suit(slot) and body.covered_by_armbinder(slot) and not body.is_worn(slot):
		points[slot].set_pressed_no_signal(false)
		slot = Binding.JACKET_UPPER if body.jacket_upper() and (not body.jacket_wrist() or slot in Body.SHOULDERS or body.contact_profile(slot) == &"upper_arm") else Binding.JACKET_WRIST
	elif not body.is_worn(slot) and body.covered_by_tape(slot) and not body.covered_by_suit(slot):
		points[slot].set_pressed_no_signal(false)
		slot = _hand_target()
	if slot != selected:
		_cancel_action()
		points[selected].set_pressed_no_signal(false)
		_fill_sample_options(slot)
	selected = slot
	if backdrop.visible and equipped_home.visible:
		selection_by_region[part_region[slot]] = slot
	else:
		_show_region(part_region[slot])
	points[selected].set_pressed_no_signal(true)
	_refresh_selected()
	selection_changed.emit()

func describe_marks(target: Gear, level: int, item: Binding) -> void:
	var locked := item != null and item.locked_at(selected)
	if item and body.covered_by_suit(selected):
		target.display(level,locked,Gear.texture(Gear.Mark.ZIP),"拘束衣覆盖")
	elif item and body.covered_by_tape(selected):
		target.display(level,locked,Gear.texture(Gear.Mark.TAPE),"胶带覆盖")
	elif item and body.covered_by_armbinder(selected):
		target.display(level,locked,Gear.texture(Gear.Mark.SLEEVE),tr("被%s覆盖") % tr(body.arm_cover_name()))
	else:
		target.display(level,locked)

func _draw_location() -> void:
	var canvas := Rect2(Vector2.ZERO,site_preview.size)
	site_preview.draw_rect(canvas, Style.Inset)
	var frame := WornGrid.Diagram.outline(site_preview,canvas.grow(-22))
	var point := frame * WornGrid.Diagram.pin(selected,body.binding_at(selected))
	var hue: Color = WornGrid.GroupColors[part_region[selected]]
	site_preview.draw_dashed_line(Vector2(12,point.y),Vector2(canvas.end.x - 12,point.y),Color(hue,.43),1,4)
	WornGrid.Diagram.mark(site_preview,point,hue)

# Hand targets expose the outer suit without adding worn items or touching inner gear.
func displayed_binding(slot: StringName) -> Binding:
	if body.miracle_rank and not trying: return body.effective_binding_at(slot)
	if body.suit_hand(slot) and (slot in [&"wrist",&"palm",&"fingers"] or body.is_worn(slot)):
		return body.binding_at(Binding.SUIT_FRONT)
	return body.binding_at(slot)

func _refresh_selected(stats: Vector4i = actor.equipment_stats_at(selected)) -> void:
	var item := displayed_binding(selected)
	ratings.present(item, true)
	_motor_readout()
	if nipple_rings:
		nipple_rings.disabled = body.covered_by_suit(&"nipples")
		nipple_rings.set_pressed_no_signal(body.motor != null)
		motor_mode.visible = item != null and item.motor != null and not body.covered_by_suit(selected)
		if motor_mode.visible:
			var target := body.binding_at(selected).display_name if selected == Binding.INSERT else "震动棒" if selected == Binding.WAND else "乳环" if selected == &"nipples" else tr("跳蛋 %d") % (Binding.EGG_SLOTS.find(selected)+1)
			for i in Binding.Motor.NAMES.size():
				motor_mode.set_item_text(i, tr(target) + " · " + tr(Binding.Motor.NAMES[i]))
	preview_lock.visible = not studio.compact and item != null and item.locked_at(selected)
	var kind := item.kind if item else body.default_kind(Binding.SUIT_FRONT if selected == Binding.SUIT_BACK else selected)
	var name_text: String = item.display_name if item else Binding.belt_name(kind, false)
	var dildo_gag := item != null and item.dildo_gag
	var level: int = item.level if item else Binding.Traits.row(kind).grade
	var show_sample := trying and sample_type.item_count > 0
	if show_sample and not item:
		var option: Dictionary = sample_type.get_item_metadata(sample_type.selected)
		kind = option.kind
		name_text = option.name
		dildo_gag = option.dildo_gag
		level = Binding.ADVANCED_BELT_LEVEL if option.advanced else Binding.Traits.row(kind).grade
		if Binding.Traits.of(kind, "upgradable") and body.belt_preset.navy:
			name_text = Binding.belt_name(kind, option.advanced, true, selected)
			level = 4
	if Binding.Traits.of(kind, "plug_socket"): dildo_gag = not item or item.trait_of("deep_gag") > 0
	var template := Binding.Traits.row(kind)
	studio.visible = item != null or show_sample
	site_preview.visible = not studio.visible
	if site_preview.is_visible_in_tree(): site_preview.queue_redraw()
	if studio.is_visible_in_tree() or (studio.compact and item != null):
		var sleeve_grade := Binding.Traits.of(kind, "sleeve")
		var show_sleeve := sleeve_grade > 0
		var asset := equipment_model(kind,item,body.wears_garter())
		if not studio.compact:
			studio.custom_minimum_size.y = 250 if show_sleeve or kind == Binding.Kind.LATEX_SUIT else 220
		if show_sleeve:
			var fitted := body.is_worn(&"armbinder")
			studio.show_armbinder(body.is_worn(&"shoulder_left") if fitted else true,
				body.is_worn(&"armbinder_upper_band") if fitted else sleeve_grade >= 2,
				body.is_worn(&"armbinder_wrist_band") if fitted else sleeve_grade >= 2,asset)
		else:
			studio.show_equipment(asset,kind,level,dildo_gag,selected == Binding.SUIT_BACK)
			if kind == Binding.Kind.SHOCK_COLLAR: studio.show_collar_lights(item.shock if item else null)
	selected_name.text = names_by_point[selected]
	detail.text = "未穿戴"
	notes.text = ""
	var slip_factor := body.upper_slip_factor(item)
	var wrist_blocked := body.cuffed_wrist(item)
	const CUFF_HINT := "先解开手铐"
	var near_hook := item != null and actor.hook_sources.any(func(hook): return hook.in_contact_range(actor))
	var shoulder_hint := "\n正面或背面都能借力" if near_hook else ""
	const HOOK_ACTIVE := "\n借力中 · 挣扎、滑脱 ×2"
	const SHOULDER_HINT := "滑脱需先解开一侧肩绳"
	const HALF_HINT := "单侧肩绳 · 滑脱伤害减半"
	marks.visible = item != null or show_sample
	if item or show_sample:
		selected_name.text = name_text
		detail.text = "双手" if not item and kind == Binding.Kind.TAPE_SEPARATE else names_by_point[selected]
		describe_marks(marks,level,item)
		if item and item.upper_rope:
			if wrist_blocked: notes.text += CUFF_HINT + "。"
			if slip_factor == 0.0: notes.text += SHOULDER_HINT + "。"
			elif slip_factor < 1.0: notes.text += HALF_HINT + "。"
			if selected in Body.SHOULDERS:
				notes.text += HOOK_ACTIVE if item.hook_assisted else shoulder_hint
			if selected in Body.Upper.CHEST_ANCHORS:
				var chest := body.binding_at(body.chest_belt_slot())
				if chest and chest.is_chest_rope: notes.text += tr("\n解开这段绳，胸绳也会脱落。")
			if actor.prayer_bound:
				notes.text += tr("\n后手观音缚 · ") + Body.Upper.prayer_effect_text()
		elif Binding.is_chest_rope_at(selected, kind):
			notes.text = tr("可切割或徒手解开")
		elif kind == Binding.Kind.TAPE_SEPARATE:
			notes.text = tr("掌、指共用耐久。")
			var single := item != null and not Binding.TAPE_HANDS.all(body.is_worn)
			if single: notes.text += tr("只剩%s。") % tr(names_by_point[selected])
			if not item or body.hand_capacity == 1:
				notes.text += tr("双手共用一个道具栏。")
		elif kind == Binding.Kind.TAPE_TOGETHER:
			notes.text = tr("双手共用耐久 · 无法持物")
		elif Binding.Traits.of(kind, "jacket"):
			notes.text = tr("胸下皮带 · 手腕") if kind == Binding.Kind.JACKET else tr("双肩、胸侧 · 加固皮带")
			if body.jacket_wrist() and body.jacket_upper(): notes.text += tr(" · 挣扎伤害减半")
			if item and item.hook_assisted: notes.text += tr("\n借力中 · 挣扎 ×2")
			elif near_hook: notes.text += tr("\n面向挂钩借力")
		elif Binding.Traits.of(kind, "sleeve"):
			if item and item.zipper_open:
				notes.text = tr("拉链已开 · 解除大臂加固带")
			elif item and not body.sleeve_allows_slip_attempt(item):
				notes.text = tr("滑脱需先卸下肩带")
			elif item and item.slip_floor_ratio() > 0.0 and item.slip_room() <= 0.000001:
				notes.text = tr("滑脱需先松开加固带")
			if Binding.Traits.of(kind, "prayer_sleeve") and near_hook:
				if body.is_worn(Binding.JACKET_UPPER): notes.text += tr("\n先解开大臂加固带")
				elif item and item.has_lock: notes.text += tr("\n先给袋身开锁")
				else: notes.text += tr("\n背对挂钩可脱袋")
			if kind == Binding.Kind.PRAYER_ARMBINDER and not item:
				notes.text = tr("脱袋后还穿着普通单手套。\n") + Body.Upper.prayer_effect_text()
		elif kind == Binding.Kind.REINFORCEMENT_BELT:
			if body.prayer_pose():
				notes.text += tr("\n下方 · 大臂加固带") if selected == Binding.JACKET_UPPER else tr("\n上方 · 手腕加固带")
			notes.text += tr("\n挣扎伤害减半 · 无法滑脱") if selected == &"armbinder_upper_band" else tr("\n挣扎伤害减半 · 滑脱灵巧 0")
			if item and item.hook_assisted: notes.text += tr("\n借力中 · 挣扎 ×2") if item.upper_band else HOOK_ACTIVE
			elif near_hook: notes.text += tr("\n背对挂钩借力")
		elif kind == Binding.Kind.SHOULDER_STRAP:
			notes.text += HOOK_ACTIVE if item and item.hook_assisted else shoulder_hint
		elif kind == Binding.Kind.CHASTITY_BELT:
			notes.text = tr("先开锁，再徒手解开") if item and item.has_lock else tr("用手解开。")
		elif Binding.Traits.of(kind, "key_only"):
			if kind == Binding.Kind.HANDCUFFS and body.is_worn(Body.Upper.WRIST_SLOT):
				notes.text = tr("腕绳无法挣脱 · ")
			if Binding.Traits.of(kind, "weakens"): notes.text += tr("基础力量 −1")
			if kind == Binding.Kind.ANKLE_STOCKS: notes.text += tr("移速、步幅和转身速率 −25%\n移动体力消耗 +25%")
		elif kind == Binding.Kind.HIGH_HEELS:
			notes.text += tr("\n足部栏禁用")
		elif kind == Binding.Kind.ANAL_HOOK:
			if body.covered_for_tools(selected): notes.text = tr("先解开外层装备。")
			elif near_hook: notes.text = tr("背对挂钩借力")
			var anchors := PackedStringArray()
			for point in [&"neck",&"wrist",Binding.Upper.WRIST_SLOT]:
				if body.hook_anchor(point,body.binding_at(point)): anchors.append("项圈" if point == &"neck" else "腕绳")
			notes.text += "\n" + (tr("未链接") if anchors.is_empty() else tr("链接 · ") + "、".join(anchors))
			if item: notes.text += tr(" · 需要力量 %d") % item.bead_strength()
		elif kind == Binding.Kind.BEADS:
			if body.covered_for_tools(selected): notes.text = tr("先解开外层装备。")
			elif near_hook: notes.text = tr("背对挂钩，勾住后向外移")
		elif Binding.Traits.of(kind, "insert_pulse"):
			notes.text = tr("先解开外层装备。") if body.covered_for_tools(selected) else tr("%s每次震动都会引起轻微牵扯。") % tr(name_text)
		elif kind == Binding.Kind.WAND:
			notes.text = tr("取下腿环后，震动棒会脱落。") if body.wears_garter() else tr("解开大腿根的拘束具后，震动棒会脱落。")
		elif kind == Binding.Kind.VIBRATION_EGG:
			notes.text = tr("先解开%s。") % tr(body.inner_cover().display_name) if body.egg_blocked(selected) else tr("双手自由可取下")
		elif kind == Binding.Kind.GARTER:
			notes.text = tr("取下腿环，环内物品会掉落。")
		elif kind == Binding.Kind.BELL_RING:
			notes.text += tr("\n双臂自由时可用空手按住铃铛。")
			if level == 4: notes.text += tr("铃声提高一档。")
		elif Binding.Traits.of(kind, "release_gain"):
			notes.text += tr("双手自由可取下 · 基础快感 +%d") % Binding.Traits.of(kind, "release_gain")
		elif Binding.Traits.of(kind, "mouth_piece") and template.grade == 1:
			notes.text += tr("\n口部施法成功率 −%d%%") % Binding.Traits.of(kind, "mouth_bound")
		elif kind == Binding.Kind.PLUG_CORE:
			notes.text += tr("\n挣扎或用挂钩勾出")
		elif Binding.Traits.of(kind, "plug_socket"):
			notes.text += tr("\n可单独挣扎内件。") if dildo_gag else tr("\n内件已脱落 · 口部施法基础成功率 50%")
		elif kind == Binding.Kind.CLOTH_WAD:
			notes.text += tr("\n体力恢复 −40% · 口部施法基础成功率 50%")
		elif kind == Binding.Kind.MUZZLE:
			if not item or body.muzzle_state() < Binding.State.LOOSE: notes.text += tr("\n体力恢复 −40%")
			notes.text += tr("\n取下口球时，口套一同脱落。")
		elif item and item.family == Binding.Family.COLLAR:
			notes.text += tr("\n%s · 行动消耗的体力 +%d%%") % [tr(Binding.STATE_NAMES[item.state()]), roundi((body.stamina_cost_factor - 1.0) * 100)]
			if item.charm: notes.text += tr("\n附魔 · ") + tr(Binding.CHARM_TEXT[item.charm])
			if item.kind == Binding.Kind.BELL_COLLAR:
				notes.text += tr("\n双臂自由时可用空手按住铃铛")
		if Binding.Traits.of(kind, "head_harness") or (item and body.harness_secures_blindfold(item)):
			notes.text += tr("\n眼罩主动滑脱效果减半")
		var show_hook := near_hook or (item != null and item.hook_assisted)
		if show_hook and selected in Binding.ARM_HOOKS and item and not body.covered_for_tools(selected) and not body.cuffed_wrist(item) and not item.hook_target(selected).is_empty():
			notes.text += HOOK_ACTIVE if item.hook_assisted else tr("\n背对挂钩")
		if show_hook and selected in Binding.FACE_HOOKS and body.face_hook_exposed(selected):
			if selected == &"eyes":
				notes.text += tr("\n借力中 · 滑脱 ×2") if item.hook_assisted else tr("\n眼罩松动后可正面借力")
			else:
				notes.text += HOOK_ACTIVE if item.hook_assisted else tr("\n面向挂钩")
		if show_hook and selected in Binding.LEG_HOOKS and item and not item.hook_target(selected).is_empty():
			notes.text += HOOK_ACTIVE if item.hook_assisted else tr("\n面向挂钩")
		if show_hook and selected in Binding.FOOT_HOOKS and item and item.trait_of("slip_track"):
			notes.text += HOOK_ACTIVE if item.hook_assisted else tr("\n仰躺时可用中、低位挂钩")
		if dildo_gag:
			notes.text += tr("\n体力恢复 −40% · 松脱后口部施法基础成功率 25%")
	if body.miracle_rank and not trying and not item:
		notes.text = ""
	elif body.suit_hand(selected):
		notes.text = tr("用针或锋利的铁片刺破" if encounter else "用附魔小刀刺破") if body.needs_puncture(selected) else tr("可切割")
	elif body.covered_by_suit(selected):
		notes.text = tr("先脱下拘束衣。")
	elif selected == Binding.SUIT_FRONT and body.wearing_stocks:
		notes.text = tr("先解开木枷。")
	elif kind == Binding.Kind.LATEX_SUIT_II:
		notes.text = tr("已破损 · 可切割手部") if item and item.leaking else tr("针或锋利的铁片可刺破拘束衣手部" if encounter else "附魔小刀可刺破拘束衣手部")
	elif selected in Binding.SUIT_ZIPS and (item or show_sample):
		if item and item.locked_at(selected): notes.text = tr("拉链已锁")
		elif near_hook: notes.text = tr("勾住拉链后起身")
		if not item and not body.can_wear_suit(): notes.text = tr("后背只能用直臂缚。")
	elif body.covered_by_tape(selected):
		notes.text = tr("先解开外层胶带。")
	elif body.covered_by_armbinder(selected):
		if selected in Binding.TAPE_SLOTS:
			notes.text += "\n" + tr("被%s覆盖") % tr(body.arm_cover_name()) + " · " + tr("无法借力")
		else:
			notes.text += tr("\n被覆盖 · 禁用道具和借力")
	selected_name.tooltip_text = selected_name.text
	detail.modulate = Highlight if item and item.locked_at(selected) else Color.WHITE
	if selected in Binding.EGG_SITES and not item:
		notes.text = ""
		selected_name.text = names_by_point[selected]
		detail.text = "未穿戴"
	elif item or trying:
		var gear: Binding.SensitiveEquipment = body.active_gear.get(item) if item else template.get("gear")
		if trying and selected in Binding.CHEST_SLOTS and not item and not body.can_equip_chest_rope() and not body.covered_by_suit(selected):
			notes.text += tr("\n需正面绳缚 · 大臂上侧和手肘上方")
		if item and item.kind == Binding.Kind.BEADS:
			notes.text += tr("\n需要力量 %d · 每颗基础快感 +%d") % [item.bead_strength(),Binding.BEAD_SIZES[item.level].gain]
		elif gear and gear.has_tension and kind != Binding.Kind.ANAL_HOOK:
			notes.text += tr("\n每 %s 体力牵扯一次 · 基础快感 +%s") % [gear.stamina_interval, gear.base_pleasure]
	if selected in [&"mouth", Binding.MUZZLE] and body.is_worn(Binding.MUZZLE):
		notes.text += "\n" + body.muzzle_hint()
	if Binding.K9Plus.is_plus(item): notes.text = Binding.K9Plus.hint(actor,selected,item)
	notes.text = notes.text.strip_edges()
	notes.visible = not notes.text.is_empty()
	tracks.visible = item != null
	struggle_meter.visible = item != null and not item.trait_of("accessory") and item.family != Binding.Family.CUFF
	if item:
		if struggle_meter.visible:
			struggle_meter.display(item)
		if item.trait_of("slip_track"):
			slip_meter.display(item)
	slip_meter.visible = item != null and item.trait_of("slip_track") > 0
	displayed_strength = stats.x + stats.z
	displayed_recovery = actor.recovery_stage()
	strength_readout.display(stats.x, stats.y, stats.z)
	displayed_dexterity = stats.w
	var dex := item.action_dexterity(displayed_dexterity) if item else displayed_dexterity
	dexterity.text = str(dex)
	proficiency.text = str(actor.magic_proficiency)
	sensitivity.visible = body.sensitivity(selected) > 0
	if sensitivity.visible:
		sensitivity.text = tr("敏感度　%d") % body.sensitivity(selected)
	var casting := actor.casting_equipment_spell()
	var reading := casting or (actor.escape.target != null and actor.escape.balance == null and actor.escape.slip_round == null)
	if trial:
		sample_type.visible = trying and sample_type.item_count > 1 and not item
		add_lock.visible = trying and not body.covered_for_tools(selected) and item != null and item.trait_of("lockable") > 0 and not item.locked_at(selected)
		var adding_egg := selected in Binding.EGG_SITES and not item
		equip.visible = trying and selected not in [Binding.WAND, Binding.PLUG_CORE, Binding.SUIT_BACK] and (sample_type.item_count > 0 or item != null or adding_egg)
		equip.disabled = (not item and body.blocked_by_chastity(selected)) or body.fitting_blocked(selected) or (selected == Binding.SUIT_FRONT and not item and not body.can_wear_suit())
		equip.text = "取下" if item else "戴上"
		if not item and selected in Binding.TAPE_HANDS: equip.text = "双手分别包裹"
		if adding_egg:
			equip.disabled = add_egg_buttons[selected].disabled
			equip.text = "已满" if equip.disabled else "添加跳蛋"
	var accessible := item != null and not body.covered_by_suit(selected) and not body.covered_by_tape(selected)
	var show_actions := accessible and not trying and not reading
	var hand_removal := actor.escape.can_untie(selected)
	untie.visible = hand_removal
	untie.disabled = not actor.escape.can_start(selected, Binding.Method.UNTIE)
	untie.tooltip_text = ""
	untie.accessibility_name = take_off_word(item) if item else "解开"
	struggle.visible = accessible and item.allows(Binding.Method.STRUGGLE)
	struggle.accessibility_name = "挣扎"
	struggle.tooltip_text = CUFF_HINT if wrist_blocked else ""
	if selected in [&"mouth", Binding.MUZZLE] and body.muzzle_factor() == 0.0: struggle.tooltip_text = "先松开或切开口套"
	if selected==Binding.BEADS and item and actor.escape.bead_margin()<0:
		struggle.tooltip_text = tr("需要 %d 点力量") % item.bead_strength()
	if struggle.visible and item.locked_at(selected):
		var limit := item.struggle_damage_limit(actor.struggle_strength_at(selected))
		if is_finite(limit):
			struggle.tooltip_text = tr("挣扎最多再降低 %s 点耐久") % RestraintMeter.format_amount(limit) if limit > 0.0 else tr("力量不足，无法继续挣扎")
			if limit <= 0.0:
				struggle.accessibility_name = "挣扎 · 力量不足" if backdrop.visible else "挣扎"
	slip.visible = accessible and item.trait_of("slip_track") > 0
	effort_buttons.visible = show_actions and (struggle.visible or slip.visible or untie.visible)
	_refresh_tools(item if show_actions else null)
	finish_bar.visible = reading
	cancel.visible = reading and actor.escape.bead_chain==0
	if reading:
		var continuous := not casting and actor.escape.method in [Binding.Method.STRUGGLE, Binding.Method.SLIP]
		cancel.text = ("停止挣扎" if actor.escape.method == Binding.Method.STRUGGLE else "停止滑脱") if continuous else "取消"
		finish_bar.value = actor.cast_progress if casting else actor.escape.progress
	var threshold := roundi(100 * item.effective_slip_threshold(dex)) if item else 0
	slip.tooltip_text = tr("任一耐久 ≤ %d%% 可滑脱") % threshold
	if slip_factor == 0.0:
		slip.tooltip_text = SHOULDER_HINT
	elif slip_factor < 1.0:
		slip.tooltip_text = HALF_HINT + "\n" + slip.tooltip_text
	elif item and item.trait_of("sleeve") and not body.sleeve_allows_slip_attempt(item):
		slip.tooltip_text = "先卸下肩带"
	elif item and item.slip_floor_ratio() > 0.0 and item.slip_room() <= 0.000001:
		slip.tooltip_text = "需先松开加固带"
	if item and item.kind == Binding.Kind.HIGH_HEELS and item.locked_at(selected):
		slip.tooltip_text = "开锁后可滑脱"
	if actor.hypnosis.blocked(item, selected):
		var suggestion := &"seal" if selected == &"eyes" else &"toys"
		slip.tooltip_text = "使用清醒之镜解除暗示，或将催眠值降至 %d 以下" % actor.hypnosis.Config.EFFECTS[suggestion].level
	if Binding.K9Plus.ready(item):
		struggle.tooltip_text = notes.text
		slip.tooltip_text = notes.text
	if item and item.wet_left > 0.0:
		if untie.visible: untie.tooltip_text = tr("湿紧 · 解开耗时 +25%")
		if slip.visible: slip.tooltip_text = tr("湿紧 · ") + slip.tooltip_text
	if item and slip.visible and stats.w > actor.dexterity_at(selected):
		slip.tooltip_text += tr("\n环境借力 · 灵巧 +%d") % (stats.w - actor.dexterity_at(selected))
	_action_faces()
	_refresh_energy()

func _refresh_energy() -> void:
	energy.text = actor.stamina_label()
	struggle.disabled = not actor.escape.can_start(selected, Binding.Method.STRUGGLE)
	slip.disabled = not actor.escape.can_start(selected, Binding.Method.SLIP)

const WallSite := preload("res://factory/wall_crevice.gd")

func _tool_site() -> String:
	if encounter: return "墙缝"
	return "固定架" if actor.escape.installation is WallSite else "书桌"

func _refresh_tools(item: Binding) -> void:
	var available: Dictionary = actor.escape.tool_sources(selected) if item or body.suit_hand(selected) else {}
	var locks := 0
	var tools := 0
	for source in tool_buttons:
		var button := tool_buttons[source]
		var tool: Actor.Item = available.get(source)
		button.visible = tool != null
		if not tool:
			if button.has_meta(&"tool"): button.remove_meta(&"tool")
			continue
		var is_lock := tool.use_method in [Binding.Method.PICK, Binding.Method.KEY]
		var row := lock_row if is_lock else tool_row
		if button.get_parent() != row:
			button.reparent(row, false)
		row.move_child(button, locks if is_lock else tools)
		if is_lock: locks += 1
		else: tools += 1
		var direct := source == Actor.EscapeActions.BLADE_SOURCE
		var place := "魔力刃" if direct else (_tool_site() if source == Actor.EscapeActions.WALL_SOURCE else actor.inventory.slot_label(source))
		button.accessibility_name = "刺破" if body.needs_puncture(selected) else TOOL_NAMES[tool.use_method]
		button.accessibility_description = "%s · %s　%s" % [tr(place), tr(tool.display_name), tool.wear_label()]
		button.set_meta(&"tool", tool)
	unlock_spell.visible = item != null and item.locked_at(selected)
	lock_row.visible = locks > 0 or unlock_spell.visible
	tool_row.visible = tools > 0
	lock_row.move_child(unlock_spell, locks)
	_refresh_spells()

func _action_faces() -> void:
	var named := device.show_action_names
	var symbols := [&"struggle", &"slip", &"untie"]
	for i in effort_buttons.get_child_count():
		var button := effort_buttons.get_child(i) as Button
		button.text = button.accessibility_name if named else ""
		button.icon = null if named else CommandFace.symbol_texture(symbols[i])
		if button.visible: button.accessibility_description = button.tooltip_text
	if unlock_title.visible != named:
		unlock_title.visible = named
		_layout_unlock_spell()
		unlock_spell.queue_redraw()
	for button in tool_buttons.values():
		if button.visible: button.queue_redraw()

func describe_action(preview: Preview, button: Button) -> void:
	if button.has_meta(&"tool"):
		var tool: Actor.Item = button.get_meta(&"tool")
		preview.present(tool.icon, button.accessibility_name, "", button.accessibility_description, "", "")
		return
	var explanation := ""
	if button == struggle: explanation = "消耗体力，降低挣扎耐久。"
	elif button == slip: explanation = "消耗体力，降低滑脱耐久。"
	var hint := _action_block(button) if button.disabled else button.tooltip_text
	preview.present(button.icon, button.accessibility_name, "", "" if button.disabled else explanation, "" if button.disabled else hint, hint if button.disabled else "")

func _action_block(button: Button) -> String:
	var required := Actor.Recovery.ACTIVE if button == unlock_spell else Actor.Recovery.ACTION
	var recovery := actor.recovery_block(required)
	if not recovery.is_empty(): return recovery
	if actor.busy_for_action(required): return "动作进行中"
	return button.tooltip_text if not button.tooltip_text.is_empty() else "当前无法" + button.accessibility_name

func _draw_tool(button: Button, source: int) -> void:
	var tool: Actor.Item = button.get_meta(&"tool")
	var width := button.size.x
	var mid := floorf(button.size.y * .5)
	var direct := source == Actor.EscapeActions.BLADE_SOURCE
	var stamp := ""
	if direct:
		stamp = "×%d" % tool.remaining_uses
	elif source == Actor.EscapeActions.WALL_SOURCE:
		stamp = _tool_site().left(1)
	elif Actor.Inventory.is_hand(source) and actor.inventory.hand_capacity == 2 and actor.inventory.item_at(Actor.Inventory.Slot.LEFT_HAND) and actor.inventory.item_at(Actor.Inventory.Slot.RIGHT_HAND):
		stamp = "左" if source == Actor.Inventory.Slot.LEFT_HAND else "右"
	var label := tr(button.accessibility_name) if device.show_action_names else ""
	if not device.show_action_names and not direct and not stamp.is_empty():
		if source == Actor.EscapeActions.WALL_SOURCE:
			button.draw_line(Vector2(8, 9),Vector2(8, button.size.y - 9), Style.Quiet, 3)
		else:
			var x_mark: float = 8 if source == Actor.Inventory.Slot.LEFT_HAND else width - 8
			Style.spark(button, Vector2(x_mark, mid), 5, Style.Mint)
		stamp = ""
	var stacked := not label.is_empty() and width < 80
	var extra := 0 if stamp.is_empty() else (24 if direct else 18)
	if not stacked and not label.is_empty(): extra += 39
	var at := Vector2(floorf((width - extra) * .5), 11 if stacked else mid - 1)
	var side := 18.0 if stacked else clampf(width - extra - 4, 14, 32)
	if not device.show_action_names and tool.use_method == Binding.Method.KEY and tool.supply_id == &"binding_key":
		Style.draw_key(button, at + Vector2(-7,6), 6.5, -.7, Style.Gold)
	else:
		button.draw_texture_rect(tool.icon,Rect2(at - Vector2.ONE * side * .5,Vector2.ONE * side),false)
	var x := at.x + side * .5 + 2
	if stacked:
		button.draw_string(CommandFace.BodyFont, Vector2(0,34),label,HORIZONTAL_ALIGNMENT_CENTER,width,14,Paper)
	elif not label.is_empty():
		button.draw_string(CommandFace.BodyFont,Vector2(x,mid+5),label,HORIZONTAL_ALIGNMENT_LEFT,38,16,Paper)
		x += 39
	if not stamp.is_empty():
		button.draw_string(CommandFace.BodyFont,Vector2(x,at.y+6),stamp,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Style.Highlight if direct else Style.Quiet)
	elif source == Actor.Inventory.Slot.FEET:
		button.draw_set_transform(Vector2(at.x+12,at.y+4),0,Vector2.ONE * .37)
		CommandFace.footprints(button,Style.Mint)
		button.draw_set_transform(Vector2.ZERO)
	if not tool.reusable and tool.maximum_uses > 1:
		Style.wear_marks(button, Rect2(5,button.size.y-5,width-10,3),tool,1)

func _use_tool(source: int) -> void:
	var tool := actor.escape.tool_at(selected, source)
	if tool and tool == tool_buttons[source].get_meta(&"tool", null):
		_act(tool.use_method, source)
	else:
		_refresh_selected()

func _disabled_action(event: InputEvent, button: Button) -> void:
	if not button.disabled or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	if not actor.busy_for_spell() and button == unlock_spell:
		$"../MagicHUD".report_unavailable(actor.unlock_spell(), selected)
		return
	actor.action_reported.emit(_action_block(button), &"blocked")

func _act(method: Binding.Method, source := -1) -> void:
	if not field_read and not trying and actor.escape.start(selected, method, source):
		if actor.escape.bead_steps and backdrop.visible:
			_dismiss_sheet()
		if selected == Binding.BEADS and method == Binding.Method.STRUGGLE:
			_refresh_selected()
			return
		if (actor.escape.target or backdrop.visible) and not actor.escape.balance and not actor.escape.slip_round:
			begin_field_read()
		_refresh_selected()

func begin_field_read() -> void:
	field_read = true
	set_live_action(true)

func _refresh_spells() -> void:
	if not unlock_spell.visible: return
	var spell := actor.unlock_spell()
	var readout: SpellReadout = $"../MagicHUD".spell_readout(spell)
	unlock_spell.accessibility_name = spell.resource_name
	var has_state := readout.has_state
	if unlock_title.text != spell.resource_name or _unlock_has_state != has_state:
		_unlock_has_state = has_state
		unlock_title.text = spell.resource_name
		_layout_unlock_spell()
	_unlock_cost = actor.unlock_cost(spell, selected)
	var reason := actor.unlock_reason(_unlock_cost)
	unlock_spell.accessibility_description = readout.summary_for(_unlock_cost) + "　" + readout.parts_hint(spell)
	if not reason.is_empty(): unlock_spell.accessibility_description += "　" + (reason if _unlock_cost < 0 else "魔力不足")
	unlock_spell.disabled = actor.busy_for_spell() or readout.method == Actor.Spell.Method.NONE or not reason.is_empty() or not actor.recast_block(spell).is_empty()
	unlock_title.self_modulate = CommandFace.Disabled if unlock_spell.disabled else CommandFace.Paper
	unlock_spell.queue_redraw()

func _layout_unlock_spell() -> void:
	var area := unlock_spell.size
	if area.x <= 4 or unlock_title.text.is_empty(): return
	var y := area.y * .5
	if not unlock_title.visible:
		var edge := minf(34, area.y - 6)
		var left := floorf(minf((area.x - edge) * .5, area.x - edge - 42))
		_unlock_icon = Rect2(left, y - edge * .5, edge, edge)
		_unlock_parts = Vector2(area.x - 21, y - 8)
		_unlock_jewel = Vector2(area.x - 30, y + 8)
	elif area.x >= 212:
		var left := maxf(4, (area.x - (262 if _unlock_has_state and area.x >= 268 else 206)) * .5)
		_unlock_jewel = Vector2.ZERO
		_unlock_icon = Rect2(left, y - 12, 24, 24)
		_unlock_parts = Vector2(left + 122, y)
		SpellReadout.fit_title(unlock_title, Vector2(left + 68, y), 78, 15)
	elif area.x >= 126:
		_unlock_icon = Rect2(4, y - 11, 22, 22)
		_unlock_parts = Vector2(area.x - 21, y - 8)
		_unlock_jewel = Vector2(area.x - 30, y + 8)
		SpellReadout.fit_title(unlock_title, Vector2(area.x * .5 - 5, y), area.x - 64, 15)
	else:
		# Multiple physical keys can share this row. Move all marks below the name.
		var mid := area.x * .5
		_unlock_icon = Rect2(mid - 34, y, 16, 16)
		_unlock_parts = Vector2(mid - 7, y + 8)
		_unlock_jewel = Vector2(mid + 9, y + 8)
		SpellReadout.fit_title(unlock_title, Vector2(mid, y - 9), area.x - 4, 14)

func _draw_unlock_spell() -> void:
	var spell := actor.unlock_spell()
	var readout: SpellReadout = $"../MagicHUD".readouts[spell]
	var area := unlock_spell.size
	unlock_spell.draw_texture_rect(CommandFace.spell_texture(spell), _unlock_icon, false, unlock_title.self_modulate)
	CommandFace.cooldown_sweep(unlock_spell, _unlock_icon, readout.cooldown_fraction)
	if _unlock_jewel == Vector2.ZERO:
		readout.draw_requirements(unlock_spell, _unlock_parts, actor.mana, _unlock_has_state and area.x >= 268, _unlock_cost)
	else:
		readout.draw_parts(unlock_spell, _unlock_parts, 16)
		readout.draw_price(unlock_spell, _unlock_jewel, actor.mana, _unlock_cost, true)

var _last_unlock_clock := -1

func _physics_process(delta: float) -> void:
	if unlock_spell.is_visible_in_tree():
		var clock := ceili(actor.cooldown_left(actor.unlock_spell()) * 10.0)
		if clock != _last_unlock_clock:
			_last_unlock_clock = clock
			_refresh_spells()
		elif clock > 0:
			unlock_spell.queue_redraw()
	if motor_label.visible or shock_meter.visible: _motor_readout()
	if not is_visible_in_tree():
		return
	if last_on_stool != actor.on_stool or last_support != actor.support_height() or last_reach_dexterity != actor.dexterity:
		_refresh_heights()
	var stats := actor.equipment_stats_at(selected)
	if stats.x + stats.z != displayed_strength or stats.w != displayed_dexterity:
		_refresh_selected(stats)
	elif backdrop.visible:
		strength_readout.display(stats.x, stats.y, stats.z)
	if field_read:
		if get_tree().paused:
			return
		if actor.casting_equipment_spell():
			finish_bar.value = actor.cast_progress
			return
		actor.escape.advance(delta)
		if actor.escape.bead_chain>0: cancel.hide()
		if actor.escape.target:
			finish_bar.value = actor.escape.progress
		else:
			_end_field_read()
			_refresh_selected()
	elif backdrop.visible:
		# Keep the player on the same clock as the approaching escort.
		if actor.exhausted and encounter and encounter.awaiting_pickup(): return
		if actor.advance_condition(delta):
			actor.recover_stamina(delta)
	elif actor.casting_equipment_spell():
		finish_bar.value = actor.cast_progress

func _show_equipped() -> void:
	all_button.set_pressed_no_signal(true)
	equipped_home.show()
	for i in regions.size():
		regions[i].hide()
		region_buttons[i].set_pressed_no_signal(false)

func _pick_region(index: int) -> void:
	if field_read or actor.escape.target or actor.casting_equipment_spell():
		if equipped_home.visible: _show_equipped()
		else: _show_region(part_region[selected])
		return
	equipped_home.hide()
	if selection_by_region.has(index):
		_select(selection_by_region[index])
		return
	var first: StringName
	for point in part_region:
		if part_region[point] == index:
			if first == &"": first = point
			if body.is_worn(point):
				first = point
				break
	_select(first)

func _show_region(index: int) -> void:
	all_button.set_pressed_no_signal(false)
	equipped_home.hide()
	for i in regions.size():
		regions[i].visible = i == index
		region_buttons[i].set_pressed_no_signal(i == index)
	selection_by_region[index] = selected

func _build_region(index: int, page: VBoxContainer) -> void:
	var region: Dictionary = body.REGIONS[index]
	for group in region.groups:
		var singles: Array = []
		for part in group.parts:
			if part.size() == 2:
				singles.append(part)
				if part[0] == Binding.SUIT_FRONT: singles.append([Binding.SUIT_BACK, Binding.zipper_label(Binding.SUIT_BACK)])
				continue
			if not singles.is_empty():
				_part_row(page,group.name,singles,index)
				singles = []
			_part_row(page,part[1],part[2],index)
		if not singles.is_empty():
			_part_row(page,group.name,singles,index)

	if trial and part_region.get(&"nipples", -1) == index:
		nipple_rings = CheckButton.new()
		nipple_rings.text = "调试 · 震动乳环"
		nipple_rings.custom_minimum_size.y = 36
		nipple_rings.toggled.connect(func(worn: bool):
			body.nipple_rings = worn
			_select(&"nipples")
		)
		page.add_child(nipple_rings)
		motor_mode = OptionButton.new()
		for label in Binding.Motor.NAMES: motor_mode.add_item(label)
		motor_mode.item_selected.connect(func(index: int):
			var item := body.binding_at(selected)
			if item and item.motor:
				item.motor.switch_mode(index)
				_motor_readout()
		)
		page.add_child(motor_mode)
		var buttons := HBoxContainer.new()
		page.add_child(buttons)
		for site: StringName in Binding.EGG_SITES:
			var add := Button.new()
			add.text = tr("+ 跳蛋 · ") + Binding.EGG_SITES[site]
			add.tooltip_text = "两处合计最多 3 个"
			add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			add.custom_minimum_size.y = 36
			add.pressed.connect(_add_egg.bind(site))
			add_egg_buttons[site] = add
			buttons.add_child(add)

func _add_egg(site: StringName) -> void:
	if not trial or field_read or actor.casting_equipment_spell(): return
	var slot := body.equip_egg(site)
	if slot != &"": _select(slot)

func _draw_hud_charge() -> void:
	if ratings.percent < 0: return
	var center := Vector2(28,roundf(hud_charge.size.y * .5))
	ratings.draw_scale(hud_charge,"剩余电量",ratings.rows["剩余电量"],center,50)

func _motor_readout() -> void:
	var item := body.binding_at(selected) if trying else body.effective_binding_at(selected)
	shock_meter.display(item.shock if item else null)
	if ratings.percent >= 0 and item and (item.motor or item.shock): ratings.refresh_charge(item)
	if item and item.shock and studio.source and studio.source.resource_path == ModelPaths[item.kind]:
		studio.show_collar_lights(item.shock)
	if shock_mode:
		shock_mode.visible = trying and shock_meter.visible and not body.covered_by_suit(selected)
		if shock_mode.visible:
			shock_mode.disabled = item.shock.switched_off
			if shock_mode.selected != item.shock.mode: shock_mode.select(item.shock.mode)
	motor_label.visible = item != null and item.motor != null
	# Only the shared tracks move to the HUD. The full ratings stay in the sheet.
	hud_charge.visible = motor_label.visible and not tracks.vertical and ratings.percent >= 0
	if motor_label.visible:
		if motor_mode:
			motor_mode.disabled = item.motor.switched_off or item.motor.continuous
			var mode: int = item.motor.drive_tier if item.motor.continuous else item.motor.mode
			if motor_mode.selected != mode: motor_mode.select(mode)
		motor_label.text = item.motor.readout()
		motor_label.tooltip_text = tr("电量 %d / %d") % [ceili(item.motor.charge), int(item.motor.capacity)]
		if hud_charge.visible:
			hud_charge.text = "%d%%" % ratings.percent
			hud_charge.tooltip_text = motor_label.tooltip_text

func _part_row(page: VBoxContainer, title: String, parts: Array, index: int) -> void:
	var available := parts.filter(func(part: Array) -> bool: return part[0] == Binding.SUIT_BACK or body.standard_slot(part[0]))
	if available.is_empty():
		return
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation",3)
	page.add_child(group)
	if not title.is_empty():
		var heading := Style.label(title,16,Color("#c6d6e8"))
		heading.custom_minimum_size.x = 35
		var heading_row := HBoxContainer.new()
		heading_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.add_child(heading_row)
		heading_row.add_child(heading)
		var rule := HSeparator.new()
		rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading_row.add_child(rule)
	var row := GridContainer.new()
	var sensitive := available.any(func(part: Array) -> bool: return body.has_sensitivity(part[0]))
	row.columns = mini(2 if sensitive or available[0][0] in Binding.EGG_SLOTS else 3, available.size())
	if available[0][0] == &"wrist": row.columns = available.size()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.add_child(row)
	for part in available:
		var slot: StringName = part[0]
		var button := Button.new()
		button.name = slot
		button.text = part[1]
		if available.size()>=3 and button.text.length()>=4:
			button.add_theme_font_size_override("font_size",15)
		button.toggle_mode = true
		button.custom_minimum_size.y = 42
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select.bind(slot))
		button.draw.connect(_draw_heights.bind(slot))
		row.add_child(button)
		part_region[slot] = index
		points[slot] = button
		names_by_point[slot] = "双臂" if slot == &"armbinder" else part[1]
		if body.has_sensitivity(slot) and slot not in Binding.EGG_SLOTS:
			var value_label := Label.new()
			value_label.theme_type_variation = &"SensitivityValue"
			value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			button.add_child(value_label)
			value_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
			value_label.offset_left = -35
			value_label.offset_right = -5
			value_label.offset_top = -13
			value_label.offset_bottom = 13
			sensitivity_labels[slot] = value_label
		var group_name: String = body.REGIONS[index].name if title.is_empty() else title
		full_names_by_point[slot] = names_by_point[slot] if slot == &"armbinder" else "%s · %s" % [group_name, part[1]]

func _label(caption: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

func _style_button(button: Button) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 36

func _input(event: InputEvent) -> void:
	if actor.menu_paused or not is_visible_in_tree():
		return
	if event.is_action_pressed("inspect_body"):
		if backdrop.visible:
			_close()
		else:
			_open()
	elif backdrop.visible and event.is_action_pressed("ui_cancel"):
		_close()
	else:
		return
	get_viewport().set_input_as_handled()

func reset_trial() -> void:
	if trial:
		trial.set_pressed_no_signal(false)
		all_button.disabled = false
		_sync_tape_slots()
		rope_controls.hide()

func _open() -> void:
	if get_tree().paused or backdrop.visible or actor.locked or actor.restraint_controls:
		return
	return_focus = get_viewport().gui_get_focus_owner()
	get_tree().paused = true
	reset_trial()
	launcher.hide()
	backdrop.show()
	if body.is_worn(selected):
		_show_equipped()
	else:
		_show_region(part_region[selected])
	_refresh_selected()
	Style.reveal(sheet)
	close_button.grab_focus()

func _close() -> void:
	_cancel_action()
	_dismiss_sheet()

func _dismiss_sheet() -> void:
	backdrop.hide()
	launcher.show()
	get_tree().paused = false
	if is_instance_valid(return_focus) and return_focus.is_visible_in_tree() and not (return_focus is BaseButton and return_focus.disabled):
		return_focus.grab_focus()
	else:
		launcher.grab_focus()
	return_focus = null

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_egg_labels()
		_layout_unlock_spell()
		_refresh_heights()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not actor.menu_paused and is_visible_in_tree() and (backdrop.visible or field_read):
		_cancel_action(false)
		_refresh_selected()
