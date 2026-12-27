extends "res://factory/mod_api.gd"

# 未指定外部入口时，原版会移除自动加载的桥接节点。此时仅复用其局内接口。
static func for_panel(panel: Node) -> Node:
	if not Mode.allows_tools():
		return null
	var api := panel.get_node_or_null("/root/EscapeModBridge")
	if is_instance_valid(api) and not api.is_queued_for_deletion() and api.API_VERSION == 1:
		return api
	api = panel.get_node_or_null("PanelBridge")
	if not api:
		api = load("res://modpanel/actor_bridge.gd").new()
		api.name = "PanelBridge"
		panel.add_child(api)
	return api

func _ready() -> void:
	# 外部脚本只由原版节点加载一次。
	pass
