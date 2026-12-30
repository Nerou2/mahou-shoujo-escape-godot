extends RefCounted
## Versioned requests. Only a local player decision can start a transfer.
signal show_picker(operation:String)
signal result_ready(response:Dictionary)

const VERSION := 1
const LIMIT := 2048
const TRANSFERS := ["import_progress","export_progress"]
var game_version:String
var transfers:bool
var pending := {}
var completed := {}
var allowed := false

func _init(version:String, enable_transfer:bool=false) -> void:
	game_version=version
	transfers=enable_transfer

func _response(id:String,status:String,payload:Dictionary={}) -> Dictionary:
	return {"protocol":VERSION,"id":id,"status":status,"data":payload}

func receive(raw:String) -> Dictionary:
	if raw.length()>LIMIT or raw.to_utf8_buffer().size()>LIMIT:
		return _response("","too_large")
	var parsed:=JSON.new()
	if parsed.parse(raw)!=OK or not parsed.data is Dictionary:
		return _response("","invalid")
	var req:Dictionary=parsed.data
	var id=req.get("id")
	if not id is String or id.length()<8 or id.length()>64 or not id.is_valid_ascii_identifier():
		return _response("","invalid")
	if req.get("protocol")!=VERSION:
		return _response(id,"unsupported_version")
	if req.size()!=3 or not req.get("method") is String:
		return _response(id,"invalid")
	var method:String=req.method
	if method=="get_capabilities":
		var functions:=["get_capabilities","get_game_info"]
		if transfers: functions.append_array(TRANSFERS)
		return _response(id,"ok",{"methods":functions})
	if method=="get_game_info":
		return _response(id,"ok",{"game":game_version})
	if method not in TRANSFERS or not transfers:
		return _response(id,"unsupported_method")
	if id in completed:
		return _response(id,"duplicate")
	if not pending.is_empty():
		return _response(id,"busy")
	pending=req.duplicate()
	allowed=false
	return _response(id,"needs_player")

# Called only by trusted game UI, never by a method supplied in the request.
func choose(id:String,approve:bool) -> bool:
	if pending.is_empty() or id!=pending.id or allowed: return false
	if not approve:
		_end("cancelled")
	else:
		allowed=true
		show_picker.emit("progress" if pending.method=="import_progress" else "export")
	return true

# Attach the platform picker and the existing progress backend to this local callback.
# Document paths, raw errors and progress data must never appear in replies.
func finish(id:String,outcome:String) -> bool:
	if pending.is_empty() or id!=pending.id or not allowed: return false
	if outcome not in ["ok","cancelled","failed"]: return false
	_end(outcome)
	return true

func _end(status:String) -> void:
	var id:String=pending.id
	pending={}
	allowed=false
	completed[id]=true
	if completed.size()>64: completed.erase(completed.keys()[0])
	result_ready.emit(_response(id,status))
