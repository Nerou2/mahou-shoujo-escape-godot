extends "res://factory/preset_slots.gd"

const Terms := preload("res://factory/terms.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Build := preload("res://player/talent_build.gd")
const LAST := "last"

# Both scene changes are deferred. Only queue a new opening once the switch succeeds.
func start(tree: SceneTree, selected: Dictionary, alert: int, hardcore: bool, remember := true) -> void:
	Alert.initial = alert
	Alert.hardcore_requested = hardcore
	tree.set_meta(Terms.PENDING,selected.duplicate())
	if remember and not save(LAST,selected,alert,hardcore):
		push_warning("Could not save last opening rules.")

static func path() -> String:
	return Build.Progress.profile_path(Build.storage_path).get_basename()+"_terms.cfg"

func target_path() -> String:
	return path()

func _init() -> void:
	super(path(),"opening",SLOTS+[LAST])
	for key in entries.keys():
		var data: Dictionary = entries[key]
		var alert = data.get("alert")
		var former: bool = data.get("term_revision",0)==0
		if not Terms.valid(data.get("selected"),former) or not alert is int or alert<0 or alert>100 or alert%10!=0 \
				or not data.get("hardcore") is bool or (data.hardcore and alert<40):
			entries.erase(key)
		elif former:
			data.selected = Terms.for_new_run(data.selected,true)
			data.term_revision = Terms.REVISION

static func snapshot(selected: Dictionary, alert: int, hardcore: bool) -> Dictionary:
	return {"term_revision":Terms.REVISION,"selected":selected,"alert":alert,"hardcore":hardcore}

func save(key: String, selected: Dictionary, alert: int, hardcore: bool) -> bool:
	return store(key,snapshot(selected,alert,hardcore))
