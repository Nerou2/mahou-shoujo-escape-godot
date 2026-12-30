extends CanvasLayer

const HOME := "res://pixel_top/residence/home.tscn"
const REPLAY := &"residence_replay"
const Veil := preload("res://factory/scene_passage.gdshader")

# Keep the curtain above both scenes, including the paused settlement.
static func change(tree: SceneTree, path: String) -> Error:
	if DisplayServer.get_name() == "headless":
		return tree.change_scene_to_file(path)
	var curtain := new()
	tree.root.add_child(curtain)
	await curtain._sweep(0.0,1.0,0.20).finished
	var result := tree.change_scene_to_file(path)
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
	_sweep(1.0,0.0,0.30).finished.connect(queue_free)
