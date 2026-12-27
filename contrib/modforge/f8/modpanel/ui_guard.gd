extends RefCounted

# 角色每帧用 Input.get_vector 等方法查询动作，单独拦截按键事件无法阻止移动。
# 只暂存游戏动作的事件。菜单导航、文本编辑和鼠标滚动仍交给 Godot 的界面系统。
const ACTIONS := [
	"move_west", "move_east", "move_north", "move_south",
	"stick_west", "stick_east", "stick_north", "stick_south",
	"move_to_pointer", "sprint", "cast_bolt", "interact"
]
var _tree: SceneTree
var _scene: Node
var _focus: Control
var _was_paused := false
var _listeners: Array[Node] = []
var _bindings := {}

func enter(tree: SceneTree, pause: bool) -> void:
	_tree = tree
	_scene = tree.current_scene
	_was_paused = tree.paused
	_focus = tree.root.gui_get_focus_owner()
	tree.root.gui_release_focus()
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			_bindings[action] = InputMap.action_get_events(action)
			InputMap.action_erase_events(action)
			Input.action_release(action)
	if _scene:
		_mute(_scene)
		for child in _scene.find_children("*", "", true, false):
			_mute(child)
	tree.node_added.connect(_added)
	set_pause(pause)

func _added(node: Node) -> void:
	if not is_instance_valid(_scene) or not _scene.is_ancestor_of(node): return
	# reparent 会再次触发 node_added，但节点通常只在第一次入树时发送 ready。
	_mute(node)
	if node.is_node_ready() or not node.has_method("_input"): return
	var on_ready := _mute.bind(node)
	if not node.ready.is_connected(on_ready):
		node.ready.connect(on_ready, CONNECT_ONE_SHOT)

func _mute(node: Node) -> void:
	if _tree and node.is_processing_input():
		if node not in _listeners: _listeners.append(node)
		node.set_process_input(false)

func set_pause(value: bool) -> void:
	if _tree:
		if value and not _tree.paused:
			var device_link := _tree.root.get_node_or_null("DeviceLink")
			if device_link: device_link.stop_output()
		_tree.paused = value or _was_paused

func leave() -> void:
	if not _tree: return
	_tree.node_added.disconnect(_added)
	for node in _listeners:
		if is_instance_valid(node):
			node.set_process_input(true)
	_listeners.clear()
	for action: String in _bindings:
		if InputMap.has_action(action) and InputMap.action_get_events(action).is_empty():
			for event in _bindings[action]:
				InputMap.action_add_event(action, event)
	_bindings.clear()
	_tree.paused = _was_paused
	if is_instance_valid(_focus) and _focus.is_visible_in_tree():
		_focus.grab_focus()
	_tree = null
	_scene = null
	_focus = null
