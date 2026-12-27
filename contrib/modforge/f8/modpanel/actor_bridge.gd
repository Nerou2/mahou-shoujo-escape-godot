extends RefCounted

# 只使用上游通过显式入口创建的会话。
static func for_panel(panel: Node) -> Node:
	var api := panel.get_node_or_null("/root/EscapeModBridge")
	return api if is_instance_valid(api) and not api.is_queued_for_deletion() and api.API_VERSION == 1 else null
