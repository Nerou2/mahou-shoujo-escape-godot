extends ColorRect

const Passage := preload("res://factory/scene_passage.gd")
const Terms := preload("res://factory/terms.gd")
const Progress := preload("res://player/escape_progress.gd")

const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Device := preload("res://factory/input_device.gd")
const AudioMenu := preload("res://factory/audio_menu.gd")
const DeviceMenu := preload("res://factory/device/device_menu.gd")
const SaveMenu := preload("res://factory/save_menu.gd")
const Binding := preload("res://player/restraint.gd")
const RopePage := preload("res://factory/upper_rope_console.gd")

@onready var hud = get_parent()
@onready var inspector = hud.get_node("BodyInspector")
var panel := PanelContainer.new()
var heading: Label
var spread := HBoxContainer.new()
var commands := VBoxContainer.new()
var home := VBoxContainer.new()
var current_room := Style.label("",21,Style.Print)
var estimate := Style.label("",18,Night.Gold)
var elapsed := Style.label("",20,Night.Gold)
var console: TabContainer
var practice: Button
var sample_grades: Array[Button] = []
var back: Button
var resume := Button.new()
var catalog := Button.new()
var term_button := Button.new()
var save_button := Button.new()
var load_button := Button.new()
var open_console: Button
var abandon := Button.new()
var confirmation := HBoxContainer.new()
var cancel_abandon := Button.new()
var confirm_abandon := Button.new()
var save_first := Button.new()
var switches: Array[CheckBox] = []
var rope_page: RopePage
var fit_list: VBoxContainer
var fit_empty: Label
var fit_rows := {}
var bead_buttons: Array[Button] = []
var hook_buttons: Array[Button] = []
var insert_button: Button
var classic_insert_button: Button
var wand_buttons: Array[Button] = []
var egg_count: Label
var egg_buttons: Dictionary[StringName, Button] = {}
var prior_focus: Control
var paused_trial: Control
var prior_pause := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("#060b14ac")
	z_index = 130
	hide()
	add_child(panel)
	Night.frame(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_theme_constant_override("separation", 16)
	var header := HBoxContainer.new()
	column.add_child(header)
	heading = Style.label("暂停", 31, Style.Paper, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	heading.draw.connect(_draw_heading)
	current_room.clip_text = true
	current_room.custom_minimum_size.x = 210
	current_room.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_theme_constant_override("separation", 22)
	header.add_child(estimate)
	header.add_child(current_room)
	header.add_child(elapsed)
	column.add_child(spread)
	spread.add_theme_constant_override("separation", 23)
	spread.add_child(commands)
	var rule := Control.new()
	rule.custom_minimum_size.x = 1
	rule.draw.connect(func():
		rule.draw_line(Vector2.ZERO,Vector2(0,rule.size.y),Night.Rim)
		Style.spark(rule,Vector2(.5,rule.size.y*.5),6,Night.Violet)
	)
	spread.add_child(rule)
	spread.add_child(home)
	spread.visibility_changed.connect(func():
		estimate.visible = spread.visible
		current_room.visible = spread.visible
		elapsed.visible = spread.visible
	)
	for side in [commands,home]:
		side.custom_minimum_size.x = 308
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 12)
	_add_action(commands, resume, "继续游戏", _resume)
	resume.add_theme_font_size_override("font_size", 25)
	resume.draw.connect(func():
		var c := Vector2(23, resume.size.y * .5)
		resume.draw_colored_polygon(PackedVector2Array([c + Vector2(-6,-9), c + Vector2(9,0), c + Vector2(-6,9)]), Style.Ink)
	)
	var saves := HBoxContainer.new()
	saves.add_theme_constant_override("separation", 8)
	commands.add_child(saves)
	saves.visible = hud.factory != null or hud.stage.has_method("capture_home")
	_add_action(saves, save_button, "存档", _open_saves.bind(true))
	_add_action(saves, load_button, "读档", _open_saves.bind(false))
	save_button.draw.connect(func():
		var c := Vector2(23, save_button.size.y * .5)
		if save_button.disabled:
			save_button.draw_texture(Style.LockIcon, c - Vector2(8,8))
		else:
			SaveMenu.draw_tray(save_button, c, true)
	)
	load_button.draw.connect(func(): SaveMenu.draw_tray(load_button, Vector2(23, load_button.size.y * .5), false))
	catalog.name = "Catalog"
	_add_action(commands, catalog, "图鉴", _open_guide)
	if hud.factory and (Terms.active or hud.factory.initial_alert): _add_action(commands,term_button,"",_show_terms)
	else: term_button.free()
	catalog.draw.connect(func(): Style.draw_book(catalog, Vector2(23, catalog.size.y * .5)))
	var pairing := Button.new()
	pairing.name = "DevicePair"
	_add_action(home, pairing, "郊狼", _open_pairing.bind(pairing))
	DeviceMenu.bind_entry(pairing)
	var audio := Button.new()
	audio.name = "Audio"
	_add_action(home, audio, "设置", _open_audio.bind(audio))
	audio.draw.connect(func(): AudioMenu.settings_icon(audio, Vector2(23, audio.size.y * .5), Style.Highlight))
	var language := preload("res://factory/game_language.gd").picker()
	Device.bind_menu_accept(language)
	home.add_child(language)
	var resolution := preload("res://factory/display_options.gd").new()
	home.add_child(resolution)
	resolution.alignment = HORIZONTAL_ALIGNMENT_CENTER
	resolution.draw.connect(func():
		var c := Vector2(23, resolution.size.y * .5)
		resolution.draw_rect(Rect2(c - Vector2(11,9), Vector2(22,15)), Style.Highlight, false, 2)
		resolution.draw_line(c + Vector2(0,6), c + Vector2(0,10), Style.Highlight, 2)
		resolution.draw_line(c + Vector2(-6,10), c + Vector2(6,10), Style.Highlight, 2)
	)
	var switch := preload("res://factory/marker_switch.gd").new()
	switch.wears_hat = hud.player.build.progress.wears_santa_hat
	home.add_child(switch)
	switch.overhead.custom_minimum_size.y = 56
	home.add_child(switch.overhead)
	switch.overhead.toggled.connect(hud.player.marker.queue_redraw.unbind(1))
	for setting in [switch,language,resolution]:
		setting.custom_minimum_size.y = 56
		Night.action(setting)
	switch.changed.connect(func(enabled: bool): hud.player.marker.use_pixels(enabled))
	column.add_child(confirmation)
	confirmation.hide()
	var consequence := Style.label("本局不结算",18,Night.Gold)
	header.add_child(consequence)
	consequence.hide()
	confirmation.visibility_changed.connect(func(): consequence.visible = confirmation.visible)
	confirmation.add_theme_constant_override("separation",8)
	_add_action(confirmation, cancel_abandon, "取消", _cancel_abandon)
	_add_action(confirmation, save_first, "先存档", _open_saves.bind(true))
	_add_action(confirmation, confirm_abandon, "投降", _surrender)
	if preload("res://factory/build_mode.gd").allows_tools():
		_mount_console(column, header)
	_add_action(commands, abandon, "乖乖投降", _ask_abandon)
	abandon.visible = hud.factory != null
	abandon.flat = true
	abandon.add_theme_color_override("font_color", Style.Quiet)
	abandon.draw.connect(func():
		var c := Vector2(23, abandon.size.y * .5)
		abandon.draw_polyline(PackedVector2Array([c + Vector2(1,-5), c + Vector2(1,-10), c + Vector2(-10,-10),
			c + Vector2(-10,10), c + Vector2(1,10), c + Vector2(1,5)]), Style.Quiet, 2, true)
		abandon.draw_line(c - Vector2(4,0), c + Vector2(11,0), Style.Quiet, 2)
		abandon.draw_polyline(PackedVector2Array([c + Vector2(6,-5), c + Vector2(11,0), c + Vector2(6,5)]), Style.Quiet, 2, true)
	)
	if hud.factory or hud.stage.has_method("leave_residence"):
		var title := Button.new()
		title.name = "ReturnToTitle"
		var can_save: bool = SaveMenu.Slots.Session.current != null and not (hud.factory and hud.factory.debug_factory)
		_add_action(commands,title,"保存并返回主页" if can_save else "返回主页",_return_to_title)
	resized.connect(_layout)
	panel.minimum_size_changed.connect(_layout,CONNECT_DEFERRED)
	get_viewport().gui_focus_changed.connect(_keep_focus)

func _add_action(parent: Container, button: Button, caption: String, action: Callable) -> void:
	button.text = caption
	button.add_theme_font_size_override("font_size", 20)
	Night.action(button, button == resume or button == cancel_abandon)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 52 if parent == confirmation else 56
	button.pressed.connect(action)
	Device.bind_menu_accept(button)
	parent.add_child(button)

func _mount_console(column: VBoxContainer, header: HBoxContainer) -> void:
	console = TabContainer.new()
	practice = Button.new()
	back = Button.new()
	open_console = Button.new()
	_add_action(commands, open_console, "装备调试", _console)
	var console_actions := HBoxContainer.new()
	console_actions.add_theme_constant_override("separation", 8)
	var grades := []
	for i in Binding.BELT_GRADES.size():
		grades.append(tr("%d 级 · %s") % [i + 2, tr(Binding.BELT_GRADES[i])])
	sample_grades = RopePage.choices(console_actions, "单件款式", grades)
	for i in sample_grades.size():
		var button := sample_grades[i]
		button.custom_minimum_size.x = 110
		button.tooltip_text = "统一切换皮带、单件绳索、项圈和皮革踝铐"
		button.pressed.connect(inspector.body.apply_belt_preset.bind(i == 1, i == 2))
	back.text = "返回"
	practice.text = "动作练习"
	console_actions.add_spacer(false)
	console_actions.add_child(practice)
	practice.pressed.connect(_start_practice)
	header.add_child(back)
	back.pressed.connect(_home)
	Device.bind_menu_accept(practice)
	Device.bind_menu_accept(back)
	# Keep the centered tab strip stationary when pages have different heights.
	console.use_hidden_tabs_for_min_size = true
	column.add_child(console)
	column.add_child(console_actions)
	console.visibility_changed.connect(func(): console_actions.visible = console.visible)
	console.add_theme_stylebox_override("panel", Style.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 10, 0))
	for region in inspector.body.REGIONS:
		var grid := GridContainer.new()
		grid.name = region.name
		grid.columns = 2
		grid.add_theme_constant_override("h_separation",12)
		grid.add_theme_constant_override("v_separation",6)
		console.add_child(grid)
	var cuffs: CheckBox
	for slot in inspector.points:
		# The chest piece follows its layer when rings are added or removed.
		if slot in [&"nipples_outer", Binding.SUIT_BACK, Binding.TAPE_HANDS[1]]: continue
		for option in inspector.body.sample_options(slot, true):
			if option.advanced: continue # The preset button chooses the belt for these rows.
			var kind: int = option.kind
			var template := Binding.Traits.row(kind)
			if template.has("gear") and slot != template.gear.covered[0]:
				continue
			var label: String = inspector.names_by_point[slot]
			if kind == Binding.Kind.TAPE_SEPARATE: label = "双手"
			if template.has("gear"):
				var covered := PackedStringArray()
				for point in template.gear.covered:
					covered.append(tr(inspector.names_by_point[point]))
				label = "／".join(covered)
			if kind == Binding.Kind.CHASTITY_BELT: label = "外层"
			var check := _sample_switch(slot, label, option)
			console.get_tab_control(inspector.part_region[slot]).add_child(check)
			switches.append(check)
			if kind == Binding.Kind.HANDCUFFS:
				cuffs = _sample_switch(slot, label, option)
	load("res://factory/mouth_plug_preview.gd").mount(console.get_tab_control(inspector.part_region[&"mouth"]))
	rope_page = RopePage.new(inspector.body, inspector.names_by_point, cuffs)
	console.add_child(rope_page)
	# A site can hold multiple units, so a worn/not-worn switch cannot represent it.
	var grid := console.get_tab_control(inspector.part_region[Binding.EGG_SLOTS[0]])
	for site: StringName in Binding.EGG_SITES:
		_egg_button(grid, site, tr("+ 跳蛋 · ") + tr(Binding.EGG_SITES[site]))
	for level in [3,4]:
		var button := Button.new()
		button.text = tr("+ 震动棒 · %d级") % level
		button.pressed.connect(inspector.body.equip_wand.bind(-1,level))
		Device.bind_menu_accept(button)
		grid.add_child(button)
		wand_buttons.append(button)
	insert_button = _add_insert(grid, Binding.Kind.INSERT_WAND)
	classic_insert_button = _add_insert(grid, Binding.Kind.CLASSIC_INSERT)
	for size_level in Binding.BEAD_SIZES:
		var bead_button := Button.new()
		bead_button.text = "+ " + tr(Binding.BEAD_SIZES[size_level].label) + tr("拉珠")
		bead_button.pressed.connect(inspector.body.equip_beads.bind(size_level))
		Device.bind_menu_accept(bead_button)
		grid.add_child(bead_button)
		bead_buttons.append(bead_button)
		var hook_button := Button.new()
		hook_button.text = tr("+ 肛钩 · %d级") % size_level
		hook_button.tooltip_text = "需先戴项圈或用绳缚住手腕"
		hook_button.pressed.connect(inspector.body.equip_beads.bind(size_level,false,Binding.Kind.ANAL_HOOK))
		Device.bind_menu_accept(hook_button)
		grid.add_child(hook_button)
		hook_buttons.append(hook_button)
	egg_count = Style.label("", 16, Style.Print)
	grid.add_child(egg_count)
	for slot: StringName in Binding.EGG_SLOTS:
		_egg_button(grid, slot, "")
	var fits := preload("res://factory/touch_scroll.gd").new()
	fits.name = "松紧"
	fits.custom_minimum_size = Vector2(646, 300)
	fits.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fits.follow_focus = true
	console.add_child(fits)
	fit_list = VBoxContainer.new()
	fit_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fit_list.add_theme_constant_override("separation", 8)
	fits.add_child(fit_list)
	fit_empty = Style.label("没有可调松紧的装备", 16, Style.Quiet)
	fit_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fit_list.add_child(fit_empty)
	inspector.body.equipment_changed.connect(_sync)
	inspector.body.durability_changed.connect(_sync_fit)

