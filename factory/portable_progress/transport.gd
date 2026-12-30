extends Node
## Android server adapter. Never passes document paths, controls, or save data to Java.
signal requested(raw: String)

var _endpoint: Variant
var _activity: Variant
var _elapsed := 0.0

func _ready() -> void:
	set_process(false)
	if not FileAccess.file_exists("res://progress_bridge.enabled"):
		return
	if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
		return
	var wrapper: Variant = Engine.get_singleton("JavaClassWrapper")
	_endpoint = wrapper.wrap("org.junnyhui.progress.RequestActivity")
	if _endpoint == null:
		return
	var runtime: Variant = Engine.get_singleton("AndroidRuntime")
	_activity = runtime.getActivity()
	_endpoint.titleVisible(true)
	set_process(true)

func _exit_tree() -> void:
	if _endpoint != null:
		_endpoint.titleVisible(false)
	_endpoint = null
	_activity = null

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 0.2:
		_elapsed = 0
		poll_request()

func poll_request() -> void:
	if _endpoint == null:
		return
	var raw: Variant = _endpoint.poll()
	if raw is String and not raw.is_empty():
		requested.emit(raw)

func requester() -> String:
	return str(_endpoint.requester()) if _endpoint != null else ""

func reply(payload: Dictionary) -> void:
	if _endpoint == null or payload.get("status") == "needs_player":
		return
	_endpoint.complete(_activity, str(payload.get("id", "")), str(payload.get("status", "failed")))
