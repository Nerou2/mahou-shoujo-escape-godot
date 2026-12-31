extends CanvasLayer

const HOME := "res://pixel_top/residence/home.tscn"
const RETURNING_HOME := &"returning_home"
const CIRCLE_RETURN := &"residence_circle_return"
const REPLAY := &"residence_replay"
static func rescue_key() -> StringName:
	return StringName("residence_rescue_%d" % preload("res://player/escape_progress.gd").active_slot)

const Journey := preload("res://factory/journey.gd")
const Veil := preload("res://factory/scene_passage.gdshader")

# Loading a save and starting a new game enter the home directly, without this flag.
static func _switch(tree: SceneTree, path: String) -> Error:
	var returning: bool = path == HOME and tree.current_scene != null and not tree.current_scene.get("debug_factory")
	var result := tree.change_scene_to_file(path)
	if returning and result == OK: tree.set_meta(RETURNING_HOME,true)
	return result

# Keep the curtain above both scenes, including the paused settlement.
static func change(tree: SceneTree, path: String, journey: Array = []) -> Error:
	if DisplayServer.get_name() == "headless":
		return _switch(tree,path)
	var curtain := new()
	tree.root.add_child(curtain)
	await curtain._sweep(0.0,1.0,0.20).finished
	if not journey.is_empty():
		var trip := Journey.new()
		curtain.add_child(trip)
		curtain.ink.set_shader_parameter("travelling",true)
		await trip.play(journey)
		trip.queue_free()
		curtain.ink.set_shader_parameter("travelling",false)
	var result := _switch(tree,path)
	if result == OK:
		tree.scene_changed.connect(curtain._reveal,CONNECT_ONE_SHOT)
	else:
		curtain._reveal()
	return result

var ink := ShaderMaterial.new()

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	layer = 120
	var veil := ColorRect.new()
	ink.shader = Veil
	veil.material = ink
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP

func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()

func _sweep(start: float, finish: float, seconds: float) -> Tween:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(value: float): ink.set_shader_parameter(&"coverage",value),start,finish,seconds)
	return tween

func _reveal() -> void:
	# The incoming scene was appended after the curtain. Keep input with the curtain.
	get_parent().move_child(self,-1)
	_sweep(1.0,0.0,0.30).finished.connect(queue_free)