func _sample_switch(slot: StringName, label: String, option: Dictionary) -> CheckBox:
	var check := CheckBox.new()
	check.text = "%s　%s" % [tr(label), tr(option.name)]
	check.custom_minimum_size.y = 35
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	check.set_meta(&"slot", slot)
	check.set_meta(&"part_label", label)
	check.set_meta(&"kind", option.kind)
	check.set_meta(&"dildo_gag", option.dildo_gag)
	check.toggled.connect(_toggle_sample.bind(check))
	Device.bind_menu_accept(check)
	return check

func _sample_slot(check: CheckBox) -> StringName:
	var slot: StringName = check.get_meta(&"slot")
	if slot == &"nipples" and not Binding.Traits.of(check.get_meta(&"kind"), "nipple_ring"):
		return inspector.body.chest_belt_slot()
	return slot

func _toggle_sample(on: bool, check: CheckBox) -> void:
	if not on and check.get_meta(&"kind") == Binding.Kind.TAPE_SEPARATE:
		inspector.body.remove_sample_tape_pair()
		return
	inspector.body.set_sample_worn(_sample_slot(check), on, check.get_meta(&"kind"), check.get_meta(&"dildo_gag"))

func _fit_row(slot: StringName) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size.y = 40
	fit_list.add_child(row)
	var caption := Style.label("", 16, Style.Print)
	caption.custom_minimum_size.x = 236
	caption.clip_text = true
	row.add_child(caption)
	var state := Style.label("", 15, Style.Gold)
	state.custom_minimum_size.x = 64
	row.add_child(state)
	var slider := HSlider.new()
	slider.min_value = 1
	slider.max_value = Binding.MAX_TIGHTEN_RATIO * 100
	slider.step = 1
	slider.scrollable = false
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.accessibility_name = inspector.names_by_point[slot] + "松紧"
	row.add_child(slider)
	var percent := SpinBox.new()
	percent.suffix = "%"
	percent.custom_minimum_size.x = 112
	percent.accessibility_name = slider.accessibility_name
	row.add_child(percent)
	slider.share(percent)
	slider.value_changed.connect(func(value: float): inspector.body.set_sample_fit(slot, roundi(value)))
	return {"row": row, "caption": caption, "state": state, "slider": slider, "percent": percent}

