extends SceneTree

const Catalog := preload("res://items/catalog.gd")
const Vaults := preload("res://factory/vaults.gd")
const Remote := preload("res://items/remote.gd")
const Book := preload("res://factory/field_guide.gd")
const Inspector := preload("res://factory/body_inspector.gd")
const Binding := preload("res://player/restraint.gd")
const Kind := Binding.Kind
var checks := 0
var errors := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Exhibit: " + label)

func _initialize() -> void:
	run.call_deferred()

# Use the OpenGL renderer for this check. The headless driver has no sky textures.
func check_preview_lifetime() -> void:
	var baseline := 0
	for cycle in 5:
		var book := Book.new()
		root.add_child(book)
		# Replace the default preview and several item previews before the first draw.
		book._switch_page(Book.Page.ITEMS)
		for row in [1, 2, 0]:
			book._select(row)
		await RenderingServer.frame_post_draw
		await process_frame
		var env := book.studio.viewport.find_world_3d().environment
		check(env != null and env.sky != null, "first frame has sky lighting")
		book._select(1)
		book._close()
		for frame in 5: await process_frame
		var used := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
		if cycle == 1: baseline = used
		if cycle == 4:
			print("Guide texture bytes after warmup: ",baseline," after repeated closes: ",used)
			check(used <= baseline, "switching and closing the guide retains textures")

