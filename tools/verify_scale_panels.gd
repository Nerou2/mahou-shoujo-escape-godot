extends "res://tools/touch_input.gd"

const Build := preload("res://player/talent_build.gd")
const Save := preload("res://factory/save_slots.gd")
const Options := preload("res://factory/display_options.gd")
var errors := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Scale panels: " + label)

func _settle() -> void:
	for frame in 4: await process_frame

func _inside(control: Control, label: String) -> void:
	var rect := control.get_global_rect()
	_check(control.is_visible_in_tree() and rect.has_area() and root.get_visible_rect().grow(.5).encloses(rect),
		"%s at %s, viewport %s" % [label, rect, root.get_visible_rect()])

func _pause_panels(menu) -> void:
	_check(menu.open_menu(), "open pause")
	await _settle()
	var commands: Rect2 = menu.save_button.get_global_rect()
	var audio: Rect2 = menu.home.get_node("Audio").get_global_rect()
	_check(absf(commands.position.y-audio.position.y)<1 and absf(commands.end.y-audio.end.y)<1,"pause rows align across columns")
	tap(menu.catalog)
	await _settle()
	var guide = menu.get_node_or_null("FieldGuide")
	_check(guide != null, "open guide")
	if not guide: return
	for control in [guide.search, guide.index, guide.count, guide.scroll, guide.back] + guide.tabs + guide._arrows:
		_inside(control, "guide " + control.name)
	tap(guide.tabs.back())
	await _settle()
	_check(guide.page == guide.tabs.size() - 1, "guide last tab")
	tap(guide.back)
	await _settle()
	_check(menu.panel.visible and menu.catalog.has_focus(), "guide returns focus")
	if not menu.panel.visible: return
	tap(menu.term_button)
	await _settle()
	var terms = menu.get_node_or_null("TermsMenu")
	_check(terms != null, "open terms")
	if not terms: return
	for control in [terms.panel, terms.list, terms.summary, terms.start, terms.hard] + terms.tabs + terms.levels:
		_inside(control, "terms " + control.name)
	tap(terms.tabs.back())
	await _settle()
	_check(terms.group == terms.tabs.size() - 1, "terms last tab")
	tap(terms.start)
	await _settle()
	_check(menu.panel.visible and menu.term_button.has_focus(), "terms return focus")
	tap(menu.resume)
	await _settle()

func _body_panel(hud) -> void:
	var sheet = hud.get_node("BodyInspector")
	sheet._open()
	await _settle()
	_inside(sheet.sheet, "equipment sheet")
	tap(sheet.trial)
	await _settle()
	_inside(sheet.rope_controls, "preview controls")
	sheet.rope_front.select(1)
	sheet.rope_front.item_selected.emit(1)
	await _settle()
	var flip: Button = hud.console.portrait_flip
	for percent in Options.UI_SIZES:
		Options.ui_percent = percent
		current_scene.apply_interface()
		await _settle()
		for control in [sheet.sheet, sheet.rope_home, sheet.rope_details, sheet.close_button, flip]:
			_inside(control, "preview " + control.name)
		_check(sheet.sheet.get_global_rect().end.x <= sheet.rope_home.global_position.x, "separate preview column")
		if percent <= 100:
			_check(sheet.sheet.get_global_transform().get_scale().is_equal_approx(Vector2.ONE), "no extra zoom")
	tap(flip)
	await _settle()
	_check(hud.console.portrait.rope_back.is_visible_in_tree(), "flip preview")
	tap(sheet.trial)
	await _settle()
	_check(not sheet.rope_home.visible and sheet.sheet.get_global_transform().get_scale().is_equal_approx(Vector2.ONE), "collapse restores size")
	tap(sheet.close_button)
	await _settle()
	_check(not paused and not sheet.backdrop.visible, "close equipment sheet")

func _trial_layout(trial) -> void:
	_check(trial.start_practice(), "open practice with inspector expanded")
	await _settle()
	for index in 2:
		if index:
			tap(trial.mode_buttons[index])
			await _settle()
		var board: Control = trial.slip_board if index else trial.board
		var frame: Rect2 = trial.instrument_panel.get_global_transform() * trial.instrument_panel.dial
		_check(board.is_visible_in_tree() and frame.grow(-10).encloses(trial.page.get_global_rect()), "practice controls inside dial %d" % index)
		_check(board.get_global_rect().end.y < trial.voice.global_position.y, "practice keys clear speech %d" % index)
	trial._close()
	await _settle()

func _run() -> void:
	Build.Progress.profile_prefix = "user://scale_panels_%d_" % OS.get_process_id()
	Build.storage_path = Build.Progress.profile_prefix + "build.cfg"
	Build.Progress.storage_path = Build.Progress.profile_prefix + "progress.cfg"
	var settings := Options.settings_path
	Options.settings_path = Build.Progress.profile_prefix + "display.cfg"
	root.size = Vector2i(1440,900)
	Options.ui_percent = 120
	var stage = load(Save.DEBUG_MAP).instantiate()
	Save.Alert.initial = 10
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	await _settle()
	_check(root.get_visible_rect().size.is_equal_approx(Vector2(1200,750)), "minimum logical viewport")
	var hud = stage.get_node("Overlay/Location")
	await _body_panel(hud)
	_check(hud.console.auto_fold.button_pressed and not hud.console.drawer.visible,"fold after preview")
	tap(hud.console.auto_fold)
	await _settle()
	_check(not hud.console.auto_fold.button_pressed and hud.console.drawer.visible and not paused,"open after preview")
	await _trial_layout(hud.get_node("StruggleTrial"))
	tap(hud.console.auto_fold)
	await _settle()
	_check(hud.console.auto_fold.button_pressed and not hud.console.drawer.visible,"restore automatic sidebar")
	if not paused: await _pause_panels(hud.get_node("PauseMenu"))
	unload_current_scene()
	await _settle()
	_check(is_equal_approx(root.content_scale_factor, 1.0), "restore title scale")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.settings_path))
	Options.settings_path = settings
	print("SCALE PANELS ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