func _sync_fit() -> void:
	if not visible or not console or not console.visible: return
	var empty := true
	for slot: StringName in inspector.points:
		var item: Binding = inspector.body.binding_at(slot)
		if not item or item.trait_of("accessory") or item.kind == Binding.Kind.CHASTITY_BELT or slot in Binding.SUIT_ZIPS or inspector.body.covered_by_suit(slot) or inspector.body.covered_by_tape(slot) or (item.gear and slot != item.gear.covered[0]):
			if fit_rows.has(slot): fit_rows[slot].row.hide()
			continue
		empty = false
		if not fit_rows.has(slot): fit_rows[slot] = _fit_row(slot)
		var controls: Dictionary = fit_rows[slot]
		controls.row.show()
		controls.caption.text = tr(inspector.names_by_point[slot]) + "　" + tr(item.display_name)
		controls.caption.tooltip_text = controls.caption.text
		controls.state.text = Binding.STATE_NAMES[item.state()]
		controls.slider.set_value_no_signal(roundi(item.state_ratio(Binding.Method.STRUGGLE) * 100))
	fit_empty.visible = empty

func _egg_button(grid: Control, point: StringName, caption: String) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 35
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(inspector.body.set_sample_worn.bind(point, point in Binding.EGG_SITES))
	Device.bind_menu_accept(button)
	egg_buttons[point] = button
	grid.add_child(button)

