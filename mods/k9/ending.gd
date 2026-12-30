extends CanvasLayer

const Style = preload("res://factory/interface_finish.gd")
const Night = preload("res://factory/night_ui.gd")
const B = preload("res://player/restraint.gd")
const Terms = preload("res://factory/terms.gd")
const TITLE = "res://factory/title_screen.tscn"
const ACK = &"k9_ack"

var actor
var resume: Button
var finish: Button
var note: Label
var previous_focus: Control
var owns_pause := false

static func matches(body) -> bool:
	if not Terms.rank("k9_mode"): return false
	var gag = body.binding_at(&"mouth")
	if not gag or not gag.dildo_gag or not gag.has_lock: return false
	if not gag.trait_of("ball"): return false
	for slot in [&"armbinder",&"thigh_root"]:
		var paw = body.binding_at(slot)
		var kind = B.Kind.K9_FRONT if slot == &"armbinder" else B.Kind.K9_HIND
		if not paw or paw.kind != kind or paw.family != B.Family.LEATHER or not paw.has_lock: return false
	return true

func _ready() -> void:
	name = "K9Ending"
	actor = get_parent()
	layer = 110
	process_mode = PROCESS_MODE_ALWAYS
	hide()
	set_process(false)
	set_process_input(false)
	# Restore installs the acknowledgment after the individual equipment slots.
	_watch.call_deferred()

func _watch() -> void:
	if not is_inside_tree() or not Terms.rank("k9_mode"): return
	var panel = actor.get_parent().get_node_or_null("Overlay/Location/CommandPanel")
	if panel and panel.get("portrait"):
		var card = preload("res://mods/k9/portrait.gd").new()
		card.panel = panel
		card.actor = actor
		card.ending = self
		panel.portrait.add_child(card)
	actor.body.equipment_changed.connect(_changed)
	_changed()

func _changed() -> void:
	if not matches(actor.body):
		actor.set_meta(ACK,false)
		if owns_pause: _close()
		set_process(false)
	elif not actor.get_meta(ACK,false) and not owns_pause:
		set_process(true)

func _process(_delta: float) -> void:
	var tree := get_tree()
	var stage := tree.current_scene
	if tree.paused or not stage or not stage.is_ancestor_of(actor): return
	if actor.menu_paused or actor.restraint_controls or actor.being_escorted: return
	if not stage.is_processing_unhandled_input() or stage.get("escaped"): return
	set_process(false)
	if actor.get_meta(ACK,false) or not matches(actor.body): return
	if not resume: _build()
	previous_focus = get_viewport().gui_get_focus_owner()
	owns_pause = true
	tree.paused = true
	show()
	set_process_input(true)
	resume.grab_focus()

func _build() -> void:
	var shade := ColorRect.new()
	shade.theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),18)
	shade.color = Color("#090d1dc9")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",Style.box(Night.Ink,Night.Rim,28,24,12))
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",14)
	card.add_child(column)
	column.add_child(Style.label("K9   /   特殊结局",18,Night.Gold))
	column.add_child(Style.label("要在这里结束本局吗？",26,Style.Paper,true))
	column.add_child(Style.label("特殊口球、前爪套和后爪套都已上锁。\n继续游戏后，只有重新满足条件才会再次提示。",18))
	note = Style.label("返回标题不计撤离，不会自动存档。已有存档保留。",15,Night.Violet)
	column.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",14)
	column.add_child(row)
	resume = Button.new()
	finish = Button.new()
	for button in [resume,finish]:
		row.add_child(button)
		button.custom_minimum_size.y = 48
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Night.action(button,button==resume)
	resume.text = "继续游戏"
	finish.text = "结束并返回标题"
	resume.focus_next = resume.get_path_to(finish)
	resume.focus_previous = resume.focus_next
	finish.focus_next = finish.get_path_to(resume)
	finish.focus_previous = finish.focus_next
	for button in [resume,finish]:
		for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
			button.set_focus_neighbor(side,button.focus_next)
	resume.pressed.connect(_choose.bind(false))
	finish.pressed.connect(_choose.bind(true))

func _input(event: InputEvent) -> void:
	# The factory removes gamepad confirm/cancel from the default UI actions.
	# Keep this fallback local to the modal and respect explicit remaps.
	if event is InputEventJoypadButton and event.pressed and not event.is_action("ui_cancel") and not event.is_action("ui_accept"):
		if event.button_index == JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
			_choose(false)
			return
		if event.button_index == JOY_BUTTON_A:
			get_viewport().set_input_as_handled()
			_choose(finish.has_focus())
			return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_choose(false)

func _choose(end_run: bool) -> void:
	if not owns_pause: return
	if not matches(actor.body):
		_changed()
		return
	if end_run:
		var tree := get_tree()
		if tree.change_scene_to_file(TITLE) == OK:
			tree.paused = false
		else:
			note.text = "无法加载标题画面，请继续游戏。"
			resume.grab_focus()
		return
	actor.set_meta(ACK,true)
	_close()

func _close() -> void:
	set_process_input(false)
	hide()
	owns_pause = false
	get_tree().paused = false
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()
	previous_focus = null

func _exit_tree() -> void:
	if owns_pause: get_tree().paused = false
