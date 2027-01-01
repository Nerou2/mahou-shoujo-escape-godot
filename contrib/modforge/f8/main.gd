# SPDX-License-Identifier: GPL-3.0-only
extends Node

const Mode := preload("res://factory/build_mode.gd")
var _panel: CanvasLayer
var _scripts := []

func mod_init(api) -> bool:
	if not Mode.allows_tools() or ProjectSettings.get_setting("application/config/version") != "0.04":
		api.log("仅支持 0.04 的编辑器和白盒版。")
		return false
	var root := get_tree().root
	var bridge := root.get_node_or_null("EscapeModBridge")
	if not bridge or api.host.get_parent() != bridge or bridge.API_VERSION != 1:
		return false
	if root.has_node("ModPanel") or not root.has_node("KeyboardBindings"):
		api.log("检测到重复面板或缺少键盘配置。")
		return false
	if Engine.get_process_frames() > 0:
		api.notify("F8 需要在游戏启动时加载。请重新启动游戏。")
		return false
	if not api.load_pck("f8.pck", true):
		return false
	# 上游启动时已经缓存了一部分脚本。保留原对象，逐一重新读取覆盖后的代码。
	var paths := FileAccess.get_file_as_string("res://modpanel/overrides.txt").split("\n", false)
	if paths.is_empty():
		return false
	for path in paths:
		if not ResourceLoader.has_cached(path):
			continue
		var original := ResourceLoader.get_cached_ref(path)
		var script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if not script or script != original or not script.can_instantiate():
			api.log("无法刷新 " + path)
			return false
		_scripts.append(script)
	var source = load("res://modpanel/panel.gd")
	if not source or not source.can_instantiate():
		return false
	_panel = source.new()
	_panel.name = "ModPanel"
	_panel.forge_window = api.host.P
	root.add_child(_panel)
	return _panel.is_inside_tree() and _panel._modules.size() == 9

func mod_shutdown() -> void:
	if is_instance_valid(_panel) and _panel.is_inside_tree():
		_panel.set_enabled(false)
		_panel.queue_free()
	_panel = null
	_scripts.clear()

func _exit_tree() -> void:
	mod_shutdown()
