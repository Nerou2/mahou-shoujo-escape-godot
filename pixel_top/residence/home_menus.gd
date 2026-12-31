extends Control

signal build_changed(build)

const Passage := preload("res://factory/scene_passage.gd")
const Terms := preload("res://factory/terms.gd")
const Presets := preload("res://factory/terms_presets.gd")
const Archive := preload("res://factory/archive_menu.gd")
const Build := preload("res://player/talent_build.gd")
const Device := preload("res://factory/input_device.gd")
const Actor := preload("res://player/player.gd")
var actor: Actor
var presets := Presets.new()
var opening_seed := randi()
var draft: Dictionary = presets.entries.get(Presets.LAST,{}).duplicate(true)
var cargo := []

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_visible_in_tree():
		Device.navigate_back(get_viewport())

func book() -> void:
	show()
	var page := preload("res://factory/talent_menu.gd").new()
	page.closed.connect(hide)
	page.saved.connect(func():
		build_changed.emit(page.build)
		var capacity := Archive.Profile.Inventory.pocket_capacity(page.build.points.z)
		if cargo.size() > capacity: cargo.resize(capacity)
	)
	add_child(page)

func cabinet() -> void:
	show()
	var page := preload("res://pixel_top/residence/gear_cabinet.gd").new()
	page.actor = actor
	page.closed.connect(hide)
	add_child(page)

func wardrobe() -> void:
	show()
	var page := preload("res://pixel_top/residence/outfits.gd").new()
	page.profile = actor.build.progress
	page.closed.connect(actor.marker.queue_redraw)
	page.closed.connect(hide)
	add_child(page)

func pool() -> void:
	show()
	var page := Archive.new()
	page.view = Archive.View.BANNER
	page.closed.connect(func():
		build_changed.emit(Build.new())
		hide()
	)
	add_child(page)

func warehouse() -> void:
	show()
	Archive.prepare(self,Build.new(),hide,_pack,cargo)

func _pack(keys: Array) -> void:
	cargo = keys
	hide()

func can_depart() -> bool:
	# A transformation temporarily masks the equipment still worn underneath.
	return actor.body._worn.is_empty()

func depart() -> void:
	if not can_depart(): return
	var build := Build.new()
	if not build.can_save():
		book()
		return
	show()
	var page := preload("res://factory/terms_menu.gd").new()
	page.build = build
	page.presets = presets
	page.opening_seed = opening_seed
	page.selected = draft.get("selected",{}).duplicate()
	page.alert = draft.get("alert",0)
	page.hardcore = draft.get("hardcore",false)
	page.cargo = cargo.duplicate()
	page.back.connect(func():
		draft = {"selected":page.selected.duplicate(),"alert":page.alert,"hardcore":page.hardcore}
		hide()
	)
	page.confirmed.connect(_launch.bind(page),CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(page)

func _launch(page: Control) -> void:
	var tree := get_tree()
	var scene: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	if await Passage.change(tree,scene,Passage.Journey.OUT) != OK:
		page.cancel()
		return
	# The destination withdraws stock only after validating the entire loadout.
	if page.cargo: tree.set_meta(Archive.Pool.PENDING,page.cargo)
	presets.start(tree,page.selected,page.alert,page.hardcore)
	tree.set_meta(Terms.DRAFT_SEED,opening_seed)
