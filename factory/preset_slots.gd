extends RefCounted

const SLOTS := ["slot1","slot2","slot3"]
const NAME_LIMIT := 20

var entries := {}
var encode := Callable()

const Session := preload("res://player/save_session.gd")
var session: Session = Session.current
var file_path: String
var section: String

func target_path() -> String:
	return file_path

func _init(location: String, group: String, keys := SLOTS) -> void:
	file_path = location
	section = group
	var cfg := ConfigFile.new()
	var status := session.read(cfg,section) if session else cfg.load(location)
	if status != OK: return
	for key in keys:
		var data = cfg.get_value(section,key,{})
		if not data is Dictionary or data.is_empty(): continue
		if not data.get("name") is String: data.erase("name")
		if not data.is_empty(): entries[key] = data

func store(key: String, data: Dictionary) -> bool:
	var snapshot := data.duplicate(true)
	if entries.has(key) and entries[key].has("name"): snapshot.name = entries[key].name
	return _commit(key,snapshot)

func rename_slot(key: String, title: String) -> bool:
	if key not in SLOTS or not entries.has(key): return false
	var snapshot: Dictionary = entries[key].duplicate()
	title = title.strip_edges().left(NAME_LIMIT)
	if title.is_empty(): snapshot.erase("name")
	else: snapshot.name = title
	return _commit(key,snapshot)

func delete_slot(key: String) -> bool:
	return key in SLOTS and entries.has(key) and _commit(key,{})

func _commit(key: String, snapshot: Dictionary) -> bool:
	if entries.get(key)==snapshot: return true
	var next := entries.duplicate()
	if snapshot.is_empty(): next.erase(key)
	else: next[key] = snapshot
	var cfg := ConfigFile.new()
	for slot in next:
		cfg.set_value(section,slot,encode.call(next[slot]) if encode.is_valid() else next[slot])
	if session:
		if not session.store(section,cfg): return false
		entries = next
		return true
	var target := ProjectSettings.globalize_path(target_path())
	var temp := target+".%d.tmp"%OS.get_process_id()
	if cfg.save(temp)!=OK: return false
	if DirAccess.rename_absolute(temp,target)!=OK:
		DirAccess.remove_absolute(temp)
		return false
	entries = next
	return true