func _sync(opening := false) -> void:
	if not visible or not console or not console.visible:
		return
	_sync_fit()
	rope_page.sync(opening)
	var advanced: bool = inspector.body.belt_preset.black
	var navy: bool = inspector.body.belt_preset.navy
	sample_grades[2 if navy else int(advanced)].button_pressed = true
	var shielded: bool = inspector.body.is_worn(Binding.CHASTITY)
	for bead_button in bead_buttons:
		bead_button.disabled = shielded or inspector.body.is_worn(Binding.BEADS) or inspector.body.covered_by_suit(Binding.BEADS)
	for hook_button in hook_buttons:
		hook_button.disabled = bead_buttons[0].disabled or not inspector.body.has_hook_anchor()
	insert_button.disabled = shielded or inspector.body.is_worn(Binding.INSERT) or inspector.body.covered_by_suit(Binding.INSERT)
	classic_insert_button.disabled = insert_button.disabled
	for button in wand_buttons:
		button.disabled = shielded or inspector.body.is_worn(Binding.WAND) or inspector.body.covered_for_tools(&"thigh_root")
	var count: int = inspector.body.egg_slots().size()
	egg_count.text = tr("跳蛋　%d / %d") % [count, Binding.EGG_SLOTS.size()]
	for site in Binding.EGG_SITES:
		egg_buttons[site].disabled = shielded or inspector.body.covered_by_suit(site) or count >= Binding.EGG_SLOTS.size()
	for i in Binding.EGG_SLOTS.size():
		var slot: StringName = Binding.EGG_SLOTS[i]
		var unit = inspector.body.binding_at(slot)
		egg_buttons[slot].disabled = unit == null or inspector.body.egg_blocked(slot) or inspector.body.covered_by_suit(slot)
		egg_buttons[slot].text = tr("取下 %d · %s") % [i+1, tr(Binding.EGG_SITES[unit.egg_site])] if unit else tr("%d · 空") % (i+1)
	# The console keeps its rows while a rope set changes which samples can be added.
	var available := {}
	for check in switches + [rope_page.cuffs]:
		var slot := _sample_slot(check)
		if not available.has(slot): available[slot] = inspector.body.sample_kinds(slot)
		var item = inspector.body.binding_at(slot)
		var kind: int = check.get_meta(&"kind")
		var worn: bool = item != null and item.kind == kind and item.dildo_gag == check.get_meta(&"dildo_gag")
		if kind == Binding.Kind.JACKET: worn = inspector.body.wearing_jacket()
		if kind == Binding.Kind.TAPE_SEPARATE:
			var other: bool = inspector.body.is_worn(Binding.TAPE_HANDS[1])
			var label := "双手" if worn == other else ("左手" if worn else "右手")
			check.text = "%s　%s" % [tr(label), tr(Binding.Traits.row(kind).name)]
			worn = worn or other
		check.icon = Style.LockIcon if worn and item and item.has_lock else null
		check.tooltip_text = "已上锁" if check.icon else ""
		if Binding.Traits.of(kind, "upgradable"):
			var belt_name: String = item.display_name if worn else Binding.belt_name(kind, advanced, navy, slot)
			var part: String = inspector.names_by_point[slot] if slot in Binding.CHEST_SLOTS else check.get_meta(&"part_label")
			check.text = "%s　%s" % [tr(part), tr(belt_name)]
		var blocked := ""
		if inspector.body.fitting_blocked(slot, false):
			blocked = "先脱下高跟鞋" if slot == &"toes" else "先脱下拘束衣"
		elif not worn and inspector.body.blocked_by_chastity(slot):
			blocked = "先取下贞操带"
		elif slot == Binding.SUIT_FRONT and not worn and not inspector.body.can_wear_suit():
			blocked = "先解开木枷" if inspector.body.wearing_stocks else "后背只能用直臂缚"
		elif inspector.body.covered_by_armbinder(slot):
			blocked = "先取下" + inspector.body.arm_cover_name()
		elif inspector.body.covered_by_tape(slot):
			blocked = "先取下外层胶带"
		elif kind == Binding.Kind.TAPE_SEPARATE and not worn and kind not in available[slot]:
			blocked = "先取下手掌和手指上的装备"
		elif Binding.is_chest_rope_at(slot, kind) and not worn and kind not in available[slot]:
			blocked = "先穿戴正面绳缚的大臂上侧和手肘上方两段"
		elif slot == Binding.MUZZLE and not inspector.body.has_harness_gag():
			blocked = "先戴上马具口球"
		elif not worn and kind not in available[slot]:
			blocked = "当前绑法下无法加装"
		elif Binding.Traits.of(kind, "nipple_ring") and not worn and not inspector.body.can_fit_ring(kind):
			blocked = tr("先取下%s") % tr(item.display_name)
		check.disabled = not blocked.is_empty()
		if check.disabled: check.tooltip_text = blocked
		check.accessibility_description = check.tooltip_text
		check.set_pressed_no_signal(worn)