func run() -> void:
	preload("res://factory/display_options.gd").shock_collar_enabled = true
	if DisplayServer.get_name() != "headless":
		await check_preview_lifetime()
	var book := Book.new()
	root.add_child(book)
	await process_frame
	var distinct := {}
	var inventory := {}
	var compared := false
	for page in [Book.Page.BINDINGS, Book.Page.ITEMS]:
		book._switch_page(page)
		for row in book.results.size():
			book._select(row)
			var entry: Dictionary = book.active
			var variants: Array = entry.get("variants",[entry.get("item")])
			for index in variants.size():
				var obj = variants[index]
				if obj is Binding: book._grade(index)
				var studio = book.studio
				check(studio != null and studio.model is Node3D and studio.source is PackedScene,entry.title)
				if not studio or not studio.model: continue
				check(studio.texture.texture == studio.viewport.get_texture() and not studio.model.find_children("*","MeshInstance3D",true,false).is_empty(),entry.title+" viewport")
				if not obj is Binding:
					var path := String(studio.source.resource_path)
					check(not inventory.has(path),entry.title+" independent inventory exhibit")
					inventory[path]=true
				if obj is Binding:
					var id = "chest" if obj.is_chest_rope else str(obj.kind)
					var path = studio.source.resource_path
					# These three K9 slots deliberately use the stock exhibits listed in the inspector.
					var shared := {Kind.K9_FRONT:Kind.ARMBINDER, Kind.K9_HIND:Kind.BELT, Kind.K9_TAIL:Kind.VIBRATION_EGG}
					if shared.has(obj.kind):
						id = str(shared[obj.kind])
						check(path == Inspector.ModelPaths[shared[obj.kind]],entry.title+" stock preview")
					if obj.shock:
						check(studio.model.find_child("DischargeUnit",true,false) != null,entry.title+" discharge unit")
						for strength in range(4):
							obj.shock.switched_off = strength == 0
							if strength: obj.shock.switch_mode(strength-1)
							studio.show_collar_lights(obj.shock)
							var lamps: Array[Node] = studio.model.find_children("Power*", "MeshInstance3D", true, false)
							check(lamps.size()==3 and lamps.filter(func(lamp):return lamp.visible).size()==strength,"collar indicator follows power and tier")
					check(distinct.get(path,id)==id,entry.title+" independent")
					distinct[path]=id
			if variants[0] is Binding and variants[0].kind==Kind.WAND:
				for button in book.reader.find_children("*","Button",true,false):
					if button.text=="附皮带":
						button.pressed.emit()
						check(book.studio.source.resource_path.ends_with("/wand_strapped.glb"),"strapped guide")
						compared = true
			if row%6==0: await process_frame
	check(compared and distinct.size()>=49 and inventory.size()>=54,"complete inspection coverage")
	const Item = preload("res://items/item.gd")
	var codec = preload("res://factory/save_items.gd").new({"containers":[]})
	var stock = [Catalog.make(&"master_key"),Catalog.key_for("",&"safe_test"),Catalog.key_for("",&"room_test"),Catalog.template(&"capsule"),Remote.new(true)]
	for kind in [Item.Relic.ORB, Item.Relic.DAGGER]:
		stock.append(Catalog.relic(kind))
	for room in Vaults.ROOMS:
		stock.append(Vaults.card(room,17))
		stock.append(Catalog.access_card(room,StringName("access_"+room)))
	for id in Catalog.ids("paper"): stock.append(Catalog.make(id))
	for id in Catalog.ids("tool"): stock.append(Catalog.make(id))
	var paths := {}
	for obj in stock:
		var record = [0,0,0,0,obj.key_for,obj.tier,obj.display_name,obj==Catalog.template(&"capsule"),obj.document_id,obj.recording_id]
		if obj is Remote: record.append({"remote":0,"rarity":obj.rarity})
		elif obj.relic: record.append({"relic":obj.relic})
		elif obj.supply_id in Catalog.ids("tool"): record.append({"tool":obj.supply_id})
		var restored = codec._extra(record,17)
		check(restored.inspect_model==obj.inspect_model,"restored exhibit "+obj.display_name)
		check(not paths.has(obj.inspect_model.resource_path),"distinct stock "+obj.display_name)
		paths[obj.inspect_model.resource_path]=true
	var view = Book.Exhibit.new()
	root.add_child(view)
	view.size=Vector2(300,240)
	for kind in Binding.Kind.values().filter(func(k): return Binding.Traits.of(k, "sleeve") >= 2):
		for mask in 8:
			view.show_armbinder(bool(mask&1),bool(mask&2),bool(mask&4),Inspector.equipment_model(kind,null))
			var seen := {}
			for node in view.model.find_children("*","MeshInstance3D",true,false):
				var part := String(node.name).get_slice("_",0)
				seen[part]=true
				var bit: int = {"Shoulders":1,"UpperBand":2,"WristBand":4,"Sleeve":8}.get(part,0)
				check(bit!=0 and node.visible==bool((mask|8)&bit),"fitting "+part)
			check(seen.size()==4,"all sleeve groups")
	var insert := Inspector.equipment_model(Kind.INSERT_WAND, null)
	view.show_equipment(insert, Kind.INSERT_WAND, 4)
	var home := Vector2(view.yaw, view.pitch)
	check(home.y < 0. and view.exhibit_bounds.size.x > view.exhibit_bounds.size.z, "insert raised base and underside in inspection")
	view.yaw = 1.0
	view.show_equipment(insert, Kind.INSERT_WAND, 4)
	check(view.yaw == 1.0, "insert refresh preserves rotation")
	view._adjust_view(0)
	check(Vector2(view.yaw, view.pitch) == home, "insert reset restores underside view")
	for strapped in [false,true]:
		view.show_equipment(Inspector.equipment_model(Kind.WAND,null,strapped),Kind.WAND,3)
		check(view.source.resource_path.get_file()==("wand_strapped.glb" if strapped else "wand.glb"),"garter selection")
	for deep in [true,false,true]:
		view.show_equipment(Inspector.equipment_model(Kind.MOUTH_PLUG,null),Kind.MOUTH_PLUG,3,deep)
		var core = view.model.find_children("Core_*","MeshInstance3D",true,false)
		check(not core.is_empty() and core.all(func(n): return n.visible==deep),"removable core")
	view.queue_free()
	book.queue_free()
	await process_frame
	await process_frame
	print("GEAR ",checks," checks ",errors," errors, ",distinct.size()," distinct restraint models")
	quit(int(errors>0))