func _layout() -> void:
	if not visible: return
	if is_instance_valid(term_button):
		term_button.text = tr("收押条例　危险值 %s") % Terms.score_text(Terms.effective(Terms.danger+Terms.alert_points(hud.factory.initial_alert),hud.factory.hardcore))
	panel.size = panel.get_combined_minimum_size().max(Vector2(540 if console and console.visible else 352, 0))
	var fit := 1.0
	if size.x > 24 and size.y > 24:
		fit = minf(1.0, minf((size.x - 24) / panel.size.x, (size.y - 24) / panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((size - panel.size * fit) * 0.5).round()

func _home() -> void:
	confirmation.hide()
	var hardcore: bool = hud.factory != null and hud.factory.hardcore
	estimate.visible = hud.factory != null
	if hud.factory:
		var profile: Progress = hud.player.build.progress
		if profile.new_cargo():
			var alert: int = hud.factory.get_node("PatrolEncounter").alert.value
			var cargo := Progress.Cargo.new(hud.player.inventory,hud.factory.exit_gate.access_code)
			cargo.bonus = Progress.Bonus.new(hud.player,alert,hardcore)
			cargo.custody_count = hud.factory.custody_count
			var reward := profile.coin_reward(cargo,alert)
			estimate.text = tr("紧缚奖励 +%d  ") % reward.bound
			if cargo.custody_count:
				estimate.text += tr("收押 ×%.1f  ") % (Progress.custody_percent(cargo.custody_count)/100.0)
			estimate.text += tr("大门撤离预计 +%d 魔法币") % reward.total
		else:
			estimate.text = "紧缚奖励　已结算"
	heading.text = "暂停　硬核模式" if hardcore else "暂停"
	save_button.disabled = hardcore
	save_button.tooltip_text = "硬核模式仅在返回主页时自动存档" if hardcore else ("存档　F5" if not OS.has_feature("mobile") else "")
	load_button.tooltip_text = "读档　F9" if not OS.has_feature("mobile") else ""
	save_button.accessibility_description = save_button.tooltip_text
	if console:
		practice.hide()
		console.hide()
		back.hide()
	spread.show()
	_layout()
	if open_console and open_console.visible: open_console.grab_focus()

func _console() -> void:
	if not console: return
	heading.text = "装备调试"
	practice.show()
	practice.disabled = inspector.actor.locked
	spread.hide()
	back.show()
	console.show()
	_sync(true)
	_layout()
	console.get_tab_bar().grab_focus()

func _start_practice() -> void:
	if not console: return
	var trial = hud.get_node("StruggleTrial")
	hide()
	if trial.start_practice():
		trial.practice_closed.connect(_return_from_practice, CONNECT_ONE_SHOT)
	else:
		_return_from_practice()

func _return_from_practice() -> void:
	show()
	_console()
	practice.grab_focus()

func _restore_panel(origin: Button) -> void:
	panel.show()
	_layout()
	Style.reveal(panel)
	origin.grab_focus()

func _show_terms() -> void:
	var page := preload("res://factory/terms_menu.gd").new()
	page.viewing=true
	page.selected=Terms.active.duplicate()
	page.build=hud.player.build
	page.alert=hud.factory.initial_alert
	page.hardcore=hud.factory.hardcore
	page.back.connect(_restore_panel.bind(term_button))
	panel.hide()
	add_child(page)

func _open_guide() -> void:
	if not panel.visible: return
	var guide = load("res://factory/field_guide.gd").new()
	guide.return_label = "返回暂停菜单"
	if hud.factory: guide.preview_alert = hud.factory.get_node("PatrolEncounter").alert.value
	guide.closed.connect(_restore_panel.bind(catalog))
	panel.hide()
	add_child(guide)

func _open_pairing(origin: Button) -> void:
	panel.hide()
	var menu := DeviceMenu.new()
	menu.closed.connect(_restore_panel.bind(origin))
	add_child(menu)

func _open_audio(origin: Button) -> void:
	panel.hide()
	var menu := AudioMenu.new()
	if hud.factory and hud.factory.has_method("apply_lighting"):
		menu.lighting_changed.connect(Callable(hud.factory,"apply_lighting"))
	if hud.factory: menu.interface_changed.connect(hud.factory.apply_interface)
	menu.opacity_changed.connect(hud.console.apply_opacity)
	if hud.factory:
		# The room's regular visibility update is paused during live preview.
		menu.opacity_changed.connect(func(_percent): hud.factory.get_node("RoomSight").sync())
	menu.closed.connect(_restore_panel.bind(origin))
	add_child(menu)
	for slider in menu.opacity_sliders:
		slider.drag_started.connect(func(): self_modulate.a = 0.0)
		slider.drag_ended.connect(func(_changed): self_modulate.a = 1.0)
	menu.tree_exiting.connect(func(): self_modulate.a = 1.0)

func open_slots(saving: bool) -> void:
	if open_menu(): _open_saves(saving,true)

func _open_saves(saving: bool, direct := false) -> void:
	if not hud.factory and not hud.stage.has_method("capture_home"): return
	if saving and hud.factory and hud.factory.hardcore: return
	panel.hide()
	var menu := SaveMenu.new()
	menu.stage = get_tree().current_scene
	menu.saving = saving
	menu.closed.connect(func():
		if menu.saved_slot:
			if confirmation.visible: _home()
			save_button.text = tr("已存 %02d") % menu.saved_slot
		if direct:
			panel.show()
			_resume()
		else:
			_restore_panel(save_first if confirmation.visible else (save_button if saving else load_button))
	)
	add_child(menu)

func _ask_abandon() -> void:
	save_first.visible = SaveMenu.State.blocked(hud.factory).is_empty()
	heading.text = "乖乖投降？"
	spread.hide()
	confirmation.show()
	Style.reveal(confirmation)
	_layout()
	cancel_abandon.grab_focus()

func _cancel_abandon() -> void:
	_home()
	Style.reveal(spread)
	abandon.grab_focus()

func _draw_heading() -> void:
	var c := Vector2(heading.size.x - 20, roundf(heading.size.y * .5))
	var after_title := heading.get_minimum_size().x + 12
	if after_title > c.x - 20: return
	heading.draw_arc(c, 16, -.42, PI + .42, 30, Style.Rim, 1.0, true)
	heading.draw_arc(c, 16, PI + .82, TAU - .82, 20, Style.Gold, 1.0, true)
	Style.spark(heading, c - Vector2(16,0), 4, Style.Gold)
	Style.draw_key(heading, c + Vector2(-5,4), 4.5, -.68, Style.Gold)
	var start := maxf(after_title, c.x - 84)
	if start < c.x - 30:
		heading.draw_line(Vector2(start,c.y), c - Vector2(23,0), Style.Rim)

func _surrender() -> void:
	var tree := get_tree()
	var alert = hud.factory.get_node("PatrolEncounter").alert
	var rescue := {"stage":alert.security_stage, "family":hud.player.body.primary_family}
	if await Passage.change(tree,Passage.HOME,Passage.Journey.RESCUE) == OK:
		tree.set_meta(Passage.rescue_key(),rescue)
		tree.paused = false

func _return_to_title() -> void:
	if hud.stage.has_method("leave_residence"):
		hud.stage.leave_residence()
		return
	var error := SaveMenu.State.autosave(hud.factory,true)
	if not error.is_empty():
		heading.text = tr(error)
		return
	var tree := get_tree()
	if tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK:
		tree.paused = false

func _resume() -> void:
	hide()
	get_tree().paused = prior_pause
	if paused_trial:
		hud.player.menu_paused = false
		paused_trial.process_mode = Node.PROCESS_MODE_ALWAYS
		paused_trial.resume_from_menu()
		paused_trial = null
	if is_instance_valid(prior_focus) and prior_focus.is_visible_in_tree():
		prior_focus.grab_focus()
	prior_focus = null

func _keep_focus(control: Control) -> void:
	if visible and not is_ancestor_of(control):
		if confirmation.visible: cancel_abandon.grab_focus()
		elif console and console.visible: back.grab_focus()
		else: resume.grab_focus()

func open_menu() -> bool:
	if get_tree().paused or inspector.backdrop.visible or hud.get_node("StruggleTrial").shade.visible:
		return false
	return _open(null)

func pause_trial(trial: Control) -> void:
	if visible: return
	_open(trial)

func _open(trial: Control) -> bool:
	var device_link := get_node_or_null("/root/DeviceLink")
	if device_link != null:
		device_link.stop_output()
	prior_focus = get_viewport().gui_get_focus_owner()
	prior_pause = get_tree().paused
	paused_trial = trial
	if trial:
		trial.process_mode = Node.PROCESS_MODE_DISABLED
	if open_console:
		open_console.visible = trial == null
	hud.player.menu_paused = true
	get_tree().paused = true
	save_button.text = "存档"
	current_room.text = hud.console.location.text
	elapsed.text = hud.console.run_clock.text
	show()
	_home()
	Style.reveal(panel)
	resume.grab_focus()
	return true

func _input(event: InputEvent) -> void:
	if not hud.is_visible_in_tree(): return
	if visible and not panel.visible: return
	if spread.is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo and not event.get_modifiers_mask() and event.keycode in [KEY_F5,KEY_F9]:
		get_viewport().set_input_as_handled()
		_open_saves(event.keycode==KEY_F5)
		return
	var pad := event as InputEventJoypadButton
	var menu_press := pad and pad.pressed and (pad.button_index == JOY_BUTTON_START or (visible and pad.button_index == JOY_BUTTON_B))
	var secondary: bool = visible and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if not menu_press and not secondary and not event.is_action_pressed("ui_cancel"): return
	if visible:
		if confirmation.visible: _cancel_abandon()
		elif console and console.visible: _home()
		else: _resume()
	elif not menu_press and ((hud.console.status_rail.visible and inspector.effects.selected >= 0) or hud.event_log.expanded or (hud.factory and hud.factory.aimed_spell)):
		return
	elif hud.get_node("MagicHUD").panel.visible or not open_menu():
		return
	hud.ui_sounds.click()
	get_viewport().set_input_as_handled()

func _add_insert(grid: Control, kind: int) -> Button:
	var button := Button.new()
	var row := Binding.Traits.row(kind)
	button.text = tr("+ %s · %d级") % [tr(row.name),row.grade]
	button.pressed.connect(inspector.body.equip_insert.bind(-1,false,kind))
	Device.bind_menu_accept(button)
	grid.add_child(button)
	return button
